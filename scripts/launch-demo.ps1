#Requires -Version 5.1
<#
.SYNOPSIS
    Lanza el cliente aislado de CS 1.6 (steam_legacy + View Demo Helper)
    en modo seguro (-insecure -nomaster) sin modificar tu configuración principal.

.PARAMETER DemoPath
    Ruta opcional a un archivo .dem (también podés arrastrar un .dem sobre 2-VerDemo.bat).
#>

[CmdletBinding()]
param(
    [string]$DemoPath = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ClientDir = Join-Path $RepoRoot "client"
$ConfigDir = Join-Path $RepoRoot "config"
$CacheDir = Join-Path $RepoRoot "tools\cache"

$HlExe = Join-Path $ClientDir "hl.exe"
$VdhAsi = Join-Path $ClientDir "vdh_loader.asi"
# Staged directo en client\cstrike\ (NO subcarpeta demos\) porque VDH v1.3.0 duplica
# la subcarpeta al armar rutas de .cdb/.txt ("demos\demos/...") y hace fallar comment print.
$CstrikeDir = Join-Path $ClientDir "cstrike"
$LauncherIni = Join-Path $ConfigDir "launcher.ini"

function Read-LauncherConfig {
    $cfg = @{
        ancho             = "1280"
        alto              = "720"
        modo_ventana      = "true"
        sin_bordes        = "false"
        render            = "gl"
        nofbo             = "false"
        nomsaa            = "false"
        silenciar_voz     = "false"
        proteger_registro = "true"
        parametros_extra  = ""
    }
    if (Test-Path $LauncherIni) {
        foreach ($line in (Get-Content -Path $LauncherIni -Encoding UTF8)) {
            $trimmed = $line.Trim()
            if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith("#") -or $trimmed.StartsWith(";") -or $trimmed.StartsWith("[")) {
                continue
            }
            $idx = $trimmed.IndexOf("=")
            if ($idx -gt 0) {
                $k = $trimmed.Substring(0, $idx).Trim().ToLowerInvariant()
                $v = $trimmed.Substring($idx + 1).Trim()
                $cfg[$k] = $v
            }
        }
    }
    return $cfg
}

