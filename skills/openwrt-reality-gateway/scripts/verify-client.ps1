<#
verify-client.ps1 —— 专用机网络体检（只读）

适用：Windows 10 / 11 + Windows PowerShell 5.1 或 PowerShell 7
用法：
  powershell -ExecutionPolicy Bypass -File .\verify-client.ps1 -VpsIp {{VPS_IP}} -WiredIp {{PC_WIRED_IP}} -RouterIp {{ROUTER_LAN_IP}}
  或  pwsh -File .\verify-client.ps1 -VpsIp ... -WiredIp ... -RouterIp ... [-ExpectedLoc US]
  只做 STUN 探测（崩溃演练用）：
      pwsh -File .\verify-client.ps1 -VpsIp ... -WiredIp ... -StunOnly

退出码：
  完整体检：0 全部通过 / 1 有失败 / 2 参数仍是占位符 / 3 缺少 curl.exe
  -StunOnly：0 两个 STUN 都返回 VPS 的 IP / 1 出现了别的 IP（UDP 泄漏） / 6 没有任何响应（超时）

注意：
  1) 只读，不修改任何系统设置；日志只写到 %TEMP% 下（文件名以 gateway- 开头）。
  2) 本机若有多个网卡（有线+WiFi），所有出网测试都绑定有线地址（-WiredIp），
     否则 Windows 可能走 WiFi，测出的 IP 不是代理出口。最稳妥的做法仍是测试前先断开 WiFi。
  3) DNS 三组测试走 `1.<id>.bash.ws` 这类随机子域名：bash.ws 看的是
     「哪台递归解析器来查了它」，因此必须让查询真的发出去，不能用网页请求代替。
  4) 不要用 browserleaks.com / whatismyip.com 的 Your Remote IP 判断出口：
     这两个域名被规则库 geosite:cn 收进国内名单，会直连显示家宽 IP，不是泄露。
     出口只认 cloudflare.com 的 cdn-cgi/trace（见 09 #29）。
  5) 模板把 www.cloudflare.com 放在 Dedicated 分组，所以第 1 节测的是专用出口；
     第 2 节用 cloudflare.com（不带 www）对照 Global 分组，只显示、不计通过/失败。
#>

[CmdletBinding()]
param(
  [string]$VpsIp    = "{{VPS_IP}}",
  [string]$WiredIp  = "{{PC_WIRED_IP}}",
  [string]$RouterIp = "{{ROUTER_LAN_IP}}",
  [string]$ExpectedLoc = "US",   # VPS 所在地的两位地区代码；VPS 不在美国时改这里或用 -ExpectedLoc 传入
  [switch]$StunOnly              # 只做 STUN 探测后退出（崩溃演练用）
)

$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
$script:fail = 0
$script:pass = 0
$script:skip = 0

# ---------- 前置检查 ----------
$needed = @(@{n="VpsIp";v=$VpsIp}, @{n="WiredIp";v=$WiredIp})
if (-not $StunOnly) { $needed += @{n="RouterIp";v=$RouterIp} }
foreach ($p in $needed) {
  if ($p.v -like "*{{*") {
    Write-Host ("[ERROR] 参数 -" + $p.n + " 仍是占位符，请先填写再运行。") -ForegroundColor Red
    exit 2
  }
}

function Say($ok, $msg) {
  if ($ok) { $script:pass++; Write-Host ("  [PASS] " + $msg) -ForegroundColor Green }
  else     { $script:fail++; Write-Host ("  [FAIL] " + $msg) -ForegroundColor Red }
}
function SaySkip($msg) { $script:skip++; Write-Host ("  [SKIP] " + $msg) -ForegroundColor DarkGray }

# 注意：函数名不能叫 Curl——Windows PowerShell 5.1 自带 curl→Invoke-WebRequest 别名，别名优先于函数。
function Invoke-CurlExe([string[]]$CurlArgs) { & curl.exe @CurlArgs 2>$null }

