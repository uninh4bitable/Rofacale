# Lilith · ruteo del puntero hacia ventanas X11

13–14 de diciembre de 2026 · `migration/lilith` en `~/Projects/dotfiles-lilith` · upstream
`4acbf28` + 38. **+38 instalada el 14 de diciembre** con `build/window-glitch-0038/switch activate`
(0001–0038: este 0036 junto con 0037, special workspace de RustCord, y 0038, animaciones de
Codex). Se carga en el próximo inicio de Lilith; la sesión abierta sigue con +35. El paquete +36
quedó sin `switch` porque instalarlo quitaría 0037 y 0038. **Cursor aplicado el 14:**
`scripts/cursor-theme.sh` (22 enlaces y `~/.local/share/icons/default`) y `./deploy.sh --apply -c
lilith` (`session.sh`, `startup.sh`). Toma efecto en el próximo inicio de sesión. Decisiones D25,
D26 (0036) y D27 (cursor).

## 14 de diciembre: los tres límites de +35 y el cursor

### Causa común

Los tres síntomas tenían una sola causa. `x11pointer` (0035) alineaba en X solo una parte de las
ventanas, y solo en algunos momentos. Xwayland decide destino y coordenadas con la geometría X
(origen + apilamiento), no con la escena. Quedaban fuera:

| Síntoma | Qué quedaba sin alinear |
|---|---|
| Un menú o tooltip de otra app X se queda el clic | Las ventanas override-redirect: al mover su ventana dueña, se quedaban en su posición X antigua |
| Arrastrar entre apps X usa coordenadas antiguas | Todo, mientras hay un botón pulsado: la fuente XDND busca el destino en posiciones X obsoletas |
| Coordenadas desplazadas al salir de la pantalla X | La propia ventana: el ajuste la movía entera, Xwayland ya había fijado el punto con el origen viejo y lo dejaba desplazado hasta el siguiente movimiento |

0036 cambia la regla en `x11pointer` en lugar de añadir tres parches (D26):
- **Menús y tooltips.** Una ventana X se mueve junto con sus ventanas override-redirect, que su
  cliente colocó relativas a ella y que Lilith dibuja relativas a ella. Moverlas es un configure X
  normal; no requiere reordenarlas, que es lo que wlroots prohíbe.
- **Arrastres.** Con un botón pulsado sobre una ventana X se alinean las ventanas X que hay en su
  punto raíz y la que está dibujada bajo el cursor, que además sube. La fuente XDND encuentra la
  ventana que se ve debajo, también con zoom 0,5 y más allá del borde de la pantalla X.
- **Ajuste exacto.** La ventana se mueve solo lo que Xwayland recortó el punto. Así el resultado
  es el mismo lea Xwayland antes la entrada o el configure. El ajuste también funciona con un
  botón pulsado.

Siguen igual las capturas legítimas: implicit grab de Lilith (`CurPressed`), arrastre Wayland
(`seat->drag`), pointer constraints, menús con captura X, popups, mover y redimensionar (`CurMove`,
`CurResize`), el foco de teclado y el apilamiento de la escena. 0036 solo toca `src/lilith.c`
(+89/−35 líneas). No toca wlroots, el fix del stutter, la presentación, el direct scanout ni la
navegación fullscreen (0034).

### Problemas resueltos (sandbox headless, 1920×1080)

`test-pointer-routing.sh` ahora tiene T12–T14. Cada uno falló primero con +35 (35/39) y pasa con
+36 (39/39). T1–T11 pasan con ambas.

| Caso | +35 | +36 |
|---|---|---|
| T12 clic en xe donde, en X, está el tooltip de xd | lo recibe el tooltip de xd | xe en 100,80 |
| T12 el tooltip sigue recibiendo sus propios clics | sí | sí |
| T13 arrastre de xe sobre xf (xf movida, origen X obsoleto) | destino `root` | destino xf |
| T13 arrastre sobre lienzo vacío | `root` | `root` |
| T13 zoom 0,5, xf a 2600 px de lienzo (más allá de la pantalla X) | destino `root` | destino xf |
| T14 parar 5 px después del borde X y hacer clic | 599,196 (179 px desplazado) | 420,196 |

