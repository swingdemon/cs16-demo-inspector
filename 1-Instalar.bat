@echo off
chcp 65001 >nul
setlocal
title CS 1.6 Demo Inspector - Instalador Aislado (Steam Legacy + VDH)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\setup.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
if not "%EXITCODE%"=="0" (
    echo [ERROR] La instalacion termino con errores ^(codigo %EXITCODE%^).
)
pause
exit /b %EXITCODE%
