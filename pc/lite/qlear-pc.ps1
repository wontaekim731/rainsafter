# QLEAR PC (가벼운 판) — 학원 PC에서 창 없이 문제집 폴더를 읽는 작은 프로그램
# · Windows에 이미 있는 Edge를 화면 없이(headless) 띄워 문제 은행 엔진(github.io bank.html?in=pc&pcs=47821)을 돌린다
# · 이 스크립트는 127.0.0.1:47821 에서만 열리는 작은 서버: 엔진에게 폴더의 PDF를 건네고, 시험판(start.html)에게 진행·문제를 전한다
# · 파일은 이 PC 밖으로 나가지 않는다
param([switch]$Hidden, [switch]$NoTray, [switch]$NoEngine, [int]$Port = 47821)
$ErrorActionPreference = 'Stop'
$Ver = '0.3.4'
$Base = 'https://wontaekim731.github.io/rainsafter/'
if ($env:QLEAR_BASE) { $Base = $env:QLEAR_BASE }
$Origin = ([Uri]$Base).GetLeftPart([UriPartial]::Authority)
$Trial = $Base + 'start.html'
if ($env:QLEAR_DATA) { $DataDir = $env:QLEAR_DATA } else { $DataDir = Join-Path $env:LOCALAPPDATA 'QLEAR PC' }
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
$CfgFile = Join-Path $DataDir 'settings.json'
$LogFile = Join-Path $DataDir 'log.txt'
$DbDir = Join-Path $DataDir 'db'; New-Item -ItemType Directory -Force -Path $DbDir | Out-Null
$ItemsFile = Join-Path $DbDir 'items.json'; $BankFile = Join-Path $DbDir 'bank.json'; $MetaFile = Join-Path $DbDir 'meta.json'
function Log($m) { try { Add-Content -Path $LogFile -Value ((Get-Date).ToString('s') + ' ' + $m) -Encoding UTF8 } catch {} }

$Cfg = @{ folder = ''; share = ''; pulled = [int64]0 }
if (Test-Path $CfgFile) { try { $j = Get-Content $CfgFile -Raw -Encoding UTF8 | ConvertFrom-Json; if ($j.folder) { $Cfg.folder = [string]$j.folder }; if ($j.share) { $Cfg.share = [string]$j.share }; if ($j.pulled) { $Cfg.pulled = [int64]$j.pulled } } catch {} }
function Save-Cfg { try { (@{ folder = $Cfg.folder; share = $Cfg.share; pulled = $Cfg.pulled } | ConvertTo-Json) | Set-Content -Path $CfgFile -Encoding UTF8 } catch {} }

