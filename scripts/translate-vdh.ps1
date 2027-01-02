#Requires -Version 5.1
<#
.SYNOPSIS
    Traduce al español el 100% de View Demo Helper v1.3.0
    (panel Ctrl+Tab, ventana de ayuda F1, mensajes de consola y carteles de Windows
    tanto de view_demo_helper.dll como de vdh_loader.asi) y corrige el bug upstream
    de CommentManager::Init en v1.3.0 de forma segura y reversible.

.DESCRIPTION
    - Verifica el hash SHA-256 exacto de los binarios originales de v1.3.0.
    - Guarda copias intactas (*.orig) y permite re-parchear desde ellas al actualizar.
    - Parchea en el lugar textos (siempre <= largo original en bytes), los 13 bytes
      de longitud inmediata (push imm8) y un parche de 10 bytes en CommentManager::Init
      que corrige un bug de VDH v1.3.0 donde GetFileName() devolvía un nombre vacío o
      desfasado (haciendo que 'comment new' y 'comment print' crearan archivos como '9'
      o fallaran al guardar .cdb/.txt junto a la demo).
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
$DllPatchedSha256 = "B000C67E405A9E7C7CEE34B5251C78D597559AF575369DE79CBF645B95F792FA"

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
        [hashtable[]]$Patches,
        [hashtable[]]$CodePatches = @(),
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
            Write-Host "[AVISO] No se encontró $TargetPath; se omite parche de $Label." -ForegroundColor Yellow
        }
        return
    }

    $currentHash = Get-Sha256Upper -Path $TargetPath
    if ($currentHash -eq $ExpectedPatchedSha256) {
        if (-not $Quiet) {
            Write-Host "[OK] $Label ya está parcheado y traducido al español." -ForegroundColor Green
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
            Write-Host "[AVISO] $Label no coincide con v1.3.0 conocido; se omite parche por seguridad." -ForegroundColor Yellow
        }
        return
    }

    $bytes = [System.IO.File]::ReadAllBytes($sourcePath)
    $ascii = [System.Text.Encoding]::ASCII

    foreach ($entry in $Patches) {
        $off    = [int]$entry.Off
        $oldLen = [int]$entry.Len
        $newStr = [string]$entry.Text
        $immOff = [int]$entry.Imm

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

    foreach ($code in $CodePatches) {
        $off = [int]$code.Off
        [byte[]]$expected = $code.Expected
        [byte[]]$replacement = $code.Replacement

        if ($expected.Length -ne $replacement.Length) {
            throw "${Label}: parche de codigo con largo inconsistente en offset 0x$($off.ToString('X'))"
        }
        for ($i = 0; $i -lt $expected.Length; $i++) {
            if ($bytes[$off + $i] -ne $expected[$i]) {
                throw "${Label}: bytes originales inesperados en offset 0x$(($off + $i).ToString('X'))"
            }
        }
        for ($i = 0; $i -lt $replacement.Length; $i++) {
            $bytes[$off + $i] = $replacement[$i]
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
        Write-Host "[OK] $Label parcheado y traducido al español (backup en $([System.IO.Path]::GetFileName($origBackup)))." -ForegroundColor Green
    }
}

# Tabla verificada para view_demo_helper.dll (83 textos: panel Ctrl+Tab, F1, consola y carteles Windows)
[hashtable[]]$DllPatches = @(
    # --- Panel principal de informacion (Ctrl+Tab / Shift+0) ---
    @{ Off = 0x06cf70; Len = 42; Text = 'View Demo Helper 1.3.0 (F1 = Ayuda)'; Imm = 0x1b976 },
    @{ Off = 0x06cf9c; Len = 10; Text = 'Resolucion'; Imm = -1 },
    @{ Off = 0x06cfb8; Len = 19; Text = '{:g} (actual {:g})'; Imm = 0x1dc7c },
    @{ Off = 0x06cff4; Len = 15; Text = '{} (base {})'; Imm = 0x1dda0 },
    @{ Off = 0x06d038; Len =  6; Text = 'Modos:'; Imm = -1 },
    @{ Off = 0x06d040; Len = 10; Text = '1. ESP Box'; Imm = -1 },
    @{ Off = 0x06d04c; Len = 12; Text = '2. Sound ESP'; Imm = -1 },
    @{ Off = 0x06d05c; Len = 11; Text = '3. NoRecoil'; Imm = -1 },
    @{ Off = 0x06d068; Len = 17; Text = '4. Graficos ({}x)'; Imm = 0x1de67 },
    @{ Off = 0x06cf58; Len = 17; Text = '5. Punto impacto'; Imm = 0x1b814 },
    @{ Off = 0x06d07c; Len = 17; Text = '6. Sin flash'; Imm = -1 },
    @{ Off = 0x06cf44; Len = 18; Text = '7. Mini panel info'; Imm = 0x1b7d0 },
    @{ Off = 0x06d090; Len = 11; Text = '8. Sin humo'; Imm = -1 },
    @{ Off = 0x06d09c; Len = 11; Text = '9. Trazo+'; Imm = -1 },
    @{ Off = 0x06d0a8; Len = 10; Text = '9. Trazo'; Imm = -1 },
    @{ Off = 0x06d0b4; Len =  9; Text = 'Alertas:'; Imm = -1 },

    # --- Ventana de ayuda (F1) ---
    @{ Off = 0x06d100; Len = 71; Text = 'F2 - reiniciar detector y graficos'; Imm = 0x1c85b },
    @{ Off = 0x06d148; Len = 54; Text = '1 - retroceder 10 segundos'; Imm = 0x1c8b7 },
    @{ Off = 0x06d180; Len = 55; Text = '2 - retroceder 1 segundo'; Imm = 0x1c906 },
    @{ Off = 0x06d1b8; Len = 57; Text = '3 - avanzar 1 segundo'; Imm = 0x1c955 },
    @{ Off = 0x06d1f4; Len = 56; Text = '4 - avanzar 10 segundos'; Imm = 0x1c9a4 },
    @{ Off = 0x06d230; Len = 39; Text = 'W - subir velocidad'; Imm = 0x1c9f3 },
    @{ Off = 0x06d258; Len = 39; Text = 'S - bajar velocidad'; Imm = 0x1ca42 },
    @{ Off = 0x06d280; Len = 52; Text = 'A - cuadro a cuadro atras'; Imm = -1 },
    @{ Off = 0x06d2b8; Len = 54; Text = 'D - cuadro a cuadro adelante'; Imm = -1 },
    @{ Off = 0x06d2f0; Len = 82; Text = 'ESPACIO - pausar / reanudar reproduccion'; Imm = -1 },
    @{ Off = 0x06d348; Len = 78; Text = 'SHIFT + ESPACIO - cambiar vista en demos HLTV'; Imm = -1 },
    @{ Off = 0x06d398; Len = 79; Text = 'TAB - mostrar tabla de puntajes'; Imm = -1 },
    @{ Off = 0x06d3e8; Len = 75; Text = 'CTRL/SHIFT + TAB - mostrar/ocultar panel principal'; Imm = -1 },
    @{ Off = 0x06d438; Len = 75; Text = 'RUEDA ABAJO - alejar camara'; Imm = -1 },
    @{ Off = 0x06d488; Len = 79; Text = 'RUEDA ARRIBA - acercar camara'; Imm = -1 },
    @{ Off = 0x06d4d8; Len = 71; Text = 'MOUSE3 (clic rueda) - restablecer camara'; Imm = -1 },
    @{ Off = 0x06d520; Len = 78; Text = 'Flecha izq. - reducir escala de graficos'; Imm = -1 },
    @{ Off = 0x06d570; Len = 80; Text = 'Flecha der. - aumentar escala de graficos'; Imm = -1 },
    @{ Off = 0x06d5c4; Len = 61; Text = 'Flecha arriba - acercar camara'; Imm = -1 },
    @{ Off = 0x06d604; Len = 55; Text = 'Flecha abajo - alejar camara'; Imm = -1 },
    @{ Off = 0x06d640; Len = 71; Text = 'Teclado numerico (NumPad)'; Imm = -1 },
    @{ Off = 0x06d688; Len = 57; Text = 'o numeros manteniendo SHIFT:'; Imm = -1 },
    @{ Off = 0x06d6c4; Len = 58; Text = '0 - panel de informacion principal'; Imm = -1 },
    @{ Off = 0x06d700; Len = 34; Text = '1 - mostrar ESP Box'; Imm = -1 },
    @{ Off = 0x06d724; Len = 36; Text = '2 - mostrar Sound ESP'; Imm = -1 },
    @{ Off = 0x06d74c; Len = 34; Text = '3 - modo sin retroceso'; Imm = -1 },
    @{ Off = 0x06d770; Len = 75; Text = '4 - graficos de movimiento de mira'; Imm = -1 },
    @{ Off = 0x06d7bc; Len = 56; Text = '5 - mostrar punto de impacto'; Imm = -1 },
    @{ Off = 0x06d7f8; Len = 60; Text = '6 - desactivar flashbangs'; Imm = -1 },
    @{ Off = 0x06d838; Len = 70; Text = '7 - mini-panel de informacion'; Imm = -1 },
    @{ Off = 0x06d880; Len = 29; Text = '8 - desactivar humo (smoke)'; Imm = -1 },
    @{ Off = 0x06d8a0; Len = 79; Text = '9 - trayectoria de mira (x2 = disparos)'; Imm = -1 },
    @{ Off = 0x06d8f0; Len = 69; Text = 'comment - comando de consola para crear'; Imm = -1 },
    @{ Off = 0x06d938; Len = 82; Text = ' marcas con el tiempo actual, velocidad'; Imm = -1 },
    @{ Off = 0x06d990; Len = 81; Text = ' de reproduccion y una nota de texto'; Imm = -1 },
    @{ Off = 0x06d9e4; Len = 62; Text = 'comment help - muestra ayuda del comando'; Imm = -1 },

    # --- Mensajes de consola (comment + banner inicial) ---
    @{ Off = 0x06a330; Len =  65; Text = "Solo funciona mientras ves una demo`n"; Imm = -1 },
    @{ Off = 0x06a380; Len = 295; Text = "[Error] comment add <num> `"texto`" - agrega texto a una marca (sin num busca por tiempo actual)`n"; Imm = -1 },
    @{ Off = 0x06a4b0; Len = 126; Text = "[Error] comment rem <num> - borra la marca indicada por numero`n"; Imm = -1 },
    @{ Off = 0x06a5e0; Len =  65; Text = "Solo funciona con HLAE cargado`n"; Imm = -1 },
    @{ Off = 0x06a628; Len =  87; Text = "Espera el mensaje 'Demo file completely loaded.' en consola`n"; Imm = -1 },
    @{ Off = 0x06df88; Len =  57; Text = "Falta el texto del comentario`n"; Imm = -1 },
    @{ Off = 0x06e000; Len =  49; Text = "No se pudo crear el archivo '%s'`n"; Imm = -1 },
    @{ Off = 0x06e038; Len =  73; Text = "Comentarios guardados en:`n'%s'`n"; Imm = -1 },
    @{ Off = 0x06e098; Len =  79; Text = "Comentarios cargados desde:`n'%s'`n"; Imm = -1 },
    @{ Off = 0x06e0f8; Len = 101; Text = "Limite alcanzado. Maximo de comentarios: %d`n"; Imm = -1 },
    @{ Off = 0x06e160; Len =  92; Text = "Numero de comentario fuera de rango`n"; Imm = -1 },
    @{ Off = 0x06e1c0; Len =  47; Text = "La lista de comentarios esta vacia`n"; Imm = -1 },
    @{ Off = 0x06e1f0; Len = 112; Text = "comment     - sin argumentos muestra la lista de comentarios`n"; Imm = -1 },
    @{ Off = 0x06e268; Len =  70; Text = "comment lst - muestra la lista de comentarios`n`n"; Imm = -1 },
    @{ Off = 0x06e2b0; Len = 290; Text = "comment new `"texto`" - crea una marca con el tiempo y velocidad actuales (si ya existe en ese instante, se sobrescribe)`n`n"; Imm = -1 },
    @{ Off = 0x06e3d8; Len = 281; Text = "comment add <num> `"texto`" - agrega texto a una marca existente (si omitis el numero, busca en el tiempo actual)`n`n"; Imm = -1 },
    @{ Off = 0x06e4f8; Len = 112; Text = "comment rem <num> - borra el comentario por su numero`n`n"; Imm = -1 },
    @{ Off = 0x06e570; Len = 408; Text = "comment goto <num> - salta al tiempo del comentario indicado y lo muestra en consola (sin numero salta al siguiente)`n`n"; Imm = -1 },
    @{ Off = 0x06e710; Len =  85; Text = "comment print - exporta todos los comentarios a un archivo .txt`n"; Imm = -1 },
    @{ Off = 0x06f128; Len =  58; Text = "View Demo Helper v%s (ES)`nAutor: Radius`nContacto:`n"; Imm = -1 },
    @{ Off = 0x06f1a8; Len =  94; Text = "Presiona F1 para abrir la ventana de ayuda tras iniciar la demo`n`n"; Imm = -1 },
    @{ Off = 0x06f208; Len =  91; Text = "Creditos:`n- Garey (info de TriggerBot y '%s')`n"; Imm = -1 },
    @{ Off = 0x06f268; Len =  93; Text = "- park3r (demos y pruebas previas al lanzamiento)`n"; Imm = -1 },
    @{ Off = 0x06f2c8; Len =  81; Text = "- Dev-MS Team (API de plugmod para GSClient)`n"; Imm = -1 },
    @{ Off = 0x06f320; Len =  89; Text = "- karaulov (sugerencias de usabilidad)`n`n"; Imm = -1 },
    @{ Off = 0x06f380; Len = 150; Text = "Atencion: NO usar junto con anticheats externos (GameGuard, WarGods, MyAC, UCP, etc.)`n"; Imm = -1 },

    # --- Carteles de aviso/error de Windows (CP1251 -> ASCII) ---
    @{ Off = 0x06a304; Len =   9; Text = 'Atencion!'; Imm = -1 },
    @{ Off = 0x06a310; Len =  28; Text = 'Usa el comando viewdemo'; Imm = -1 },
    @{ Off = 0x06dc68; Len =  49; Text = "No se encontro 'vdh_updater.exe'`nCodigo error: %d"; Imm = -1 },
    @{ Off = 0x06dc9c; Len =  23; Text = 'Nueva version detectada'; Imm = -1 },
    @{ Off = 0x06dcb4; Len =  26; Text = 'Actualizar VDH ahora?'; Imm = -1 }
)

# Parches de codigo verificados para view_demo_helper.dll v1.3.0 (CommentManager::Init):
# 1) VA 0x10023754 (raw 0x022B54): En GoldSrc DemoPlayer::LoadGame(), m_Server->LoadDemo()
#    corre ANTES de copiar el nombre a m_DemoFileName. VDH v1.3.0 llamaba a GetFileName()
#    (+0x9c) que devolvia "" o la demo anterior. Leemos directo char* filename ([ebp+0xc])
#    del hook LoadDemo recorriendo la cadena ebp (sin tocar relocations).
# 2) VA 0x1002382E / 0x100238BE / 0x100238CE: VDH v1.3.0 concatenaba dir(full_path) + "\"
#    + strip_ext(demo_name), duplicando la ruta completa con Ctrl+V o subcarpetas
#    (ej. "C:\...\C:\...\demo.txt"). Aplicamos StripExt directo sobre full_path expandido
#    por COM_ExpandFilename y lo movemos a txt_path/cdb_path (funciona con 2-VerDemo.bat,
#    Ctrl+V y subcarpetas por igual, sin tocar relocations y manteniendo estado SEH limpio).
[hashtable[]]$DllCodePatches = @(
    @{
        Off         = 0x022B54
        Expected    = [byte[]]@(0x8B, 0x01, 0xFF, 0x90, 0x9C, 0x00, 0x00, 0x00, 0x8B, 0xD0)
        Replacement = [byte[]]@(0x8B, 0x45, 0x00, 0x8B, 0x00, 0x8B, 0x50, 0x0C, 0x90, 0x90)
    },
    @{
        Off         = 0x022C2E
        Expected    = [byte[]]@(0x8D, 0x45, 0xD8, 0x33, 0xD2, 0x8B, 0xC8, 0x50, 0xE8, 0x25, 0x24, 0x01, 0x00)
        Replacement = [byte[]]@(0x8D, 0x4D, 0xD8, 0xE8, 0x5A, 0x25, 0x01, 0x00, 0x8D, 0x75, 0xD8, 0xEB, 0x35)
    },
    @{
        Off         = 0x022CBE
        Expected    = [byte[]]@(0xC6, 0x45, 0xFC, 0x03)
        Replacement = [byte[]]@(0xC6, 0x45, 0xFC, 0x01)
    },
    @{
        Off         = 0x022CCE
        Expected    = [byte[]]@(0x8B, 0x45, 0xBC)
        Replacement = [byte[]]@(0xEB, 0x38, 0x90)
    }
)

# Tabla verificada para vdh_loader.asi (1 cartel de error de instalacion)
[hashtable[]]$AsiPatches = @(
    @{ Off = 0x0006f0; Len = 72; Text = "No se encontro 'view_demo_helper.dll'.`nRevisa la instalacion."; Imm = -1 }
)

Invoke-BinaryPatch -TargetPath $DllPath -ExpectedOrigSha256 $DllOrigSha256 -ExpectedPatchedSha256 $DllPatchedSha256 -Patches $DllPatches -CodePatches $DllCodePatches -Label "view_demo_helper.dll"
Invoke-BinaryPatch -TargetPath $AsiPath -ExpectedOrigSha256 $AsiOrigSha256 -ExpectedPatchedSha256 $AsiPatchedSha256 -Patches $AsiPatches -Label "vdh_loader.asi"
