# 变更记录

版本号规则见仓库 README 的“版本”一节：照旧版本配好的环境必须改动才能继续用时升主版本，新增内容升次版本，修正与澄清升修订号。

## v1.0.0（2026-12-30）

首个公开版本。

**实测组合**：OpenWrt 24.10.8（x86_64）· Nikki 1.26.2 · mihomo-meta 1.19.32 · Xray 26.11.9 · Debian 12 · Windows 11（PowerShell 5.1 / 7）

**内容**

- VPS（Xray VLESS+REALITY+Vision）部署、OpenWrt 24.10 + Nikki 离线安装与配置、DNS 防泄露、TPROXY 与防火墙断网保护。
- 重启 / 崩溃 / 停用三项演练、分阶段验收清单与排障表。
- iOS 与 Android 设备接入、硬件选型参考。
- 检测脚本 `verify-client.ps1`（含 `-StunOnly`、`-ExpectedLoc`）与路由器只读体检脚本。
- 同一份 Skill 适配 DSH 与 Claude；以 Claude Code 插件形式附带 `gateway-check` / `gateway-verify` / `gateway-drill` 三个命令（规格见 `references/15-commands-spec.md`）。

**已知问题**见 `KNOWN-ISSUES.md`。
