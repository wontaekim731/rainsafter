# QLEAR app install (no admin, ASCII only: this file is run with iex)
# - installs to %LOCALAPPDATA%\Programs\QLEAR, shortcuts point straight to QLEAR.exe (no wscript, no hidden PowerShell)
# - removes the old PowerShell version (QLEAR PC); problem DB in %LOCALAPPDATA%\QLEAR PC is kept
$ErrorActionPreference = 'Continue'
$base = 'https://wontaekim731.github.io/rainsafter/pc/app/'
if ($env:QLEAR_BASE) { $base = $env:QLEAR_BASE + 'pc/app/' }
$quiet = [bool]$env:QLEAR_QUIET
function Say($m) { if (-not $quiet) { Write-Host $m } }
$dst = Join-Path $env:LOCALAPPDATA 'Programs\QLEAR'
$src = $null; if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot 'QLEAR.exe'))) { $src = $PSScriptRoot }

Say 'QLEAR: closing the running version...'
try { $wc0 = New-Object Net.WebClient; [void]$wc0.UploadString('http://127.0.0.1:47821/quit', '') } catch {}
for ($i = 0; $i -lt 30; $i++) {
  $busy = $false; try { $t = New-Object Net.Sockets.TcpClient; $t.Connect('127.0.0.1', 47821); $t.Close(); $busy = $true } catch {}
  if (-not $busy) { break }; Start-Sleep -Milliseconds 500
}
try { Get-Process -Name 'QLEAR' -ErrorAction SilentlyContinue | Stop-Process -Force } catch {}
Start-Sleep -Milliseconds 500

New-Item -ItemType Directory -Force -Path $dst | Out-Null
$files = 'QLEAR.exe', 'QLEAR.exe.config', 'Microsoft.Web.WebView2.Core.dll', 'Microsoft.Web.WebView2.WinForms.dll', 'runtimes/win-x64/native/WebView2Loader.dll', 'runtimes/win-x86/native/WebView2Loader.dll', 'runtimes/win-arm64/native/WebView2Loader.dll'
Say 'QLEAR: downloading (about 1 MB)...'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
$wc = New-Object Net.WebClient; $t = [DateTimeOffset]::Now.ToUnixTimeSeconds(); $fail = 0
foreach ($f in $files) {
  $out = Join-Path $dst ($f -replace '/', '\'); New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
  try { if ($src) { Copy-Item -Force (Join-Path $src ($f -replace '/', '\')) $out } else { $wc.DownloadFile($base + $f + '?t=' + $t, $out) }; Unblock-File -Path $out } catch { $fail++; Say ('  failed: ' + $f + ' ' + $_) }
}
if ($fail -gt 0 -and -not (Test-Path (Join-Path $dst 'QLEAR.exe'))) { Say 'QLEAR: download failed. Check the internet connection and try again.'; return }

# remove old PowerShell version (keep its data folder = problem DB)
$sh = New-Object -ComObject WScript.Shell
foreach ($d in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Startup')) {
  try { Remove-Item -Force (Join-Path $d 'QLEAR PC.lnk') -ErrorAction SilentlyContinue } catch {}
}
try { Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine -match 'qlear-pc\.ps1' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } } catch {}
try { Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine -match 'bank\.html\?in=pc&pcs=' -and $_.CommandLine -match '--headless' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } } catch {}
try { Remove-Item -Recurse -Force (Join-Path $env:LOCALAPPDATA 'Programs\QLEAR PC') -ErrorAction SilentlyContinue } catch {}
try { Remove-Item -Recurse -Force 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC' -ErrorAction SilentlyContinue } catch {}

# shortcuts: Start menu, Desktop, Startup (hidden)
$exe = Join-Path $dst 'QLEAR.exe'
function Lnk($path, $arg) { $l = $sh.CreateShortcut($path); $l.TargetPath = $exe; $l.Arguments = $arg; $l.WorkingDirectory = $dst; $l.IconLocation = $exe + ',0'; $l.Description = 'QLEAR'; $l.Save() }
Lnk (Join-Path ([Environment]::GetFolderPath('Programs')) 'QLEAR.lnk') ''
Lnk (Join-Path ([Environment]::GetFolderPath('Desktop')) 'QLEAR.lnk') ''
Lnk (Join-Path ([Environment]::GetFolderPath('Startup')) 'QLEAR.lnk') '--hidden'

# Apps & features entry
$k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEAR'
New-Item -Force -Path $k | Out-Null
Set-ItemProperty $k DisplayName 'QLEAR'
Set-ItemProperty $k DisplayVersion '1.0.1'
Set-ItemProperty $k Publisher 'QLEAR'
Set-ItemProperty $k DisplayIcon ($exe + ',0')
Set-ItemProperty $k InstallLocation $dst
Set-ItemProperty $k UninstallString ('"' + $exe + '" --uninstall')
Set-ItemProperty $k NoModify 1 -Type DWord
Set-ItemProperty $k NoRepair 1 -Type DWord

if ($quiet) { Start-Process $exe -ArgumentList '--hidden' -WorkingDirectory $dst } else { Start-Process $exe -WorkingDirectory $dst }
Say 'OK - QLEAR'
