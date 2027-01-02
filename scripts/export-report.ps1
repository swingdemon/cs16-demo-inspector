#Requires -Version 5.1
<#
.SYNOPSIS
    Genera un reporte formateado en Markdown listo para pegar en Discord
    a partir de una demo (.dem), las detecciones de UnrealDemoScanner y
    las marcas/comentarios de View Demo Helper (.txt / .cdb).

.DESCRIPTION
    - Lee la cabecera GoldSrc del archivo .dem (mapa, protocolo, tamaño y SHA-256).
    - Incluye el resumen de UnrealDemoScanner si existe <demo>_escaner_uds.txt.
    - Incluye las marcas de View Demo Helper desde <demo>.txt (comment print) o,
      si no se ejecutó comment print, parsea directamente <demo>.cdb en binario.
    - Guarda <demo>_reporte_discord.txt junto a la demo y lo copia al portapapeles.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$DemoPath,
    [switch]$NoClipboard
)

$ErrorActionPreference = "Stop"

$RepoRoot   = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$UdsVerFile = Join-Path $RepoRoot "tools\uds\version.txt"

if (-not (Test-Path -LiteralPath $DemoPath)) {
    throw "No se encontró el archivo de demo: $DemoPath"
}

$DemoFull = (Resolve-Path -LiteralPath $DemoPath).Path
$DemoDir  = [System.IO.Path]::GetDirectoryName($DemoFull)
$DemoName = [System.IO.Path]::GetFileName($DemoFull)
$DemoStem = [System.IO.Path]::GetFileNameWithoutExtension($DemoFull)
$DemoExt  = [System.IO.Path]::GetExtension($DemoFull).ToLowerInvariant()

function Read-NullTerminatedAscii {
    param([byte[]]$Buffer, [int]$Offset, [int]$MaxLen)
    $end = $Offset
    $limit = [Math]::Min($Buffer.Length, $Offset + $MaxLen)
    while (($end -lt $limit) -and ($Buffer[$end] -ne 0)) {
        $end++
    }
    if ($end -le $Offset) { return "" }
    return [System.Text.Encoding]::ASCII.GetString($Buffer, $Offset, ($end - $Offset)).Trim()
}

function Read-GoldSrcDemoHeader {
    param([string]$Path)
    $info = @{
        IsValid = $false
        Map     = ""
        GameDir = ""
        NetProto = 0
    }
    try {
        $fs = [System.IO.File]::OpenRead($Path)
        try {
            if ($fs.Length -lt 544) { return $info }
            $hdr = New-Object byte[] 544
            $read = $fs.Read($hdr, 0, 544)
            if ($read -lt 544) { return $info }
            $magic = Read-NullTerminatedAscii -Buffer $hdr -Offset 0 -MaxLen 8
            if ($magic -ne "HLDEMO") { return $info }
            $info.IsValid  = $true
            $info.NetProto = [BitConverter]::ToInt32($hdr, 12)
            $info.Map      = Read-NullTerminatedAscii -Buffer $hdr -Offset 16 -MaxLen 260
            $info.GameDir  = Read-NullTerminatedAscii -Buffer $hdr -Offset 276 -MaxLen 260
        } finally {
            $fs.Dispose()
        }
    } catch {
    }
    return $info
}

function Format-DemoSeconds {
    param([double]$Seconds)
    if ($Seconds -lt 0) { $Seconds = 0 }
    $mins = [int][Math]::Floor($Seconds / 60.0)
    $rem  = $Seconds - ($mins * 60.0)
    $secs = [int][Math]::Floor($rem)
    $cs   = [int][Math]::Floor(($rem - $secs) * 100.0)
    return ("{0:00}:{1:00}.{2:00}" -f $mins, $secs, $cs)
}

