@echo off
setlocal
title CS 1.6 Demo Inspector - Escaner Automatico (UnrealDemoScanner)
cd /d "%~dp0"

echo.
if "%~1"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\scan-demo.ps1"
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\scan-demo.ps1" -DemoPath "%~1"
)

set "EXITCODE=%ERRORLEVEL%"
if not "%EXITCODE%"=="0" (
    echo.
    echo [AVISO] El escaner finalizo con codigo %EXITCODE%.
)
echo.
pause
endlocal
