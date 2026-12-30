# 软路由 GRUB 开机必须按回车 — 原因与修复

> 占位符说明：`{{ROUTER_LAN_IP}}` 是你的软路由 LAN 地址（示例 192.168.10.1）；`{{ROOT_PARTUUID}}` 是你机器上 `cat /boot/grub/grub.cfg` 里看到的值。
> 本文是**必做步骤**，不是可选的排查记录；修复后每次开机应自动进入系统。

> 设备：OpenWrt x86_64 软路由（NVMe 启动，UEFI）
> 现象：每次开机停在 GNU GRUB 2.12 菜单，必须按一次回车才进系统
> 结论：**不是 timeout 被设成 -1，而是 GRUB 把串口当键盘输入，串口噪声的杂散字节被当成按键，导致倒计时被立即取消**

---

## 1. 环境信息

| 项目 | 值 |
|---|---|
| 系统 | OpenWrt（x86_64） |
| 引导 | GNU GRUB 2.12，UEFI 启动 |
| 管理地址 | `http://{{ROUTER_LAN_IP}}/cgi-bin/luci/` |
| 磁盘 | `/dev/nvme0n1`（示例，按实际替换） |
| 分区 | `nvme0n1p1` 16 MB vfat = `/boot`（ESP）；`nvme0n1p2` 104 MB = rootfs；另有一个约 239 KB 的 `bios_grub` 小分区 |
| 键盘 | USB 键盘 |
| 串口 | 内核参数带 `console=ttyS0,115200n8`，GRUB 也启用了 serial |

注意：`/etc/default/grub` **不存在**，系统没有 grub2 工具链（无 `grub-mkconfig`），所以只能直接改 `/boot/grub/grub.cfg`。

---

## 2. 最初的错误诊断（记录下来避免再踩）

常见的误判是：

> "GRUB 的超时时间被设成了无限等待（timeout = -1），所以它永远停在这里等你按回车。"

**这个诊断是错的。** 实际配置一直是 `set timeout="5"`。错误诊断的特征是：只凭"没有倒计时文字"就推断 timeout=-1，而没有去读配置文件确认。教训：**先 `cat` 配置，再下结论。**

---

## 3. 实际根因

`/boot/grub/grub.cfg` 的开头是：

```
serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1 --rtscts=off
terminal_input console serial; terminal_output console serial

set default="0"
set timeout="5"
```

因果链：

1. `terminal_input console serial` —— GRUB 同时从"显示器键盘"和"COM 串口"两个输入源读取按键；
2. `--rtscts=off`（无硬件流控），且串口 RX 悬空/无设备时，串口驱动会读到 0xFF 之类的无效字节；
3. GRUB 不区分来源，**任何输入源上的任何字节都算"用户按了键"**；
4. GRUB 规则：**倒计时期间一有按键事件，立即取消倒计时，转为无限等待**；
5. 所以 `timeout` 写 5、15、60 都一样，倒计时刚启动就被打断；连 `The selected entry will be started automatically in Xs` 这行提示都来不及显示（所以屏幕上看不到倒计时文字）。

一句话：**串口输入让 GRUB 以为"用户正在按键"，于是永远在等"下一个键"。**

---

## 4. 排查过程与关键实验

| # | 实验 | 结果 | 说明 |
|---|---|---|---|
| 0 | `cat /etc/default/grub` | 文件不存在 | 排除“用 grub-mkconfig 重新生成配置”这条路 |
| 0 | `grep -n "timeout" /boot/grub/grub.cfg` | `set timeout="5"` | **推翻 timeout=-1 的诊断** |
| 1 | 停在菜单，手离开键鼠等 30 秒 | 不自动进系统 | 不是"没注意看倒计时" |
| 2 | 拔掉 USB 键盘开机 | 不自动进系统 | 排除键盘/KVM 杂散按键 |
| 3 | 把 timeout 从 5 改成 15 | 仍无倒计时、不自动进系统 | 排除"时长太短"，说明倒计时被取消 |
| 4 | **`sed` 把 `terminal_input console serial` 改成 `terminal_input console`** | **出现 15 秒倒计时，自动进系统** | **定位成功：串口输入是元凶** |

对照检查（确认没有第二个 ESP、没有别的配置文件）：

```sh
find /boot -iname '*.cfg'        # 只有 /boot/grub/grub.cfg
cat /proc/partitions             # 只有 nvme0n1p1 是 16MB 的 ESP
```

`dmesg | grep -i hid` 显示只有该 USB 键盘，无异常 HID 设备。

---

## 5. 修复方法与命令

### 5.1 备份

```sh
cp /boot/grub/grub.cfg /boot/grub/grub.cfg.bak
```

### 5.2 关键修改（去掉串口输入，保留串口输出）

