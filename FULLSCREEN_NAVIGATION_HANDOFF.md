# Lilith · navegación con fullscreen persistente

13 de diciembre de 2026 · `migration/lilith` en `~/Projects/dotfiles-lilith` · base
`4d959ec`, upstream `4acbf28` + 33. **+34 preparada, sin instalar.** El antiguo
`COLLISION_HANDOFF.md` se trasladó a `local/handoff/lilith-window-physics.md`.
El otro antecedente es `local/handoff/lilith-nvidia-judder.md`. Ver D18–D24.

## Diagnóstico y cambio

En +33, `Super+Left` dejó el teclado y el lock en el juego. `Super+1` sí llegó a
`x=-1600`, pero detrás del juego. Mapear otra terminal provocó un configure
`fullscreen=false` a 800×600. El despacho de teclas funcionaba.

- `compositor/lilith/patches/0034-fullscreen-persistent-canvas-navigation.patch`
  modifica `src/lilith.c` y `src/ipc.h`. `focusdir` bloqueaba el origen fullscreen y
  puntuaba la caja del monitor. Ahora usa `prev` para origen y destino fullscreen,
  conservando `prim + 2 * perp`. `canvas_translate` ya desplaza esa caja. Se conserva
  el anclaje inicial o previo incluso al repetir una petición fullscreen.
- `mapnotify` deja de sacar a otras ventanas de fullscreen. `fullscreen_restack`
  habilita solo la escena fullscreen superior en su salida. Bajarla a la capa normal
  permitía que capturase el ratón en los huecos. La superficie sigue mapeada, sin
  cambiar tamaño salvo que haya cambiado la caja de la salida. Al cambiar visibilidad
  se revisan los inhibidores. `focusclient` suelta la captura implícita al cruzar
  fullscreen. Los listeners existentes restauran las restricciones. La cámara anima
  el regreso al canvas y centra sin animación bajo el juego al volver con flechas.
- `Super+1…9` sigue usando `lilithctl mark go` y `camera-goto`. Son coordenadas,
  zoom y salida. Al cruzar fullscreen en la salida seleccionada, `camera_focus`
  usa la primera caja que cubre el centro de destino en orden de foco. Si está vacío
  libera el juego y las flechas parten del centro. Una ranura sin guardar conserva
  su aviso. Los saltos entre ventanas normales mantienen la semántica anterior.
- `config/quickshell/mugen-shell/windows/Bar.qml` distingue `fullscreen_presented`
  de `fullscreen` para la barra y el fondo. Es compatible con +33.
  Pruebas en `scripts/lilith/test-fullscreen-navigation.sh` y
  `tests/lilith/clients/{vinput,plock}/src/main.rs`.

## Evidencia y límites

- Compilación limpia de la serie con XWayland y RUNPATH al prefijo instalado.
  Sin advertencias nuevas. SHA-256 sin cambios para 0001–0033, configuración,
  wlroots 0.19.3, parche 0001 de syncobj, fuente de espera y biblioteca instalada.
  Se conservaron `rendermon`, reintentos, muestreo, política de scanout, física,
  teclas, modos de juego y los cambios locales de inercia. No se encontró una
  implementación de RustCord en esta rama para probarla.
- El entorno deniega `bind` y no tiene GPU. Se ejecutó Lilith headless con Pixman,
  sin XWayland, en una compilación de prueba con pares de descriptores heredados
  para Wayland e IPC y transporte adaptado en los clientes. Estos auxiliares
  temporales no forman parte del parche ni del ejecutable de entrega.
- Pasaron las cuatro direcciones, marcadores 1/2/3, escritura en foot, zoom,
  dos fullscreen, cierre durante un salto, destino vacío, botón mantenido,
  lock y movimiento relativo. En 120 pulsaciones rápidas el cliente conservó
  `fullscreen=true` y 1920×1080 desde la entrada. Se verificaron también una capa
  Quickshell con teclado, inhibición al ocultar y cambio de salida virtual a 1600×900.
- Pasaron canvas, inercia, 20 escenarios de físicas, `monitors`, `region` y 12 tests
  de lilithctl. ASan/UBSan en navegación e inercia con LeakSanitizer desactivado.
  Se ejecutaron los diagnósticos T1–T7, T10 y T11 sin la shell completa. QtTest aislado
  comprobó los bindings de barra con juego visible, oculto y compositor anterior.
- Dos pasadas por versión, plock a 40 fps en Pixman. Medias commit→present de
  0,09/0,11 ms en +33 y 0,09/0,10 ms en +34. Cero descartes y cero commits en
  2 s de reposo. No miden latencia de pantalla ni scanout físico.
- `make validate` terminó sin errores. Avisó de permisos de sockets de systemd y
  fechas del índice QML. El índice regenerado coincide byte a byte con el guardado.
  `make test` dio 110 aciertos y un fallo reproducido en +33 limpio. El caso 01
  espera 0644 para `game-mode.sh`, ejecutable desde `a23597c`. Se dejó intacto.
- Registros locales en `build/fullscreen-navigation-0034/evidence/`. La comparación
  confirmó 49 archivos protegidos y 227 funciones de C sin cambios.

## Activación y vuelta atrás

Desde el worktree de Lilith, con la sesión de Lilith cerrada por el usuario.
El paquete local ignorado `build/fullscreen-navigation-0034` incluye el candidato
`6daa315f…`, el +33 instalado `4f5e5025…` y ambas versiones de Bar.qml. Se probó
el intercambio atómico, el rollback y el rechazo de otro binario en un HOME temporal.

```bash
cd ~/Projects/dotfiles-lilith
B=build/fullscreen-navigation-0034
(cd "$B" && sha256sum -c SHA256SUMS)
make diff C=mugen-shell
# Si el único UPDATE es windows/Bar.qml, desplegar sin --prune y guardar el ID.
./deploy.sh --apply -c mugen-shell
"$B/switch" activate
```

Para revertir desde el mismo directorio, usar el ID del despliegue de la barra.

```bash
build/fullscreen-navigation-0034/switch rollback
./rollback.sh --restore "$ID" --only "$HOME/.config/quickshell/mugen-shell/windows/Bar.qml" --apply
```

El intercambio conserva `lilith.prev` (+32). Si falta el paquete, reconstruir la serie
en un prefijo privado según `docs/LILITH.md` con las dependencias existentes.
No ejecutar `build.sh deps` ni `all`.

Antes de activar, en un entorno con sockets locales disponibles, ejecutar
`scripts/lilith/test-fullscreen-navigation.sh "$PWD/build/fullscreen-navigation-0034" x11`
y `scripts/lilith/test-fullscreen.sh "$PWD/build/fullscreen-navigation-0034"`.
Pendientes XWayland administrado EWMH, bloqueo de sesión con grab X11, shell completa,
CS2, Roblox, RDR2, Vulkan, 144 Hz, scanout y fluidez reales. Los X11 independientes
`override-redirect` siguen fuera de la lista espacial (D21). Un juego puede decidir
pausarse o minimizarse al perder activación.
