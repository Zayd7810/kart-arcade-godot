@echo off
rem Draws the top-down plans of the circuits into docs\circuit-gris.svg,
rem docs\circuit-gris-cle.svg, docs\circuit-angles.svg, docs\circuit-limites.svg
rem and docs\essai-looping.svg,
rem from the same data and code as the game.
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=%~dp0..\game"
"%GODOT%" --headless --path "%PROJECT%" --import >nul 2>&1
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/plan_circuit.gd -- res://tracks/circuit_gris.tres "%~dp0..\docs\circuit-gris.svg"
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/plan_circuit.gd -- res://tracks/circuit_gris.tres "%~dp0..\docs\circuit-gris-cle.svg" --cle
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/plan_circuit.gd -- res://tracks/circuit_angles.tres "%~dp0..\docs\circuit-angles.svg"
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/plan_circuit.gd -- res://tracks/circuit_limites.tres "%~dp0..\docs\circuit-limites.svg"
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/plan_circuit.gd -- res://tracks/circuit_volcan.tres "%~dp0..\docs\circuit-volcan.svg" --cle
if errorlevel 1 exit /b %ERRORLEVEL%
"%GODOT%" --headless --path "%PROJECT%" --script res://tools/plan_circuit.gd -- res://tracks/essai_looping.tres "%~dp0..\docs\essai-looping.svg"
exit /b %ERRORLEVEL%
