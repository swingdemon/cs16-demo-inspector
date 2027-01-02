#Requires -Version 5.1
<#
.SYNOPSIS
    Copia SOLO recursos estáticos (mapas, modelos, sprites, sonidos, texturas)
    en modo SOLO LECTURA desde cstrike_downloads de tu Steam principal hacia
    el cliente aislado client\cstrike_downloads.

.DESCRIPTION
    Útil cuando el servidor no tiene FastDL público o falta algún modelo custom
    (como cuchillos, skins de jugadores o mapas propios).
    - NUNCA escribe, modifica ni borra archivos en tu instalación principal de Steam.
    - NUNCA copia .cfg, .dll, .exe, .asi ni configuraciones personales.
#>

[CmdletBinding()]
param(
    [string]$SteamHalfLifeDir = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ClientDir = Join-Path $RepoRoot "client"
$DstDownloads = Join-Path $ClientDir "cstrike_downloads"

$AllowedExtensions = @(
    ".bsp", ".mdl", ".spr", ".wav", ".mp3", ".wad",
    ".tga", ".bmp", ".res", ".txt", ".nav"
)

function Find-SteamHalfLifeDir {
    $candidates = New-Object System.Collections.Generic.List[string]

    # 1. Buscar ruta de Steam en el registro (solo lectura)
    $steamRoots = @()
    foreach ($regPath in @("HKCU:\Software\Valve\Steam", "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam")) {
        if (Test-Path $regPath) {
            $props = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
            foreach ($propName in @("SteamPath", "InstallPath")) {
                if ($props.$propName) {
                    $steamRoots += ($props.$propName -replace '/', '\')
                }
            }
        }
    }
    $steamRoots += "C:\Program Files (x86)\Steam"
    $steamRoots += "C:\Program Files\Steam"
    $steamRoots = $steamRoots | Select-Object -Unique

    foreach ($sr in $steamRoots) {
        $hl = Join-Path $sr "steamapps\common\Half-Life"
        if (Test-Path (Join-Path $hl "cstrike_downloads")) {
            $candidates.Add($hl)
        }
        # Revisar bibliotecas adicionales en libraryfolders.vdf
        $vdf = Join-Path $sr "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($line in (Get-Content -Path $vdf -ErrorAction SilentlyContinue)) {
                if ($line -match '"path"\s+"([^"]+)"') {
                    $libRoot = ($Matches[1] -replace '\\\\', '\')
                    $libHl = Join-Path $libRoot "steamapps\common\Half-Life"
                    if ((Test-Path (Join-Path $libHl "cstrike_downloads")) -and (-not $candidates.Contains($libHl))) {
                        $candidates.Add($libHl)
                    }
                }
            }
        }
    }

    if ($candidates.Count -eq 1) {
        return $candidates[0]
    }
    if ($candidates.Count -gt 1) {
        $bestDir = $candidates[0]
        $bestCount = -1
        foreach ($cand in $candidates) {
            $cnt = (Get-ChildItem -Path (Join-Path $cand "cstrike_downloads") -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count
            if ($cnt -gt $bestCount) {
                $bestCount = $cnt
                $bestDir = $cand
            }
        }
        return $bestDir
    }
    return ""
}

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  CS 1.6 Demo Inspector - Copiar Recursos desde Steam (Solo Lectura)" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  [SEGURIDAD] Este script SOLO LEE mapas/modelos/sonidos desde" -ForegroundColor Green
Write-Host "              cstrike_downloads de Steam. Nunca modifica Steam ni" -ForegroundColor Green
Write-Host "              copia archivos .cfg, .dll, .asi ni .exe." -ForegroundColor Green
Write-Host ""

if (-not (Test-Path (Join-Path $ClientDir "hl.exe"))) {
    Write-Host "[ERROR] No se encontró el cliente aislado en $ClientDir" -ForegroundColor Red
    Write-Host "        Ejecutá primero '1-Instalar.bat'." -ForegroundColor Yellow
    exit 1
}

if ([string]::IsNullOrWhiteSpace($SteamHalfLifeDir)) {
    $SteamHalfLifeDir = Find-SteamHalfLifeDir
}

if ([string]::IsNullOrWhiteSpace($SteamHalfLifeDir)) {
    Write-Host "[AVISO] No se detectó automáticamente tu carpeta Half-Life de Steam." -ForegroundColor Yellow
    $SteamHalfLifeDir = (Read-Host "Ingresá la ruta completa a tu carpeta Half-Life (ej: D:\SteamLibrary\steamapps\common\Half-Life)").Trim().Trim('"')
}

$SrcDownloads = Join-Path $SteamHalfLifeDir "cstrike_downloads"
if (-not (Test-Path $SrcDownloads)) {
    Write-Host "[ERROR] No se encontró la carpeta: $SrcDownloads" -ForegroundColor Red
    Write-Host "        (Esa carpeta se crea cuando entrás a servidores con mapas/modelos custom desde Steam.)" -ForegroundColor Yellow
    exit 1
}

if (-not (Test-Path $DstDownloads)) {
    New-Item -ItemType Directory -Path $DstDownloads -Force | Out-Null
}

Write-Host "  Origen (solo lectura): $SrcDownloads" -ForegroundColor White
Write-Host "  Destino (aislado):     $DstDownloads" -ForegroundColor Yellow
Write-Host ""
Write-Host "  Buscando mapas, modelos, sprites y texturas..." -ForegroundColor Cyan

$files = Get-ChildItem -Path $SrcDownloads -Recurse -File -ErrorAction SilentlyContinue
$copied = 0
$skipped = 0
$ignored = 0

foreach ($f in $files) {
    $ext = $f.Extension.ToLowerInvariant()
    if ($AllowedExtensions -notcontains $ext) {
        $ignored++
        continue
    }
    $relPath = $f.FullName.Substring($SrcDownloads.Length).TrimStart('\', '/')
    $dstFile = Join-Path $DstDownloads $relPath
    $dstDir = Split-Path -Path $dstFile -Parent

    if ((Test-Path -LiteralPath $dstFile) -and ((Get-Item -LiteralPath $dstFile).Length -eq $f.Length)) {
        $skipped++
        continue
    }
    if (-not (Test-Path -LiteralPath $dstDir)) {
        New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
    }
    Copy-Item -LiteralPath $f.FullName -Destination $dstFile -Force
    $copied++
}

Write-Host ""
Write-Host "[OK] Sincronización completada." -ForegroundColor Green
Write-Host "     Copiados nuevos/actualizados: $copied" -ForegroundColor White
Write-Host "     Ya existentes (omitidos):     $skipped" -ForegroundColor Gray
Write-Host "     Ignorados por seguridad:      $ignored (.cfg/.dll/etc.)" -ForegroundColor Gray
Write-Host ""
Write-Host "Ahora podés volver a abrir tu demo con '2-VerDemo.bat'." -ForegroundColor Cyan
