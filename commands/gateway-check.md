---
description: 只读体检家庭透明网关（OpenWrt + Nikki）：版本、服务、DNS、路由表、防火墙顺序、出口。不修改任何配置。
argument-hint: "[路由器LAN地址] [有线网卡IP]"
---

对用户的 OpenWrt 软路由做一次**只读体检**。全程不得修改任何配置、不得重启任何服务。

用户提供的参数：$ARGUMENTS

步骤：

1. 读取本插件的 Skill `openwrt-reality-gateway`（`${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/SKILL.md`），遵守其中第 0 节“开始之前”和第 6 节“安全规则”。
2. 读取 `${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/references/15-commands-spec.md` 的 **A.0 公共约定** 和 **A.1 `/gateway-check`**，严格按其中的执行序列和判定表执行。
3. 缺少路由器 LAN 地址或有线网卡 IP 时先问用户，不要猜。路由器密码不要让用户贴进对话：优先用 SSH 密钥，否则让用户在终端里交互输入。
4. 可以复用 `${CLAUDE_PLUGIN_ROOT}/skills/openwrt-reality-gateway/scripts/router-audit-readonly.sh`（经标准输入交给 `ssh root@<路由器> 'sh -s'` 执行；脚本只对部分输出打码，转述结果时仍要自行打码）。
5. 路由器 SSH 不通时，按规格返回“前置不可达”，说明最可能的原因，不要尝试任何修改来“修好它”。

输出：先打印“本次操作：只读，预计 10–20 秒”，然后给出 8 行判定表（序号 | 检查项 | 期望 | 实际 | 结论）。每条 FAIL 给出：最可能原因 → 只读验证命令 → 对应的参考文档小节。不要粘贴长日志；输出中出现的公网 IP、UUID、密钥一律打码。
