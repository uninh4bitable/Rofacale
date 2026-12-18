# Spawn Region · 14 dic 2026
dotfiles-lilith migration/lilith 4d959ec con cambios locales. +39 instalado cfd20e38
comprobado por hash. build/spawn-v3-0041 contiene previous/lilith, base/work desde +39,
hashes protegidos y evidence. Baseline upstream 4acbf28. CurSpawnRegion y contorno
siguen presentes. 0005 puso spawninteractive a 0, el clic derecho en ClkRoot siguió
enlazado a termcmd. Super+Q es zen-browser. Referencias revisadas por secuencias locales.
El parche 0040 reutiliza la proyección y vincula el gesto al lanzamiento. Probado
en sandbox antes de 0041. Ambos parches están en dotfiles-lilith.

0040 terminado en compositor/lilith/patches, config_keys.h, config_appearance.h y ayuda
lilith.json. Vuelve a usar CurSpawnRegion, outline nativo de 1+1 px y paleta recargable.
Arrastrar primero o mantener Super tras Q/Return/N y arrastrar. Soltar Super sin dibujo
abre normalmente. Escape cancela. Lanzamiento vinculado a SID, X startup ID o XDG token
con vencimiento wlroots a 30 s. Sin identidad reenviada por una instancia ya abierta
no hay colocación forzada. Respeta hints y deja IPC place independiente.
El fallo se reprodujo en +39 y quedó corregido en +40 con scripts/lilith/test-spawn-region.sh con vinput, plock y xpick
aislados, 13 invocaciones, zoom 0.5 y 1, cámara desplazada, proyección, fallos, X11,
clic interno y competencia. evidence/region40 y selection.jpg. No se abrió Zen real.
Binario recuperable en variants/region. 0041 se puede aplicar por separado.

Revisión final. Un servidor foot separado confirmó que el token reenviado coloca
la ventana aunque no comparta SID. El primer configure era 0×0. Corregido y probado
con un rectángulo de 800×600 y primer configure de 792×592 más bordes. Outline bajo
fullscreen, special y bloqueo. En scripts/lilith ejecutar test-spawn-region.sh con
el prefijo absoluto build/spawn-v3-0041. REGION_EXPIRY_TEST=1 pasó 1.000 redibujos y caducidad real de un ticket fallido.
Ver evidence/spawn-region. También se probó con ASan/UBSan y Pixman.
En ese directorio verificar sha256sum -c SHA256SUMS. ./switch activate prepara +41,
./switch region-only prepara +40, ./switch glitch-only desactiva el selector y deja V3,
./switch rollback restaura +39. No depende de editar el prefijo activo durante pruebas.
La ayuda en assets/keybinds/lilith.json se revisa con make diff C=mugen-shell. No desplegada.

## Super + Z · revisión 0042
Grabación 09-48-20, 3,7–4,5 s y 9–16 s. SONE se abre centrado durante el gesto y
queda el contorno sin consumir. +41 instalado y ejecutado c9e5ccd7. XKB_KEY_z
aún usa spawn con RAISE. Pruebas y rollback en build/spawn-sone-0042.

Corregido en compositor/lilith/patches/0042-spawn-region-focus-or-start.patch
y config/config_keys.h. raiseapp comparte el gesto de spawnapp. El atajo normal
conserva RAISE. Con región se busca la ventana por app_id al completar el gesto.
Si existe se reutiliza su superficie, con límites del cliente y proyección del canvas.
Si no existe se usa el comando original y su ticket de lanzamiento.
Ver scripts/lilith/test-spawn-region.sh y tests/lilith/clients/vinput. Fallo reproducido
en +41 con geom=556,236 808x608 y outline=1. En +42 pasan ambos órdenes, cancelar,
lanzar, enfocar y recolocar con zoom 0,5 y cámara desplazada. SONE 0.23.0 real
en bwrap sin red, sin perfil de usuario ni acceso a la sesión gráfica activa. Una
sola invocación. Primero 1080×720 en (380,200), después 1000×700 en (110,95).
Ambas veces sin contorno ni ticket residual. Registros en evidence/{red,final,real-final}.

Desde build/spawn-sone-0042 verificar con sha256sum -c SHA256SUMS. El switch nuevo
prepara +42 (a9f7eefd) con ./switch activate y restaura +41 (c9e5ccd7) con
./switch rollback. Ambas rutas probadas en HOME temporal. No se cambió la sesión.
