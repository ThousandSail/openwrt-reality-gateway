# CHECKLIST —— 从空 VPS 到"可验收的专用出口"

> 用法：从上往下逐项勾。**每一项的"完成标准"都必须能实测**，不能只凭"看起来正常"。
> 阶段 0 不完成，后面全是白费。所有 `{{...}}` 换成你自己的值。

---

## 阶段 0 · 准备（占位符从哪来）

| 占位符 | 含义 | 从哪获得 | 完成 |
|---|---|---|---|
| `{{VPS_IP}}` | VPS 公网 IPv4 | 商家面板 | [ ] |
| `{{VPS_OLD_IP}}` | 不可用的旧 IP（如有） | 商家面板/工单 | [ ] |
| `{{VPS_SSH_PORT}}` | SSH 端口 | 商家面板（默认 22） | [ ] |
| `{{VPS_ROOT_PASSWORD}}` | root 初始密码 | 商家邮件/面板 | [ ] |
| `{{SSH_PUBLIC_KEY}}` | 电脑公钥 | `type %USERPROFILE%\.ssh\id_ed25519.pub`（Win）/`cat ~/.ssh/id_ed25519.pub`（Mac） | [ ] |
| `{{XRAY_UUID}}` | VLESS UUID | VPS 上 `xray uuid` | [ ] |
| `{{REALITY_PRIVATE_KEY}}` | REALITY 私钥 | `xray x25519` 输出的 PrivateKey | [ ] |
| `{{REALITY_PUBLIC_KEY}}` | REALITY 公钥 | `xray x25519` 输出的 Password | [ ] |
| `{{REALITY_SHORT_ID}}` | shortId | `openssl rand -hex 8` | [ ] |
| `{{REALITY_SNI}}` | 伪装域名 | RealiTLScanner 扫出来的候选 | [ ] |
| `{{ROUTER_LAN_IP}}` | 软路由 LAN 地址 | LuCI 网络→接口；默认 192.168.x.1 | [ ] |
| `{{ROUTER_ROOT_PASSWORD}}` | 软路由 root 密码 | 固件默认/自己设的 | [ ] |
| `{{NIKKI_API_SECRET}}` | 面板密钥 | `uci set nikki.mixin.api_secret='...'` 自己设 | [ ] |
| `{{NIKKI_PROXY_USER}}/{{NIKKI_PROXY_PASS}}` | 代理端口账号（不是面板账号） | `uci set nikki.mixin.authentication='1'`，再 `uci set nikki.@authentication[0].username='...'`、`uci set nikki.@authentication[0].password='...'` | [ ] |
| `{{THIRD_PARTY_SUB_URL}}` | 第三方订阅（可选） | 订阅提供方后台 | [ ] |
| `{{HOME_PUBLIC_IP}}` | 家宽公网 IP | `curl https://ipinfo.io/ip`（不挂代理时） | [ ] |
| `{{PC_WIRED_IP}}` | 专用机有线 IP | `ipconfig`（DHCP 或静态都行） | [ ] |
| `{{UPSTREAM_ROUTER_IP}}` | 光猫与软路由之间的上级路由 | 上级路由管理页 | [ ] |
| `{{ONT_IP}}` | 光猫管理地址 | 光猫背面标签 | [ ] |
| `{{DEBUG_PC_NAME}}` | 调试机名称（双出口那台） | 本机名 | [ ] |
| `{{WIFI_SSID}}` | 应急 WiFi 名称 | 手机热点/家里 WiFi | [ ] |
| `{{USER_DOMAIN}}` | 你的域名（可选） | 域名商 | [ ] |
| `{{PHONE_UUID}}` | 手机专用 UUID（阶段 11，可选） | VPS 上 `xray uuid` | [ ] |

**阶段完成标准：** 上表所有"必填"项都有值，且 `{{VPS_IP}}` 是**已验证从家里能通的** IP。

> 还要先过一遍 `references/11-prerequisites.md` 的 §6 自检：VPS 是 x86_64/Debian 12/KVM/root，路由器是官方 OpenWrt 24.10.x（`fw4` + `opkg`），客户端有 PowerShell 5.1 + `curl.exe`。**任何一项不满足，先解决再往下走。**

- [ ] 软路由硬件满足目标代理带宽：500Mbps 场景按 `references/13-hardware-sizing.md` 选型（推荐 N100/N150 + 4GB + 64GB SSD + 双 2.5G；最低见 §1），并已按 §4 只读自检确认 `aes` 标志、内存、磁盘、网卡速率

