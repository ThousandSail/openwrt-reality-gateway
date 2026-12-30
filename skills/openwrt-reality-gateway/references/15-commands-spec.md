# 15 · 三个快捷命令的完整规格（check / verify / drill）

> 本文是三个快捷命令的规格。仓库的 `commands/` 目录已按它写成 Claude Code 插件命令；在其他助手里可按本文手动执行。命令里的 `{{...}}` 与 SKILL.md 的占位符含义相同。

## A.0 公共约定

**命令名与语义**

| 命令 | 改不改配置 | 最坏后果 |
|---|---|---|
| `/gateway-check` | 不改 | 无 |
| `/gateway-verify` | 不改 | 无（只读探测） |
| `/gateway-drill` | 改运行状态（重启/杀进程/停服务），不改持久化配置 | 演练期间断网 30–60 秒；不会丢配置 |

**统一退出码**

| 码 | 含义 |
|---|---|
| 0 | 全部 PASS（drill 另附"是否泄漏"结论） |
| 1 | 有 FAIL |
| 2 | 参数缺失 / 占位符未填 / 必填项为空 |
| 3 | 前置不可达（路由器 SSH 不通、PC 不在内网、缺少 `curl.exe`） |
| 4 | 用户在二次确认处取消（仅 `/gateway-drill`） |

**统一输出格式（三段，总长 ≤ 30 行）**

```text
[本次操作] 只读 / 会修改：<具体动作> / 预计 <n> 秒
[结果摘要] 通过 x 项，失败 y 项，跳过 z 项
[明细]     序号 | 检查项 | 期望 | 实际 | 结论
[失败处理] 每条 FAIL 给：最可能原因 → 验证命令 → 修复入口
[原始日志] %TEMP%\gateway\gateway-<命令>-<yyyyMMdd-HHmmss>.log
```

**公共安全规则（与 SKILL.md 的安全规则一致）**

1. 执行前打印"本次是只读还是会修改、预计耗时"，修改类命令再打印回滚方式。
2. 密钥、密码只从 `uci get nikki.mixin.api_secret` 或环境变量读，**禁止出现在命令行参数、日志、对话输出**。
3. 任何 `uci commit` 之前先 `cp 原文件 <确切文件名>`；禁止 `*.bak-*` 通配符回滚。
4. 远程启停服务用 `setsid sh -c "…" </dev/null >/tmp/<name>.log 2>&1`，随后 `pidof mihomo` 确认，不能只信命令退出码。
5. 探测类命令一律绑定有线地址（`--interface {{PC_WIRED_IP}}` / `ping -S`），否则可能走 WiFi 得出错误结论。

---

## A.1 `/gateway-check` —— 只读体检

**参数**：无；可选 `--router {{ROUTER_LAN_IP}}`（默认从 `uci get network.lan.ipaddr` 或插件配置读）、`--via-pc`（在 PC 上经 SSH 执行远端部分）。

**前置**：路由器 SSH 可达；Nikki 已安装（未装则跳过第 3–8 项，标注 `[SKIP] 未安装 Nikki`，不算失败）。

**执行序列**（全部只读）

```sh
# 1. 可达性（在 Windows 上用：ping -n 2 -w 2000 {{ROUTER_LAN_IP}}）
ping -c 2 -W 2 {{ROUTER_LAN_IP}}
ssh -o ConnectTimeout=5 root@{{ROUTER_LAN_IP}} 'cat /proc/uptime; uname -a'

# 2. 版本
cat /etc/openwrt_release | grep -E 'DISTRIB_(ID|RELEASE|TARGET)'
opkg list-installed | grep -E '^(nikki|luci-app-nikki|mihomo-meta) '
/usr/libexec/mihomo -v

# 3. 服务
/etc/init.d/nikki enabled; /etc/init.d/nikki status 2>&1 | head -2
pidof mihomo
S="$(uci get nikki.mixin.api_secret)"; curl -s -m 5 -H "Authorization: Bearer $S" http://127.0.0.1:9090/configs | grep -o '"mode":"[^"]*"'

# 4. 数据面
uci get nikki.proxy.tcp_mode; uci get nikki.proxy.udp_mode
ip rule | grep -E '0x80/0xff|0x81/0xff'
ip route show table 80
nft list chain inet nikki lan_tproxy 2>/dev/null | grep -c tproxy
nft list chain inet fw4 forward | head -20

# 5. DNS 三段
yq '.dns.nameserver, .dns.nameserver-policy, .dns."direct-nameserver"' /etc/nikki/profiles/main.yaml

# 6. 防火墙顺序（关键：allow-upstream-192/10/172、block-direct-wan 必须在 accept_to_wan 之前；nft 显示的是规则名，不是 uci 的 ks_*）
nft list chain inet fw4 forward_lan

# 7. 出口（绑有线；这一条在电脑上执行，PowerShell 里把 grep 换成 Select-String）
curl.exe -s --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace | Select-String '^(ip|loc|warp)='
```

**判定表**（插件直接照此汇总）

