#Requires -Version 5.1
<#
.SYNOPSIS
    Instala un cliente limpio y aislado de Counter-Strike 1.6 (rama steam_legacy)
    con View Demo Helper (VDH) y configuración completa en español.

.DESCRIPTION
    - Descarga SteamCMD oficial de Valve en .\tools\steamcmd
    - Descarga CS 1.6 (AppID 10, rama -beta steam_legacy) en .\client
      usando la cuenta de Steam del admin (la contraseña nunca pasa por el script)
    - Descarga innoextract (código abierto) y vdh_setup.exe desde GitHub oficial
    - Extrae View Demo Helper SIN ejecutar el instalador .exe (0 cambios en el registro
      y 0 riesgo de tocar tu instalación principal de Steam CS 1.6)
    - Aplica la configuración optimizada en español
#>

[CmdletBinding()]
param(
    [string]$SteamUser = "",
    [switch]$SkipSteamCmd
)

$ErrorActionPreference = "Stop"
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ToolsDir = Join-Path $RepoRoot "tools"
$SteamCmdDir = Join-Path $ToolsDir "steamcmd"
$InnoDir = Join-Path $ToolsDir "innoextract"
$CacheDir = Join-Path $ToolsDir "cache"
$ClientDir = Join-Path $RepoRoot "client"

$SteamCmdUrls = @(
    "https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip",
    "https://client-update.steamstatic.com/installer/steamcmd.zip"
)
$InnoExtractUrl = "https://github.com/dscharrer/innoextract/releases/download/1.9/innoextract-1.9-windows.zip"
$InnoExtractExpectedSha256 = "6989342C9B026A00A72A38F23B62A8E6A22CC5DE69805CF47D68AC2FEC993065"

# Commit exacto del tag v1.3.0 en radiusr16/view_demo_helper para evitar desfase con la traduccion
$VdhSetupUrl = "https://raw.githubusercontent.com/radiusr16/view_demo_helper/6fb8bb003933c65cb9f0c3625cedeff6fb797d3a/vdh_setup.exe"
$VdhExpectedSha256 = "1DC17C03DDC39196422F5405D0D48FFDAB68F78DBACC8AC1E50B6F022BAB38FA"

function Write-Banner {
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  CS 1.6 DEMO INSPECTOR - Instalador Aislado (Steam Legacy + VDH)" -ForegroundColor Cyan
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Carpeta aislada de destino:" -ForegroundColor White
    Write-Host "  $ClientDir" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  [SEGURIDAD] Tu instalacion principal de Steam CS 1.6 NO sera" -ForegroundColor Green
    Write-Host "              modificada en ningun momento." -ForegroundColor Green
    Write-Host ""
}

function Test-NonAsciiPath {
    param([string]$PathToCheck)
    return ($PathToCheck -match '[^\x00-\x7F]')
}

