@echo off
rem Fingerprints of reference races (bots, no window): to prove that a rework of the
rem code leaves races as they were. Run it before the change with a file that does not
rem exist yet (it is saved), then after with the same file (compared: exit code 1 if a
rem race differs). Without arguments, compare with the baseline beside this script.
rem Same machine only, like a replay.
rem   scripts\empreinte-courses.cmd <file>
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=%~dp0..\game"
"%GODOT%" --headless --path "%PROJECT%" --import --recovery-mode >nul 2>&1
if errorlevel 1 exit /b %ERRORLEVEL%
if "%~1"=="" (
    "%GODOT%" --headless --path "%PROJECT%" --script res://tools/empreinte_courses.gd -- "%~dp0empreinte-reference.txt"
) else (
    "%GODOT%" --headless --path "%PROJECT%" --script res://tools/empreinte_courses.gd -- %*
)
exit /b %ERRORLEVEL%
