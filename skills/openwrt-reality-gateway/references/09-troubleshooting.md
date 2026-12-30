# 09 · 排障速查：现象 → 原因 → 解决 → 验证

> 先看表定位，再看表下的详细说明。表中编号不连续属正常（保留原编号，方便其他文档引用）。

---

## 1. 总表

| # | 现象 | 原因 | 解决 | 验证 |
|---|---|---|---|---|
| 1 | 家里完全连不上 VPS 的 IP | IP 不可达：tracert 在国内骨干后中断，同 /24 邻居正常 | 提工单换 IP；新 IP 测通再部署 | ping 0 丢包、TCP 22/443 通、tracert 能出国 |
| 2 | 软路由连不上 GitHub | 访问受限 | Release 包离线安装；规则数据走 jsDelivr 镜像 | `opkg list-installed` 有包；geosite 文件存在 |
| 3 | 路由器 curl 测 TCP 端口报错 | 自带 curl 不支持 `telnet://` | `curl http://ip:port/ -w '%{time_connect}'`，>0 即通 | 返回数值 > 0 |
| 4 | Windows 传命令引号被弄乱 | PowerShell 5.1 参数引号缺陷 | 命令经 stdin 交给 `ssh … sh -s` | 远端 `echo` 正常 |
| 5 | 启用 Nikki 后远程会话掉线 | 节点不通时所有国外流量都断 | 保留 WiFi 应急；**有断网保护时停用 Nikki 不会恢复直连**（停 Nikki = 局域网断外网），要直连必须先关闭指定服务的页面和相关客户端，再临时停用 `block-direct-wan` 规则 | WiFi 可上；恢复直连需临时停保护规则 |
| 6 | 面板点「全局」后全部直连 | 内置 GLOBAL 选择器默认 DIRECT | GLOBAL 选 US-VPS；只用「规则」模式 | `/configs` mode=rule；`/proxies` GLOBAL=US-VPS |
| 7 | Chrome 绕过路由器 DNS | 开了「使用安全 DNS」严格模式 | 关闭（与「始终使用安全连接」是两回事） | Local State 里 `dns_over_https.mode=off` |
| 8 | DNS 泄露到国内 | 非 A 查询 + `GEOIP,CN` 触发的解析都交给国内 DoH | 默认 DNS 换海外 DoH 并加 `#Global`；`geosite:cn,private` 仍用国内；补 `direct-nameserver` | DNS 三组测试只剩美国 |
| 9 | 远程下发重启命令没生效 | `nohup … reboot &` 随 SSH 会话被杀 | `ubus call system reboot` | `/proc/uptime` 归零 |
| 10 | 远程启动 Nikki 只做一半 | SSH 断开时 init 脚本被中断 | `setsid sh -c "/etc/init.d/nikki start" </dev/null >/tmp/nikki.log 2>&1` | `pidof mihomo` 有输出 |
| 11 | mihomo 崩溃后 UDP 从家宽出去 | TUN 的 `table 81` 随网卡消失，procd 拉起后不重建 | UDP 改 TPROXY（`table 80` 挂回环） | kill -9 后 STUN 超时，恢复后 US |
| 12 | 开机/重启 Nikki 有几秒直连 | 防火墙默认允许 LAN→WAN 转发 | uci 加 4 条断网保护规则 | 停 Nikki 后有线上网全拒 |
| 13 | `nft add rule` 加的断网保护不起作用 | 被追加在 `jump handle_reject` 之后，且不持久 | 改用 uci 规则（排在 `accept_to_wan` 之前） | `nft list chain inet fw4 forward_lan` |
| 14 | 断网保护只拦 TCP/UDP | uci 规则不写 proto 默认只匹配 tcp/udp | 4 条规则都写 `option proto 'all'` | 停 Nikki 时 ping 外网被拒、ping 光猫通 |
| 15 | 调试机测出「CN 泄露」 | 同时连有线和 WiFi，Windows 会走 WiFi 出口/并行 DNS | 测试绑定 `--interface {{PC_WIRED_IP}}`；双出口电脑不用于访问指定服务 | 绑定后出口稳定为 US |
| 16 | `netsh wlan` 报权限错误 | Windows 11 需要定位权限 | 临时 `Set-Service lfsvc Manual; Start-Service lfsvc` | 命令可用 |
| 17 | Nikki 停止时 DNS 仍发往国内 | dnsmasq 退回到上级 DNS | 可选：dnsmasq 把指定服务的域名设为本地域（NXDOMAIN） | 停 Nikki 时 `nslookup <指定服务的域名>` 返回 NXDOMAIN |
| 18 | 面板延迟显示远高于 ping（如 600–800ms） | 测的是经隧道的完整 HTTPS 请求（约 4 RTT） | 正常 | 与 ping 值对照 |
| 19 | 指定服务的个别子域名连不上 | 该域名已无解析记录 | 不是问题 | `nslookup` 返回 NXDOMAIN |
| 20 | REALITY 伪装目标与 VPS 不同网络 | 选了 CDN 大站 | RealiTLScanner 扫 VPS 同段（先看 02 第 6 节的扫描注意），换目标；服务端+客户端同时改 SNI | `xray tls ping {{REALITY_SNI}}` |
| 22 | 时区 UTC、odhcpd IPv6 警告刷屏 | 均为默认行为 | 无害（可选改时区/关 v6 通告） | 不影响功能 |
| 23 | 客户端报 `REALITY authentication failed`，日志 `is using X25519MLKEM768 … false` | 本项目实测：Xray 26.11.9 + mihomo 1.19.32 组合下，服务端要求 MLKEM key share；mihomo 默认不发 | mihomo 的 `reality-opts` 加 `support-x25519mlkem768: true`（文档原话：服务端支持时可设 true） | 客户端日志出现 `REALITY auth: true` |
| 24 | 改 dnsmasq `local` 后 LAN DNS 全挂 | `uci add_list` 把多值渲染成一行空格分隔，dnsmasq 语法错误 | 用单行斜杠分隔：`local='/lan/example.com/example.net/'`（换成指定服务的域名） | `dnsmasq --test` 返回 OK；服务 running |
| 25 | 换 LAN 网段后担心配置失效 | 只有 `network.lan.ipaddr` 是硬编码 | 改一处 + 电脑 `ipconfig /renew` + 更新访问地址 | 路由/代理/面板均正常 |
| 26 | 用 `pgrep -f mihomo` 判断失败 | 会匹配到命令行自身 | 用 `pidof mihomo` | 输出单一 PID |
| 27 | 改了「使用安全连接」却没解决 DNS | 两个开关不同：HTTPS-First ≠ 安全 DNS | 关的是「使用安全 DNS」 | Local State 验证 |
| 28 | 更换配置后 `xray` 起不来 | v26 字段名变更（`dest`→`target`、`tcp`→`raw`） | 按 02 模板改；`xray run -test` 先验 | test 通过、systemctl active |
| 29 | 查 IP 网站（browserleaks.com、whatismyip.com）显示家宽 IP，但走专用出口的回显页显示 VPS | 这些域名被规则库 `geosite:cn` 收进"国内网站"，命中 `GEOSITE,cn,DIRECT` | 不是泄露，出口验收只认走专用出口的回显页；确需它们走代理，在 `GEOSITE,cn` 之前加 `DOMAIN-SUFFIX,browserleaks.com,Global` / `DOMAIN-SUFFIX,whatismyip.com,Global` | 该网站显示 `{{VPS_IP}}`，且走专用出口的回显页结果不变 |
| 31 | iPhone 连上后显示已连接，但网页打不开、trace 空白 | 用了 Shadowrocket / sing-box 系（Karing、Hiddify），它们不发 `X25519MLKEM768` key share；Xray 26.9.8+ 服务端静默拒握手、转给伪装站 | 换 Xray 内核客户端（OneXray / Happ）；mihomo 系则加 `support-x25519mlkem768: true` | 走专用出口的回显页（地址见下文 #29）出现 `kex=X25519MLKEM768` 且 `loc=US` |