Otras suites con +36: `test-canvas`, `test-fullscreen` y `test-physics` pasan.
`test-fullscreen-navigation` falla igual con +35 y +36 (`FAIL camera -1600 0`): el fallo ya
existía antes de este cambio.

**Sobre +38.** Una compilación limpia de 0001–0038 con la configuración actual da el mismo
`.text` que `build/window-glitch-0038/bin/lilith`. Los parches aplican con `--fuzz=0`, una sola
vez y con los mismos 13 avisos previos. 0037 adapta el recorrido de `x11pointer` a las ventanas
del special workspace (`special.windows`); se conservó tal cual. Resultados de mis pruebas sobre
+38: ver «Pruebas sobre +38» más abajo.

ASan/UBSan (compilación aislada `-O1 -g`): routing 39/39 sin errores de ASan ni UBSan. LSan:
124185 bytes en 937 asignaciones, las mismas del arranque de 0026 (`xconnect_start`,
`xwaylandready`) que con +35, sin marcos del código nuevo.

Coste medido. T10 (200 saltos de cámara): CPU 12 ticks con +36 frente a 13 con +35, RSS
estable. Reposo a zoom 0,5: 3 ticks en 3 s con ambas. Con la ventana pegada al borde X, cada paso
hacia fuera mueve la ventana. Por ejemplo, T14 a 1 px por evento, 179 pasos: 167 configures,
1 tick de Lilith y 2 de Xwayland (+35: 0). Ocurre una vez por ventana tras mover la cámara;
cuando la ventana cabe en la pantalla X ya no hay más. El código nuevo no reserva memoria,
recorre `clients` y los hijos de la escena de cada ventana X, y no añade temporizadores ni
fuentes idle.

### Pruebas sobre +38

`build/window-glitch-0038/bin/lilith` sin cambios (`6002f1a6`):
- `test-pointer-routing`: 39/39, incluidos T12–T14. Barrido de borde: 167 configures, como con +36.
- `test-fullscreen`: pasa.
- `test-inertia`: pasa.
- Cursor con el tema completado: hand-of-evil en ventanas X (`default`, `help`, `nwse-resize`,
  `move`), en el lienzo, con zoom 0,5, en fullscreen y al volver.

Evidencia en `build/pointer-routing-0036/evidence/plus38/`. Las pruebas de 0037 y 0038 son las de
Codex (ver sus handoffs).

### Limitaciones legítimas del protocolo (no resueltas)

- **Xwayland lee la entrada antes que las peticiones X enviadas con ella.** Un clic en el mismo
  lote de entrada que el movimiento que mueve la ventana se resuelve con el origen anterior. Queda
  desplazado como mucho lo que ese movimiento pasó del borde, normalmente en la misma ventana.
  Si ese movimiento entra en una ventana que estaba entera fuera de la pantalla X, puede llegar a
  la ventana X que hubiera en el punto recortado. Requiere moverse y hacer clic en el mismo
  milisegundo. Arreglarlo exige saber cuándo Xwayland aplicó el configure, y wlroots no lo
  notifica: no emite `set_geometry` si la posición coincide. Cambiar wlroots está fuera del
  alcance.
- **Pantalla X = caja de las salidas, coordenadas X de 16 bits.** Las ventanas a más de ±32767 px
  de lienzo se recortan a ese rango.
- **Override-redirect sin dueño.** Si Lilith no puede atribuir un menú a una ventana (sin
  `WM_TRANSIENT_FOR`, de otro proceso y sin tipo de menú o tooltip), conserva su posición X.
- **Varias salidas con zoom distinto** no tienen una correspondencia X única.
- **Pointer lock:** con el puntero bloqueado decide la captura X del juego.

### Cursor unificado (D27)

**Causa.** El entorno ya era correcto en este equipo. Lilith, Xwayland, Steam, RustCord,
quickshell y el gestor de usuario de systemd tienen `XCURSOR_THEME=hand-of-evil` y
`XCURSOR_SIZE=40`, de `~/.config/environment.d/50-cursor.conf` (no versionado). gsettings y GTK
3/4 ya decían hand-of-evil a 40. El tema instalado en `~/.local/share/icons/hand-of-evil` es
idéntico al archivo: nombre interno `hand-of-evil`, 4 tamaños por cursor, 46 alias.

