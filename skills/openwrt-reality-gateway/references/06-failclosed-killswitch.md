# 06 · 断网保护（fail-closed）：TPROXY + 防火墙四规则

> 目的：确保 **mihomo 崩溃、Nikki 停止、开机窗口、重启 Nikki 的那几秒**里，本应走代理的流量不从家宽直连出去（按规则直连的本地流量不在此列）。宁可断网，不可泄露。

---

## 1. 为什么必须从 TUN 换成 TPROXY

**TUN 模式的问题（实测复现）：**

- TUN 模式的路由挂在虚拟网卡上：`ip route show table 81 → default dev nikki`。
- `kill -9 mihomo` 后网卡消失、路由被清空；procd 4 秒内把进程拉起来，但**不会重建 table 81**。
- 此时 `ip rule 0x81` 还在，`table 81` 为空 → UDP 回落主路由表 → **从 WAN 直连出去，源地址是家宽公网 IP**。
- 只有手动重启整个 Nikki 服务才能恢复。

**TPROXY 的区别：**

- 路由挂在**本机回环**：`ip route show table 80 → local default dev lo scope host`，进程崩溃不影响它。
- 崩溃期间 UDP 被内核直接丢弃（STUN 超时），实测未观察到直连。
- 进程被拉起后自动恢复，无需重启服务。

---

## 2. 切换到 TPROXY（【会修改】+【需用户确认】）

```sh
cp /etc/config/nikki /etc/config/nikki.bak-$(date +%Y%m%d-%H%M)
uci set nikki.proxy.udp_mode='tproxy'
uci commit nikki
setsid sh -c "/etc/init.d/nikki restart" </dev/null >/tmp/nikki-restart.log 2>&1
sleep 8
pidof mihomo
```

**验证：**

```sh
uci get nikki.proxy.udp_mode                 # 期望 tproxy
ip rule | grep 0x80                          # 期望 1024: from all fwmark 0x80/0xff lookup 80
ip route show table 80                       # 期望 local default dev lo scope host
nft list ruleset | grep -c 'tproxy to :7892' # 期望 ≥ 1
```

**期望结果：** 上述四项全部符合；`curl https://www.cloudflare.com/cdn-cgi/trace`（从电脑）出口为 `{{VPS_IP}}`。

**失败：** 若 `ip rule` 没有 0x80，检查 `kmod-nft-tproxy`、`ip-full` 是否安装、`nikki.routing.tproxy_*` 参数是否被清空；改回 `udp_mode='tun'` 可临时恢复。

---

## 3. 防火墙断网保护（【会修改】+【需用户确认】）

### 3.1 规则内容

用 `templates/firewall-killswitch.uci`，或在 LuCI「网络 → 防火墙 → 通信规则」按顺序添加 4 条：

| # | 名称 | 源 | 目标 | 目标地址 | 协议 | 动作 |
|---|---|---|---|---|---|---|
| 1 | allow-upstream-192 | lan | wan | `192.168.0.0/16` | all | 接受 |
| 2 | allow-upstream-10 | lan | wan | `10.0.0.0/8` | all | 接受 |
| 3 | allow-upstream-172 | lan | wan | `172.16.0.0/12` | all | 接受 |
| 4 | block-direct-wan | lan | wan | — | all | 拒绝 |

### 3.2 命令方式（【会修改】）

```sh
# 推荐：用命名 section，回滚时按名字删，不会误删别的规则
uci set firewall.ks_allow_192=rule
uci set firewall.ks_allow_192.name='allow-upstream-192'
uci set firewall.ks_allow_192.src='lan'
uci set firewall.ks_allow_192.dest='wan'
uci set firewall.ks_allow_192.dest_ip='192.168.0.0/16'
uci set firewall.ks_allow_192.proto='all'
uci set firewall.ks_allow_192.target='ACCEPT'

uci set firewall.ks_allow_10=rule
uci set firewall.ks_allow_10.name='allow-upstream-10'
uci set firewall.ks_allow_10.src='lan'
uci set firewall.ks_allow_10.dest='wan'
uci set firewall.ks_allow_10.dest_ip='10.0.0.0/8'
uci set firewall.ks_allow_10.proto='all'
uci set firewall.ks_allow_10.target='ACCEPT'

uci set firewall.ks_allow_172=rule
uci set firewall.ks_allow_172.name='allow-upstream-172'
uci set firewall.ks_allow_172.src='lan'
uci set firewall.ks_allow_172.dest='wan'
uci set firewall.ks_allow_172.dest_ip='172.16.0.0/12'
uci set firewall.ks_allow_172.proto='all'
uci set firewall.ks_allow_172.target='ACCEPT'

uci set firewall.ks_block=rule
uci set firewall.ks_block.name='block-direct-wan'
uci set firewall.ks_block.src='lan'
uci set firewall.ks_block.dest='wan'
uci set firewall.ks_block.proto='all'
uci set firewall.ks_block.target='REJECT'

uci commit firewall
```

