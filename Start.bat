@echo off
rem Starts space-why. Windows asks for administrator rights.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0spacewhy.ps1"
