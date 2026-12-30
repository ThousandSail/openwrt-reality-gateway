# 14. Android 平板接入：OneXray「除所选应用外全部走 VPN」+ 解锁自启

> **目的**：让 Android 平板（不在软路由 LAN 下也能用）通过 OneXray 连接同一台 VPS：**国内 App 走直连，Chrome / 指定服务的 App / 其他非排除 App 默认走由 VPS 出口的 VPN**；并在重启解锁后自动连接。
> **前置**：已按阶段 2 搭好 Xray（`{{VPS_IP}}:443`、VLESS + REALITY + Vision）；已有 `{{VPS_IP}}`、`{{REALITY_PUBLIC_KEY}}`、`{{REALITY_SHORT_ID}}`、`{{REALITY_SNI}}`。
> **实测版本**：Android 平板（Android 17）+ OneXray Android **26.12.5**（Google Play，包名 `net.yuandev.onexray`）+ MacroDroid **6.3.6** + 服务端 Xray **26.11.9**。其他 Android 10+ 64 位设备可参考；各厂商的“自启动/后台管理”位置不同，未逐一实测。

---

## 14.1 先理解：这里有“两层分流”，不要混在一起

本方法不是 root，也不是系统级“所有流量都经过 VPN”。它组合了 Android 的 **应用级 VPN 分流** 与 OneXray 的 **规则路由**：

| 层级 | 设置 | 实际效果 |
|---|---|---|
| ① Android 应用范围（OneXray 的 `VPN 应用范围`） | **除所选应用外的所有应用** | 被选中的「不使用 VPN 的应用」完全绕过 VPN；其余所有 App 都进入 Android 的 VPN 接口 |
| ② OneXray 路由 | **智能路由（推荐）**，直连地区 **中国大陆** | 已进入 VPN 的 App，其**国内域名/国内 IP** 直连；**国外目标**才交给 VPS |
| ③ OneXray 隧道 | IPv6 **关闭**；隧道 DNS `8.8.8.8` | 避免本机 IPv6/DNS 绕过隧道 |
| ④ VPS 出站 | Xray `freedom` 的 `finalRules` 拦截 `geoip:cn` | VPS 不代拉国内目标；国内 CDN/站点不要被错误送进 VPS |

数据流：

```text
被排除的国内 App（不使用 VPN 的应用）
    └─> Wi-Fi / 移动网络直连（家宽或手机出口，不经过 OneXray）

未被排除的 App（Chrome、指定服务的 App、Play 商店等）
    └─> Android VpnService（tun0）
          └─> OneXray 智能路由
                ├─ 命中“中国大陆直连” ─> 本机网络直连（不经过 VPS）
                └─ 其他/国外目标 ─> VLESS + REALITY + Vision ─> VPS ─> 外网
```

> **关键：** `规则内直连` 在本方法中 = OneXray 智能路由对国内目标的直连；`规则外全局 VPN` = 所有未被排除的 App 默认都进 VPN，国外目标由唯一的 VPS 节点出。不要把 OneXray 路由改成「全部通过 VPN」（那样国内目标也会被送入 VPS），也不要把 VPN 应用范围改成「所有应用」（那样排除列表不生效）。
>
> **另一个关键：** OneXray 的「严格应用分流」只在「仅所选应用」模式下有意义；切到「除所选应用外」后它不参与分流。本文采用的模式是「除所选应用外」。

---

## 14.2 前置：给平板单独加 UUID，安装 OneXray

### 14.2.1 VPS 侧：一机一 UUID

按 **12.3** 的步骤给平板新增客户端 UUID，把其中的 `{{PHONE_UUID}}` 换成 `{{ANDROID_UUID}}`。简要顺序：

1. 【只读】查看 `/usr/local/etc/xray/config.json` 当前 `clients`；
2. 【会修改】【需用户确认】备份配置 → `xray uuid` 生成 `{{ANDROID_UUID}}` → 追加 `{"id":"{{ANDROID_UUID}}","flow":"xtls-rprx-vision"}`；
3. `xray run -test -c /usr/local/etc/xray/config.json` 通过后重启 `xray`；
4. 用 VPS 本机临时 Xray 客户端验证新 UUID 能返回 VPS 出口（方法见 12.3）；
5. 回滚用**完整备份文件名**，吊销只删对应 UUID 后重启。

### 14.2.2 安装 OneXray（Android）