---

## 2. 重点问题详解

### #8 DNS 泄露（最容易反复）

**现象：** 检测工具在"只查 TXT""查完访问"两组里看到国内运营商解析器。

**根因链（两条同时存在）：**

1. 非 A 记录（TXT/AAAA/MX）不会被 fake-ip 拦截，直接按 `nameserver` 发出 → 用的是国内 DoH。
2. `GEOIP,CN,DIRECT` 这类规则需要真实 IP，会触发 mihomo 的解析（此时解析器 = `nameserver`）。

**错误做法：**

- 只把 `nameserver` 换成 1.1.1.1、不加 `#Global` → 国内直连 DoH 超时，DNS 全挂。
- 只加 `respect-rules` 不换 DNS → 查询仍走国内 DoH。
- 只给 `GEOIP,CN` 加 `no-resolve` → 只解决第 2 条，第 1 条照旧泄露。

**正确做法：** 见 `05-mihomo-profile.md` 2.2 的三段式。

**验证：** 三组测试只剩美国解析器；同时确认国内网站解析速度没退化（`direct-nameserver` 生效）。

---

### #11 UDP 崩溃泄露（TUN → TPROXY）

**复现：**

```sh
ip route show table 81          # default dev nikki
kill -9 $(pidof mihomo)         # 4 秒后 procd 拉起
ip route show table 81          # 空（FIB table does not exist）
# 此时从电脑发 STUN → 返回 {{HOME_PUBLIC_IP}}
```