---

## 阶段 1 · 选线路

- [ ] 晚高峰（20:00–22:00）对候选 IP 做 100 次 ping，丢包 0
- [ ] `tracert {{VPS_IP}}` 只能看去程（参考：国内骨干 → 落地运营商）；回程要在 VPS 上 `mtr {{HOME_PUBLIC_IP}}` 回家宽 IP 才能确认是否走优化回程线路
- [ ] 平均延迟可接受（参考：150–220ms）
- [ ] 判定不可达：**TCP 22 和 443 全部超时 + 同网段邻居 IP 正常 + 路由追踪止于国内骨干**（ping 可能通、也可能不通，不能只看 ping，也不能只看 tracert 中途无响应）
- [ ] （可选）按 `references/01-line-and-ip-check.md` 第 3 节查询并记录 IP 的公开属性（ASN、归属、类型），留作排障对照

**完成标准：** 选到一个"现在能通、计划在用的时段也能通"的 IP。

---

## 阶段 2 · VPS 基础与 Xray

- [ ] `apt update && apt -y full-upgrade` 成功
- [ ] BBR 已开：`sysctl net.ipv4.tcp_congestion_control` = `bbr`
- [ ] SSH 密钥可用（新开一个窗口能免密登录）
- [ ] Xray 26.x 安装脚本成功，`xray version` 正常
- [ ] `XRAY_UUID` / 私钥 / 公钥 / shortId 已生成并记录
- [ ] `{{REALITY_SNI}}` 满足：TLS 1.3 + h2、无 Cloudflare、国内可直连
- [ ] `/usr/local/etc/xray/config.json` 包含 `target`（不是 `dest`）、`network: raw`
- [ ] `xray run -test -c ...` 通过
- [ ] 本机自连一次成功（`curl --resolve` 或客户端）

**完成标准：** 本机能通过 `{{VPS_IP}}:443` + 客户端配置访问外网，日志无报错。

---

## 阶段 3–4 · 路由器体检与离线安装（对应 SKILL 阶段 3–4）

- [ ] 固件版本 24.10.x，架构 x86_64（`opkg print-architecture` 含 x86_64）
- [ ] DHCP 地址池、LAN 地址、默认网关已确认
- [ ] GitHub 无法从路由器直连（预期）
- [ ] 从 GitHub Release 或镜像站拿到 `nikki_x86_64-openwrt-24.10.tar.gz`，大小 > 30MB（不是 0 字节）
- [ ] 依赖全部由官方源装好（ca-bundle curl yq ip-full kmod...）
- [ ] `opkg install` 离线包成功，`ls /etc/nikki` 与 `ls /usr/libexec/mihomo` 存在
- [ ] LuCI 中出现「服务 → Nikki」
- [ ] `uci set nikki.config.enabled=1`，`/etc/init.d/nikki enable`

**完成标准：** 服务能启动、`pidof mihomo` 有输出、面板能打开。

---

## 阶段 5 · 配置

- [ ] `main.yaml` 的节点参数与 VPS 侧完全一致（UUID/公钥/shortId/SNI）
- [ ] 节点里有 `support-x25519mlkem768: true`（本项目实测 Xray 26.11.9 + mihomo 1.19.32 必须开；以服务端 Xray 版本为准，升降级后复测）
- [ ] 分组：`Dedicated` 只放 `US-VPS`；`Global` 放 `[US-VPS, DIRECT]`
- [ ] DNS：`nameserver` 是海外 DoH 带 `#Global`；`nameserver-policy` 把 `geosite:cn,private` 指回国内；`direct-nameserver` 已写
- [ ] 规则顺序：VPS 直连 → QUIC 拒 → `Dedicated` 组 → 内网/国内直连 → geolocation-!cn → 兜底
- [ ] `mihomo -t` 干跑通过
- [ ] 重启 Nikki 后，`/configs` 里 `mode=rule`，`/proxies` 里 `GLOBAL`/`Global`/`Dedicated` 都等于 `US-VPS`

**完成标准：** 电脑上 `curl --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace` 显示 `ip={{VPS_IP}} loc=US`，且国内网站正常。

---

## 阶段 6 · 断网保护与 UDP

