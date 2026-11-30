@echo off
rem Automated software tests and simulated-input evaluations (no phone needed).
cd /d "%~dp0.."
if not exist evaluation\results\automated mkdir evaluation\results\automated
if not exist evaluation\results\simulated mkdir evaluation\results\simulated
echo Running full automated test suite...
call flutter --version > evaluation\results\automated\flutter_version.txt 2>&1
call flutter test --reporter json > evaluation\results\automated\flutter_test_report.json 2> evaluation\results\automated\flutter_test_stderr.txt
call flutter test --reporter expanded > evaluation\results\automated\flutter_test_expanded.txt 2>&1
echo Running distance and prioritisation evaluation...
call flutter test evaluation\dart\cp2_evaluation_test.dart --reporter expanded > evaluation\results\simulated\evaluation_run_log.txt 2>&1
echo DONE > evaluation\results\automated\STEP1_DONE.txt
echo Finished. You can close this window.
