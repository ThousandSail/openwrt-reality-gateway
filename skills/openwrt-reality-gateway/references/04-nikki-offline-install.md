# 04 · OpenWrt 离线安装 Nikki 与依赖

> 目的：在"路由器连不上 GitHub"的环境里，把 Nikki（LuCI 插件 + mihomo 内核）完整装上，并验证服务可启动。
> 适用：x86_64、OpenWrt 24.10.x、opkg。实测包：`nikki` **2026.10.10-r1**、`luci-app-nikki` 1.26.2、`mihomo-meta` 1.19.32（注意：release 标签是 v1.26.2，但 `nikki` 包的 opkg 版本号是日期式）。

---

## 0. 前置条件

- 已按 03 确认：`opkg update` 可用、剩余空间 ≥ 1GB（x86 镜像写盘后根分区默认只有约 100 MB，不够时先扩容根分区，做法见仓库 `tutorial/03-网络配置/03-根分区扩容.md`）、没有旧代理插件残留。
- 知道路由器架构：`uname -m` = `x86_64`，`cat /etc/openwrt_release` = `24.10.x`。
- 能从电脑访问路由器 SSH（dropbear）。

---

## 1. 装依赖（【会修改】+【需用户确认】）

```sh
opkg update
opkg install ca-bundle curl yq ip-full kmod-inet-diag kmod-nft-socket \
             kmod-nft-tproxy kmod-tun kmod-dummy
```

**作用：**

| 包 | 用途 |
|---|---|
| `ca-bundle` / `curl` | DoH、订阅、geox 下载 |
| `yq` | Nikki 合并配置（mixin）时用 |
| `ip-full` | `ip rule`/`ip route` 的完整功能（TPROXY 需要） |
| `kmod-nft-tproxy` | TPROXY 必需 |
| `kmod-nft-socket` / `kmod-inet-diag` | mihomo 的 socket 诊断/透明代理 |
| `kmod-tun` | TUN 模式需要（即使最终用 TPROXY 也建议装，便于排障） |
| `kmod-dummy` | mihomo 启动时的虚拟网卡探测 |

**期望：** 每个包 `Installing ...` 且无 `Collected errors`。

**失败：** 若某个 kmod 找不到，先 `opkg update` 再试；仍失败说明源里没有对应内核版本，需要换固件或改用自带内核的包。

---

## 2. 下载 Release 包（在电脑上，【只读】）

GitHub 直连不通时用镜像（镜像可用性会变，多备几个）：

```text
https://ghfast.top/https://github.com/nikkinikki-org/OpenWrt-nikki/releases/download/v1.26.2/nikki_x86_64-openwrt-24.10.tar.gz
https://gh-proxy.com/https://github.com/nikkinikki-org/OpenWrt-nikki/releases/download/v1.26.2/nikki_x86_64-openwrt-24.10.tar.gz
```

> 文件名规则：`nikki_<arch>-openwrt-<version>.tar.gz`。x86_64 选 `x86_64` 且版本段与固件一致（`24.10`）。
> 实测版本：v1.26.2，压缩包 41,241,642 字节，SHA-256 `e8f14657155612f96e651ec452a59cd3e89b3d390c501883917bd8a0de7673fa`（GitHub release 页公布的值，镜像下载后务必比对）。

**校验（可选但建议）：**

```bash
tar -tzf nikki_x86_64-openwrt-24.10.tar.gz | head
```

应能看到 `mihomo-meta_*.ipk`、`nikki_*.ipk`、`luci-app-nikki_*.ipk`、`luci-i18n-nikki-zh-cn_*.ipk`。

---

## 3. 传到路由器

dropbear **不支持 scp 默认走的 SFTP**，所以：

**方式 A：在路由器上直接下载（镜像通的话）**

```sh
cd /tmp
wget -O nikki.tar.gz "https://ghfast.top/https://github.com/nikkinikki-org/OpenWrt-nikki/releases/download/v1.26.2/nikki_x86_64-openwrt-24.10.tar.gz"
tar -tzf nikki.tar.gz | head
```

**方式 B：从电脑 scp（必须加 `-O` 强制旧协议）**

```powershell
scp -O nikki_x86_64-openwrt-24.10.tar.gz root@{{ROUTER_LAN_IP}}:/tmp/nikki.tar.gz
```

