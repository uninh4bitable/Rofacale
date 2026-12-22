# Local features

Features added or reworked locally on top of upstream Mugen Shell (see `UPSTREAM.md` for the file
list and upstream's own feature documentation for everything else). Paths are relative to
`config/quickshell/mugen-shell/`.

## Lilith session (raster style)
The only session: Rofacale, the Lilith-based infinite-canvas compositor with the shell in the raster
look of the reference rice. Keys, colour, wallpapers, measurements and limits: `docs/LILITH.md`;
decisions D15–D17, D34.

- Socket client `lib/Lilith.qml` (tags, windows, focus, placement, DPMS, palette, wallpaper,
  animations) and `lilithctl` (Rust, `native/lilithctl`).
- `lib/Style.qml`: Gallant Raster Term, square 1 px-ruled opaque faces, no blur or glow; block
  digit clocks (`components/common/RasterDigits.qml`, lock screen, `clock-shell.qml`).
- One palette from the wallpaper's hue for the shell, Lilith, foot, cava, GTK/Qt and an ASCII-art
  wallpaper (stills rendered once, videos through `assets/shaders/raster-wallpaper.glsl`).
- Night Light through wlr-gamma-control in `mugen-display`.

## Game Mode
`SUPER+G` or the bar button (`components/bar/right/GameModeButton.qml`) toggles
`scripts/game-mode.sh`, which writes `$XDG_RUNTIME_DIR/mugen-game-mode` and runs
`lilithctl animations off` (on again when it ends), and the shell's `Motion` drops all durations
to zero. `gamemoded`
(`~/.config/gamemode.ini`, governor `performance`) is separate and used by games via `gamemoderun`.

## Power profiles
Bar button + panel (`PowerProfileButton.qml`, `content/PowerProfileContent.qml`,
`content/SymbioteSelector.qml`) over `power-profiles-daemon` (Quickshell UPower service):
performance / balanced / power saver, with a pixel glyph and the symbiote selector described in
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
- **How it is drawn**: warmth and brightness go to the display's gamma ramps
  (`wlr-gamma-control-unstable-v1`, one per output). Saturation, contrast and gamma shape the
  settings preview only: Lilith offers no colour-matrix or screen-shader protocol, and adding one
  would touch the presentation path.
- **Survives**: wallpaper and theme changes, shell restarts, suspend and resume
  (realtime timer cancelled on clock jumps), timezone changes (`/etc/localtime` watched), output
  hotplug; the compositor restores the gamma ramps if the engine exits.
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
and Legcord
(`scripts/legcord-theme.css`). Only takes over GTK/icon themes still set to Adwaita or its own names.
Legcord applies the palette live: the script rewrites a marked block of its Quick CSS, which Legcord
watches; the theme file itself is read only when its window loads. Legcord runs GPU-accelerated on
the Intel render node (autostart without `--disable-gpu`, its own *Hardware acceleration* on) and
scans for games every 15 s (*Scan interval* 15000): measured 2026-12-11, ~28 % → ~10 % CPU of one
core with the window shown and ~11 % → ~3–5 % hidden. Those two are Legcord settings, not managed here.

### Equibop · Mugen Terminal

_Quiet pass_: borders, outlines and card boxes are removed almost everywhere; remaining separators use one low-contrast token (`--mt-line`, derived from the live palette). Presence is told by shape (filled disc online, crescent idle, bar DND, ring offline) and the mic meter uses palette zones (accent, urgent near clipping).
In the raster style (Lilith session) the same script draws Equibop like the terminal: flat ground,
thin square borders, Gallant Raster Term, no effects. It uses foot's own colours (`foot_colors`), so
there is one palette source. `scripts/equibop-terminal.css` holds only rules and is copied to
`~/.config/equibop/themes/mugen-terminal.theme.css`; the colours are a marked `--mt-*` block in
`~/.config/equibop/settings/quickCss.css`, rewritten in place when the palette changes. Equicord
watches both files, so Equibop re-colours live (no restart, no polling, nothing runs in between).
The theme is enabled once in Equicord's own list (`apply-app-theme.py --adopt-equibop`, run with
Equibop closed; later switching it off in Settings ▸ Themes sticks). To go back to Discord's look:
`apply-app-theme.py --remove-equibop` (drops the file, the block and the list entry), or just
untick it in Themes. Discord colours its UI from HSL ramps and semantic tokens (`--text-*`,
`--background-*`, `--control-*`): the theme re-points those, and the generated sections of the CSS
(ramps, buttons, badges) come from a small table, not from a second palette.

## Themes
Settings ▸ Appearance ▸ Theme (Super+Comma) picks **Automatic** (colours from the wallpaper; a
red wallpaper gives Rofacale), **Crimson Red** (the original red theme) or **Rofacale** (Black
Crimson), or a fixed hue theme (Orange, Yellow, Lime, Green, Teal, Cyan, Blue, Purple, Magenta,
Pink, Gray, White: presets of the same generator Automatic uses), or the **Paper** collection
(Coffee, Royal, Soft Earth, Dark Royalty: light and dark ink-on-paper sets whose ASCII wallpaper
prints its glyphs in the set's ink on bare paper). Each tile shows its palette as five flat swatches. A named theme stays when the
wallpaper changes, and the wallpaper's palette work (matugen, red detection) is skipped; going
back to Automatic regenerates the current wallpaper's palette once. The choice persists in
`settings.json` (`appearance.theme`) and reaches the shell, Lilith, foot, kitty, GTK, cava and
Equibop through the existing app export. Details: `DESIGN_SYSTEM.md` ▸ Palette.

Settings ▸ Wallpaper chooses how it is shown: **ASCII effect** (on by default) draws it as
characters; off shows the picture or video itself at output resolution. **Match theme colours**
(with ASCII off) recolours it smoothly in the active theme. Keys: `wallpaper.ascii`,
`wallpaper.tint`. The login screen keeps its ASCII field either way.

**Real Wall**, on the same page, replaces the wallpaper with an ASCII ring or planet that turns as
you move the canvas, or an eye that watches the pointer. It costs nothing at rest. It takes the theme's colours on black; **Inverted
colors** prints it in black on the theme's colour, and the Paper sets in their ink on white. The picker (Super+W) and the wallpaper's services
are unloaded meanwhile; the palette stays. Details: `REAL_WALL.md`.

## Cursor
Mugen Parasite: a 24 px symbiote in the colours of the active theme. It moves at 24 fps, melts
from one shape into the next, spells words in Wingdings inside its body and grips windows and drags
with a claw. Game Mode and
reduced motion leave one still image. Opt in with `scripts/parasite.sh enable`; details in
`MUGEN_PARASITE.md`.

## Login screen
The SDDM theme `lilith-mugen` (repo `greeter/`, outside the shell) shows the lock's clock,
terminal and power boxes and a status strip over the wallpaper's live ASCII field, in the active
theme. The app theme export writes its palette, clock and motion settings and ASCII data to
`/var/lib/lilith-mugen-greeter/` (owned by the user), so the login follows every theme or
wallpaper change without root. It types, ripples and plays the Cyberpsychosis glitch on a failed
login and on exit, and it can be used entirely from the keyboard. `scripts/greeter/greeter.sh`
installs it, replacing material-you. Details: [GREETER.md](GREETER.md).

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

