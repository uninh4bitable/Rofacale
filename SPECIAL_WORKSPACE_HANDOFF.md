# RustCord especial en Lilith · 14 dic 2026
Terminado en dotfiles-lilith migration/lilith 4d959ec + cambios locales previos incluidos
0034–36. Base reconstruida desde ~/.local/src/lilith-stack/lilith-upstream 4acbf28 + 36.
lilith-build está desfasado. Binario instalado y en ejecución +35 (2ec88fb1), sin cambios.
Graphify explain, AGENTS y handoffs de fullscreen, input y gaming contrastados con la serie.
Confirmados vía pacman, desktop, /proc, IPC y xprop: /usr/bin/rustcord 0.4.48-1, Exec y
app_id rustcord, WM_CLASS "", "rustcord" en XWayland. Tema activo hand-of-evil 40.

## Implementación
0037-rustcord-special.patch contiene src/special.h, integración lilith.c, client.h, ipc.h y Makefile.
Config config_keys.h y config_animation.h, ayuda assets/keybinds/lilith.json, packages.tsv,
docs/LILITH.md y DECISIONS D28. Super+D lanza directamente una vez y alterna el destino
pendiente. Map antes del canvas. La lista especial usa los árboles reales sobre FS, fuera de
clients/fstack. Sin suspensión. El juego sigue presentado y la selección subyacente se conserva.
Super+Shift+1 transfiere e invierte la proyección, en otro caso guarda la vista. Glide y snaps
en coordenadas de salida. Cortes temporales de paleta de 174/116 ms, specialglitch y animations.
X oculto fuera de pantalla con sus menús. ConfigureNotify evita el origen viejo al mostrar.
En cruce con fullscreen X se espera EnterNotify antes de botones, sin revocar grabs X.

## Evidencia
build/special-0037 con fuentes base/work, registros evidence y entrega +37 6ca6a5a7.
Serie limpia, 13 avisos previos, hashes 0001–36 y biblioteca wlroots intactos. Probado switch
en HOME temporal. scripts/lilith/test-special.sh con prefijo absoluto y argumento x11 o wayland
pasa en la entrega con stubs privados. Comprueba triple tecla, fullscreen nativo, lock, X11
EWMH, clic inmóvil, menú, grab, zoom 0.5, arrastre, inercia, resize, bookmark, transferencia,
crash, relanzamiento oculto y reversión. Pasaron canvas, inercia, 20 físicas, pointer routing
y diagnósticos T1–12 en iteraciones de +37. Navegación falla camera -1600 en +36 y +37 con
foot de ancho impar 703. Pasa íntegra con foot 800x600 sin ajuste por celdas (nav/bin).
En test de 150 ciclos +37 con xpick oculto, 3 s finales sin más commits ni ticks CPU, RSS
estable y fd 55→52, direct_scanout=1 headless. +36 sin xpick también sin commits ni ticks.
ASan/UBSan en ambos modos antes del último ajuste de unmap. LSan 64 B en xconnect_start
preexistente. XWM puede registrar BadWindow al matar xpick. No se garantiza ausencia de fugas.

## Activación y riesgos
Desde el worktree, comprobar (cd build/special-0037 && sha256sum -c SHA256SUMS).
build/special-0037/switch activate prepara +37 para el próximo login. Mismo comando con
rollback para volver a +35. No encadenar switch de paquetes diferentes. No tocar deps.
Cambios de ayuda opcionales vía despliegue revisado de mugen-shell. Cursor previo según D27.
No se ejecutó el cliente real ni juegos. Pendiente probar voz, tray sin superficie, DND real,
monitores físicos, 144 Hz, scanout y NVIDIA. Un juego con XGrabPointer explícito persistente
debe soltarlo para poder hacer clic en otra app X. El cruce de foco puede generar movimiento
de entrada en X. Quedan los límites de 0036 para la primera entrada X ordinaria y menús sin dueño.

## Entrega conjunta posterior
El candidato definitivo es +38 (6002f1a6) en build/window-glitch-0038 con 0037 intacto.
Usar ese único switch desde +35. Ver WINDOW_GLITCH_ANIMATION_HANDOFF.md. Se repitieron
ambos test-special, ASan/UBSan, 150 ciclos y suites de regresión con la compilación final.
