# Lilith · Cyberpsychosis V3 · 14 dic 2026

Base dotfiles-lilith migration/lilith 4d959ec con cambios locales. Estado vigente +41
en build/spawn-v3-0041, instalado +39. Usar solo el switch de este directorio.
Ver también SPAWN_REGION_HANDOFF.md para el selector y su prueba independiente.

## Implementación y pruebas

+41 c9e5ccd7 se reconstruyó desde upstream 4acbf28 con los parches sin tolerancia de contexto
y configuración del repositorio. Se conservan +39 cfd20e38 y ambas variantes parciales.
0040 se probó primero. 0041 es independiente y solo cambia window_glitch.h y una wlr_fbox
por CloseNode. Mismo límite de 256 nodos y mismo ciclo de vida que +39. Se conserva el
zoom de cámara y se elimina la contracción por fragmento y la atracción al centro.
21 filas irregulares, desplazamiento en dos ejes, corrupción UV, ecos estrechos y borrado
local desde bordes alternos. 320/370 ms. La textura, el acento y la ruta de entrada
son los de Lilith. Sin otro motor, temporizador ni render pass.

Las capturas consecutivas de los tres vídeos y la terminal de prueba están en evidence.
La primera iteración mantuvo el plano pero el cierre fue débil. Se reforzaron el segundo
impulso, los cortes centrales y las estelas verticales. Revisar baseline, first, second,
final y green. test-window-plane.sh fallaba en +39. En V3 comprueba los extremos, tamaños
de apertura y cuatro direcciones en 51 momentos. Pico de |dx|+|dy| de la muestra fija
de 1000×700, 234 al abrir y 411 al cerrar. No mide la intensidad percibida.

Pasan las 12 suites de evidence/results con Wayland, X11, paleta verde/violeta, Game Mode,
cierre interrumpido, 14 casos de puntero, popups, 20 físicas, RustCord, inercia y fullscreen.
Navegación con foot de prueba a 800×600, misma salvedad de ancho 703 que en +39.
T1 tras captura dio direct_scanout=0 y T7 dio 1 en headless. Se verificaron los hashes
0001–0039, wlroots y el ejecutable instalado. Renombrar el campo del ticket XDG eliminó
un falso positivo del validador. El contenido cargable tras excluir el ID de compilación
fue idéntico al probado. Los cuatro cambios de versión se ejercitaron en HOME temporal.

En salida aislada i915, una serie de 12 ciclos completos dio 58 ticks de CPU y 249 ms
de render acumulados en +39 frente a 68 y 273 ms en +41. Ambos pasaron de commit 2 a
506 y terminaron con 34 descriptores. En 3 s sin ventanas los dos mantuvieron constantes
los ticks, el contador de render y los commits. Ver evidence/measure39 y measure41.
En 2.000 desconexiones, tras cada lote de 100 había cero transiciones, nodos y buffers.
RSS inicial 15.349 páginas, tras 100 15.829, al final 16.050. Últimos 3 s sin nuevos
commits ni ticks. El máximo residente por cliente i915 fue variable y acabó en 58.240 KiB.
Estos contadores no demuestran ausencia de fugas. ASan/UBSan con Pixman en selector, capa
especial, animaciones y 200 ciclos sin errores de acceso observados. LSan sigue detectando
64 B de xconnect_start al terminar sesiones XWayland, también en +39. No tocar ese código
desde estos parches. Pendiente prueba real con Zen, juegos, NVIDIA, VRAM y 144 Hz.