function Invoke-SafeDownload {
    param(
        [string[]]$Urls,
        [string]$OutFile,
        [string]$Label
    )
    $prevProgress = $ProgressPreference
    $ProgressPreference = "SilentlyContinue"
    try {
        foreach ($url in $Urls) {
            try {
                Write-Host "  Descargando $Label..." -ForegroundColor Gray
                Write-Host "  URL: $url" -ForegroundColor DarkGray
                Invoke-WebRequest -Uri $url -OutFile $OutFile -UseBasicParsing
                if ((Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 0)) {
                    return $true
                }
            } catch {
                Write-Host "  [AVISO] Fallo la descarga desde $url : $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        return $false
    } finally {
        $ProgressPreference = $prevProgress
    }
}

Write-Banner

if (Test-NonAsciiPath -PathToCheck $RepoRoot) {
    Write-Host "[AVISO] La ruta actual contiene caracteres con acentos o eñes:" -ForegroundColor Yellow
    Write-Host "        $RepoRoot" -ForegroundColor Yellow
    Write-Host "        SteamCMD y CS 1.6 pueden dar errores con tildes en la ruta." -ForegroundColor Yellow
    Write-Host "        Si tenés problemas, mové esta carpeta a algo como C:\cs16-demo-inspector" -ForegroundColor Yellow
    Write-Host ""
}

foreach ($dir in @($ToolsDir, $SteamCmdDir, $InnoDir, $CacheDir, $ClientDir)) {
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
}

# ==============================================================================
# PASO 1 y 2: SteamCMD + Descarga de CS 1.6 (rama steam_legacy)
# ==============================================================================
$HlExe = Join-Path $ClientDir "hl.exe"
$RunSteamCmd = -not $SkipSteamCmd

if ($RunSteamCmd -and (Test-Path $HlExe)) {
    Write-Host "[INFO] Ya existe un cliente de CS 1.6 descargado en 'client\'." -ForegroundColor Cyan
    $ans = Read-Host "¿Querés volver a verificar/descargar con SteamCMD? (s/N)"
    if ($ans -notin @("s", "S", "si", "SI", "Sí", "sí")) {
        $RunSteamCmd = $false
        Write-Host "  Omitiendo descarga de SteamCMD..." -ForegroundColor Gray
        Write-Host ""
    }
}

if ($RunSteamCmd) {
    Write-Host "[1/5] Preparando SteamCMD (herramienta oficial de Valve)..." -ForegroundColor Cyan
    $SteamCmdExe = Join-Path $SteamCmdDir "steamcmd.exe"
    if (-not (Test-Path $SteamCmdExe)) {
        $SteamCmdZip = Join-Path $CacheDir "steamcmd.zip"
        if (-not (Invoke-SafeDownload -Urls $SteamCmdUrls -OutFile $SteamCmdZip -Label "SteamCMD")) {
            Write-Host "[ERROR] No se pudo descargar SteamCMD. Verificá tu conexión a internet." -ForegroundColor Red
            exit 1
        }
        Expand-Archive -Path $SteamCmdZip -DestinationPath $SteamCmdDir -Force
        if (-not (Test-Path $SteamCmdExe)) {
            Write-Host "[ERROR] steamcmd.exe no se encontró tras descomprimir." -ForegroundColor Red
            exit 1
        }
        Write-Host "  Inicializando actualización inicial de SteamCMD..." -ForegroundColor Gray
        & $SteamCmdExe "+quit" | Out-Null
        Write-Host "  [OK] SteamCMD listo en $SteamCmdDir" -ForegroundColor Green
    } else {
        Write-Host "  [OK] SteamCMD ya está instalado en $SteamCmdDir" -ForegroundColor Green
    }

    Write-Host ""
    Write-Host "[2/5] Descargando Counter-Strike 1.6 limpio (rama steam_legacy)..." -ForegroundColor Cyan
    Write-Host "  IMPORTANTE:" -ForegroundColor Yellow
    Write-Host "  - Necesitás una cuenta de Steam que tenga Counter-Strike 1.6 comprado." -ForegroundColor White
    Write-Host "  - Tu contraseña y código Steam Guard se escriben DIRECTAMENTE en SteamCMD" -ForegroundColor White
    Write-Host "    (este script nunca lee ni guarda tu contraseña)." -ForegroundColor White
    Write-Host "  - Al iniciar sesión en SteamCMD, tu Steam de escritorio puede desconectarse" -ForegroundColor White
    Write-Host "    momentáneamente; al terminar volvés a conectar Steam y listo." -ForegroundColor White
    Write-Host ""

    while ([string]::IsNullOrWhiteSpace($SteamUser)) {
        $SteamUser = (Read-Host "  Ingresá tu nombre de usuario de Steam (login, NO el nick)").Trim()
    }

    Write-Host ""
    Write-Host "  Ejecutando SteamCMD para AppID 10 (-beta steam_legacy)..." -ForegroundColor Cyan
    Write-Host "  (La descarga pesa ~300 MB y puede tardar unos minutos)" -ForegroundColor Gray
    Write-Host ""

    & $SteamCmdExe "+force_install_dir" $ClientDir "+login" $SteamUser "+app_update" "10" "-beta" "steam_legacy" "validate" "+quit"
    $steamExit = $LASTEXITCODE

    Write-Host ""
    if (-not (Test-Path $HlExe) -or -not (Test-Path (Join-Path $ClientDir "cstrike"))) {
        Write-Host "[ERROR] SteamCMD terminó (código $steamExit) pero no se encontraron 'hl.exe' o 'cstrike\'." -ForegroundColor Red
        Write-Host "        Causas comunes:" -ForegroundColor Yellow
        Write-Host "        1) Contraseña o código Steam Guard incorrecto/vencido." -ForegroundColor Yellow
        Write-Host "        2) La cuenta ingresada no tiene Counter-Strike 1.6 en la biblioteca." -ForegroundColor Yellow
        Write-Host "        3) SteamCMD se actualizó por primera vez y cerró: volvé a ejecutar '1-Instalar.bat'." -ForegroundColor Yellow
        exit 1
    }
    Write-Host "  [OK] Counter-Strike 1.6 (steam_legacy) descargado en carpeta aislada." -ForegroundColor Green
}

# Crear steam_appid.txt para aislar ejecución del Steam principal
$AppIdFile = Join-Path $ClientDir "steam_appid.txt"
[System.IO.File]::WriteAllText($AppIdFile, "10", [System.Text.Encoding]::ASCII)
Write-Host "  [OK] Creado client\steam_appid.txt (AppID 10 - ejecución aislada)." -ForegroundColor Green

# ==============================================================================
# PASO 3: Descargar innoextract + View Demo Helper oficial
# ==============================================================================
Write-Host ""
Write-Host "[3/5] Descargando innoextract y View Demo Helper (radiusr16/view_demo_helper)..." -ForegroundColor Cyan

$InnoExe = Join-Path $InnoDir "innoextract.exe"
if (-not (Test-Path $InnoExe)) {
    $InnoZip = Join-Path $CacheDir "innoextract-1.9-windows.zip"
    if (-not (Invoke-SafeDownload -Urls @($InnoExtractUrl) -OutFile $InnoZip -Label "innoextract 1.9")) {
        Write-Host "[ERROR] No se pudo descargar innoextract." -ForegroundColor Red
        exit 1
    }
    $actualInnoHash = (Get-FileHash -Path $InnoZip -Algorithm SHA256).Hash.ToUpperInvariant()
    if ($actualInnoHash -ne $InnoExtractExpectedSha256) {
        Write-Host "[ERROR] El hash SHA-256 de innoextract no coincide." -ForegroundColor Red
        Write-Host "        Esperado: $InnoExtractExpectedSha256" -ForegroundColor Yellow
        Write-Host "        Obtenido: $actualInnoHash" -ForegroundColor Yellow
        exit 1
    }
    Expand-Archive -Path $InnoZip -DestinationPath $InnoDir -Force
    Write-Host "  [OK] innoextract 1.9 verificado (SHA-256) y descomprimido." -ForegroundColor Green
} else {
    Write-Host "  [OK] innoextract ya disponible." -ForegroundColor Green
}

$VdhSetupFile = Join-Path $CacheDir "vdh_setup.exe"
if (-not (Invoke-SafeDownload -Urls @($VdhSetupUrl) -OutFile $VdhSetupFile -Label "View Demo Helper (vdh_setup.exe)")) {
    Write-Host "[ERROR] No se pudo descargar vdh_setup.exe desde GitHub." -ForegroundColor Red
    exit 1
}

$actualVdhHash = (Get-FileHash -Path $VdhSetupFile -Algorithm SHA256).Hash.ToUpperInvariant()
if ($actualVdhHash -eq $VdhExpectedSha256) {
    Write-Host "  [OK] vdh_setup.exe verificado (SHA-256 coincide con v1.3.0)." -ForegroundColor Green
} else {
    Write-Host "  [AVISO] El hash de vdh_setup.exe cambió respecto a v1.3.0 (puede haber salido una nueva versión)." -ForegroundColor Yellow
    Write-Host "          Obtenido: $actualVdhHash" -ForegroundColor DarkYellow
    $cont = Read-Host "  ¿Querés continuar con la extracción de este archivo? (S/n)"
    if ($cont -in @("n", "N", "no", "NO")) {
        Write-Host "  Instalación cancelada por el usuario." -ForegroundColor Yellow
        exit 1
    }
}

# ==============================================================================
# PASO 4: Extraer View Demo Helper SIN ejecutar el instalador .exe
# ==============================================================================
Write-Host ""
Write-Host "[4/5] Extrayendo View Demo Helper en carpeta aislada (sin tocar registro ni Steam)..." -ForegroundColor Cyan

$TempVdhExtract = Join-Path $CacheDir "vdh_extracted"
if (Test-Path $TempVdhExtract) {
    Remove-Item -Path $TempVdhExtract -Recurse -Force
}
New-Item -ItemType Directory -Path $TempVdhExtract -Force | Out-Null

& $InnoExe --silent --output-dir $TempVdhExtract $VdhSetupFile
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] innoextract falló al descomprimir vdh_setup.exe (código $LASTEXITCODE)." -ForegroundColor Red
    exit 1
}

