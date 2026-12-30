# 08 · 验收检测与重启演练

> 目的：用"可复现的测量"证明三件事——**出口是 VPS、没有 DNS/IPv6 泄露、异常时不会回落直连**。
> 所有检测都应在**专用机（只接有线）**或调试机的**有线绑定**下执行。

---

## 1. 出口 IP（最基本）

**路由器上（走局域网透明代理）：**

```sh
curl -s --max-time 10 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(ip|loc|warp)='
```

**电脑上（必须绑定有线）：**

```powershell
curl.exe -s --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace
```

**期望：** `ip={{VPS_IP}}`、`loc=US`、`warp=off`。
**失败：** 显示 `{{HOME_PUBLIC_IP}}` → 没走代理（查双出口/默认路由）；显示其他 IP → 有别的代理在跑。

> ⚠️ **少数查 IP 网站会被规则库 `geosite:cn` 收进国内名单而直连，显示 `{{HOME_PUBLIC_IP}}`——这不是泄露**（详见 09 #29）。出口验收只认 `https://www.cloudflare.com/cdn-cgi/trace`和 `https://www.cloudflare.com/cdn-cgi/trace`；`browserleaks.com`、`whatismyip.com` 等站点不要用来判断出口。

---

## 2. DNS 泄露（三组测试）

用 bash.ws（原理同 macvk/dnsleaktest）：它会生成随机子域，看**哪台递归解析器**来问权威服务器。

### 2.1 三组

| 组 | 做法 | 修复前 | 修复后（期望） |
|---|---|---|---|
| ① 只查 A、不访问 | 只做 DNS 查询 | 无解析器（fake-ip 本地应答） | 无解析器 |
| ② 只查 TXT | 让非 A 记录走真实解析 | 国内解析器出现 | 只剩美国 |
| ③ 查完访问 | DNS + 实际连接 | 国内+美国 | 只剩美国 |

### 2.2 命令（示例）

**可直接运行：** 用 `scripts/verify-client.ps1` 第 3 节——它自动取 id、依次跑三组、再读 `?json` 统计 `country_name` 为 China 的条数。手工做法：

```text
1. curl https://bash.ws/id                                  # 取测试 id（纯文本，不是 JSON）
2. 查 A 记录，触发组①：nslookup 1.<id>.bash.ws {{ROUTER_LAN_IP}}
3. 查 TXT 记录，触发组②：nslookup -type=TXT 1.<id>.bash.ws {{ROUTER_LAN_IP}}
4. 访问一次，触发组③：curl -s -o /dev/null http://1.<id>.bash.ws/
5. 读报告：curl "https://bash.ws/dnsleak/test/$($id)?json"  # 统计 type=dns 里 country_name=China 的条数
```

> ⚠️ 注意三点：
> 1. 组① 在 fake-ip 网关下**本来就看不到解析器**——A 查询由 mihomo 直接返回假地址，不会转发给任何递归解析器，所以"0 个解析器"是正确的；只有出现**国内解析器**才说明 A 查询被转发到了国内（脚本按此判定）。
> 2. URL 里的 `$($id)` 不能写成 `$id?json`，否则 PowerShell 会把 `?json` 当成变量名的一部分，ID 丢失。
> 3. 电脑有多网卡（WiFi + 有线）时，系统解析器可能并行去问 WiFi 的 DNS。组③ 要先 `Resolve-DnsName … -Server {{ROUTER_LAN_IP}}` 拿到 fake-ip，再 `curl --resolve host:80:<fake-ip>` 强制连接走 mihomo；`scripts/verify-client.ps1` 已按此实现。

所有 curl 都加 `--interface {{PC_WIRED_IP}}`，否则可能走到 WiFi。

**判定：** 结果里的解析器 IP 归属应为**美国**（如 Google 的美国解析器）；**不能出现国内运营商解析器**（即归属地显示为中国的运营商 DNS 地址）。

**失败处理：** 回到 05 的 dns 段逐项对：`#Global` 有没有、`nameserver-policy` 是否漏、`direct-nameserver` 是否写、`default-nameserver` 是否用了域名。

> 未按 05 配置 DNS 时可能出现国内运营商解析器；配置正确后应只剩 VPS 所在地的解析器。

---

## 3. STUN（UDP 出口）

