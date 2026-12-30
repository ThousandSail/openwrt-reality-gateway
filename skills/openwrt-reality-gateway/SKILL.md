---
name: openwrt-reality-gateway
description: "在 x86_64 OpenWrt 24.10 软路由（Nikki/mihomo）与 Debian 12 VPS（Xray VLESS+REALITY+Vision）上搭建按规则分流的家庭透明网关，并配置 fail-closed 断网保护：重启、内核崩溃、服务停用时宁可断网也不从家宽直连出去。当用户要从零搭建此类网关、对现有软路由做只读体检、排查分流/DNS 泄露/UDP 泄露/开机直连窗口、做重启与崩溃演练、按清单验收，或要把 iPhone、Android 设备接入同一台自建 VPS（OneXray）时使用。不适用于 ARM/MIPS 路由器、OpenWrt 23.05 及更早版本、或只想在单台电脑上装客户端的场景。"
license: "文档 CC BY-NC-SA 4.0；scripts/ 下的 .sh 与 .ps1 以及 templates/ 为 MIT。详见仓库根目录 LICENSE。"
compatibility: "需要一个能在用户电脑上执行 shell/PowerShell 命令、并能通过 SSH 访问用户自己的 OpenWrt 路由器和 Debian VPS 的 AI 助手（如 DSH、Claude Code）。在无法访问用户本地网络的环境里只能作为讲解手册使用。"
metadata:
  version: "1.0.0"
  category: network
---

# 家庭透明网关：Debian 12 REALITY × OpenWrt 24.10 Nikki 透明代理与断网保护（搭建 · 验收 · 排障）

> 一句话：**用一台自有 VPS 做"专用出口"，用一台 OpenWrt 软路由做"家庭透明网关"，把指定服务的流量固定走 VPS，其余按规则分流；设计目标是在重启、崩溃、服务被停这些异常下 fail-closed（断网），而不是 fail-open（直连）。**

本 Skill 是**执行手册**，不是教程。按阶段顺序执行，每个阶段都有可实测的完成标准。

---

## 0. 开始之前（硬性，AI 助手必须先做）

1. **先确认合法性与归属，再动手。** 第一次使用时向用户确认三件事，任何一项得不到肯定回答就停下，只做讲解、不执行命令：
   - 用户已阅读 `DISCLAIMER.md`（本目录和仓库根目录各有一份，内容相同），并确认在其所在国家或地区，自建和使用此类网络网关是合法的；
   - 要操作的路由器和 VPS 均为用户本人所有或已获授权；
   - 仅供本人自用，不对外提供代理服务、不共享、不转售。
2. **不要帮用户违反第三方服务的条款。** 各在线服务有各自的支持地区政策与使用条款，是否允许通过此类网关访问由用户自行确认并承担后果；本 Skill 只负责网络层面的稳定与一致，不提供、也不协助任何规避服务方地区限制或账号管理措施的方法。
3. **先只读、后修改**（见第 6 节安全规则）。用户问"怎么做"时先给方案和选项，不要直接改配置。
4. **判断自己的运行环境**（见第 9 节）：能不能执行命令、能不能连到用户的路由器和 VPS。连不到就明确告诉用户"我只能给步骤，命令需要你自己执行并把结果贴回来"。

---

## 1. 何时使用

**适用：**

- 有一台 x86_64 软路由（或打算买一台），希望局域网内的设备"插网线即走网关"，不在每台电脑上装客户端。
- 需要让指定的一组服务（模板里是 `Dedicated` 分组，自带一组示例域名，可按需替换）稳定地从同一个自有 VPS 出口访问，且**宁可断网也不泄露家宽 IP**。
- 需要一套能扛住断电重启、mihomo 内核崩溃、手动停服务的方案。
- 需要做只读体检、排障、重启演练、按清单验收。
- 需要在 iPhone / Android 设备上独立接入同一台 VPS（见 `references/12-ios-client.md`、`references/14-android-tablet-onexray.md`）。

**不适用：**

- 只想在单台电脑上用客户端软件——直接用客户端，不需要本 Skill。
- 路由器是 ARM/MIPS 或 OpenWrt 21/22/23（本 Skill 命令实测于 **OpenWrt 24.10.8 x86_64、firewall4/nftables、opkg**）。
- 需要"所有流量都走代理、不留任何直连"的强匿名场景——本 Skill 是按规则分流（本地流量直连），不是全流量隧道。
- 对外提供或经营代理服务——本 Skill 不支持，也不应被用于此。

