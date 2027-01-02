# Guía Rápida para Admins: Cómo Revisar Demos con View Demo Helper

Esta guía resume el flujo recomendado para revisar demos POV (grabadas por el jugador) y HLTV sin perder tiempo y documentando evidencia clara para el staff.

---

## 1. Preparación y escaneo rápido antes de abrir la demo

1. Cerrá tu CS 1.6 principal y cualquier anticheat (WarGods, Fastcup, MyAC, etc.).
2. Verificá que Steam esté abierto.
3. **(Recomendado) Escaneo previo offline:** Arrastrá el archivo `.dem` sobre **`2-EscanearDemo.bat`**.
   - Descarga/actualiza automáticamente **UnrealDemoScanner**, escanea la demo sin abrir el juego y genera un `.cdb` con todos los momentos `[DETECTED]` / `[WARNING]` ya marcados.
   - Al terminar, apretando **Enter** se abre directo en CS 1.6 con esas marcas ya cargadas (`comment` / `comment goto 1`).
   - *Importante:* Si el escáner dice "sin detecciones", **no significa automáticamente que esté limpio** (cheats modernos o wallhacks limpios requieren revisión visual). Y si marca `[WARNING]`, revisalo siempre en el juego antes de sancionar.
4. Si preferís abrir la demo directo sin escanear antes, arrastrá el `.dem` sobre **`2-VerDemo.bat`**.
5. Si la demo te pide un mapa o modelo custom sin FastDL público, ejecutá **`3-CopiarRecursosDeSteam.bat`** (o agregá el FastDL de tu servidor en `config\vdh.user.cfg`).

---

## 2. Primer chequeo rápido (Panel principal y `vdh_status`)

- Abrí consola y ejecutá **`vdh_status`** para confirmar nombre, SteamID y datos del servidor.
- Activá el **panel principal** con `Ctrl + Tab` (o `Shift + 0` / `NumPad 0`):
  - **FOV actual vs. FOV por defecto:** VDH calcula el FOV normal según la resolución grabada en la demo. Si el jugador está **sin zoom** y su FOV actual no coincide con el FOV por defecto, es una alerta fuerte de modificación/cheat.
  - **Velocidad (incluyendo eje Z):** Útil para revisar **strafe hack / bhop / speed / SGS** junto con los comandos de consola (`consola_cmds`).
  - **AttackHack Type 1 (naranja):** El autor de VDH remarca que el color naranja es una **señal de atención**, no una prueba automática de ban: siempre evaluá el contexto y los valores en varios momentos.

---

## 3. Qué capas activar según la sospecha

### Sospecha de Wallhack / ESP
1. Activá **ESP Box** (`NumPad 1` o `Shift + 1`).
2. Activá **Sound ESP** (`NumPad 2` o `Shift + 2`): te muestra qué sonidos escuchó realmente el jugador (pasos, recargas, bombas) para descartar jugadas legítimas por sonido.
3. Si el sospechoso dispara a través de humo o cegado:
   - Alterná **sin flash** (`NumPad 6` o `Shift + 6`) y **sin smoke** (`NumPad 8` o `Shift + 8`) para comparar qué veía realmente vs. dónde apuntaba.
4. Revisá pre-aims reiterados en zonas donde **no hubo sonido ni info previa** de compañeros.

### Sospecha de Aimbot / Triggerbot / Silent Aim
1. Activá **Gráficos de movimiento de la mira** (`NumPad 4` o `Shift + 4`).
   - Usá `Flecha ← / →` para ajustar la escala del gráfico.
2. Activá **Trayectoria de la mira + marcas de disparo** tocando **dos veces** `NumPad 9` (o `Shift + 9`).
3. Activá **Hitboxes** escribiendo `hitboxes` en consola y **Punto de impacto** (`NumPad 5` o `Shift + 5`).
4. Usá **`S`** para bajar la velocidad y **`A` / `D`** para avanzar **cuadro a cuadro** justo antes y durante el disparo:
   - Buscá saltos instantáneos antinaturales hacia la cabeza/hitbox en 1–2 frames, correcciones mecánicas en línea recta o disparos exactos al milisegundo de cruzar el borde del hitbox (Triggerbot).
   - Usá **`F2`** para limpiar los gráficos entre rondas o jugadas.

### Sospecha de No-Recoil / No-Spread
1. Alterná **Modo sin retroceso** (`NumPad 3` o `Shift + 3`) para comparar el patrón real de la mira y los disparos.
2. Revisá con **Trayectoria + marcas de disparo** (`NumPad 9` x2) si el spray se mantiene anormalmente clavado en un punto fijo en ráfagas largas.

---

## 4. Cómo documentar tiempos para el resto del staff

En lugar de anotar minutos a mano en el bloc de notas, usá el sistema de comentarios integrado de VDH:

1. Cuando veas una jugada sospechosa, pausá (`Espacio`) y escribí en consola:
   ```text
   comment new "WH - sigue al CT por pared de oscuro sin sonido"
   ```
2. Para ver todas tus marcas:
   ```text
   comment lst
   ```
3. Para saltar directo a una marca (por ejemplo la 2):
   ```text
   comment goto 2
   ```
4. Para borrar una marca que no era sospechosa:
   ```text
   comment rem 2
   ```
5. Al terminar la revisión, exportá todo a texto legible:
   ```text
   comment print
   ```

Cuando cierres el juego, **`2-VerDemo.bat` copiará automáticamente los archivos `.cdb` y `.txt` al lado del `.dem` original** y te ofrecerá **generar y copiar un reporte formateado para Discord al portapapeles** (con mapa, SHA-256, alertas del escáner y tus marcas `comment`, guardado también en `*_reporte_discord.txt`). Solo pegás con **`Ctrl + V`** en el canal de admins (y si compartís el `.cdb`, otro admin abre la misma demo y ya tiene todas tus marcas cargadas para saltar con `comment goto`).
