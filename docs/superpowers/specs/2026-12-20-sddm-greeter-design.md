# Login SDDM `lilith-mugen`: diseño

Fecha: 2026-12-20 · Estado: borrador para aprobación · Enfoque: 1 (ASCII vivo en shader) ·
Movimiento: A (el idioma del rice)

## 1. Intención

Hoy el login es lo único del sistema que no es el rice: `material-you`, un theme estilo
Pixel/Material You con Google Sans, ajeno a Rofacale. El usuario quiere que el login sea parte del
rice: el mismo lenguaje raster que el escritorio y el lock (Gallant Raster Term, cajas cuadradas
con regla de 1 px, reloj de bloques, terminal de password, wallpaper ASCII), con los colores del
theme activo (Automatic, Crimson Red, Rofacale, los tonos fijos como Green y la colección Paper) y
con animaciones retro fluidas y bien hechas en el idioma propio del rice. Y que `material-you`
desaparezca por completo, junto con la basura que dejó.

Éxito: al encender, el login se siente la misma máquina que el lock y el escritorio; cambiar de
theme en Settings cambia el próximo login sin pedir root; de material-you no queda rastro.

## 2. Objetivos

1. Theme SDDM Qt6 `lilith-mugen` en el lenguaje raster (`docs/DESIGN_SYSTEM.md` ▸ Surfaces y
   Typography; el lock raster: `LockBox`, `LockTerminal`, `RasterDigits`).
2. Colores = la paleta efectiva del shell (`Colors.activeTheme`), tal como ya la resuelve el export
   (`AppThemeExport.rasterSet`): todos los themes, incluida la polaridad clara de Paper.
3. Fondo = el wallpaper ASCII actual, dibujado en vivo por un shader a partir de un mapa de niveles
   y un atlas de glifos exportados; en reposo, idéntico a `raster.png` del escritorio.
4. Movimiento en el idioma del rice (opción A): impresión tipo teletipo del ASCII con cabezal y
   descifrado; cajas que trazan su regla y se rellenan; texto tipeado con cursor de bloque; reloj de
   bloques que cambia por celdas; glitch Cyberpsychosis (el de las ventanas de Lilith) en el error y
   en la salida; onda en el ASCII al teclear. Plano: sin glow, blur, bloom, scanlines ni curvatura CRT.
5. Se actualiza sin root: cada export de theme o wallpaper deja los datos del login en una carpeta
   compartida.
6. Instalación, limpieza y vuelta atrás con un solo script y un solo prompt de pkexec, con respaldo.
7. Vive en el repo como el resto del rice: fuentes, docs, decisión y validación.

## 3. No-objetivos

- Cambiar el display server del greeter (sigue X11 sobre la iGPU), la sesión, el lock o Lilith.
- Avatares (el home es 0700), teclado virtual, media, eventos de calendario o clima: no hay datos
  antes del login.
- Paleta por usuario: el login muestra la del usuario dueño de la carpeta compartida (máquina de un
  solo usuario).
- Borrar los themes de fábrica de SDDM (`elarun`, `maldives`, `maya`): son del paquete `sddm` y
  vuelven en cada actualización.
- Renombrar rutas (D36): el theme se llama `lilith-mugen`, como la sesión.

## 4. Anti-objetivos (fracaso aunque funcione)

- Que parezca un theme "retro" genérico (neón, bloom, scanlines, CRT) en vez del rice.
- Animaciones que tironean, o que mantienen la GPU ocupada en reposo.
- Animaciones que estorban: el password se puede escribir desde el primer frame, y una tecla durante
  la intro la termina al instante.
- Un login que te deja afuera: si faltan los archivos compartidos, la fuente o el shader, el login
  degrada (paleta por defecto, imagen fija, fondo liso) pero siempre funciona.
- Pedir root en cada cambio de theme.
- Dejar restos de material-you, o borrar algo que no es basura.
- Datos personales (usuario, rutas del home, hostname) en archivos versionados.

## 5. Restricciones (verificadas en esta máquina)

