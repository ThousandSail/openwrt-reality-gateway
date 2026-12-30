# 02 · Debian 12 VPS：初始化 + Xray VLESS/REALITY/Vision

> 目的：把一台裸 Debian 12 变成"只做一件事"的出口：443 上跑 REALITY，验证通过、能扛重启、不暴露多余端口。
> 目标版本：Debian 12 (bookworm)，Xray **26.11.9**（`xray version` 为准）。

---

## 0. 前置条件

- 已通过 VNC/商家控制台登录过 root，**确认 VNC 通道可用**（改 SSH/防火墙前的唯一救援手段）。
- 电脑上已有 SSH 密钥：`type %USERPROFILE%\.ssh\id_ed25519.pub`（没有就 `ssh-keygen -t ed25519`）。
- 已按 01 确认 `{{VPS_IP}}` 在本机可 ping 通、22/443 可连。

> ⚠️ 顺序铁律：**先验证密钥能登录，再关密码登录；先确认 22/443 放行，再启 nftables 默认拒绝**。任何一步顺序反了都可能把自己锁在外面（VNC 是唯一退路）。

---

## 1. 系统初始化（【会修改】）

```bash
apt update && apt -y full-upgrade
apt -y install curl openssl nftables ca-certificates vim
```

**时区与时间同步**（【会修改】）：

```bash
timedatectl set-timezone Asia/Shanghai   # 或 UTC，按习惯
timedatectl set-ntp true
```

**BBR**（【会修改】）：

```bash
printf 'net.core.default_qdisc=fq\nnet.ipv4.tcp_congestion_control=bbr\n' >/etc/sysctl.d/99-bbr.conf
sysctl --system
sysctl net.ipv4.tcp_congestion_control   # 期望输出 bbr
```

**可选：小内存 VPS 加 swap**（【会修改】）：

```bash
fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >>/etc/fstab
```

**期望结果：** `apt -y full-upgrade` 无报错；`sysctl net.ipv4.tcp_congestion_control` 输出 `bbr`。

---

## 2. SSH 密钥登录（【会修改】+【需用户确认】）

### 2.1 上传公钥

在**电脑上**执行（把公钥内容通过标准输入传过去，避免引号问题）：

```powershell
type "$env:USERPROFILE\.ssh\id_ed25519.pub" | ssh root@{{VPS_IP}} "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && wc -l ~/.ssh/authorized_keys"
```

首次连接会提示 `Are you sure you want to continue connecting (yes/no/[fingerprint])?`，输入 `yes`。

**期望：** 输出 `1 /root/.ssh/authorized_keys`；随后 `ssh root@{{VPS_IP}}` 不再要求密码。

### 2.2 关闭密码登录（确认密钥可用之后再执行）

```bash
cat >/etc/ssh/sshd_config.d/00-hardening.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
EOF
sshd -t && systemctl restart ssh
```

**验证：** 保持当前会话不断开，**新开一个终端**再 `ssh root@{{VPS_IP}}`，确认免密登录成功；再 `ssh -o PubkeyAuthentication=no root@{{VPS_IP}}` 应被拒绝。

**失败怎么办：** 立刻用 VNC 登录，删除 `/etc/ssh/sshd_config.d/00-hardening.conf` 并 `systemctl restart ssh`。

---

## 3. 防火墙（【会修改】+【需用户确认】）

只在确认 SSH 可用、且知道 443 要给 Xray 之后开启。

```bash
cat >/etc/nftables.conf <<'EOF'
#!/usr/sbin/nft -f
flush ruleset
table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iif lo accept
    meta l4proto { icmp, ipv6-icmp } accept
    tcp dport { 22, 443 } accept
  }
  chain forward { type filter hook forward priority 0; policy drop; }
  chain output { type filter hook output priority 0; policy accept; }
}
EOF
systemctl enable --now nftables
nft list ruleset
```

**期望：** 新终端 SSH 仍可用；`nft list ruleset` 能看到 `tcp dport { 22, 443 } accept`。

**回滚：** `nft flush ruleset`（VNC 中执行）。

> 端口按需改：如果 SSH 不是 22，把集合里的 22 换成 `{{VPS_SSH_PORT}}`。

---

## 4. 安装 Xray（【会修改】）

```bash
bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install
xray version
```

**期望：** 输出类似 `Xray 26.11.9 (Xray, Penetrates Everything.) ... linux/amd64`；生成 `/usr/local/etc/xray/config.json`、`/etc/systemd/system/xray.service`。

**如果 GitHub 下载慢/失败：** 在本地下载 `Xray-linux-64.zip` 后 `scp` 上去，解压到 `/usr/local/bin/xray` 并手动放好 `geoip.dat`/`geosite.dat`；或用可用的 GitHub 镜像（本 Skill 不绑定具体镜像，按当时可用性选择）。

---

## 5. 生成参数（【只读】，输出含密钥，注意屏幕）

```bash
xray uuid            # → {{XRAY_UUID}}
xray x25519          # → PrivateKey: {{REALITY_PRIVATE_KEY}} / Password: {{REALITY_PUBLIC_KEY}}
openssl rand -hex 8  # → {{REALITY_SHORT_ID}}
```

> **v26 起 `xray x25519` 输出的是 `PrivateKey` 和 `Password`**，`Password` 就是旧文档里的 `PublicKey`，填客户端。
> 反向校验：`xray x25519 -i {{REALITY_PRIVATE_KEY}}` 应输出同一个 Password。

**安全：** 把私钥写进配置后**立即清屏**（`clear`），不要把输出截图/复制到聊天里；如需暂存，写入只有 root 可读的文件（`chmod 600`）并在部署后删除。

