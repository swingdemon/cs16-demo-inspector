#Requires -Version 5.1
<#
.SYNOPSIS
    Escanea una demo (.dem o .zip) con UnrealDemoScanner (auto-actualizable),
    genera las marcas (.cdb) listas para View Demo Helper, muestra un resumen en
    español y permite abrirla al instante en CS 1.6 o copiar el reporte para Discord.

.PARAMETER DemoPath
    Ruta opcional a un archivo .dem (o .zip con un .dem adentro).
    Si se omite, abre un selector de archivos de Windows.

.PARAMETER SkipUpdateCheck
    Omite la comprobación de nueva versión de UnrealDemoScanner en GitHub.

.PARAMETER NoLaunchPrompt
    Solo escanea y no pregunta si abrir CS 1.6 al terminar.
#>

[CmdletBinding()]
param(
    [string]$DemoPath = "",
    [switch]$SkipUpdateCheck,
    [switch]$NoLaunchPrompt
)

$ErrorActionPreference = "Stop"

# Habilitar TLS 1.2 para descargas en Windows PowerShell 5.1
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {
}

$RepoRoot    = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ToolsDir    = Join-Path $RepoRoot "tools"
$UdsDir      = Join-Path $ToolsDir "uds"
$UdsExe      = Join-Path $UdsDir "UnrealDemoScanner.exe"
$UdsVerFile  = Join-Path $UdsDir "version.txt"
$UdsLangFile = Join-Path $UdsDir "lang.en"
$UdsApiUrl   = "https://api.github.com/repos/UnrealKaraulov/UnrealDemoScanner/releases/latest"

