@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\start-campaign.ps1" -Map arland -LaunchGame
if errorlevel 1 pause
