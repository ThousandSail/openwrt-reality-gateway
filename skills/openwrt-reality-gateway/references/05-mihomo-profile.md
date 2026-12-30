# 05 · Nikki / mihomo 配置逐段讲解 + 界面设置

> 目的：产出一份能直接跑的 `main.yaml`，并通过 LuCI 把 Nikki 接进数据面，验证出口正确。
> 配置文件路径：`/etc/nikki/profiles/main.yaml`（Nikki 的 profile 目录约定）。
> 模板：`templates/nikki-main.yaml`（替换占位符即可用）。

---

## 1. 写文件前先备份（【只读】）

```sh
ls -l /etc/nikki/profiles/
cp /etc/nikki/profiles/main.yaml /etc/nikki/profiles/main.yaml.bak-$(date +%Y%m%d-%H%M) 2>/dev/null || echo "no existing profile"
```

> 恢复时用**完整文件名**，不要 `main.yaml.bak-*`（多个备份时 cp 会报错或选错）。

---

## 2. 配置逐段说明

### 2.1 顶部：规则数据与更新

```yaml
geodata-mode: true
geo-auto-update: true
geo-update-interval: 72
geox-url:
  geoip: "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geoip.dat"
  geosite: "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geosite.dat"
  mmdb: "https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/country.mmdb"
```

- 路由器连不上 GitHub，用 jsDelivr 镜像（实测可用）。
- `geodata-mode: true` 让 mihomo 用 `.dat`（geosite/geoip），比 `geosite.db` 兼容。
- 首次启动会自动下载；但配置里用了 `GEOSITE`/`GEOIP` 规则时，**规则数据缺失且下载失败通常会导致配置检查或启动失败**。稳的做法是提前把 `GeoSite.dat`、`GeoIP.dat` 放进 `/etc/nikki/run/`（或确认 `geox-url` 可访问后再启动）。

### 2.2 DNS（本项目最容易错的一段）

```yaml
dns:
  enable: true
  ipv6: false
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  fake-ip-filter:
    - "+.lan"
    - "+.local"
    - "+.msftconnecttest.com"
    - "+.msftncsi.com"
    - "time.*.com"
    - "ntp.*.com"
    - "+.pool.ntp.org"
  default-nameserver: [223.5.5.5, 119.29.29.29]
  nameserver:
    - https://1.1.1.1/dns-query#Global      # 经 VPS 的 DoH，必须带 #Global
    - https://8.8.8.8/dns-query#Global
  nameserver-policy:
    "geosite:cn,private":
      - https://223.5.5.5/dns-query
      - https://doh.pub/dns-query
  proxy-server-nameserver:
    - https://223.5.5.5/dns-query
  direct-nameserver:
    - https://223.5.5.5/dns-query
    - https://doh.pub/dns-query
```

- `#Global`：让 DoH 的连接走 `Global` 组（经 VPS）。**不加就是直连 1.1.1.1，国内常被阻断。**
- `nameserver-policy` 用 `geosite:cn,private` 保留国内域名走国内 DoH。
- `direct-nameserver`：给直连出站单独指定解析器（本项目用国内 DoH）。不设它时，直连解析遵循 `nameserver-policy`（`geosite:cn` 仍走国内 DoH），只有不在 `geosite:cn` 里的国内站会经美国解析、拿到远端节点，国内访问变慢（不算 DNS 泄露，但体验差）；`direct-nameserver-follow-policy` 只在设置 `direct-nameserver` 后才生效。
- `default-nameserver` 必须是 IP（用于解析 DoH 域名本身），不能写域名。

### 2.3 sniffer

```yaml
sniffer:
  enable: true
  force-dns-mapping: true
  parse-pure-ip: true
  sniff:
    HTTP: { ports: [80, 8080-8880], override-destination: true }
    TLS: { ports: [443, 8443] }
    QUIC: { ports: [443, 8443] }
```