function Ensure-UnrealDemoScanner {
    param([switch]$SkipCheck)

    if (-not (Test-Path $UdsDir)) {
        New-Item -ItemType Directory -Path $UdsDir -Force | Out-Null
    }

    $installedVer = ""
    if (Test-Path $UdsVerFile) {
        $installedVer = (Get-Content -Path $UdsVerFile -Encoding UTF8 -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($null -ne $installedVer) {
            $installedVer = $installedVer.Trim()
        } else {
            $installedVer = ""
        }
    }

    $hasLocal = Test-Path $UdsExe

    if ($SkipCheck -and $hasLocal) {
        if (-not (Test-Path $UdsLangFile)) {
            [System.IO.File]::WriteAllText($UdsLangFile, "", [System.Text.Encoding]::ASCII)
        }
        return $installedVer
    }

    Write-Host "[1/3] Verificando última versión de UnrealDemoScanner en GitHub..." -ForegroundColor Cyan

    $release = $null
    try {
        $headers = @{ "User-Agent" = "cs16-demo-inspector" }
        $release = Invoke-RestMethod -Uri $UdsApiUrl -Headers $headers -TimeoutSec 6 -ErrorAction Stop
    } catch {
        if ($hasLocal) {
            Write-Host "[AVISO] No se pudo consultar GitHub (sin conexión o límite temporal)." -ForegroundColor Yellow
            $verLabel = if ([string]::IsNullOrWhiteSpace($installedVer)) { "local" } else { $installedVer }
            Write-Host "        Usando la versión ya instalada: $verLabel" -ForegroundColor Gray
            if (-not (Test-Path $UdsLangFile)) {
                [System.IO.File]::WriteAllText($UdsLangFile, "", [System.Text.Encoding]::ASCII)
            }
            return $installedVer
        } else {
            throw "No se pudo descargar UnrealDemoScanner desde GitHub y no existe copia local: $($_.Exception.Message)"
        }
    }

    $latestTag = ""
    if ($null -ne $release.tag_name) {
        $latestTag = ([string]$release.tag_name).Trim()
    }

    $zipAsset = $null
    if ($null -ne $release.assets) {
        foreach ($asset in $release.assets) {
            if ($asset.name -match '\.zip$') {
                $zipAsset = $asset
                break
            }
        }
    }

    if ($hasLocal -and (-not [string]::IsNullOrWhiteSpace($latestTag)) -and ($installedVer -eq $latestTag)) {
        Write-Host "[OK] UnrealDemoScanner ya está en la última versión ($latestTag)." -ForegroundColor Green
        if (-not (Test-Path $UdsLangFile)) {
            [System.IO.File]::WriteAllText($UdsLangFile, "", [System.Text.Encoding]::ASCII)
        }
        return $latestTag
    }

    if ($null -eq $zipAsset -or [string]::IsNullOrWhiteSpace($zipAsset.browser_download_url)) {
        if ($hasLocal) {
            Write-Host "[AVISO] La release '$latestTag' no trae archivo .zip; se usa la copia local." -ForegroundColor Yellow
            return $installedVer
        }
        throw "No se encontró el archivo .zip de UnrealDemoScanner en la última release de GitHub."
    }

    if ($hasLocal) {
        Write-Host "[INFO] Nueva versión disponible: $latestTag (tenías: $installedVer). Actualizando..." -ForegroundColor Yellow
    } else {
        Write-Host "[INFO] Descargando UnrealDemoScanner $latestTag (~1.6 MB)..." -ForegroundColor Yellow
    }

    $tmpZip = Join-Path $ToolsDir "uds_download.zip"
    $tmpExtract = Join-Path $ToolsDir "uds_extract_tmp"

    try {
        if (Test-Path $tmpZip) { Remove-Item -Path $tmpZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path $tmpExtract) { Remove-Item -Path $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue }

        $headers = @{ "User-Agent" = "cs16-demo-inspector" }
        Invoke-WebRequest -Uri $zipAsset.browser_download_url -OutFile $tmpZip -Headers $headers -UseBasicParsing -TimeoutSec 60

        Expand-Archive -Path $tmpZip -DestinationPath $tmpExtract -Force

        $foundExe = Get-ChildItem -Path $tmpExtract -Filter "UnrealDemoScanner.exe" -Recurse | Select-Object -First 1
        if ($null -eq $foundExe) {
            throw "El archivo descargado no contiene UnrealDemoScanner.exe."
        }

        $sourceRoot = $foundExe.Directory.FullName
        Copy-Item -Path (Join-Path $sourceRoot "*") -Destination $UdsDir -Recurse -Force

        [System.IO.File]::WriteAllText($UdsVerFile, $latestTag, [System.Text.Encoding]::ASCII)
        [System.IO.File]::WriteAllText($UdsLangFile, "", [System.Text.Encoding]::ASCII)

        Write-Host "[OK] UnrealDemoScanner $latestTag instalado en tools\uds\." -ForegroundColor Green
        return $latestTag
    } finally {
        if (Test-Path $tmpZip) { Remove-Item -Path $tmpZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path $tmpExtract) { Remove-Item -Path $tmpExtract -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  CS 1.6 DEMO INSPECTOR - Escáner Automático (UnrealDemoScanner)" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Asegurar que UnrealDemoScanner esté instalado y actualizado
$udsVersion = Ensure-UnrealDemoScanner -SkipCheck:$SkipUpdateCheck

# 2. Seleccionar demo si no se pasó por parámetro / arrastrar y soltar
if ([string]::IsNullOrWhiteSpace($DemoPath)) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = "Seleccioná una demo de CS 1.6 (.dem o .zip) para escanear"
        $dialog.Filter = "Demos de CS 1.6 (*.dem;*.zip)|*.dem;*.zip|Todos los archivos (*.*)|*.*"
        $dialog.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        $dialog.Multiselect = $false
        $result = $dialog.ShowDialog()
        if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
            $DemoPath = $dialog.FileName
        }
    } catch {
        Write-Host "[ERROR] No se pudo abrir el selector gráfico. Arrastrá la .dem sobre 2-EscanearDemo.bat." -ForegroundColor Red
        exit 1
    }
}

if ([string]::IsNullOrWhiteSpace($DemoPath)) {
    Write-Host "Operación cancelada (no se seleccionó ninguna demo)." -ForegroundColor Yellow
    exit 0
}

if (-not (Test-Path -LiteralPath $DemoPath)) {
    Write-Host "[ERROR] El archivo no existe: $DemoPath" -ForegroundColor Red
    exit 1
}

$OriginalDemoFull = (Resolve-Path -LiteralPath $DemoPath).Path
$DemoFileName     = [System.IO.Path]::GetFileName($OriginalDemoFull)
$DemoDir          = [System.IO.Path]::GetDirectoryName($OriginalDemoFull)
$DemoStem         = [System.IO.Path]::GetFileNameWithoutExtension($OriginalDemoFull)
$DemoExt          = [System.IO.Path]::GetExtension($OriginalDemoFull).ToLowerInvariant()

$UdsCdbPath       = Join-Path $DemoDir ($DemoStem + ".cdb")
$VdhTxtPath       = Join-Path $DemoDir ($DemoStem + ".txt")
$UdsReportPath    = Join-Path $DemoDir ($DemoStem + "_escaner_uds.txt")

# Respaldar temporalmente <demo>.txt de VDH si ya existía (para que -cmd2 de UDS no lo pise)
$vdhTxtBackup = $null
if (Test-Path -LiteralPath $VdhTxtPath) {
    $vdhTxtBackup = $VdhTxtPath + ".vdh_bak_" + (Get-Date -Format "yyyyMMddHHmmss")
    Move-Item -LiteralPath $VdhTxtPath -Destination $vdhTxtBackup -Force
}

# Guardar marca de tiempo de .cdb previo si ya existía (para informar si UDS generó uno nuevo)
$hadPrevCdb = Test-Path -LiteralPath $UdsCdbPath
$prevCdbWriteTime = if ($hadPrevCdb) { (Get-Item -LiteralPath $UdsCdbPath).LastWriteTimeUtc } else { [DateTime]::MinValue }

Write-Host ""
Write-Host "[2/3] Escaneando: $DemoFileName" -ForegroundColor Cyan
Write-Host "      Esto puede tardar unos segundos según el tamaño de la demo..." -ForegroundColor Gray
Write-Host ""

$udsExitCode = 0
Push-Location $UdsDir
try {
    # -skip omite el chequeo interno lento y el menú interactivo
    # -cmd1 guarda las marcas .cdb para View Demo Helper
    # -cmd2 exporta las detecciones a texto (sin abrir Bloc de notas porque queda cmd 0 en cola)
    & $UdsExe $OriginalDemoFull "-skip" "-cmd1" "-cmd2"
    $udsExitCode = $LASTEXITCODE
} finally {
    Pop-Location
}

# Mover el .txt generado por UDS a *_escaner_uds.txt y restaurar cualquier .txt previo de VDH
$udsGeneratedTxt = $false
if (Test-Path -LiteralPath $VdhTxtPath) {
    Move-Item -LiteralPath $VdhTxtPath -Destination $UdsReportPath -Force
    $udsGeneratedTxt = $true
} elseif (Test-Path -LiteralPath $UdsReportPath) {
    # Limpiar reporte viejo de un escaneo anterior si ahora salió limpio sin detecciones
    Remove-Item -LiteralPath $UdsReportPath -Force -ErrorAction SilentlyContinue
}

if (($null -ne $vdhTxtBackup) -and (Test-Path -LiteralPath $vdhTxtBackup)) {
    Move-Item -LiteralPath $vdhTxtBackup -Destination $VdhTxtPath -Force
}

$cdbUpdated = $false
if (Test-Path -LiteralPath $UdsCdbPath) {
    $newWriteTime = (Get-Item -LiteralPath $UdsCdbPath).LastWriteTimeUtc
    if ((-not $hadPrevCdb) -or ($newWriteTime -gt $prevCdbWriteTime)) {
        $cdbUpdated = $true
    }
    # Reparar/normalizar el .cdb de UDS (corrige bug Seek(0)+ForceFlushScanResults y límite de 128 marcas de VDH)
    $repairCdbScript = Join-Path $PSScriptRoot "repair-cdb.ps1"
    if (Test-Path $repairCdbScript) {
        & $repairCdbScript -CdbPath $UdsCdbPath
        if (-not (Test-Path -LiteralPath $UdsCdbPath)) {
            $cdbUpdated = $false
        }
    }
}

# 3. Parsear y mostrar resumen claro en español
$detectedLines = New-Object System.Collections.Generic.List[string]
$warningLines  = New-Object System.Collections.Generic.List[string]
$infoLines     = New-Object System.Collections.Generic.List[string]

if ($udsGeneratedTxt -and (Test-Path -LiteralPath $UdsReportPath)) {
    $rawLines = Get-Content -LiteralPath $UdsReportPath -Encoding UTF8 -ErrorAction SilentlyContinue
    foreach ($line in $rawLines) {
        $t = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { continue }

        if ($t -match '(?i)\[DETECTED\]|\[ОБНАРУЖЕНО\]|^Detected\s+') {
            $detectedLines.Add($t)
        } elseif ($t -match '(?i)\[WARNING\]|\[WARN\]|\[FAKELAG\]|^Warning\.|\[ФЕЙК ЛАГ\]') {
            $warningLines.Add($t)
        } else {
            $infoLines.Add($t)
        }
    }
}

Write-Host ""
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  [3/3] RESUMEN DEL ESCANEO - $DemoFileName" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan

if ($detectedLines.Count -gt 0) {
    Write-Host "  ESTADO: $($detectedLines.Count) DETECCION(ES) [DETECTED] | $($warningLines.Count) advertencia(s)" -ForegroundColor Red
    Write-Host "  (Alta probabilidad de cheat/script; revisar los instantes en CS 1.6)" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  Detecciones principales:" -ForegroundColor Red
    $shown = 0
    foreach ($d in $detectedLines) {
        Write-Host "    * $d" -ForegroundColor Red
        $shown++
        if ($shown -ge 15) {
            Write-Host "    ... y $($detectedLines.Count - $shown) más en $([System.IO.Path]::GetFileName($UdsReportPath))" -ForegroundColor DarkRed
            break
        }
    }
} elseif ($warningLines.Count -gt 0) {
    Write-Host "  ESTADO: 0 detecciones | $($warningLines.Count) ADVERTENCIA(S) [WARNING]" -ForegroundColor Yellow
    Write-Host "  (Momentos sospechosos que requieren revisión visual en CS 1.6)" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  Advertencias:" -ForegroundColor Yellow
    $shown = 0
    foreach ($w in $warningLines) {
        Write-Host "    * $w" -ForegroundColor Yellow
        $shown++
        if ($shown -ge 12) {
            Write-Host "    ... y $($warningLines.Count - $shown) más en $([System.IO.Path]::GetFileName($UdsReportPath))" -ForegroundColor DarkYellow
            break
        }
    }
} else {
    Write-Host "  ESTADO: SIN DETECCIONES AUTOMATICAS (0 detected / 0 warnings)" -ForegroundColor Green
    Write-Host "  Nota: Esto NO garantiza que el jugador esté limpio; cheats modernos" -ForegroundColor Gray
    Write-Host "        requieren revisión visual en CS 1.6 con View Demo Helper." -ForegroundColor Gray
}

if ($infoLines.Count -gt 0) {
    Write-Host ""
    Write-Host "  Notas informativas ($($infoLines.Count)):" -ForegroundColor DarkCyan
    $shown = 0
    foreach ($inf in $infoLines) {
        Write-Host "    - $inf" -ForegroundColor Gray
        $shown++
        if ($shown -ge 6) {
            Write-Host "    ... y $($infoLines.Count - $shown) más en $([System.IO.Path]::GetFileName($UdsReportPath))" -ForegroundColor DarkGray
            break
        }
    }
}

Write-Host ""
if ($cdbUpdated) {
    Write-Host "[OK] Marcas guardadas para View Demo Helper: $([System.IO.Path]::GetFileName($UdsCdbPath))" -ForegroundColor Green
    Write-Host "     Al abrir en CS 1.6, escribí 'comment' o 'comment goto 1' en consola para saltar directo." -ForegroundColor White
}
if ($udsGeneratedTxt) {
    Write-Host "[OK] Detalle completo guardado en: $([System.IO.Path]::GetFileName($UdsReportPath))" -ForegroundColor Green
}
Write-Host "==================================================================" -ForegroundColor Cyan

if ($NoLaunchPrompt) {
    exit $udsExitCode
}

# 4. Encadenar directo al visor de CS 1.6 o exportar reporte para Discord
$canOpenInCs = ($DemoExt -eq ".dem")
$openedCs = $false

if ($canOpenInCs) {
    Write-Host ""
    $openAnswer = Read-Host "¿Querés abrir ahora esta demo en CS 1.6 para revisar las marcas? (S/n)"
    if ($openAnswer -notin @("n", "N", "no", "NO")) {
        $openedCs = $true
        & (Join-Path $PSScriptRoot "launch-demo.ps1") -DemoPath $OriginalDemoFull
    }
}

if (-not $openedCs) {
    $exportScript = Join-Path $PSScriptRoot "export-report.ps1"
    if (Test-Path $exportScript) {
        Write-Host ""
        $repAnswer = Read-Host "¿Querés copiar el reporte formateado para Discord al portapapeles? (S/n)"
        if ($repAnswer -notin @("n", "N", "no", "NO")) {
            & $exportScript -DemoPath $OriginalDemoFull
        }
    }
}
