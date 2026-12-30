# 00 · 架构与分流原理

> 目的：先理解"数据包怎么走"，后面每一处配置才有意义。本文不需要命令，只需要读懂。

---

## 1. 三个平面

| 平面 | 组件 | 职责 |
|---|---|---|
| 数据面 | nftables（fw4 + Nikki 规则） | 把 LAN 的 TCP/UDP/DNS 劫持给 mihomo |
| 代理面 | mihomo（Nikki 托管） | 分流、DNS、fake-ip、连 VPS |
| 出口面 | Xray（VPS） | 解密 VLESS、按规则出站/拦截 |

---

## 2. LAN 客户端的一次访问（以专用出口分组里的 `https://www.cloudflare.com` 为例）

模板把验收用的回显页域名 `www.cloudflare.com` 放在 `Dedicated` 组，下面以它为例。

```
① 客户端解析 www.cloudflare.com → DNS 查询发往 `{{ROUTER_LAN_IP}}:53`
② nft dstnat：LAN 的 :53 全部 redirect 到 :1053（mihomo DNS）
③ mihomo 命中 fake-ip：直接返回 198.18.0.x（本地合成，不往外查）
④ 客户端连 198.18.0.x:443
⑤ nft dstnat：LAN 的 TCP 全部 redirect 到 :7891（mihomo redir）
⑥ mihomo 查 fake-ip 映射表，从 198.18.0.x 反查出真实域名 www.cloudflare.com（不需要看 TLS）
⑦ 规则匹配：DOMAIN,www.cloudflare.com → Dedicated 组 → US-VPS
⑧ mihomo 连 VPS:443（VLESS + REALITY + Vision），VPS 用域名重新解析 www.cloudflare.com 并连接
⑨ 回程原路返回
```

关键点：

- **fake-ip 让本地解析"消失"**——普通 A 查询根本不发到上游，所以 DNS 泄露检测里"只查 A 记录"那一组看不到任何解析器。
- **域名来自 mihomo 的 fake-ip 映射表**：客户端连 198.18.0.x 时，mihomo 反查映射表就得到域名，**不依赖 TLS 里的 SNI**。sniffer 只在"客户端绕过路由器 DNS、直接用真实 IP 连接"时才派上用场（本项目 Chrome 关闭安全 DNS 后就不会发生，ECH 也影响不了分流）。
- **但非 A 记录（TXT/MX/AAAA 等）以及规则触发的真实解析仍会出网**，它们才决定 DNS 是否泄露（见 08 的三组测试）。
- **mihomo 连接远端时用的是域名**，不是本地解析出的假 IP；所以本地解析结果不影响"用哪个节点"，只影响 DNS 泄露评分。

---

## 3. nft 劫持的三条链

| 链 | 匹配 | 动作 | 所在表 |
|---|---|---|---|
| `dstnat`（mangle prerouting） | `iifname @lan_inbound_device`，tcp | `redirect to :7891` | **`table inet nikki`（Nikki 自建）** |
| `lan_tproxy` | `iifname @lan_inbound_device`，udp | `tproxy to :7892`（打 mark `0x80`） | **`table inet nikki`** |
| `lan_dns_hijack` | `iifname @lan_inbound_device`，udp/tcp 53 | `redirect to :1053` | **`table inet nikki`** |

> 这三组规则**不在 `table inet fw4` 里**，而是 Nikki 自己创建的表。`nft list ruleset` 能看到两个表；只查 fw4 会误以为没有劫持。

配套内核路由（TPROXY 必需）：

```bash
ip rule | grep 0x80          # 1024: from all fwmark 0x80/0xff lookup 80
ip route show table 80       # local default dev lo scope host
```

> 这条 `table 80` 挂在**本机回环**上，所以 mihomo 进程崩溃/被拉起时它不会消失——这正是 TPROXY 比 TUN 更抗崩的原因（见 06）。

---

## 4. 规则顺序（为什么一行都不能乱）

```
1  IP-CIDR,{{VPS_IP}}/32,DIRECT,no-resolve      ← 电脑 SSH 管理 VPS 时直连，别绕进代理
2  AND,((NETWORK,UDP),(DST-PORT,443)),REJECT    ← 封 QUIC，浏览器自动回退 TCP（否则 UDP 443 会被放行到 Global）
3  DOMAIN,www.cloudflare.com,Dedicated          ← 核心：专用出口组。这一条是验收用的回显页
4  DOMAIN-SUFFIX,example.com,Dedicated          ← 占位：换成你自己要固定出口的域名
5  DOMAIN-SUFFIX,example.org,Dedicated          ← 占位（同上，可增删多行）
6  GEOSITE,private,DIRECT                       ← 内网域名
7  GEOSITE,cn,DIRECT                            ← 国内域名直连
8  GEOSITE,geolocation-!cn,Global               ← 已知的国外域名走 Global
9  GEOIP,private,DIRECT,no-resolve              ← 内网 IP
10 GEOIP,CN,DIRECT                              ← 国内 IP 直连（不要加 no-resolve，见下）
11 MATCH,Global                                 ← 兜底
```

- **`GEOIP,CN,DIRECT` 不加 `no-resolve`**：域名在走到这条之前多半已经由 fake-ip 拿到"真实解析"的需求，让它解析一次国内 IP 再直连是正确行为；加了 `no-resolve` 反而会让名单外的国内小站绕去美国。
- **第 2 条必须靠前**：否则 QUIC 的 UDP 443 会先被 `geolocation-!cn` 吃掉，走代理且无法被 sniffer 正确识别。
- **`Dedicated` 组只放 VPS**：不放假节点、不放 DIRECT、以后也不放第三方订阅——VPS 挂了就断，绝不"回落直连"。

