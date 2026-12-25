@echo off
rem Builds the Android debug APK into build\projet-kart-debug.apk.
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=%~dp0..\game"
if not exist "%~dp0..\build" mkdir "%~dp0..\build"
"%GODOT%" --headless --path "%PROJECT%" --import >nul 2>&1
"%GODOT%" --headless --path "%PROJECT%" --export-debug "Android" ../build/projet-kart-debug.apk
exit /b %ERRORLEVEL%
