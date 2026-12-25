@echo off
rem Builds the Web export into build\web\index.html (no threads, WebGL 2).
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=%~dp0..\game"
if not exist "%~dp0..\build\web" mkdir "%~dp0..\build\web"
"%GODOT%" --headless --path "%PROJECT%" --import --recovery-mode >nul 2>&1
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --export-release "Web" ../build/web/index.html
exit /b %ERRORLEVEL%