Lo que fallaba es que al tema le faltan nombres. Los toolkits piden primero el nombre CSS:
`default`, `help`, `move`, `grab`, `nwse-resize`, `nesw-resize`… Para un nombre que falta,
libXcursor (y el cargador de Chromium/Electron, que sigue las mismas reglas) busca en el tema
`default`, que en Arch hereda de Adwaita. Esa es la flecha negra sobre RustCord del vídeo. wlroots
no tiene esa alternativa para 8 nombres de cursor-shape-v1 y no muestra cursor.

| Comprobación | Antes | Después |
|---|---|---|
| libXcursor, 70 nombres CSS y clásicos | 48 de hand-of-evil, 14 de Adwaita, 8 sin cursor | 70/70 |
| wlroots (cursor-shape-v1), 36 nombres | 28 (sin cursor: help, cell, move, grab, nesw/nwse-resize, dnd-ask, all-resize) | 36/36 |
| Sandbox: ventanas X con `default`, `help`, `nwse-resize`, `move`, zoom 0,5, fullscreen y vuelta | flechas de Adwaita | hand-of-evil |

Evidencia en `build/pointer-routing-0036/evidence/cursor/`: tablas, capturas y scripts.

**Relación con el foco.** Lilith solo acepta cambios de cursor del cliente con foco de puntero
(`setcursor`, `setcursorshape`), y eso no cambia. Todas las apps X comparten el cliente de
Xwayland, así que el cursor X sale de la ventana que elige X. Antes de 0035, el cursor podía
salir de la app equivocada igual que los clics. Con 0035/0036 X elige la ventana dibujada. No
hace falta cambiar el compositor.

**Cambios** (solo configuración; el tema no se distribuye):
- `scripts/cursor-theme.sh [ARCHIVO]`:
  - Instala el tema desde tu archivo solo si falta; si ya está, lo reutiliza.
  - Enlaza los 22 nombres que faltan a cursores del propio tema. No sobrescribe nada.
  - Hace que el tema `default` del usuario herede hand-of-evil.
  - Fija el cursor de gsettings, que es lo que lee GTK 3 en Wayland.
  - Es idempotente.
- `config/lilith/session.sh`: exporta `XCURSOR_THEME`/`XCURSOR_SIZE` solo si el tema está
  instalado, como `user-overrides.lua` en Hyprland. Así ya no depende del archivo de
  `environment.d`, que sigue siendo inofensivo.
- `config/lilith/startup.sh`: pasa las dos variables al gestor de systemd y a la activación
  D-Bus.

Se mantienen el gestor de cursores de Lilith, el cursor por hardware, los cursores propios de
las apps y los juegos que ocultan el puntero. No hay sondeos, temporizadores ni recargas. Que
algunos cursores midan 30–48 px a tamaño 40 es diseño del tema (tamaños nominales distintos por
cursor), igual en todos los programas.

## Causa raíz demostrada

Lilith elegía bien la `wl_surface`. El error ocurría después, dentro de Xwayland rootless 24.1.15:

1. Xwayland convierte la posición local del puntero en un punto raíz X sumando el origen X
   de la ventana enfocada (`pointer_handle_enter`, `dispatch_absolute_motion`).
2. Limita ese punto a la pantalla X, que mide lo mismo que el layout (1920×1080).
3. `xwl_xy_to_window` → `XYToWindow` entrega el evento a la ventana X que está más arriba
   en el apilamiento X global en ese punto, no a la ventana que Lilith eligió.

Lilith deja los orígenes X donde se configuraron por última vez (D21). Pan, zoom, empujes,
inercia y arrastres no los actualizan. wlroots 0.19.3 reordena el apilamiento X según la
escena (`scene_node_update` → `restack_xwayland_surface`) y supone que posición X = posición
en escena. Con el lienzo de Lilith eso no se cumple. Una ventana dibujada en otro sitio podía
cubrir el punto raíz en X y quedarse con el clic.

Evidencia en la sesión real (solo lectura, `xpick tree` en `:1`): RustCord estaba en X
335,90 1410×840, arriba del todo, y Steam en 242,114 1435×852. Se solapaban un 97 % en X
aunque en pantalla estaban lejos una de otra. Con zoom ≠ 1, cada commit de RustCord provoca
dos actualizaciones de escena (wlroots restaura el tamaño nativo y Lilith reproyecta). Cada una
puede volver a subir RustCord en X si no hay otra ventana X por encima dentro de su caja.
Coincide con los vídeos (lienzo alejado, RustCord y Steam en pantalla), aunque los fotogramas
no muestran a quién llegó cada clic. El sandbox lo reproduce: T5 a zoom 0,75 falla en +34.

