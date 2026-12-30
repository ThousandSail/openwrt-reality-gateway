# 03 · OpenWrt 软路由：只读体检

> 目的：在动任何配置之前，先摸清这台路由器的"底子"：固件、网口、WAN/LAN、防火墙、IPv6、DNS、已有代理残留、能否联网装包。
> 全部命令【只读】。脚本版见 `scripts/router-audit-readonly.sh`（只对部分输出打码，分享前需人工检查）。

---

## 1. 硬件与固件

```sh
cat /etc/openwrt_release
uname -a
grep -c ^processor /proc/cpuinfo   # BusyBox 没有 nproc
free -m
df -h /
lsblk 2>/dev/null | head -20
cat /proc/cpuinfo | grep -m2 'model name'
```

**要看：**

- `DISTRIB_RELEASE` 是否为 `24.10.x`、`DISTRIB_TARGET` 是否为 `x86/64`（决定 ipk 架构）。
- 内存 ≥ 2GB、磁盘可用 ≥ 1GB（Nikki + mihomo + geo 数据约需 100–200MB，留余量）。
- CPU 支持 AES-NI 更好（`grep -o 'aes' /proc/cpuinfo | head -1`）。

**完成标准：** 记录固件版本、架构、内核版本、剩余空间。

---

## 2. 网口与地址

```sh
ip -4 addr show
ip route show
ip -6 addr show
cat /etc/config/network
```

**要看：**

- 哪个口是 WAN（有 DHCP/静态地址、有默认路由），哪个是 LAN（`br-lan`）。
- 是否多层 NAT：例如 WAN 拿到一个与 LAN 不同网段的私有地址，说明上游还有一台路由器/光猫。
- **IPv6 现状**：有 ULA（如 `fdxx:...`）但没有公网 IPv6 地址/前缀，说明没有 IPv6 出口；`ip -6 route` 无默认路由也说明没有 v6 出口。

**完成标准：** 画出"客户端 → 软路由 → 上级路由器 → 光猫 → 互联网"的链路，标注每跳地址（示例：`{{ONT_IP}}`、`{{UPSTREAM_ROUTER_IP}}`、WAN 地址、LAN `{{ROUTER_LAN_IP}}`）。

---

## 3. 防火墙

```sh
/etc/init.d/firewall status
fw4 status 2>/dev/null
uci show firewall | grep -E 'defaults|zone|forwarding' | head -40
nft list ruleset 2>/dev/null | grep -cE 'redirect|tproxy'
```

**要看：**

- `defaults.input/forward/output` 的默认动作（OpenWrt 默认 `forward REJECT`）。
- zone 的 `input/forward` 策略，`masq` 是否为 1。
- 有没有**残留的代理插件规则**（OpenClash/Nikki/ssr-plus 的 redirect/tproxy），有就先清理再装新的。

**完成标准：** 明确"当前 LAN→WAN 转发是否被允许"（这决定后续断网保护的必要性）。

---

## 4. DNS 与 DHCP

```sh
uci show dhcp | head -40
cat /tmp/dhcp.leases 2>/dev/null | head
cat /etc/resolv.conf
netstat -lnup 2>/dev/null | grep ':53'
```

**要看：**

- dnsmasq 的 `domain`、`local`、`server` 选项。
- 是否已启用 `dhcpv6`/`ra`（`dhcp.lan.dhcpv6`、`ra_flags`）。
- 当前上游 DNS（可能是运营商 DNS）。

---

## 5. 外网可达性（决定能不能在线装包）

```sh
opkg update 2>&1 | tail -3
opkg list-installed | wc -l
# 初装时系统里可能还没有 curl，用 wget（BusyBox 自带）或 uclient-fetch
for u in https://downloads.openwrt.org/ https://testingcf.jsdelivr.net/ https://github.com/ https://raw.githubusercontent.com/; do
  if wget -q -O /dev/null -T 8 "$u" 2>/dev/null; then echo "OK   $u"; else echo "FAIL $u"; fi
done
```

**实测结果示例：**

| 目标 | 可用性 |
|---|---|
| OpenWrt 官方源 | ✅ |
| testingcf.jsdelivr.net | ✅ |
| github.com | ❌ 超时 |
| raw.githubusercontent.com | ❌ 超时 |
| pages.dev | ❌ 超时 |

→ 结论：**依赖必须从官方源装，Nikki 必须离线装，规则数据走 jsDelivr 镜像**（见 04、05）。

---

## 6. 输出脱敏（重要）

体检结果如果要发给别人/贴进对话，先打码：

```sh
sh scripts/router-audit-readonly.sh 2>/dev/null | sed -E \
  -e 's#([0-9]{1,3}\.){3}[0-9]{1,3}#<IP>#g' \
  -e 's/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/<UUID>/g' \
  -e 's/(password|secret|token|key|pass)[=: ]+[^ ]+/\1=<REDACTED>/gi' \
  -e 's/(wifi|ssid)[=: ]+[^ ]+/\1=<SSID>/gi'
```

> 打码会连带打掉合法地址（如 `downloads.openwrt.org` 不受影响，但内网 IP 全变 `<IP>`）。只对外分享时用，自己留档可以不打。

---

## 7. 完成标准汇总

```text
[ ] 固件版本、架构、内核、剩余空间已记录
[ ] WAN/LAN 口与地址、是否有上层 NAT 已确认
[ ] 防火墙默认策略与现有代理残留已确认
[ ] DNS/DHCP/IPv6 现状已确认
[ ] OpenWrt 源可用、GitHub 不可用（或反之）已确认
[ ] 体检输出已脱敏
```

**失败处理：** 体检本身不改配置，失败只意味着"信息不全"；但**不要在看不清现状时开始装代理**。
