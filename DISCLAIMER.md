# 法律声明与免责条款

**使用本仓库的任何内容（包括按其操作、复制或再分发）之前，请完整阅读以下条款。继续使用即表示你理解并接受这些条款；不接受请不要使用。**

English summary is at the end of this file.

---

## 1. 本项目是什么，不是什么

- 本仓库是**个人学习与技术研究的记录**：一份在自有设备上安装 OpenWrt 的教程，以及一份供 AI 编程助手使用的家庭网关配置手册（Skill）。
- 本仓库**只包含文档、配置模板和检测脚本**。不包含、不提供、不出售、不代售任何服务器、节点、账号、订阅、线路或二进制程序，也不提供任何形式的代搭建、代运维或技术保证。
- 本仓库**非商业**。作者未因本项目获得任何收益，也不接受以本项目为由的任何付费请求。
- 文中提到的全部第三方软件（OpenWrt、Xray、mihomo、Nikki 及各客户端应用等）均为各自权利人所有，本仓库未收录其源码或程序本体，仅引用其公开文档与下载地址。

## 2. 你必须自行确认并遵守所在地法律

- **各国家和地区对跨境联网、加密通信、网络接入方式的管理规定不同。** 在你所在的国家或地区，自行建立或使用本仓库所述的网络网关是否合法，由你自己负责查明。**如果在你所在地不合法，或者你无法确定，请不要实施本仓库中的任何操作。**
- **关于中国大陆的特别提示。** 中国大陆对国际联网实行管理，相关规定包括但不限于《中华人民共和国计算机信息网络国际联网管理暂行规定》《计算机信息网络国际联网安全保护管理办法》《中华人民共和国网络安全法》《中华人民共和国电信条例》以及主管部门的相关通知。其中，《中华人民共和国计算机信息网络国际联网管理暂行规定》第六条规定：“计算机信息网络直接进行国际联网，必须使用邮电部国家公用电信网提供的国际出入口信道。任何单位和个人不得自行建立或者使用其他信道进行国际联网。”违反该条的，可能被公安机关责令停止联网、给予警告、并处罚款。（条文引自该规定的公开文本，请以国家法律法规数据库中的现行有效版本为准。）未经许可对外提供或经营此类接入服务，可能承担更严重的行政乃至刑事责任。**位于中国大陆境内的读者应当以现行有效的法律法规原文和主管部门的要求为准，本项目不建议、不鼓励、也不协助任何人违反上述规定。**
- **关于美国及其他司法辖区。** 不得将本仓库内容用于违反出口管制与经济制裁法律、未经授权访问他人计算机系统、或其他违法目的。
- 以上内容只是提示，**不是法律意见**。作者不是律师，对任何司法辖区的法律状态不作任何陈述或保证。需要确定性的结论请咨询具备执业资格的律师。

## 3. 你必须遵守第三方服务的条款

- 许多在线服务（包括但不限于人工智能、流媒体、支付、应用商店等）在其服务条款中规定了支持的国家和地区，并可能禁止通过代理、VPN 等方式从不受支持的地区访问。**通过技术手段改变或隐藏访问来源，可能违反这些服务的条款，后果包括但不限于限制功能、终止服务、封禁账号且不予退款。**
- 本项目不鼓励、不支持任何违反第三方服务条款的行为，也不对因此产生的任何后果负责。是否使用某项服务、是否符合其条款，由你自行判断并承担全部后果。
- 文档中出现的服务名称与域名（例如用于连通性验证的回显页面、规则模板里的示例域名集合）**仅作为技术示例**，不代表这些服务允许此类访问方式，也不代表与其存在任何合作或认可关系。
- 你还必须遵守你的宽带运营商、服务器提供商、域名与应用商店等各方的服务条款和可接受使用政策。

## 4. 作者不支持的用途

本仓库的内容不是为以下用途而写的，作者不支持、也不希望任何人将其用于：

1. 任何违反你所在地或服务器所在地法律法规的活动；
2. 对外提供、出租、出售、共享代理或网络接入服务，或任何形式的经营活动；
3. 未经授权访问、扫描、攻击、干扰任何计算机系统或网络；
4. 传播违法信息，侵犯他人知识产权、隐私或其他合法权益；
5. 规避经济制裁、出口管制或其他法律上的限制；
6. 注册、买卖、共享账号，或以欺骗手段获取任何服务的资格或优惠。

## 5. 无担保

本仓库的全部内容按**“现状”**提供，不附带任何明示或默示的担保，包括但不限于适销性、特定用途适用性、准确性、完整性、安全性和不侵权。

