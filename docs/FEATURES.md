# Local features

Features added or reworked locally on top of upstream Mugen Shell (see `UPSTREAM.md` for the file
list and upstream's own feature documentation for everything else). Paths are relative to
`config/quickshell/mugen-shell/`.

## Game Mode
`SUPER+G` or the bar button (`components/bar/right/GameModeButton.qml`) toggles
`scripts/game-mode.sh`, which writes `$XDG_RUNTIME_DIR/mugen-game-mode` and runs
`hyprctl reload config-only`. Hyprland then disables animations, blur and shadows
(`user-overrides.lua`), and the shell's `Motion` drops all durations to zero. `gamemoded`
(`~/.config/gamemode.ini`, governor `performance`) is separate and used by games via `gamemoderun`.

## Power profiles
Bar button + panel (`PowerProfileButton.qml`, `content/PowerProfileContent.qml`,
`content/SymbioteSelector.qml`) over `power-profiles-daemon` (Quickshell UPower service):
performance / balanced / power saver, with the morphing glyph and the crimson symbiote selector
described in `DESIGN_SYSTEM.md`.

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

## Crimson palette
`scripts/wallpaper-palette.py` detects predominantly red wallpapers and switches the shell to the
fixed crimson token set (`DESIGN_SYSTEM.md`).

## System tray menus

Hover over the chevron to reveal the tray, then move onto an app icon to open its menu. Right-click the icon to pin the menu and right-click again to close it. Left-click keeps the app's primary action. For a menu-only app it also pins or closes the menu. Use the arrow keys to move between entries and submenus, Enter to select, and Escape or an outside click to dismiss. [Tray controls](../config/quickshell/mugen-shell/components/ui/Tray.qml)

The rail and menu share a single filled curve on the bar's existing Wayland surface. Its shoulders open first, the lower edge follows, and the attachment narrows first on release. Changing direction keeps the current shape and velocity. Text stays at its normal size and becomes visible as each row fits inside the curve. The fill uses the bar's color and opacity, and Hyprland supplies its usual layer blur. [Surface](../config/quickshell/mugen-shell/components/ui/TrayMenuSurface.qml) · [Spline geometry](../config/quickshell/mugen-shell/components/ui/TraySplineSpan.qml) · [Menu layout and input](../config/quickshell/mugen-shell/components/ui/TrayMenu.qml) · [Bar integration](../config/quickshell/mugen-shell/windows/Bar.qml)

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

