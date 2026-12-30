@echo off
chcp 65001 >nul
setlocal
title CS 1.6 Demo Inspector - Copiar Mapas y Modelos desde Steam (Solo Lectura)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\sync-resources.ps1" %*
set "EXITCODE=%ERRORLEVEL%"
echo.
pause
exit /b %EXITCODE%