# STUN Binding 请求；绑定到有线地址，避免多网卡时从 WiFi 发出去
function Get-StunIP([string]$server, [int]$port, [string]$localIp) {
  $udp = $null
  try {
    $localEp = New-Object System.Net.IPEndPoint -ArgumentList ([System.Net.IPAddress]::Parse($localIp)), 0
    $udp = New-Object System.Net.Sockets.UdpClient -ArgumentList $localEp
    $udp.Client.ReceiveTimeout = 4000
    $tid = New-Object byte[] 12
    (New-Object Random).NextBytes($tid)
    [byte[]]$req = @(0x00,0x01,0x00,0x00,0x21,0x12,0xA4,0x42) + $tid
    $udp.Connect($server, $port)
    [void]$udp.Send($req, $req.Length)
    $ep = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
    $r = $udp.Receive([ref]$ep)
    $i = 20
    while ($i + 4 -le $r.Length) {
      $t = $r[$i]*256 + $r[$i+1]
      $l = $r[$i+2]*256 + $r[$i+3]
      if (($t -eq 0x0020 -or $t -eq 0x8020) -and $r[$i+5] -eq 1) {
        return ('{0}.{1}.{2}.{3}' -f ($r[$i+8] -bxor 0x21), ($r[$i+9] -bxor 0x12), ($r[$i+10] -bxor 0xA4), ($r[$i+11] -bxor 0x42))
      }
      $i += 4 + [int]([Math]::Ceiling($l / 4) * 4)
    }
    return "no mapped address"
  } catch { return ("FAIL: " + $_.Exception.Message) }
  finally { if ($udp) { $udp.Close() } }
}

# ---------- 只做 STUN（崩溃演练用） ----------
if ($StunOnly) {
  Write-Host "[本次操作] 只读：STUN 探测（绑定 $WiredIp）；最长约 8 秒。" -ForegroundColor Cyan
  $results = @(
    @{ n = "stun.l.google.com";   v = (Get-StunIP "stun.l.google.com" 19302 $WiredIp) },
    @{ n = "stun.cloudflare.com"; v = (Get-StunIP "stun.cloudflare.com" 3478 $WiredIp) }
  )
  $other = 0; $viaVps = 0
  foreach ($x in $results) {
    if ($x.v -eq $VpsIp) { $viaVps++; Write-Host ("  " + $x.n + " = " + $x.v + "（走 VPS）") -ForegroundColor Green }
    elseif ($x.v -match '^\d+\.\d+\.\d+\.\d+$') { $other++; Write-Host ("  " + $x.n + " = " + $x.v + "（不是 VPS 的 IP：UDP 从别的出口出去了）") -ForegroundColor Red }
    else { Write-Host ("  " + $x.n + " 无响应：" + $x.v) -ForegroundColor Yellow }
  }
  if ($other -gt 0) { Write-Host "结论：出现了别的出口 IP，UDP 有泄漏。" -ForegroundColor Red; exit 1 }
  if ($viaVps -eq $results.Count) { Write-Host "结论：UDP 走 VPS。" -ForegroundColor Green; exit 0 }
  Write-Host "结论：没有响应（超时）。崩溃或停用窗口内这是期望结果；正常运行时出现则说明 UDP 代理不通。" -ForegroundColor Yellow
  exit 6
}

Write-Host "[本次操作] 只读体检，不修改任何设置；预计 60-120 秒。" -ForegroundColor Cyan

if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) {
  Write-Host "[ERROR] 找不到 curl.exe（Windows 10 1803+ 自带；可装 curl 或改用 PowerShell 7 的 curl.exe）。" -ForegroundColor Red
  exit 3
}
$script:dnsCmd = Get-Command Resolve-DnsName -ErrorAction SilentlyContinue
if (-not $script:dnsCmd) {
  Write-Host "[WARN] 缺少 Resolve-DnsName，第 3 节的 ①② 两组将判失败。" -ForegroundColor Yellow
}

