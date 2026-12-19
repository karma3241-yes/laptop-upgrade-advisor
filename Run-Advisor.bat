@echo off
title Laptop Upgrade Advisor
echo.
echo   Checking your laptop... this takes a few seconds.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0advisor.ps1"
echo.
echo   Press any key to close this window.
pause >nul