---

## 6. 选 REALITY 伪装目标（【只读】+ 下载工具）

目标要求：**TLS 1.3 + h2、证书正规、没套 Cloudflare、国内能直接打开、最好与 VPS 同网段/同网络**。

> ⚠️ **注意：** 扫描他人主机可能违反服务器提供商的可接受使用政策。先确认你的服务商允许，范围只限必要的少量地址；不确定就跳过扫描，直接从知名站点里手工挑选并用 `xray tls ping` 验证。

```bash
cd /root
curl -LO https://github.com/XTLS/RealiTLScanner/releases/download/v0.2.3/RealiTLScanner-linux-amd64
chmod +x RealiTLScanner-linux-amd64
./RealiTLScanner-linux-amd64 -addr {{VPS_IP}} -thread 20 -timeout 5 -out scan.csv
# 给单个地址时，工具会从它向两侧持续扩展扫描：拿到几个候选就按 Ctrl+C 停止
head -5 scan.csv
```

选一个 `feasible=true`、`TLS1.3`、`h2`、证书 issuer 正规的域名，再验证：

```bash
xray tls ping {{REALITY_SNI}}
```

**期望：** 输出 TLS 1.3、ALPN h2、证书信息；再从国内网络 `curl -I https://{{REALITY_SNI}}` 能通。

**注意（远程实测经验）：** 选 CDN 托管的大站虽然能用，但"VPS 与目标不同网络"是可被分析的指纹；服务商允许扫描时，更优做法是从 VPS 同 /24 的站点里选。换目标时**服务端与客户端 SNI 必须同时改**，否则全断。

**失败怎么办：** 换域名重试；`xray tls ping` 失败的不能用。

---

## 7. 写服务端配置（【会修改】+【需用户确认】）

```bash
cp /usr/local/etc/xray/config.json /usr/local/etc/xray/config.json.bak-$(date +%Y%m%d-%H%M)
```

把 `templates/xray-server.json` 替换占位符后写入（或直接编辑）：

```bash
xray run -test -c /usr/local/etc/xray/config.json
```

**期望：** `Configuration OK.`（v26 输出 "configuration test passed" 之类的成功信息）。

**关键字段说明：**

| 字段 | 说明 |
|---|---|
| `network: "raw"` | v26 的写法，等价旧 `tcp` |
| `realitySettings.target` | v26 的写法，等价旧 `dest`，格式 `{{REALITY_SNI}}:443` |
| `flow: "xtls-rprx-vision"` | 客户端必须同样带 |
| `finalRules` + `block geoip:cn` | 服务端兜底：回国内的流量直接拦，避免被当作跳板 |
| `sockopt.domainStrategy: ForceIPv4` | 强制 IPv4 出站（VPS 有 IPv6 时也只用 v4） |
| `routing: bittorrent → blackhole` | 封 BT，防滥用（BT 流量可能违反服务商政策） |

---

## 8. 启动与验收（【会修改】）

```bash
systemctl enable --now xray
systemctl restart xray
systemctl status xray --no-pager -l
ss -lntp | grep 443
journalctl -u xray -n 30 --no-pager
```

**期望：** `active (running)`；443 处于 LISTEN；日志无 `failed`/`rejected` 循环。

**伪装面验收（【只读】）：**

```bash
curl -s -o /dev/null -w '%{http_code}\n' --resolve {{REALITY_SNI}}:443:{{VPS_IP}} https://{{REALITY_SNI}}/
```

**期望：** `200`（或目标站正常的 2xx/3xx）。**如果 TCP 通但 curl 超时**，说明 REALITY 把非法握手转给了目标站、但目标站连不上——检查 `target` 域名/端口与出站。

**用官方 Xray 客户端自测（最强验证，【会修改】临时文件）：**

在 VPS 上用同一个 Xray 二进制起一个客户端（socks 1080），`curl --socks5 127.0.0.1:1080 https://www.cloudflare.com/cdn-cgi/trace`，输出 `ip={{VPS_IP}}` 即证明服务端链路完全正常（可排除客户端配置问题）。

**完成标准：**

```text
[ ] xray version 显示 26.11.9
[ ] systemctl status xray = active
[ ] 443 LISTEN
[ ] curl --resolve 返回 200
[ ] 官方客户端 socks 出口 = {{VPS_IP}}
```

---

## 9. 失败处理

| 现象 | 处理 |
|---|---|
| `xray run -test` 报错 | 检查 JSON 语法（可用 `python3 -m json.tool`）、字段名是否为 v26 的 `target`/`raw` |
| 443 起不来 | `ss -lntp` 看是否被占用；`journalctl -u xray -n 50` |
| curl --resolve 超时但目标站本身正常 | `target` 写错（应为 `域名:443`）、或 nftables 没放行出站（默认 policy 已在 output accept） |
| 客户端连上但没网 | 看客户端日志；若报 REALITY 认证失败，检查公钥/shortId/SNI 是否与服务器一致（见 09 问题 23） |
| 部署后 IP 很快不可达 | 换 IP；检查 SNI 是否从本地网络被阻断、是否被探测（如端口非 443、频繁重连） |

---

## 10. 回滚

```bash
# 恢复配置
cp /usr/local/etc/xray/config.json.bak-<确切的备份文件名> /usr/local/etc/xray/config.json
systemctl restart xray

# 彻底卸载
systemctl disable --now xray
bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ remove --purge
```

> 备份文件名必须写全，**不要用 `*.bak-*` 通配符**（多文件时会恢复错版本）。
