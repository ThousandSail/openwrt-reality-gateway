# 11. 前置要求（开工前自检）

> 目的：在动手之前一次性确认"机器够不够、系统对不对、工具全不全"。
> 全表分四块：**线路 → VPS → 软路由 → 客户端**。每块都给出"必须 / 实测值 / 不满足会怎样 / 替代方案"。
> 阶段 0 的产物就是：这张表全部打勾 + 占位符填完。

---

## 0. 总览（先看这张）

| 角色 | 硬性要求 | 本项目实测 | 不满足的后果 | 替代 |
|---|---|---|---|---|
| 家庭宽带 | 能正常出网；有 Wi-Fi 或第二条线路做应急 | 光猫路由模式 + 上级路由（多 NAT） | 断网演练时无法远程恢复 | 手机热点应急 |
| VPS | x86_64、Debian 12、KVM、root、SSH 可达、出站 443 放通、可换 IP | 1 核 1G 级、KVM、Debian 12 | 装不上 / BBR 不可用 / IP 不可达后无法恢复 | 见 §2.4 |
| 软路由 | x86_64、**官方 OpenWrt 24.10.x（firewall4 + opkg）**、≥2 网口、≥1GB 可用空间 | 4 核 x86_64、双千兆网口、OpenWrt 24.10.8 | 装不上 Nikki 或防火墙规则不兼容 | 见 §3.4；**500Mbps 代理转发选型见 `references/13-hardware-sizing.md`** |
| 客户端 | Windows 11、PowerShell 5.1、`curl.exe`、管理员权限 | Win11 + PS 5.1 / 7.x、Chrome | 验收脚本跑不起来 | 用 08 的 curl 手工命令 |
| 权限 | VPS root/sudo、路由器 root 密码、能进 VPS 控制台 | 都有 | 改错后无法用 VNC 救回 | — |

**不需要**：域名、TLS 证书、CDN、IPv6、Docker、额外的服务器。

---

## 1. 线路与拓扑

| 项 | 要求 | 说明 / 实测 |
|---|---|---|
| 家宽出网 | 正常，能 `ping` 外网、能开网页 | — |
| 应急通道 | **建议**保留 Wi-Fi 或第二条线路 | 断网/重启演练时，AI 助手靠它继续操作；调试机可同时连有线 + Wi-Fi |
| 光猫 | **不需要**改桥接 | 光猫路由模式、后面再接上级路由，多 NAT 也能用（实测） |
| 上级路由 | 可不动 | 只要软路由 WAN 能拿到地址即可 |
| IPv6 | 建议先关闭或不下发前缀 | 本项目全程只用 IPv4；开 IPv6 且没配好会泄漏（见 `03-openwrt-baseline.md` 的 IPv6 检查） |
| 路由器 LAN | 固定网段，如 `{{ROUTER_LAN_IP}}/24` | DHCP 由软路由发；客户端默认网关 = 软路由 |

---

## 2. VPS

### 2.1 必须满足

| 项 | 要求 | 原因 |
|---|---|---|
| 架构 | **x86_64** | Xray/脚本按 amd64 准备 |
| 系统 | **Debian 12（bookworm）全新最小安装** | 命令、包名、内核都按它写 |
| 虚拟化 | **KVM**（或 VMware/Hyper-V 等完整虚拟化） | BBR 需要自己内核；OpenVZ/LXC 共享内核，`sysctl` 改不动 |
| 权限 | **root**（或可 sudo） | 装包、写 systemd、改 sysctl |
| SSH | 22 端口可达，能用密码或密钥登录 | 后续全部操作走 SSH |
| 出站 | 放通 TCP 443/80 | 拉安装脚本、跑 REALITY 回源 |
| 供应商防火墙 | 入站 22/443 放行（安全组要"应用到本机"） | 没放行会被误判成"IP 不可达"（09 第 1 条） |
| 可换 IP | 工单能换 IP | IP 从本地网络不可达时唯一出路 |
| 配置 | ≥1 vCPU、**≥512MB 内存**、**≥5GB 磁盘** | Xray 常驻约 20–40MB；1 核 1G 级很宽裕 |
| 时间 | NTP 正常 | TLS 证书校验依赖系统时间 |

### 2.2 实测环境（供对照）

- 1 vCPU、约 1GB 内存
- Debian GNU/Linux 12 (bookworm)，内核 `6.12.x`（backports；默认 6.1 也能跑）
- KVM，`systemd-detect-virt` 返回 `kvm`
- 线路质量较好的 IP（**不是必须**，但晚高峰体验差别明显）

