; QLEAR PC 설치 파일 (Linux makensis로 만듦: electron-builder가 만든 win-unpacked 폴더를 그대로 담음)
Unicode true
!define APP "QLEAR PC"
!ifndef VER
!define VER "0.1.0"
!endif
!ifndef SRC
!define SRC "dist/win-unpacked"
!endif
Name "${APP}"
OutFile "dist/QLEAR-PC-Setup-${VER}.exe"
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

Section "install"
  nsExec::Exec 'taskkill /F /IM "QLEAR PC.exe"'
  SetOutPath "$INSTDIR"
  File /r "${SRC}/*"
  WriteUninstaller "$INSTDIR\Uninstall QLEAR PC.exe"
  CreateShortcut "$SMPROGRAMS\QLEAR PC.lnk" "$INSTDIR\QLEAR PC.exe"
  CreateShortcut "$DESKTOP\QLEAR PC.lnk" "$INSTDIR\QLEAR PC.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "DisplayName" "${APP}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "DisplayVersion" "${VER}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "Publisher" "QLEAR"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "DisplayIcon" "$INSTDIR\QLEAR PC.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "UninstallString" '"$INSTDIR\Uninstall QLEAR PC.exe"'
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC" "NoRepair" 1
  Exec '"$INSTDIR\QLEAR PC.exe"'
SectionEnd

Section "uninstall"
  nsExec::Exec 'taskkill /F /IM "QLEAR PC.exe"'
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "electron.app.QLEAR PC"
  Delete "$SMPROGRAMS\QLEAR PC.lnk"
  Delete "$DESKTOP\QLEAR PC.lnk"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\QLEARPC"
SectionEnd
