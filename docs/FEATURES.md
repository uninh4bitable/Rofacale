# Local features

Features added or reworked locally on top of upstream Mugen Shell (see `UPSTREAM.md` for the file
list and upstream's own feature documentation for everything else). Paths are relative to
`config/quickshell/mugen-shell/`.

## Lilith session (raster style)
A second session on the Lilith infinite-canvas compositor, with Hyprland kept for recovery; the
same shell tree switches to the raster look of the reference rice there. Start/return, keys,
colour, wallpapers, measurements and limits: `docs/LILITH.md`; decisions D15–D17.

- Socket client `lib/Lilith.qml` (tags, windows, focus, placement, DPMS, palette, wallpaper,
  animations) and `lilithctl` (Rust, `native/lilithctl`) replace hyprctl on Lilith.
- `lib/Style.qml`: Gallant Raster Term, square 1 px-ruled opaque faces, no blur or glow; block
  digit clocks (`components/common/RasterDigits.qml`, lock screen, `clock-shell.qml`).
- One palette from the wallpaper's hue for the shell, Lilith, foot, cava, GTK/Qt and an ASCII-art
  wallpaper (stills rendered once, videos through `assets/shaders/raster-wallpaper.glsl`).
- Night Light through wlr-gamma-control in `mugen-display` when Lilith has no CTM protocol.

## Game Mode
`SUPER+G` or the bar button (`components/bar/right/GameModeButton.qml`) toggles
`scripts/game-mode.sh`, which writes `$XDG_RUNTIME_DIR/mugen-game-mode` and runs
`hyprctl reload config-only`. Hyprland then disables animations, blur and shadows
(`user-overrides.lua`), and the shell's `Motion` drops all durations to zero. `gamemoded`
(`~/.config/gamemode.ini`, governor `performance`) is separate and used by games via `gamemoderun`.

## Power profiles
Bar button + panel (`PowerProfileButton.qml`, `content/PowerProfileContent.qml`,
`content/SymbioteSelector.qml`) over `power-profiles-daemon` (Quickshell UPower service):
performance / balanced / power saver, with the morphing glyph and the symbiote selector described in
`DESIGN_SYSTEM.md` (its liquid takes the active theme's colour; crimson on a red wallpaper).

## Night Light and colour profiles
The bar's Night Light button (`components/bar/right/NightLightButton.qml`) and its panel
(`components/content/DisplayContent.qml`) front the native engine `mugen-display`
(`native/mugen-display`, Rust, user unit `mugen-display.service`). The engine owns the schedule,
the colour maths and `~/.config/mugen-shell/display.json`; the shell only shows its state over a
socket (`lib/DisplayBackend.qml`), so restarting the shell never changes the screen.

- **Night Light**: Off, Automatic (start/end times, default 19:00–06:00, crossing midnight, 20-minute
  fades) or On; intensity 0–100 % maps the white point from 6500 K to 2000 K. Right-clicking the
  button holds the opposite state until the next scheduled switch; the wheel changes intensity.
- **Profiles**: Natural, Adaptive (white point eases toward 5700 K through the evening), Vivid
  (vibrance: muted colours gain, skin tones and vivid colours are held back), Cinema, Gaming and
  Custom (white point, saturation, contrast, gamma, brightness). Night Light and the profile never
  stack warmth: the warmer of the two white points wins.
- **How it is drawn**: warmth, brightness and saturation up to 100 % go to the display hardware as
  a colour matrix (`hyprland-ctm-control-v1`); contrast, gamma and saturation above 100 % use a
  generated screen shader, which Game Mode can pause (`Pause shader effects in Game Mode`).
- **Survives**: wallpaper and theme changes, `hyprctl reload`, shell restarts, suspend and resume
  (realtime timer cancelled on clock jumps), timezone changes (`/etc/localtime` watched), output
  hotplug; the compositor resets the matrix to identity if the engine exits.
- **CLI**: `mugen-display status | toggle | hold on|off|release | set '<json patch>' | defaults |
  reset | retry`. `reset` is the emergency neutral: Off, no hold, Natural.

## Screen recorder and recording inventory
`components/managers/ScreenRecorderManager.qml` + `scripts/screen-recorder.py`: hardware-encoded
capture with `gpu-screen-recorder`, run in a transient user unit (`mugen-screenrec.service`) so a
recording survives Quickshell reloads; pause/resume, crash rescue of partial files, thumbnails via
ffmpeg. System audio / microphone toggles in settings (`screenRecorder.*`).
`content/RecordingGalleryContent.qml` lists `XDG_VIDEOS_DIR` with the screenshot inventory's cards
(`content/gallery/MediaGallery.qml`), play mark and length; deletion asks twice.

## App theme export
`components/managers/AppThemeExport.qml` + `scripts/apply-app-theme.py` carry the shell's resolved
palette to Thunar (scoped GTK 3 theme `MugenShell`), GTK menus/tooltips, folder icons (accent hue),
the screen-share picker (`~/.config/hypr/hyprtoolkit.conf`) and Legcord
(`scripts/legcord-theme.css`). Only takes over GTK/icon themes still set to Adwaita or its own names.
Legcord applies the palette live: the script rewrites a marked block of its Quick CSS, which Legcord
watches; the theme file itself is read only when its window loads. Legcord runs GPU-accelerated on
the Intel render node (autostart without `--disable-gpu`, its own *Hardware acceleration* on) and
scans for games every 15 s (*Scan interval* 15000): measured 2026-12-11, ~28 % → ~10 % CPU of one
core with the window shown and ~11 % → ~3–5 % hidden. Those two are Legcord settings, not managed here.

## Crimson palette
`scripts/wallpaper-palette.py` detects predominantly red wallpapers and switches the shell's
theme defaults to the crimson token set (`DESIGN_SYSTEM.md`). User settings (glass opacity, light
mode, custom bar surface, module background palette) still apply on top. For a still,
`change-wallpaper.sh` runs the detection beside matugen and publishes both together.

## System tray menus

Hover over the chevron to reveal the tray, then move onto an app icon to open its menu. Right-click the icon to pin the menu and right-click again to close it. Left-click keeps the app's primary action. For a menu-only app it also pins or closes the menu. Use the arrow keys to move between entries and submenus, Enter to select, and Escape or an outside click to dismiss. [Tray controls](../config/quickshell/mugen-shell/components/ui/Tray.qml)

The rail and menu share a single filled curve on the bar's existing Wayland surface. Its shoulders open first, the lower edge follows, and the attachment narrows first on release. Changing direction keeps the current shape and velocity. Text stays at its normal size and becomes visible as each row fits inside the curve. The fill uses the bar's color and opacity, and Hyprland supplies its usual layer blur. [Surface](../config/quickshell/mugen-shell/components/ui/TrayMenuSurface.qml) · [Spline geometry](../config/quickshell/mugen-shell/components/ui/TraySplineSpan.qml) · [Menu layout and input](../config/quickshell/mugen-shell/components/ui/TrayMenu.qml) · [Bar integration](../config/quickshell/mugen-shell/windows/Bar.qml)

Hovering a row or a tray icon draws the symbiote from the power-profile selector beneath it. The liquid is one implicit surface: moving to another row or icon pulls a drop out of the mass toward the new target, still joined by a neck and filaments that grow from its surface; the body clings and is dragged after the drop, its volume drains across, and the mass pools wide where it lands and gathers in slowly. Every spring is slow and fully damped, like thick slime, and still redirects from any point mid-flight. It is drawn like the bar's dim workspace lights: the theme colour (`glowPrimary`), faint and blurred, densest where the liquid is thickest, over the menu's own dark glass. Text the liquid covers turns black. Its springs stop at rest, and reduced motion places it directly. [Symbiote](../config/quickshell/mugen-shell/components/ui/TraySymbiote.qml) · [Shader](../config/quickshell/mugen-shell/assets/shaders/tray-symbiote-haze.frag)

The motion settings are grouped in [TrayTuning.qml](../config/quickshell/mugen-shell/components/ui/TrayTuning.qml).

| Setting | Effect |
| --- | --- |
| `openMs`, `closeMs` | Time for the lower edge to cover 99% of its travel from rest. Defaults are 705 and 505 ms at normal shell speed. |
| `neckOpenMs`, `spreadOpenMs` and their `CloseMs` counterparts | How quickly the attachment and sides respond relative to the lower edge. |
| `shoulderWidth`, `contactFraction`, `neckPinch` | Width of the join and the amount it narrows under tension. |
| `wingAmplitude`, `frontAmplitude`, `crestTravel`, `maxRelief` | Amount and direction of the contour wave. The lower edge stays within the current menu height as the menu resizes. |
| `anchorMs`, `transferMs`, `resizeMs`, `lateralDamping` | How the surface follows a different icon or a change in menu dimensions. |
| `contentInMs`, `contentOutMs`, `inkStart`, `rowStagger`, `inkRamp`, `exchangeMs` | Timing of the labels during opening, closing and app changes. |

The spring clock stops at rest. Reduced motion and Game Mode apply the destination immediately. Each monitor uses its own bar and available space. Quickshell approximates the Wayland pointer region with a short collar and a rounded body, then checks the actual curve for hover and dismissal. [Motion controller](../config/quickshell/mugen-shell/components/ui/TrayMotion.qml) · [Spring integration](../config/quickshell/mugen-shell/components/ui/TraySpring.qml)