- [ ] `udp_mode=tproxy`，`ip route show table 80` 有 `local default dev lo`
- [ ] 防火墙 4 条规则（allow 192/10/172 + reject）全部 `proto='all'`，且用**命名 section**（如 `firewall.ks_allow_192=rule`、`firewall.ks_block=rule`），回滚时 `uci delete firewall.ks_block` 即可
- [ ] `fw4 print` 里 `forward_lan` 的 reject 在 `accept_to_wan` 之前
- [ ] 停 Nikki：电脑外网失败、`ping {{UPSTREAM_ROUTER_IP}}` 通、`ping 8.8.8.8` 被拒
- [ ] 停 Nikki：`nslookup <指定服务的域名> {{ROUTER_LAN_IP}}` 返回 NXDOMAIN（如已配 dnsmasq；应覆盖 `Dedicated` 组里的全部域名）
- [ ] 启动 Nikki：出口恢复 US

**完成标准：** 代理停了，电脑不能上网，也观察不到家宽 IP 出现。

---

## 阶段 7 · 客户端卫生

- [ ] 专用机只接有线上网，WiFi 网卡禁用或已删掉所有保存的 WiFi
- [ ] 不连手机热点
- [ ] Windows 关闭 IPv6
- [ ] Chrome：安全 DNS 关闭、不用 QUIC、不装额外代理插件
- [ ] 系统代理未启用、无其他 VPN/代理软件
- [ ] `verify-client.ps1` 全部 PASS

**完成标准：** 专用机所有测试都只看到 `{{VPS_IP}}`。

---

## 阶段 8 · 演练与验收

- [ ] 重启演练：`ubus call system reboot`，30 次探测无 CN/家宽 IP
- [ ] 崩溃演练：`kill -9` mihomo，STUN 超时（不是家宽 IP），自动恢复
- [ ] 停用演练：`/etc/init.d/nikki stop`，外网全拒，恢复后正常
- [ ] 三组 DNS 测试只剩美国
- [ ] 查 IP 网站（browserleaks / whatismyip）若显示家宽 IP，确认是命中 `GEOSITE,cn`（非泄露）；出口以 `https://www.cloudflare.com/cdn-cgi/trace` 为准

**完成标准：** 全部通过。

> 可选阶段 9（接入第三方订阅）和 10（加固）没有单独的清单，按 `SKILL.md` 第 5 节和对应参考文档执行。

---

## 阶段 11（可选）· iOS 手机接入（iPhone / iPad）

> 完整步骤见 `references/12-ios-client.md`。实测：iPhone（iOS 27）+ OneXray 26.11.7 + Xray 26.11.9 服务端。

- [ ] 已安装 **OneXray**（发布者 Yuan Dev LLC，Xray 内核）或 Happ；**没有**装 Shadowrocket / sing-box 系
- [ ] VPS 上为手机单独生成 UUID 并加入 `clients`，`xray run -test` 通过、`systemctl is-active xray` 为 active、443 在监听
- [ ] 已用 VPS 本机临时 Xray 客户端验证新 UUID（返回 `ip={{VPS_IP}}`、`loc=US`）
- [ ] 手机端导入节点（剪贴板导入；失败则手动添加）
- [ ] 连上后 `www.cloudflare.com/cdn-cgi/trace`：`ip={{VPS_IP}}`、`loc=US`、**`kex=X25519MLKEM768`**
- [ ] 已关闭 iCloud 私人中继
- [ ] 隐私确认：节点链接未截图外发；知道吊销方式（删 `{{PHONE_UUID}}` → 重启 xray）

---

## 阶段 12（可选）· Android 平板接入（OneXray 分流 + 解锁自启）

> 完整步骤见 `references/14-android-tablet-onexray.md`。实测：Android 平板（Android 17）+ OneXray Android 26.12.5 + MacroDroid 6.3.6；服务端 Xray 26.11.9。