---

## 5. 分组设计

| 组 | 成员 | 语义 |
|---|---|---|
| `Dedicated` | `[US-VPS]` | 只要 VPS；不回落 |
| `Global` | `[US-VPS, DIRECT]` | 总出口；以后接第三方订阅时加到这里 |
| 内置 `GLOBAL` | 默认 `DIRECT` | mihomo 自带的"全局"选择器，和上面的 `Global` 组**同名不同物** |

> 内置 `GLOBAL` 默认选 DIRECT；在面板点「全局」模式时，所有流量跟 `GLOBAL` 走——如果它是 DIRECT，就变成全家直连。所以：**面板里只用「规则」模式，并把 `GLOBAL` 也选成 VPS**（双保险）。

---

## 6. DNS 分流（本项目的核心修复）

```yaml
dns:
  nameserver:                          # 默认：国外 DoH + 经过 VPS 查询
    - https://1.1.1.1/dns-query#Global
    - https://8.8.8.8/dns-query#Global
  nameserver-policy:                   # 国内名单/本地域名：国内 DoH
    "geosite:cn,private":
      - https://223.5.5.5/dns-query
      - https://doh.pub/dns-query
  direct-nameserver:                   # 直连出站的解析（关键补充）
    - https://223.5.5.5/dns-query
    - https://doh.pub/dns-query
  proxy-server-nameserver:             # 解析"节点域名"用
    - https://223.5.5.5/dns-query
```

三段各自解决一个问题：

1. **`#Global`**：让默认 DoH 的**连接本身**走 `Global` 组（经 VPS），否则 mihomo 会 DIRECT 直连 1.1.1.1——国内直连 DoH 常被丢包，DNS 直接挂。
2. **`geosite:cn,private`**：国内域名仍用国内 DoH，速度快、命中 CDN。
3. **`direct-nameserver`**：给直连出站单独指定解析器（本项目设为国内 DoH）。不设它时，直连解析会遵循 `nameserver-policy`（国内域名用国内 DoH），只有不在 `geosite:cn` 里的国内站才会经美国解析、拿到远端节点，慢但**不算泄露**；`direct-nameserver-follow-policy` 只在设置了 `direct-nameserver` 之后才生效。

错误做法（别踩）：

- 只把 `nameserver` 换成 `1.1.1.1`、不加 `#Global` → DoH 直连超时，DNS 全挂。
- 只开 `respect-rules` 不换 DNS → 仍用国内 DoH，泄露照旧。
- 只给 `GEOIP,CN` 加 `no-resolve` → 非 A 记录照旧泄露。

---

## 7. fail-closed 的三层

| 层 | 机制 | 崩溃/停服时 |
|---|---|---|
| L1 内核路由 | TPROXY 的 `table 80` 指向 `lo` | 路由不消失；UDP 被丢（超时），不会直连 |
| L2 防火墙 | `forward_lan`：先放行内网，再 REJECT 其余（proto all） | 无论 mihomo 在不在，LAN→WAN 转发一律拒绝 |
| L3 进程守护 | procd 自动重启 mihomo | 秒级恢复；恢复前由 L1/L2 兜底 |

**TUN 模式为什么不选**：TUN 的 `table 81` 路由挂在一个虚拟网卡上，`kill -9` mihomo 后网卡消失、路由被清空，进程被 procd 拉起后**不会重建路由** → UDP 直接从 WAN 出去（家宽 IP 泄露），直到手动重启整个 Nikki 服务。TPROXY 没有这个问题。

---

## 8. 启动时序（为什么开机那几秒也不漏）

时序示例（一次整机重启的日志，各环境不同）：

```
T+0s   下发 reboot（ubus call system reboot）
T+2s   有线断开
T+18s  内核 btime（启动完成）
T+28s  dnsmasq 启动、LAN 转发起效（logread 同一秒）
T+29s  Nikki 生效（run/config.yaml 生成）
T+34s  WAN 拿到地址
T+39s  首个代理探测成功
```

- **Nikki 先于 WAN 约 5 秒生效**，不存在"网络已通、代理未起"的窗口。
- fw4 在**开机最早期**加载，`block-direct-wan` 在 LAN 转发可用之前就已加载：即便 Nikki 还没起，LAN→WAN 转发也已被拒绝（fail-closed），不会从家宽出去。
- 所以"开机窗口"里客户端会短暂无网，实测中**未观察到**本应走代理的流量从家宽出去。

---

## 9. 已知取舍

| 取舍 | 现状 | 可选项 |
|---|---|---|
| ICMP 外网全拦 | `proto all` 的必然结果：`ping 8.8.8.8` 被 REJECT | 想保留 ping 就单独加 ICMP 放行，代价是家宽 IP 可通过 ICMP 暴露 |
| 国内直连 | 百度/微信等不走 VPS，速度快 | 若要全流量走 VPS，改 `MATCH` 与 `GEOSITE,cn` 即可，但带宽/延迟变差 |
| 单一出口 | 所有国外流量共用一个 VPS（流量配额有限） | 把第三方订阅接到 `Global` 组分流；`Dedicated` 组保持只用 VPS |
| 面板模式 | 只用「规则」，模式切换是临时的 | 重启 Nikki 会恢复 `nikki.mixin.mode`，除非显式改 uci |