- 官方应用名 **OneXray**，包名 **`net.yuandev.onexray`**；实测版本 **26.12.5**（Google Play）。
- 官方入口：<https://onexray.org/onexray-android/>；若 Google Play 不可用，可从官方 GitHub Release 获取 APK，**不要安装第三方修改版**。
- 打开后首次连接会请求系统 VPN 权限，选**允许**。
- 首次导入/连接时若系统弹出 **「允许访问本地网络中的设备和服务」**，选**允许**；这是 Android 的本地网络访问权限，不是把代理开放给局域网。

### 14.2.3 导入节点

复制节点链接（与本机 UUID、REALITY 参数对应）：

```text
vless://{{ANDROID_UUID}}@{{VPS_IP}}:443?encryption=none&flow=xtls-rprx-vision&security=reality&sni={{REALITY_SNI}}&fp=chrome&pbk={{REALITY_PUBLIC_KEY}}&sid={{REALITY_SHORT_ID}}&type=tcp&headerType=none#Android-OneXray
```

OneXray → 服务器 → 右上角 `+` → **从剪贴板导入**。如果解析失败，手动填：

| 字段 | 值 |
|---|---|
| 协议 | VLESS |
| 地址 / 端口 | `{{VPS_IP}}` / `443` |
| UUID | `{{ANDROID_UUID}}` |
| 加密 | none |
| 流控 | `xtls-rprx-vision` |
| 传输 | tcp（服务端 v26 中叫 raw） |
| 安全 | reality |
| SNI | `{{REALITY_SNI}}` |
| 公钥 | `{{REALITY_PUBLIC_KEY}}` |
| ShortId | `{{REALITY_SHORT_ID}}` |
| 指纹 | chrome |
| 允许不安全 | 关闭 |

> 节点链接等同密码；截图中不要露出 `vless://`、UUID、公钥、ShortId、VPS IP。

---

## 14.3 配置：应用范围 + 智能路由

### 14.3.1 先设路由（决定“规则内直连/规则外走 VPS”）

OneXray → **路由** → 选 **智能路由（推荐）**；确认 **直连地区 = 中国大陆**。不要选「全部通过 VPN」或把路由改成纯全局。

### 14.3.2 设置「除所选应用外」

OneXray → **VPN 隧道** → **Android 系统 VPN**：

1. `VPN 应用范围` → 选 **除所选应用外的所有应用**；
2. 点 **`不使用 VPN 的应用`** → 搜索并勾选国内 App；
3. 点右上角/底部 **完成**；
4. 回到上一页点 **保存并重新连接**；
5. 确认 VPN 状态为已连接。

这条路径要按当前 OneXray 版本界面为准；实测界面有“VPN 应用范围 / 不使用 VPN 的应用 / 保存并重新连接”。

**排除列表怎么选：**

- 只放需要“完全直连”的国内 App / 国内浏览器；被选中后它们不再进 VPN。
- 排除列表示例（按实际需要增减）：
  希望直连的本地 App（如视频、音乐、网盘、办公类），以及系统自带工具（时钟、日历、文件管理等）。
- **不要加入** Chrome、指定服务的 App 等需要走 VPS 的程序；否则它们会从本地网络直接出去。
- 示例中把 **Edge** 放入了排除列表（Edge 走本地直连）；指定服务用 Chrome（或指定服务的 App），不要用 Edge，以保持出口一致。
- 应用不在排除列表 → 默认进入 VPN；即使它在 VPN 内访问国内网站，OneXray 智能路由仍可能按中国大陆直连——这是第二层规则，不是漏洞。

> 仅所选应用模式与除所选应用模式**有各自独立的包含/排除列表**；切换模式不会自动把原来的列表搬过去。切到「除所选应用外」后，要重新检查「不使用 VPN 的应用」列表。

### 14.3.3 路由/隧道细节

- **智能路由当前实测开关**（OneXray 26.12.5）：直连地区 = `中国大陆`；`Google Play 走 VPN` = **关**；`局域网与私有地址直连` = 开；`Apple 服务直连` = 开；`Windows 服务直连` = 开；`阻止常见广告域名` = 关；接入节点数量 = 1；选路方式 = 轮询。按需调整，但改完都要重测 Chrome trace 与国内 App 直连。
- **IPv6**：VPN 隧道里设为 **关闭**（实测界面：`IPv6 已关闭`）。避免设备在 IPv6 可用时绕过隧道；若本来就没有 IPv6，也不必开启。
- **隧道 DNS**：实测用 `8.8.8.8`（界面显示）。不要把 DNS 指到会直连泄露的本地解析器。
- **Google Play 走 VPN**：实测最终保持 **关闭**。原因：VPS 的 `finalRules` 会拦截 `geoip:cn`，而 Play 的国内 CDN 域名可能被智能路由判为国内；若开关打开，Play 可能把下载流量送进 VPS 后卡住。保持关闭后，Play 的国内 CDN 直连，Google 国外 API 仍走 VPS。
- **智能路由不是应用排除的替代品**：排除列表控制“是否进入 VPN”；智能路由控制“进去之后国内直连还是国外走 VPS”。两者同时生效。