function Get-SafeDemoName {
    param([string]$OriginalFileName)
    $base = [System.IO.Path]::GetFileNameWithoutExtension($OriginalFileName)
    # Reemplazar espacios y caracteres no ASCII/problemáticos para el comando viewdemo de GoldSrc
    $normalized = $base.Normalize([System.Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $normalized.ToCharArray()) {
        $cat = [System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch)
        if ($cat -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$sb.Append($ch)
        }
    }
    $clean = $sb.ToString() -replace '[^A-Za-z0-9_]', '_'
    $clean = $clean -replace '_+', '_'
    $clean = $clean.Trim('_')
    if ([string]::IsNullOrWhiteSpace($clean)) {
        $clean = "demo_" + (Get-Date -Format "yyyyMMdd_HHmmss")
    }
    return "$clean.dem"
}

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  CS 1.6 DEMO INSPECTOR - Lanzador Seguro (-insecure)" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Verificar instalación aislada
if (-not (Test-Path $HlExe)) {
    Write-Host "[ERROR] No se encontró el cliente aislado en:" -ForegroundColor Red
    Write-Host "        $HlExe" -ForegroundColor Yellow
    Write-Host "        Ejecutá primero '1-Instalar.bat'." -ForegroundColor Yellow
    exit 1
}

if (-not (Test-Path $VdhAsi)) {
    Write-Host "[AVISO] No se encontró 'client\vdh_loader.asi'. View Demo Helper podría no cargarse." -ForegroundColor Yellow
    Write-Host "        Ejecutá '1-Instalar.bat' para reinstalar VDH." -ForegroundColor Yellow
}

# Aplicar automáticamente config\vdh.cfg, config\demo_inspector.cfg y steam_appid.txt
# (así cualquier cambio o git pull entra solo al abrir una demo)
& (Join-Path $PSScriptRoot "apply-config.ps1") -Quiet

if (-not (Test-Path $CacheDir)) {
    New-Item -ItemType Directory -Path $CacheDir -Force | Out-Null
}

# 2. Comprobaciones de seguridad (otro CS abierto / anticheats / Steam)
$existingHl = Get-Process -Name "hl" -ErrorAction SilentlyContinue
if ($existingHl) {
    Write-Host "[BLOQUEADO] Ya hay un Counter-Strike / Half-Life (hl.exe) abierto." -ForegroundColor Red
    Write-Host "            Cerrá tu CS 1.6 principal antes de abrir el visor de demos" -ForegroundColor Yellow
    Write-Host "            para evitar conflictos de configuración o de proceso." -ForegroundColor Yellow
    exit 1
}

$criticalAcPatterns = @("wargods", "wcd", "myac", "ucp", "fastcup", "faceitclient")
$infoAcPatterns = @("vgtray", "vgc", "easyanticheat")
$runningProcs = Get-Process -ErrorAction SilentlyContinue
$detectedCriticalAC = @()
$detectedInfoAC = @()
foreach ($p in $runningProcs) {
    $pname = $p.ProcessName.ToLowerInvariant()
    $matched = $false
    foreach ($pat in $criticalAcPatterns) {
        if ($pname -like "*$pat*") {
            $detectedCriticalAC += $p.ProcessName
            $matched = $true
            break
        }
    }
    if (-not $matched) {
        foreach ($pat in $infoAcPatterns) {
            if ($pname -like "*$pat*") {
                $detectedInfoAC += $p.ProcessName
                break
            }
        }
    }
}
$detectedCriticalAC = $detectedCriticalAC | Select-Object -Unique
$detectedInfoAC = $detectedInfoAC | Select-Object -Unique

if ($detectedInfoAC.Count -gt 0) {
    Write-Host "[INFO] Anticheats de arranque detectados en segundo plano: $($detectedInfoAC -join ', ')" -ForegroundColor DarkYellow
    Write-Host "       (Solo aviso informativo; no bloquea el visor de CS 1.6.)" -ForegroundColor DarkGray
}

if ($detectedCriticalAC.Count -gt 0) {
    Write-Host "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!" -ForegroundColor Red
    Write-Host "  [ALERTA ANTI-CHEAT] Se detectaron procesos de anticheat activos:" -ForegroundColor Red
    Write-Host "  $($detectedCriticalAC -join ', ')" -ForegroundColor Yellow
    Write-Host "  View Demo Helper inyecta una DLL de análisis de demos y NO debe" -ForegroundColor White
    Write-Host "  usarse con WarGods u otros anticheats de CS abiertos." -ForegroundColor White
    Write-Host "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!" -ForegroundColor Red
    Write-Host ""
    $forceOpen = Read-Host "¿Seguro que querés continuar igual? Se recomienda cerrar el anticheat (s/N)"
    if ($forceOpen -notin @("s", "S", "si", "SI")) {
        Write-Host "Lanzamiento cancelado por seguridad." -ForegroundColor Yellow
        exit 0
    }
}

$steamProc = Get-Process -Name "steam" -ErrorAction SilentlyContinue
if (-not $steamProc) {
    Write-Host "[AVISO] No se detectó Steam abierto en tu PC." -ForegroundColor Yellow
    Write-Host "        El cliente oficial steam_legacy necesita que Steam esté abierto" -ForegroundColor Yellow
    Write-Host "        en segundo plano para validar que tenés CS 1.6." -ForegroundColor Yellow
    $openSteam = Read-Host "        ¿Querés abrir Steam ahora automáticamente? (S/n)"
    if ($openSteam -notin @("n", "N", "no", "NO")) {
        try {
            Start-Process "steam://open/main"
            Write-Host "        Esperando a que Steam inicie (presioná Enter cuando ya esté conectado)..." -ForegroundColor Cyan
        } catch {
            Write-Host "        Abrí Steam manualmente y presioná Enter para seguir." -ForegroundColor Yellow
        }
    }
    Read-Host "        Presioná Enter para continuar o Ctrl+C para cancelar"
}

# 3. Selección de archivo .dem si no se pasó uno arrastrado
if ([string]::IsNullOrWhiteSpace($DemoPath)) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = "Seleccioná una demo de CS 1.6 (.dem) para inspeccionar"
        $dialog.Filter = "Demos de CS 1.6 (*.dem)|*.dem|Todos los archivos (*.*)|*.*"
        $dialog.InitialDirectory = [Environment]::GetFolderPath("Desktop")
        $dialog.Multiselect = $false
        $result = $dialog.ShowDialog()
        if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
            $DemoPath = $dialog.FileName
        }
    } catch {
        Write-Host "[INFO] No se pudo abrir el selector gráfico; podés abrir el visor y usar Ctrl+V." -ForegroundColor Gray
    }
}

