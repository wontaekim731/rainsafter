# QLEAR PC (가벼운 판) — 학원 PC에서 창 없이 문제집 폴더를 읽는 작은 프로그램
# · Windows에 이미 있는 Edge를 화면 없이(headless) 띄워 문제 은행 엔진(github.io bank.html?in=pc&pcs=47821)을 돌린다
# · 이 스크립트는 127.0.0.1:47821 에서만 열리는 작은 서버: 엔진에게 폴더의 PDF를 건네고, 시험판(start.html)에게 진행·문제를 전한다
# · 파일은 이 PC 밖으로 나가지 않는다
param([switch]$Hidden, [switch]$NoTray, [switch]$NoEngine, [int]$Port = 47821)
$ErrorActionPreference = 'Stop'
$Base = 'https://wontaekim731.github.io/rainsafter/'
if ($env:QLEAR_BASE) { $Base = $env:QLEAR_BASE }
$Origin = ([Uri]$Base).GetLeftPart([UriPartial]::Authority)
$Trial = $Base + 'start.html'
if ($env:QLEAR_DATA) { $DataDir = $env:QLEAR_DATA } else { $DataDir = Join-Path $env:LOCALAPPDATA 'QLEAR PC' }
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$CfgFile = Join-Path $DataDir 'settings.json'
$LogFile = Join-Path $DataDir 'log.txt'
function Log($m) { try { Add-Content -Path $LogFile -Value ((Get-Date).ToString('s') + ' ' + $m) -Encoding UTF8 } catch {} }

$Cfg = @{ folder = '' }
if (Test-Path $CfgFile) { try { $j = Get-Content $CfgFile -Raw -Encoding UTF8 | ConvertFrom-Json; if ($j.folder) { $Cfg.folder = [string]$j.folder } } catch {} }
function Save-Cfg { try { (@{ folder = $Cfg.folder } | ConvertTo-Json) | Set-Content -Path $CfgFile -Encoding UTF8 } catch {} }

$script:Status = ''; $script:Items = '[]'; $script:Cmds = New-Object System.Collections.ArrayList; $script:Busy = $false
$script:Engine = $null; $script:EngineAt = [DateTime]::MinValue; $script:EngSeen = [DateTime]::MinValue; $script:EngStart = [DateTime]::Now

# ── 서버 열기 (이미 열려 있으면 다른 QLEAR PC가 켜져 있는 것: 시험판만 열고 끝) ──
$L = New-Object System.Net.HttpListener
$L.Prefixes.Add("http://127.0.0.1:$Port/")
try { $L.Start() } catch { Log "port busy: $_"; if (-not $Hidden) { Start-Process $Trial }; exit }
Log "start port=$Port folder=$($Cfg.folder)"

# ── 알림 영역 아이콘 (Windows에서만) ──
$HasForms = $false
if (-not $NoTray) {
  try {
    Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing; $FormsApp = 'System.Windows.Forms.Application' -as [type]; $HasForms = $true
    $Tray = New-Object System.Windows.Forms.NotifyIcon
    $ico = Join-Path $PSScriptRoot 'icon.ico'
    if (Test-Path $ico) { $Tray.Icon = New-Object System.Drawing.Icon $ico } else { $Tray.Icon = (('System.Drawing.SystemIcons' -as [type])::Application) }
    $Tray.Text = 'QLEAR PC'
    $Menu = New-Object System.Windows.Forms.ContextMenuStrip
    $miState = $Menu.Items.Add('엔진 여는 중…'); $miState.Enabled = $false
    $miFolder = $Menu.Items.Add('폴더: ' + $(if ($Cfg.folder) { $Cfg.folder } else { '없음' })); $miFolder.Enabled = $false
    [void]$Menu.Items.Add('-')
    $miOpen = $Menu.Items.Add('시험판 열기 (결과 보기)'); $miOpen.add_Click({ Start-Process $Trial })
    $miPick = $Menu.Items.Add('문제집 폴더 고르기…'); $miPick.add_Click({ [void](Pick-Folder) })
    $miRe = $Menu.Items.Add('폴더 다시 읽기'); $miRe.add_Click({ [void]$script:Cmds.Add('{"type":"pc-rescan"}') })
    [void]$Menu.Items.Add('-')
    $miQuit = $Menu.Items.Add('끝내기'); $miQuit.add_Click({ $script:Quit = $true })
    $Tray.ContextMenuStrip = $Menu
    $Tray.add_DoubleClick({ Start-Process $Trial })
    $Tray.Visible = $true
  } catch { $HasForms = $false; Log "tray: $_" }
}
function Set-TrayText($t) { if ($HasForms) { try { $miState.Text = $t; $s = 'QLEAR PC · ' + $t; if ($s.Length -gt 63) { $s = $s.Substring(0, 63) }; $Tray.Text = $s } catch {} } }