$ExtractedAppDir = Join-Path $TempVdhExtract "app"
if (-not (Test-Path (Join-Path $ExtractedAppDir "vdh_loader.asi"))) {
    Write-Host "[ERROR] No se encontró 'vdh_loader.asi' dentro de vdh_setup.exe." -ForegroundColor Red
    exit 1
}

# Guardar vc_redist.x86.exe en cache aparte y NO copiarlo dentro de client\
$VcRedistSrc = Join-Path $ExtractedAppDir "vc_redist.x86.exe"
$VcRedistCache = Join-Path $CacheDir "vc_redist.x86.exe"
if (Test-Path $VcRedistSrc) {
    Move-Item -Path $VcRedistSrc -Destination $VcRedistCache -Force
}

# Copiar los archivos de View Demo Helper al cliente aislado
Copy-Item -Path (Join-Path $ExtractedAppDir "*") -Destination $ClientDir -Recurse -Force
Remove-Item -Path $TempVdhExtract -Recurse -Force

Write-Host "  [OK] Archivos de View Demo Helper instalados exclusivamente en 'client\':" -ForegroundColor Green
Write-Host "       - client\vdh_loader.asi" -ForegroundColor Gray
Write-Host "       - client\cstrike\plugmod\view_demo_helper\view_demo_helper.dll" -ForegroundColor Gray
Write-Host "       - client\cstrike\sound\vdh_null.mp3" -ForegroundColor Gray