$OriginalDemoFull = ""
$CopiedDemoFull = ""
$IsTemporaryCopy = $false
$RelativeDemoArg = ""

if (-not [string]::IsNullOrWhiteSpace($DemoPath)) {
    if (-not (Test-Path -LiteralPath $DemoPath)) {
        Write-Host "[ERROR] El archivo de demo no existe: $DemoPath" -ForegroundColor Red
        exit 1
    }
    $OriginalDemoFull = (Resolve-Path -LiteralPath $DemoPath).Path
    $safeName = Get-SafeDemoName -OriginalFileName ([System.IO.Path]::GetFileName($OriginalDemoFull))
    $CopiedDemoFull = Join-Path $CstrikeDir $safeName

    # Copiar .dem si no es exactamente el mismo archivo ya dentro de client\cstrike
    if (-not $OriginalDemoFull.Equals($CopiedDemoFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        $IsTemporaryCopy = $true
        Copy-Item -LiteralPath $OriginalDemoFull -Destination $CopiedDemoFull -Force

        # Limpiar cualquier .cdb/.txt viejo con el mismo nombre para evitar mezcla de comentarios
        foreach ($staleExt in @(".cdb", ".txt")) {
            $staleMeta = [System.IO.Path]::ChangeExtension($CopiedDemoFull, $staleExt)
            if (Test-Path -LiteralPath $staleMeta) {
                Remove-Item -LiteralPath $staleMeta -Force -ErrorAction SilentlyContinue
            }
        }

        # Si existe un archivo de comentarios .cdb junto a la demo original, validarlo/repararlo y copiarlo también
        $origCdb = [System.IO.Path]::ChangeExtension($OriginalDemoFull, ".cdb")
        $copyCdb = [System.IO.Path]::ChangeExtension($CopiedDemoFull, ".cdb")
        if (Test-Path -LiteralPath $origCdb) {
            $repairCdbScript = Join-Path $PSScriptRoot "repair-cdb.ps1"
            if (Test-Path $repairCdbScript) {
                & $repairCdbScript -CdbPath $origCdb
            }
            if (Test-Path -LiteralPath $origCdb) {
                Copy-Item -LiteralPath $origCdb -Destination $copyCdb -Force
                Write-Host "[OK] Comentarios previos (.cdb) cargados junto con la demo." -ForegroundColor Green
            }
        }
    }

    $RelativeDemoArg = $safeName
    Write-Host "[OK] Demo preparada: $safeName" -ForegroundColor Green
} else {
    Write-Host "[INFO] Abriendo visor sin demo inicial." -ForegroundColor Cyan
    Write-Host "       Tip: Copiá cualquier archivo .dem en Windows (Ctrl+C) y pegalo" -ForegroundColor White
    Write-Host "            dentro del juego con Ctrl+V (función de View Demo Helper)." -ForegroundColor White
}

# 4. Armar parámetros de lanzamiento seguros
$cfg = Read-LauncherConfig
$argsList = New-Object System.Collections.Generic.List[string]
$argsList.Add("-game")
$argsList.Add("cstrike")
$argsList.Add("-steam")
$argsList.Add("-insecure")
$argsList.Add("-nomaster")
$argsList.Add("-noforcemparms")
$argsList.Add("-noforcemaccel")
$argsList.Add("-console")

switch ($cfg["render"].ToLowerInvariant()) {
    "d3d"      { $argsList.Add("-d3d") }
    "software" { $argsList.Add("-soft") }
    default    { $argsList.Add("-gl") }
}

if ($cfg["modo_ventana"].ToLowerInvariant() -eq "true") {
    $argsList.Add("-windowed")
    if ($cfg["sin_bordes"].ToLowerInvariant() -eq "true") {
        $argsList.Add("-noborder")
    }
} else {
    $argsList.Add("-full")
}

if ($cfg["nofbo"].ToLowerInvariant() -eq "true") {
    $argsList.Add("-nofbo")
}
if ($cfg["nomsaa"].ToLowerInvariant() -eq "true") {
    $argsList.Add("-nomsaa")
}

if ($cfg["ancho"] -match '^\d+$') {
    $argsList.Add("-w")
    $argsList.Add($cfg["ancho"])
}
if ($cfg["alto"] -match '^\d+$') {
    $argsList.Add("-h")
    $argsList.Add($cfg["alto"])
}

if (-not [string]::IsNullOrWhiteSpace($cfg["parametros_extra"])) {
    foreach ($token in ($cfg["parametros_extra"] -split '\s+')) {
        if (-not [string]::IsNullOrWhiteSpace($token)) {
            $argsList.Add($token)
        }
    }
}

$argsList.Add("+exec")
$argsList.Add("demo_inspector.cfg")

if ($cfg["silenciar_voz"].ToLowerInvariant() -eq "true") {
    $argsList.Add("+voice_enable")
    $argsList.Add("0")
}

$AutoDemoCfg = Join-Path $ClientDir "cstrike\_auto_demo.cfg"
if (Test-Path $AutoDemoCfg) {
    Remove-Item -Path $AutoDemoCfg -Force -ErrorAction SilentlyContinue
}
if (-not [string]::IsNullOrWhiteSpace($RelativeDemoArg)) {
    # Usar un .cfg temporal evita que GoldSrc corte el nombre de la demo en guiones ('-') o '+'
    [System.IO.File]::WriteAllText($AutoDemoCfg, "viewdemo `"$RelativeDemoArg`"`r`n", [System.Text.Encoding]::ASCII)
    $argsList.Add("+exec")
    $argsList.Add("_auto_demo.cfg")
}

# 5. Respaldar registro de video de Half-Life (HKCU\Software\Valve\Half-Life\Settings)
#    Si quedó un backup sin restaurar de una sesión anterior cerrada con la X o un crash,
#    lo restauramos primero para NO pisar nunca la configuración original de Steam.
$ProtectReg = ($cfg["proteger_registro"].ToLowerInvariant() -eq "true")
$RegKeyPath = "HKCU\Software\Valve\Half-Life\Settings"
$RegPsPath = "HKCU:\Software\Valve\Half-Life\Settings"
$RegBackupFile = Join-Path $CacheDir "hl_settings_backup.reg"
$DidBackupReg = $false

if ($ProtectReg) {
    if ((Test-Path $RegBackupFile) -and ((Get-Item $RegBackupFile).Length -gt 0)) {
        Write-Host "[AVISO] Se detectó un respaldo de registro sin restaurar de una sesión anterior." -ForegroundColor Yellow
        & reg.exe import $RegBackupFile | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] Configuración de video original de Steam recuperada automáticamente." -ForegroundColor Green
            Remove-Item -Path $RegBackupFile -Force -ErrorAction SilentlyContinue
        }
    }

    if (Test-Path $RegPsPath) {
        & reg.exe export $RegKeyPath $RegBackupFile /y | Out-Null
        if (($LASTEXITCODE -eq 0) -and (Test-Path $RegBackupFile) -and ((Get-Item $RegBackupFile).Length -gt 0)) {
            $DidBackupReg = $true
            Write-Host "[OK] Respaldo de configuración de video de tu Steam guardado." -ForegroundColor Green
        }
    }
}

# 6. Lanzar CS 1.6 aislado y esperar cierre para restaurar registro, sincronizar comentarios y limpiar
Write-Host ""
Write-Host "Iniciando visor aislado de CS 1.6 (-insecure -nomaster)..." -ForegroundColor Cyan
Write-Host "Atajos rápidos: F1 = Ayuda VDH | Espacio = Pausa | 1-4 = Saltar segs | Shift+0..9 = Capas" -ForegroundColor Yellow
Write-Host "No cierres esta ventana hasta salir del juego (restaura tu config de video y comentarios)." -ForegroundColor Gray
Write-Host ""

try {
    $proc = Start-Process -FilePath $HlExe -ArgumentList $argsList.ToArray() -WorkingDirectory $ClientDir -PassThru
    $proc.WaitForExit()
} finally {
    if (Test-Path $AutoDemoCfg) {
        Remove-Item -Path $AutoDemoCfg -Force -ErrorAction SilentlyContinue
    }
    if ($DidBackupReg -and (Test-Path $RegBackupFile)) {
        & reg.exe import $RegBackupFile | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] Configuración de video original de tu Steam restaurada." -ForegroundColor Green
            Remove-Item -Path $RegBackupFile -Force -ErrorAction SilentlyContinue
        } else {
            Write-Host "[AVISO] No se pudo restaurar el respaldo del registro automáticamente." -ForegroundColor Yellow
            Write-Host "        Podés importarlo manualmente desde: $RegBackupFile" -ForegroundColor Yellow
        }
    }

    # Sincronizar comentarios (.cdb y .txt) de vuelta junto a la demo original y limpiar copia temporal
    if ($IsTemporaryCopy -and -not [string]::IsNullOrWhiteSpace($OriginalDemoFull) -and -not [string]::IsNullOrWhiteSpace($CopiedDemoFull)) {
        foreach ($ext in @(".cdb", ".txt")) {
            $srcMeta = [System.IO.Path]::ChangeExtension($CopiedDemoFull, $ext)
            $dstMeta = [System.IO.Path]::ChangeExtension($OriginalDemoFull, $ext)
            if (Test-Path -LiteralPath $srcMeta) {
                Copy-Item -LiteralPath $srcMeta -Destination $dstMeta -Force
                Write-Host "[OK] Archivo de comentarios guardado junto a tu demo: $dstMeta" -ForegroundColor Green
                Remove-Item -LiteralPath $srcMeta -Force -ErrorAction SilentlyContinue
            }
        }
        if (Test-Path -LiteralPath $CopiedDemoFull) {
            Remove-Item -LiteralPath $CopiedDemoFull -Force -ErrorAction SilentlyContinue
        }
    }
}

# 7. Si la demo tiene comentarios (.txt/.cdb) o reporte del escáner, ofrecer exportar reporte para Discord
if (-not [string]::IsNullOrWhiteSpace($OriginalDemoFull) -and (Test-Path -LiteralPath $OriginalDemoFull)) {
    $origDir  = [System.IO.Path]::GetDirectoryName($OriginalDemoFull)
    $origStem = [System.IO.Path]::GetFileNameWithoutExtension($OriginalDemoFull)
    $hasTxt   = Test-Path -LiteralPath (Join-Path $origDir ($origStem + ".txt"))
    $hasCdb   = Test-Path -LiteralPath (Join-Path $origDir ($origStem + ".cdb"))
    $hasUds   = Test-Path -LiteralPath (Join-Path $origDir ($origStem + "_escaner_uds.txt"))

    $exportScript = Join-Path $PSScriptRoot "export-report.ps1"
    if (($hasTxt -or $hasCdb -or $hasUds) -and (Test-Path $exportScript)) {
        Write-Host ""
        $repAnswer = Read-Host "¿Querés generar y copiar el reporte para Discord al portapapeles? (S/n)"
        if ($repAnswer -notin @("n", "N", "no", "NO")) {
            & $exportScript -DemoPath $OriginalDemoFull
        }
    }
}
