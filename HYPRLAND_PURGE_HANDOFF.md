# Hyprland removal — handoff (Claude, 2026-12-14)

Decision: `docs/DECISIONS.md` D34. Guide: `docs/LILITH.md` → "Removing Hyprland".
State: the repo is free of Hyprland; this machine still has the packages, waiting on root steps.

## Done in the repo (uncommitted, branch `migration/lilith`)

- Removed `config/hypr/`, `config/systemd/user/hyprshade.*`, `scripts/hw/gen-hypr-local.sh`,
  `templates/local.lua.example`, `tests/fixtures/hw/*/monitors`, the manifest rows `hypr`,
  `hypr-local`, `hyprshade`, deploy's `reload=hyprland`, `hw_monitors_json`, the Hyprland verify in
  `scripts/validate.sh`, the `HYPRLAND_*` unsets in the session and sandbox.
- `config/hypridle/hypridle.conf` (upstream, unchanged) is a `seed` at `@CONFIG/hypr/hypridle.conf`.
- `native/mugen-display`: wlr-gamma-control only (CTM backend, hyprland event socket, screen
  shader and hyprshade migration removed). 30 tests, clippy clean, 757 → 681 KB. **Installed live**
  (`make native-install APPLY=1`; previous binary `~/.local/bin/mugen-display.prev`, rollback
  `make native-rollback APPLY=1`); checked live: backend wlr-gamma-control, eDP-1 active.
- `install.sh` builds `mugen-shell` without the Hyprland dependency, `hyprctl` optdep, config data,
  `mugen-shell-sync` and session (`pkgrel=1.1`). Rebuilt from the pin and kept in
  `build/litmugen-packages/` (gitignored, `SHA256SUMS`): no hyprland/awww/portal-hyprland depends,
  no session file; `/etc/pam.d/mugen-lock` and the user units are byte-identical to the installed ones.
- Shell: no Hyprland import, `hyprctl` or socket anywhere (`rg` clean outside comments of the
  compositor patches, which keep their attributions).
- `scripts/lilith/purge-hyprland.sh` (user / system / rollback-user / rollback-system; dry run unless
  `--apply`). User phase and its rollback tested in a throw-away HOME (byte-identical restore).

## Independence evidence

- Static: no file of the session tree (`config/quickshell`, `config/lilith`, `config/systemd`,
  `native/*/src`) calls a binary of the packages that would go.
- Dynamic (isolated sandbox: Lilith + new shell + new mugen-display, 60 s): 243 mapped files and every
  child process checked; none belongs to `hyprland`, `aquamarine`, `hyprutils`, `hyprlang`,
  `hyprcursor`, `hyprgraphics`, `awww`, `hyprshade` or the Hyprland portal.
- Portals live: `xdg-desktop-portal`, `-gtk`, `-wlr` active; `-hyprland` inactive. `lilith-portals.conf`
  routes Screenshot/ScreenCast to wlr.
- Removal cascade simulated (`pacman -Rsddp`): it would also take `xorg-xwayland` and
  `xcb-util-errors`, which Lilith needs. The script marks them (and everything in
  `packages/packages.tsv`, the libraries the user-prefix binaries load, `seatd`, `wayland-protocols`)
  explicit first, and aborts if the cascade still reaches one.

## Status 2026-12-14 23:38

- Package re-checked: `install.sh`'s filter is byte-identical to the one used for the build, built
  from the clean pin `ae5ca0b`; `build/litmugen-packages/SHA256SUMS` verifies.
- Activation done (`./deploy.sh --activate-lilith --apply`), release **20261214T233747-vGVETR**:
  `~/.config/quickshell/mugen-shell` → `~/.config/.mugen-versions/20261214T233747-vGVETR/shell`
  (identical to the repo tree), new `~/.config/lilith/startup.sh`, settings migrated,
  `mugen-ai.service` masked (the notifier timer and the CLI stay). Takes effect at the next login;
  the running session was not touched (settings hot-reload checked first in the sandbox: no errors,
  no write-back). Undo: `./deploy.sh --restore-lilith 20261214T233747-vGVETR --apply` (from a TTY if
  needed); the Hyprland session still exists until step 3.
- Astra's abandoned Codex sandbox had already exited. The worker worktrees in `/tmp/mugen-opt`
  (tmpfs) are kept; their uncommitted diffs and scratch files are copied to
  `~/.local/state/litmugen-migration/astra-worktrees/` (not integrated). Taking the diffs reset those
  worktrees' index (working files untouched).
- Next: user logs in to LitMugen; then the agent verifies the session, runs the user phase, and
  hands over the sudo step.

## Status 2026-12-14 23:52 — first LitMugen login done

- Login to LitMugen confirmed by the user. No Hyprland, hyprshade, awww, Yura, weather or
  `mugen-ai serve` process; `mugen-ai.service` masked, notifier timer active; hypridle, portals
  (xdg-desktop-portal, -gtk, -wlr), PipeWire, WirePlumber and mugen-display active; Night Light on
  eDP-1 via wlr-gamma-control; dGPU `suspended`.