### 14.3.4 先做一次基础验收

在 **Chrome**（未排除）打开下面的地址：

```text
https://www.cloudflare.com/cdn-cgi/trace
```

期望：

| 字段 | 期望 |
|---|---|
| `ip` | `{{VPS_IP}}` |
| `loc` | `US` |
| `colo` | 你的落地机房代码（三字母，以你的线路为准） |
| `tls` | `TLSv1.3` |
| **`kex`** | **`X25519MLKEM768`** |

在排除列表里的浏览器（示例为**某国内浏览器**、**Edge**）打开 `https://api.ip.sb/ip`，应显示 **`{{HOME_PUBLIC_IP}}`（国内直连）**，而不是 `{{VPS_IP}}`。Chrome 仍应返回 VPS 出口。

> 实测：Chrome 返回 `{{VPS_IP}}`/`US`/`TLSv1.3`/`X25519MLKEM768`；某国内浏览器返回 `{{HOME_PUBLIC_IP}}`；Edge 加排除后同样返回国内出口。指定服务的页面/API 出口同样以上表为准。

---

## 14.4 开机自启与“尽可能不被杀”

### 14.4.1 先说明实测结论

在 Android 17 平板上，**系统「始终开启的 VPN」+ OneXray 没有成功在重启后自动拉起 VPN**：重启后系统显示 VPN 服务处于待启动、`app=null`，无 `tun0`，Chrome 直接显示国内 IP。最终方案是：

- **关闭/删除系统 Always-on VPN 设置**（避免与自动化争抢）；
- 用 **MacroDroid** 在 **设备解锁**时向 OneXray 的广播接收器发送 `START_VPN`；
- 让 OneXray 和 MacroDroid 都拥有自启动、后台、电池白名单。

> 这不是“开机瞬间就有 VPN”：Android 需要用户**至少解锁一次**；解锁后几秒内自动连接。开机前/首次解锁前不能保证自动连接。

### 14.4.2 开启 OneXray 外部自动化

OneXray → **VPN 隧道** → **Android 系统 VPN** → **外部自动化**：

1. 打开 `允许外部自动化`；
2. 点 `获取令牌` / `复制令牌`（不同版本文案可能不同）；
3. 记下下面这些广播参数（应用界面会显示）：

| 参数 | 值 |
|---|---|
| Target | Broadcast Receiver |
| Package | `net.yuandev.onexray` |
| Class | `net.yuandev.onexray.automation.VpnAutomationReceiver` |
| START action | `net.yuandev.onexray.action.START_VPN` |
| STOP action | `net.yuandev.onexray.action.STOP_VPN` |
| Extra | key `token`（String）= `{{ONEXRAY_TOKEN}}` |

> 令牌能控制 VPN，等同密码；不写入 Skill、截图、聊天记录。泄露后在 OneXray 里重置令牌。

### 14.4.3 MacroDroid 安装与宏配置

1. Google Play 安装 **MacroDroid**（包名 `com.arlosoft.macrodroid`，实测 **6.3.6**）。
2. 允许通知（若系统询问）；不要给不必要的权限。
3. 系统设置里给 **MacroDroid** 和 **OneXray**：
   - 允许自启动 / 后台活动；
   - 电池/耗电管理设为 **允许后台运行**（不同品牌路径不同，可在设置中搜索“自启动 / 后台 / 耗电管理”）；
   - 最近任务中锁定 MacroDroid（可选）。
4. MacroDroid → 添加宏，名字如 `OneXray AutoStart`：
   - **触发器（Trigger）**：设备事件 → **设备已解锁**（Device Unlocked）；
   - **动作（Action）**：发送 Intent（Send Intent）：
     - Target：**Broadcast Receiver**
     - Action：`net.yuandev.onexray.action.START_VPN`
     - Package：`net.yuandev.onexray`
     - Class：`net.yuandev.onexray.automation.VpnAutomationReceiver`
     - Extra：key `token`，value 粘贴 `{{ONEXRAY_TOKEN}}`
     - 不要填 Data / MIME / Flags；
   - 约束：无；
   - 保存并启用。
