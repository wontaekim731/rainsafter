#!/bin/sh
# QLEAR 앱 빌드 (리눅스): apt install dotnet-sdk-8.0 후 이 스크립트. 결과물을 이 폴더에 복사해 github.io에서 받게 함
set -e
cd "$(dirname "$0")"
dotnet build -c Release -o /tmp/qbuild
cp /tmp/qbuild/QLEAR.exe /tmp/qbuild/QLEAR.exe.config /tmp/qbuild/Microsoft.Web.WebView2.Core.dll /tmp/qbuild/Microsoft.Web.WebView2.WinForms.dll .
for a in win-x64 win-x86 win-arm64; do mkdir -p runtimes/$a/native; cp /tmp/qbuild/runtimes/$a/native/WebView2Loader.dll runtimes/$a/native/; done
