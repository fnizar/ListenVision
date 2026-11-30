@echo off
rem Reads phone, build and installed-app information over ADB. Changes nothing.
cd /d "%~dp0.."
powershell -ExecutionPolicy Bypass -File evaluation\device\run_device_eval.ps1 -Phase info
echo Finished. You can close this window.
