# QLEAR PC uninstall
$dst = Join-Path $env:LOCALAPPDATA 'Programs\QLEAR PC'
try { Invoke-WebRequest -UseBasicParsing -Method Post -Uri 'http://127.0.0.1:47821/quit' -TimeoutSec 3 | Out-Null } catch {}
Start-Sleep -Milliseconds 1500
foreach ($d in 'Programs', 'Desktop', 'Startup') { Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path ([Environment]::GetFolderPath($d)) 'QLEAR PC.lnk') }
Remove-Item -Force -Recurse -ErrorAction SilentlyContinue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC'
Set-Location $env:TEMP
Remove-Item -Force -Recurse -ErrorAction SilentlyContinue $dst
Write-Host 'QLEAR PC removed'