---

## 2. 适用范围与实测版本

| 组件 | 版本/环境 | 说明 |
|---|---|---|
| VPS | Debian 12 (bookworm)，x86_64，KVM，1 核 1G 级；示例里的 VPS 在美国，期望输出写作 `loc=US`，换成别处的 VPS 时按实际替换 | 内核 6.1（默认）或 6.12.x（backports）均可，部署前先 `uname -r` 核实 |
| Xray | **26.11.9** | `xray version` 为准；v26 字段名与 v25 有差异 |
| 软路由 | **OpenWrt 24.10.8** 官方版，x86_64 | firewall4 + nftables，opkg 装包 |
| Nikki | **1.26.2** | LuCI 插件 + procd 服务 |
| mihomo | **mihomo-meta 1.19.32** | 由 Nikki 调用，路径 `/usr/libexec/mihomo` |
| 规则数据 | MetaCubeX/meta-rules-dat release 分支 | geosite 含模板用到的分类 |
| 客户端 | Windows 11 + Chrome | 调试机；专用机另配 |
| iOS 扩展 | iPhone / iPad + OneXray | 可选，见 `references/12-ios-client.md` |
| Android 扩展 | Android 平板 + OneXray Android + MacroDroid | 可选，见 `references/14-android-tablet-onexray.md` |

> 版本差异提醒：Xray v26 用 `target`（旧 `dest`）、`network: raw`（旧 `tcp`）。实测 Xray 26.11.9 + mihomo 1.19.32 下，mihomo 必须显式开 `support-x25519mlkem768: true`，否则 REALITY 认证失败；是否必需以服务端 Xray 版本为准，升降级后要复测（见 09 问题 23）。
>
> 版本历史见同目录 `CHANGELOG.md`。

---

## 3. 架构图

```text
 [专用机] ──有线──┐
 [调试机] ──有线──┤
                  ▼
        ┌──────────────────────┐   nft（Nikki 自建的 table inet nikki）
        │ OpenWrt 软路由 br-lan │   tcp → redirect :7891
        │ {{ROUTER_LAN_IP}}    │   udp → tproxy   :7892
        └──────────┬───────────┘   :53 → redirect :1053
                   │                        │
                   │                        ▼
                   │              ┌──────────────────────┐
                   │              │ mihomo（Nikki）       │
                   │              │ fake-ip 198.18.0.0/16 │
                   │              │ 规则：指定服务 → VPS  │
                   │              └──────────┬───────────┘
                   │ eth0（WAN，DHCP）       │ VLESS + REALITY :443
                   ▼                         ▼
        ┌──────────────────────┐   ┌──────────────────────┐
        │ 上级路由器（可选）    │   │ 自有 VPS              │
        │ {{UPSTREAM_ROUTER_IP}}│   │ Xray → freedom        │
        └──────────┬───────────┘   │ 拦截回本地区流量 / BT │
                   ▼               └──────────────────────┘
        ┌──────────────────────┐
        │ 光猫（路由模式）      │
        └──────────┬───────────┘
                   ▼
               家庭宽带

 断网保护（fw4 forward_lan，按顺序）：
   允许 → 192.168.0.0/16 / 10.0.0.0/8 / 172.16.0.0/12（proto all）
   拒绝 → 其余一切（proto all）
```

**数据面要点**

1. LAN 客户端的默认网关和 DNS 都是 `{{ROUTER_LAN_IP}}`。
2. TCP 被 `redirect` 到 mihomo 的 redir 端口；UDP 被 `tproxy` 到 tproxy 端口（**不要用 TUN 模式，见 06**）。
3. DNS 的 53 端口被劫持到 mihomo 的 `:1053`，由 fake-ip 在本地应答；只有需要真实解析的域名才按 `nameserver` / `nameserver-policy` 出网。
4. 本地区域名/IP 走 `DIRECT`（路由器自己发起，不经过 VPS）；其余走 `Global` 组（默认只有 VPS 一个节点）。
5. 需要固定出口的服务走独立的分组（模板里名为 `Dedicated`，只有 VPS 一个成员，**不放入 DIRECT，也不放入其他节点**），目的是"VPS 不通就断，不回落到其他出口"。
6. 任何时刻 mihomo 不在，LAN→WAN 的转发都会被防火墙拒绝（fail-closed）。

---

