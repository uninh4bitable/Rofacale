# Local features

What the shell does (its look: `DESIGN_SYSTEM.md`; its modules: `ARCHITECTURE.md`). Scripts are in `config/birthday/shell/scripts/`.

## The bar

A heap of guts that never lies still, with one line cut into it: the camera's place on the canvas, processor
(`0x43`), memory (`0x52`), a recording or a countdown while
there is one, `!3` for unread notifications, caffeine, `<<` for the tray (its marks are spelled in letters), the time. Caffeine is a full
stop, and a colon while it keeps the machine awake; press it, or Super+Shift+I. Everything
else that had a button has a key:

| Key | What |
|---|---|
| Super+R, Super+Space (or the clock) | launcher |
| Super + number pad `/` | the display panel: Night Light, profiles, brightness |
| Super + number pad `*` | performance mode, and back to the profile from before |
| Super + number pad `-`, Super+T | notifications |
| Super + number pad `.` | the recorder panel; nothing records until it is told to there |
| Super+M U V S I E C, Super+Shift+T | music, volume, clipboard, screenshots, networks, Bluetooth, calendar, timer |
| Super+, and Super+/ | settings, and their page of keys |

With `bar.autoHide` the bar tears itself apart and crawls away under the edge; touch the edge and it knots itself
together again. The panel of settings shows only the lines that do something as things are.

Asked for something, the whole bar turns into it and back; each panel has its own size. Every panel is worked with the pointer or with arrows, Enter and Escape. Whatever a key or a script
can ask is `birthday-shell call TARGET FUNCTION …` (`ipc.rs`).

## Game Mode
`SUPER+G` runs `scripts/game-mode.sh`, which writes `$XDG_RUNTIME_DIR/birthday-game-mode` and
`lilithctl animations off` (on again when it ends). The shell then shows and hides panels at once and its
flesh does not move. `gamemoded` (`~/.config/gamemode.ini`, governor `performance`) is separate and
used by games via `gamemoderun`.

## Lock screen
`birthday-shell secure` (`scripts/birthday-lock.sh`) starts the lock, a process of its own, and a guard that starts it again if it
ends without unlocking; the compositor keeps the session locked meanwhile. The scene is a street of flesh
with the clock and one line, `key = "…"`, whose letters are random. A password is checked by PAM in a
third process that can be killed (`pam/unlock`, else `/etc/pam.d/swaylock`). With the setting
`lockScreen.showEvents` the day's events are listed. `sleep() logout() reboot() poweroff()` are held for 700 ms.

## Power profiles
`power-profiles-daemon`, over the system bus: performance, balanced, power saver.

## Night Light and colour profiles
The display panel fronts the native engine `birthday-display` (`native/birthday-display`, Rust, user
unit `birthday-display.service`). The engine owns the schedule, the colour maths and
`~/.config/birthday/display.json`; the shell only shows its state over a socket, so restarting the
shell never changes the screen.

- **Night Light**: Off, Automatic (start/end times, default 19:00–06:00, crossing midnight, 20-minute
  fades) or On; intensity 0–100 % maps the white point from 6500 K to 2000 K.
- **Profiles**: Natural, Adaptive (white point eases toward 5700 K through the evening), Vivid
  (vibrance: muted colours gain, skin tones and vivid colours are held back), Cinema, Gaming and
  Custom (white point, saturation, contrast, gamma, brightness). Night Light and the profile never
  stack warmth: the warmer of the two white points wins.
- **How it is drawn**: warmth and brightness go to the display's gamma ramps
  (`wlr-gamma-control-unstable-v1`, one per output). Saturation, contrast and gamma are kept but not
  drawn: Lilith offers no colour-matrix or screen-shader protocol, and adding one would touch the
  presentation path.
- **Survives**: wallpaper and theme changes, shell restarts, suspend and resume
  (realtime timer cancelled on clock jumps), timezone changes (`/etc/localtime` watched), output
  hotplug; the compositor restores the gamma ramps if the engine exits.
- **CLI**: `birthday-display status | toggle | hold on|off|release | set '<json patch>' | defaults |
  reset | retry`. `reset` is the emergency neutral: Off, no hold, Natural.

## Screen recorder and recordings
`scripts/screen-recorder.py`: hardware-encoded capture with `gpu-screen-recorder`, run in a transient
user unit (`birthday-screenrec.service`) so a recording outlives the shell; pause/resume, crash
rescue of partial files. System audio and microphone are settings (`screenRecorder.*`). Recordings and
screenshots are lists with a preview in letters; deletion asks twice.