Hay un segundo mecanismo independiente. Si el origen X deja el punto fuera de la pantalla X,
Xwayland lo limita al borde y el clic llega a otra coordenada o a otra ventana. Una ventana
con origen X 1504 dibujada en x=500 recibía en x=415 un clic hecho en x=496.

## Por qué reapareció y relación con el fix de Astra

0029 (Astra, D21) corrigió el lado Wayland: proyección, regiones de entrada y cursor obsoleto.
No tocó la elección que hace Xwayland en espacio X y dejó los orígenes X obsoletos a propósito.
Upstream tampoco sincroniza esos orígenes al desplazar el lienzo.

Resultados de `test-pointer-routing.sh` por versión:

| Versión | Fallos | Detalle |
|---|---|---|
| +28 | 24/31 | También fallan los clics básicos (T2), que llegan en la posición antigua del cursor. Es el fallo que corrigió Astra. |
| +29 | 11/31 | Los 11 casos del lado X. |
| +32 a +34 | 11/31 | Los mismos 11 casos. |
| +35 | 0/31 | — |

+28 y +29 se compilaron sin la tecla de `moveover`, que no existía antes de 0031, así que su
T7 no es comparable. Ningún parche reciente rompió el fix de Astra. El síntoma visible es el
mismo, pero viene de la capa X, que nunca estuvo cubierta.

Se hace más frecuente con el uso real:
- Lienzo alejado y apps X que se animan, como RustCord: con zoom ≠ 1 cada commit reordena X.
- Física (0030–0033): mueve ventanas con `canvas_move_window` sin configurar X. En el sandbox,
  una ventana empujada al aparecer quedó dibujada en -199 con origen X 104.

No se midió cuánto contribuye cada factor en la sesión real.

## Cambio

`compositor/lilith/patches/0035-xwayland-keep-x-picking-on-the-window-under-the-cursor.patch`,
solo `src/lilith.c`, +80 líneas, sin cambios en wlroots:

- `x11pointer()` (nuevo, `#ifdef XWAYLAND`). Se llama desde `pointerfocus()` cuando una
  ventana X gestionada recibe el puntero.
  - **Al entrar o al refrescar.** Si el punto raíz cae fuera de la pantalla X, la ventana se
    mueve lo justo para que quede en el borde: el mismo punto que daría el límite de
    Xwayland, así que el resultado no depende de qué socket lea Xwayland primero. Cada
    ventana X que se solape con ella en X pasa a su desplazamiento de lienzo respecto a ella.
    Bajo una ventana fullscreen, en cambio, sale de la pantalla X. Después se sube la ventana
    con `wlr_xwayland_surface_restack(ABOVE)`, que no hace nada si ya está arriba.
  - **Con movimiento.** Solo hace una comprobación O(1). Si el punto sale de la pantalla,
    encaja la ventana entera una vez y recoloca las que se solapan con ella.
- `resize()`: tras configurar una ventana X, `queue_pointer_refresh()`. Hace que un mapeo o
  un cambio de geometría bajo un puntero quieto pase por la misma comprobación.

Garantías:
- No cambia el foco del teclado.
- No mueve el origen de una ventana fullscreen, que sigue en 0,0 por 0034.
- No toca ventanas override-redirect.
- Con botones pulsados no mueve la ventana bajo el puntero. El grab implícito además
  mantiene el foco, así que no hay cruces.
- En `CurMove`/`CurResize` y con pointer lock no hay pasadas: `pointer_refresh` ya las omite,
  y el movimiento bloqueado no llega a `pointerfocus`.
- Durante un arrastre de datos Wayland, un cruce sí puede recolocar otras ventanas X.
- No hay asignaciones en el camino de entrada. Tras configurar una ventana X se encola el
  refresco existente: una fuente idle, como ya hacen otros caminos.
- Sin temporizadores ni hilos, y nada nuevo en reposo ni por commit. Durante animaciones de
  cámara, cada refresco existente recorre una vez la lista de clientes con comparaciones de
  enteros.
