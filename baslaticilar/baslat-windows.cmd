@echo off
rem MESHTERM web client starter for Windows: runs baslat-windows.ps1 from this folder.
chcp 65001 >nul
where powershell.exe >nul 2>nul || (echo HATA: Windows PowerShell bulunamadi. & pause & exit /b 1)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0baslat-windows.ps1"
