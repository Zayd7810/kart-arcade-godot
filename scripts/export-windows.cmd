@echo off
rem Builds the Windows game into build\windows\projet-kart.exe: one file,
rem double-click to play.
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=%~dp0..\game"
if not exist "%~dp0..\build\windows" mkdir "%~dp0..\build\windows"
"%GODOT%" --headless --path "%PROJECT%" --import --recovery-mode >nul 2>&1
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --export-release "Windows" ../build/windows/projet-kart.exe
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" exit /b %RC%
copy /y "%~dp0empreinte-exe.cmd" "%~dp0..\build\windows\empreinte.cmd" >nul
exit /b %ERRORLEVEL%