## 4. 占位符表（按用到的阶段填写）

| 占位符 | 含义 | 怎么获得 |
|---|---|---|
| `{{VPS_IP}}` | VPS 公网 IPv4 | 商家面板 / `curl -s4 ifconfig.me` |
| `{{VPS_OLD_IP}}` | 换过 IP 时的旧地址（只用于清单记录） | 换 IP 前的地址 |
| `{{VPS_SSH_PORT}}` | VPS SSH 端口 | 商家默认 22，可改 |
| `{{VPS_ROOT_PASSWORD}}` | VPS root 初始密码 | 商家面板/邮件；登录后改用密钥 |
| `{{SSH_PUBLIC_KEY}}` | 电脑的 SSH 公钥内容 | `type %USERPROFILE%\.ssh\id_ed25519.pub` |
| `{{XRAY_UUID}}` | VLESS 用户 UUID | VPS 上 `xray uuid` |
| `{{REALITY_PRIVATE_KEY}}` | REALITY 私钥（只放服务端） | `xray x25519` 的 `PrivateKey` |
| `{{REALITY_PUBLIC_KEY}}` | REALITY 公钥（填客户端） | `xray x25519` 的 `Password`（旧称 PublicKey） |
| `{{REALITY_SHORT_ID}}` | shortId | `openssl rand -hex 8` |
| `{{REALITY_SNI}}` | 伪装目标域名 | RealiTLScanner 扫出、且 `xray tls ping` 通过 |
| `{{ROUTER_LAN_IP}}` | 软路由 LAN 地址 | LuCI → 网络 → 接口查看 |
| `{{ROUTER_SSH_PORT}}` | 软路由 SSH 端口 | 默认 22 |
| `{{ROUTER_ROOT_PASSWORD}}` | 软路由 root 密码 | 首次登录时设置 |
| `{{NIKKI_API_SECRET}}` | mihomo 控制接口密钥 | 自定义随机串；填 `nikki.mixin.api_secret` |
| `{{NIKKI_PROXY_USER}}` / `{{NIKKI_PROXY_PASS}}` | mihomo 代理端口认证（可选） | 自定义 |
| `{{THIRD_PARTY_SUB_URL}}` | 第三方订阅链接（可选） | 不接就留空 |
| `{{HOME_PUBLIC_IP}}` | 家宽公网 IP（只出现在测试结果里） | `curl -s4 ifconfig.me`（直连时） |
| `{{PC_WIRED_IP}}` | 专用机（或调试机）的有线 IP | `ipconfig` |
| `{{UPSTREAM_ROUTER_IP}}` | 上级路由器地址 | 上级路由管理页查看 |
| `{{ONT_IP}}` | 光猫地址 | 光猫背面标签或管理页查看 |
| `{{DEBUG_PC_NAME}}` | 调试机主机名 | `hostname` |
| `{{WIFI_SSID}}` | 调试机 WiFi 名 | 无线网络列表 |
| `{{USER_DOMAIN}}` | 用户自己的域名（如有） | 域名商后台 |
| `{{PHONE_UUID}}` | 手机专用 UUID（阶段 11 可选） | VPS 上 `xray uuid` |
| `{{ANDROID_UUID}}` | Android 设备专用 UUID（阶段 12 可选） | VPS 上 `xray uuid`；不要与 `{{PHONE_UUID}}` 混用 |
| `{{ANDROID_LAN_IP}}` | 运行 ADB 时的设备局域网 IP | 无线调试页面 / 路由器租约 |
| `{{PAIRING_PORT}}` | ADB 无线调试配对端口 | 设置 → 开发者选项 → 无线调试 |
| `{{PAIRING_CODE}}` | 一次性配对码（用完即弃，不保存） | 无线调试弹窗 |
| `{{ADB_PORT}}` | ADB 连接端口（重启后可能变化） | 无线调试页面 / `adb mdns services` |
| `{{ONEXRAY_TOKEN}}` | OneXray 外部自动化令牌（控制 VPN，视同密码） | OneXray 的外部自动化设置页 |
| `{{SKILL_DIR}}` | 本 Skill 安装目录 | DSH：`~/.dsh/skills/openwrt-reality-gateway`；Claude Code：`~/.claude/skills/openwrt-reality-gateway`，或由助手自行定位 `SKILL.md` 所在目录 |

