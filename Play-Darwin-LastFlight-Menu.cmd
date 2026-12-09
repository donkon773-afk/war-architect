@echo off
cd /d "%~dp0"
node tools\start-last-flight.js --menu
if errorlevel 1 pause
