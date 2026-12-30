# 13. 软路由硬件选型（目标：500Mbps 加密代理转发）

> 适用场景：x86_64 + 官方 OpenWrt 24.10.x + Nikki（mihomo-meta）+ VPS 端 Xray VLESS+REALITY+Vision，按规则透明代理。
> 结论：500Mbps 加密代理转发的瓶颈在 **CPU 单核 / AES-NI 与网卡**，不在内存和硬盘；mihomo 的 TPROXY 转发和 REALITY/TLS 都在用户态完成，**硬件 NAT offload 帮不上忙**。

---

## 0. 参考基线（量级对照，非强制）

| 项 | 参考值 | 说明 |
|---|---|---|
| CPU | 4 核、支持 AES-NI 的低功耗 x86_64 | 加密转发能力充足 |
| 内存 | ≥4GB | 系统空闲占用约 200MB 以内；mihomo 常驻约 100MB 以内；未开 swap |
| 存储 | ≥32GB SSD | 根分区占用不到 1GB；`/etc/nikki` 约几十 MB（主要是 GeoIP/GeoSite 数据） |
| 网卡 | 2×1GbE 千兆网口 | 链路 1000Mbps |
| 系统 | OpenWrt 24.10.8，内核 6.6.144 | Nikki 2026.10.10-r1、luci-app-nikki 1.26.2、mihomo-meta 1.19.32 |
| 负载 | 空闲 load 0.00、CPU 0% | 无 VM/Docker 时非常轻 |

> 这组数据说明"能跑"的量级，不要求照搬；500Mbps 选型看第 2 节。

---

## 1. 选型表（按优先级）

| 部件 | 最低 | 推荐 | 预算充足 |
|---|---|---|---|
| CPU | N5105 / N5095（4C4T，AES-NI） | **N100 或 N150**（4C4T，6W，AES-NI + AVX2） | i3-N305（8C8T，15W）；需要跑多 VM 再考虑更高规格 |
| 内存 | 1GB（紧张，实用起步 2GB） | **4GB** | 8GB–16GB（16GB 只有 Docker/VM 才需要） |
| 硬盘 | 8GB eMMC/SSD（实用 16GB 起） | **64GB SSD/NVMe**（32GB 也可） | 128–256GB NVMe |
| 网卡 | 2×1GbE | **2×2.5GbE（Intel i226-V）** | 4×2.5GbE 或万兆 |

**为什么：**

- **CPU**：mihomo TPROXY 每包处理 + Xray REALITY 加密都在用户态，吃单核频率和 AES-NI；没有 AES-NI 的老 CPU、2 核 Celeron（N4000/N4020/J4005）不适合 500Mbps。
- **N100 vs N150**：核心/功耗相同，N150 频率略高，差异很小，**哪个便宜买哪个**。
- **N305**：8 核 15W，对纯 500M 路由过剩；它的价值在同时跑 PVE/Docker/多虚拟机。
- **内存**：OpenWrt + mihomo + Geo 数据空闲约 200–300MB；1GB 能跑但升级/装 LuCI 插件会紧，2GB 起步、4GB 舒服。
- **硬盘**：系统 + Nikki 依赖约 170MB 级；8GB 是底线但 eMMC 写入寿命和升级空间都紧，16GB 实用，64GB SSD 是价格与余量的平衡点。
- **网卡**：1GbE 跑 500M 够用；2.5G 为后续千兆以上宽带/内网预留，且 i226-V 比杂牌 2.5G 稳。

---

## 2. 整机三档建议

| 档位 | 配置 | 适用 |
|---|---|---|
| 最省 | N5105/N5095 + 4GB + 16/32GB eMMC + 双千兆 | 只做 500M 级透明代理 |
| **推荐** | N100/N150 + 4GB（或 8GB）+ 64GB SSD + 双 2.5G | 性价比与余量平衡 |
| 预算充足 | i3-N305 + 16GB + 256GB NVMe + 4×2.5G | 以后要跑 PVE/Docker/多 VM |

> 注意散热与供电：N100/N150 可无风扇机箱；N305 建议带风扇或金属散热壳，长期满转发稳定性优先。

---

## 3. 端到端提醒（别只盯软路由）

- 500Mbps 是**软路由本地转发能力**；实际代理吞吐还受 VPS 带宽/CPU/跨境线路限制。
- 端到端速度受 VPS 带宽上限约束（小规格 VPS 常见为百兆级）；**换更强的软路由不会超过 VPS 上限**。
- 要端到端达到 500Mbps，需同步升级 VPS 带宽/CPU/线路，并确认国内线路晚高峰表现。
- 本选型针对"只做路由/代理"；要虚拟化多开，按"预算充足"档并加散热。

---

## 4. 只读自检（到货/开工前）

在路由器上执行（全部【只读】）：

```sh
grep -m1 'model name' /proc/cpuinfo
grep -m1 flags /proc/cpuinfo | tr ' ' '\n' | grep -E '^(aes|avx2|sse4_2|sha_ni)$'
free -m
df -h /
cat /sys/class/net/eth0/speed
```

期望：

- `flags` 里有 `aes`（有 `avx2` 更好）；
- 内存总量 ≥2GB（推荐 4GB）；
- 根分区可用 ≥16GB（底线 8GB）；
- `eth0` 链路为 `1000` 或 `2500`。

---

## 5. 买到这些要避开

- 2 核 Celeron（N4000/N4020/J4005 等）或无 AES-NI 的老 CPU 当 500Mbps 底线；
- ARM 小盒子（R2S/R4S/R5S 一类）硬扛 500Mbps REALITY 代理；
- USB 网卡做 WAN/LAN（稳定性与吞吐都不行）；
- 8GB 以下低端 eMMC 做长期日志/升级盘；
- 只写"千兆/2.5G 网口"却不说 CPU 型号的杂牌盒子。
