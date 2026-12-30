# 10 · GitHub 项目与在线服务引用

> 说明：版本号为实测版本；未实测的标「未实测」或「需核实」。链接以项目主页为准，release 标签会随时间变化。

---

## 1. 核心项目

| 项目 | 链接 | 用途 | 实测版本 |
|---|---|---|---|
| XTLS/Xray-core | https://github.com/XTLS/Xray-core | VPS 服务端（VLESS+REALITY+Vision） | **26.11.9** |
| XTLS/Xray-install | https://github.com/XTLS/Xray-install | 官方安装/卸载脚本 | 未打版本（脚本随 main 更新） |
| XTLS/Xray-examples | https://github.com/XTLS/Xray-examples | `VLESS-TCP-XTLS-Vision-REALITY` 配置示例 | 未实测 |
| XTLS/Xray-docs-next | https://github.com/XTLS/Xray-docs-next | v26 字段说明（`target`、`finalRules`、`sockopt`） | 文档，随 main |
| XTLS/RealiTLScanner | https://github.com/XTLS/RealiTLScanner | 扫 VPS 同段、挑 REALITY 伪装目标 | **v0.2.3** |
| nikkinikki-org/OpenWrt-nikki | https://github.com/nikkinikki-org/OpenWrt-nikki | OpenWrt 透明代理插件（Nikki） | **1.26.2** |
| MetaCubeX/mihomo | https://github.com/MetaCubeX/mihomo | 代理内核（mihomo-meta） | **1.19.32** |
| MetaCubeX/meta-rules-dat | https://github.com/MetaCubeX/meta-rules-dat | GeoSite/GeoIP 数据 | release 分支 |
| v2fly/domain-list-community | https://github.com/v2fly/domain-list-community | GeoSite 域名表来源 | 未实测 |
| Zephyruso/zashboard | https://github.com/Zephyruso/zashboard | mihomo 面板（UI） | 取决于 Nikki 打包版本，需核实 |
| xykt/IPQuality | https://github.com/xykt/IPQuality | IP 质量检测脚本 | 未实测 |
| macvk/dnsleaktest | https://github.com/macvk/dnsleaktest | DNS 泄露检测原理（bash.ws） | 未实测 |
| openwrt/openwrt | https://github.com/openwrt/openwrt | 固件与 firewall4（fw4） | **24.10.8** |
| vernesong/OpenClash | https://github.com/vernesong/OpenClash | 备选方案（未采用） | 未实测 |
| OneXray（App Store） | https://apps.apple.com/app/id6745748773 | **iOS 客户端**（Xray-core 内核，GPL-3.0，免费） | **26.11.7** |
| Happ（App Store） | https://apps.apple.com/app/id6504287215 | iOS 备选客户端（Xray-core，闭源） | 6.4.0（未在本项目实测） |
| OneXray（Android） | https://onexray.org/onexray-android/ | **Android 客户端**（Xray-core；Google Play 包名 `net.yuandev.onexray`） | **26.12.5**（实测） |
| MacroDroid | https://www.macrodroid.com/ | Android 自动化，用于在设备解锁时广播启动 OneXray | **6.3.6**（实测） |

---

## 2. 在线检测服务

| 服务 | 用途 |
|---|---|
| `https://www.cloudflare.com/cdn-cgi/trace` | 出口 IP、地区、warp 状态（模板把该域名放在 `Dedicated` 组，用于验收专用出口） |
| `https://cloudflare.com/cdn-cgi/trace` | 同上，但走 `Global` 组，用于对照总出口 |
| `https://bash.ws/` | DNS 泄露（三组测试） |
| `https://ipinfo.io/{{VPS_IP}}/json` | IP 归属：ASN、org |
| `http://ip-api.com/json/{{VPS_IP}}` | IP 归属：isp、as、hosting/proxy 标记 |
| `https://bgp.he.net/` | ASN 与前缀归属（网页手动查） |
| `https://www.ip2location.com/` | IP 归属与用途类型（网页手动查，反爬） |
| `https://ping0.cc/` | IP 归属与类型（网页手动查，反爬） |
| `https://scamalytics.com/` | IP 公开信誉与黑名单收录（网页手动查） |
| `https://ip.net.coffee/claude/` | 第三方页面，内含针对特定服务的 IP 评分；本项目不以此为目标，也不认可其结论 |
| `https://api.ip.sb/ip` | 当前出口 IP（纯文本） |
| `https://myip.ipip.net/` | 国内视角出口 IP |
| check-host.net | 全球多点 TCP 可达性 |
| `stun.l.google.com:19302` | STUN 出口检测 |

---

## 3. 依赖版本对照（实测）

| 组件 | 版本 |
|---|---|
| Debian | 12 (bookworm)，实测内核 `6.12.x`（backports；默认 6.1 也兼容） |
| OpenWrt | 24.10.8（x86_64） |
| Nikki | 1.26.2 |
| mihomo-meta | 1.19.32 |
| Xray | 26.11.9 |
| RealiTLScanner | 0.2.3 |
| Chrome（客户端） | 158.x |

> 升级任何一项前，先确认：
> 1. Xray 侧 REALITY 的 MLKEM 要求（客户端是否支持 `support-x25519mlkem768`）；
> 2. Nikki 包与固件小版本是否匹配（`openwrt-24.10`）；
> 3. mihomo 的配置字段是否变化（先 `mihomo -t` 干跑）。
