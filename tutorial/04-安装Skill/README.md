# 安装网关 Skill

Skill 就是一份给 AI 助手看的“执行手册”：一个 `SKILL.md` 加若干参考文档、脚本和模板。本仓库的 Skill 在 [`skills/openwrt-reality-gateway/`](../../skills/openwrt-reality-gateway/)，同一份文件同时适用于 **DSH（deepseekharness）** 和 **Claude**。

先把仓库拿到本地（下载 ZIP 解压，或 `git clone`），下面用 `<仓库目录>` 表示解压后的位置。

安装成功的标准只有一条：**技能目录下存在 `openwrt-reality-gateway\SKILL.md`**。

## 方式一：DSH

把 Skill 目录复制到 DSH 的技能目录。Windows PowerShell：

```powershell
$src = '<仓库目录>\skills\openwrt-reality-gateway'
$dst = Join-Path $env:USERPROFILE '.dsh\skills\openwrt-reality-gateway'
New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }   # 升级时先删旧版，避免嵌套成两层
Copy-Item -Recurse -Force $src $dst
Test-Path (Join-Path $dst 'SKILL.md')    # 应输出 True
```

然后新开一个 DSH 会话（或重启 DSH 后新建会话）。

## 方式二：Claude Code（命令行 / 桌面应用的 Code 标签 / IDE 插件）

### 2A. 作为个人技能（最简单）

Windows PowerShell：

```powershell
$src = '<仓库目录>\skills\openwrt-reality-gateway'
$dst = Join-Path $env:USERPROFILE '.claude\skills\openwrt-reality-gateway'
New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }   # 升级时先删旧版，避免嵌套成两层
Copy-Item -Recurse -Force $src $dst
Test-Path (Join-Path $dst 'SKILL.md')    # 应输出 True
```

macOS / Linux：

```bash
mkdir -p ~/.claude/skills
cp -R '<仓库目录>/skills/openwrt-reality-gateway' ~/.claude/skills/
ls ~/.claude/skills/openwrt-reality-gateway/SKILL.md
```

新开会话后，直接说“请使用 openwrt-reality-gateway 这个 skill……”，或输入 `/openwrt-reality-gateway`。

### 2B. 作为插件（附带三个快捷命令）

本仓库同时是一个 Claude Code 插件，除 Skill 外还带三个命令：只读体检、验收检测、故障演练。在 Claude Code 会话里输入：

```text
/plugin marketplace add ThousandSail/openwrt-reality-gateway
/plugin install openwrt-reality-gateway@gateway-skills
```

安装后可用：

| 命令 | 作用 | 会不会改配置 |
|---|---|---|
| `/openwrt-reality-gateway:gateway-check` | 只读体检：版本、服务、DNS、防火墙顺序、出口 | 不会 |
| `/openwrt-reality-gateway:gateway-verify` | 验收检测：出口、DNS、STUN、IPv6、控制接口 | 不会 |
| `/openwrt-reality-gateway:gateway-drill` | 重启 / 崩溃 / 停用演练 | 会短暂断网，执行前二次确认 |

2A 和 2B 选一种即可，不要两种都装。

## 方式三：Claude 应用（网页版 / 桌面版聊天）

1. 把 `skills\openwrt-reality-gateway` 这个**文件夹本身**打成 ZIP（ZIP 打开后第一层必须是 `openwrt-reality-gateway` 文件夹，而不是散落的文件）：

   ```powershell
   Compress-Archive -Path '<仓库目录>\skills\openwrt-reality-gateway' -DestinationPath .\openwrt-reality-gateway.zip -Force
   ```

   建议在 PowerShell 7（`pwsh`）里执行，或者直接在资源管理器里右键该文件夹 →“压缩为 ZIP 文件”。Windows 自带的 PowerShell 5.1 打出的 ZIP 内部路径用反斜杠，个别上传端不认。

2. 在 Claude 应用的技能设置页上传这个 ZIP 并启用（具体入口以应用当前界面为准）。

注意：聊天应用里的 Claude 运行在云端沙箱里，**连不到你家里的软路由和你的 VPS**。这种方式下它只能当“讲解员”——告诉你每一步该执行什么命令、怎么看结果，命令要你自己在电脑上执行。想让 AI 直接代你执行并核对结果，请用方式一或方式二。

## 安装后第一句话说什么

不要一上来就让它改配置。推荐提示词（DSH 和 Claude 通用）：

```text
请先完整阅读 skill `openwrt-reality-gateway`，特别是
`references/11-prerequisites.md`（前置条件）和 `CHECKLIST.md`。
先不要修改任何配置，先按 `references/03-openwrt-baseline.md` 和
`scripts/router-audit-readonly.sh` 做只读体检，然后告诉我：
1）当前环境和 Skill 的差距；2）需要我准备什么；3）下一步建议。
我是新手，请每一步说明目的、前置条件、可复制命令、期望结果、失败怎么办和回滚方法。
```

更完整的环境信息模板和提示词见 [`05-用AI助手配置网关/`](../05-用AI助手配置网关/)。

## 安全提醒

- Skill 里只有占位符，不包含任何人的真实 VPS IP、UUID、私钥或密码；你自己的真实值也**不要写回 Skill 目录**，更不要提交到公开仓库。
- 真实密码只通过交互输入或 `SSH_ASKPASS` 提供，不要发到聊天记录、群或截图里。
- AI 助手会在你的电脑上执行命令。会修改配置的命令，先看懂它的说明再同意。
