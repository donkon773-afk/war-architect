@echo off
cd /d "%~dp0"
node tools\start-last-flight.js
if errorlevel 1 pause
