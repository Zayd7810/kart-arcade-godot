@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0servir-web.ps1" %*
exit /b %ERRORLEVEL%
