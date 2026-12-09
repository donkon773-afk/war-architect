@echo off
cd /d "%~dp0"
node tools/build-acw.js --install
if errorlevel 1 goto failed
node tools/start-acw.js --play
if errorlevel 1 goto failed
exit /b 0
:failed
echo.
echo Close other Arma sessions before starting this scenario.
pause