- 文档只在其中注明的软件版本和硬件环境下由作者本人验证过（标注“未实测”以及 `KNOWN-ISSUES.md` 所列的部分除外）；在其他版本或环境下可能不适用，甚至造成损害。
- 文档与脚本可能存在错误或疏漏。软件版本、网络环境、服务方策略随时变化，内容可能已经过时。
- 作者没有义务更新、修正或回答问题。

## 6. 风险自负与责任限制

按本仓库内容操作存在实际风险，包括但不限于：

- 路由器或服务器无法启动、配置损坏、数据丢失；
- 家庭网络中断，影响其他家庭成员或设备；
- 防火墙、SSH 等配置不当导致设备暴露在公网或被入侵；
- 服务器 IP 不可达、被服务商回收，或因违反其政策而被停机；
- 第三方服务限制或封禁账号、拒绝退款；
- 因违反法律法规而承担行政、民事或刑事责任。

**以上全部风险由使用者自行承担。** 在适用法律允许的最大范围内，作者及贡献者不对因使用或无法使用本仓库内容而产生的任何直接、间接、附带、特殊、惩罚性或后果性损失承担责任，无论该责任基于合同、侵权还是其他法律理论，也无论是否已被告知发生该损失的可能性。

## 7. AI 助手相关的额外提示

本仓库中的 Skill 会指导 AI 编程助手在你的电脑上执行命令，并通过 SSH 操作你的路由器和服务器。

- AI 助手可能出错。**每一条会修改配置的命令，都应由你本人看懂并确认后再执行。**
- 不要把密码、私钥、UUID 等敏感信息粘贴到对话里；不要把填好真实信息的模板提交到任何公开位置。
- 你对 AI 助手代你执行的一切操作负责。

## 8. 商标与无关联声明

OpenWrt、Xray、mihomo、Nikki、Debian、Windows、Chrome、iPhone、Android、Claude、Anthropic、Google、OneXray、MacroDroid、DeepSeek 以及文中出现的其他名称与标识，均为其各自权利人的商标或注册商标。本项目是独立的个人项目，**与上述任何公司、组织或项目均无隶属、合作、赞助或认可关系**。提及这些名称仅为说明技术兼容性。

## 9. 许可

- 文档（教程、Skill 的说明与参考文档）以 CC BY-NC-SA 4.0 许可发布：须署名、**禁止商业使用**、改编后须以相同方式共享。
- `scripts/` 下的 `.sh`、`.ps1` 脚本与 `templates/` 下的配置模板以 MIT 许可发布。
- 详见仓库根目录的 `LICENSE`。本声明不限制许可证已经授予的著作权许可；许可证也**不免除你遵守适用法律和第三方条款的义务**。

## 10. 其他

- 本声明的任何条款被认定为无效或不可执行的，不影响其余条款的效力。
- 作者可随时修改本声明或删除本仓库，恕不另行通知。
- 如你认为本仓库的内容侵犯了你的合法权益，请通过本仓库的 Issue 联系，作者核实后会及时处理。

---

## English summary

This repository is a personal, non-commercial record of learning and technical research. It contains documentation, configuration templates and diagnostic scripts only. It does not provide, sell or operate any server, node, account, subscription or network access service, and it does not redistribute any third-party software.

- **Check your local law first.** Rules on cross-border networking, encryption and network access differ between jurisdictions, and in some places (including mainland China) building or using a private cross-border channel without authorization may be unlawful. You alone are responsible for determining whether anything described here is lawful where you are. If it is not, or if you are unsure, do not do it.
- **Respect third-party terms.** Many online services restrict the regions they support and prohibit access through proxies or VPNs. Changing or hiding where you connect from may breach those terms and can lead to suspension or termination without refund. This project does not encourage or support breaching any service's terms. Service names and domains appear only as technical examples.
- **Uses the author does not support.** No unlawful activity; no providing, renting, selling or sharing proxy or access services; no unauthorized access to systems; no evasion of sanctions or export controls; no account trading or sharing.
- **No warranty, no liability.** Everything is provided "as is", verified only by the author on the versions stated (except the parts marked untested or listed in `KNOWN-ISSUES.md`). To the maximum extent permitted by law, the author and contributors are not liable for any damage or loss, including device failure, network outage, security exposure, account suspension or legal liability.
- **Not legal advice.** The author is not a lawyer.
- **No affiliation.** All product and company names are trademarks of their respective owners. This project is not affiliated with, sponsored by or endorsed by any of them.
- **License.** Documentation: CC BY-NC-SA 4.0 (non-commercial). `.sh`/`.ps1` scripts and templates: MIT. This notice does not restrict the copyright permissions those licenses grant. See `LICENSE` in the repository root.

If the Chinese and English texts differ, the Chinese text prevails.
