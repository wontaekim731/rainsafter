@echo off
rem QLEAR PC install (no admin)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
pause