# ============ 1. 专用出口分组（Dedicated）的出口 IP ============
# 模板把 www.cloudflare.com 放在 Dedicated 分组；换了验收域名请把下面的地址一并换掉。
Write-Host "`n== 1. 专用出口分组（Dedicated）的出口 IP（应等于 $VpsIp，loc=$ExpectedLoc，warp=off）=="
$trace = (Invoke-CurlExe @("-s","--max-time","10","--interface",$WiredIp,"https://www.cloudflare.com/cdn-cgi/trace")) -join "`n"
$ip   = ($trace -split "`n" | Where-Object { $_ -like "ip=*" })   -replace "^ip=",""
$loc  = ($trace -split "`n" | Where-Object { $_ -like "loc=*" })  -replace "^loc=",""
$warp = ($trace -split "`n" | Where-Object { $_ -like "warp=*" }) -replace "^warp=",""
if ([string]::IsNullOrWhiteSpace($ip)) {
  Say $false "没拿到 trace（curl 失败或出口被拦）"
} else {
  Say ($ip -eq $VpsIp) "出口 IP = $ip"
  Say ($loc -eq $ExpectedLoc)  "地区 = $loc"
  Say ($warp -ne "on") "warp = $warp"
}

# ============ 2. 总出口分组（Global）的出口 IP（仅对照） ============
Write-Host "`n== 2. 总出口分组（Global）的出口 IP（仅供对照，不计通过/失败）=="
$gt = (Invoke-CurlExe @("-s","--max-time","10","--interface",$WiredIp,"https://cloudflare.com/cdn-cgi/trace")) -join "`n"
$gIp = ($gt -split "`n" | Where-Object { $_ -like "ip=*" }) -replace "^ip=",""
if ([string]::IsNullOrWhiteSpace($gIp)) {
  Write-Host "  没拿到回显（不计失败）" -ForegroundColor DarkGray
} else {
  Write-Host ("  Global 分组出口 IP = " + $gIp + "（默认配置下应与 VPS 相同；Global 里接了其他节点时可能不同）")
}

# ============ 3. DNS 三组测试（bash.ws）============
# 做法：从 bash.ws/id 取一个纯文本测试 ID，然后让解析器去查 <n>.<id>.bash.ws，
# bash.ws 的后端就能看到是哪些递归解析器在查询；再读 ?json 统计。
function Test-DnsLeak([string]$Label, [switch]$NeedDns, [switch]$AllowEmpty, [scriptblock]$Action) {
  if ($NeedDns -and -not $script:dnsCmd) {
    Say $false ("{0}：本机缺少 Resolve-DnsName，无法测试" -f $Label)
    return
  }
  # 取测试 ID 偶尔会超时，最多试 3 次
  $id = ""
  foreach ($try in 1..3) {
    $id = ((Invoke-CurlExe @("-s","--max-time","10","--interface",$WiredIp,"https://bash.ws/id")) -join "").Trim()
    if ($id -match '^[0-9A-Za-z]+$') { break }
    Start-Sleep -Seconds 2
  }
  if ($id -notmatch '^[0-9A-Za-z]+$') {
    Say $false ("{0}：获取 bash.ws 测试 ID 失败（返回：{1}）" -f $Label, $id)
    return
  }
  & $Action $id
  Start-Sleep -Seconds 3
  $raw = (Invoke-CurlExe @("-s","--max-time","15","--interface",$WiredIp,"https://bash.ws/dnsleak/test/$($id)?json")) -join ""
  # 先确认检测服务真的给了可解析的结果，再谈「0 个解析器」
  $parsed = $null
  $parseOk = $false
  if (-not [string]::IsNullOrWhiteSpace($raw)) {
    try { $parsed = ($raw | ConvertFrom-Json); $parseOk = $true } catch { }
  }
  if (-not $parseOk) {
    if ($AllowEmpty) {
      SaySkip ("{0}：检测服务没有返回可解析的结果，无法判定（以 ②③ 两组为准）" -f $Label)
      return
    }
    $rawPath = Join-Path $env:TEMP "gateway-dnsleak-raw.json"
    Set-Content -Path $rawPath -Value $raw -Encoding UTF8
    Say $false ("{0}：检测服务没有返回可解析的结果（原始输出已存 {1}）" -f $Label, $rawPath)
    return
  }
  $dns = @($parsed | Where-Object { $_.type -eq "dns" })
  if ($dns.Count -eq 0) {
    if ($AllowEmpty) {
      # fake-ip 网关对 A 查询只回假地址、不转发给任何递归解析器：0 个解析器通常表示没有泄漏。
      Say $true ("{0}：解析器 0 个（fake-ip 下 A 查询不出局域网，0 个通常表示无泄漏）" -f $Label)
      return
    }
    $rawPath = Join-Path $env:TEMP "gateway-dnsleak-raw.json"
    Set-Content -Path $rawPath -Value $raw -Encoding UTF8
    Say $false ("{0}：没有拿到解析器记录（原始输出已存 {1}）" -f $Label, $rawPath)
    return
  }
  $cn = @($dns | Where-Object { $_.country_name -match "China" }).Count
  Say ($cn -eq 0) ("{0}：解析器 {1} 个，其中国内 {2} 个（应为 0）" -f $Label, $dns.Count, $cn)
}

