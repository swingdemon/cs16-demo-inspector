@echo off
chcp 65001 >nul
setlocal
title CS 1.6 Demo Inspector - Actualizar Configuracion
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\apply-config.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
pause
exit /b %EXITCODE%
