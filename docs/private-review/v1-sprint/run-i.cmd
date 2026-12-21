@echo off
setlocal
cd /d "%~dp0..\..\.." || exit /b 1
set "DATA=%~1"
if not defined DATA set "DATA=C:\PrivateRaceTests\V1-Multi"
if not exist "%DATA%\manifest.json" (
  echo Cannot find manifest.json in "%DATA%". Extract the private package first.
  exit /b 1
)
if not exist ".v1-sprint-review" (
  node docs/private-review/v1-sprint/prepare.mjs .v1-sprint-review || exit /b 1
)
node docs/private-review/v1-sprint/check.mjs .v1-sprint-review || exit /b 1
node docs/private-review/v1-sprint/test-terrain.mjs .v1-sprint-review || exit /b 1
node docs/private-review/v1-sprint/test-h.mjs .v1-sprint-review || exit /b 1
node docs/private-review/v1-sprint/test-i.mjs .v1-sprint-review || exit /b 1
node docs/private-review/v1-sprint/multi.mjs "%DATA%" .v1-sprint-review 100 4 AGHI || exit /b 1
echo Done. See the report folder printed above.