$script:Status = ''; $script:Items = '[]'; $script:Cmds = New-Object System.Collections.ArrayList; $script:Busy = $false
# v0.3.0 원태 '문제 DB가 완료되면 DB 데이터로 확실히 저장': 엔진(브라우저 저장소)과 따로 이 PC의 파일(db 폴더)에 문제를 저장, 켤 때 바로 불러옴
$U8 = New-Object System.Text.UTF8Encoding($false)
# v0.3.3: 문제 목록(100MB 넘을 수 있음)은 문자열로 들고 있지 않고 파일로 바로 주고받음 (큰 목록을 받는 동안 몇 초씩 멈춰 시험판이 끊긴 줄 알던 것)
$script:Meta = @{ at = 0; n = 0; size = 0 }
if (Test-Path -LiteralPath $MetaFile) { try { $j = Get-Content $MetaFile -Raw -Encoding UTF8 | ConvertFrom-Json; $script:Meta = @{ at = [int64]$j.at; n = [int]$j.n; size = [int64]$j.size } } catch {} }
$script:ResetOk = $false; $script:Upd = ''; $script:UpdSeen = [DateTime]::MinValue; $script:UpdAt = [DateTime]::Now.AddMinutes(-29)
function Open-Shared($path) { return [System.IO.File]::Open($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete') }
function Save-Atomic($path, $writer) {
  # 새 파일을 다 쓴 뒤에만 바꿔 끼움 (쓰다가 꺼져도 예전 파일은 남음, 바로 전 것은 .prev로 보관)
  $tmp = $path + '.tmp'; & $writer $tmp
  if (Test-Path -LiteralPath $path) { [System.IO.File]::Replace($tmp, $path, $path + '.prev') } else { [System.IO.File]::Move($tmp, $path) }
}
# v0.3.2 원태 '학원 공유 폴더로 동기화': 고른 공유 폴더(OneDrive·NAS) 안 'QLEAR 문제 DB'에 이 PC의 DB를 올리고, 다른 PC가 올린 새 DB가 있으면 엔진이 받아 책 단위로 합침
$PcName = [string]$env:COMPUTERNAME; if (-not $PcName) { $PcName = [System.Net.Dns]::GetHostName() }
$script:ShareAt = [DateTime]::MinValue; $script:ShareInfo = $null; $script:ShareErr = ''
function Share-Dir { if (-not $Cfg.share) { return $null }; return (Join-Path $Cfg.share 'QLEAR 문제 DB') }
function Share-Push {
  $d = Share-Dir; if (-not $d -or -not (Test-Path -LiteralPath $BankFile)) { return }
  try {
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    Save-Atomic (Join-Path $d 'bank.json') { param($f) [System.IO.File]::Copy($BankFile, $f, $true) }
    $m = @{ at = $script:Meta.at; n = $script:Meta.n; size = $script:Meta.size; pc = $PcName }
    ($m | ConvertTo-Json -Compress) | Set-Content -Path (Join-Path $d 'meta.json') -Encoding UTF8
    $script:ShareInfo = $m; $script:ShareErr = ''; Log "share push n=$($m.n)"
  } catch { $script:ShareErr = [string]$_.Exception.Message; Log "share push: $_" }
}
function Share-Check {
  $script:ShareAt = [DateTime]::Now; $d = Share-Dir; if (-not $d) { return }
  try {
    $mf = Join-Path $d 'meta.json'; if (-not (Test-Path -LiteralPath $mf)) { $script:ShareInfo = $null; if (Test-Path -LiteralPath $BankFile) { Share-Push }; return }
    $j = Get-Content $mf -Raw -Encoding UTF8 | ConvertFrom-Json; $script:ShareInfo = @{ at = [int64]$j.at; n = [int]$j.n; size = [int64]$j.size; pc = [string]$j.pc }; $script:ShareErr = ''
    if ($script:ShareInfo.pc -ne $PcName -and $script:ShareInfo.at -gt $Cfg.pulled) { $Cfg.pulled = $script:ShareInfo.at; Save-Cfg; [void]$script:Cmds.Add('{"type":"pc-dbpull"}'); Log "share pull from $($script:ShareInfo.pc) n=$($script:ShareInfo.n)" }
  } catch { $script:ShareErr = [string]$_.Exception.Message; Log "share check: $_" }
}
$script:Engine = $null; $script:EngineAt = [DateTime]::MinValue; $script:EngSeen = [DateTime]::MinValue; $script:EngStart = [DateTime]::Now

# ── 서버 열기 (이미 열려 있으면 다른 QLEAR PC가 켜져 있는 것: 시험판만 열고 끝) ──
$L = New-Object System.Net.HttpListener
$L.Prefixes.Add("http://127.0.0.1:$Port/")
$ok = $false
for ($i = 0; $i -lt 40 -and -not $ok; $i++) { try { $L.Start(); $ok = $true } catch { if ($i -eq 0) { Log "port busy, wait: $_" }; Start-Sleep -Milliseconds 500; $L = New-Object System.Net.HttpListener; $L.Prefixes.Add("http://127.0.0.1:$Port/") } }
if (-not $ok) { Log 'port busy, exit'; if (-not $Hidden) { Start-Process $Trial }; exit }
Log "start v$Ver port=$Port folder=$($Cfg.folder)"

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

# 최신 Windows 탐색기 모양 폴더 창 (IFileOpenDialog 폴더 모드). 안 되면 예전 창으로
$PickerCs = @"
using System; using System.Runtime.InteropServices;
namespace QlearPc {
  public static class FolderPicker {
    [ComImport, Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")] class FileOpenDialogCls { }
    [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IFileOpenDialog {
      [PreserveSig] int Show(IntPtr hwnd);
      void SetFileTypes(uint c, IntPtr f); void SetFileTypeIndex(uint i); void GetFileTypeIndex(out uint i);
      void Advise(IntPtr p, out uint c); void Unadvise(uint c);
      void SetOptions(uint fos); void GetOptions(out uint fos);
      void SetDefaultFolder(IShellItem si); void SetFolder(IShellItem si); void GetFolder(out IShellItem si); void GetCurrentSelection(out IShellItem si);
      void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string n); void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string n);
      void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string t); void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string t); void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string t);
      void GetResult(out IShellItem si); void AddPlace(IShellItem si, int fdap); void SetDefaultExtension([MarshalAs(UnmanagedType.LPWStr)] string e);
      void Close(int hr); void SetClientGuid(ref Guid g); void ClearClientData(); void SetFilter(IntPtr f);
      void GetResults(out IntPtr r); void GetSelectedItems(out IntPtr r);
    }
    [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellItem {
      void BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, out IntPtr ppv); void GetParent(out IShellItem si);
      void GetDisplayName(uint sigdn, [MarshalAs(UnmanagedType.LPWStr)] out string name); void GetAttributes(uint mask, out uint attrs); void Compare(IShellItem si, uint hint, out int order);
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, out IShellItem item);
    // 고르면 경로, 취소하면 ""
    public static string Pick(string initial, string title, string ok, IntPtr owner) {
      IFileOpenDialog d = (IFileOpenDialog)new FileOpenDialogCls();
      try {
        d.SetOptions(0x20 | 0x40 | 0x800);   // PICKFOLDERS | FORCEFILESYSTEM | PATHMUSTEXIST
        if (!String.IsNullOrEmpty(title)) d.SetTitle(title);
        if (!String.IsNullOrEmpty(ok)) d.SetOkButtonLabel(ok);
        if (!String.IsNullOrEmpty(initial)) { try { Guid g = typeof(IShellItem).GUID; IShellItem it; SHCreateItemFromParsingName(initial, IntPtr.Zero, ref g, out it); d.SetFolder(it); } catch { } }
        if (d.Show(owner) != 0) return "";
        IShellItem r; d.GetResult(out r); string p; r.GetDisplayName(0x80058000, out p); return p ?? "";
      } finally { Marshal.ReleaseComObject(d); }
    }
  }
}
"@
$HasPicker = $false
try { Add-Type -TypeDefinition $PickerCs -Language CSharp; $HasPicker = $true } catch { Log "picker: $_" }
function Pick-Folder([switch]$Share) {
  $tt = '문제집 PDF가 든 폴더를 골라 주세요'; $okl = '이 폴더 읽기'; if ($Share) { $tt = '문제 DB를 함께 쓸 학원 공유 폴더(OneDrive·NAS)를 골라 주세요'; $okl = '이 폴더에 저장' }
  if (-not $HasForms) { return '' }
  # 보이지 않는 1x1 맨 위 창을 화면 가운데 두고 그 위에 띄움 (폴더 창이 다른 창 뒤에 숨지 않게)
  $owner = New-Object System.Windows.Forms.Form; $owner.TopMost = $true; $owner.ShowInTaskbar = $false; $owner.FormBorderStyle = 'None'; $owner.Opacity = 0
  $owner.StartPosition = 'CenterScreen'; $owner.Size = New-Object System.Drawing.Size(1, 1); $owner.Show(); $owner.Activate()
  $init = ''; $cf = $Cfg.folder; if ($Share) { $cf = $Cfg.share }; if ($cf -and (Test-Path -LiteralPath $cf)) { $init = $cf }
  $sel = $null
  if ($HasPicker) {
    try { $sel = [string](('QlearPc.FolderPicker' -as [type])::Pick($init, $tt, $okl, $owner.Handle)) } catch { Log "picker show: $_"; $sel = $null }
  }
  if ($null -eq $sel) {
    # C# 폴더 창이 안 되면: 같은 최신 탐색기 모양의 '파일 열기' 창을 폴더 고르기로 씀 (아무 파일이나 누르거나 [열기]를 누르면 그 폴더)
    try {
      $o = New-Object System.Windows.Forms.OpenFileDialog; $o.Title = $tt + ' (폴더로 들어가서 [열기])'; $o.CheckFileExists = $false; $o.CheckPathExists = $true; $o.ValidateNames = $false; $o.FileName = '이 폴더 읽기'
      if ($init) { $o.InitialDirectory = $init }
      $r = $o.ShowDialog($owner); $sel = ''; if ([string]$r -eq 'OK') { $sel = Split-Path -Parent $o.FileName; if (-not (Test-Path -LiteralPath $sel -PathType Container)) { $sel = '' } }
    } catch { Log "openfile pick: $_"; $sel = $null }
  }
  if ($null -eq $sel) {
    $d = New-Object System.Windows.Forms.FolderBrowserDialog; $d.Description = $tt; $d.ShowNewFolderButton = $false
    if ($init) { $d.SelectedPath = $init }
    $r = $d.ShowDialog($owner); $sel = ''; if ([string]$r -eq 'OK') { $sel = $d.SelectedPath }
  }
  $owner.Close()
  if (-not $sel) { return '' }
  if ($Share) { $Cfg.share = $sel; $Cfg.pulled = 0; Save-Cfg; Log "share=$sel"; Share-Push; $script:ShareAt = [DateTime]::MinValue; return $sel }
  $Cfg.folder = $sel; Save-Cfg; try { $miFolder.Text = '폴더: ' + $Cfg.folder } catch {}
  [void]$script:Cmds.Add('{"type":"pc-rescan"}'); Log "folder=$($Cfg.folder)"
  return $Cfg.folder
}