5. 测试：在 OneXray 里断开 VPN → 回到 MacroDroid → 打开该宏 → 点「测试动作/测试宏」；等待几秒，应看到 OneXray 自动变成已连接。
6. 重启验证：
   - 平板重启 → 解锁一次 → 等待 5–10 秒；
   - 检查 OneXray 或 `adb shell dumpsys connectivity | grep "VPN CONNECTED"`；
   - 打开 Chrome 重新访问 `www.cloudflare.com/cdn-cgi/trace`，确认出口还是 `{{VPS_IP}}`。
7. 如果系统中有旧的「始终开启 VPN」设置，进入系统 VPN 设置关闭它；也可用 ADB 检查（修改前确认没有其他 VPN 需要保留）：

```bash
adb shell settings get secure always_on_vpn_app
# 如果返回 net.yuandev.onexray 且你决定改用 MacroDroid，再执行：
adb shell settings delete secure always_on_vpn_app
adb shell settings delete secure always_on_vpn_lockdown
adb shell settings delete secure always_on_vpn_lockdown_whitelist
```

### 14.4.4 “防杀”的边界

- 能做的：自启动、后台无限制、Doze 白名单、避免手动 force-stop；实测系统白名单包含 MacroDroid 和 OneXray。
- 不能承诺：厂商省电策略、系统更新或用户手动“强行停止”仍可能杀掉应用；本方案只在**下一次设备解锁**时再次触发，不是绝对保活。
- `MacroDroid` 实测用的是免费版（界面提示试用/免费限制）；长期使用请确认许可或改用 Tasker 等支持发送 Broadcast Intent 的自动化工具，动作参数不变。
- OneXray 的「应用启动后连接」可同时开启，但它不等于开机自启；开机自启由上面的解锁广播负责。

---

## 14.5 可选：通用隐私设置

与 VPN 是否正常无关，按个人需要取舍，均在系统设置中操作：

- 不需要时关闭系统定位。
- 在定位相关设置中关闭 Wi‑Fi 扫描和蓝牙扫描。
- 在权限管理中逐个检查 App 的定位权限，只保留确实需要的（如地图、导航、打车）。
- 需要恢复时，在同一位置重新打开即可。

---

## 14.6 用 ADB 无线调试配置/验收（可选）

需要用户先在平板开启 **开发者选项 → 无线调试**，并保持解锁。无线调试端口每次重启会变化，重启后要重新开启/配对。

```bash
# 1) 配对（配对端口与连接端口可能不同；两者以屏幕显示为准）
adb pair {{ANDROID_LAN_IP}}:{{PAIRING_PORT}} {{PAIRING_CODE}}

# 2) 让 adb 发现 mDNS 上的连接端口（或使用屏幕显示的“IP 地址和端口”）
adb mdns services
adb connect {{ANDROID_LAN_IP}}:{{ADB_PORT}}
adb devices -l

# 3) 绑定设备后执行只读检查
adb -s {{ANDROID_LAN_IP}}:{{ADB_PORT}} shell dumpsys connectivity | grep -E 'VPN CONNECTED|net.yuandev.onexray'
adb -s {{ANDROID_LAN_IP}}:{{ADB_PORT}} shell pidof net.yuandev.onexray
adb -s {{ANDROID_LAN_IP}}:{{ADB_PORT}} shell dumpsys deviceidle whitelist | grep -E 'onexray|macrodroid'
```

- 不要用 ADB 操作银行/支付类 App；本文只用于系统设置、权限和验收。
- 重启后常见现象：`adb devices` 为空、原来的端口不通。先让用户**解锁并重开无线调试**，再重新 `pair`/`connect`；不要盲扫端口或尝试绕过锁屏。
- 控制机需要 `adb`；Windows 下可用 `platform-tools` 的 `adb.exe`，临时目录放在工作区内即可。

---

## 14.7 常见问题速查