function Read-VdhCdbComments {
    param([string]$CdbPath)
    $items = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $CdbPath)) { return $items }

    try {
        $bytes = [System.IO.File]::ReadAllBytes($CdbPath)
        if ($bytes.Length -lt 8) { return $items }
        $magic = [BitConverter]::ToInt32($bytes, 0)
        if ($magic -ne 0x68677701) { return $items }
        $count = [BitConverter]::ToInt32($bytes, 4)
        if ($count -le 0 -or $count -gt 5000) { return $items }

        $pos = 8
        for ($i = 0; $i -lt $count; $i++) {
            # double time (8) + float speed (4) + reserved (128) + int32 len (4) = 144 bytes
            if (($pos + 144) -gt $bytes.Length) { break }
            $timeSec = [BitConverter]::ToDouble($bytes, $pos)
            $speed   = [BitConverter]::ToSingle($bytes, $pos + 8)
            $textLen = [BitConverter]::ToInt32($bytes, $pos + 140)
            $pos += 144
            if ($textLen -lt 0 -or ($pos + $textLen) -gt $bytes.Length) { break }

            $rawLen = $textLen
            while (($rawLen -gt 0) -and ($bytes[$pos + $rawLen - 1] -eq 0)) {
                $rawLen--
            }
            $text = ""
            if ($rawLen -gt 0) {
                $text = [System.Text.Encoding]::UTF8.GetString($bytes, $pos, $rawLen).Trim()
            }
            $pos += $textLen

            $ts = Format-DemoSeconds -Seconds $timeSec
            $spdStr = if ($speed -gt 0) {
                if ($speed -lt 1.0) {
                    $inv = [Math]::Round(1.0 / $speed, 1)
                    "1/$inv"
                } else {
                    "{0:0.##}x" -f $speed
                }
            } else {
                "1x"
            }

            if (-not [string]::IsNullOrWhiteSpace($text)) {
                $items.Add("$ts ($spdStr) - $text")
            }
        }
    } catch {
    }
    return $items
}

# 1. Metadatos básicos del archivo .dem
$fileInfo = Get-Item -LiteralPath $DemoFull
$sizeMb   = [Math]::Round(($fileInfo.Length / 1MB), 2)
$shaFull  = (Get-FileHash -LiteralPath $DemoFull -Algorithm SHA256).Hash.ToLowerInvariant()
$shaShort = $shaFull.Substring(0, 16)
$hdr      = if ($DemoExt -eq ".dem") { Read-GoldSrcDemoHeader -Path $DemoFull } else { @{ IsValid = $false; Map = ""; NetProto = 0 } }
$mapLabel = if (-not [string]::IsNullOrWhiteSpace($hdr.Map)) { $hdr.Map } else { "desconocido" }

# 2. Leer reporte de UnrealDemoScanner si existe
$udsReportPath = Join-Path $DemoDir ($DemoStem + "_escaner_uds.txt")
$udsVer = ""
if (Test-Path $UdsVerFile) {
    $v = Get-Content -Path $UdsVerFile -Encoding UTF8 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $v) { $udsVer = $v.Trim() }
}

$udsDetected  = New-Object System.Collections.Generic.List[string]
$udsWarnings  = New-Object System.Collections.Generic.List[string]
$hasUdsReport = Test-Path -LiteralPath $udsReportPath

