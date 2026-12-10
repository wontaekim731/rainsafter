# QLEAR PC installer (no .exe). Run from PowerShell:
#   [Net.ServicePointManager]::SecurityProtocol=3072; iex ([Text.Encoding]::UTF8.GetString((New-Object Net.WebClient).DownloadData('https://wontaekim731.github.io/rainsafter/pc/lite/install.ps1')))
# Or unzip QLEAR-PC.zip and double-click install.cmd (uses the files beside this script).
# Installs to %LOCALAPPDATA%\Programs\QLEAR PC for this user only (no admin). Files never leave this PC.
$ErrorActionPreference = 'Continue'   # never stop half-way: the last step (start the program) must always run
$base = 'https://wontaekim731.github.io/rainsafter/pc/lite/'
$dst = Join-Path $env:LOCALAPPDATA 'Programs\QLEAR PC'
$quiet = ($env:QLEAR_QUIET -eq '1')   # self-update from the running program: no browser window, start hidden
$src = $null
if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot 'qlear-pc.ps1'))) { $src = $PSScriptRoot }
function Say($t) { Write-Host $t -ForegroundColor Cyan }
Say 'QLEAR PC ...'

# stop the running one (new or old)
try { Invoke-WebRequest -UseBasicParsing -Method Post -Uri 'http://127.0.0.1:47821/quit' -TimeoutSec 3 | Out-Null } catch {}
try { Get-Process -Name 'QLEAR PC' -ErrorAction SilentlyContinue | Stop-Process -Force } catch {}
for ($i = 0; $i -lt 20; $i++) { try { Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:47821/status' -TimeoutSec 1 | Out-Null; Start-Sleep -Milliseconds 500 } catch { break } }
Start-Sleep -Milliseconds 800
# remove the old big (Electron) version
if (Test-Path (Join-Path $dst 'QLEAR PC.exe')) {
  try { Remove-Item -Recurse -Force $dst } catch {}
  try { Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'electron.app.QLEAR PC' -ErrorAction SilentlyContinue } catch {}
}
New-Item -ItemType Directory -Force -Path $dst | Out-Null

$files = 'qlear-pc.ps1', 'icon.ico', 'uninstall.ps1'
# 0.3.4: no more wscript/vbs (AhnLab blocks wscript -> powershell)
try { Remove-Item -Force (Join-Path $dst 'qlear-pc.vbs') -ErrorAction SilentlyContinue } catch {}
if ($src) {
  foreach ($f in $files) { Copy-Item -Force (Join-Path $src $f) (Join-Path $dst $f) }
} else {
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
  $wc = New-Object Net.WebClient
  $t = [DateTimeOffset]::Now.ToUnixTimeSeconds()
  foreach ($f in $files) { $wc.DownloadFile($base + $f + '?t=' + $t, (Join-Path $dst $f)) }
}
foreach ($f in $files) { try { Unblock-File -Path (Join-Path $dst $f) } catch {} }

# shortcuts: Start menu, Desktop, Startup (hidden)
$sh = New-Object -ComObject WScript.Shell
$ps = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$run = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dst 'qlear-pc.ps1') + '"'
function Lnk($path, $arg) { $l = $sh.CreateShortcut($path); $l.TargetPath = $ps; $l.Arguments = $arg; $l.WorkingDirectory = $dst; $l.WindowStyle = 7; $l.IconLocation = (Join-Path $dst 'icon.ico'); $l.Description = 'QLEAR PC'; $l.Save() }
Lnk (Join-Path ([Environment]::GetFolderPath('Programs')) 'QLEAR PC.lnk') $run
Lnk (Join-Path ([Environment]::GetFolderPath('Desktop')) 'QLEAR PC.lnk') $run
Lnk (Join-Path ([Environment]::GetFolderPath('Startup')) 'QLEAR PC.lnk') ($run + ' -Hidden')

# Apps & features entry
$k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC'
New-Item -Force -Path $k | Out-Null
Set-ItemProperty $k DisplayName 'QLEAR PC'
Set-ItemProperty $k DisplayVersion '0.3.4'
Set-ItemProperty $k Publisher 'QLEAR'
Set-ItemProperty $k DisplayIcon (Join-Path $dst 'icon.ico')
Set-ItemProperty $k UninstallString ('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $dst 'uninstall.ps1') + '"')
Set-ItemProperty $k NoModify 1 -Type DWord
Set-ItemProperty $k NoRepair 1 -Type DWord

if ($quiet) { Start-Process $ps -WindowStyle Hidden -ArgumentList ($run + ' -Hidden') } else { Start-Process $ps -WindowStyle Hidden -ArgumentList $run }
Say 'OK - QLEAR PC'
