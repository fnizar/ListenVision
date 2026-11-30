@echo off
rem Prop the phone up facing a room with obstacles, USB connected, screen unlocked.
cd /d "%~dp0.."
powershell -ExecutionPolicy Bypass -File evaluation\device\run_device_eval.ps1 -Phase session -Minutes 5
echo Finished. You can close this window.
pause
