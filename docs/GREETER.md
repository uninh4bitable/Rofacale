# Login screen (SDDM)

`birthday` is this desktop's SDDM theme. It uses the lock screen's raster language: the clock,
terminal and power boxes on the lock's grid, and a status strip like the bar's. It draws them over
the wallpaper's ASCII field, in the shell's active theme: Automatic, Crimson Red, Rofacale, the hue
themes and the Paper collection. Why it is built this way: D44 in [DECISIONS.md](DECISIONS.md).

The motion is flat and retro, with no glow, blur or CRT effects:

- **Intro.** The field prints like a teletype. The boxes trace a 1 px rule and then fill, and the
  texts type with a block cursor.
- **Typing.** Each key sends a ripple through the field.
- **Failed login.** The terminal plays Lilith's Cyberpsychosis glitch and the rows around it tear.
- **Granted login.** The boxes glitch away while the field unprints.

The shell's *Reduce Motion* and animation speed settings apply here too. At rest only the cursor
and the clock draw: the sandbox preview measured 12–13 frames in 3 s.

## How the colours get there

SDDM runs the theme as the `sddm` user, which cannot read your home, and the shell has no root. So
on every theme export the shell's `scripts/apply-app-theme.py` writes four files into
`/var/lib/birthday-greeter/`, a directory you own. An export happens when the theme or the
wallpaper changes, or on `apply-app-theme.py --reapply`. The script only writes when that directory
exists.

| File | Contents |
|---|---|
| `theme.conf.user` | palette roles, theme id, ASCII grid, clock and motion settings |
| `levels.png` | the brightness of each ASCII cell |
| `glyphs.png` | the ramp's glyphs in Gallant, at cell size |
| `raster.png` | the finished ASCII picture, used as the fallback |

The theme reads `theme.conf.user` through a link in its own directory, and the images by fixed
names. Nothing in these files is a path or code. The ASCII is the desktop's own: the same cells,
glyphs and cache key as the wallpaper.

When something is missing, the login still works:

| Missing | Fallback |
|---|---|
| `theme.conf.user` (or an invalid value) | the Crimson Red defaults |
| the grid files, or a working shader | `raster.png`, still |
| `raster.png` | a plain ground |
| Gallant | the system monospace |

Secondary screens show the field only.

## Paths

| What | Installed at | From |
|---|---|---|
| Theme | `/usr/share/sddm/themes/birthday/` | `greeter/birthday/` |
| Font | `…/birthday/fonts/` (`GallantRasterTerm.ttf`, `LICENSE`) | `~/.local/share/fonts/gallant/` |
| Data | `/var/lib/birthday-greeter/` (owned by you, 0755) | the shell's export |
| Link | `…/birthday/theme.conf.user` → the data's `theme.conf.user` | `install` |
| SDDM conf | `/etc/sddm.conf.d/10-birthday.conf` | `greeter/10-birthday.conf` |
| Cursor | `/usr/share/icons/Birthday-Parasite/`, and `Inherits=` in `/usr/share/icons/default/index.theme` | `~/.local/share/icons/`, if installed there |
| Backups | `~/.local/state/dotfiles/greeter-backups/<stamp>-<pid>/` | `install` |

The conf sets `[Theme] Current=birthday`. When the cursor was copied it also sets
`CursorTheme` and `CursorSize=24`. It also runs the login on Wayland (`DisplayServer=wayland`) under weston's kiosk shell,
which `install` adds when it is missing. SDDM starts weston with the greeter and it ends with it, so
nothing of the login stays running behind your session (an X11 login leaves its Xorg up). Without
weston the conf leaves the login on X11. When the GPU that drives the screen is not NVIDIA, the
conf starts weston with Mesa's EGL only: weston 16.0.93 otherwise renders on the NVIDIA GPU of a hybrid
laptop, fails with `Failed to import dmabuf`, and the login stays black. A cursor directory that something else put there is left alone,
and so are the conf files of other themes. The greeter backups live outside
`dotfiles/backups/`, so `rollback.sh` and `doctor.sh` never mistake them for deploy backups.

## Commands

`scripts/greeter/greeter.sh` asks for admin rights once per action, through a pkexec password
dialog. Root never reads your files: what it installs reaches it as a stream made as you.

| Command | Effect |
|---|---|
| `install` | Checks that the shaders match their sources (when `qt6-shadertools` is installed; otherwise it uses the committed `.qsb` files and says so), then backs up `material-you`, its conf and the list of packages it removes. Installs the theme, Gallant, the cursor, the data directory and the conf. Removes `material-you`, its conf, SDDM's QML cache and `qt5-quickcontrols`, `qt5-quickcontrols2` and `qt5-graphicaleffects` (only when removing them takes nothing else along). Then writes the login's data as you and prints `status`. Running it again updates the theme. |
| `uninstall` | Removes the theme, its conf, the data directory and the copied cursor. SDDM falls back to its default theme. |
| `rollback [ID\|last]` | Reinstalls the Qt5 packages (from the repos, else from pacman's cache), restores `material-you` and its conf, then uninstalls. If the packages cannot come back, nothing changes. `last` is the newest backup that holds `material-you`. |
| `status` | What is installed. |
| `shaders` | Recompiles `greeter/**/*.frag` after an edit. |

Nothing restarts SDDM: the new login shows at the next logout or reboot.

After editing the theme, run `greeter.sh shaders` if a `.frag` changed, then `greeter.sh install`.
A colour change needs nothing: the next export rewrites the data.

## Keys

Everything works without a mouse.

| Key | Action |
|---|---|
| Enter | log in; during a user-name edit, keep the name |
| Esc | clear the password; during a user-name edit, cancel it |
| Up / Down | previous / next user |
| Tab | type a user name; Tab again keeps it and goes back to the password |
| F10 | next session |
| F9 | next keyboard layout |
| F1 / F2 / F3, held 0.7 s | sleep / reboot / power off (letting go earlier cancels) |

Any key or click skips the intro. With the mouse:

- click the login line: the next user, or, with a single user listed, type a name;
- hold a power tile (each one shows only when SDDM allows that action);
- click the session or layout in the strip.

## Checks

- `tests/run.sh -k greeter`: the installer against a fake root with a pacman stub (case 18), and
  the export and QML tests (case 19).
- `make validate`: the theme's references, qmllint (critical errors only) and the shaders.
- `scripts/greeter/preview.sh <theme-id> <out-dir> [--wallpaper PATH]`: draws the theme in the
  headless Lilith sandbox with stand-ins for SDDM. It saves the intro, rest, typing, a failed and a
  granted login, the frames drawn in 3 s at rest, and how much of the field matches `raster.png`
  outside the boxes.
- `sddm-greeter-qt6 --test-mode --theme <dir>` runs the real greeter. In test mode SDDM offers no
  power actions.

## Recovery

If the login does not come up:

1. Press Ctrl+Alt+F3 and log in on the text console.
2. Remove `/etc/sddm.conf.d/10-birthday.conf`.
3. Reboot. SDDM falls back to its default theme.

`scripts/greeter/greeter.sh rollback last` brings `material-you` back instead.