# ── 읽는 동안 PC가 절전으로 들어가지 않게 ──
$KeepAwake = $null
try { $KeepAwake = Add-Type -Name 'Pw' -Namespace 'QlearPc' -PassThru -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);' } catch {}
function Set-Awake($on) { if ($KeepAwake) { try { if ($on) { [void]$KeepAwake::SetThreadExecutionState([uint32]2147483649) } else { [void]$KeepAwake::SetThreadExecutionState([uint32]2147483648) } } catch {} } }

function Pick-Folder {
  if (-not $HasForms) { return '' }
  $owner = New-Object System.Windows.Forms.Form; $owner.TopMost = $true; $owner.ShowInTaskbar = $false; $owner.WindowState = 'Minimized'; $owner.Show(); $owner.Activate()
  $d = New-Object System.Windows.Forms.FolderBrowserDialog; $d.Description = '문제집 PDF가 든 폴더를 골라 주세요'; $d.ShowNewFolderButton = $false
  if ($Cfg.folder -and (Test-Path $Cfg.folder)) { $d.SelectedPath = $Cfg.folder }
  $r = $d.ShowDialog($owner); $owner.Close()
  if ([string]$r -ne 'OK' -or -not $d.SelectedPath) { return '' }
  $Cfg.folder = $d.SelectedPath; Save-Cfg; try { $miFolder.Text = '폴더: ' + $Cfg.folder } catch {}
  [void]$script:Cmds.Add('{"type":"pc-rescan"}'); Log "folder=$($Cfg.folder)"
  return $Cfg.folder
}

function Find-Edge {
  if ($env:QLEAR_EDGE) { return $env:QLEAR_EDGE }
  $c = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe", "$env:LOCALAPPDATA\Microsoft\Edge\Application\msedge.exe")
  foreach ($p in $c) { if ($p -and (Test-Path $p)) { return $p } }
  return $null
}
function Start-Engine {
  if ($NoEngine) { return }
  $alive = $script:Engine -and -not $script:Engine.HasExited
  # 엔진 페이지가 90초 넘게 소식이 없으면(멈춤·잘못 열림) 다시 켬
  if ($alive -and $script:EngSeen -ne [DateTime]::MinValue -and ([DateTime]::Now - $script:EngSeen).TotalSeconds -gt 90) { Log 'engine silent, restart'; Stop-Engine; $alive = $false }
  if ($alive -and $script:EngSeen -eq [DateTime]::MinValue -and ([DateTime]::Now - $script:EngineAt).TotalSeconds -gt 120) { Log 'engine never reported, restart'; Stop-Engine; $alive = $false }
  if ($alive) { return }
  if (([DateTime]::Now - $script:EngineAt).TotalSeconds -lt 20) { return }
  $script:EngineAt = [DateTime]::Now; $script:EngSeen = [DateTime]::MinValue
  $edge = Find-Edge; if (-not $edge) { Set-TrayText 'Edge를 찾지 못했어요'; Log 'no edge'; return }
  # 사용자가 쓰는 Edge와 완전히 따로: 공백 없는 전용 프로필 폴더 (같은 프로필이면 Edge가 열려 있는 창에 탭으로 넘겨 버림)
  if ($env:QLEAR_DATA) { $prof = Join-Path $DataDir 'engine' } else { $prof = Join-Path $env:LOCALAPPDATA 'QLEARPC-engine' }
  New-Item -ItemType Directory -Force -Path $prof | Out-Null
  $url = $Base + 'bank.html?in=pc&pcs=' + $Port + '&t=' + [DateTimeOffset]::Now.ToUnixTimeSeconds()
  $eargs = '--headless=new --user-data-dir="' + $prof + '" --no-first-run --no-default-browser-check --disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows --disable-features=LocalNetworkAccessChecks,PrivateNetworkAccessSendPreflights,PrivateNetworkAccessRespectPreflightResults,CalculateNativeWinOcclusion,msEdgeStartupBoost --window-size=1280,900 "' + $url + '"'
  try {
    $psi = New-Object System.Diagnostics.ProcessStartInfo; $psi.FileName = $edge; $psi.Arguments = $eargs; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $script:Engine = [System.Diagnostics.Process]::Start($psi); Log "engine pid=$($script:Engine.Id) $eargs"
  } catch { Log "engine: $_" }
}
function Stop-Engine { try { if ($script:Engine -and -not $script:Engine.HasExited) { & taskkill /PID $script:Engine.Id /T /F | Out-Null } } catch {} }