# Verificar Visual C++ 2015-2022 Redistributable (x86) necesario para view_demo_helper.dll
$SysWow64 = Join-Path $env:WINDIR "SysWOW64"
$Sys32 = Join-Path $env:WINDIR "System32"
$HasVcDll = (Test-Path (Join-Path $SysWow64 "vcruntime140.dll")) -or
            ((Test-Path (Join-Path $Sys32 "vcruntime140.dll")) -and (-not [Environment]::Is64BitOperatingSystem))
$HasVcReg = $false
foreach ($vcReg in @(
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\VisualStudio\14.0\VC\Runtimes\x86",
    "HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x86"
)) {
    if (Test-Path $vcReg) {
        $vcProps = Get-ItemProperty -Path $vcReg -ErrorAction SilentlyContinue
        if ($vcProps -and ($vcProps.Installed -eq 1) -and ($vcProps.Major -ge 14) -and ($vcProps.Minor -ge 20)) {
            $HasVcReg = $true
            break
        }
    }
}
$HasVcRuntime = $HasVcDll -and $HasVcReg

if (-not $HasVcRuntime -and (Test-Path $VcRedistCache)) {
    Write-Host ""
    Write-Host "  [AVISO] No se detectó Visual C++ Redistributable (x86) en Windows." -ForegroundColor Yellow
    Write-Host "          View Demo Helper lo necesita para cargar view_demo_helper.dll." -ForegroundColor Yellow
    $installVc = Read-Host "  ¿Querés instalar vc_redist.x86.exe ahora? (S/n)"
    if ($installVc -notin @("n", "N", "no", "NO")) {
        Write-Host "  Instalando Visual C++ Redistributable (x86)..." -ForegroundColor Cyan
        Start-Process -FilePath $VcRedistCache -ArgumentList "/install", "/passive", "/norestart" -Wait
        Write-Host "  [OK] Visual C++ Redistributable (x86) instalado." -ForegroundColor Green
    }
}

# ==============================================================================
# PASO 5: Aplicar configuración en español
# ==============================================================================
Write-Host ""
Write-Host "[5/5] Aplicando configuración en español para admins..." -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "apply-config.ps1")

Write-Host ""
Write-Host "==================================================================" -ForegroundColor Green
Write-Host "  ¡INSTALACIÓN COMPLETA!" -ForegroundColor Green
Write-Host "==================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "  Cómo revisar una demo:" -ForegroundColor White
Write-Host "   1) Abrí Steam en tu PC (asegurate de estar conectado)." -ForegroundColor White
Write-Host "   2) (Recomendado) Arrastrá una .dem sobre '2-EscanearDemo.bat' para" -ForegroundColor Yellow
Write-Host "      escanearla primero con UnrealDemoScanner y abrirla con marcas .cdb." -ForegroundColor White
Write-Host "      O arrastrala directo sobre '2-VerDemo.bat' para ir directo al juego." -ForegroundColor White
Write-Host "   3) Dentro de la demo, tocá F1 para ver la ayuda o escribí" -ForegroundColor White
Write-Host "      'ayuda_vdh' en consola para ver el machete en español." -ForegroundColor White
Write-Host ""
Write-Host "  RECORDATORIO DE SEGURIDAD (VAC / ANTICHEAT):" -ForegroundColor Red
Write-Host "   - El visor SIEMPRE arranca con -insecure y -nomaster." -ForegroundColor White
Write-Host "   - NUNCA te conectes a servidores desde este cliente." -ForegroundColor White
Write-Host "   - Cerrá WarGods / anticheats externos antes de revisar demos." -ForegroundColor White
Write-Host ""