- User phase applied: backup `~/.local/state/litmugen-migration/20261214T235120/user`
  (undo `scripts/lilith/purge-hyprland.sh rollback-user <that dir> --apply`). `~/.config/hypr` now
  holds only `hypridle.conf`; matugen has no Hyprland template (TOML checked).
- Comment-only updates deployed (mugen-display unit, session.sh, kitty.conf; backup
  `20261214T235136-9837-deploy`); deploy plan: 323 IN_SYNC.
- Remaining: the system phase (sudo), below.

## Status 2026-12-15 00:05 — DONE: Hyprland removed from the machine

- System phase run by the agent through `pkexec` (the user typed the password in the polkit
  dialog). Log `~/.local/state/litmugen-migration/system-purge.log`; backup
  `/var/backups/litmugen-migration/20261215T000314` (package list, install reasons, session files,
  PAM file, removed packages from the pacman cache, the previous `mugen-shell 0.1.0-1`).
- Installed `mugen-shell 0.1.0-1.1`; removed 13 packages: hyprland, xdg-desktop-portal-hyprland,
  awww, hyprshade, hyprcursor, hyprland-guiutils, hyprwire, muparser, pugixml, re2, tomlplusplus,
  python-click, python-more-itertools. 118 protected packages were checked; 61 that were
  "installed as a dependency" are now explicit (list in the backup's `promoted.txt`, restored by
  rollback). `libei` stayed (Xwayland needs it).
- Only `/usr/share/wayland-sessions/lilith-mugen.desktop` remains. Kept and needed: hypridle,
  hyprpolkitagent and their libraries (hyprlang, hyprutils, hyprgraphics, hyprtoolkit, aquamarine,
  hyprland-qt-support). `hyprism-bin` is unrelated.
- Verified after removal: `/etc/pam.d/mugen-lock` identical, `pacman -Qkk mugen-shell` 0 altered;
  portals (ScreenCast, Screenshot, FileChooser, Settings) answer; PipeWire, WirePlumber, Flatpak
  1.18.6, gpu-screen-recorder, Xwayland present and running; Caffeine and Game Mode toggled through
  IPC and restored; Night Light active.
- Rollback: `pkexec "$PWD/scripts/lilith/purge-hyprland.sh"
  rollback-system /var/backups/litmugen-migration/20261215T000314 --apply` (hyprshade is not
  saved: AUR, obsolete). Original package also in `~/.local/state/litmugen-migration/rollback-pkgs/`.
- Not exercised by the agent: unlocking the lock screen (needs the user's password).

## Historical: steps as planned


Order matters; each step prints its own undo command.

1. Activate the new shell (no root; replaces `~/.config/quickshell/mugen-shell` → old tree, masks
   `mugen-ai.service`): `./deploy.sh --activate-lilith` (read), then `./deploy.sh --activate-lilith --apply`.
   Log out and back in to LitMugen. Undo: `./deploy.sh --restore-lilith <ID> --apply`.
2. After checking the session (bar, lock, Night Light, Caffeine, recorder, media):
   `scripts/lilith/purge-hyprland.sh user` (read), then `… user --apply`.
3. From LitMugen or a TTY:
   `sudo scripts/lilith/purge-hyprland.sh system build/litmugen-packages/mugen-shell-0.1.0-1.1-any.pkg.tar.zst`
   (read the plan), then the same with `--apply`. Removes `hyprland xdg-desktop-portal-hyprland awww
   hyprshade` and their orphans (aquamarine, hyprcursor, hyprgraphics, hyprlang, hyprutils, hyprwire,
   hyprtoolkit, hyprland-guiutils, hyprland-qt-support, libei, muparser, pugixml, re2, tomlplusplus,
   python-click, python-more-itertools, …); backup in `/var/backups/litmugen-migration/<id>`.
   Undo: `sudo scripts/lilith/purge-hyprland.sh rollback-system <dir> --apply`.
4. Verify: SDDM lists only LitMugen; log in; `systemctl --user status xdg-desktop-portal*`;
   `wpctl status`; a Flatpak app opens a file dialog; screen recording and a screencast in a browser;
   Ctrl+Alt+F3 TTY login; lock and unlock with the password.
5. `mugen-ai` stays: its binary is also the calendar CLI, event notifier and album-art tool (only
   the assistant server unit is masked). `hyprism-bin` is unrelated and stays.

## Not done / notes

- `/var/lib/sddm` (last session) is root-only and untouched; SDDM falls back to the only session.
- The live `~/.config/matugen/config.toml` still has `[templates.hyprland]` (`hyprctl reload` hook);
  step 2 removes it. Until then a wallpaper change runs a failing `hyprctl` harmlessly.
- The upstream package keeps an inert `matugen/templates/hyprland-colors.lua` (unused data).
