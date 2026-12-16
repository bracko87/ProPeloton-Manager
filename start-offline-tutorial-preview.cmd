@echo off
setlocal
cd /d "%~dp0"
set "PPM_OFFLINE_TUTORIAL_PREVIEW=1"
set "PPM_DEV_PORT=4187"
echo.
echo ProPeloton Manager - OFFLINE tutorial acceptance preview
echo LIVE Supabase is not used. Server is localhost-only.
echo.
start "" cmd /c "timeout /t 4 /nobreak >nul && start http://127.0.0.1:4187/offline-tutorial-preview.html"
npm run dev
