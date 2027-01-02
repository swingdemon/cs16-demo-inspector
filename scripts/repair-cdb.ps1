#Requires -Version 5.1
<#
.SYNOPSIS
    Valida y repara archivos de comentarios .cdb de View Demo Helper v1.3.0
    para evitar cierres inesperados (crash) de CS 1.6 al cargar la demo.

.DESCRIPTION
    Corrige dos bugs upstream conocidos al combinar UnrealDemoScanner + VDH v1.3.0:
    1) Bug en UnrealDemoScanner (Seek(0) seguido de ForceFlushScanResults()):
       sobrescribe los primeros 8 bytes del encabezado .cdb (magic 0x68677701 y count)
       con un comentario, haciendo que VDH lea un count gigante y crashee hl.exe.
    2) Bug en View Demo Helper v1.3.0 (LoadCDB sin chequeo de limite):
       VDH reserva solo 128 espacios fijos de comentarios (0x80). Si un .cdb trae mas
       de 128 marcas, desborda el buffer de memoria y cierra hl.exe al instante.

    Este script recupera todas las marcas validas, prioriza [DETECTED] y [WARNING],
    limita el total a MaxComments (por defecto 100, dejando 28 lugares libres para
    marcas manuales del admin) y reescribe el .cdb en formato binario exacto de VDH.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$CdbPath,
    [int]$MaxComments = 100,
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $CdbPath)) {
    exit 0
}

if ($MaxComments -lt 1) { $MaxComments = 1 }
if ($MaxComments -gt 120) { $MaxComments = 120 }

$VDH_MAGIC = 0x68677701

function Test-ZeroBlock128 {
    param([byte[]]$Bytes, [int]$Offset)
    if (($Offset -lt 0) -or (($Offset + 128) -gt $Bytes.Length)) { return $false }
    for ($k = 0; $k -lt 128; $k++) {
        if ($Bytes[$Offset + $k] -ne 0) { return $false }
    }
    return $true
}

function Try-ReadEntryAt {
    param(
        [byte[]]$Bytes,
        [int]$Offset,
        [switch]$RequireZeroBlock
    )
    # Estructura de entrada VDH: double time (8) + float speed (4) + flags[128] + int32 len (4) + text[len]
    if (($Offset -lt 0) -or (($Offset + 144) -gt $Bytes.Length)) { return $null }

    $timeSec = [BitConverter]::ToDouble($Bytes, $Offset)
    if ([double]::IsNaN($timeSec) -or [double]::IsInfinity($timeSec) -or ($timeSec -lt 0.0) -or ($timeSec -gt 86400.0)) {
        return $null
    }

    $speed = [BitConverter]::ToSingle($Bytes, $Offset + 8)
    if ([single]::IsNaN($speed) -or [single]::IsInfinity($speed) -or ($speed -lt 0.01) -or ($speed -gt 16.0)) {
        return $null
    }

    if ($RequireZeroBlock) {
        if (-not (Test-ZeroBlock128 -Bytes $Bytes -Offset ($Offset + 12))) {
            return $null
        }
    }

    $textLen = [BitConverter]::ToInt32($Bytes, $Offset + 140)
    if (($textLen -lt 1) -or ($textLen -gt 1024)) { return $null }
    if (($Offset + 144 + $textLen) -gt $Bytes.Length) { return $null }

    $rawLen = $textLen
    while (($rawLen -gt 0) -and ($Bytes[$Offset + 144 + $rawLen - 1] -eq 0)) {
        $rawLen--
    }
    if ($rawLen -le 0) { return $null }

    # Verificar que no haya bytes de control inválidos (salvo tab/CR/LF)
    for ($j = 0; $j -lt $rawLen; $j++) {
        $b = $Bytes[$Offset + 144 + $j]
        if (($b -lt 0x20) -and ($b -ne 0x09) -and ($b -ne 0x0A) -and ($b -ne 0x0D)) {
            return $null
        }
    }

    $text = [System.Text.Encoding]::UTF8.GetString($Bytes, $Offset + 144, $rawLen).Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }

    $flags = New-Object byte[] 128
    [Array]::Copy($Bytes, $Offset + 12, $flags, 0, 128)

    return @{
        Time    = $timeSec
        Speed   = $speed
        Flags   = $flags
        Text    = $text
        NextPos = $Offset + 144 + $textLen
        HadNull = ($rawLen -lt $textLen)
    }
}

$bytes = [System.IO.File]::ReadAllBytes($CdbPath)
$needsRewrite = $false
$entries = New-Object System.Collections.Generic.List[hashtable]

$headerValid = $false
if ($bytes.Length -ge 8) {
    $magic = [BitConverter]::ToInt32($bytes, 0)
    $count = [BitConverter]::ToInt32($bytes, 4)
    if (($magic -eq $VDH_MAGIC) -and ($count -gt 0) -and ($count -le 50000)) {
        $pos = 8
        $allParsed = $true
        for ($i = 0; $i -lt $count; $i++) {
            $e = Try-ReadEntryAt -Bytes $bytes -Offset $pos
            if ($null -eq $e) {
                $allParsed = $false
                break
            }
            if ($e.HadNull) { $needsRewrite = $true }
            $entries.Add($e)
            $pos = $e.NextPos
        }
        if ($allParsed -and ($entries.Count -eq $count)) {
            $headerValid = $true
            if ($count -gt $MaxComments) {
                $needsRewrite = $true
            }
        }
    }
}