- SDDM 0.21.0, greeter `sddm-greeter-qt6` (metadata `QtVersion=6`), Qt 6.12.1. `DisplayServer=x11`
  (default de Arch). `20-igpu-only.conf` deja el X del greeter en la iGPU con modesetting. Panel
  1920×1080.
- El greeter corre como usuario `sddm`. El home es 0700: no puede leer `settings.json`, `~/.cache`,
  `~/.local/share/fonts` (Gallant) ni `~/.local/share/icons` (cursor Skyrim).
- Config del theme: al arrancar el greeter, SDDM fusiona `theme.conf` y `theme.conf.user` (ganan las
  claves no vacías del `.user`); el QML las lee con `config.stringValue/intValue/realValue/boolValue`.
- Tras `loginSucceeded`, SDDM detiene el greeter en cuanto arranca la sesión: la animación de éxito
  tiene una ventana corta y desconocida, y cada frame tiene que leerse como intencional.
- API disponible: `sddm.login(user, password, sessionIndex)`, señales `loginFailed`,
  `loginSucceeded` e `informationMessage`; `userModel` (`lastUser`, `lastIndex`), `sessionModel`
  (`lastIndex`), `keyboard` (`capsLock`, `layouts`, `currentLayout`),
  `sddm.canSuspend/canReboot/canPowerOff`, `primaryScreen` y `screenModel` por vista.
- Shaders Qt6: `ShaderEffect` necesita `.qsb`; el repo los compila con `make shaders` (qsb de
  qt6-shadertools 6.12.1) y los versiona.
- Gallant Raster Term es BSD-2-Clause; `scripts/lilith/build.sh fonts` la instala en el home y el
  repo no la redistribuye (THIRD_PARTY_NOTICES). El cursor Skyrim-by-ru5tyshark-cursors, de 24 px
  (D33), también vive en el home.
- Reglas del repo: nada de reiniciar Lilith, cerrar sesión ni `systemctl restart sddm` desde la
  sesión (mataría la sesión). El theme nuevo se ve en el próximo logout o reboot. Las pruebas
  visuales van en el sandbox headless (`scripts/lilith/sandbox.sh`). Cambios de paquetes y pasos
  con root solo con aprobación explícita: aprobar este documento cubre exactamente los de §7.8.
- D12 (lo nativo es Rust) no aplica: no hay backend ni binario nuevo. El export es una función más
  del exportador Python que ya genera el ASCII (`apply-app-theme.py`), y el instalador es tooling de
  despliegue en bash, como `deploy.sh` y `purge-hyprland.sh`.

## 6. Estado actual

Se borra:
- `/usr/share/sddm/themes/material-you/` (de Darkkal44, del pack Qylock; copiado a mano el
  2026-10-05, sin paquete): `Main.qml`, `bg.png`, `font/GoogleSans-VariableFont…ttf` (4,7 MB),
  `metadata.desktop` y `theme.conf`.
- `/etc/sddm.conf.d/10-material-you.conf` (`Current=material-you`; su `InputMethod=` vacío ya es el
  default de Arch).
- La caché QML del greeter, `/var/lib/sddm/.cache/` (se regenera sola). `state.conf` se queda.
- Los paquetes `qt5-quickcontrols`, `qt5-quickcontrols2` y `qt5-graphicaleffects`: se instalaron
  explícitamente el 2026-10-05, en la misma tanda que SDDM (dependencias de themes Qt5), y nada
  depende de ellos.

Se queda: `20-igpu-only.conf`, `61-nvidia-device-nodes.rules`, el paquete `sddm` y sus themes de
fábrica, `qt5-wayland` (y con él `qt5-declarative`), `qt6-5compat` (lo pide mugen-shell) y
`~/.local/share/sddm/wayland-session.log`.

No hay clones de Qylock, ni scripts, ni reglas sudoers, ni entradas en el historial ligadas a
material-you.

## 7. Diseño

### 7.1 Enfoques

