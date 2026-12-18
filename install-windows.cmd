@echo off
rem MESHTERM web client installation (Windows): install-windows.cmd <server-address> [user] [port]
chcp 65001 >nul
where powershell.exe >nul 2>nul || (echo ERROR: Windows PowerShell not found. & pause & exit /b 1)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-windows.ps1" %*
