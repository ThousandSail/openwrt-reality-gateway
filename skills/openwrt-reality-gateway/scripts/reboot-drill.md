# reboot-drill.md —— 软路由重启演练（半自动脚本版）

> 目的：验证"断电/重启"这种最常见的突发情况下，代理能自愈、且不会把真实 IP 暴露给外网。
> 适用：本文这套 OpenWrt + Nikki + Xray REALITY 组合。
> 注意：**保留一台备用上网设备**（手机热点或 WiFi 应急通道），演练中路由器会离线约 30–40 秒。

---

## 0. 前置条件

- 已在电脑侧完成 `verify-client.ps1`，且全部 PASS（说明重启前状态是好的）。
- 电脑与软路由用网线直连（**不要用 WiFi**，双出口会污染测试结论）。
- 已确认 `ubus call system reboot` 可用（不要用 `nohup reboot &`，会话一断命令就被杀）。
- 已记下回滚命令（见文末）。

---

## 1. 重启前基线（只读）

```sh
# 路由器上
uptime
/etc/init.d/nikki status
pidof mihomo
ip rule | grep -E '0x8[01]'
ip route show table 80
nft list chain inet fw4 forward_lan | head -20
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(ip|loc)='
```

```powershell
# 电脑上（绑定有线）
curl.exe -s --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace
```

记录：出口 IP 应等于 `{{VPS_IP}}`，`loc=US`。

---

## 2. 开始探测循环（电脑侧，独立窗口）

```powershell
# 每 1.5 秒探测一次，共 30 次（约 45 秒，覆盖重启窗口）
1..30 | ForEach-Object {
  $t = (& curl.exe -s --max-time 3 --interface {{PC_WIRED_IP}} https://www.cloudflare.com/cdn-cgi/trace 2>$null) -join "`n"
  $ip = if ($t -match 'ip=([0-9\.]+)') { $matches[1] } else { '(失败)' }
  $loc = if ($t -match 'loc=([A-Z]+)') { $matches[1] } else { '' }
  "{0:HH:mm:ss} {1} {2}" -f (Get-Date), $ip, $loc
  Start-Sleep -Milliseconds 1500
}
```

---

## 3. 下发重启（路由器侧）

```sh
ubus call system reboot
```

> 若用 `reboot` 或 `nohup ... reboot &`，SSH 会话关闭时命令可能被一起杀掉（实测会失败）。

---

## 4. 观察与判定

- 有线网络会断开约 30 秒；SSH 恢复后立刻执行第 1 节的只读命令。
- 探测循环输出中：
  - **允许**出现 `(失败)`（路由器正在重启）；
  - **不允许**出现 `{{HOME_PUBLIC_IP}}` 或 `loc=CN`；
  - 恢复后应连续出现 `{{VPS_IP}} US`。

判定标准：

| 结果 | 结论 |
|---|---|
| 只有失败，恢复后全 US | 通过 |
| 出现一次 CN 或家宽 IP | 失败：断网保护或启动顺序有问题 |
| 恢复后仍失败 | 失败：Nikki 未启动/配置错误，按 09 排障 |

---

## 5. 重启后核对（只读）

```sh
pidof mihomo
/etc/init.d/nikki status
ip rule | grep -E '0x8[01]'
ip route show table 80
nft list chain inet fw4 forward_lan | head -20
curl -s https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(ip|loc)='
```

以及控制接口（见 05 的 API 一节）：`mode=rule`、`GLOBAL`/`Global`/`Dedicated` 都还选着 `US-VPS`。

---

## 6. 失败处理

| 现象 | 处理 |
|---|---|
| Nikki 没起来 | `setsid sh -c "/etc/init.d/nikki start" </dev/null >/tmp/nikki.log 2>&1`，再 `pidof mihomo` |
| 起来但 UDP 泄漏 | 检查 `udp_mode=tproxy`、`ip route show table 80` |
| 面板选择被重置 | 在面板重新选 `US-VPS`（或等 cache 恢复后复查） |
| 断网保护没生效 | `uci show firewall` 看 4 条规则是否在、`proto` 是否为 `all` |

回滚（任何一步失败都可以回到"改动前"）：

```sh
cp /etc/nikki/profiles/main.yaml.bak-<确切时间戳> /etc/nikki/profiles/main.yaml
/etc/init.d/nikki restart
```

> 不要用 `main.yaml.bak-*` 通配符——目录里存在多个备份时会 `cp` 失败。

---

## 7. 结果记录模板

```text
日期：____
重启下发到有线恢复：____ 秒
重启下发到代理可用：____ 秒
探测次数：30，失败 ____ 次，CN/家宽 IP ____ 次
重启后 GLOBAL/Global/Dedicated：____
结论：通过 / 失败（原因：____）
```