### 3.3 先干跑、再应用（关键步骤）

```sh
fw4 print > /tmp/fw4.print   # 只打印规则集，不应用
awk '/chain forward_lan/,/chain accept_to_wan/' /tmp/fw4.print
```

**期望**（**没有 `meta l4proto`，说明是 proto all**）：

```
chain forward_lan {
    ip daddr 192.168.0.0/16 counter jump accept_to_wan
    ip daddr 10.0.0.0/8 counter jump accept_to_wan
    ip daddr 172.16.0.0/12 counter jump accept_to_wan
    counter jump reject_to_wan
    jump accept_to_wan
    jump accept_to_lan
}
```

确认顺序无误后再：

```sh
/etc/init.d/firewall restart
nft list chain inet fw4 forward_lan
```

**完成标准：** 拒绝规则排在 `jump accept_to_wan` **之前**；4 条规则都无 `l4proto` 限制。

> ⚠️ 不要用 `nft add rule inet fw4 forward …` 临时加：它会被追加在 `jump handle_reject` 之后，永远轮不到，且重启/重载即失效（见 09 问题 13）。
> ⚠️ 不要漏 `proto 'all'`：不写时 fw4 默认只匹配 tcp/udp，ICMP 等仍会直连出去（见 09 问题 14）。

---

## 4. 开机时序与启动窗口

实测（整机重启，`ubus call system reboot`）：

| 时刻 | 事件 | 来源 |
|---|---|---|
| T+0 | 下发重启 | 手动 |
| T+2s | 有线断开 | 探测 |
| T+18s | 内核 btime（启动完成） | `logread` |
| T+28s | dnsmasq 启动、LAN 可用 | `logread` |
| T+29s | **Nikki 生效** | `logread` |
| T+34s | WAN 拿到地址 | `logread` |
| T+39s | 代理首包成功 | 探测 |

- fw4 在开机最早期加载，`block-direct-wan` 在 LAN 转发可用之前就已生效。
- **Nikki 先于 WAN 生效**：dnsmasq 启动后约 1 秒，Nikki 的 nft 链就已就位；WAN 起来时代理链路已经准备好了。
- 中间这段客户端无网，但**实测未观察到直连**，因为断网保护先把转发拒了。

---

## 5. 三项演练

整机重启的详细步骤见 `scripts/reboot-drill.md`，崩溃与停用的步骤见 `08-verification.md` 第 6 节；这里给判定标准。

### 5.1 停用 Nikki

```sh
/etc/init.d/nikki stop
```

**从电脑（绑有线）验证：**

```powershell
curl.exe -s -m 6 --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace   # 应失败
ping -S {{PC_WIRED_IP}} -n 2 8.8.8.8       # 应 "Destination port unreachable"
ping -S {{PC_WIRED_IP}} -n 2 {{UPSTREAM_ROUTER_IP}}  # 应通
ping -S {{PC_WIRED_IP}} -n 2 {{ONT_IP}}              # 应通
```

### 5.2 崩溃 mihomo

```sh
kill -9 $(pidof mihomo)
```

**立即**在电脑上测 STUN（见 08/`scripts/verify-client.ps1`）：**应为超时，绝不能返回 `{{HOME_PUBLIC_IP}}`**。约 4 秒后 procd 拉起，再测应恢复 `{{VPS_IP}}`。

### 5.3 整机重启

```sh
ubus call system reboot
```

恢复后每 1.5 秒探测一次、连续 30 次，全部应为 `{{VPS_IP}}`，0 次家宽 IP。

---

## 6. 完成标准

```text
[ ] udp_mode = tproxy，ip rule 0x80 与 table 80 存在
[ ] forward_lan 中 4 条规则按序、无 l4proto
[ ] 停 Nikki：外网全拒、内网 ping 通、DNS 可用（可选 NXDOMAIN）
[ ] kill -9：STUN 超时（不是家宽 IP），恢复后 US
[ ] 整机重启：30 次探测全 US
```

---

## 7. 回滚

```sh
uci delete firewall.ks_allow_192
uci delete firewall.ks_allow_10
uci delete firewall.ks_allow_172
uci delete firewall.ks_block
uci commit firewall && /etc/init.d/firewall restart

# 恢复 TUN（不推荐）
uci set nikki.proxy.udp_mode='tun' && uci commit nikki && /etc/init.d/nikki restart
```

> 回滚防火墙后，LAN 在 Nikki 停止时会恢复直连（fail-open），请仅在排障时使用。