Validación de entrega. make validate dio cero fallos, 45 pruebas nativas y un aviso
de antigüedad del índice QML. Se regeneró el índice con make graph-update incremental
(14 de 157 archivos). El extractor sigue sin interpretar la macro de config_keys.h
en la línea 74 ni los datos de config_appearance.h. El compilador aceptó los dos.
Sin despliegue de dotfiles. En evidence/smoke-* están las pruebas finales de las dos
funciones sobre el binario c9e5ccd7. El ejecutable de la sesión sigue en cfd20e38.
Para reproducir la compilación usar la serie de compositor/lilith/patches en orden
y copiar config.h y config/*.h del repositorio antes del make. Árbol final ya
verificado en build/spawn-v3-0041/rebuilt.5IbR/up.

## Activación segura
Desde dotfiles-lilith, entrar en `build/spawn-v3-0041` y ejecutar `sha256sum -c SHA256SUMS`.
`./switch activate` prepara ambos cambios para el próximo inicio. `./switch region-only`
vuelve a la animación V2 conservando Spawn Region. `./switch glitch-only` ofrece V3
sobre +39 con los atajos anteriores. `./switch rollback` restaura +39 exacto. Verificación
de wlroots y de ejecutable conocido, copia atómica. No reinicia la sesión.
`comparacion.mp4` usa capturas reales de foot muestreadas para 30 fps y cámara lenta.
No usar su cadencia como medición del compositor.

## Historial anterior
Los estados de instalación y procedimientos que siguen pertenecen a entregas previas.

# Lilith · Cyberpsychosis Glitch V2 · 14 dic 2026

Candidato +39 compilado y verificado en dotfiles-lilith, migration/lilith 4d959ec con
cambios locales. Instalación +38 comprobada por hash (6002f1a6). Sin reiniciar ni desplegar.
B es la ruta absoluta de build/window-glitch-0039, con bin/lilith cfd20e38, previous/lilith
+38, fuentes base/work y registros en evidence/. No usar el switch de +38 para activar V2.

## Activación y vuelta a las animaciones anteriores

Desde el repo, (cd build/window-glitch-0039 && sha256sum -c SHA256SUMS).
build/window-glitch-0039/switch activate prepara +39 para el próximo inicio de Lilith.
build/window-glitch-0039/switch rollback restaura +38. Solo cambia el ejecutable y comprueba
el anterior. Probadas ambas direcciones en HOME temporal. No se modifica wlroots.

## Implementación y evolución visual

Se revisaron localmente ambos vídeos. Sobre los 10 s de la grabación la terminal apenas
tiene contenido. Sobre los 5 s de la referencia se ven cortes superpuestos y repeticiones.
Parche 0039-window-glitch-v2.patch sobre 0001–38, limitado a dos estructuras de animación
en src/lilith.c y la evolución de src/window_glitch.h. CloseAnim en C, sin shader, FFI,
backend, framebuffer o reloj nuevos. wlroots 0.19 devuelve la misma textura del cliente.
Las 18 filas se subdividen en 60 regiones desiguales con fallas verticales compartidas.
Una semilla estable por transición altera cortes y tiempos. Precuenta bordes y superficies
hijas antes de gastar el resto de 256 nodos en repeticiones y máscaras. Recortes UV fijos.
PalAccent y sus variantes claras premultiplicadas, sin PalUrgent ni constantes RGB.
config_animation.h usa 320 ms al abrir y 370 ms al cerrar. Se conservan windowglitch,
windowglitchintensity y el control de Gaming Mode. RustCord y su specialglitch siguen aparte.
Primera prueba roja en +38. Primera versión verde en +39. Tras revisar evidence/first se
mantuvo más contenido hasta la escalada y se añadieron ecos escalonados, columnas alargadas
y colapso hacia el centro. evidence/second y green2 muestran la iteración. evidence/final
contiene capturas definitivas de foot. comparacion.mp4 recompone muestras headless de
+38 y +39 a 30 fps, velocidad aproximada y repetición a 1/3. No mide la tasa del monitor.

## Pruebas y límites

- Parches desde upstream 4acbf28 con fuzz 0 y 13 avisos previos. Comparados hashes de
  0001–38, parche y biblioteca wlroots. Fuentes protegidas intactas. make validate sin fallos,
  45 tests Rust y aviso previo de fecha QML. make graph-update incremental de 8 archivos.
- scripts/lilith/test-window-glitch.sh "$B" ×3 pasa. Verifica color interior con dos temas
  tras reload-colors, cancelación inmediata, apertura simultánea, interrupción, foco inmóvil
  y clic X11 con zoom. test-special.sh en ambos protocolos, canvas, inercia, 20 físicas,
  pointer-routing T1–14 y navegación con el wrapper de foot 800x600 por el límite previo
  de ancho impar. Fullscreen T1–12 en /tmp. T1 tras captura sigue marcando scanout 0.
  T7 y st39 tras 150 ciclos especiales indican 1 en headless.
- 12 aperturas y cierres completos por versión en sesión aislada Intel i915, plock 800×600.
  evidence/measure38 y measure39. CPU del compositor 13 y 61 ticks (100 Hz), 432 y 504
  commits respectivamente. Contador de motor render del cliente DRM observado +157 y
  +276 ms. Efecto más caro y prolongado. Tres segundos finales sin cambios en ticks,
  commits o contador GPU en ambas versiones. No extrapolar a 144 Hz ni a VRAM NVIDIA.
- scripts/lilith/test-window-cycles.sh "$B" 20 fuerza 2000 conexiones y desconexiones
  inmediatas. evidence/cycles38 y cycles. Con muchas transiciones solapadas los ticks de
  CPU aumentaron de 801 a 5578. Las dos pruebas se ejecutaron bajo cargas concurrentes
  diferentes. V2 mantuvo 34 fd y cero nodos, efectos y referencias de franjas al acabar
  cada lote de 100. RSS inicial/final 15256/16035 páginas de 4 KiB. Los últimos 400
  ciclos terminaron en 16035 páginas. Máximo por cliente DRM residente final 58240 KiB
  frente a 62152 KiB en +38. No indica memoria exclusiva del efecto. Sin commits ni ticks
  CPU o GPU nuevos en los 3 s finales.
- ASan/UBSan en Pixman con global, 200 cierres y ambas variantes especiales. Sin fallos
  de acceso detectados. LSan repite los 64 B previos en xconnect_start con XWayland.
  No se prueba ausencia absoluta de fugas. Pendiente probar en la GTX 1650 a 144 Hz,
  juegos reales y varias ventanas pesadas simultáneas. Si se necesita reducir coste en
  ráfagas, perfilar el cálculo de visibilidad de los subárboles durante los solapamientos.
- Documentación en docs/LILITH.md, docs/DECISIONS.md D30 y PROGRESS.md. Fuentes en work
  ya definitivas. Para regenerar usar bash "$B/patch" y bash "$B/finalize" con las variables
  de +38 descritas abajo, cambiando A a $R/build/window-glitch-0038 y B a la carpeta +39.
  Los scripts privados assemble, tune y polish pertenecen a iteraciones, no a la entrega.

---

# Histórico de +38 · 14 dic 2026
Completado tras SPECIAL_WORKSPACE_HANDOFF.md. dotfiles-lilith migration/lilith 4d959ec
con los cambios locales originales. Base 4acbf28 + 0001–37. Candidato conjunto
build/window-glitch-0038/bin/lilith (6002f1a6). Instalado +35 intacto. Sin reiniciar sesión.

## Integración
0038-window-glitch.patch modifica Makefile, src/lilith.c, ipc.h y añade window_glitch.h.
config_animation.h controla windowglitch, windowglitchintensity (1, rango 0–1.6),
openduration y closeduration (0.310/0.235 s). specialglitch es independiente.
docs/LILITH.md, docs/DECISIONS.md D29 y PROGRESS.md. El IPC animations off de Gaming Mode
vacía las transiciones y evita iniciarlas. El efecto especial conserva sus 174/116 ms.
Reutiliza CloseAnim y el mismo compositor en C. 18 franjas asimétricas comparten textura,
con bordes de la paleta. Límite de 256 nodos. Sin shader, captura, backend, FFI ni reloj nuevo.
Un frame_done inicial permite a foot sustituir su buffer vacío. Unmap durante apertura
desvincula el cliente y el listener y conserva las franjas hasta destruir el árbol.
Un test con dos clientes reveló que setmon elevaba al de abajo al cerrar el de arriba.
Corregido el orden en unmap, la pareja press/release y la restauración con puntero quieto.

## Verificación
B es la ruta absoluta de build/window-glitch-0038. En scripts/lilith ejecutar
test-window-glitch.sh "$B", test-window-cycles.sh "$B" 20 y test-special.sh "$B" x11
o wayland. Resultados en evidence/final-*, san-*, st38 y *.log. Capturas de desarrollo
en evidence/frames/o2.png, c3.png y steady.png. Serie limpia con patch --fuzz=0,
13 avisos previos, switch probado en HOME temporal. Hash de 0001–37, biblioteca y parche
wlroots intactos. Sin cambios en inertia.h, rendermon, retryframe, outputsample, focusdir,
fullscreen_restack, constraintrefresh ni funciones de cursor frente a +36.
Pasan Wayland, X11 a zoom 0.55 (±1 px), aperturas simultáneas, interrupción, Game Mode,
bloqueo del clic al cerrar, restauración de foco, las dos variantes de RustCord, canvas,
inercia, 20 físicas y T1–14 de pointer routing. Navegación completa con foot 800x600,
ver limitación de 703 px en el otro handoff. T1–12 fullscreen completados en ruta corta
de /tmp. T1 tras captura dio direct_scanout=0 como en +37. T7 y st38 dieron 1 en headless.
En st38, 150 ciclos de overlay, último intervalo de 3 s sin ticks ni commits extra, 55→52 fd.
2000 conexiones Wayland con cierre inmediato. En cada lote de 100, cero animaciones,
nodos y referencias de franjas. 34 fd constantes, RSS 15361→15457 páginas (+384 KiB).
3 s finales sin commits ni ticks en +38 y control +37 (100 ciclos, RSS 15287 páginas al final).
ASan/UBSan Pixman con ambos especiales, global y 200 desconexiones. Sin fallos de acceso
observados. LSan informa 64 B de xconnect_start por sesión con XWayland, ya documentado.
El cierre forzado de xpick puede registrar X BadWindow. No medido en juegos, RustCord real,
hotplug, NVIDIA, 144 Hz ni VRAM. Quickshell avisa de Qt 6.12.0 frente a 6.12.1.
make validate-fast y make validate sin fallos, 45 tests nativos. make graph-update incremental
(23 archivos cambiados). El extractor no resuelve SHCMD de config_keys.h:74 ni los defines
de config_animation.h. Compilación correcta. El aviso de fecha QML persiste por write_if_changed,
que conserva el índice idéntico. make diff C=mugen-shell incluye archivos locales ajenos.

## Activación y rollback
Desde el repo, (cd build/window-glitch-0038 && sha256sum -c SHA256SUMS).
build/window-glitch-0038/switch activate prepara +38 con +36 y +37 para el próximo inicio.
build/window-glitch-0038/switch rollback restaura +35. No encadenar otros switch.
Sin despliegue masivo. La ayuda opcional de atajos está en assets/keybinds/lilith.json.
Para iterar usar work frente a base, regenerar bash "$B/patch" y bash "$B/finalize" con
R=$PWD, A=$R/build/special-0037, W=$B/work, S=$HOME/.local/src/lilith-stack,
O=$HOME/.local/opt/lilith y PKG_CONFIG_PATH=$O/lib/pkgconfig:$O/share/pkgconfig exportados.
Los scripts privados run, integrate, refine y shield en build son versiones intermedias.

