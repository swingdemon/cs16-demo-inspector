# CS 1.6 Demo Inspector (Steam Legacy Aislado + View Demo Helper en Español)

Kit portable para admins de Counter-Strike 1.6 que permite **revisar demos (`.dem`) con [View Demo Helper v1.3.0](https://github.com/radiusr16/view_demo_helper) en una copia 100 % limpia y aislada de Steam (`steam_legacy`)**, sin tocar tu instalación principal de CS 1.6, sin alterar tu `config.cfg` ni tu configuración de video, y minimizando al máximo cualquier riesgo con **VAC** o **anticheats externos**.

> **Nota legal:** Este repositorio **no contiene archivos del juego de Valve** ni clientes piratas/No-Steam. El instalador usa **SteamCMD oficial de Valve** para descargar una copia limpia de la rama `steam_legacy` en una carpeta aparte usando la cuenta legítima de Steam de cada admin.

---

## Por qué es seguro frente a VAC y tu CS 1.6 principal

1. **Carpeta completamente aislada (`client\`):** Descarga CS 1.6 `steam_legacy` en `.\client\` y genera `steam_appid.txt` (`10`) para que `hl.exe` **nunca redirija** a `Steam\steamapps\common\Half-Life`.
2. **Sin ejecutar `vdh_setup.exe`:** Extrae los archivos de `view_demo_helper` mediante [`innoextract`](https://github.com/dscharrer/innoextract) (verificado por SHA-256) y copia los archivos solo dentro de `.\client\`. Cero entradas en el registro y cero riesgo de que un instalador detecte tu Steam principal.
3. **Siempre arranca con `-insecure -nomaster`:** VAC queda deshabilitado en el proceso del visor y el navegador de servidores maestro desactivado. Aunque alguien intentara entrar a un servidor protegido por VAC, el motor lo rechaza.
4. **Protección automática de tu configuración de video:** Antes de abrir el visor, respalda `HKCU\Software\Valve\Half-Life\Settings` y lo restaura automáticamente al cerrar el juego, para que no cambie ni la resolución ni el brillo de tu CS 1.6 principal.
5. **Alertas automáticas:** Bloquea el inicio si ya tenés otro `hl.exe` abierto y avisa en rojo si detecta procesos de anticheats activos (WarGods, Fastcup, MyAC, FACEIT, Vanguard, EAC).

---

## Requisitos

- **Windows 10 / 11**
- **Cuenta de Steam con Counter-Strike 1.6 comprado**
- **Cliente de Steam** instalado (debe estar abierto en segundo plano al usar `2-VerDemo.bat`)
- ~500 MB libres en disco

---

## Instalación rápida (una sola vez)

1. Cloná esta repo o descargala como ZIP (recomendado en una ruta corta **sin tildes ni eñes**, por ejemplo `C:\cs16-demo-inspector`):
   ```bash
   git clone https://github.com/swingdemon/cs16-demo-inspector.git C:\cs16-demo-inspector
   ```
2. Hacé doble clic en **`1-Instalar.bat`**.
3. Cuando te pida tu **usuario de Steam** (el nombre de inicio de sesión, no tu nick), ingresalo:
   - Tu contraseña y código **Steam Guard** (o confirmación en la app móvil) se escriben **directamente en SteamCMD de Valve**; el script nunca los lee ni los guarda.
   - *Nota:* Al loguear en SteamCMD, tu Steam de escritorio puede desconectarse momentáneamente; cuando termine la instalación solo volvés a conectar Steam.
4. El instalador descarga `steam_legacy`, extrae `View Demo Helper` v1.3.0 dentro de `client\`, verifica si falta Visual C++ Redistributable (x86), traduce automáticamente al español la interfaz de VDH (panel `Ctrl+Tab`, ayuda `F1` y mensajes de consola, guardando backup `view_demo_helper.dll.orig`) y aplica la configuración en español.

---

## Cómo revisar una demo en 2 pasos (flujo recomendado)

Asegurate de tener **Steam abierto** y tu CS 1.6 principal + WarGods/anticheats **cerrados**.

### Paso 1 (opcional pero recomendado): Escaneo automático offline
Arrastrá cualquier `.dem` (o `.zip` con un `.dem`) encima de **`2-EscanearDemo.bat`** (o hacé doble clic para elegirla):
1. **Se mantiene actualizado solo:** verifica en GitHub Releases la última versión de **[UnrealDemoScanner](https://github.com/UnrealKaraulov/UnrealDemoScanner)** y la descarga/actualiza automáticamente en `tools\uds\`.
2. **Escanea sin abrir el juego** ni instalar plugins en tu servidor (0 carga para servidores de 32 slots).
3. Muestra un **resumen en español** con las detecciones (`[DETECTED]`) y advertencias (`[WARNING]`) y genera automáticamente un archivo **`.cdb`** con todos los tiempos marcados.
4. Al terminar te pregunta si querés **abrir esa demo en CS 1.6 con un Enter**: las marcas del escáner ya aparecen cargadas dentro de View Demo Helper listas para saltar con `comment goto 1`, `comment goto 2`, etc.

### Paso 2: Revisión visual en CS 1.6 (`2-VerDemo.bat`)
Si preferís ir directo al visor sin escanear antes, tenés **3 formas**:

1. **Arrastrar y soltar (la más rápida):** Arrastrá cualquier `.dem` encima de **`2-VerDemo.bat`**.
2. **Selector de archivos:** Hacé doble clic en **`2-VerDemo.bat`** y elegí el `.dem` desde Windows.
3. **Pegar con `Ctrl + V`:** Abrí **`2-VerDemo.bat`**, cancelá el selector para abrir el visor vacío, copiá cualquier `.dem` en el Explorador (`Ctrl + C`) y apretá **`Ctrl + V`** dentro del juego.

### Reporte automático listo para pegar en Discord
Si la demo tiene alertas de **UnrealDemoScanner** o marcas creadas con `comment new` / `comment print`, al cerrar el visor (o al terminar el escaneo) se ofrece **generar y copiar automáticamente al portapapeles un reporte en Markdown para Discord** (con mapa, tamaño, SHA-256, detecciones y marcas de tiempo) y guardarlo como `*_reporte_discord.txt` al lado del `.dem`. Solo pegás con **`Ctrl + V`** en tu canal de admins.

---

## Controles de View Demo Helper v1.3.0 (en Español)

Podés ver este mismo resumen dentro del juego escribiendo **`ayuda_vdh`** en la consola (o presionando **`F1`**).

### Generales y reproducción

| Tecla | Acción |
| --- | --- |
| `F1` | Abrir ventana de ayuda de VDH (una vez iniciada la demo) |
| `F2` | Reiniciar contadores del detector y gráficos |
| `Ctrl + V` / `Shift + Ins` | Cargar una demo copiada al portapapeles (`Ctrl + C` sobre el archivo `.dem`) |
| `Espacio` | Pausar / reanudar reproducción |
| `Shift + Espacio` | Cambiar modo de cámara en demos HLTV |
| `1` / `2` | Retroceder **10 segundos** / **1 segundo** |
| `3` / `4` | Avanzar **1 segundo** / **10 segundos** |
| `W` / `S` | Aumentar / disminuir velocidad de reproducción |
| `A` / `D` | Avanzar / retroceder **cuadro a cuadro** |
| `Tab` | Ver tabla de puntajes en cualquier momento |
| `Ctrl + Tab` | Mostrar/ocultar panel de información principal *(usá Ctrl para no abrir el Overlay de Steam)* |
| `Rueda ratón` / `Flecha ↑↓` | Acercar / alejar cámara (`Botón central` resetea la cámara) |
| `Flecha ← / →` | Reducir / aumentar escala de los gráficos |

### Capas de análisis (`NumPad 0–9` o `Shift + 0–9`)

| Tecla | Función |
| --- | --- |
| `0` | Activar/desactivar panel de información principal |
| `1` | **ESP Box** (cajas de jugadores y distancia) |
| `2` | **Sound ESP** (sonidos con color de equipo si el servidor no lo oculta) |
| `3` | **Modo sin retroceso** (No-Recoil visual) |
| `4` | **Gráficos de movimiento de la mira** (detectar aimbot / smoothing / snap) |
| `5` | **Punto de impacto** |
| `6` | **Desactivar ceguera de flashbangs** |
| `7` | Activar/desactivar mini-panel de información |
| `8` | **Desactivar humo (smokes)** |
| `9` | **Trayectoria de la mira** *(1 toque: trayectoria; 2 toques: trayectoria + marcas del instante del disparo)* |

---

## Comandos rápidos en consola

| Comando | Descripción |
| --- | --- |
| `ayuda_vdh` | Imprime el machete completo en español en consola |
| `vdh_status` | Muestra jugadores y datos del servidor (reemplaza a `status` en demos) |
| `hitboxes` | Alterna visualización de hitboxes ON/OFF |
| `distancia` | Alterna distancia en ESP Box ON/OFF |
| `consola_cmds` | Alterna impresión de comandos grabados en la demo ON/OFF |
| `hud_vdh` | Alterna mensajes HUD/DHUD del servidor ON/OFF |
| `recursos_auto` | Alterna reemplazo automático de modelos faltantes ON/OFF |
| `descarga_recursos` | Alterna descarga automática de recursos FastDL ON/OFF |
| `interp_auto` | Alterna ajuste automático de `ex_interp` ON/OFF |
| `voz` | Silencia o activa el chat de voz en demos (útil en servidores ReHLDS/Revoice) |
| `comment new "texto"` | Crea una marca en el tiempo y velocidad actuales |
| `comment lst` | Lista todas las marcas guardadas en la demo |
| `comment goto N` | Salta directo a la marca número `N` |
| `comment rem N` | Borra la marca número `N` |
| `comment print` | Exporta todas las marcas a un archivo `.txt` legible |

Para una guía paso a paso sobre qué indicadores revisar al evaluar sospechosos de Wallhack, Aimbot, Triggerbot o FOV alterado, consultá **[`GUIA_ADMINS.md`](GUIA_ADMINS.md)**.

---

## Personalización

- **Resolución, ventana sin bordes y voz:** Editá [`config/launcher.ini`](config/launcher.ini) (`ancho`, `alto`, `modo_ventana`, `sin_bordes`, `nofbo`, `nomsaa`, `silenciar_voz`, `proteger_registro`).
- **Opciones de VDH / FastDL del servidor:** Creá un archivo local `config/vdh.user.cfg` (ignorado por Git para que no se pierda al actualizar) con tu `vdh_add_downloadurl` o `vdh_replace_resource`, o editá [`config/vdh.cfg`](config/vdh.cfg). **`2-VerDemo.bat` aplica tus cambios automáticamente** cada vez que abrís una demo.

---

## Solución de problemas frecuentes

- **El visor no abre o pide Steam:** Verificá que tu cliente de Steam esté abierto e iniciado con la cuenta que posee CS 1.6.
- **Error de mapa o modelo faltante (`Model ... not found` / `Could not load file ...`):**
  - Por defecto están activados **`vdh_download_resources "1"`** (descarga automáticamente mapas, skins, cuchillos y sprites desde el FastDL del servidor grabado en la demo) y **`vdh_auto_replace_resources "1"`**.
  - Si el servidor no tiene FastDL público o un modelo custom sigue faltando y vos ya jugaste en ese servidor desde Steam, ejecutá **`3-CopiarRecursosDeSteam.bat`**: copia en modo **solo lectura** únicamente mapas/modelos/sprites/sonidos desde `cstrike_downloads` de Steam hacia `client\cstrike_downloads` (nunca modifica Steam ni copia `.cfg`/`.dll`).
  - También podés agregar una URL de FastDL extra con `vdh_add_downloadurl "https://..."` o reemplazar un modelo puntual con `vdh_replace_resource "models/ruta/custom.mdl" "models/v_knife.mdl"` en `config/vdh.cfg` (se aplica solo al volver a abrir `2-VerDemo.bat`).
- **No carga View Demo Helper (no funciona `F1` ni `Shift+1`):**
  - Verificá que tengas instalado **Microsoft Visual C++ 2015–2022 Redistributable (x86)** (el instalador lo ofrece automáticamente si detecta que falta `vcruntime140.dll`).
  - Confirmá que tu antivirus (Windows Defender) no haya puesto en cuarentena `client\vdh_loader.asi` o `client\cstrike\plugmod\view_demo_helper\view_demo_helper.dll`.
- **SteamCMD cerró sin descargar la primera vez:** Es normal la primera vez que SteamCMD se autoactualiza; volvé a ejecutar `1-Instalar.bat`.

---

## Reglas de oro para admins

- **NUNCA** entres a jugar a un servidor online desde esta carpeta.
- **NUNCA** abras WarGods ni ningún anticheat externo mientras este visor esté abierto.
- **NO** copies `vdh_loader.asi` ni `plugmod` a tu carpeta principal de Steam (`steamapps\common\Half-Life`).

---

## Créditos

- [View Demo Helper](https://github.com/radiusr16/view_demo_helper) por **Radius** (y agradecimientos a Garey, park3r, Dev-MS Team y karaulov).
- [UnrealDemoScanner](https://github.com/UnrealKaraulov/UnrealDemoScanner) por **karaulov** (escaneo offline de demos y exportación `.cdb`).
- [innoextract](https://github.com/dscharrer/innoextract) por **Daniel Scharrer**.
- **SteamCMD** y **Counter-Strike 1.6 (`steam_legacy`)** por **Valve Corporation**.
