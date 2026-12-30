---
description: 验收检测家庭透明网关：出口 IP、DNS 泄露三组测试、STUN、IPv6、控制接口与连接命中。只读探测，不修改配置。
argument-hint: "<VPS公网IP> <有线网卡IP> [路由器LAN地址]"
---

对用户的家庭透明网关做一次**验收检测**。全程只读，不得修改任何配置。

用户提供的参数：$ARGUMENTS

步骤：

1. 读取本插件的 Skill `openwrt-reality-gateway`（`${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/SKILL.md`），遵守其中第 0 节“开始之前”和第 6 节“安全规则”。
2. 读取 `${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/references/15-commands-spec.md` 的 **A.0 公共约定** 和 **A.2 `/gateway-verify`**，以及 `references/08-verification.md`，按其中的执行序列和验收总表执行。
3. VPS 公网 IP 和有线网卡 IP 是必填项；缺失时先问用户。占位符没填就按规格以“参数缺失”结束，不要用猜测值继续。
4. 电脑侧检测调用 `${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/scripts/verify-client.ps1`（Windows PowerShell 5.1 或 7 均可）；所有出网探测都绑定有线地址（测试前最好仍先断开 WiFi），否则多网卡的电脑可能走 WiFi 得出错误结论。
5. 路由器侧的三条控制接口查询，密钥只从路由器上的 `uci get nikki.mixin.api_secret` 读取，不要出现在命令行参数或输出里。

输出：先打印“本次操作：只读，预计 2–3 分钟”，然后给出验收总表（# | 项 | 通过标准 | 实际 | 结论）。每条 FAIL 固定三步：最可能原因 → 只读验证命令 → 修复入口（哪份参考文档的哪一节，并注明“修复会修改配置，需要你确认”）。**本命令不执行任何修复。** 输出里的真实 IP 做部分打码。
