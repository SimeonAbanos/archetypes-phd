@echo off
rem Steps 1 and 2 - structural validity of every instance, then semantic validity of the instances
rem valid in step 1.
rem Runs validate.ps1 from this folder. The window stays open until Enter is pressed.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0validate.ps1"
if errorlevel 1 pause