> 内网地址（`192.168.x.x`）与公共 DNS/检测服务地址（1.1.1.1、8.8.8.8、223.5.5.5、doh.pub、stun.l.google.com 等）在本文中保留，属于示例或公共服务，**按实际替换**。
> **真实 IP、UUID、密钥、密码、MAC、设备名、WiFi 名一律不写回本 Skill 目录**，也不写进交付物；占位符的真实值只存在于用户本机和会话里。

---

## 5. 总流程（阶段 0–8）

| 阶段 | 目标 | 关键产物 | 完成标准（可实测） |
|---|---|---|---|
| 0 准备 | 选定路线、通过前置自检、备齐占位符 | 填好的占位符表 + 前置自检表 | 能回答"VPS 是哪家、SNI 是什么、路由器 LAN 段是什么"；`references/11-prerequisites.md` §7 全部打勾 |
| 1 选线与 IP 检查 | 确认线路可用、IP 可达 | 选线结论 | 家宽 `ping {{VPS_IP}}` 0 丢包、TCP 22/443 通、traceroute 可达 |
| 2 VPS 部署 | Debian 12 初始化 + Xray REALITY | `xray-server.json`、四元组参数 | `xray run -test` 通过；`curl --resolve` 返回 HTTP 200 |
| 3–4 路由器体检与装 Nikki | 只读摸清底子 + 离线安装 | 体检报告、四个包、`nikki` 服务 running | `mihomo -v` 有输出、LuCI 出现 Nikki 菜单、固件/网口/防火墙有结论 |
| 5 配 profile | 写 `main.yaml` + uci + 启动 | profile、混入设置 | `/configs` mode=rule；出口回显 `ip={{VPS_IP}}` |
| 6 断网保护与 UDP | TPROXY + 防火墙四规则 | `firewall-killswitch.uci` 已生效 | 停 Nikki 后外网全拒、内网可 ping、`ip rule 0x80` 存在 |
| 7 客户端卫生 | 专用机配置检查 | 客户端检查表 | 只接有线、DNS 走路由器、无其他代理 |
| 8 演练与验收 | 重启/崩溃/停用三场景 + 五项验证 | 演练与验收记录 | 三场景 0 泄露；出口/DNS/STUN 等见 08 |

可选阶段：9 接入第三方订阅（`Global` 组加订阅，固定出口分组不动）、10 加固（VPS 关密码登录 + nftables、dnsmasq 停机 NXDOMAIN）、11 iOS 设备接入（`references/12-ios-client.md`；VPS 侧一机一 UUID）、12 Android 设备接入（`references/14-android-tablet-onexray.md`）。

> **开工前先过 `references/11-prerequisites.md`**：VPS 必须是 x86_64 + Debian 12 + KVM + root + 可换 IP；软路由必须是官方 OpenWrt 24.10.x（firewall4 + opkg），ARM/23.05/ImmortalWrt 未实测；客户端 Win11 自带 PowerShell 5.1 + `curl.exe` 即可，不需要额外运行库。**打算买/换软路由、目标 500Mbps 转发的，先看 `references/13-hardware-sizing.md`。**

---

## 6. 执行本 Skill 时的安全规则（硬性）

1. **先只读体检，再给方案**；任何修改先征得用户同意。用户说"怎么做/如何操作"时，先给选项，不要直接动手。
2. **改前备份**，写明确切文件名（含时间戳），**不要用通配符**恢复；一次只改一处，改完立刻验证，失败按回滚步骤恢复。
   例：`cp {{file}} {{file}}.bak-$(date +%Y%m%d-%H%M)`，恢复用完整文件名。
3. **密码和密钥只走运行时环境变量或交互输入**，不写进文件、日志、命令输出；输出前用 `sed` 打码（如 `sed -E 's/(secret|password|uuid|key)=[^ ]*/\1=***/g'`）。不要要求用户把密码贴进对话。
4. **远程重启路由器**用 `ubus call system reboot`（不要 `nohup … reboot &`，会随 SSH 会话被杀）；**远程重启 Nikki** 用
   `setsid sh -c "/etc/init.d/nikki restart" </dev/null >/tmp/nikki.log 2>&1`，再用 `pidof mihomo` 确认。
