# 01 · 选线、IP 检查与换 IP

> 目的：在花钱部署之前，用 30 分钟确认"这条线能不能用、这个 IP 是否可达"。IP 不可达是这类方案最高频的翻车点，且**开通时就不通**很常见（上一个租户留下的）。

---

## 1. 选线（晚高峰做）

目的：区分"优化线路"和"普通国际线路"。商家给的测试 IP 就够用。

### 1.1 100 次 ping（【只读】）

**Windows：**

```powershell
ping -n 100 {{VPS_IP}}
```

**Linux/macOS：**

```bash
ping -c 100 {{VPS_IP}}
```

记录 `min/avg/max` 与丢包率。参考（实测量级）：

| 线路 | 晚高峰均值 | 丢包 |
|---|---|---|
| 优化回程线路 | 约 150–200ms | 0% |
| 普通国际线路 | 220–300ms，抖动大 | 偶发 |

### 1.2 tracert / mtr（【只读】）

```powershell
tracert -d {{VPS_IP}}
```

```bash
mtr -rwzbc 100 {{VPS_IP}}
```

看**去程**走哪家（国内骨干 → 落地运营商 属于常见组合），**回程**是否走优化回程线路（在 VPS 上 `mtr` 回来更准）。

**完成标准：** 高峰丢包 ≤ 1%，均值可接受；去/回程路径能对上商家宣传。

---

## 2. 判断 IP 是否可达（最重要的一步）

### 2.1 四个信号（同时出现基本就是从本地网络不可达）

1. 家宽 `ping {{VPS_IP}}` 全丢包；
2. TCP `{{VPS_SSH_PORT}}/22/80/443` 全部超时（`Test-NetConnection` / `nc -vz`）；
3. `tracert` 走到**国内骨干路由就断**（例如连续几跳国内骨干地址、约 20ms，之后就 `* * *`）；
4. **同一 /24 的邻居 IP 正常**（关键证据：说明不是你本地网络的问题）。

### 2.2 命令（【只读】）

```powershell
Test-NetConnection {{VPS_IP}} -Port 443 -InformationLevel Quiet
tracert -d {{VPS_IP}}
```

```bash
nc -vz -w 5 {{VPS_IP}} 443
curl -s -o /dev/null -w '%{time_connect}\n' http://{{VPS_IP}}:443/
```

> OpenWrt 自带 curl **不支持 `telnet://`**，测 TCP 端口用 `curl http://ip:port/ -w '%{time_connect}'`，返回值 > 0 即连通（见 09 问题 3）。

### 2.3 交叉验证（排除本地网络问题）

用第三方多点探测（如 check-host.net）走全球节点测 TCP 443：

- 全球节点**全通**、只有国内不通 → 从本地网络到该 IP 被阻断，不是 VPS 坏了。
- 全球节点也大量失败 → 可能是商家网络/防火墙问题，先找商家。

### 2.4 处理

**换 IP**（提工单）：说明"IP 在国内不可达、tracert 在骨干网中断、同段邻居正常"，一般商家会免费换一次。

**新 IP 先测通再部署**（完成标准，缺一不可）：

```text
[ ] 家宽 ping 0 丢包、延迟合理
[ ] TCP {{VPS_SSH_PORT}} / 22 / 443 均通
[ ] tracert 能出国并到达落地运营商/目标 AS
[ ] check-host 全球节点全通
```

> 经验：IP 可能在开通时就不可达，换 IP 后服务端零改动即可用；**不要在未验证新 IP 前就部署 Xray**，否则白折腾。

---

## 3. IP 公开属性查询

**判断顺序：** 先看可达性（第 2 节，最重要），再查 IP 的公开属性。属性只用来留档和排障对照，不是硬性门槛。

| 服务 | 可查内容 | 命令/方式 |
|---|---|---|
| ipinfo.io | `org`、ASN | `curl -s https://ipinfo.io/{{VPS_IP}}/json` |
| ip-api.com | `isp`、`as`、`hosting`、`proxy` | `curl -s "http://ip-api.com/json/{{VPS_IP}}?fields=status,country,isp,org,as,hosting,proxy"` |
| bgp.he.net | ASN 与前缀归属 | 网页手动查 |
| ip2location.com | 归属地与用途类型 | 网页手动查（脚本常被拦） |
| ping0.cc | 归属与类型 | 网页手动查（脚本常被拦） |
| scamalytics.com | 公开信誉与黑名单收录情况 | 网页手动查（脚本常被拦） |
| ip.net.coffee/claude/ | 第三方页面，内含针对特定服务的 IP 评分；本项目不以此为目标，也不认可其结论 | 网关部署完成后，在网关后面的设备上用浏览器打开 |
| api.ip.sb | 当前出口 IP | `curl -s https://api.ip.sb/ip` |
| bash.ws | 出口 IP 与 DNS 解析器位置 | 配合 08 的 DNS 测试 |

> 这些都是第三方服务，会看到你的访问 IP；各家数据库的结论经常互相不一致，仅供参考，不代表任何服务的实际判断。

商家宣传的 IP 类型不一定与检测库的结论一致，以检测结果为准。

**完成标准：** 记录一张 IP 公开属性快照（ASN、`hosting` 等），供换 IP 或排障时对照。

---

## 4. 失败处理与回滚

- 本阶段全部【只读】，无需回滚。
- 若选线不满意：换套餐/退款，别先部署。
- 若 IP 不可达且商家不换：换商家。**换 IP 的成本远低于换商家后的重装成本**，但要先确认新 IP 测通。
