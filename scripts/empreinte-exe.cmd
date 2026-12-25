@echo off
chcp 65001 >nul
setlocal DisableDelayedExpansion
set "EXE=%~dp0projet-kart.exe"
set "RC=1"
if not exist "%EXE%" (
    echo Introuvable : "%EXE%"
    goto fin
)
set "OWN_NAME=empreinte-%COMPUTERNAME%.txt"
set "TARGET="
if not "%~1"=="" (
    set "TARGET=%~f1"
) else (
    for %%F in ("%~dp0empreinte-*.txt") do (
        if /I not "%%~nxF"=="%OWN_NAME%" (
            if not defined TARGET set "TARGET=%%~fF"
        )
    )
    if not defined TARGET set "TARGET=%~dp0%OWN_NAME%"
)
for %%F in ("%TARGET%") do set "TARGET_NAME=%%~nxF"
set "EXISTED=0"
if exist "%TARGET%" set "EXISTED=1"
if "%EXISTED%"=="1" (
    echo Calcul de l'empreinte des 8 courses et comparaison avec "%TARGET_NAME%" ^(environ 1 minute^)...
) else (
    echo Calcul de l'empreinte des 8 courses en cours ^(environ 1 minute^)...
)
rem Let Godot record the verdict even when the release executable has no console.
set "JOURNAL=%TEMP%\projet-kart-empreinte-%RANDOM%-%RANDOM%.log"
"%EXE%" --headless --fixed-fps 60 --log-file "%JOURNAL%" -- --empreinte "%TARGET%" >nul 2>&1
set "RC=%ERRORLEVEL%"
echo.
if not "%RC%"=="0" (
    findstr /b /c:"Course diff" "%JOURNAL%"
    if errorlevel 1 (
        echo Le calcul de l'empreinte a échoué.
        if exist "%JOURNAL%" type "%JOURNAL%"
    )
) else if "%EXISTED%"=="1" (
    echo Même course que "%TARGET_NAME%".
) else if exist "%TARGET%" (
    echo Empreinte enregistrée dans "%TARGET_NAME%".
    echo Copiez ce fichier à côté de projet-kart.exe sur l'autre PC, puis relancez empreinte.cmd.
) else (
    echo Échec de l'enregistrement dans "%TARGET_NAME%".
    set "RC=1"
)
if exist "%JOURNAL%" del /q "%JOURNAL%"
:fin
echo.
if not defined KART_EMPREINTE_SANS_PAUSE pause
exit /b %RC%
