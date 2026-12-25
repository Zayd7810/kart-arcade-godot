@echo off
rem Compares GodotPhysics3D and Jolt Physics on what the kart controller needs
rem (docs/decision-moteur-physique.md). Every scenario runs in two separate
rem launches per engine, to check that a replay is identical from one launch
rem to the next. Exit code 1 = a run was not replayed identically.
setlocal
if "%GODOT%"=="" set "GODOT=M:\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "BENCH=%~dp0."
set "OUT=%~dp0resultats.jsonl"
if exist "%OUT%" del "%OUT%"
for %%E in ("GodotPhysics3D" "Jolt Physics") do (
	(
		echo [physics]
		echo 3d/physics_engine=%%E
	) > "%~dp0override.cfg"
	for %%S in (contact_tiles contact_tiles_m0 contact_mesh hover_tiles hover_tiles_m0 hover_mesh jump_tiles jump_tiles_m0 jump_mesh wall_mesh wall_boxes wall_boxes_m0 perf12 perf24 rays idle_empty idle_mesh) do (
		for %%P in (1 2) do (
			"%GODOT%" --headless --fixed-fps 60 --path "%BENCH%" --script res://bench.gd -- %%S | findstr /b /c:"RESULT " >> "%OUT%"
		)
	)
)
del "%~dp0override.cfg"
python -I "%~dp0resume.py" "%OUT%"
exit /b %ERRORLEVEL%