```sh
sed -i 's/^terminal_input console serial;/terminal_input console;/' /boot/grub/grub.cfg
head -3 /boot/grub/grub.cfg
```

改完应为：

```
serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1 --rtscts=off
terminal_input console; terminal_output console serial
```

含义：**串口仍然输出**（串口上照常能看到 GRUB 画面），但**不再从串口读键盘**。

### 5.3 把超时改回 5 秒（推荐值）

```sh
sed -i 's/^set timeout=.*/set timeout="5"/' /boot/grub/grub.cfg
grep -n "set timeout\|terminal_input" /boot/grub/grub.cfg
```

为什么不用 0：`0` 会让菜单一闪而过，以后想进 `OpenWrt (failsafe)` 几乎来不及按键。3～5 秒兼顾"免按键"和"可救急"。

### 5.4 可选：强制显示倒计时样式

在 `set timeout="5"` 下方可加一行（一般不需要）：

```
set timeout_style=menu
```

### 5.5 最终生效的配置（完整）

```
serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1 --rtscts=off
terminal_input console; terminal_output console serial

set default="0"
set timeout="5"
search -l kernel -s root

menuentry "OpenWrt" {
        linux /boot/vmlinuz root=PARTUUID={{ROOT_PARTUUID}} rootwait  console=tty1 console=ttyS0,115200n8 noinitrd
}
menuentry "OpenWrt (failsafe)" {
        linux /boot/vmlinuz failsafe=true root=PARTUUID={{ROOT_PARTUUID}} rootwait  console=tty1 console=ttyS0,115200n8 noinitrd
}
```

验证：重启后应出现 `The selected entry will be started automatically in 5s`，数字每秒递减，5 秒后自动进系统。

---

## 6. 回滚步骤

```sh
# 整体回滚到修改前（注意：备份里仍带串口输入那行，回滚后开机又会卡住）
cp /boot/grub/grub.cfg.bak /boot/grub/grub.cfg

# 仅回滚 timeout（保留串口输入的修复）
sed -i 's/^set timeout=.*/set timeout="5"/' /boot/grub/grub.cfg
```

GRUB 层救急（配置写坏也不至于变砖）：

- 菜单界面按 `e`：临时编辑当前条目再启动
- 按 `c`：进入 GRUB 命令行
- 临时恢复串口键盘：`terminal_input serial console` 然后 `normal`

---

## 7. 升级后复查清单（每次 sysupgrade / 重刷固件后）

OpenWrt x86 的升级镜像可能自带 grub.cfg，**升级后本修复可能被覆盖**。升级完重启进入系统后执行：

```sh
head -3 /boot/grub/grub.cfg
grep -n "set timeout" /boot/grub/grub.cfg
```

- [ ] 第 2 行是 `terminal_input console; terminal_output console serial`（**不能有** `serial` 出现在 `terminal_input` 里）
- [ ] `set timeout="5"`（不是 `-1`，也不是别的值）
- [ ] 重启一次，确认出现倒计时并自动进系统
- [ ] 若被覆盖：重新执行第 5.2、5.3 节两条 `sed`，再备份一份新的 `.bak`

其他注意：

- 内核参数里的 `console=ttyS0,115200n8` 是**内核日志**用的，与 GRUB 的 `terminal_input serial` 无关，不需要动
- `/boot/grub/grub.cfg.bak` 是"改坏前"的备份，GRUB 不会读取它，留着无妨
- 不要在 `/etc/config/` 里做任何改动，本问题与网络配置无关

---

## 8. 如果以后又出现"开机要按回车"，按这个顺序查

1. `head -3 /boot/grub/grub.cfg` —— 是否被升级覆盖成 `terminal_input console serial`
2. `grep -n "set timeout" /boot/grub/grub.cfg` —— timeout 是否被改回 -1 或 0
3. 是否新插了串口设备（UPS、交换机 console、USB 转串口、调试线）—— 拔掉再试
4. 是否新插了键盘/KVM/HUB —— 拔掉键盘开机对照
5. 判断文件是否真被读取：把 `menuentry "OpenWrt"` 临时改成 `menuentry "OpenWrt TEST"`，看菜单标题是否变化；变了说明读的是这份文件，没变说明固件 EFI 启动项指向别处

---

## 9. 附录：一次完整可复制的操作序列

```sh
# 1) 备份
cp /boot/grub/grub.cfg /boot/grub/grub.cfg.bak

# 2) 去掉串口输入
sed -i 's/^terminal_input console serial;/terminal_input console;/' /boot/grub/grub.cfg

# 3) 超时设 5 秒
sed -i 's/^set timeout=.*/set timeout="5"/' /boot/grub/grub.cfg

# 4) 检查
head -3 /boot/grub/grub.cfg
grep -n "set timeout" /boot/grub/grub.cfg

# 5) 重启验证（应看到 5 秒倒计时并自动进系统）
reboot
```