- 域名其实来自 **fake-ip 映射表**：客户端连 198.18.0.x 时 mihomo 反查映射表就得到域名，规则匹配不依赖 sniffer。
- sniffer 的用途是另一回事：**客户端绕过路由器 DNS、直接用真实 IP 连接**时（例如手动设了 DoH、或某些 App 内置解析），靠它从 TLS SNI / HTTP Host 取回域名，否则只能按 IP 匹配。
- 本项目 Chrome 关闭安全 DNS 后，客户端不会绕过路由器，所以 sniffer 只是兜底、不是主路径。

### 2.4 节点

```yaml
proxies:
  - name: US-VPS
    type: vless
    server: "{{VPS_IP}}"
    port: 443
    uuid: "{{XRAY_UUID}}"
    network: tcp
    udp: true
    tls: true
    flow: xtls-rprx-vision
    servername: "{{REALITY_SNI}}"
    client-fingerprint: chrome
    reality-opts:
      public-key: "{{REALITY_PUBLIC_KEY}}"
      short-id: "{{REALITY_SHORT_ID}}"
      support-x25519mlkem768: true
```

> **`support-x25519mlkem768: true` 按本项目实测必须开**：Xray 26.11.9 + mihomo-meta 1.19.32 下不写会报 `REALITY authentication failed`，日志里 `is using X25519MLKEM768 for TLS' communication: false`。mihomo 文档的说法是"服务端支持时可设为 true"（默认关，关掉时会主动去掉 MLKEM 以兼容旧服务端）。**升降级 Xray 后要复测这一项**；`vless://` 链接不包含该字段，导入后必须手补。

### 2.5 分组

```yaml
proxy-groups:
  - { name: Dedicated, type: select, proxies: [US-VPS] }
  - { name: Global, type: select, proxies: [US-VPS, DIRECT] }
```

- `Dedicated` 只放 VPS：**VPS 不通就断，绝不回落**。
- `Global` 是总出口，以后接第三方订阅加在这里，`Dedicated` 组不动。
- 组名避免中文（面板/URL 转义容易出问题）。

### 2.6 规则

```yaml
rules:
  - IP-CIDR,{{VPS_IP}}/32,DIRECT,no-resolve
  - AND,((NETWORK,UDP),(DST-PORT,443)),REJECT
  - DOMAIN,www.cloudflare.com,Dedicated
  - DOMAIN-SUFFIX,example.com,Dedicated
  - DOMAIN-SUFFIX,example.org,Dedicated
  - GEOSITE,private,DIRECT
  - GEOSITE,cn,DIRECT
  - GEOSITE,geolocation-!cn,Global
  - GEOIP,private,DIRECT,no-resolve
  - GEOIP,CN,DIRECT
  - MATCH,Global
```

详见 `00-architecture.md` 第 4 节。要点：

- 第一条让"电脑 SSH 管理 VPS"直连，不绕代理。
- 第二条封 QUIC（UDP 443）：UDP 不在 TCP 重定向里，QUIC 行为不稳定，封掉后浏览器自动回退到 TCP，分流与识别都更可控。
- 指向 `Dedicated` 的三条：第一条是验收用的回显页，后两条是占位，换成你自己要固定出口的域名（可增删多行，也可以用 `GEOSITE,<分类>,Dedicated`）。
- `GEOIP,CN` **不加** `no-resolve`。
- 规则库的 `geosite:cn` 会把少量境外网站收进国内名单（实测 `browserleaks.com`、`whatismyip.com`），它们会命中 `GEOSITE,cn,DIRECT`、显示家宽 IP——**不是泄露**，出口验收以走专用出口的回显页 `https://www.cloudflare.com/cdn-cgi/trace` 为准（见 09 #29）。确需它们走代理，就在 `GEOSITE,cn` 之前加 `DOMAIN-SUFFIX,...,Global`。

---

## 3. 写入与语法检查（【会修改】+【需用户确认】）

```sh
vi /etc/nikki/profiles/main.yaml
/usr/libexec/mihomo -t -d /etc/nikki/run -f /etc/nikki/profiles/main.yaml
```