### 2.3 不需要

- 域名、DNS 解析、TLS 证书（REALITY 不需要）
- IPv6
- 高配：1 核 1G 级足够应付网页与 API 这类轻流量

### 2.4 不满足时怎么办

| 情况 | 处理 |
|---|---|
| 内存只有 512MB | 可跑，务必开 swap（见 02） |
| 磁盘只有 5GB | 可跑（Xray + 脚本 < 100MB），但要留日志空间 |
| 不是 Debian 12 | 包管理/服务名要换，**未实测**，按 02 的命令逐条换算 |
| OpenVZ/LXC | BBR 大概率不可用，**不建议** |
| 拿不到 root | 直接换机器 |

---

## 3. 软路由

### 3.1 硬件

| 项 | 要求 | 实测 |
|---|---|---|
| 架构 | **x86_64** | 4 核 x86_64 |
| 网口 | **≥2 个**（WAN + LAN） | 双千兆网口 |
| 内存 | ≥1GB（Nikki + mihomo 约 100–200MB） | 远大于需求 |
| 存储 | 根分区 ≥1GB 可用 | 远大于需求 |
| 散热/供电 | 能 7×24 稳定 | — |

> 500Mbps 加密代理转发的 CPU/内存/硬盘/网卡选型（最低 / 推荐 / 预算充足三档）见 `references/13-hardware-sizing.md`。

### 3.2 固件（最容易踩坑，务必对照）

| 项 | 要求 | 说明 |
|---|---|---|
| 发行版 | **官方 OpenWrt 24.10.x**（实测 `24.10.8`） | — |
| 防火墙 | **firewall4（nftables）**，`fw4` 命令存在 | 本项目所有 nft 规则按 fw4 写；老 iptables 版不适用 |
| 包管理 | `opkg` 可用，能装 kmod | 装 Nikki 依赖必需 |
| LuCI | 已安装（`luci-base`） | 面板配混入、看状态 |
| 内核模块 | `kmod-inet-diag`、`kmod-nft-socket`、`kmod-nft-tproxy`、`kmod-tun`、`kmod-dummy` 在源里有 | 官方 x86_64 24.10 都有 |
| 镜像类型 | **generic（combined/ext4 均可）** | 不要用 snapshot、不要用第三方精简版 |
| SSH | dropbear 或 openssh 均可；**dropbear 不支持 SFTP** | 传文件用 `scp -O` 或 WinSCP 选 SCP 模式 |
| 时间 | NTP 同步正常 | 证书校验依赖 |

> ⚠️ **未实测、不要直接套用**：ImmortalWrt、OpenWrt 23.05、ARM 软路由（R4S/N1 等）、厂商定制固件。它们的 kmod 包名/内核版本可能不同，`fw4` 结构也可能有差异。

### 3.3 网络

| 项 | 要求 |
|---|---|
| WAN | DHCP 或 PPPoE 能上外网 |
| LAN | 固定网段，如 `{{ROUTER_LAN_IP}}/24`，DHCP 开启 |
| 客户端可达 | LAN 内能访问路由器的 22/80/443/53 |
| 上级设备 | 光猫/上级路由可保持原样（多 NAT 可用） |

### 3.4 不满足时怎么办

| 情况 | 处理 |
|---|---|
| 只有单网口 | 需要 VLAN 划 WAN/LAN，**未实测** |
| ARM 软路由 | 需换对应架构的 Nikki 包，**未实测** |
| 固件是 23.05 或 ImmortalWrt | 先只读体检（03），确认 `fw4`、kmod 可用再决定 |
| 空间不足 | 先清 `/tmp`、删旧内核；仍不足则换固件或扩容 |

---

## 4. 客户端（专用机 / 调试机）

### 4.1 Windows 11 自带、无需额外安装

| 组件 | 版本 | 用途 | 说明 |
|---|---|---|---|
| Windows PowerShell | **5.1（自带）** | 跑验收脚本 | 实测通过；脚本已带 BOM，5.1/7 都兼容 |
| PowerShell 7（可选） | 7.x | 同上 | 实测 7.x 通过；不装也能用 |
| `curl.exe` | Win10 1803+ / Win11 自带 | 出口检测 | 脚本调用的是 `curl.exe`，不是 PowerShell 别名 |
| `ssh.exe` | Win11 自带 OpenSSH Client | 连路由器/VPS | 没装可在"可选功能"里加 |
| Chrome | 任意近期版本 | 浏览器实测、DoH 检查 | 实测 158 |
| 管理员权限 | — | 改网卡、写注册表策略 | 家庭版没有 gpedit，用 `reg add` 直接写（见 07） |