function Find-Edge {
  if ($env:QLEAR_EDGE) { return $env:QLEAR_EDGE }
  $c = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe", "$env:LOCALAPPDATA\Microsoft\Edge\Application\msedge.exe")
  foreach ($p in $c) { if ($p -and (Test-Path $p)) { return $p } }
  return $null
}
# v0.3.1 원태 캡처 '옛 엔진' 안내가 계속: 예전 프로그램이 띄운 화면 없는 Edge(엔진)가 남아 옛 코드로 계속 읽고 상태를 덮어씀 → 우리 엔진 말고 bank.html?in=pc&pcs= 로 열린 Edge는 모두 끔
function Kill-Stray {
  try {
    $mine = 0; if ($script:Engine -and -not $script:Engine.HasExited) { $mine = $script:Engine.Id }
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue)) {
      if ($p.ProcessId -ne $mine -and $p.CommandLine -and $p.CommandLine -match 'bank\.html\?in=pc&pcs=' -and $p.CommandLine -notmatch '--type=') { Log "kill stray engine pid=$($p.ProcessId)"; & taskkill /PID $p.ProcessId /T /F 2>$null | Out-Null }
    }
  } catch { Log "stray: $_" }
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
  Kill-Stray
  # 예전 페이지가 남긴 서비스 워커·캐시가 옛 엔진 코드를 내주지 않게 켤 때마다 지움 (문제가 든 IndexedDB는 그대로)
  foreach ($d in 'Service Worker', 'Cache', 'Code Cache') { try { Remove-Item -LiteralPath (Join-Path $prof "Default\$d") -Recurse -Force -ErrorAction SilentlyContinue } catch {} }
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
function PcInfo { $e = -1; if ($script:EngSeen -ne [DateTime]::MinValue) { $e = [int]([DateTime]::Now - $script:EngSeen).TotalSeconds } elseif (([DateTime]::Now - $script:EngStart).TotalSeconds -lt 60) { $e = 0 }; $u = ''; if ($script:Upd) { $u = ',"upd":' + (JStr $script:Upd) }
  return '{"version":' + (JStr $Ver) + ',"lite":true,"picker":' + $(if ($HasPicker) { '"new"' } else { '"old"' }) + ',"share":' + (JStr ([string]$Cfg.share)) + ',"pcname":' + (JStr $PcName) + $(if ($script:ShareInfo) { ',"sh":{"at":' + $script:ShareInfo.at + ',"n":' + $script:ShareInfo.n + ',"pc":' + (JStr ([string]$script:ShareInfo.pc)) + '}' } else { '' }) + $(if ($script:ShareErr) { ',"shErr":' + (JStr $script:ShareErr) } else { '' }) + ',"db":{"at":' + $script:Meta.at + ',"n":' + $script:Meta.n + ',"size":' + $script:Meta.size + '}' + $u + ',"eng":' + $e + ',"folder":' + (JStr ([string]$Cfg.folder)) + ',"ready":' + $(if ($script:Status) { 'true' } else { 'false' }) + '}' }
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
# v0.3.0 스스로 업데이트: 30분마다 새 버전을 보고, 쉬고 있으면(바빠도 30분 지나면) 설치 스크립트를 창 없이 돌림 → 이 프로그램을 끄고 새것으로 다시 켬
function Check-Update([bool]$force) {
  if ($env:QLEAR_BASE -and -not $env:QLEAR_UPD) { return }
  $script:UpdAt = [DateTime]::Now
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
    $wc = New-Object Net.WebClient; $wc.Encoding = $U8; $t = [DateTimeOffset]::Now.ToUnixTimeSeconds()
    $nv = ($wc.DownloadString($Base + 'pc/lite/version.txt?t=' + $t)).Trim()
    if (-not ($nv -match '^\d+\.\d+\.\d+$') -or [version]$nv -le [version]$Ver) { $script:Upd = ''; return }
    $script:Upd = $nv; if ($script:UpdSeen -eq [DateTime]::MinValue) { $script:UpdSeen = [DateTime]::Now }
    if (-not $force -and $script:Busy -and ([DateTime]::Now - $script:UpdSeen).TotalMinutes -lt 30) { return }
    # v0.3.3: 설치 스크립트를 따로 돌리지 않고(창 없이 실패하면 프로그램이 꺼진 채 남던 것) 새 파일을 받아 검사한 뒤 바꿔 끼우고 스스로 다시 켬
    $tmp = Join-Path $DataDir 'update'; New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    foreach ($f in 'qlear-pc.ps1', 'icon.ico', 'uninstall.ps1') { $wc.DownloadFile($Base + 'pc/lite/' + $f + '?t=' + $t, (Join-Path $tmp $f)) }
    $np = Join-Path $tmp 'qlear-pc.ps1'; $txt = [System.IO.File]::ReadAllText($np, $U8); $pe = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$null, [ref]$pe)
    if (($pe -and $pe.Count) -or $txt.IndexOf("`$Ver = '" + $nv + "'") -lt 0) { Log "update bad file ($($pe.Count) errors)"; return }
    $dst = $PSScriptRoot; if (-not $dst) { return }
    foreach ($f in 'qlear-pc.ps1', 'icon.ico', 'uninstall.ps1') { try { Copy-Item -Force (Join-Path $tmp $f) (Join-Path $dst $f) } catch { Log "update copy $f : $_" } }
    try { Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC' DisplayVersion $nv } catch {}
    Log "update $Ver -> $nv (restart)"; Set-TrayText ('새 버전 ' + $nv + '으로 다시 켜는 중')
    # 0.3.4: wscript 안 씀 (AhnLab이 wscript -> powershell을 막음)
    Start-Process (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dst 'qlear-pc.ps1') + '" -Hidden')
    $script:Quit = $true
  } catch { Log "update: $_" }
}
function Handle($ctx) {
  $req = $ctx.Request; $p = $req.Url.AbsolutePath; $m = $req.HttpMethod
  $o = $req.Headers['Origin']
  if ($o -and $o -ne $Origin -and $o -notmatch '^http://(localhost|127\.0\.0\.1)(:\d+)?$') { Send $ctx 403 'application/json' '{"error":"origin"}'; return }
  if ($m -eq 'OPTIONS') { Send $ctx 204 $null ''; return }
  $J = 'application/json; charset=utf-8'
  switch ($p) {
    '/status' { if ($script:Status) { $s = $script:Status.TrimEnd(); Send $ctx 200 $J ($s.Substring(0, $s.Length - 1) + ',"pc":' + (PcInfo) + '}') } else { Send $ctx 200 $J ('{"pc":' + (PcInfo) + '}') }; return }
    '/items' { if (Test-Path -LiteralPath $ItemsFile) { $fs = $null; try { $fs = Open-Shared $ItemsFile } catch {}; if ($fs) { Send $ctx 200 $J $fs; return } }; Send $ctx 200 $J '[]'; return }
    '/pick' { if ($m -ne 'POST') { break }; $f = Pick-Folder; Send $ctx 200 $J ('{"folder":' + (JStr $f) + '}'); return }
    '/rescan' { if ($m -ne 'POST') { break }; [void]$script:Cmds.Add('{"type":"pc-rescan"}'); Send $ctx 200 $J '{"ok":true}'; return }
    '/msg' {
      if ($m -ne 'POST') { break }; $t = ReadBody $req
      try { $x = $t | ConvertFrom-Json } catch { $x = $null }
      if (-not $x -or $x.type -notmatch '^qlbank-(reset|delbook|reread|retry)$') { Send $ctx 400 $J '{"error":"type"}'; return }
      if ($x.type -eq 'qlbank-reset') { $Cfg.folder = ''; Save-Cfg; $script:ResetOk = $true; try { Save-Atomic $ItemsFile { param($f) [System.IO.File]::WriteAllText($f, '[]', $U8) } } catch {} }
      $c = '{"type":' + (JStr ([string]$x.type)); if ($x.name) { $c += ',"name":' + (JStr ([string]$x.name)) }; [void]$script:Cmds.Add($c + '}')
      Send $ctx 200 $J '{"ok":true}'; return }
    '/pc/files' { Send $ctx 200 $J (FileList); return }
    '/pc/file' { $rel = [Uri]::UnescapeDataString(($req.Url.Query -replace '^\?p=', '' -replace '&.*$', '')); $fs = $null; try { $fs = OpenFile $rel } catch {}; if ($fs) { Send $ctx 200 'application/pdf' $fs } else { Send $ctx 404 $J '{"error":"file"}' }; return }
    '/pc/status' { if ($m -eq 'POST') { $script:EngSeen = [DateTime]::Now; $script:Status = ReadBody $req; try { $x = $script:Status | ConvertFrom-Json; $script:Busy = [bool]($x.busy -or $x.cls); if ($x.busy -or $x.cls) { Set-TrayText ('읽는 중 · 문제 ' + $x.items + ' · 유형 ' + $x.eng) } else { Set-TrayText ('다 읽음 · 문제 ' + $x.items + ' · 정답 ' + $x.keys + ' · 유형 ' + $x.eng) } } catch {} }; Send $ctx 200 $J '{"ok":true}'; return }
    '/pc/items' { if ($m -eq 'POST') {
        # 엔진이 막 켜져 아직 아무것도 없을 때 보내는 빈 목록으로 저장된 문제를 덮지 않음 (모두 지우기 뒤에만 비움)
        $old = 0; if (Test-Path -LiteralPath $ItemsFile) { $old = (Get-Item -LiteralPath $ItemsFile).Length }
        if ($req.ContentLength64 -gt 4 -or $script:ResetOk -or $old -le 4) { try { Save-Atomic $ItemsFile { param($f) $fs = [System.IO.File]::Create($f); try { $req.InputStream.CopyTo($fs) } finally { $fs.Close() } } } catch { Log "items save: $_" } } else { try { $req.InputStream.CopyTo([System.IO.Stream]::Null) } catch {} } }
      Send $ctx 200 $J '{"ok":true}'; return }
    '/pc/db' {
      if ($m -eq 'POST') {
        $n = 0; if ($req.Url.Query -match '[?&]n=(\d+)') { $n = [int]$Matches[1] }
        if ($n -eq 0 -and -not $script:ResetOk -and $script:Meta.n -gt 0) { Send $ctx 200 $J '{"ok":false,"why":"empty"}'; return }
        try {
          Save-Atomic $BankFile { param($f) $fs = [System.IO.File]::Create($f); try { $req.InputStream.CopyTo($fs) } finally { $fs.Close() } }
          $script:Meta = @{ at = [int64]([DateTimeOffset]::Now.ToUnixTimeMilliseconds()); n = $n; size = (Get-Item -LiteralPath $BankFile).Length }
          ($script:Meta | ConvertTo-Json -Compress) | Set-Content -Path $MetaFile -Encoding UTF8; Log "db saved n=$n size=$($script:Meta.size)"; Share-Push
          Send $ctx 200 $J '{"ok":true}'
        } catch { Log "db save: $_"; Send $ctx 500 $J '{"ok":false}' }
        return }
      $src = $BankFile; if ($req.Url.Query -match 'src=share') { $sd = Share-Dir; if ($sd) { $src = Join-Path $sd 'bank.json' } else { $src = '' } }
      if ($src -and (Test-Path -LiteralPath $src)) { Send $ctx 200 $J (Open-Shared $src) } else { Send $ctx 404 $J '{"error":"none"}' }; return }
    '/pick-share' { if ($m -ne 'POST') { break }; $f = Pick-Folder -Share; Send $ctx 200 $J ('{"share":' + (JStr $f) + '}'); return }
    '/share-off' { if ($m -ne 'POST') { break }; $Cfg.share = ''; Save-Cfg; $script:ShareInfo = $null; Send $ctx 200 $J '{"ok":true}'; return }
    '/restart-engine' { if ($m -ne 'POST') { break }; Send $ctx 200 $J '{"ok":true}'; Log 'restart engine (asked)'; Stop-Engine; Start-Sleep -Milliseconds 800; $script:EngineAt = [DateTime]::MinValue; $script:Engine = $null; Start-Engine; return }
    '/update' { if ($m -ne 'POST') { break }; Send $ctx 200 $J '{"ok":true}'; Check-Update $true; return }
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
  if ($tick % 2000 -eq 0) { Kill-Stray }
  if ($Cfg.share -and ([DateTime]::Now - $script:ShareAt).TotalSeconds -ge 120) { Share-Check }
  if ($tick % 40 -eq 0) { Start-Engine; Set-Awake $script:Busy; if (([DateTime]::Now - $script:UpdAt).TotalMinutes -ge 30) { Check-Update $false } }
}
Stop-Engine; Set-Awake $false
if ($HasForms) { $Tray.Visible = $false; $Tray.Dispose() }
$L.Stop(); Log 'quit'
