@echo off
rem Rebuilds the HC2 kit for the laptop (mods.txt, local mods) and sends it via Tailscale.
rem Run after every rebuild of local mods. Arguments pass through: Send-Napf-HC2.cmd -NoSend
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\send-napf-hc2-kit.ps1" %*
pause
