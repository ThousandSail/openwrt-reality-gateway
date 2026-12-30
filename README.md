<h1 align="center">openwrt-reality-gateway</h1>

<p align="center"><b>家庭透明网关 · 规则分流 · 断网保护</b></p>

<p align="center">
x86 软路由（OpenWrt + Nikki/mihomo）× 自有 VPS（Debian 12 + Xray VLESS+REALITY）<br>
从零安装的教程，加一份 DSH 与 Claude Code 通用的 Agent Skill
</p>

<p align="center">
  <img alt="OpenWrt 24.10.8" src="https://img.shields.io/badge/OpenWrt-24.10.8-00B5E2?logo=openwrt&logoColor=white">
  <img alt="Xray 26.11.9" src="https://img.shields.io/badge/Xray-26.11.9-6A1B9A">
  <img alt="mihomo 1.19.32" src="https://img.shields.io/badge/mihomo-1.19.32-1E88E5">
  <img alt="Nikki 1.26.2" src="https://img.shields.io/badge/Nikki-1.26.2-00897B">
  <img alt="Platform x86_64" src="https://img.shields.io/badge/platform-x86__64-555555">
</p>

<p align="center">
  <img alt="Version v1.0.0" src="https://img.shields.io/badge/version-v1.0.0-0078D4">
  <img alt="Works with DSH and Claude Code" src="https://img.shields.io/badge/works%20with-DSH%20%7C%20Claude%20Code-8E44AD">
  <img alt="Docs license CC BY-NC-SA 4.0" src="https://img.shields.io/badge/docs-CC%20BY--NC--SA%204.0-E67E22">
  <img alt="Scripts license MIT" src="https://img.shields.io/badge/scripts-MIT-4CAF50">
  <img alt="GitHub stars" src="https://img.shields.io/github/stars/ThousandSail/openwrt-reality-gateway?color=F1C40F">
</p>

<p align="center">
  <a href="tutorial/README.md">教程</a> ·
  <a href="skills/openwrt-reality-gateway/SKILL.md">Skill</a> ·
  <a href="tutorial/04-安装Skill/README.md">安装</a> ·
  <a href="skills/openwrt-reality-gateway/references/09-troubleshooting.md">排障</a> ·
  <a href="skills/openwrt-reality-gateway/KNOWN-ISSUES.md">已知问题</a> ·
  <a href="DISCLAIMER.md">法律声明</a> ·
  <a href="#写在最后">作者的话</a>
</p>

---

一份从零开始的实战记录，分两部分：

1. **[教程](tutorial/README.md)**：在 x86 软路由上安装 OpenWrt、完成基础网络配置和根分区扩容；
2. **[Skill](skills/openwrt-reality-gateway/SKILL.md)**：一份给 AI 编程助手（DSH，即 deepseekharness；以及 Claude Code）看的执行手册，由它带着你一步步完成 VPS 部署、软路由分流配置、断网保护、验收和故障演练。

> [!IMPORTANT]
> **使用前请先完整阅读 [DISCLAIMER.md](DISCLAIMER.md)。**
> 本仓库是个人学习与技术研究记录，只有文档、配置模板和检测脚本，**不提供任何服务器、节点、账号、订阅或二进制程序**。
> 各国家和地区对跨境联网的管理规定不同；在你所在地是否可以这样做，由你自行查明并负责。**不合法或不确定时，请不要实施。**
> 许多在线服务限制支持的地区并禁止经代理访问；是否符合其条款同样由你自行判断并承担后果。

## 这套方案解决什么问题

家里一台软路由做透明网关，局域网设备“插上网线就按规则走”，不用在每台设备上装客户端。重点不在“能连上”，而在**出问题时不泄露**：

