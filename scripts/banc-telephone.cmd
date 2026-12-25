@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0banc-telephone.ps1" %*
exit /b %ERRORLEVEL%
