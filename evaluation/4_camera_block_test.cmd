@echo off
rem Starts guidance, blocks the camera for 12 s using Android camera privacy, then restores it.
cd /d "%~dp0.."
powershell -ExecutionPolicy Bypass -File evaluation\device\run_device_eval.ps1 -Phase stall
echo Finished. You can close this window.
pause
