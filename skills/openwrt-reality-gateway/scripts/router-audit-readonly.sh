#!/bin/sh
# router-audit-readonly.sh —— 软路由只读体检
# 适用：OpenWrt 24.10.x + Nikki + mihomo-meta（x86_64）
# 只读，不会修改任何配置。带 mask 的段落会对 IP / UUID / 密钥 / secret 打码；
# 其余段落（DNS 配置、路由表、防火墙规则、日志）原样输出，可能含内网地址和访问过的域名，分享前请人工检查。
# 用法（在 cmd 或 bash 里执行；PowerShell 不支持 < 重定向）：
#   ssh root@{{ROUTER_LAN_IP}} "sh -s" < router-audit-readonly.sh
# 想让脚本顺便核对出口 IP，就把 VPS 的 IP 用环境变量传进去（输出里仍然打码，只给出一致/不一致）：
#   ssh root@{{ROUTER_LAN_IP}} "VPS_IP={{VPS_IP}} sh -s" < router-audit-readonly.sh

mask() {
  sed -E \
    -e 's/([0-9]{1,3}\.){3}[0-9]{1,3}/<IP>/g' \
    -e 's/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/<UUID>/g' \
    -e 's/[A-Za-z0-9_-]{43}/<KEY>/g' \
    -e 's/(secret|password|passwd|token|api[_-]?secret)[^A-Za-z0-9]*[^ ]+/\1=<REDACTED>/Ig'
}

echo "===== 1. 系统 ====="
. /etc/openwrt_release 2>/dev/null && echo "OpenWrt: $DISTRIB_DESCRIPTION"
uname -m
uptime | mask
free -m 2>/dev/null | head -3

echo
echo "===== 2. Nikki 服务 ====="
/etc/init.d/nikki status 2>&1 | head -3
echo "mihomo pid: $(pidof mihomo)"
uci -q get nikki.config.enabled && echo "enabled: $(uci get nikki.config.enabled)"
echo "tcp_mode: $(uci -q get nikki.proxy.tcp_mode)  udp_mode: $(uci -q get nikki.proxy.udp_mode)"
echo "ipv6_proxy: $(uci -q get nikki.proxy.ipv6_proxy)  lan_proxy: $(uci -q get nikki.proxy.lan_proxy)"

echo
echo "===== 3. DNS 配置（关键项）====="
CONF=/etc/nikki/run/config.yaml
[ -f "$CONF" ] || echo "!! 运行时配置不存在（Nikki 未安装或未启动），本段与第 7 段无结果，其余段落照常检查"
grep -nE '^\s*(nameserver|nameserver-policy|direct-nameserver|respect-rules|fake-ip-range|proxy-server-nameserver|default-nameserver):' "$CONF" -A3 2>/dev/null | head -40

echo
echo "===== 4. 桌面/内核态 ====="
echo "-- ip rule --"
ip rule 2>/dev/null | grep -E '0x8[01]|lookup (80|81)' || echo "(无 0x80/0x81 规则)"
echo "-- table 80 --"
ip route show table 80 2>/dev/null || true
echo "-- table 81 --"
ip route show table 81 2>/dev/null || true
echo "-- tun 设备 --"
ip -4 addr show 2>/dev/null | grep -A1 -E 'nikki|198\.18' | head -6

echo
echo "===== 5. nft 链（fw4）====="
echo "-- forward_lan 顺序（看 reject 是否在 accept_to_wan 之前）--"
nft list chain inet fw4 forward_lan 2>/dev/null | sed -n '1,40p'
echo "-- tproxy 规则数量 --"
nft -a list ruleset 2>/dev/null | grep -c 'tproxy to :7892' || true
echo "-- 断网保护规则是否都在 --"
for n in allow-upstream-192 allow-upstream-10 allow-upstream-172 block-direct-wan; do
  if uci -q show firewall 2>/dev/null | grep -q "name='$n'" || nft list ruleset 2>/dev/null | grep -q "$n"; then
    echo "  OK  $n"
  else
    echo "  ??  $n"
  fi
done

echo
echo "===== 6. 出口检测 ====="
TRACE="$(curl -s --max-time 8 https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null)"
echo "$TRACE" | grep -E '^(ip|loc|warp)=' | mask
if [ -n "$VPS_IP" ]; then
  EXIT_IP="$(echo "$TRACE" | sed -n 's/^ip=//p')"
  if [ -z "$EXIT_IP" ]; then echo "!! 没拿到出口 IP"
  elif [ "$EXIT_IP" = "$VPS_IP" ]; then echo "出口 IP 与 VPS_IP 一致"
  else echo "!! 出口 IP 与 VPS_IP 不一致"; fi
fi

echo
echo "===== 7. 控制接口 ====="
S=$(uci -q get nikki.mixin.api_secret 2>/dev/null)
[ -n "$S" ] || S=$(grep -m1 '^secret:' "$CONF" 2>/dev/null | sed 's/.*"\(.*\)".*/\1/')
if [ -n "$S" ]; then
  M=$(curl -s -m 5 -H "Authorization: Bearer $S" http://127.0.0.1:9090/configs 2>/dev/null | grep -o '"mode":"[^"]*"')
  echo "mode: $M"
  for g in GLOBAL Global Dedicated; do
    echo -n "  $g = "
    curl -s -m 5 -H "Authorization: Bearer $S" "http://127.0.0.1:9090/proxies/$g" 2>/dev/null \
      | grep -o '"now":"[^"]*"' | head -1
  done
else
  echo "(未读取到 secret，跳过)"
fi

echo
echo "===== 8. 日志尾（已打码）====="
logread 2>/dev/null | grep -iE 'nikki|mihomo|dnsmasq.*error' | tail -8 | mask

echo
echo "体检完成。以上全部为只读命令，未做任何修改。"