Write-Host "`n== 3. DNS 泄漏（bash.ws 三组：只查A / 只查TXT / 查完访问）=="
# ① 只查 A：fake-ip 网关对 A 查询只回假地址、不转发给任何递归解析器，
#    所以 bash.ws 看不到记录属于正常；只有出现国内解析器才判 FAIL。
Test-DnsLeak "① 只查 A" -NeedDns -AllowEmpty -Action {
  param($id)
  1..3 | ForEach-Object {
    try {
      $a = Resolve-DnsName ("{0}.{1}.bash.ws" -f $_, $id) -Type A -Server $RouterIp -DnsOnly -QuickTimeout -ErrorAction Stop
      $addr = @($a | Where-Object { $_.IPAddress })[0].IPAddress
      if ($addr) {
        $note = if ($addr -like "198.18.*") { "（fake-ip，未出局域网，符合预期）" } else { "" }
        Write-Host ("     A 记录 = " + $addr + $note) -ForegroundColor DarkGray
      }
    } catch { }
  }
}
Test-DnsLeak "② 只查 TXT" -NeedDns -Action {
  param($id)
  1..3 | ForEach-Object {
    try { Resolve-DnsName ("{0}.{1}.bash.ws" -f $_, $id) -Type TXT -Server $RouterIp -DnsOnly -QuickTimeout -ErrorAction Stop | Out-Null } catch { }
  }
}
Test-DnsLeak "③ 查完访问" -Action {
  param($id)
  1..3 | ForEach-Object {
    $hostName = ("{0}.{1}.bash.ws" -f $_, $id)
    $fake = $null
    if ($script:dnsCmd) {
      try {
        $a = Resolve-DnsName $hostName -Type A -Server $RouterIp -DnsOnly -QuickTimeout -ErrorAction Stop
        $fake = @($a | Where-Object { $_.IPAddress -like "198.18.*" })[0].IPAddress
      } catch { }
    }
    if ($fake) {
      # 用假地址 + --resolve 强制连接走 mihomo，避免 Windows 多网卡把 DNS 查询发给 WiFi 出口
      Invoke-CurlExe @("-s","-m","6","--interface",$WiredIp,"--resolve",("{0}:80:{1}" -f $hostName, $fake),"-o","NUL",("http://{0}/" -f $hostName)) | Out-Null
    } else {
      Invoke-CurlExe @("-s","-m","6","--interface",$WiredIp,"-o","NUL",("http://{0}/" -f $hostName)) | Out-Null
    }
  }
}