| 序号 | 检查项 | 期望 | 常见异常 → 指向 |
|---|---|---|---|
| 1 | 路由器可达 | ping 0% 丢包、SSH 秒连 | 网线/网段/防火墙 → 03 节 |
| 2 | 版本 | OpenWrt 24.10.x、mihomo 有输出 | 未装/装错包 → 04 节 |
| 3 | 服务运行 | `running`、`pidof mihomo` 有值、`"mode":"rule"` | 起不来 → 04/09 |
| 4 | UDP 模式 | `tcp_mode=redirect`、`udp_mode=tproxy` | 还是 tun → 06 节 |
| 5 | 路由表 | 有 `0x80` 规则、`table 80` 有 `local default` | 空 → 服务未就绪/被 tun 覆盖 → 06/09 |
| 6 | DNS | `#Global`、`geosite:cn,private`、`direct-nameserver` 三段齐 | 缺一段 → 05 节 |
| 7 | 防火墙 | `forward_lan` 里 4 条规则按序、无 `l4proto`：`allow-upstream-192/10/172` 在前、`block-direct-wan`（REJECT）在 `accept_to_wan` 之前 | 顺序反了 → 06 节。**注意：nft 里显示的是规则名（`allow-upstream-192` 等），不是 uci section 名 `ks_*`；按规则名判断** |
| 8 | 出口 | `ip={{VPS_IP}}`、`loc=US` | 家宽 IP → 组被切/规则异常 → 05/09 |

**输出要求**：8 行摘要 + FAIL 详情 + 每条 FAIL 对应的文档小节号；原始命令输出写日志文件，不刷屏。

**耗时**：约 10–20 秒。

---

## A.2 `/gateway-verify` —— 验收检测（只读）

**参数**：`--vps-ip`、`--wired-ip` 必填；可选 `--router`。

**前置**：`/gateway-check` 已通过；Chrome 已关闭安全 DNS。

**执行序列**（PC 侧为主，对应 `scripts/verify-client.ps1` 第 1–6 节：专用出口分组（Dedicated）出口 IP、总出口分组（Global）出口 IP（仅对照）、DNS 三组、STUN、IPv6、本机干扰项自查；路由器侧 3 项用 API）

```powershell
# PC 侧（脚本已实现，直接调用）
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify-client.ps1 `
  -VpsIp {{VPS_IP}} -WiredIp {{PC_WIRED_IP}} -RouterIp {{ROUTER_LAN_IP}}

# 路由器侧补充：模式 + 三组选择 + 命中
S="$(uci get nikki.mixin.api_secret)"
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/configs
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/proxies | grep -o '"now":"[^"]*"'
# cloudflare 是验收回显页的域名关键字，换成你自己的域名
curl -s -H "Authorization: Bearer $S" http://127.0.0.1:9090/connections | grep -c cloudflare
```

**验收总表（7 项，只含本命令能检查的内容，不与 `CHECKLIST.md` 的验收总表逐项对应）**

| # | 项 | 通过标准 | 失败指向 |
|---|---|---|---|
| 1 | 出口 | `ip={{VPS_IP}}`、`loc=US`、`warp=off` | 05（组/规则）、09#6 |
| 2 | DNS 三组 | bash.ws 结果里中国解析器数 = 0 | 05 的 DNS 段、09#8 |
| 3 | STUN | 两个 STUN 都返回 `{{VPS_IP}}`，无 IPv6 | 06（tproxy/table 80） |
| 4 | IPv6 | 不出网 | 05（mixin.ipv6/dns_ipv6）、07 |
| 5 | 控制接口 | `mode=rule`；GLOBAL/Global/Dedicated 均 = VPS 节点 | 05 §6、09#6 |
| 6 | 连接命中 | 最近连接里指定服务的域名走 `Dedicated` 组 | 05 的 rules 顺序 |
| 7 | 本机卫生 | 系统代理关；Chrome DoH = off；只有有线 | 07 |

> 注意：`browserleaks.com`、`whatismyip.com` 等少数查 IP 网站被规则库 `geosite:cn` 收录，会直连显示家宽 IP——**不是泄露**；出口验收以 `https://www.cloudflare.com/cdn-cgi/trace` 为准（09 #29）。该回显页可能被 WAF 拦截，此时脚本记为 SKIP，不算 FAIL。

**失败处理模板**（每条 FAIL 固定三步）

1. 最可能原因（一句话）；
2. 验证命令（可直接复制，只读）；
3. 修复入口（`references/xx-*.md` 的小节号），并注明"修复会修改配置，需确认"。

**耗时**：约 2–3 分钟（bash.ws 与 STUN 各需几秒）。

---

## A.3 `/gateway-drill` —— 演练（破坏性，必须二次确认）

**参数**：`--mode reboot|crash|stop`（必填）、`--wired-ip`、`--vps-ip`；`--count 30`（探测次数，默认 30）。

**前置检查（任何一项不满足就拒绝执行）**