- Sin estado nuevo ni listeners nuevos, así que no hay nada que pueda quedar obsoleto.

Áreas protegidas, comprobadas después del cambio:
- Parches 0001–0033 sin cambios en git.
- 0034 reaplicado sobre +33 da un árbol idéntico al probado.
- `config.h`, `config/*.h` y las teclas sin cambios.
- Árbol de wlroots = 0.19.3 + `compositor/wlroots/patches/0001` exacto.
- `libwlroots-0.19.so` `4b6e2747…`, sin cambios desde el 12 de diciembre.
- El diff solo toca `pointerfocus()` y `resize()` y añade `x11pointer()`. No modifica el código
  de frame pacing, sincronización, scanout, NVIDIA, Vulkan, Gaming Mode, física, cámara ni
  fullscreen.

## Pruebas y resultados

Todo se ejecutó en el sandbox headless, sin GPU real, con Xwayland 24.1.15 y una salida
1920×1080. No se tocó la sesión gráfica ni cuentas reales, y no se abrieron RustCord ni Steam.

- **Nueva `scripts/lilith/test-pointer-routing.sh PREFIX`.** Usa el nuevo cliente
  `tests/lilith/clients/xpick` (Rust, Xlib), que imprime los eventos que X entrega a cada
  ventana, y verifica quién recibe cada pulsación y en qué coordenada local. Son 31
  comprobaciones:
  - T1: ventana que mapea con el puntero quieto.
  - T2: izquierdo, derecho y rueda en cada ventana, y 10 alternancias rápidas.
  - T3: foco movido con `lilithctl focus`, como Super+D.
  - T4: la cámara mueve otra ventana bajo el puntero quieto.
  - T5: zoom 0,5 y 0,75 con la otra ventana haciendo commit cada 20 ms.
  - T6: fullscreen X con otra ventana fuera de pantalla haciendo commits, y vuelta al lienzo.
  - T7: solape parcial con Super+Ctrl+arrastre.
  - T8: cierre de la ventana bajo el puntero.
  - T9: origen X fuera de la pantalla X, y ausencia de configures X por el movimiento.
  - T10: 200 saltos de cámara con clics.
  - T11: CPU en reposo.

  | Binario | Correctas | Fallos |
  |---|---|---|
  | +34 instalada (`6daa315f…`) | 20/31 | 11: T1, T3, T4, T5 a zoom 0,75 (×2), T6 vuelta, T7, T8, T9 (×2), T10 |
  | +35 | 31/31 | — |

  En +34 los clics iban a la otra ventana, a ninguna o a x=415 en lugar de 496.
- **Suites existentes sobre el candidato +35:**

  | Suite | Resultado |
  |---|---|
  | `test-canvas` | pasa |
  | `test-fullscreen` (T1–T12: lock, confine, grabs X11, latencia y teclado) | pasa |
  | `test-physics` (20 escenarios) | pasa |
  | `test-inertia` | pasa |
  | `test-pointer-routing` | pasa |
  | `test-fullscreen-navigation` (Wayland y x11) | falla en el primer paso, igual con +34 sin cambios |

  Registros en `build/pointer-routing-0035/evidence/` (ignorado).

  En `test-fullscreen-navigation`, `camera -1600 0` espera x=-1600 y la cámara queda en
  -1601. Es un fallo previo del test o de 0034, ajeno a este cambio, y no se investigó más.
- **ASan + UBSan + LSan**, compilación aislada en el scratchpad, nunca instalada.
  `test-pointer-routing` y `test-canvas` pasan sin informes de ASan ni de UBSan. LSan solo
  muestra asignaciones únicas de arranque: EGL/DRI de Mesa y `xconnect_start`/
  `xwaylandready` de 0026. Ninguna pila pasa por el código de ruteo. Totales: 124 185 bytes en
  `test-pointer-routing` y 124 121 en `test-canvas`, que no crea ventanas X.
- La serie 0001–0035 se aplica limpia sobre `4acbf28` con el mismo procedimiento que
  `build.sh`. Compila sin advertencias nuevas (13 antes y 13 después). Las suites, las medidas
  y la pasada final de `test-pointer-routing` usan el binario candidato. ASan se compiló desde
  la misma fuente.

## Memoria y CPU