# ============ 4. STUN 出口（UDP 是否走代理） ============
Write-Host "`n== 4. STUN 出口（应等于 $VpsIp；若等于家宽 IP 说明 UDP 泄漏）=="
$stun1 = Get-StunIP "stun.l.google.com" 19302 $WiredIp
$stun2 = Get-StunIP "stun.cloudflare.com" 3478 $WiredIp
Say ($stun1 -eq $VpsIp) "stun.l.google.com = $stun1"
Say ($stun2 -eq $VpsIp) "stun.cloudflare.com = $stun2"

# ============ 5. IPv6 ============
# 只看有线网卡：它没有全局 IPv6 地址就不可能经网关走 IPv6；有的话再实测能否出网。
Write-Host "`n== 5. IPv6（有线网卡不应有可用的 IPv6 出口）=="
$wiredIf = $null
try { $wiredIf = (Get-NetIPAddress -IPAddress $WiredIp -ErrorAction Stop | Select-Object -First 1).InterfaceIndex } catch { }
if ($null -eq $wiredIf) {
  SaySkip "找不到地址为 $WiredIp 的网卡，无法做 IPv6 检查"
} else {
  $v6Global = @(Get-NetIPAddress -InterfaceIndex $wiredIf -AddressFamily IPv6 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -match '^[23]' })
  if ($v6Global.Count -eq 0) {
    Say $true "有线网卡没有全局 IPv6 地址（符合预期）"
  } else {
    $src = $v6Global[0].IPAddress
    $v6 = (Invoke-CurlExe @("-s","-6","--interface",$src,"--max-time","8","https://www.cloudflare.com/cdn-cgi/trace")) -join ""
    $v6Exit = $LASTEXITCODE
    Say (($v6Exit -ne 0) -and [string]::IsNullOrWhiteSpace($v6)) ("有线网卡有全局 IPv6 地址，但 IPv6 出网不可用（curl 退出码 $v6Exit）")
    if (($v6Exit -eq 0) -and -not [string]::IsNullOrWhiteSpace($v6)) { Write-Host ("  实际 IPv6 返回：$v6") -ForegroundColor Yellow }
  }
}

# ============ 6. 本机干扰项自查 ============
Write-Host "`n== 6. 本机干扰项自查 =="
$proxies = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -ErrorAction SilentlyContinue
Say (-not $proxies.ProxyEnable) "系统代理未启用（应为 0）"

$ls = Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data\Local State"
if (Test-Path $ls) {
  try {
    $j = Get-Content -Raw -Encoding UTF8 -LiteralPath $ls | ConvertFrom-Json
    $mode = $j.dns_over_https.mode
    if ([string]::IsNullOrWhiteSpace($mode)) {
      Say $false "Chrome 安全 DNS 没有显式关闭（未设置时默认为自动）；请在 设置 → 隐私和安全 → 安全 里关闭「使用安全 DNS」"
    } else {
      Say ($mode -eq "off") ("Chrome 安全 DNS 模式 = " + $mode + "（应为 off）")
    }
  } catch {
    Write-Host "  [WARN] 无法解析 Chrome Local State（Chrome 可能正在运行或文件被占用）"
  }
} else {
  Write-Host "  [SKIP] 未找到 Chrome Local State"
}
$net = Get-NetAdapter | Where-Object Status -eq "Up" | Select-Object -ExpandProperty Name
Write-Host ("  当前活动网卡: " + ($net -join ", ") + "（专用机应只有有线）")

Write-Host "`n== 结果 =="
Write-Host ("通过 " + $script:pass + " 项，失败 " + $script:fail + " 项，跳过 " + $script:skip + " 项。") -ForegroundColor Cyan
if ($script:fail -eq 0) {
  Write-Host "网络检查全部通过。" -ForegroundColor Green
  exit 0
} else {
  Write-Host "有未通过项，先排查。" -ForegroundColor Yellow
  exit 1
}