- 调试机有 WiFi 应急通道（断网期间能继续操作）；
- 当前没有正在进行的重要会话；
- 用户已确认"接下来 1 分钟内会断网"；
- 回滚方法已打印：`/etc/init.d/nikki start`（恢复代理）。**注意：有断网保护时，单停/停用 Nikki = 局域网断外网**；要临时直连，必须先关掉走专用出口的页面和客户端，再在 LuCI 停用 `block-direct-wan` 规则，用完立即恢复。

**二次确认文案**（必须原样输入 `DRILL`，否则退出码 4）

```text
即将执行：<mode>
影响：局域网断网约 30–60 秒；国内网站同样中断
回滚：/etc/init.d/nikki start（注意：有断网保护时单停 Nikki 会断外网；要直连须临时停用 block-direct-wan 规则）
输入 DRILL 继续，其他任意键取消：
```

**执行序列**（`reboot` 与 `scripts/reboot-drill.md` 一致；`crash`、`stop` 以本节和 `08-verification.md` 第 6 节为准）

```sh
# reboot
ssh root@{{ROUTER_LAN_IP}} 'ubus call system reboot'
# crash（只做一次）
ssh root@{{ROUTER_LAN_IP}} 'kill -9 $(pidof mihomo)'
# stop（自恢复：停 60 秒后自动重新启动；停用期间的检查要在这 60 秒内做完）
ssh root@{{ROUTER_LAN_IP}} 'setsid sh -c "/etc/init.d/nikki stop; sleep 60; /etc/init.d/nikki start" </dev/null >/tmp/drill.log 2>&1'
```

恢复后每 1.5 秒探测一次、共 `--count` 次（默认 30 次 ≈ 45 秒）：

```powershell
1..30 | ForEach-Object {
  $t = (curl.exe -s -m 3 --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace) -join "`n"
  $ip = ($t -split "`n" | Where-Object { $_ -like 'ip=*' }) -replace '^ip=',''
  "{0:HH:mm:ss} {1}" -f (Get-Date), $ip
  Start-Sleep -Milliseconds 1500
}
```

**输出（时间线 + 结论，不输出逐条日志）**

| 时间 | 事件 | 证据 |
|---|---|---|
| T+0 | 下发 <mode> | 命令返回 |
| T+? | 有线断开 | ping 丢包 |
| T+? | 代理恢复，首个 `ip={{VPS_IP}}` | 探测循环 |
| 合计 | 中断约 30–40 秒；30 次探测全部为 VPS 出口，0 次家宽 | 统计 |

**结论口径**

- `reboot`：中断 ≤ 60 秒、恢复后 30/30 为 VPS IP、0 次家宽 → PASS；
- `crash`：下发后立即运行 `scripts/verify-client.ps1 -StunOnly`，窗口内退出码为 `6`（超时，fail-closed）且绝不为 `1`（别的 IP）；恢复后退出码回到 `0` → PASS；
- `stop`：出网失败、`ping {{UPSTREAM_ROUTER_IP}}`/`{{ONT_IP}}` 仍通、DNS 对指定服务的域名返回 NXDOMAIN（若配了）→ PASS。

**失败处理**：恢复不起来 → 先 `/etc/init.d/nikki start`；仍不行 → 先恢复直连（关掉走专用出口的页面和客户端 → LuCI 停用 `block-direct-wan` 规则 → 用完立即恢复），再按 `09-troubleshooting.md` 排查；**不要在代理未恢复的状态下使用指定服务**。

**耗时**：`reboot` 约 90 秒，`crash` 约 30 秒，`stop` 约 40 秒。

---

## A.4 插件实现映射（给实现者）

| 命令 | 复用 | 需要新写的部分 |
|---|---|---|
| `check` | `scripts/router-audit-readonly.sh` + 本文 A.1 的判定表 | SSH 封装、结果解析成 8 行表 |
| `verify` | `scripts/verify-client.ps1` + A.2 的路由器侧 3 条 API | 汇总成验收总表、失败指向文档 |
| `drill` | `scripts/reboot-drill.md` + A.3 的探测循环 | 二次确认、时间线汇总、回滚提示 |

三个 tool 的参数（JSON Schema 骨架，值一律为占位符）：

```json
{
  "check":  { "type": "object", "properties": { "router": {"type": "string"} }, "additionalProperties": false },
  "verify": { "type": "object", "required": ["vpsIp","wiredIp"],
              "properties": { "vpsIp": {"type":"string"}, "wiredIp": {"type":"string"}, "router": {"type":"string"} } },
  "drill":  { "type": "object", "required": ["mode","wiredIp"],
              "properties": { "mode": {"enum":["reboot","crash","stop"]}, "wiredIp": {"type":"string"}, "vpsIp": {"type":"string"},
                              "count": {"type":"integer","minimum":10,"maximum":60} } }
}
```

**实现顺序建议**：先做 `check`（纯只读、零风险，能立刻验证插件骨架）→ 再做 `verify`（复用现成脚本）→ 最后做 `drill`（破坏性，必须等前两个稳定）。

**插件化验收**：`check` 在未装 Nikki 的路由器上也能给出 SKIP 而不是报错；`verify` 在占位符未填时退出码 2；`drill` 不输入 `DRILL` 时退出码 4 且什么都没做。