**期望：** `configuration file ... test is successful`。

**失败：** 按报错行号改；YAML 缩进必须用空格；`geox-url` 的 URL 含 `#` 时不要被 shell 解释（用引号）。

---

## 4. Nikki 的 uci 设置（【会修改】）

```sh
uci set nikki.config.enabled='1'
uci set nikki.config.profile='file:main.yaml'

uci set nikki.mixin.mode='rule'
uci set nikki.mixin.ipv6='0'
uci set nikki.mixin.dns_ipv6='0'
uci set nikki.mixin.api_secret='{{NIKKI_API_SECRET}}'

uci set nikki.proxy.tcp_mode='redirect'
uci set nikki.proxy.udp_mode='tproxy'
uci set nikki.proxy.ipv6_proxy='0'
uci set nikki.proxy.router_proxy='1'
uci set nikki.proxy.lan_proxy='1'

uci commit nikki
```

LuCI 对应位置：

| uci | LuCI 页面 |
|---|---|
| `config.profile` | 服务 → Nikki → 「配置文件」页签 |
| `mixin.*` | 「混入配置」页签 |
| `proxy.tcp_mode/udp_mode` | 「代理配置」页签 |
| `api_secret` | 「混入配置」→「外部控制配置」子页 |

> `ipv6_proxy='0'` 是建议值：没有 IPv6 出口时保持关闭，避免 v6 流量绕过规则。

---

## 5. 启动与初步验证（【会修改】）

```sh
/etc/init.d/nikki enable
setsid sh -c "/etc/init.d/nikki start" </dev/null >/tmp/nikki-start.log 2>&1
sleep 8
/etc/init.d/nikki status
pidof mihomo
tail -20 /tmp/nikki-start.log
```

**期望：** `running`、`pidof` 有输出、日志无 `fatal`。

**验证出口（路由器上执行，走本机透明代理）：**

```sh
curl -s --max-time 10 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(ip|loc)='
```

**期望：** `ip={{VPS_IP}}`、`loc=US`。

> 本项目 `nikki.proxy.router_proxy='1'`，路由器自身的流量也走代理，所以路由器上 curl 的出口**应当就是 VPS IP**。若显示家宽 IP，说明 router proxy 没生效或规则异常，必须排查（不能当成"正常现象"跳过）。

---

## 6. 面板设置（【会修改】）

浏览器打开 `http://{{ROUTER_LAN_IP}}:9090/ui/`（URL 里会带 `secret=...`，**截图/分享前打码**）。

1. 模式下拉：选**「规则」**。
2. 代理页：`GLOBAL` 选择器选 `US-VPS`（默认是 `DIRECT`，不改的话点"全局"会全家直连）。
3. 确认 `Global`、`Dedicated` 两个组也都选 `US-VPS`。

这些选择会写入 `cache.db`（`store-selected` 默认开），重启后保留；但**模式**由 `nikki.mixin.mode` 决定，重启会回到「规则」。

---

## 7. 配置生效验证（【只读】）

```sh
S="$(uci get nikki.mixin.api_secret)"   # 从配置读，不要把密钥写进命令历史
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/configs | head -c 300
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/proxies | grep -o '"now":"[^"]*"' | head
```

**期望：**

- `/configs` 里 `"mode":"rule"`。
- `/proxies` 里 `GLOBAL`、`Global`、`Dedicated` 的 `now` 都是 `US-VPS`。

**失败：** 401 说明 secret 不对；404 说明 external-controller 没起或被防火墙拦。

---

## 8. 回滚

```sh
cp /etc/nikki/profiles/main.yaml.bak-<确切文件名> /etc/nikki/profiles/main.yaml
/etc/init.d/nikki restart
# 或整体停用
uci set nikki.config.enabled='0' && uci commit nikki && /etc/init.d/nikki stop
```

> 停用后 LAN 会断外网（断网保护生效），属预期；需要恢复上网就重新 `start`。
