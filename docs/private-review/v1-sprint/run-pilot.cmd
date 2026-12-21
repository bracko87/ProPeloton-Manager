@echo off
setlocal
cd /d "%~dp0..\..\.." || exit /b 1
set "DATA=%~1"
set "SCOPE=%~2"
if not defined SCOPE set "SCOPE=quick"
if not defined DATA set "DATA=C:\PrivateRaceTests\V1-Multi"
if not exist "%DATA%\manifest.json" exit /b 1
if not exist ".v1-sprint-review" (
  node docs/private-review/v1-sprint/prepare.mjs .v1-sprint-review || exit /b 1
)
node docs/private-review/v1-sprint/package-pilot.mjs "%DATA%" || exit /b 1
node docs/private-review/v1-sprint/recheck-i.mjs "%DATA%" .v1-sprint-review 4 "%SCOPE%" || exit /b 1
echo Offline checks complete. No production changes.
