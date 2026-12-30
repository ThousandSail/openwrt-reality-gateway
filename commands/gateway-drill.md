---
description: 故障演练（会短暂断网）：重启软路由、杀掉 mihomo 或停用 Nikki，验证断网保护是否生效、恢复后是否仍走专用出口。
argument-hint: "<reboot|crash|stop> <有线网卡IP> <VPS公网IP>"
disable-model-invocation: true
---

对用户的家庭透明网关执行一次**故障演练**。这是破坏性操作：演练期间整个局域网会断网约 30–60 秒。只能由用户主动发起，且必须二次确认。

用户提供的参数：$ARGUMENTS

步骤：

1. 读取本插件的 Skill `openwrt-reality-gateway`（`${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/SKILL.md`），遵守其中第 0 节“开始之前”和第 6 节“安全规则”。
2. 读取 `${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/references/15-commands-spec.md` 的 **A.0 公共约定** 和 **A.3 `/gateway-drill`**，以及 `scripts/reboot-drill.md`。
3. 模式必须是 `reboot`、`crash`、`stop` 三者之一；缺失或无法识别时先问用户，不要自行选择。
4. 逐项核对 A.3 的前置检查（有应急通道、当前没有重要会话在进行、用户知道接下来会断网、回滚方法已告知）。任何一项不满足就拒绝执行并说明原因。
5. 原样打印 A.3 的二次确认文案，**只有用户明确输入 `DRILL` 才继续**；其他任何回复都视为取消，什么都不做。
6. 如果你自己的联网也经过这台软路由，先告诉用户“演练期间我可能掉线，恢复后请让我继续”，再开始。
7. 按 A.3 的执行序列下发**一次**动作（`stop` 模式必须用规格里带自动重新启动的那条命令，不要只停不启），然后按规格做恢复探测（默认 30 次，每 1.5 秒一次，绑定有线地址）。`crash` 模式下发后要立即运行 `scripts/verify-client.ps1 -StunOnly` 看 UDP 是否超时而不是从别的出口出去。
8. 演练只改变运行状态，不修改任何持久化配置。恢复不起来时先按 A.3 的“失败处理”恢复，不要临场改防火墙规则。

输出：时间线表（时间 | 事件 | 证据）加一句结论：PASS 或 FAIL，以及探测中出现家宽 IP 的次数。不要输出逐条日志；真实 IP 做部分打码。
