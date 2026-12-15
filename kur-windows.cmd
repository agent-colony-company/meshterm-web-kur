@echo off
rem MESHTERM web istemcisi kurulumu (Windows): kur-windows.cmd <sunucu-adresi> [kullanici] [port]
chcp 65001 >nul
where powershell.exe >nul 2>nul || (echo HATA: Windows PowerShell bulunamadi. & pause & exit /b 1)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0kur-windows.ps1" %*
