@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\start-campaign.ps1" -Map takistan -AdditionalAddons 6AC718E283A70A5E -LaunchGame
if errorlevel 1 pause