Medido con `/proc/PID` del compositor en el sandbox, en ticks de 10 ms. Dos pasadas por versión.

| Medida | +34 | +35 |
|---|---|---|
| RSS antes → después de 200 saltos de cámara y 20 clics | sin cambio (62 740 y 63 204 KiB) | sin cambio (63 204 y 62 788 KiB) |
| CPU de esa carga | 14 y 11 ticks | 12 y 12 ticks |
| Configures X vistos por los clientes | 380 | 380 |
| CPU en reposo, 3 s a zoom 0,5, una ventana X haciendo commit cada 20 ms y el puntero quieto sobre otra | 3 y 2 ticks | 3 y 2 ticks |
| Configures X por movimiento dentro de una ventana ya encajada | 0 | 0 |

Movimiento relativo a 1 ms sobre una ventana X (`evidence/motion.sh`), 4 tandas de 2500
eventos en dos pasadas por versión:
- +34: 8, 9, 6, 7 y 7, 8, 7, 7 ticks.
- +35: 7, 9, 6, 7 y 6, 9, 6, 6 ticks.
- Sin diferencia medible. El cliente vio 7 configures X en cada versión.

`test-fullscreen` T10, latencia commit→present de un juego a 40 fps:
- +34: media 0,97 ms, p90 1,07.
- +35: media 0,99 ms, p90 1,09.
- Ambas con 0 descartes y 2 commits en 2 s de reposo. Una pasada cada una.

Bajo ASan el RSS crece durante la carga por la cuarentena de ASan. No es representativo.
Esto no mide latencia de pantalla ni scanout físico.

## Pruebas pendientes en el escritorio real

Tras activar +38, aplicar el cursor e iniciar Lilith de nuevo. Sin acciones en cuentas ni
llamadas de voz:
- Steam y RustCord con el lienzo alejado: menús y tooltips de una app sobre la otra, y clics
  justo después.
- Arrastrar un enlace o archivo de una app X a otra, también con zoom alejado.
- Mover el ratón dentro de una ventana parcialmente fuera de pantalla, parar y hacer clic.
- Cursor en RustCord y Steam sobre botones, texto, enlaces y bordes de redimensionado. Comprobarlo
  cambiando de app, moviendo la cámara, con zoom y al entrar y salir de pantalla completa.
- Juegos con pointer lock o puntero oculto, y salir y volver a fullscreen con flechas y Super+Tab.
- El greeter de SDDM usa su propia configuración de sistema (`/etc/sddm.conf`, requiere sudo) y
  no se tocó. Las apps de la sesión heredan el cursor de `session.sh`.

## Límites de +35 (13 de diciembre), resueltos por +36

Carrera de un evento en el ajuste, arrastres X→X y menús override-redirect de otra app: ver la
sección del 14 de diciembre.

## Activación y vuelta atrás

Nada de esto reinicia la sesión. El compositor en marcha conserva su binario: el candidato se
carga en el próximo inicio de Lilith. Usa solo el `switch` de +38 (no encadenes paquetes):

```bash
cd ~/Projects/dotfiles-lilith/build/window-glitch-0038
sha256sum -c SHA256SUMS
./switch activate   # +35 instalada → +38 (incluye 0036, 0037 y 0038)
./switch rollback   # +38 → +35
```

Cursor (efecto en el próximo inicio de sesión):

```bash
cd ~/Projects/dotfiles-lilith
scripts/cursor-theme.sh          # reutiliza el tema instalado y lo completa
./deploy.sh --apply -c lilith    # session.sh y startup.sh
```

Para deshacer el cursor, borra los enlaces que listó el script en
`~/.local/share/icons/hand-of-evil/cursors` y `~/.local/share/icons/default/index.theme`.

`switch` solo sustituye `~/.local/opt/lilith/bin/lilith` de forma atómica:
- Se niega si el binario instalado no es el esperado, o si `libwlroots-0.19.so` cambió.
- No toca `lilith.prev`, la sesión ni las bibliotecas.

`build/pointer-routing-0036` conserva el binario y la evidencia de 0036, sin `switch`.
Sin paquete, `scripts/lilith/build.sh lilith` compila la serie 0001–0038 e instala, dejando la
anterior en `lilith.prev`; `scripts/lilith/build.sh rollback` la restaura.