**解决：** `uci set nikki.proxy.udp_mode='tproxy'`，验证 `table 80 → local default dev lo`。
**验证：** kill -9 后 STUN 超时；恢复后返回 `{{VPS_IP}}`。

---

### #13/#14 防火墙断网保护

**为什么 `nft add` 不行：** `forward` 链末尾已有 `jump handle_reject`，后追加的规则永远匹配不到；且重启/重载即丢。

**为什么必须 `proto all`：** fw4 默认把无 proto 的规则渲染成 tcp+udp 两条，ICMP 会落到默认放行。实测：不写 proto 时 `ping 8.8.8.8` 仍能出去（家宽 IP）。

**验证口诀：** `fw4 print` 看没有 `meta l4proto`；`forward_lan` 里 reject 在 accept 之前。

---

### #23 REALITY + mihomo 的 MLKEM

**现象：**

```text
error: connect error: REALITY authentication failed
REALITY Authentication: false, AEAD: *aes.gcmAsm
is using X25519MLKEM768 for TLS' communication: false
```

换任何 `client-fingerprint`（chrome/safari/firefox/random/ios）都一样。

**根因（本项目实测）：** Xray 26.11.9 的 REALITY 服务端会要求 ClientHello 带 `X25519MLKEM768` key share，而 mihomo 1.19.32 默认关闭这一项、不会发送。mihomo 文档的说法是"服务端支持时可手动设为 true"，并没有"26.9.8 起必需"的版本规定——**关键看服务端 Xray 版本**，升降级 Xray 后要复测。

**解决：**

```yaml
reality-opts:
  public-key: "{{REALITY_PUBLIC_KEY}}"
  short-id: "{{REALITY_SHORT_ID}}"
  support-x25519mlkem768: true
```

**注意：** `vless://` 链接里没有这个字段；用 FlClash/Clash Verge 等 mihomo 内核客户端导入时都要手补。Xray 内核（v2rayN 默认）不受影响。

---

### #24 dnsmasq 的 `local` 多域名

**错误写法：**

```sh
uci add_list dhcp.@dnsmasq[0].local='/example.com/'
```

渲染成 `local=/lan/ /example.com/ /example.net/`（一行空格分隔）→ dnsmasq 报 `error at line N`，**启动失败**，LAN DNS 全挂。

**正确写法**（`example.com`、`example.net` 是占位示例，换成指定服务的域名）：