| 场景 | 常见做法的结果 | 本方案的设计（在所列版本上实测） |
|---|---|---|
| 软路由断电重启 | 启动的几秒内流量直连 | 防火墙先于 WAN 生效，未就绪时一律拒绝 |
| 代理内核崩溃 | UDP 从家宽直接出去 | UDP 改用 TPROXY，崩溃期间丢包而不是泄露 |
| 手动停用代理服务 | 全部直连 | 局域网断外网，内网管理页面仍可访问 |
| DNS 查询 | 部分查询发往本地运营商解析器 | 按域名分类解析，可用检测页复核 |
| 面板里误点“全局/直连” | 所有流量走错出口 | 预先把内置选择器指向 VPS，并明确使用约定 |

每一项都有可复现的验证方法和演练步骤（实测中未观察到泄露，但不构成任何保证），见 [08-verification.md](skills/openwrt-reality-gateway/references/08-verification.md)。

## 架构

```text
 电脑 / AP ──有线── OpenWrt 软路由 ──── 光猫 ──── 家庭宽带
                      │  Nikki + mihomo
                      │  · 本地流量：直连
                      │  · 指定服务：固定走自有 VPS
                      │  · 其余：按规则分流
                      │  · 代理未就绪：防火墙拒绝转发（fail-closed）
                      ▼
               自有 VPS（Xray VLESS + REALITY + Vision）
```

## 实测环境

| 组件 | 版本 |
|---|---|
| 软路由 | x86_64，官方 OpenWrt **24.10.8**（firewall4 / nftables / opkg） |
| Nikki / mihomo | Nikki **1.26.2**，mihomo-meta **1.19.32** |
| VPS | Debian 12，x86_64，KVM，1 核 1G 级 |
| Xray | **26.11.9** |
| 调试电脑 | Windows 11（自带 PowerShell 5.1 即可） |
| 可选客户端 | iPhone / iPad、Android 设备（OneXray） |

其他版本和架构（ARM/MIPS 路由器、OpenWrt 23.05 及更早、OpenWrt 25.12+）**没有实测**，不要直接照搬。

文档里的示例假设 VPS 在美国（期望输出写作 `loc=US`）；VPS 在别处时按实际替换，检测脚本用 `-ExpectedLoc` 参数指定。

## 怎么用

### 第一步：装好 OpenWrt

按 [tutorial/](tutorial/README.md) 的顺序做：准备镜像和 PE → 写盘与首次启动 → 网络配置 → 根分区扩容。做完后软路由能上网，电脑能打开 LuCI，根分区有足够空间。

### 第二步：把 Skill 装进 AI 助手

| 你用的助手 | 安装方式 |
|---|---|
| DSH | 把 `skills/openwrt-reality-gateway/` 复制到 `~/.dsh/skills/` |
| Claude Code | 复制到 `~/.claude/skills/`，或作为插件安装（附带三个快捷命令） |
| Claude 应用（网页/桌面聊天） | 把该文件夹打成 ZIP 上传；只能讲解，不能代你执行 |

详细命令见 [tutorial/04-安装Skill/README.md](tutorial/04-安装Skill/README.md)。

### 第三步：让 AI 助手先体检、再配置

把 [环境信息模板](tutorial/05-用AI助手配置网关/01-环境信息模板.md) 填好，配合 [提示词](tutorial/05-用AI助手配置网关/02-目标与提示词.md) 交给 AI 助手。原则只有一条：**先只读体检，再逐阶段修改；每次修改前备份、修改后验证、失败能回滚。**

不用 AI 助手也可以：`skills/openwrt-reality-gateway/` 下的文档本身就是按阶段写的操作手册，照着 [CHECKLIST.md](skills/openwrt-reality-gateway/CHECKLIST.md) 手动做即可。

## 仓库结构