1. **ASCII vivo en shader (elegido por el usuario).** El export deja un mapa de niveles por celda y
   el atlas de glifos de Gallant; el theme dibuja el ASCII en un `ShaderEffect` y lo anima con
   uniforms. Permite la impresión con descifrado, el glitch sobre las filas y la onda al teclear, y
   en reposo no redibuja. Si el shader falla, cae a la imagen fija.
2. **PNG fijo más máscaras QML.** Más simple, pero el ASCII queda como una foto: aparece y desaparece,
   sin descifrado ni onda.

Descartados: el ASCII como texto real (unos 41 mil glifos con color propio: pesado y no queda
igual), Canvas JS (rasteriza en CPU a 1080p) y un paquete pacman propio (la fuente y el cursor salen
del home y el repo no empaqueta nada hoy; el script lleva registro de lo que instala y `uninstall`
lo quita todo).

### 7.2 Piezas y dónde viven

| Pieza | Repo | Instalado |
|---|---|---|
| Theme: QML, shaders `.frag` + `.qsb`, `metadata.desktop`, `theme.conf` con defaults Crimson Red | `greeter/lilith-mugen/` | `/usr/share/sddm/themes/lilith-mugen/` (root, 0644/0755) |
| Fuente | ninguna (se copia del home al instalar, con su LICENSE) | `…/lilith-mugen/fonts/GallantRasterTerm.ttf` |
| Datos vivos del theme | los genera el export | `/var/lib/lilith-mugen-greeter/` (dueño: quien instala, 0755; archivos 0644) |
| Enlace a los datos | ninguno | `…/lilith-mugen/theme.conf.user` → `/var/lib/lilith-mugen-greeter/theme.conf.user` |
| Config SDDM | `greeter/10-lilith-mugen.conf` | `/etc/sddm.conf.d/10-lilith-mugen.conf`: `[Theme] Current=lilith-mugen`, y `CursorTheme` y `CursorSize=24` si se instaló el cursor |
| Cursor | ninguno (copia del home) | `/usr/share/icons/Skyrim-by-ru5tyshark-cursors/` |
| Export | función nueva en `config/quickshell/mugen-shell/scripts/apply-app-theme.py` | ninguno |
| Instalador | `scripts/greeter/greeter.sh` (`install`, `uninstall`, `rollback`, `status`) | ninguno |

### 7.3 Export sin root

En cada export (cambio de theme o de wallpaper, o `--reapply`), `apply-app-theme.py` escribe en
`/var/lib/lilith-mugen-greeter/`, si existe y es escribible (si no, no hace nada):

- `theme.conf.user`, sección `[General]`: todos los roles de `rasterSet` (ground, face, raised, deep,
  muted, secondary, text, accent, highlight, urgent, border, borderFocus, onAccent); `ink` y `light`
  en Paper; el id del theme; la geometría ASCII (cols, rows, celda, rampa, gamma, ground, bold); y de
  `settings.json`: `clock.show24Hour`, `clock.showSeconds`, `animations.reduceMotion` y
  `animations.durationMultiplier`.
- `levels.png`: el brillo por celda (cols×rows, gris de 8 bits), el mismo `lum` que calcula
  `raster_wallpaper`.
- `glyphs.png`: los 12 glifos de `ASCII_RAMP` en Gallant al tamaño de celda, con la misma tinta que
  `ascii_tiles`.
- `raster.png`: la imagen final, para el fallback.

Reglas:
- Escritura atómica (archivo temporal + rename).
- Mismas constantes, mismo origen y misma clave de caché que `raster_wallpaper`: se reutiliza el
  cálculo, no se duplica. Así el ASCII del login es el del escritorio y un export sin cambios no
  cuesta nada.
- Con wallpaper de video, la imagen fuente es `wallp/video-first.png`.
- Presupuesto: como mucho 50 ms extra sobre un cambio de theme con la caché caliente.
- Si la pantalla del greeter no mide lo mismo que la salida del export, la grilla ASCII se escala
  para cubrirla.

### 7.4 Pantalla