WinSCP 用户：协议选 **SCP**（不是 SFTP）。

**方式 C：直接从 Windows 传二进制（首选）**

在 **cmd.exe**（不要用 PowerShell）里执行，cmd 的文件重定向不会改动二进制：

```bat
ssh root@{{ROUTER_LAN_IP}} "cat > /tmp/nikki.tar.gz" < nikki_x86_64-openwrt-24.10.tar.gz
```

只有连 `ssh … "cat >"` 都不可用时，才用 base64 分块；**块大小必须是 3 的倍数**（如 196608），否则每块末尾会带 `=` 填充，拼接后无法解码：

```powershell
# 电脑上切块（196608 = 3 的倍数）
$b=[IO.File]::ReadAllBytes("nikki_x86_64-openwrt-24.10.tar.gz"); $n=0
for($i=0;$i -lt $b.Length;$i+=196608){ [IO.File]::WriteAllBytes("part$n.b64",[Text.Encoding]::ASCII.GetBytes([Convert]::ToBase64String($b[$i..([Math]::Min($i+196607,$b.Length-1))]))); $n++ }
# 逐块：type part$n.b64 | ssh root@{{ROUTER_LAN_IP}} "cat >> /tmp/nikki.b64"
# 路由器上：base64 -d /tmp/nikki.b64 > /tmp/nikki.tar.gz
```

---

## 4. 解压与安装（【会修改】+【需用户确认】）

```sh
cd /tmp
tar -xzf nikki.tar.gz -C /tmp/nikki --one-top-level 2>/dev/null || { mkdir -p /tmp/nikki && tar -xzf nikki.tar.gz -C /tmp/nikki; }
ls /tmp/nikki
opkg install /tmp/nikki/mihomo-meta_*.ipk
opkg install /tmp/nikki/nikki_*.ipk
opkg install /tmp/nikki/luci-app-nikki_*.ipk
opkg install /tmp/nikki/luci-i18n-nikki-zh-cn_*.ipk
```

> 顺序：先内核（mihomo-meta）再主包，最后 LuCI。一次装多个 `*.ipk` 时通配符可能连同依赖顺序出错，分开装最稳。

**期望：**

```sh
opkg list-installed | grep -E 'nikki|mihomo'
# mihomo-meta - 1.19.32
# nikki - 2026.10.10-r1
# luci-app-nikki - 1.26.2
/usr/libexec/mihomo -v
/etc/init.d/nikki status
```

`mihomo -v` 应输出 `Mihomo Meta v1.19.32 ...`；`/etc/init.d/nikki status` 初始应为 `inactive` 或 `running`（未配置时可能为空）。

---

## 5. 装完后的检查

```sh
ls -l /etc/nikki/
ls -l /etc/init.d/nikki
uci show nikki | head
```

- 出现 `/etc/nikki/profiles/` 目录（放 `main.yaml`）。
- LuCI 菜单出现「服务 → Nikki」（没有就 `rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache` 然后刷新页面）。

---

## 6. 常见失败

| 现象 | 原因 | 解决 |
|---|---|---|
| `opkg install` 报 `unknown package architecture` | ipk 架构与固件不符 | 换 `x86_64` 对应包；确认 `DISTRIB_TARGET=x86/64` |
| 报缺依赖 `libc`/`libstdcpp` 版本不符 | 固件版本与包不匹配 | 换 `openwrt-24.10` 对应包 |
| `mihomo: not found` | 包没解出可执行文件 | `opkg files mihomo-meta` 确认路径；必要时重装 |
| 服务起不来 | 缺配置/缺内核模块 | `logread \| grep -i nikki`；确认 `kmod-nft-tproxy` 已装 |
| LuCI 无菜单 | 缓存未刷新 | `rm -rf /tmp/luci-indexcache*` 后刷新 |

---

## 7. 回滚

```sh
/etc/init.d/nikki stop
opkg remove luci-i18n-nikki-zh-cn luci-app-nikki nikki mihomo-meta
rm -rf /etc/nikki
```

> 卸载前如需保留配置，先 `cp -r /etc/nikki /tmp/nikki-backup`（重启会丢 `/tmp`，重要配置存 `/root`）。
