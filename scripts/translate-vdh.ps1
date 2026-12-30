#Requires -Version 5.1
<#
.SYNOPSIS
    Traduce al español la interfaz de View Demo Helper v1.3.0
    (panel Ctrl+Tab, ventana de ayuda F1, banner inicial y mensajes de comment)
    de forma segura y 100% reversible.

.DESCRIPTION
    - Verifica el hash SHA-256 exacto de view_demo_helper.dll v1.3.0 antes de tocar nada.
    - Guarda una copia intacta en view_demo_helper.dll.orig.
    - Parchea en el lugar solo textos (siempre de menor o igual largo en bytes) y
      los 13 bytes de longitud inmediata (push imm8) verificados en el binario.
    - Verifica el hash SHA-256 resultante antes de reemplazar la DLL.
    - Usá -Restore para volver a la DLL original en ruso cuando quieras.
#>

[CmdletBinding()]
param(
    [switch]$Restore,
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$VdhDir = Join-Path $RepoRoot "client\cstrike\plugmod\view_demo_helper"
$DllPath = Join-Path $VdhDir "view_demo_helper.dll"
$OrigBackupPath = Join-Path $VdhDir "view_demo_helper.dll.orig"

$OriginalSha256 = "5C9C13146F01165899E5FBA8552DFCAFDEE334B015FFADB7117E3FC8672E0299"
$PatchedSha256  = "E897E08E3568CDEFB9CC67F6917452634A6D95443524233FD7DBA37E90C0E412"

function Get-Sha256Upper {
    param([string]$Path)
    return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}

if ($Restore) {
    if (-not (Test-Path $OrigBackupPath)) {
        Write-Host "[AVISO] No existe copia de respaldo en: $OrigBackupPath" -ForegroundColor Yellow
        exit 0
    }
    Copy-Item -Path $OrigBackupPath -Destination $DllPath -Force
    Write-Host "[OK] view_demo_helper.dll restaurada a su versión original." -ForegroundColor Green
    exit 0
}

if (-not (Test-Path $DllPath)) {
    if (-not $Quiet) {
        Write-Host "[AVISO] No se encontró $DllPath; omitiendo traducción de interfaz." -ForegroundColor Yellow
    }
    exit 0
}

$currentHash = Get-Sha256Upper -Path $DllPath
if ($currentHash -eq $PatchedSha256) {
    if (-not $Quiet) {
        Write-Host "[OK] Interfaz de View Demo Helper ya está traducida al español." -ForegroundColor Green
    }
    exit 0
}

if ($currentHash -ne $OriginalSha256) {
    if (-not $Quiet) {
        Write-Host "[AVISO] view_demo_helper.dll no coincide con v1.3.0 conocido; se omite traducción por seguridad." -ForegroundColor Yellow
    }
    exit 0
}

# Guardar copia intacta original antes de parchear
if (-not (Test-Path $OrigBackupPath)) {
    Copy-Item -Path $DllPath -Destination $OrigBackupPath -Force
}

# Tabla verificada: @(OffsetStr, LargoBytesOriginal, TextoNuevoASCII, OffsetPushImm8_o_-1)
$Patches = @(
    # --- Panel principal de informacion (Ctrl+Tab / Shift+0) ---
    @(0x06cf70, 42, 'View Demo Helper 1.3.0 (F1 = Ayuda)', 0x1b976),
    @(0x06cf9c, 10, 'Resolucion', -1),
    @(0x06cfb8, 19, '{:g} (actual {:g})', 0x1dc7c),
    @(0x06cff4, 15, '{} (base {})', 0x1dda0),
    @(0x06d038,  6, 'Modos:', -1),
    @(0x06d040, 10, '1. ESP Box', -1),
    @(0x06d04c, 12, '2. Sound ESP', -1),
    @(0x06d05c, 11, '3. NoRecoil', -1),
    @(0x06d068, 17, '4. Graficos ({}x)', 0x1de67),
    @(0x06cf58, 17, '5. Punto impacto', 0x1b814),
    @(0x06d07c, 17, '6. Sin flash', -1),
    @(0x06cf44, 18, '7. Mini panel info', 0x1b7d0),
    @(0x06d090, 11, '8. Sin humo', -1),
    @(0x06d09c, 11, '9. Trazo+', -1),
    @(0x06d0a8, 10, '9. Trazo', -1),
    @(0x06d0b4,  9, 'Alertas:', -1),

    # --- Ventana de ayuda (F1) ---
    @(0x06d100, 71, 'F2 - reiniciar detector y graficos', 0x1c85b),
    @(0x06d148, 54, '1 - retroceder 10 segundos', 0x1c8b7),
    @(0x06d180, 55, '2 - retroceder 1 segundo', 0x1c906),
    @(0x06d1b8, 57, '3 - avanzar 1 segundo', 0x1c955),
    @(0x06d1f4, 56, '4 - avanzar 10 segundos', 0x1c9a4),
    @(0x06d230, 39, 'W - subir velocidad', 0x1c9f3),
    @(0x06d258, 39, 'S - bajar velocidad', 0x1ca42),
    @(0x06d280, 52, 'A - cuadro a cuadro atras', -1),
    @(0x06d2b8, 54, 'D - cuadro a cuadro adelante', -1),
    @(0x06d2f0, 82, 'ESPACIO - pausar / reanudar reproduccion', -1),
    @(0x06d348, 78, 'SHIFT + ESPACIO - cambiar vista en demos HLTV', -1),
    @(0x06d398, 79, 'TAB - mostrar tabla de puntajes', -1),
    @(0x06d3e8, 75, 'CTRL/SHIFT + TAB - mostrar/ocultar panel principal', -1),
    @(0x06d438, 75, 'RUEDA ABAJO - alejar camara', -1),
    @(0x06d488, 79, 'RUEDA ARRIBA - acercar camara', -1),
    @(0x06d4d8, 71, 'MOUSE3 (clic rueda) - restablecer camara', -1),
    @(0x06d520, 78, 'Flecha izq. - reducir escala de graficos', -1),
    @(0x06d570, 80, 'Flecha der. - aumentar escala de graficos', -1),
    @(0x06d5c4, 61, 'Flecha arriba - acercar camara', -1),
    @(0x06d604, 55, 'Flecha abajo - alejar camara', -1),
    @(0x06d640, 71, 'Teclado numerico (NumPad)', -1),
    @(0x06d688, 57, 'o numeros manteniendo SHIFT:', -1),
    @(0x06d6c4, 58, '0 - panel de informacion principal', -1),
    @(0x06d700, 34, '1 - mostrar ESP Box', -1),
    @(0x06d724, 36, '2 - mostrar Sound ESP', -1),
    @(0x06d74c, 34, '3 - modo sin retroceso', -1),
    @(0x06d770, 75, '4 - graficos de movimiento de mira', -1),
    @(0x06d7bc, 56, '5 - mostrar punto de impacto', -1),
    @(0x06d7f8, 60, '6 - desactivar flashbangs', -1),
    @(0x06d838, 70, '7 - mini-panel de informacion', -1),
    @(0x06d880, 29, '8 - desactivar humo (smoke)', -1),
    @(0x06d8a0, 79, '9 - trayectoria de mira (x2 = disparos)', -1),
    @(0x06d8f0, 69, 'comment - comando de consola para crear', -1),
    @(0x06d938, 82, ' marcas con el tiempo actual, velocidad', -1),
    @(0x06d990, 81, ' de reproduccion y una nota de texto', -1),
    @(0x06d9e4, 62, 'comment help - muestra ayuda del comando', -1),

    # --- Mensajes de consola (comment + banner inicial) ---
    @(0x06a330,  65, "Solo funciona mientras ves una demo`n", -1),
    @(0x06a380, 295, "[Error] comment add <num> `"texto`" - agrega texto a una marca (sin num busca por tiempo actual)`n", -1),
    @(0x06a4b0, 126, "[Error] comment rem <num> - borra la marca indicada por numero`n", -1),
    @(0x06a5e0,  65, "Solo funciona con HLAE cargado`n", -1),
    @(0x06a628,  87, "Espera el mensaje 'Demo file completely loaded.' en consola`n", -1),
    @(0x06df88,  57, "Falta el texto del comentario`n", -1),
    @(0x06e000,  49, "No se pudo crear el archivo '%s'`n", -1),
    @(0x06e038,  73, "Comentarios guardados en:`n'%s'`n", -1),
    @(0x06e098,  79, "Comentarios cargados desde:`n'%s'`n", -1),
    @(0x06e0f8, 101, "Limite alcanzado. Maximo de comentarios: %d`n", -1),
    @(0x06e160,  92, "Numero de comentario fuera de rango`n", -1),
    @(0x06e1c0,  47, "La lista de comentarios esta vacia`n", -1),
    @(0x06e1f0, 112, "comment     - sin argumentos muestra la lista de comentarios`n", -1),
    @(0x06e268,  70, "comment lst - muestra la lista de comentarios`n`n", -1),
    @(0x06e2b0, 290, "comment new `"texto`" - crea una marca con el tiempo y velocidad actuales (si ya existe en ese instante, se sobrescribe)`n`n", -1),
    @(0x06e3d8, 281, "comment add <num> `"texto`" - agrega texto a una marca existente (si omitis el numero, busca en el tiempo actual)`n`n", -1),
    @(0x06e4f8, 112, "comment rem <num> - borra el comentario por su numero`n`n", -1),
    @(0x06e570, 408, "comment goto <num> - salta al tiempo del comentario indicado y lo muestra en consola (sin numero salta al siguiente)`n`n", -1),
    @(0x06e710,  85, "comment print - exporta todos los comentarios a un archivo .txt`n", -1),
    @(0x06f128,  58, "View Demo Helper v%s (ES)`nAutor: Radius`nContacto:`n", -1),
    @(0x06f1a8,  94, "Presiona F1 para abrir la ventana de ayuda tras iniciar la demo`n`n", -1),
    @(0x06f208,  91, "Creditos:`n- Garey (info de TriggerBot y '%s')`n", -1),
    @(0x06f268,  93, "- park3r (demos y pruebas previas al lanzamiento)`n", -1),
    @(0x06f2c8,  81, "- Dev-MS Team (API de plugmod para GSClient)`n", -1),
    @(0x06f320,  89, "- karaulov (sugerencias de usabilidad)`n`n", -1),
    @(0x06f380, 150, "Atencion: NO usar junto con anticheats externos (GameGuard, WarGods, MyAC, UCP, etc.)`n", -1)
)

$bytes = [System.IO.File]::ReadAllBytes($DllPath)
$ascii = [System.Text.Encoding]::ASCII

foreach ($entry in $Patches) {
    $off    = [int]$entry[0]
    $oldLen = [int]$entry[1]
    $newStr = [string]$entry[2]
    $immOff = [int]$entry[3]

    $newBytes = $ascii.GetBytes($newStr)
    if ($newBytes.Length -gt $oldLen) {
        throw "Texto demasiado largo en offset 0x$($off.ToString('X')): $($newBytes.Length) > $oldLen"
    }
    if ($bytes[$off + $oldLen] -ne 0) {
        throw "Terminador nulo faltante en offset 0x$($off.ToString('X'))"
    }

    for ($i = 0; $i -lt $oldLen; $i++) {
        if ($i -lt $newBytes.Length) {
            $bytes[$off + $i] = $newBytes[$i]
        } else {
            $bytes[$off + $i] = 0
        }
    }

    if ($immOff -ge 0) {
        if (($bytes[$immOff - 1] -ne 0x6A) -or ($bytes[$immOff] -ne $oldLen) -or ($bytes[$immOff + 1] -ne 0x68)) {
            throw "Instruccion push imm8 inesperada en offset 0x$($immOff.ToString('X'))"
        }
        if ($newBytes.Length -gt 127) {
            throw "Largo excede imm8 en offset 0x$($immOff.ToString('X'))"
        }
        $bytes[$immOff] = [byte]$newBytes.Length
    }
}

$tmpPath = "$DllPath.es.tmp"
[System.IO.File]::WriteAllBytes($tmpPath, $bytes)
$newHash = Get-Sha256Upper -Path $tmpPath

if ($newHash -ne $PatchedSha256) {
    Remove-Item -Path $tmpPath -Force -ErrorAction SilentlyContinue
    throw "Verificacion de hash fallida tras parchear (obtenido: $newHash, esperado: $PatchedSha256). DLL original intacta."
}

Move-Item -Path $tmpPath -Destination $DllPath -Force

if (-not $Quiet) {
    Write-Host "[OK] Interfaz de View Demo Helper traducida al español (backup en view_demo_helper.dll.orig)." -ForegroundColor Green
}