- [ ] VPS 上为平板单独增加 `{{ANDROID_UUID}}`，`xray run -test` 通过；用临时客户端验证后返回 `ip={{VPS_IP}}`、`loc=US`
- [ ] 已安装 OneXray Android（包名 `net.yuandev.onexray`，实测 26.12.5），允许 VPN；首次「允许访问本地网络中的设备和服务」已允许
- [ ] 节点已导入：VLESS + `xtls-rprx-vision` + REALITY + `{{REALITY_SNI}}` + `{{REALITY_PUBLIC_KEY}}` + `{{REALITY_SHORT_ID}}`
- [ ] OneXray 路由 = **智能路由（推荐）**，直连地区 = **中国大陆**；未改成「全部通过 VPN」
- [ ] OneXray → VPN 隧道 → Android 系统 VPN：应用范围 = **除所选应用外的所有应用**
- [ ] 「不使用 VPN 的应用」只勾选需要直连的国内 App / 国内浏览器（示例含 Edge）；Chrome 和其他需要走专用出口的 App 未被排除
- [ ] 已点「保存并重新连接」；隧道 IPv6 已关闭；Google Play 走 VPN 已关闭（VPS 拦截 `geoip:cn` 时）
- [ ] Chrome 打开 `www.cloudflare.com/cdn-cgi/trace`：`ip={{VPS_IP}}`、`loc=US`、`kex=X25519MLKEM768`；排除的浏览器（如某国内浏览器/Edge）显示国内直连 IP
- [ ] OneXray → Android 系统 VPN → 外部自动化已开启；令牌只保存在运行时/密码输入，不截图、不写入文档
- [ ] MacroDroid 宏已启用：触发器 = 设备已解锁；动作 = Broadcast Receiver；Action `net.yuandev.onexray.action.START_VPN`；Package `net.yuandev.onexray`；Class `net.yuandev.onexray.automation.VpnAutomationReceiver`；Extra `token`（String）
- [ ] OneXray 与 MacroDroid：允许自启动、电池/耗电管理为允许后台；Doze 白名单已包含；系统旧「始终开启 VPN」已关闭（避免冲突）
- [ ] 重启 → 解锁一次 → 等待 5–10 秒：OneXray 自动连接，Chrome trace 仍为 VPS 出口；无线调试重启后需重新开启/配对
- [ ] （可选）按 `references/14-android-tablet-onexray.md` 的通用隐私设置检查系统定位与扫描开关

---

## 验收总表（交付前逐项打勾）

| # | 项目 | 判定方法 |
|---|---|---|
| 1 | 专用出口是 VPS | `curl https://www.cloudflare.com/cdn-cgi/trace` → `ip={{VPS_IP}} loc=US` |
| 2 | DNS 不泄露 | bash.ws 三组测试只显示美国解析器 |
| 3 | UDP 不泄露 | STUN 返回 `{{VPS_IP}}`，无 IPv6 |
| 4 | 面板状态正确 | `mode=rule`；`GLOBAL`/`Global`/`Dedicated` 都是 `US-VPS` |
| 5 | 断网保护生效 | 4 条规则 `proto all`，reject 在 `jump accept_to_wan` 之前；停 Nikki 后外网全拒 |
| 6 | 三种异常不泄露 | 重启 / kill -9 / 停用，均无 CN 或家宽 IP |
| 7 | 专用机干净 | 只有有线、WiFi 关/删、浏览器安全 DNS 关、无其他代理 |
| 8 | 手机可独立接入（可选） | iPhone 连 OneXray 后 `www.cloudflare.com/cdn-cgi/trace` → `ip={{VPS_IP}} loc=US` 且 `kex=X25519MLKEM768` |
| 9 | 手机凭据可独立吊销（可选） | 删除 `{{PHONE_UUID}}` 后重启 xray，家里软路由仍正常 |
| 10 | Android 平板分流正确（可选） | OneXray 为「除所选应用外」+ 智能路由；Chrome 等未排除的 App 默认走 VPS，排除的国内 App 直连；Chrome trace `ip={{VPS_IP}} loc=US kex=X25519MLKEM768` |
| 11 | Android 解锁自启（可选） | 重启→解锁后 OneXray 自动连接；MacroDroid 宏、外部自动化、自启动/电池/Doze 权限就绪 |

---

## 常见"看起来通过其实没通过"

- [ ] 只用 `ping` 判断 IP 是否可达（应该同时看 22/80/443 和 tracert）
- [ ] 只用 `curl` 判断代理可用（应该再用 STUN 看 UDP）
- [ ] 只测 TCP 就宣布"崩溃自愈安全"（UDP 可能正在从家宽出去）
- [ ] 双网卡电脑测出"CN 泄露"就改配置（先绑定网卡排除 WiFi）
- [ ] 改完没备份，出问题只能重装
- [ ] 面板点了「全局」还以为在走规则
- [ ] 用 `browserleaks.com` / `whatismyip.com` 的「Your Remote IP」判断出口（这两个域名被规则库收进国内名单，会直连显示家宽 IP；不代表泄露）