## App theme export
`desk.rs` + `scripts/apply-app-theme.py` carry the shell's resolved
palette to Thunar (scoped GTK 3 theme `BirthdayShell`), GTK menus/tooltips and folder icons (accent hue).
Only takes over GTK/icon themes still set to Adwaita or its own names.

### Equibop · Birthday Terminal

_Quiet pass_: borders, outlines and card boxes are removed almost everywhere; remaining separators use one low-contrast token (`--mt-line`, derived from the live palette). Presence is told by shape (filled disc online, crescent idle, bar DND, ring offline) and the mic meter uses palette zones (accent, urgent near clipping).
In the raster style (Lilith session) the same script draws Equibop like the terminal: flat ground,
thin square borders, Gallant Raster Term, no effects. It uses foot's own colours (`foot_colors`), so
there is one palette source. `scripts/equibop-terminal.css` holds only rules and is copied to
`~/.config/equibop/themes/birthday-terminal.theme.css`; the colours are a marked `--mt-*` block in
`~/.config/equibop/settings/quickCss.css`, rewritten in place when the palette changes. Equicord
watches both files, so Equibop re-colours live (no restart, no polling, nothing runs in between).
The theme is enabled once in Equicord's own list (`apply-app-theme.py --adopt-equibop`, run with
Equibop closed; later switching it off in Settings ▸ Themes sticks). To go back to Discord's look:
`apply-app-theme.py --remove-equibop` (drops the file, the block and the list entry), or just
untick it in Themes. Discord colours its UI from HSL ramps and semantic tokens (`--text-*`,
`--background-*`, `--control-*`): the theme re-points those, and the generated sections of the CSS
(ramps, buttons, badges) come from a small table, not from a second palette.

## Themes
Settings ▸ `look.c` (Super+Comma) picks **Automatic** (colours from the wallpaper; a
red wallpaper gives Rofacale), **Crimson Red** (the original red theme) or **Rofacale** (Black
Crimson), or a fixed hue theme (Orange, Yellow, Lime, Green, Teal, Cyan, Blue, Purple, Magenta,
Pink, Gray, White: presets of the same generator Automatic uses), or the **Paper** collection
(Coffee, Royal, Soft Earth, Dark Royalty: light and dark ink-on-paper sets whose ASCII wallpaper
prints its glyphs in the set's ink on bare paper). A named theme stays when the
wallpaper changes, and the wallpaper's palette work (matugen, red detection) is skipped; going
back to Automatic regenerates the current wallpaper's palette once. The choice persists in
`settings.json` (`appearance.theme`) and reaches the shell, Lilith, foot, kitty, GTK, cava and
Equibop through the existing app export. Details: `DESIGN_SYSTEM.md` ▸ Palette.

## Wallpaper and screenshots
The picker (Super+W) lists `~/.local/share/birthday/wallpapers/`; `birthday-shell wall FILE` shows any picture or film, and
`birthday-shell wall` the last one again. A film plays in `mpvpaper`; its colours come from five moments of it. Screenshots go to
`birthday-screenshots` in the folder for pictures and to the clipboard: `birthday-shell shot screen|region|window`.

Settings ▸ `wall.c` chooses how it is shown: **ASCII effect** (on by default) draws it as
characters; off shows the picture or video itself at output resolution. **Match theme colours**
(with ASCII off) recolours it smoothly in the active theme. Keys: `wallpaper.ascii`,
`wallpaper.tint`. The login screen keeps its ASCII field either way.

**Real Wall**, on the same page, replaces the wallpaper with an ASCII ring or planet that turns as
you move the canvas, or an eye that watches the pointer. It costs nothing at rest. It takes the theme's colours on black; **Inverted
colors** prints it in black on the theme's colour, and the Paper sets in their ink on white. Super+W opens this page
meanwhile instead of the picker; the palette stays. Details: `REAL_WALL.md`.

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

## System tray

`<<` in the bar opens it. The icons are the programs' own, the only pictures in the shell. A press is
the program's primary action, the other button its menu, which is a panel like the others:
arrows and Enter, `/` for a submenu, Escape to go back.

## Known limits

- The text fields take dead keys and compose, not an input method (fcitx).
- There is no spectrum of the sound any more: it would keep a process awake for a decoration.