5. **面板里永远不要点「全局」或「直连」模式**；只用「规则」。`GLOBAL` 选择器必须指向 VPS（默认是 DIRECT）。
6. **断网类测试保留一条应急通道**（调试机 WiFi）。同时连有线和 WiFi 的电脑**不能当专用机**，测试时必须 `--interface {{PC_WIRED_IP}}` 指定出口。
7. 本 Skill 只解决**网络层面的稳定与一致**；各服务的使用条款由用户自行遵守，由此产生的后果由用户自行承担。
8. 修改防火墙前，确认还能用显示器/VNC/救援通道登录路由器或 VPS。
9. 不要在 `ssh` 里直接跑长时间 init 脚本（会话中断会留下半启动状态）。
10. 交付任何配置或日志前，先做脱敏（`scripts/router-audit-readonly.sh` 只对部分输出打码，分享前仍需人工检查内网地址、域名等）。
11. 从第三方镜像站下载的安装包**必须核对 SHA-256** 后再安装；校验不一致就停止。

---

## 7. 快速开始（最小路径）

```bash
# 0) 本机准备公钥（Windows cmd）
type %USERPROFILE%\.ssh\id_ed25519.pub

# 1) VPS 上（阶段 2 的浓缩版，详见 references/02）
apt update && apt -y full-upgrade && apt -y install curl openssl nftables
printf 'net.core.default_qdisc=fq\nnet.ipv4.tcp_congestion_control=bbr\n' >/etc/sysctl.d/99-bbr.conf && sysctl --system
bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install
xray uuid; xray x25519; openssl rand -hex 8

# 2) 写入 /usr/local/etc/xray/config.json（templates/xray-server.json）
xray run -test -c /usr/local/etc/xray/config.json && systemctl enable --now xray

# 3) 路由器上（阶段 4–5 的浓缩版，详见 references/04、05）
opkg update
opkg install ca-bundle curl yq ip-full kmod-inet-diag kmod-nft-socket kmod-nft-tproxy kmod-tun kmod-dummy
# 取得 Nikki v1.26.2 的 nikki_x86_64-openwrt-24.10.tar.gz 放到 /tmp/nikki.tar.gz（获取方式见 references/04）
# 安装前必须核对 SHA-256（v1.26.2 官方 digest）：
# e8f14657155612f96e651ec452a59cd3e89b3d390c501883917bd8a0de7673fa
sha256sum /tmp/nikki.tar.gz
mkdir -p /tmp/nikki
tar -xzf /tmp/nikki.tar.gz -C /tmp/nikki
# 只装这 4 个包（不要用 *.ipk，压缩包里还有 mihomo-alpha 会和 mihomo-meta 冲突）
opkg install /tmp/nikki/mihomo-meta_*.ipk /tmp/nikki/nikki_*.ipk /tmp/nikki/luci-app-nikki_*.ipk /tmp/nikki/luci-i18n-nikki-zh-cn_*.ipk
# 写 /etc/nikki/profiles/main.yaml（templates/nikki-main.yaml），再 uci 设置（references/05）
/etc/init.d/nikki enable
setsid sh -c "/etc/init.d/nikki start" </dev/null >/tmp/nikki.log 2>&1
pidof mihomo

# 4) 验收（阶段 8，详见 references/08）
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(ip|loc)='
```

> 快速开始只是让链路先通；**断网保护、TPROXY、客户端卫生与演练必须按阶段 6–8 做完**，否则重启窗口会直连泄露。

---

## 8. 文件索引

需要时再读对应文件，不必一次全部读完。

