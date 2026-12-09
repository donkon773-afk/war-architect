@echo off
rem Australia 2038 on three processes: dedicated server + headless client + the game.
rem The headless client runs on the server executable with its own identity and profile folder,
rem so your Steam account and your game profile stay free.
cd /d "%~dp0"
node tools/start-australia2038-hc.js %*
if errorlevel 1 goto failed
echo.
echo The game connects to the local server (127.0.0.1:25570) by itself. When you finish, run Stop-Australia2038-HC.cmd.
pause
exit /b 0
:failed
echo.
echo Start failed. Close every Arma window (and an earlier server: Stop-Australia2038-HC.cmd) and try again.
pause