**不需要**：.NET 运行时、Python、Node.js、WSL、Visual C++ 运行库、任何代理客户端。

### 4.2 客户端执行策略

```powershell
# 不改系统设置，单次绕过即可
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify-client.ps1 `
  -VpsIp {{VPS_IP}} -WiredIp {{PC_WIRED_IP}} -RouterIp {{ROUTER_LAN_IP}}
```

### 4.3 专用机额外要求（阶段 7）

- 只接**有线**；无线网卡禁用或删除所有已保存 Wi-Fi
- （可选）按需关闭系统定位，见 `07-client-hygiene.md` 第 6 节
- 系统 DNS 自动获取（= 路由器）；Chrome「使用安全 DNS」关闭
- 不装其他代理/VPN/加速器

### 4.4 不满足时怎么办

| 情况 | 处理 |
|---|---|
| 客户端不是 Windows | `verify-client.ps1` 不能跑；用 08 的 curl 手工命令，**未实测** |
| 没有管理员权限 | 无法改网卡/注册表，阶段 7 做不了 |
| 只有 Wi-Fi | 可以先用，但**不能用来访问指定服务**（会暴露家宽 IP） |

---

## 5. 软件版本对照（实测）

| 组件 | 实测版本 | 备注 |
|---|---|---|
| Debian | 12 (bookworm) | 内核 6.12.x（backports） |
| Xray | **26.11.9** | v26 字段：`target`、`network: raw`、`finalRules` |
| OpenWrt | **24.10.8** | firewall4 / nftables |
| Nikki | **2026.10.10-r1** | 含 `mihomo-meta`、`luci-app-nikki` 1.26.2 |
| mihomo | **1.19.32**（meta） | REALITY 需 `support-x25519mlkem768: true` |
| Chrome | 158.x | 仅影响 DoH/WebRTC 检查项 |
| PowerShell | 5.1 / 7.x | 两个版本都实测通过 |

> 版本不同不一定会坏，但**字段名、默认值、包名**可能变；升级前先看 `10-github-references.md` 的升级注意。

---

## 6. 开工前 10 分钟自检（全部【只读】）

**VPS 上（SSH 登录后）：**

```sh
uname -m && cat /etc/debian_version && nproc && free -m | head -2
df -h / && systemd-detect-virt && ip -4 addr show scope global | grep inet
```

期望：`x86_64`、`12.x`、`kvm`、磁盘可用 ≥5GB。

**路由器上（SSH 登录后）：**

```sh
uname -m; cat /etc/openwrt_release | head -3
nft -v; opkg list-installed | grep -E '^(firewall4|luci-base|kmod-nft-tproxy)'
df -h /; ip -4 addr show br-lan | grep inet
```

期望：`x86_64`、`OpenWrt 24.10.x`、`nftables v1.x`、`firewall4` 在列、`br-lan` 有 `{{ROUTER_LAN_IP}}`。

> 目标 500Mbps 代理转发时，再按 `references/13-hardware-sizing.md` §4 核对 CPU 的 `aes` 标志、内存、磁盘与网卡链路速率。

**客户端上（PowerShell）：**

```powershell
$PSVersionTable.PSVersion
curl.exe --version
ssh -V
```

期望：5.1 或 7.x、`curl` 有版本输出、`ssh` 有版本输出。

**连通性：**

```powershell
Test-NetConnection {{VPS_IP}} -Port 22
Test-NetConnection {{VPS_IP}} -Port 443
ping {{ROUTER_LAN_IP}}
```

期望：两个 `TcpTestSucceeded : True`、路由器能 ping 通。

---

## 7. 自检结果记录（阶段 0 的交付物）

| 项 | 结果 | 备注 |
|---|---|---|
| VPS 架构/系统/虚拟化 | | |
| VPS 内存/磁盘 | | |
| VPS 22/443 可达 | | |
| 供应商安全组已放行 | | |
| 路由器固件/fw4/opkg | | |
| 路由器 kmod 齐全 | | |
| 路由器 LAN 网段 | | |
| 软路由硬件满足目标代理带宽（500Mbps 见 13） | | |
| 客户端 PS/curl/ssh | | |
| 应急通道 | | Wi-Fi / 热点 / 第二台机器 |
| 占位符已填 | | 见 SKILL.md 第 4 节 |

> 这张表填完再进入阶段 1；任何一项"否"，先回到对应小节解决，不要带着问题往下走。