| 现象 | 原因 | 处理 |
|---|---|---|
| 连接成功但 Chrome 显示国内 IP | Chrome/当前浏览器被放进「不使用 VPN 的应用」；或在「仅所选应用」模式 | 确认模式是「除所选应用外」，把 Chrome 从排除列表移除，保存并重新连接 |
| 排除的 App 仍走 VPS | 改完列表没保存/没重新连接；或看错模式 | 完成选择 → 保存并重新连接；核对当前模式 |
| Play 商店下载卡住 | `Google Play 走 VPN` 打开，Play 的国内 CDN 被送入 VPS，被 `finalRules` 的 `geoip:cn` 拦截 | 关闭「Google Play 走 VPN」；保留智能路由；再测 |
| 重启后 Chrome 显示国内 IP | 没有解锁触发，或 MacroDroid 被后台限制/宏没启用；旧 Always-on 与自动化冲突 | 解锁等 5–10 秒；检查 MacroDroid 自启动/电池/Doze 白名单；删除系统 Always-on |
| 重启后 ADB 连不上 | 无线调试重启默认关闭，连接端口变化 | 让用户在平板上重新开启无线调试，重新配对/连接 |
| 连上但所有网页打不开 | 客户端内核不发送 `X25519MLKEM768`，被 REALITY 降级到伪装站 | 确认用的是 OneXray（Xray 内核）且 trace 有 `kex=X25519MLKEM768` |
| 首次连接出现「允许访问本地网络中的设备和服务」 | Android 本地网络访问权限弹窗 | 允许；拒绝后可能无法访问局域网相关服务 |
| MacroDroid 测试成功，重启后不连 | 设备尚未解锁；或宏只在“解锁”时触发 | 解锁后等待；确认 Trigger = 设备已解锁、动作字段/令牌正确 |
| 误用 Edge 打开指定服务 | Edge 被排除，出口是国内 | 用 Chrome 或从排除列表移除 Edge；不要把两者混用 |

---

## 14.8 回滚

1. **停用自启**：MacroDroid 停用/删除 `OneXray AutoStart`；OneXray → 外部自动化关闭并重置令牌。
2. **恢复 VPN 应用范围**：OneXray → VPN 隧道 → Android 系统 VPN → 改回「仅所选应用」或「所有应用」；保存并重新连接。原来的包含列表仍在（与排除列表分开保存），若有需要再检查。
3. **系统设置**：如原来启用了「始终开启 VPN」，可在系统 VPN 设置中重新开启 OneXray；若不再需要，保持关闭。
4. **移除节点**：VPS 上删掉 `{{ANDROID_UUID}}` 条目 → `xray run -test` → 重启 Xray；回滚配置用完整备份文件。
5. **卸载 OneXray**：Android 会移除其 VPN 配置；不要忘记同时删除 MacroDroid 宏并清理系统自启/电池设置。

---

## 14.9 一页执行顺序

| 步骤 | 操作 | 完成标志 |
|---|---|---|
| 0 | 确认阶段 2 的 VPS 可用 | `{{VPS_IP}}:443` 从平板当前网络可达（能通过 OneXray 连上） |
| 1 | VPS 增加 `{{ANDROID_UUID}}`（参考 12.3） | `xray run -test` 通过；临时客户端返回 VPS 出口 |
| 2 | 安装 OneXray（26.12.5）并导入节点 | 出现节点；VPN 权限已允许 |
| 3 | 路由 = 智能路由，直连地区 = 中国大陆 | 设置页显示智能路由 |
| 4 | VPN 应用范围 = 除所选应用外；选国内 App 排除 | 保存并重新连接；VPN 已连接 |
| 5 | Chrome trace + 排除 App IP 验证 | Chrome `ip={{VPS_IP}} loc=US kex=X25519MLKEM768`；排除 App 显示国内 IP |
| 6 | 开启外部自动化，MacroDroid 创建解锁宏 | 断开后“测试宏”能自动连上 |
| 7 | 自启动/电池/Doze 权限 | 两个 App 均在白名单，电池无限制 |
| 8 | 重启 → 解锁 → 等待 → 重测 trace | 解锁后自动连接；Chrome 仍为 US |

---

## 14.10 参考链接

- OneXray Android 官方页面：<https://onexray.org/onexray-android/>
- OneXray 官方站点：<https://onexray.org/>
- MacroDroid（官网）：<https://www.macrodroid.com/>（Google Play 包名 `com.arlosoft.macrodroid`）

> 本页所有 `{{...}}` 都是占位符；交付前跑脱敏扫描。不要把真实 UUID、公钥、ShortId、VPS IP、`{{ONEXRAY_TOKEN}}`、MacroDroid 令牌写进 Skill。