```text
openwrt-reality-gateway/
├── README.md                     本文件
├── DISCLAIMER.md                 法律声明与免责条款（必读）
├── LICENSE                       许可说明（文档 CC BY-NC-SA 4.0，.sh/.ps1 脚本与模板 MIT）
├── tutorial/                     第一部分：安装 OpenWrt 的教程
│   ├── 01-准备镜像和PE/
│   ├── 02-写盘与首次启动/
│   ├── 03-网络配置/
│   ├── 04-安装Skill/
│   ├── 05-用AI助手配置网关/
│   └── 99-故障速查.md
├── skills/
│   └── openwrt-reality-gateway/  第二部分：Skill（DSH 与 Claude 通用）
│       ├── SKILL.md              入口：流程、安全规则、占位符表、文件索引
│       ├── CHECKLIST.md          分阶段勾选清单与验收总表
│       ├── references/           00–15 共 16 份参考文档
│       ├── templates/            Xray、mihomo、防火墙三份配置模板
│       └── scripts/              只读体检脚本、客户端检测脚本、演练步骤
├── assets/                       首页用的分隔线图形
├── commands/                     Claude Code 插件的三个快捷命令
└── .claude-plugin/               Claude Code 插件与市场清单
```

## Skill 内容一览

| 阶段 | 内容 | 文档 |
|---|---|---|
| 0 | 前置条件与硬件选型 | [11](skills/openwrt-reality-gateway/references/11-prerequisites.md)、[13](skills/openwrt-reality-gateway/references/13-hardware-sizing.md) |
| 1 | 线路与 IP 可达性检查 | [01](skills/openwrt-reality-gateway/references/01-line-and-ip-check.md) |
| 2 | VPS 初始化与 Xray REALITY | [02](skills/openwrt-reality-gateway/references/02-vps-xray-reality.md) |
| 3–4 | 软路由只读体检、离线安装 Nikki | [03](skills/openwrt-reality-gateway/references/03-openwrt-baseline.md)、[04](skills/openwrt-reality-gateway/references/04-nikki-offline-install.md) |
| 5 | mihomo 配置逐段讲解 | [05](skills/openwrt-reality-gateway/references/05-mihomo-profile.md)、[00](skills/openwrt-reality-gateway/references/00-architecture.md) |
| 6 | 断网保护与 TPROXY | [06](skills/openwrt-reality-gateway/references/06-failclosed-killswitch.md) |
| 7 | 客户端检查 | [07](skills/openwrt-reality-gateway/references/07-client-hygiene.md) |
| 8 | 验收与演练 | [08](skills/openwrt-reality-gateway/references/08-verification.md) |
| — | 排障表（现象 → 原因 → 解决 → 验证） | [09](skills/openwrt-reality-gateway/references/09-troubleshooting.md) |
| 可选 | iOS / Android 设备接入 | [12](skills/openwrt-reality-gateway/references/12-ios-client.md)、[14](skills/openwrt-reality-gateway/references/14-android-tablet-onexray.md) |

## 保护好你自己的信息

- 仓库里所有 `{{...}}` 都是占位符。**你的真实 IP、UUID、密钥、密码只留在自己电脑上**，不要写回仓库目录，不要提交到任何公开位置。
- 提 Issue 或贴日志前先打码：公网 IP、UUID、公钥、shortId、WiFi 名、主机名、截图里的面板和账号信息。
- 分享链接（`vless://…`）等同密码，不要发到群里或截图里。
- 只把服务用于你自己；不要共享、不要转售。

## 参与

欢迎提交勘误和改进。提交前请确认：不含任何真实地址和凭据；不含二进制文件和截图；改动在你自己的环境里验证过，并写明软件版本。

## 版本

当前版本：**v1.0.0**。版本号的写法是 `主版本.次版本.修订号`，README 徽章、`SKILL.md`、插件清单和 git 标签四处保持一致。

| 发生了什么 | 哪一位加一 | 例子 |
|---|---|---|
| 照旧版本配好的环境，必须改动才能继续用 | 主版本 | 分组名、占位符、模板结构或防火墙规则名变了；支持的 OpenWrt 大版本换了 |
| 新增内容，旧环境不受影响 | 次版本 | 新增一种客户端的接入文档、新的检测项、新的命令 |
| 修正与澄清 | 修订号 | 改正命令或错别字、补充说明、修脚本缺陷 |