# Si el encabezado estaba roto (ej. bug Seek(0)+ForceFlushScanResults de UnrealDemoScanner),
# recuperamos todas las entradas válidas escaneando el binario completo (UDS siempre deja 128 ceros).
if (-not $headerValid) {
    $needsRewrite = $true
    $entries.Clear()

    $pos = 0
    while (($pos + 145) -le $bytes.Length) {
        $e = Try-ReadEntryAt -Bytes $bytes -Offset $pos -RequireZeroBlock
        if ($null -ne $e) {
            $entries.Add($e)
            $pos = $e.NextPos
        } else {
            $pos++
        }
    }
}

if (-not $needsRewrite) {
    exit 0
}

if ($entries.Count -eq 0) {
    Remove-Item -LiteralPath $CdbPath -Force -ErrorAction SilentlyContinue
    if (-not $Quiet) {
        Write-Host "[AVISO] El archivo .cdb estaba corrupto y sin marcas recuperables; se quitó para evitar cierres de CS 1.6." -ForegroundColor Yellow
    }
    exit 0
}

# Deduplicar por (tiempo redondeado a 0.01s + texto)
$seen = @{}
$unique = New-Object System.Collections.Generic.List[hashtable]
foreach ($e in $entries) {
    $key = ("{0:0.00}|{1}" -f $e.Time, $e.Text.ToLowerInvariant())
    if (-not $seen.ContainsKey($key)) {
        $seen[$key] = $true
        $unique.Add($e)
    }
}

# Si supera MaxComments, priorizar [DETECTED] > [WARNING] > marcas manuales > [INFO]
$selected = New-Object System.Collections.Generic.List[hashtable]
if ($unique.Count -le $MaxComments) {
    foreach ($u in $unique) { $selected.Add($u) }
} else {
    $pDetected = New-Object System.Collections.Generic.List[hashtable]
    $pWarning  = New-Object System.Collections.Generic.List[hashtable]
    $pManual   = New-Object System.Collections.Generic.List[hashtable]
    $pInfo     = New-Object System.Collections.Generic.List[hashtable]

    foreach ($u in $unique) {
        $t = $u.Text
        if ($t -match '(?i)\[DETECTED\]|\[ОБНАРУЖЕНО\]|^Detected\s+') {
            $pDetected.Add($u)
        } elseif ($t -match '(?i)\[WARNING\]|\[WARN\]|\[FAKELAG\]|^Warning\.|\[ФЕЙК ЛАГ\]') {
            $pWarning.Add($u)
        } elseif ($t -match '(?i)\[INFO\]|\[PLUGIN\]|\[ИНФОРМАЦИЯ\]|\[Модуль\]') {
            $pInfo.Add($u)
        } else {
            $pManual.Add($u)
        }
    }

    foreach ($bucket in @($pDetected, $pWarning, $pManual, $pInfo)) {
        foreach ($item in $bucket) {
            if ($selected.Count -ge $MaxComments) { break }
            $selected.Add($item)
        }
        if ($selected.Count -ge $MaxComments) { break }
    }
}

# Ordenar cronológicamente por tiempo en la demo
$sorted = @($selected | Sort-Object -Property { $_.Time })

# Escribir archivo .cdb binario 100% compatible con View Demo Helper v1.3.0
$ms = New-Object System.IO.MemoryStream
$bw = New-Object System.IO.BinaryWriter($ms)
$zero128 = New-Object byte[] 128

try {
    $bw.Write([int]$VDH_MAGIC)
    $bw.Write([int]$sorted.Count)

    foreach ($item in $sorted) {
        $cleanText = $item.Text -replace '[\r\n]+', ' '
        if ($cleanText.Length -gt 180) {
            $cleanText = $cleanText.Substring(0, 177) + "..."
        }
        $utf8Bytes = [System.Text.Encoding]::UTF8.GetBytes($cleanText)

        $bw.Write([double]$item.Time)
        $bw.Write([single]$item.Speed)
        if (($null -ne $item.Flags) -and ($item.Flags.Length -eq 128)) {
            $bw.Write([byte[]]$item.Flags)
        } else {
            $bw.Write($zero128)
        }
        $bw.Write([int]$utf8Bytes.Length)
        $bw.Write($utf8Bytes)
    }

    $bw.Flush()
    [System.IO.File]::WriteAllBytes($CdbPath, $ms.ToArray())
} finally {
    $bw.Dispose()
    $ms.Dispose()
}

if (-not $Quiet) {
    $reason = if (-not $headerValid) { "encabezado dañado por UDS reparado" } else { "ajustado al límite seguro de VDH" }
    Write-Host "[OK] Archivo .cdb normalizado para View Demo Helper ($($sorted.Count) marcas, $reason)." -ForegroundColor Green
}
