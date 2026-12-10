# QLEAR PC (PowerShell version) -> QLEAR app
# 0.4.0: the old PowerShell version updates itself to this file. It installs the new QLEAR app
# (its own window + tray, no Edge, no wscript) and exits. Problem DB (%LOCALAPPDATA%\QLEAR PC) is kept.
param([switch]$Hidden, [switch]$NoTray, [switch]$NoEngine, [int]$Port = 47821)
$Ver = '0.4.0'
$ErrorActionPreference = 'Continue'
$base = 'https://wontaekim731.github.io/rainsafter/'
if ($env:QLEAR_BASE) { $base = $env:QLEAR_BASE }
if ($Hidden) { $env:QLEAR_QUIET = '1' }
try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
  $code = [Text.Encoding]::UTF8.GetString((New-Object Net.WebClient).DownloadData($base + 'pc/app/install.ps1?t=' + [DateTimeOffset]::Now.ToUnixTimeSeconds()))
  Invoke-Expression $code
} catch {
  try { Add-Content -Path (Join-Path $env:LOCALAPPDATA 'QLEAR PC\log.txt') -Value ((Get-Date).ToString('s') + ' app install failed: ' + $_) } catch {}
}
