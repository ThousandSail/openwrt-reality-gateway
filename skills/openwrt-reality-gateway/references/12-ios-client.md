# 12. 手机端接入：iPhone / iPad 用 OneXray 连 VPS

> **目的**：让 iPhone/iPad 也走这台 VPS，手机在外网时也使用同一个专用出口，并与家里软路由互不影响。
> **前置**：阶段 2 已拿到 `{{VPS_IP}}`、`{{XRAY_UUID}}`、`{{REALITY_PUBLIC_KEY}}`、`{{REALITY_SHORT_ID}}`、`{{REALITY_SNI}}`；443 已放行（阶段 2）。
> **实测版本**：iPhone（iOS 27）+ OneXray 26.11.7（App Store）+ Xray 26.11.9 服务端。
>
> **Android 平板/手机**：使用 OneXray「除所选应用外全部走 VPN」+ MacroDroid 解锁自启，见 `references/14-android-tablet-onexray.md`。

---

## 12.1 为什么必须是 Xray 内核客户端（先看这条）

2026-09-08 REALITY 上游提交 [`8cdf7bf`](https://github.com/XTLS/REALITY/commit/8cdf7bf9c7f09cb9814bf08c3eb877f68b85fba8) 之后，**服务端（Xray 26.9.8+）会拒绝不带 `X25519MLKEM768` key share 的 ClientHello**。被拒的客户端不会收到错误——REALITY 把连接转给伪装站，于是表现为"**显示已连接，但所有网页打不开**"，很容易误判成 VPS 坏了。

实测对照（同一台 26.11.9 服务端、同一组参数）：

| 客户端 / 内核 | 结果 | 说明 |
|---|---|---|
| **OneXray（Xray-core 内核）** | ✅ 通 | trace 里出现 `kex=X25519MLKEM768` |
| mihomo / Clash Verge / Clash Meta | ⚠️ 需加参数 | `reality-opts.support-x25519mlkem768: true`（见 05 §2.4） |
| Shadowrocket 2.2.92 | ❌ 失败 | 相关问题未修 |
| sing-box 1.12–1.15 / Karing / Hiddify | ❌ 失败 | [SagerNet/sing-box#4520](https://github.com/SagerNet/sing-box/issues/4520) 未修 |
| Quantumult X | ❌ 不支持 REALITY | 官方长期未支持 |

**结论：安卓/Windows 可用 mihomo 系（记得加那个 flag），iOS 首选 Xray 内核的 OneXray。**

---

## 12.2 iOS 客户端选型

| App | 内核 | 对 Xray 26.9.8+ | 授权 | 说明 |
|---|---|---|---|---|
| **OneXray**（Yuan Dev LLC，id6745748773） | Xray-core | ✅ | GPL-3.0，免费 | **推荐**，节点链接直接导入 |
| Happ - Proxy Utility（Flyfrog LLC） | Xray-core | ✅ | 闭源，免费 | 界面友好，有本地 SOCKS 安全争议 |
| INCY / V2Box / Streisand | Xray 系 | 大概率 ✅ | 闭源 | 备选 |
| Shadowrocket | 闭源 | ❌ | 付费 | 不要装 |
| sing-box MT / Karing / Hiddify | sing-box | ❌ | 开源 | 不要装 |

> 若所在地区的应用商店没有该应用，请遵循应用商店的条款自行处理。

---

## 12.3 VPS 侧：给手机单独加一个 UUID（推荐）

多设备共用一个 UUID 也能连，但**每台设备一个 UUID** 便于吊销（手机丢了只删那一条），也不影响家里软路由。

【只读】确认当前客户端列表：

```bash
python3 - <<'PY'
import json
c=json.load(open('/usr/local/etc/xray/config.json'))
print([(x['id'], x.get('flow')) for x in c['inbounds'][0]['settings']['clients']])
PY
```

【会修改】【需用户确认】新增手机 UUID（先备份、再改、再校验、最后重启）：

```bash
CFG=/usr/local/etc/xray/config.json
cp -a "$CFG" "$CFG.bak-$(date +%Y%m%d-%H%M%S)"     # 备份，写确切文件名
NEW=$(xray uuid)                                     # 生成手机专用 UUID
python3 - "$CFG" "$NEW" <<'PY'
import json,sys
p,u=sys.argv[1],sys.argv[2]
c=json.load(open(p))
cl=c['inbounds'][0]['settings']['clients']
cl.append({"id":u,"flow":"xtls-rprx-vision"})
json.dump(c,open(p,'w'),indent=2,ensure_ascii=False)
print("added",u)
PY
xray run -test -c "$CFG"                             # 必须 Configuration OK
systemctl restart xray && sleep 3
systemctl is-active xray                              # active
ss -lntp | grep ':443 '                               # xray 在监听
```

**验证新 UUID 真的能用**（在 VPS 本机起一个临时 Xray 客户端，测完杀掉）：

```bash
cat > /tmp/ctest.json <<'JSON'
{"log":{"loglevel":"warning"},
 "inbounds":[{"listen":"127.0.0.1","port":10899,"protocol":"socks","settings":{"udp":false}}],
 "outbounds":[{"protocol":"vless",
   "settings":{"vnext":[{"address":"127.0.0.1","port":443,"users":[{"id":"{{PHONE_UUID}}","encryption":"none","flow":"xtls-rprx-vision"}]}]},
   "streamSettings":{"network":"raw","security":"reality",
     "realitySettings":{"serverName":"{{REALITY_SNI}}","fingerprint":"chrome","publicKey":"{{REALITY_PUBLIC_KEY}}","shortId":"{{REALITY_SHORT_ID}}"}}}]}
JSON
nohup xray run -c /tmp/ctest.json >/tmp/ctest.log 2>&1 & sleep 2
curl -s --max-time 20 -x socks5h://127.0.0.1:10899 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(ip|loc)='
pkill -f '/tmp/ctest.json'
rm -f /tmp/ctest.json /tmp/ctest.log   # 临时配置里有 UUID，测完删除
```

期望输出 `ip={{VPS_IP}}`、`loc=US`。

**回滚**：`cp /usr/local/etc/xray/config.json.bak-<确切时间戳> /usr/local/etc/xray/config.json && systemctl restart xray`。

**吊销手机**：删掉对应 `{"id": ...}` 条目后重启 xray，其余设备不受影响。

---

## 12.4 导入节点到 OneXray

### 方式一：剪贴板导入（推荐）

1. 复制节点链接（`vless://` 开头）：

   ```
   vless://{{PHONE_UUID}}@{{VPS_IP}}:443?encryption=none&flow=xtls-rprx-vision&security=reality&sni={{REALITY_SNI}}&fp=chrome&pbk={{REALITY_PUBLIC_KEY}}&sid={{REALITY_SHORT_ID}}&type=tcp&headerType=none#IPhone
   ```

2. OneXray → 右上角 `+` → **从剪贴板导入**
3. 列表出现节点 → 选中 → 连接
4. 首次弹「添加 VPN 配置」→ **允许**

### 方式二：手动添加（剪贴板解析失败时）

| 字段 | 值 |
|---|---|
| 协议 | VLESS |
| 地址 / 端口 | `{{VPS_IP}}` / `443` |
| UUID | `{{PHONE_UUID}}` |
| 加密 | none |
| 流控 | `xtls-rprx-vision` |
| 传输 | tcp（服务端 v26 里叫 raw） |
| 安全 | reality |
| SNI | `{{REALITY_SNI}}` |
| 公钥 | `{{REALITY_PUBLIC_KEY}}` |
| ShortId | `{{REALITY_SHORT_ID}}` |
| 指纹 | chrome |
| 允许不安全 | 关 |

**不要选「从订阅链接导入」**——那是给 `https://` 开头的第三方订阅用的；单条 `vless://` 用剪贴板或手动。

---

## 12.5 验收：trace 每一行都要对

连上后在 Safari（或 Chrome iOS）打开 `https://www.cloudflare.com/cdn-cgi/trace`，对照：

| 字段 | 期望 | 说明 |
|---|---|---|
| `ip` | `{{VPS_IP}}` | 出口是 VPS |
| `loc` | `US` | 与 VPS 所在地一致 |
| `colo` | 任意 | 一般为你选的线路落地 |
| `tls` | `TLSv1.3` | 正常 |
| **`kex`** | **`X25519MLKEM768`** | **最关键**：证明客户端发了 MLKEM key share；缺这行或为 `X25519` → 客户端内核不对 |
| `warp` / `gateway` / `rbi` | `off` | 没有 CF 代理/私人中继干扰 |

再跑一遍 `scripts/verify-client.ps1` 的等价检查（手机端可看：DNS 无国内解析器、无 WebRTC 泄露）。

---

## 12.6 iOS 使用注意

1. **同时只能开一个 VPN**：OneXray 和其他代理 App 会互相顶掉。
2. **关 iCloud 私人中继**：设置 → Apple ID → iCloud → 私人中继 → 关闭（与 VPN 冲突）。
3. **先连 VPN 再开应用**：需要走专用出口的应用应在 VPN 连接后（状态栏有 VPN 图标）再打开，否则会从本地网络直接出去。
4. **重启手机后 OneXray 不会自动连**，使用指定服务前手动开；开「按需连接」会一直挂着耗电。
5. **默认可能是全局代理**：刷国内 App 会变慢且费流量；可在 OneXray 路由里加 `geoip:cn` 直连（指定服务仍走 VPS）。
6. **流量共享**：VPS 月流量配额由家里软路由和手机共用，视频/下载会吃配额，纯文字类应用很小。
7. **在家连 Wi-Fi**：如果 Wi-Fi 已经在软路由代理下，手机可关 OneXray 省电；出门走流量时再开。

---

## 12.7 隐私红线（手机端尤其要守）

- 节点链接 `vless://…` **等同于密码**：谁拿到谁就能用你的流量、占你的配额。**不要发群、不要发截图**。
- 截图 trace / 面板 / OneXray 界面时，确认没有露出：UUID、公钥、ShortId、VPS IP、`secret=`、各类账号与邮箱。
- 本 Skill 的所有文档、模板、脚本一律使用 `{{占位符}}`，不写真实 UUID/密钥/IP；交付前必须人工检查并脱敏。
- 怀疑链接泄露：删掉该 UUID → 重启 xray → 在其他设备上重新导入新链接。

---

## 12.8 排障速查

| 现象 | 原因 | 处理 |
|---|---|---|
| 连上但网页打不开，trace 打不开 | 用了 Shadowrocket / sing-box 系 | 换 OneXray（Xray 内核） |
| 能连，trace 里 `loc` 不是 US | 连错节点或没连上 | 重选节点、确认 VPN 图标 |
| trace 里没有 `kex=X25519MLKEM768` | 客户端没发 MLKEM | 换 OneXray 或升级客户端 |
| 时通时不通 | iCloud 私人中继 / 开了别的 VPN | 关私人中继，只留一个 VPN |
| 手机丢了/要换机 | — | 删对应 UUID、重启 xray，再给新设备生成新 UUID |
