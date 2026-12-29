@echo off
chcp 65001 >nul
setlocal
title CS 1.6 Demo Inspector - Visor Seguro de Demos (-insecure)
if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\launch-demo.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\launch-demo.ps1" -DemoPath "%~1"
)
set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
    echo.
    echo [AVISO] El visor finalizo con codigo %EXITCODE%.
    pause
)
exit /b %EXITCODE%