if ($hasUdsReport) {
    foreach ($line in (Get-Content -LiteralPath $udsReportPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        $t = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { continue }
        if ($t -match '(?i)\[DETECTED\]|\[ОБНАРУЖЕНО\]|^Detected\s+') {
            $udsDetected.Add($t)
        } elseif ($t -match '(?i)\[WARNING\]|\[WARN\]|\[FAKELAG\]|^Warning\.|\[ФЕЙК ЛАГ\]') {
            $udsWarnings.Add($t)
        }
    }
}

# 3. Leer marcas de View Demo Helper (.txt preferido; si no existe, parsear .cdb)
$vdhTxtPath = Join-Path $DemoDir ($DemoStem + ".txt")
$vdhCdbPath = Join-Path $DemoDir ($DemoStem + ".cdb")
$manualMarks = New-Object System.Collections.Generic.List[string]

if (Test-Path -LiteralPath $vdhTxtPath) {
    foreach ($line in (Get-Content -LiteralPath $vdhTxtPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        $t = $line.Trim()
        if (-not [string]::IsNullOrWhiteSpace($t)) {
            $manualMarks.Add($t)
        }
    }
} elseif (Test-Path -LiteralPath $vdhCdbPath) {
    $cdbItems = Read-VdhCdbComments -CdbPath $vdhCdbPath
    foreach ($item in $cdbItems) {
        # Si ya tenemos la sección de UDS, evitar duplicar marcas que vinieron del propio escáner
        $isFromUds = $false
        if ($hasUdsReport) {
            if ($item -match '(?i)\[DETECTED\]|\[WARNING\]|\[WARN\]|\[INFO\]|\[FAKELAG\]') {
                $isFromUds = $true
            }
        }
        if (-not $isFromUds) {
            $manualMarks.Add($item)
        }
    }
}

# 4. Armar Markdown limpio para Discord (respetando límite de 2000 caracteres)
$sb = New-Object System.Text.StringBuilder
$dateStr = Get-Date -Format "yyyy-MM-dd HH:mm"

[void]$sb.AppendLine("## Revisión de Demo — ``$DemoName``")
[void]$sb.AppendLine("- **Mapa:** ``$mapLabel`` | **Tamaño:** $sizeMb MB | **Fecha:** $dateStr")
[void]$sb.AppendLine("- **SHA-256:** ``$shaShort...``")

if (Test-Path -LiteralPath $udsReportPath) {
    $verTag = if (-not [string]::IsNullOrWhiteSpace($udsVer)) { " ($udsVer)" } else { "" }
    if ($udsDetected.Count -gt 0) {
        [void]$sb.AppendLine("- **UnrealDemoScanner${verTag}:** **$($udsDetected.Count) DETECCION(ES)**, $($udsWarnings.Count) advertencia(s)")
    } elseif ($udsWarnings.Count -gt 0) {
        [void]$sb.AppendLine("- **UnrealDemoScanner${verTag}:** 0 detecciones, **$($udsWarnings.Count) advertencia(s)**")
    } else {
        [void]$sb.AppendLine("- **UnrealDemoScanner${verTag}:** Sin detecciones automáticas")
    }
}

[void]$sb.AppendLine("- **Veredicto:** *(completar: LIMPIO / SOSPECHOSO / BAN)*")

if ($udsDetected.Count -gt 0) {
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("### Detecciones automáticas (``[DETECTED]``)")
    $limit = [Math]::Min(10, $udsDetected.Count)
    for ($i = 0; $i -lt $limit; $i++) {
        [void]$sb.AppendLine("- ``$($udsDetected[$i])``")
    }
    if ($udsDetected.Count -gt $limit) {
        [void]$sb.AppendLine("- *(... y $($udsDetected.Count - $limit) más en ``${DemoStem}_escaner_uds.txt``)*")
    }
} elseif ($udsWarnings.Count -gt 0) {
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("### Advertencias del escáner (``[WARNING]``)")
    $limit = [Math]::Min(8, $udsWarnings.Count)
    for ($i = 0; $i -lt $limit; $i++) {
        [void]$sb.AppendLine("- ``$($udsWarnings[$i])``")
    }
    if ($udsWarnings.Count -gt $limit) {
        [void]$sb.AppendLine("- *(... y $($udsWarnings.Count - $limit) más en ``${DemoStem}_escaner_uds.txt``)*")
    }
}

if ($manualMarks.Count -gt 0) {
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("### Marcas del admin (View Demo Helper)")
    $limit = [Math]::Min(15, $manualMarks.Count)
    for ($i = 0; $i -lt $limit; $i++) {
        [void]$sb.AppendLine("- ``$($manualMarks[$i])``")
    }
    if ($manualMarks.Count -gt $limit) {
        [void]$sb.AppendLine("- *(... y $($manualMarks.Count - $limit) marcas más)*")
    }
}

$markdown = $sb.ToString().TrimEnd()

# Si supera 1900 caracteres, recortar limpio para que Discord nunca rechace el pegado
if ($markdown.Length -gt 1900) {
    $markdown = $markdown.Substring(0, 1840).TrimEnd() + "`r`n*(... recortado; ver archivo completo)*"
}

$reportOutPath = Join-Path $DemoDir ($DemoStem + "_reporte_discord.txt")
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($reportOutPath, ($markdown + "`r`n`r`nSHA-256 completo: $shaFull`r`n"), $utf8NoBom)

$copied = $false
if (-not $NoClipboard) {
    try {
        Set-Clipboard -Value $markdown
        $copied = $true
    } catch {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [System.Windows.Forms.Clipboard]::SetText($markdown)
            $copied = $true
        } catch {
            $copied = $false
        }
    }
}

Write-Host ""
if ($copied) {
    Write-Host "[OK] Reporte para Discord COPIADO AL PORTAPAPELES (pegá directo con Ctrl+V)." -ForegroundColor Green
}
Write-Host "[OK] Reporte guardado en: $reportOutPath" -ForegroundColor Green