```
                ░▒▓ wallpaper ASCII a pantalla completa (impreso en vivo) ▓▒░

      ┌──────────────────┐ ┌──────────────────────┐ ┌───────────┐
      │                  │ │▓▓▓ LILITH / MUGEN ▓▓▓│ │   ☾       │
      │  ▇▇▇ ▇▇▇   ▇▇▇   │ │        ┌──┐          │ │   SLEEP   │
      │  ▇ ▇   ▇ ▪ ▇ ▇   │ │       ██████         │ ├───────────┤
      │  ▇▇▇ ▇▇▇   ▇▇▇   │ │  login: <usuario>    │ │   ↻       │
      │                  │ │  ■■■■■■□□□□□□□□      │ │   REBOOT  │
      │  2026-12-20  PM  │ │  PASSWORD  [ENTER] ▌ │ ├───────────┤
      │                  │ │                      │ │   ⏻  OFF  │
      └──────────────────┘ └──────────────────────┘ └───────────┘

                  ┌────────────────────────────────────────┐
                  │ lilith-mugen  │  us  │  CAPS  │  <host> │
                  └────────────────────────────────────────┘
```

- **Grilla:** la del lock (unidades cuadradas medidas por la altura, los mismos márgenes y
  medianiles de `LockSurface.qml`), pero compacta y centrada: reloj 2×2, terminal 2×2, energía 1×2.
  Así el ASCII animado queda a la vista. Las cajas del lock que necesitan datos de sesión (media,
  eventos) no aplican.
- **Reloj:** `RasterDigits` en el accent, 12 o 24 h y segundos según settings, y la fecha ISO
  (+ AM/PM) debajo, como en el lock.
- **Terminal:** una copia del `LockTerminal` (barra invertida `LILITH / MUGEN`, candado pixel, 14
  cuadritos, línea de estado) más una línea `login:` con el último usuario (`userModel.lastUser`).
  El foco arranca en el password. Si hay más de un usuario, ↑/↓ o un clic en la línea cambian de
  usuario, y Tab pasa a editar el nombre.
- **Estados** (en inglés y mayúsculas, como el lock): `PASSWORD  [ENTER]`, `VERIFYING…`,
  `ACCESS DENIED`, `ACCESS GRANTED`, los mensajes de PAM (`informationMessage`) y el aviso
  `CAPS LOCK`.
- **Energía:** SLEEP, REBOOT y OFF con glifos pixel. Se activan manteniendo presionado 0,7 s, con el
  relleno que sube de `LockPowerButton`. Los que SDDM no permite no se muestran.
- **Tira inferior**, como la barra de Lilith (centrada abajo, 28 px de alto, Gallant 22 px, ancha como
  su contenido): la sesión (clic o F10 la cambian si hay más de una), la distribución de teclado
  (clic la cambia), `CAPS` cuando está activo y el hostname.
- **Pantallas secundarias:** solo el ASCII. La grilla va en `primaryScreen`.
- **Teclado:** Enter entra, Esc borra el password, y todo se puede usar sin mouse.

### 7.5 Colores

Del `theme.conf.user`, con los mismos usos que en el lock y la barra:
- Fondo: `ground`. Cajas: `face` con regla de 1 px en `deep` (`LockBox`).
- Barra de cabecera en `text` con letras en `face`. Dígitos y candado en `accent`.
- Texto en `text`, secundario en `secondary`, tenue en `muted`.
- Cuadritos encendidos en `text` y apagados en `deep`. Error en `urgent`.
- Foco en `borderFocus`, hover en `highlight`, y texto sobre relleno de accent en `onAccent`.
- ASCII: en los themes oscuros, rampa `ground → deep → accent` (dos mitades de 128 pasos); en Paper,
  `ground → ink`, sin el fondo tenue por celda (como en `raster_wallpaper`).
- `theme.conf` trae Crimson Red (`DESIGN_SYSTEM.md` ▸ Palette) para que, sin export, el login siga
  siendo del rice.

### 7.6 Movimiento

Todas las duraciones se multiplican por `durationMultiplier`. Con `reduceMotion` (o multiplicador 0)
todo salta al estado final y los bucles se apagan. El movimiento es suave a 60 fps: lo que va por
celdas (texto, glifos) cambia por celdas, pero la geometría nunca da saltos lentos.

