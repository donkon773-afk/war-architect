@echo off
rem Stops the dedicated server and the headless client started by Play-Australia2038-HC.cmd.
rem Save the campaign in the game first: the server is stopped at once.
cd /d "%~dp0"
node tools/start-australia2038-hc.js --stop
pause
