@echo off
rem Runs every automated test headless (no window). Exit code 0 = all tests pass.
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=%~dp0..\game"
rem Refresh the import cache so new class_name scripts are known before running.
"%GODOT%" --headless --path "%PROJECT%" --import >nul 2>&1
"%GODOT%" --headless --path "%PROJECT%" -s res://addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
exit /b %ERRORLEVEL%