| Momento | Qué pasa | Presupuesto |
|---|---|---|
| Intro | La pantalla arranca en `ground`. El ASCII se imprime en barrido diagonal: cada fila de izquierda a derecha con un cabezal de bloque en el accent, y las filas escalonadas de arriba abajo. Las celdas recién impresas se "descifran" (glifos al azar unos 120 ms) antes de quedar. Desde ~0,35 s entran las cajas por columnas, con el escalón de `revealStagger` del lock: la regla de 1 px se traza desde una esquina, la cara se rellena y el contenido se tipea con cursor de bloque. Los dígitos se encienden celda a celda. | Unos 1,6 s en total. Una tecla o un clic la terminan al instante. |
| Tecleo | Se enciende un cuadrito y desde la terminal sale una onda por el ASCII: un anillo que sube 2–3 niveles de densidad y descifra al pasar, y se apaga en ~0,6 s (hasta 4 a la vez). Borrar apaga el cuadrito. | Solo corre mientras hay ondas vivas. |
| Verificando | `VERIFYING…`, y un cuadrito encendido recorre la fila mientras PAM trabaja. | — |
| Error | Cyberpsychosis sobre la terminal, como al abrir una ventana en Lilith (patches 0038–0041): bandas irregulares desplazadas, muestras que se corren de columna, bordes recortados, ecos finos en el accent, un desgarro y dos correcciones. Las filas ASCII de alrededor se corren y se descifran. Candado y estado en `urgent`, `ACCESS DENIED`, y el password se borra. | 0,32–0,45 s. |
| Éxito | Al instante: `ACCESS GRANTED`, se abre el grillete y los cuadritos pasan a `text`. Enseguida, las cajas se desintegran como al cerrar una ventana en Lilith (contracizalla, dispersión, recorte desde bordes alternos) mientras el ASCII se des-imprime en un barrido rápido. | Unos 0,35 s; cualquier frame puede ser el último. |
| Reloj | Al cambiar un dígito, primero se apagan sus celdas viejas y después se encienden las nuevas. | ~120 ms. |
| Cambiar usuario, sesión o teclado | El texto se borra hacia atrás y se vuelve a tipear. | ~150 ms. |
| Energía | El relleno sube mientras mantienes presionado y baja al soltar. | 0,7 s, sin escalar, como en el lock. |
| Reposo | Solo parpadea el cursor (~530 ms) y avanza el reloj. El shader no recibe uniforms nuevos: no hay otros redibujos. | — |

### 7.7 Robustez

- Sin un `theme.conf.user` válido, se usan los defaults de `theme.conf`. Cada color y número se
  valida y se acota; si no es válido, se usa el default.
- Si faltan `levels.png` o `glyphs.png`, o el shader no compila (`ShaderEffect.status`), se muestra
  `raster.png` fijo, que entra con un fundido. Si tampoco está, el fondo es `ground` liso. La
  interfaz y el login funcionan igual.
- Si falta la fuente, se usa la monospace del sistema y el instalador avisa.
- El theme solo lee nombres de archivo fijos de la carpeta compartida. Nada en `theme.conf.user` es
  una ruta ni código.
- Nada de lo que hace el theme puede bloquear el teclado.

### 7.8 Instalación, limpieza y vuelta atrás

`scripts/greeter/greeter.sh install` arma el plan como usuario y lo ejecuta con un solo pkexec:

1. Verifica antes de tocar nada: que estén el theme y los `.qsb`, que se encuentre la fuente (si no,
   avisa) y que `pacman -Rnsp qt5-quickcontrols qt5-quickcontrols2 qt5-graphicaleffects` liste solo
   esos tres. Si lista otra cosa, no quita paquetes y lo informa.
2. Guarda un respaldo en `$XDG_STATE_HOME/dotfiles/backups/<stamp>-greeter/`: el theme material-you,
   su conf, el listado de `/var/lib/sddm/.cache` y un registro de cada paso, para `rollback`.