每个版本对应一个以 `v` 开头的 git 标签，改了什么、在哪些软件版本上实测过，都写在 [CHANGELOG.md](skills/openwrt-reality-gateway/CHANGELOG.md) 里。

## 二次开发与分支

欢迎 Fork 出自己的版本。为了让后来的人分得清谁是谁，请注意：

- **许可**：文档采用 CC BY-NC-SA 4.0，改编后须署名（写明原仓库地址和你所基于的版本）、不得商用、并以相同许可发布；脚本与模板采用 MIT，保留版权声明即可。
- **版本号**：在你所基于的上游版本后面加自己的标识，例如 `v1.0.0+yourname.1`。不要直接占用上游还没发布的版本号。
- **改名**：分支要作为插件单独安装时，请修改 `.claude-plugin/plugin.json` 和 `marketplace.json` 里的名字，以及 README 徽章和安装命令里的仓库路径，避免和上游同名冲突。Skill 的目录名必须与 `SKILL.md` 里的 `name` 一致。
- **实测版本**：换了适配的软件版本（OpenWrt、Xray、mihomo、Nikki）时，请更新 `SKILL.md` 第 2 节的版本表，并标明哪些部分没有实测。
- **隐私**：提交前检查没有带入自己的真实 IP、密钥、主机名和截图。

想把改进合回本仓库，直接提 Pull Request。

## 许可

- 文档：[CC BY-NC-SA 4.0](LICENSE-CC-BY-NC-SA-4.0.txt)（署名、**禁止商业使用**、相同方式共享）
- 脚本（`.sh`、`.ps1`）与配置模板：[MIT](LICENSE-MIT)

范围划分见 [LICENSE](LICENSE)。

## 致谢

本项目只是使用记录，功劳属于这些开源项目的作者：[OpenWrt](https://github.com/openwrt/openwrt)、[Xray-core](https://github.com/XTLS/Xray-core)、[mihomo](https://github.com/MetaCubeX/mihomo)、[OpenWrt-nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)、[meta-rules-dat](https://github.com/MetaCubeX/meta-rules-dat)。完整引用见 [10-github-references.md](skills/openwrt-reality-gateway/references/10-github-references.md)。

本项目与上述项目及文中提到的任何公司、产品均无隶属或合作关系。

### 写在最后

<img src="assets/divider.svg" alt="" width="100%" height="4">

我只是一个普通人，却在这个时代遇到了并不普通的 AI 软件。

等我把这个项目磕磕绊绊地做出来，才明白：一个真正项目的落地，往往只源于最初那一丝微小的念头。

那一刻，我忽然理解了 DeepSeek 为什么要把模型向全世界开源；也忽然读懂了简中互联网上流传的那三张图

> 天才，就是 1% 的灵感加 99% 的 Token。
>
> 如果我能够看得更远，那是因为我站在人类文明与智慧的肩膀上。
>
> 如果我有足够的 Token，我就能改变世界。

所以我把这个项目也开源出来，希望能帮到同样从一个念头出发的人。

回看工业革命以来的历史，真正的跃迁从来不只是新工具的出现，而是人找到了新的力量。

珍妮纺纱机让一名纺工同时纺出好几根纱；蒸汽机让动力摆脱了人力、畜力与河流的束缚，工厂不再只能依水而建。当机器纺得比人更快，人的体力便不再是生产的瓶颈。

今天，机器造出芯片，芯片产出算力，算力化作 Token；这些 Token 又回到每一个普通人手里，放大人的思考、创作与想象。

机器替代了人的手，算力延伸了人的脑；而方向，始终由人决定。

如果说前三次工业革命放大的是人的体力、能量与信息能力，那么这一次，被放大的是人的认知与创造力。

我想，我们正走在第四次工业革命的路上。

而每一个普通人的念头，都可能是这条路上的一个起点。

<img src="assets/divider.svg" alt="" width="100%" height="4">