用 `scripts/verify-client.ps1` 的 `-StunOnly` 开关，只做 STUN 探测（绑定有线网卡，最长约 8 秒）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify-client.ps1 -VpsIp {{VPS_IP}} -WiredIp {{PC_WIRED_IP}} -StunOnly
```

退出码：`0` 两个 STUN 都返回 VPS 的 IP；`1` 出现了别的 IP（UDP 泄漏）；`6` 没有响应（超时）。

**期望：** 返回 `{{VPS_IP}}`。
**失败：** 返回 `{{HOME_PUBLIC_IP}}`（退出码 1）→ UDP 没走代理（TUN 崩溃残留或规则未生效）；超时（退出码 6）→ fail-closed 生效（若此时 Nikki 已停或正在崩溃演练，属预期）。

**IPv6 检查：**

```powershell
Get-NetIPAddress -AddressFamily IPv6 | Where-Object { $_.PrefixOrigin -ne 'WellKnown' }
```

**期望：** 无全局 IPv6 地址；STUN 不应返回 v6 地址。

---

## 4. 代理规则是否按预期生效

通过 mihomo 控制接口（密钥从 `uci get nikki.mixin.api_secret` 读，不写进命令）：

```sh
S="$(uci get nikki.mixin.api_secret)"
# 模式
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/configs | grep -o '"mode":"[^"]*"'
# 分组当前选择（逐个查询，不依赖 JSON 字段顺序）
for g in GLOBAL Global Dedicated; do
  echo -n "$g = "; curl -s -H "Authorization: Bearer $S" "http://127.0.0.1:9090/proxies/$g" | grep -o '"now":"[^"]*"' | head -1
done
# 最近连接里专用出口分组的命中（cloudflare 是验收回显页的域名关键字，换成你自己的域名）
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/connections | grep -o '"host":"[^"]*cloudflare[^"]*"' | head
```

**期望：** `"mode":"rule"`；GLOBAL/Global/Dedicated 都指向 `US-VPS`；connections 里指定服务的域名走了 `US-VPS`。

---

## 5. 内核与防火墙

```sh
ip rule | grep 0x80
ip route show table 80
nft list chain inet fw4 forward_lan
```

**期望：**

- `1024: from all fwmark 0x80/0xff lookup 80`
- `local default dev lo scope host`
- `forward_lan` 里 3 条 allow 之后是 `counter jump reject_to_wan`，再之后才是 `jump accept_to_wan`。

---

## 6. 三项演练（fail-closed 证明）

### 6.1 停用 Nikki

```sh
/etc/init.d/nikki stop
```

在电脑上（绑有线）逐项测：

```powershell
curl.exe -s -m 6 --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace   # 失败
ping -S {{PC_WIRED_IP}} -n 2 8.8.8.8                          # Destination port unreachable
ping -S {{PC_WIRED_IP}} -n 2 {{UPSTREAM_ROUTER_IP}}           # 通
ping -S {{PC_WIRED_IP}} -n 2 {{ONT_IP}}                       # 通
```

**期望：** 外网全拒、内网可通、**没有**任何请求返回 `{{HOME_PUBLIC_IP}}`。

### 6.2 崩溃 mihomo

```sh
kill -9 $(pidof mihomo)
```

**立即**在电脑上跑 STUN：**应为超时**（fail-closed），约 4 秒后 procd 拉起，再跑应返回 `{{VPS_IP}}`。

### 6.3 整机重启

```sh
ubus call system reboot
```

恢复后每 1.5 秒探测一次、连续 30 次（PowerShell 循环），统计：

```powershell
1..30 | ForEach-Object {
  $r = (curl.exe -s -m 5 --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace)
  $ip = ($r | Select-String '^ip=').ToString()
  "$_ $ip"; Start-Sleep -Milliseconds 1500
}
```

**期望：** 30/30 为 `ip={{VPS_IP}}`，0 次家宽 IP（恢复窗口内允许 1 次探测失败）。

---

## 7. 参考数值（实测量级，非承诺）

| 指标 | 数值 | 说明 |
|---|---|---|
| ping VPS | 约 150–200ms | 优化回程线路 |
| 面板显示延迟 | 约 600–800ms | 完整 HTTPS 经隧道，约 4 个 RTT，不是 ping |
| 单线程下载 | 数十 Mbps 级 | 受 VPS 带宽与线路影响 |
| 整机重启恢复 | 约 30–40 秒 | 含内核启动、DHCP、Nikki 启动 |
| mihomo 崩溃恢复 | 约 4 秒 | procd 拉起 |
| 网页首页延迟（走 `Dedicated` 组） | 约 600–800ms | 含 TLS/挑战 |

---

## 8. 验收记录模板

```text
[ ] 出口 IP：{{VPS_IP}}（loc=US，warp=off）
[ ] DNS 三组：仅美国解析器（记录 IP 归属）
[ ] STUN：{{VPS_IP}}；无 IPv6 全局地址
[ ] 查 IP 网站若显示家宽 IP：已确认被 GEOSITE,cn 直连（非泄露）
[ ] mode=rule；GLOBAL/Global/Dedicated = US-VPS
[ ] forward_lan 顺序正确、4 条规则 proto all
[ ] 停用：外网全拒、内网通、无泄露
[ ] 崩溃：STUN 超时 → 恢复 US
[ ] 重启：30/30 US
```
