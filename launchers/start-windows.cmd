@echo off
rem MESHTERM web client starter for Windows: runs start-windows.ps1 from this folder.
chcp 65001 >nul
where powershell.exe >nul 2>nul || (echo ERROR: Windows PowerShell not found. & pause & exit /b 1)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-windows.ps1"
