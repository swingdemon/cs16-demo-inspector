#Requires -Version 5.1
<#
.SYNOPSIS
    Aplica las configuraciones en español (vdh.cfg y demo_inspector.cfg)
    al cliente aislado de CS 1.6 sin tocar la instalación principal de Steam.
#>

[CmdletBinding()]
param(
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ClientDir = Join-Path $RepoRoot "client"
$ConfigDir = Join-Path $RepoRoot "config"

$CstrikeDir = Join-Path $ClientDir "cstrike"
$VdhDir = Join-Path $CstrikeDir "plugmod\view_demo_helper"
$DemosDir = Join-Path $CstrikeDir "demos"

if (-not $Quiet) {
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  CS 1.6 Demo Inspector - Aplicar Configuración en Español" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
}

if (-not (Test-Path (Join-Path $ClientDir "hl.exe"))) {
    Write-Host "[ERROR] No se encontró el cliente aislado en:" -ForegroundColor Red
    Write-Host "        $ClientDir" -ForegroundColor Yellow
    Write-Host "        Ejecutá primero '1-Instalar.bat'." -ForegroundColor Yellow
    exit 1
}

if (-not (Test-Path $VdhDir)) {
    New-Item -ItemType Directory -Path $VdhDir -Force | Out-Null
}
if (-not (Test-Path $DemosDir)) {
    New-Item -ItemType Directory -Path $DemosDir -Force | Out-Null
}

# 1. Copiar vdh.cfg (con comentarios y opciones en español) + opcional vdh.user.cfg local
$SrcVdhCfg = Join-Path $ConfigDir "vdh.cfg"
$UserVdhCfg = Join-Path $ConfigDir "vdh.user.cfg"
$DstVdhCfg = Join-Path $VdhDir "vdh.cfg"
if (Test-Path $SrcVdhCfg) {
    Copy-Item -Path $SrcVdhCfg -Destination $DstVdhCfg -Force
    if (Test-Path $UserVdhCfg) {
        $userContent = Get-Content -Path $UserVdhCfg -Raw -Encoding UTF8
        if (-not [string]::IsNullOrWhiteSpace($userContent)) {
            Add-Content -Path $DstVdhCfg -Value "`r`n// --- Overrides locales (config/vdh.user.cfg) ---`r`n$userContent" -Encoding ASCII
        }
    }
    if (-not $Quiet) { Write-Host "[OK] vdh.cfg aplicado en: $DstVdhCfg" -ForegroundColor Green }
} elseif (-not $Quiet) {
    Write-Host "[AVISO] No se encontró $SrcVdhCfg" -ForegroundColor Yellow
}

# 2. Copiar demo_inspector.cfg (alias, controles y machete en español)
$SrcInspectorCfg = Join-Path $ConfigDir "demo_inspector.cfg"
$DstInspectorCfg = Join-Path $CstrikeDir "demo_inspector.cfg"
if (Test-Path $SrcInspectorCfg) {
    Copy-Item -Path $SrcInspectorCfg -Destination $DstInspectorCfg -Force
    if (-not $Quiet) { Write-Host "[OK] demo_inspector.cfg aplicado en: $DstInspectorCfg" -ForegroundColor Green }
} elseif (-not $Quiet) {
    Write-Host "[AVISO] No se encontró $SrcInspectorCfg" -ForegroundColor Yellow
}

# 3. Asegurar steam_appid.txt (10 = Counter-Strike 1.6) sin BOM
$AppIdFile = Join-Path $ClientDir "steam_appid.txt"
[System.IO.File]::WriteAllText($AppIdFile, "10", [System.Text.Encoding]::ASCII)

# 4. Limpiar archivos de documentacion en ruso sin uso dentro de client\
foreach ($ruDoc in @("README.txt", "CHANGELOG.txt")) {
    $ruPath = Join-Path $VdhDir $ruDoc
    if (Test-Path $ruPath) {
        Remove-Item -Path $ruPath -Force -ErrorAction SilentlyContinue
    }
}

# 5. Traducir 100% de View Demo Helper v1.3.0 al español (reversible y verificada por SHA-256)
$TranslateScript = Join-Path $PSScriptRoot "translate-vdh.ps1"
if (Test-Path $TranslateScript) {
    if ($Quiet) {
        & $TranslateScript -Quiet
    } else {
        & $TranslateScript
    }
}

if (-not $Quiet) {
    Write-Host "[OK] steam_appid.txt verificado (AppID 10 - ejecución aislada)." -ForegroundColor Green
    Write-Host ""
    Write-Host "Listo. Tus demos y archivos .cdb en 'client\cstrike\demos' no fueron modificados." -ForegroundColor Cyan
    Write-Host "Tu instalación principal de Steam CS 1.6 no fue tocada." -ForegroundColor Green
}
