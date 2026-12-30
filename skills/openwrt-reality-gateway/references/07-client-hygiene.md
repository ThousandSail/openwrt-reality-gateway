# 07 · 客户端卫生：电脑、浏览器、双网卡、专用机

> 目的：链路修好了，客户端仍然会"漏"或"看起来像漏"。这一节把电脑侧的坑一次讲完。

---

## 1. 调试机 vs 专用机

| | 调试机 | 专用机 |
|---|---|---|
| 网络 | 有线接软路由 + WiFi 接上级路由（双出口） | **只接有线**，无线网卡禁用或卸载 |
| 用途 | 排障、SSH、测试；**不使用指定服务** | 只跑指定服务/浏览器 |
| 风险 | 双出口会导致"假泄漏"（见下） | 无 WiFi 兜底，软路由挂了就断网，设计上不直连 |

**为什么调试机不用来访问指定服务：** 双出口时 Windows 会按路由度量选路径，断网/重连窗口里可能有流量走 WiFi 直连；而且 `Smart Multi-Homed Name Resolution` 会同时向两个网络的 DNS 发查询。

---

## 2. 双网卡的测试纪律

测代理时**必须绑定有线地址**，否则结果不可信：

```powershell
# 出口 IP（绑定有线）
curl.exe -s --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace

# ping 也绑定源地址
ping -S {{PC_WIRED_IP}} -n 2 8.8.8.8
```

**常见误判：** `ping 8.8.8.8` 成功、被误判为"断网保护失效"，实际是走了 WiFi（TTL 不同、路径不同）。绑定源地址后立刻复现"被拒绝"。排查时先看**是否双出口**，再看配置。

---

## 3. Windows 11 基础设置（专用机）

在 OOBE 或首次开机后：

| 项目 | 设置 | 目的 |
|---|---|---|
| 账户 | **本地账户**（`start ms-cxh:localonly`），不登 Microsoft 账户 | 避免自动同步已保存的 WiFi，产生第二条上行 |
| IPv6 | 禁用（见下） | 防止 v6 绕过代理 |
| 时间同步 | `w32tm /config /manualpeerlist:time.cloudflare.com /syncfromflags:manual /update` | 保证 TLS 握手正常 |
| 其他代理/VPN | **不装** | 避免叠加 |

**关 IPv6：**

```powershell
reg add "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters" /v DisabledComponents /t REG_DWORD /d 255 /f
netsh interface teredo set state disabled
netsh interface isatap set state disabled
```

> 重启后 `ipconfig` 应只剩 IPv4 地址。

---

## 4. Chrome 设置

| 设置 | 值 | 说明 |
|---|---|---|
| 使用安全 DNS | **关闭** | 让 DNS 走路由器（fake-ip 路径），避免浏览器 DoH 单点；ECH 风险也最小 |
| 始终使用安全连接 | 可开（与安全 DNS 是两回事） | 强制 HTTPS，无副作用 |
| 扩展 | 不装代理/VPN 类扩展 | 避免与网关叠加，干扰出口判断 |
| QUIC | 规则层已封，浏览器不用改 | 见 05 规则第 2 条 |
| 启动参数 | 可选 `--disable-quic` | 双保险 |

**如何验证 Chrome 安全 DNS 已关：**

```powershell
$ls = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data\Local State'
$j = Get-Content -Raw $ls | ConvertFrom-Json
$j.dns_over_https.mode    # 应为 off
```

> 注意区分两个开关：「使用安全 DNS」（DoH）和「始终使用安全连接」（HTTPS-First）。关错了没用。

---

## 5. WebRTC / STUN 泄漏检查

- 网页可以通过 WebRTC 的 STUN 探测本机出口；如果浏览器用国内 STUN 服务器，可能拿到家宽 IP。可用它检验网关是否有 UDP 漏出。
- 推荐用**组策略**而不是扩展：

```powershell
reg add "HKLM\SOFTWARE\Policies\Google\Chrome" /v WebRtcIPHandling /t REG_SZ /d disable_non_proxied_udp /f
```

> 策略名是 **`WebRtcIPHandling`**（不是 `WebRtcIPHandlingPolicy`，写错 Chrome 会静默忽略）。设置后打开 `chrome://policy` 确认出现该策略且状态为 OK。
> 副作用：`disable_non_proxied_udp` 会让网页视频/语音通话的 UDP 也被限制，必要时可改回默认。

---

## 6. 可选：通用隐私设置

与网关是否正常无关，按个人需要取舍：

- 不需要时关闭系统定位（设置 → 隐私和安全性 → 定位）。
- 不用 WiFi/蓝牙时关闭对应开关。
- 在同一页面检查各应用的定位权限，只保留确实需要的。
- 副作用：Windows 11 的 `netsh wlan` 依赖定位权限，关闭后会报 "Network shell commands need location permission"；调试机需要用它时临时打开即可。已连接的 WiFi 和设置面板里的 WiFi 开关不受影响。

---

## 7. 验收前自检（【只读】）

```powershell
# 1) 出口
curl.exe -s --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace | Select-String 'ip=|loc='
# 2) 只有一个默认网关（有线）
Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Select-Object InterfaceAlias,NextHop
# 3) 没有 IPv6 全局地址
Get-NetIPAddress -AddressFamily IPv6 | Where-Object { $_.PrefixOrigin -ne 'WellKnown' }
# 4) Chrome DoH 关闭（按 JSON 解析，不要用正则匹配字段顺序）
((Get-Content -Raw "$env:LOCALAPPDATA\Google\Chrome\User Data\Local State") | ConvertFrom-Json).dns_over_https.mode
# 5) 没有其他代理进程
Get-Process | Where-Object { $_.ProcessName -match 'clash|v2ray|xray|sing-box|mihomo' }
```

**完成标准：** 出口 = `{{VPS_IP}}`；默认路由只指向软路由；无 IPv6 全局地址；Chrome DoH 关闭；无其他代理进程。

---

## 8. 失败处理

| 现象 | 处理 |
|---|---|
| 出口显示 `{{HOME_PUBLIC_IP}}` | 检查是否绑定了有线；看默认路由是否有两条 |
| 出口既不是 `{{VPS_IP}}` 也不是 `{{HOME_PUBLIC_IP}}` | 检查是否有第二个代理软件/浏览器扩展 |
| 命令行打不开指定服务的网页但 ping 通 | 可能是 Cloudflare 挑战页，属正常；用浏览器实测 |
| DNS 时好时坏 | 检查 Chrome 安全 DNS 是否真关、路由器 DNS 是否正常 |