```sh
uci set dhcp.@dnsmasq[0].local='/lan/example.com/example.net/'
uci commit dhcp && /etc/init.d/dnsmasq restart
dnsmasq --test -C /var/etc/dnsmasq.conf.*
```

**验证：** 停 Nikki 后 `nslookup example.com {{ROUTER_LAN_IP}}` → NXDOMAIN；`nslookup example.org` 正常。

---

### #29 查 IP 网站显示家宽 IP（不是泄露）

现象：在 `browserleaks.com`、`whatismyip.com` 这类站点看到的是 `{{HOME_PUBLIC_IP}}`，于是怀疑"代理没生效"或"WebRTC 泄露"。

原因：规则库的 `geosite:cn` 会把**少量境外网站**收进"国内网站"名单（本项目实测 `browserleaks.com`、`whatismyip.com` 均被收录），它们命中 `GEOSITE,cn,DIRECT` 被直连，站点看到的就是家宽 IP。这与 WebRTC/浏览器无关——同一页面的 WebRTC 区域通常反而显示 `✔ No Leak`（本地/公网地址为空）。

验证（二选一）：
- 看面板：LuCI → Nikki → 面板 →「连接」，找到该域名的连接，`rule` 显示 `GeoSite(cn)`、`chains` 显示 `DIRECT`。
- 对比走专用出口的回显页：`curl -s https://www.cloudflare.com/cdn-cgi/trace`显示 `{{VPS_IP}}`；同时 `curl -s https://ipinfo.io/ip` 多半也显示 `{{VPS_IP}}`（它不在 cn 名单里）。

解决：
- **推荐不改**：验收一律以走专用出口的回显页为准（`Dedicated` 组的规则排在 `GEOSITE,cn` 之前，永远走 VPS）。
- 确需这些站点走代理：在 `rules` 的 `GEOSITE,cn,DIRECT` **之前**加两行，改完重启 Nikki（断网几秒）：
  ```yaml
  - DOMAIN-SUFFIX,browserleaks.com,Global
  - DOMAIN-SUFFIX,whatismyip.com,Global
  ```

补充：家宽公网 IP 会变，运营商重新分配属正常，不能拿旧 IP 判断"是不是泄露"。

### #31 手机连上但打不开（MLKEM）

REALITY 自 2026-09 起要求 ClientHello 带 `X25519MLKEM768` key share。Shadowrocket 2.2.92 与 sing-box 1.12–1.15 系（Karing、Hiddify）实测失败且不报错——"显示已连接、网页全白"。判断方法：打开 `https://www.cloudflare.com/cdn-cgi/trace`，能出内容且 `kex=X25519MLKEM768` 才算通。详见 `references/12-ios-client.md` §12.1。

### #1 判断 IP 不可达的完整证据链

```text
本机 ping 全丢
TCP 22/80/443 全超时
tracert 在国内骨干后中断
同 /24 邻居 IP 正常
第三方全球节点 TCP 全通（只有国内不通）
```

五条同时满足 = 从本地网络到该 IP 被阻断（不是 VPS 故障、不是安全组、不是 Xray 配置）。

**反例：** 若安全组/防火墙没放行，全球节点也会失败；若 Xray 没起，TCP 443 会 RST 而不是超时。

---

## 3. 排障顺序（避免乱试）

```
1. 出口 IP 对不对？（trace —— 以走专用出口的回显页 / cloudflare 的 trace 为准，别用 browserleaks/whatismyip）
2. 分流对不对？（/connections 看命中哪个组）
3. DNS 对不对？（三组泄露测试）
4. UDP 对不对？（STUN）
5. 异常场景对不对？（停用/崩溃/重启）
6. 客户端干不干净？（双出口/浏览器/其他代理）
```

**个别查 IP 网站显示家宽 IP = 命中 `GEOSITE,cn` 直连，不是泄露**（#29）；只有走专用出口的回显页显示家宽 IP 才是真问题。

**不要**在没确认 1 的情况下改规则；**不要**在没确认 4 的情况下只测网页。
