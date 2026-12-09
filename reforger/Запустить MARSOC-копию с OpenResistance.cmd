@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\start-campaign.ps1" -Map arland -AdditionalAddons 6AC718E283A70A5E -SaveSlot marsoc -LaunchGame
if errorlevel 1 pause