3. Instala el theme, la fuente con su LICENSE, el cursor (si está en el home), la carpeta compartida
   con el usuario como dueño, el enlace `theme.conf.user` y `10-lilith-mugen.conf`.
4. Borra `material-you`, `10-material-you.conf` y `/var/lib/sddm/.cache`.
5. Corre `pacman -Rns --noconfirm` con los tres paquetes Qt5.
6. Como usuario, corre `apply-app-theme.py --reapply` para escribir los datos del login.
7. Comprueba que el usuario `sddm` puede leer todo y que `pacman -Qk sddm` sigue limpio, y muestra
   el resumen. No reinicia SDDM: el login nuevo aparece en el próximo logout o reboot.

`install` es idempotente (sirve también para actualizar). `uninstall` quita lo que instaló el
script. `rollback <respaldo>` restaura material-you y su conf y reinstala los tres paquetes.
Recuperación si el login no aparece: Ctrl+Alt+F3, borrar `/etc/sddm.conf.d/10-lilith-mugen.conf`
(SDDM vuelve a su theme por defecto) y reiniciar.

### 7.9 Verificación antes de entregar

- `make validate`: qmllint del theme (con los objetos de SDDM declarados para qmllint), shaders y
  escáner de privacidad.
- Export: con un still y un video, generar los archivos en un directorio temporal para Rofacale,
  Crimson Red, Green, Paper Coffee y Paper Dark Royalty. El ASCII del login en reposo tiene que
  coincidir con `raster.png` (dentro de 1–2 niveles por pixel, fuera de las cajas).
- Visual: correr el theme en el sandbox headless de Lilith, con `sddm-greeter-qt6 --test-mode` o con
  un arnés que simule `sddm` para fallar y acertar el login. Capturar la intro (0,2 / 0,6 / 1,0 /
  2,0 s), el tecleo, el error y el éxito en esos cinco themes.
- Rendimiento: en reposo, después de la intro, solo hay los frames del cursor y del reloj.
- Después de instalar: revisar rutas, permisos, el enlace y `pacman -Qk sddm`, y que no queden
  restos de material-you (`find` en `/usr/share/sddm`, `/etc/sddm.conf.d` y `/var/lib/sddm`). La
  prueba real, un login de verdad, la hace el usuario en su próximo logout o reboot.

### 7.10 Docs y registro

- `docs/GREETER.md`: qué es, rutas, cómo instalar, actualizar y quitar, y recuperación.
- D44 en `DECISIONS.md`.
- `FEATURES.md`: sección Login.
- `UPSTREAM.md`: el cambio en `apply-app-theme.py`.
- `THIRD_PARTY_NOTICES.md`: Gallant se copia al theme al instalar.
- `packages.tsv`: `sddm`, `qt6-declarative` y `qt6-shadertools` (para compilar).
- El mapa de `AGENTS.md` y `PROGRESS.md`.
- `make graph-update`.
- Commits solo si el usuario los pide.

## 8. Decisiones mías (para revisar)

1. Del lock tomo el lenguaje y la grilla, no todo su contenido: reloj, terminal, energía y la tira,
   sin calendario, luna ni media, para que se vea el ASCII animado.
2. Nombres: el theme `lilith-mugen`, la carpeta `/var/lib/lilith-mugen-greeter` y la cabecera
   `LILITH / MUGEN`, como el lock (D36).
3. Energía con mantener presionado 0,7 s, como el lock, sin diálogo de confirmación.
4. Los themes de fábrica de SDDM se quedan.
5. El cursor Skyrim también en el login (una copia en `/usr/share/icons`).
6. Textos en inglés y en mayúsculas, como el lock.

## 9. Queda para quien construye

Medidas exactas, curvas (tokens de `Motion`), tiempos dentro de los presupuestos, el algoritmo del
shader (hash, muestreo del atlas, barrido), cómo se implementa el Cyberpsychosis en QML (mientras se
lea como el de Lilith), los nombres de las claves de `theme.conf.user` y el formato de `levels.png` y
`glyphs.png` (mientras el reposo coincida con `raster.png`), las rutas exactas dentro del repo y el
arnés de prueba.
