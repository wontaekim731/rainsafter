; QLEAR PC 가벼운 판 설치 파일 (PowerShell 스크립트 + Edge를 화면 없이 사용, 관리자 권한 필요 없음)
Unicode true
!define APP "QLEAR PC"
!ifndef VER
!define VER "0.2.0"
!endif
Name "${APP}"
OutFile "QLEAR-PC-Setup-${VER}.exe"
InstallDir "$LOCALAPPDATA\Programs\QLEAR PC"
RequestExecutionLevel user
SetCompressor /SOLID lzma
Icon "icon.ico"
UninstallIcon "icon.ico"
VIProductVersion "${VER}.0"
VIAddVersionKey "ProductName" "${APP}"
VIAddVersionKey "FileDescription" "QLEAR 문제 은행 PC 프로그램"
VIAddVersionKey "FileVersion" "${VER}"
VIAddVersionKey "LegalCopyright" "QLEAR"
Page instfiles
UninstPage instfiles

!macro StopOld
  nsExec::Exec 'powershell.exe -NoProfile -Command "try { Invoke-WebRequest -UseBasicParsing -Method Post -Uri http://127.0.0.1:47821/quit -TimeoutSec 3 | Out-Null } catch {}"'
  nsExec::Exec 'taskkill /F /IM "QLEAR PC.exe"'
  Sleep 1500
!macroend

Section "install"
  !insertmacro StopOld
  ; 예전(큰) 판이 있으면 지움
  IfFileExists "$INSTDIR\QLEAR PC.exe" 0 +3
    RMDir /r "$INSTDIR"
    DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "electron.app.QLEAR PC"
  SetOutPath "$INSTDIR"
  File "qlear-pc.ps1"
  File "icon.ico"
  WriteUninstaller "$INSTDIR\Uninstall QLEAR PC.exe"
  CreateShortcut "$SMPROGRAMS\QLEAR PC.lnk" "$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INSTDIR\qlear-pc.ps1"' "$INSTDIR\icon.ico"
  CreateShortcut "$DESKTOP\QLEAR PC.lnk" "$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INSTDIR\qlear-pc.ps1"' "$INSTDIR\icon.ico"
  CreateShortcut "$SMSTARTUP\QLEAR PC.lnk" "$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INSTDIR\qlear-pc.ps1" -Hidden' "$INSTDIR\icon.ico"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "DisplayName" "${APP}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "DisplayVersion" "${VER}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "Publisher" "QLEAR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "DisplayIcon" "$INSTDIR\icon.ico"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "UninstallString" '"$INSTDIR\Uninstall QLEAR PC.exe"'
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "NoRepair" 1
  Exec '"$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$INSTDIR\qlear-pc.ps1"'
SectionEnd

Section "uninstall"
  !insertmacro StopOld
  Delete "$SMPROGRAMS\QLEAR PC.lnk"
  Delete "$DESKTOP\QLEAR PC.lnk"
  Delete "$SMSTARTUP\QLEAR PC.lnk"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC"
SectionEnd
