#Requires -Version 5.1
<#
.SYNOPSIS
    Traduce al español el 100% de View Demo Helper v1.3.0
    (panel Ctrl+Tab, ventana de ayuda F1, mensajes de consola y carteles de Windows
    tanto de view_demo_helper.dll como de vdh_loader.asi) de forma segura y reversible.

.DESCRIPTION
    - Verifica el hash SHA-256 exacto de los binarios originales de v1.3.0.
    - Guarda copias intactas (*.orig) y permite re-parchear desde ellas al actualizar.
    - Parchea en el lugar solo textos (siempre <= largo original en bytes) y los
      13 bytes de longitud inmediata (push imm8) verificados en el binario.
    - Verifica el hash SHA-256 resultante antes de reemplazar cada binario.
    - Usá -Restore para restaurar ambos binarios originales cuando quieras.
#>

[CmdletBinding()]
param(
    [switch]$Restore,
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ClientDir = Join-Path $RepoRoot "client"
$VdhDir = Join-Path $ClientDir "cstrike\plugmod\view_demo_helper"

$DllPath = Join-Path $VdhDir "view_demo_helper.dll"
$AsiPath = Join-Path $ClientDir "vdh_loader.asi"

$DllOrigSha256    = "5C9C13146F01165899E5FBA8552DFCAFDEE334B015FFADB7117E3FC8672E0299"
$DllPatchedSha256 = "0FA0ADE701575FDEF48A8965E44E65A0E3FF1860A8C964DBD4218302A35D3C98"

$AsiOrigSha256    = "83BD173CE41261944DB9C3388E8870CF262A5B55CF31A8C233007A2349243AF3"
$AsiPatchedSha256 = "84DA59999D903C0B7A41E6B130C025416B4FC6F8B4A9FF62F693B995E0284F44"

function Get-Sha256Upper {
    param([string]$Path)
    return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}

function Invoke-BinaryPatch {
    param(
        [string]$TargetPath,
        [string]$ExpectedOrigSha256,
        [string]$ExpectedPatchedSha256,
        [object[]]$Patches,
        [string]$Label
    )

    $origBackup = "$TargetPath.orig"

    if ($Restore) {
        if (Test-Path $origBackup) {
            Copy-Item -Path $origBackup -Destination $TargetPath -Force
            Write-Host "[OK] $Label restaurado a su versión original." -ForegroundColor Green
        } else {
            Write-Host "[AVISO] No existe respaldo para $Label ($origBackup)." -ForegroundColor Yellow
        }
        return
    }

    if (-not (Test-Path $TargetPath)) {
        if (-not $Quiet) {
            Write-Host "[AVISO] No se encontró $TargetPath; se omite traducción de $Label." -ForegroundColor Yellow
        }
        return
    }

    $currentHash = Get-Sha256Upper -Path $TargetPath
    if ($currentHash -eq $ExpectedPatchedSha256) {
        if (-not $Quiet) {
            Write-Host "[OK] $Label ya está traducido al español." -ForegroundColor Green
        }
        return
    }

    # Determinar fuente limpia (el archivo actual si es original, o su .orig si ya había un parche previo)
    $sourcePath = ""
    if ($currentHash -eq $ExpectedOrigSha256) {
        if (-not (Test-Path $origBackup)) {
            Copy-Item -Path $TargetPath -Destination $origBackup -Force
        }
        $sourcePath = $TargetPath
    } elseif ((Test-Path $origBackup) -and ((Get-Sha256Upper -Path $origBackup) -eq $ExpectedOrigSha256)) {
        $sourcePath = $origBackup
    } else {
        if (-not $Quiet) {
            Write-Host "[AVISO] $Label no coincide con v1.3.0 conocido; se omite traducción por seguridad." -ForegroundColor Yellow
        }
        return
    }

    $bytes = [System.IO.File]::ReadAllBytes($sourcePath)
    $ascii = [System.Text.Encoding]::ASCII

    foreach ($entry in $Patches) {
        $off    = [int]$entry[0]
        $oldLen = [int]$entry[1]
        $newStr = [string]$entry[2]
        $immOff = [int]$entry[3]

        $newBytes = $ascii.GetBytes($newStr)
        if ($newBytes.Length -gt $oldLen) {
            throw "${Label}: texto demasiado largo en offset 0x$($off.ToString('X')): $($newBytes.Length) > $oldLen"
        }
        if ($bytes[$off + $oldLen] -ne 0) {
            throw "${Label}: terminador nulo faltante en offset 0x$($off.ToString('X'))"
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
                throw "${Label}: instruccion push imm8 inesperada en offset 0x$($immOff.ToString('X'))"
            }
            if ($newBytes.Length -gt 127) {
                throw "${Label}: largo excede imm8 en offset 0x$($immOff.ToString('X'))"
            }
            $bytes[$immOff] = [byte]$newBytes.Length
        }
    }

    $tmpPath = "$TargetPath.es.tmp"
    [System.IO.File]::WriteAllBytes($tmpPath, $bytes)
    $newHash = Get-Sha256Upper -Path $tmpPath

    if ($newHash -ne $ExpectedPatchedSha256) {
        Remove-Item -Path $tmpPath -Force -ErrorAction SilentlyContinue
        throw "${Label}: verificación de hash fallida tras parchear (obtenido: $newHash, esperado: $ExpectedPatchedSha256)."
    }

    Move-Item -Path $tmpPath -Destination $TargetPath -Force
    if (-not $Quiet) {
        Write-Host "[OK] $Label traducido al español (backup en $([System.IO.Path]::GetFileName($origBackup)))." -ForegroundColor Green
    }
}

# Tabla verificada para view_demo_helper.dll (83 textos: panel Ctrl+Tab, F1, consola y carteles Windows)
$DllPatches = @(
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
    @(0x06f380, 150, "Atencion: NO usar junto con anticheats externos (GameGuard, WarGods, MyAC, UCP, etc.)`n", -1),

    # --- Carteles de aviso/error de Windows (CP1251 -> ASCII) ---
    @(0x06a304,   9, 'Atencion!', -1),
    @(0x06a310,  28, 'Usa el comando viewdemo', -1),
    @(0x06dc68,  49, "No se encontro 'vdh_updater.exe'`nCodigo error: %d", -1),
    @(0x06dc9c,  23, 'Nueva version detectada', -1),
    @(0x06dcb4,  26, 'Actualizar VDH ahora?', -1)
)

# Tabla verificada para vdh_loader.asi (1 cartel de error de instalacion)
$AsiPatches = @(
    @(0x0006f0,  72, "No se encontro 'view_demo_helper.dll'.`nRevisa la instalacion.", -1)
)

Invoke-BinaryPatch -TargetPath $DllPath -ExpectedOrigSha256 $DllOrigSha256 -ExpectedPatchedSha256 $DllPatchedSha256 -Patches $DllPatches -Label "view_demo_helper.dll"
Invoke-BinaryPatch -TargetPath $AsiPath -ExpectedOrigSha256 $AsiOrigSha256 -ExpectedPatchedSha256 $AsiPatchedSha256 -Patches $AsiPatches -Label "vdh_loader.asi"
