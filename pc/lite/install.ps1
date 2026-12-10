# QLEAR PC install -> now installs the QLEAR app (pc/app/install.ps1). ASCII only (run with iex).
$ErrorActionPreference = 'Continue'
$b = 'https://wontaekim731.github.io/rainsafter/'
if ($env:QLEAR_BASE) { $b = $env:QLEAR_BASE }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ([Text.Encoding]::UTF8.GetString((New-Object Net.WebClient).DownloadData($b + 'pc/app/install.ps1?t=' + [DateTimeOffset]::Now.ToUnixTimeSeconds())))