# ── 요청 처리 ──
function Send($ctx, [int]$code, [string]$type, $body) {
  $res = $ctx.Response; $res.StatusCode = $code
  $o = $ctx.Request.Headers['Origin']
  if ($o -and ($o -eq $Origin -or $o -match '^http://(localhost|127\.0\.0\.1)(:\d+)?$')) { $res.AddHeader('Access-Control-Allow-Origin', $o) } else { $res.AddHeader('Access-Control-Allow-Origin', $Origin) }
  $res.AddHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS'); $res.AddHeader('Access-Control-Allow-Headers', 'Content-Type'); $res.AddHeader('Access-Control-Allow-Private-Network', 'true'); $res.AddHeader('Vary', 'Origin'); $res.AddHeader('Cache-Control', 'no-store')
  if ($type) { $res.ContentType = $type }
  try {
    if ($body -is [string]) { $b = [System.Text.Encoding]::UTF8.GetBytes($body); $res.ContentLength64 = $b.Length; $res.OutputStream.Write($b, 0, $b.Length) }
    elseif ($body -is [System.IO.Stream]) { $res.ContentLength64 = $body.Length; $body.CopyTo($res.OutputStream); $body.Close() }
  } catch {} finally { try { $res.OutputStream.Close() } catch {} }
}
function ReadBody($req) { $sr = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8); $t = $sr.ReadToEnd(); $sr.Close(); return $t }
function JStr($s) { return ($s | ConvertTo-Json -Compress) }
function PcInfo { $e = -1; if ($script:EngSeen -ne [DateTime]::MinValue) { $e = [int]([DateTime]::Now - $script:EngSeen).TotalSeconds } elseif (([DateTime]::Now - $script:EngStart).TotalSeconds -lt 60) { $e = 0 }; return '{"version":"0.2.2","lite":true,"eng":' + $e + ',"folder":' + (JStr ([string]$Cfg.folder)) + ',"ready":' + $(if ($script:Status) { 'true' } else { 'false' }) + '}' }
function FileList {
  if (-not $Cfg.folder -or -not (Test-Path -LiteralPath $Cfg.folder)) { return '[]' }
  $root = (Resolve-Path -LiteralPath $Cfg.folder).Path.TrimEnd('\', '/'); $top = Split-Path $root -Leaf
  $out = New-Object System.Collections.ArrayList
  foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.pdf' -ErrorAction SilentlyContinue | Select-Object -First 2000)) {
    $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
    [void]$out.Add(@{ path = "$top/$rel"; rel = $rel; size = $f.Length; mtime = [int64](($f.LastWriteTimeUtc - [DateTime]'1970-01-01').TotalMilliseconds) })
  }
  if ($out.Count -eq 0) { return '[]' }
  return (ConvertTo-Json -InputObject @($out) -Compress -Depth 3)
}
function OpenFile($rel) {
  if (-not $Cfg.folder) { return $null }
  $root = (Resolve-Path -LiteralPath $Cfg.folder).Path
  $full = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($root, $rel.Replace('/', [System.IO.Path]::DirectorySeparatorChar)))
  if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or -not $full.ToLower().EndsWith('.pdf') -or -not (Test-Path -LiteralPath $full)) { return $null }
  return [System.IO.File]::OpenRead($full)
}
function Handle($ctx) {
  $req = $ctx.Request; $p = $req.Url.AbsolutePath; $m = $req.HttpMethod
  $o = $req.Headers['Origin']
  if ($o -and $o -ne $Origin -and $o -notmatch '^http://(localhost|127\.0\.0\.1)(:\d+)?$') { Send $ctx 403 'application/json' '{"error":"origin"}'; return }
  if ($m -eq 'OPTIONS') { Send $ctx 204 $null ''; return }
  $J = 'application/json; charset=utf-8'
  switch ($p) {
    '/status' { if ($script:Status) { $s = $script:Status.TrimEnd(); Send $ctx 200 $J ($s.Substring(0, $s.Length - 1) + ',"pc":' + (PcInfo) + '}') } else { Send $ctx 200 $J ('{"pc":' + (PcInfo) + '}') }; return }
    '/items' { Send $ctx 200 $J $script:Items; return }
    '/pick' { if ($m -ne 'POST') { break }; $f = Pick-Folder; Send $ctx 200 $J ('{"folder":' + (JStr $f) + '}'); return }
    '/rescan' { if ($m -ne 'POST') { break }; [void]$script:Cmds.Add('{"type":"pc-rescan"}'); Send $ctx 200 $J '{"ok":true}'; return }
    '/msg' {
      if ($m -ne 'POST') { break }; $t = ReadBody $req
      try { $x = $t | ConvertFrom-Json } catch { $x = $null }
      if (-not $x -or $x.type -notmatch '^qlbank-(reset|delbook|reread|retry)$') { Send $ctx 400 $J '{"error":"type"}'; return }
      if ($x.type -eq 'qlbank-reset') { $Cfg.folder = ''; Save-Cfg; $script:Items = '[]' }
      $c = '{"type":' + (JStr ([string]$x.type)); if ($x.name) { $c += ',"name":' + (JStr ([string]$x.name)) }; [void]$script:Cmds.Add($c + '}')
      Send $ctx 200 $J '{"ok":true}'; return }
    '/pc/files' { Send $ctx 200 $J (FileList); return }
    '/pc/file' { $rel = [Uri]::UnescapeDataString(($req.Url.Query -replace '^\?p=', '' -replace '&.*$', '')); $fs = $null; try { $fs = OpenFile $rel } catch {}; if ($fs) { Send $ctx 200 'application/pdf' $fs } else { Send $ctx 404 $J '{"error":"file"}' }; return }
    '/pc/status' { if ($m -eq 'POST') { $script:EngSeen = [DateTime]::Now; $script:Status = ReadBody $req; try { $x = $script:Status | ConvertFrom-Json; $script:Busy = [bool]($x.busy -or $x.cls); if ($x.busy -or $x.cls) { Set-TrayText ('읽는 중 · 문제 ' + $x.items + ' · 유형 ' + $x.eng) } else { Set-TrayText ('다 읽음 · 문제 ' + $x.items + ' · 정답 ' + $x.keys + ' · 유형 ' + $x.eng) } } catch {} }; Send $ctx 200 $J '{"ok":true}'; return }
    '/pc/items' { if ($m -eq 'POST') { $script:Items = ReadBody $req }; Send $ctx 200 $J '{"ok":true}'; return }
    '/quit' { if ($m -ne 'POST') { break }; $script:Quit = $true; Send $ctx 200 $J '{"ok":true}'; return }
    '/pc/cmd' { $script:EngSeen = [DateTime]::Now; $a = '[' + ($script:Cmds -join ',') + ']'; $script:Cmds.Clear(); Send $ctx 200 $J $a; return }
  }
  Send $ctx 404 $J '{"error":"not found"}'
}

# ── 처음 켤 때 ──
if (-not $Cfg.folder -and -not $Hidden -and $HasForms) { [void](Pick-Folder) }
if (-not $Hidden) { Start-Process $Trial }
Start-Engine
$script:Quit = $false; $pending = $L.GetContextAsync(); $tick = 0
while (-not $script:Quit) {
  if ($HasForms) { $FormsApp::DoEvents() }
  if ($pending.Wait(150)) {
    $ctx = $pending.Result; $pending = $L.GetContextAsync()
    try { Handle $ctx } catch { Log "handle: $_"; try { $ctx.Response.Abort() } catch {} }
  }
  $tick++
  if ($tick % 40 -eq 0) { Start-Engine; Set-Awake $script:Busy }
}
Stop-Engine; Set-Awake $false
if ($HasForms) { $Tray.Visible = $false; $Tray.Dispose() }
$L.Stop(); Log 'quit'