| 文件 | 内容 |
|---|---|
| `DISCLAIMER.md` | 法律声明与免责条款（与仓库根目录的一份相同） |
| `CHECKLIST.md` | 分阶段勾选清单 + 验收总表 |
| `KNOWN-ISSUES.md` | 已知问题与待办（脚本的误判场景、文档口径不一致等） |
| `references/00-architecture.md` | fake-ip、规则顺序、分组设计、fail-closed 三层结构 |
| `references/01-line-and-ip-check.md` | 选线、判断 IP 是否可达、IP 公开属性查询、换 IP |
| `references/02-vps-xray-reality.md` | Debian 12 初始化、BBR、SSH 密钥、nftables、Xray REALITY |
| `references/03-openwrt-baseline.md` | 路由器只读体检清单 |
| `references/04-nikki-offline-install.md` | 离线安装 Nikki 与依赖 |
| `references/05-mihomo-profile.md` | 配置文件逐段讲解 + LuCI 设置 |
| `references/06-failclosed-killswitch.md` | TPROXY、防火墙断网保护、开机时序 |
| `references/07-client-hygiene.md` | 电脑、浏览器、双网卡、专用机 |
| `references/08-verification.md` | 五项验收 + 三项演练 |
| `references/09-troubleshooting.md` | 现象→原因→解决→验证 全表 |
| `references/10-github-references.md` | 项目引用与在线检测服务 |
| `references/11-prerequisites.md` | **前置要求**：VPS/软路由/客户端硬性条件、版本对照、10 分钟自检命令 |
| `references/12-ios-client.md` | **iPhone/iPad 接入**：OneXray 选型与导入、VPS 一机一 UUID、trace 验收 |
| `references/13-hardware-sizing.md` | **硬件选型**：面向 500Mbps 转发的 CPU/内存/硬盘/网卡三档建议 |
| `references/14-android-tablet-onexray.md` | **Android 设备接入**：按应用分流、智能路由、解锁自启、ADB 验收与回滚 |
| `references/15-commands-spec.md` | **三个快捷命令的规格**：`gateway-check` / `gateway-verify` / `gateway-drill` 的执行序列、判定表、退出码 |
| `templates/xray-server.json` | VPS 服务端配置模板 |
| `templates/nikki-main.yaml` | mihomo 配置模板 |
| `templates/firewall-killswitch.uci` | 防火墙断网保护模板 |
| `scripts/router-audit-readonly.sh` | 只读体检脚本（部分输出打码） |
| `scripts/verify-client.ps1` | 出口 IP / DNS / STUN / IPv6 检测；`-StunOnly` 只做 STUN 探测，`-ExpectedLoc` 指定 VPS 所在地区（UTF-8 带 BOM，兼容 PowerShell 5.1 与 7） |
| `scripts/reboot-drill.md` | 整机重启演练的详细步骤（崩溃与停用演练见 `references/08-verification.md` 第 6 节） |

---

## 9. 运行环境适配（DSH / Claude Code / 其他）

本 Skill 不依赖任何特定助手的专有功能，只需要"能执行命令"和"能 SSH"。

| 环境 | 能做什么 | 注意 |
|---|---|---|
| DSH（本地运行） | 在用户电脑上执行命令，经 SSH 操作路由器与 VPS | Skill 放在 `~/.dsh/skills/openwrt-reality-gateway/` |
| Claude Code（命令行/桌面/IDE） | 同上；Windows 上可用 PowerShell 或 Bash 工具 | Skill 放在 `~/.claude/skills/openwrt-reality-gateway/`，或以插件安装；插件另带 `gateway-check` / `gateway-verify` / `gateway-drill` 三个命令 |
| 云端聊天应用（无本地网络访问） | 只能讲解步骤、解读用户贴回的输出 | 明确告知用户命令需自行执行；不要假装已执行 |

通用做法：

- **定位文件**：脚本和模板用相对于本 `SKILL.md` 所在目录的路径（`scripts/…`、`templates/…`、`references/…`）。
- **Windows 上经 SSH 传脚本**：Windows PowerShell 5.1 会破坏命令参数里的双引号，脚本一律通过标准输入交给 `ssh … sh -s` 执行；二进制文件用 cmd 的重定向或 `scp -O`（路由器的 dropbear 不支持 SFTP 方式）。
- **密码**：通过交互输入，或运行时环境变量配合 `SSH_ASKPASS`；不落盘。优先使用 SSH 密钥。
- **会断网的操作**（重启 Nikki、改防火墙、演练）：先说明影响和回滚方式，得到用户明确同意后再执行。如果助手自身的联网也经过这台软路由，要提前告诉用户"执行期间我可能掉线"。

---

## 10. 命令标注约定

- 【只读】：不改任何状态，可以随时执行。
- 【会修改】：会写配置或重启服务，执行前必须备份。
- 【需用户确认】：会中断网络/服务，或影响全家上网，必须先得到用户明确同意。

---

## 11. 免责与边界

- 完整的法律声明与免责条款见同目录的 `DISCLAIMER.md`。
- 除标「未实测」的部分外，本文配置在上述实测版本上验证过；其他版本字段可能不同，不要直接照抄。测试中未观察到泄露，不等于任何环境下都不会泄露。
- 本 Skill 不提供任何服务器、节点、账号或订阅，不涉及账号注册与支付；各在线服务的使用需遵守各自条款与支持地区政策。
- 不承诺任何可用性：IP 不可达、线路变化、VPS 商家回收、服务方限制都是外部因素，Skill 只追求**出问题时不泄露**与**可快速恢复**。
