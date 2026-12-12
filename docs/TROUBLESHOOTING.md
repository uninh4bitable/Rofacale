# Troubleshooting

Start with `./doctor.sh` (read-only). Each line is `OK`, `WARN`, `FAIL` or `INFO`.

| Symptom | Check / fix |
|---|---|
| Legcord keeps its old colours after a wallpaper change | `~/.config/legcord/quickCss.css` must hold the new palette block; the theme's fallbacks must stay under `:where(:root)` (a plain `:root` there wins over Quick CSS). A changed `legcord-theme.css` needs the Legcord window reloaded (Ctrl+R) or restarted. |
| Legcord draws glitches or a blank window | Turn off *Hardware acceleration* in Legcord's settings and restart it; it then renders in software (~3x the CPU). |
| `deploy` shows `CONFLICT` | `./deploy.sh --diff -c <comp>`. Keep the installed edit: `./sync.sh --apply --force -c <comp>`. Keep the repo: `./deploy.sh --apply --force -c <comp>` (backed up). |
| Every existing file is `CONFLICT` on a new machine | configs predate the repo: `./deploy.sh --apply --adopt` once (writes state only), then deploy. |
| `UNSAFE` | a symlink on the path leads outside `$HOME` or outside its entry root, or the target is not a regular file. Fix the link by hand; deploy never writes through it. |
| `LIVE_CHANGED` | the installed file was edited in place; import with `./sync.sh --apply` or overwrite with `--force`. |
| `FLAGGED_*` in sync | the privacy scanner matched (line numbers shown, values hidden). Remove the secret from the installed file or keep it in `local/`. |
| Deploy failed mid-way | it printed `./rollback.sh --restore <id>`; or just re-run deploy to finish. |
| Hyprland did not reload | deploy only reloads after `Hyprland --verify-config` passes. Run it yourself to see the error. |
| Bar did not change after deploy | Quickshell hot-reloads; if a QML error stops it, see `journalctl --user -u mugen-shell -e`. |
| Shader change has no effect | QML loads `*.frag.qsb`: `make shaders`, then deploy, then `systemctl --user restart mugen-shell`: Qt keeps the first shader loaded from a URL for the life of the process, so a hot reload keeps the old one. |
| A binding change in `windows/Bar.qml` did not apply after deploy | the hot reload can keep the previous bar generation; `systemctl --user restart mugen-shell` (about 1.5 s) applies it. Deploy now touches `shell.qml` after writing so dependent files reload together. |
| Text looks colour-fringed after a restart | subpixel text AA; every entry `.qml` pins greyscale with `//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray`. If a new entry file lacks it, add the pragma. |
| Brightness OSD does not follow brightness keys | the shell reads the backlight on kernel `change` uevents via `udevadm monitor` (child of the shell). If udevadm is missing it falls back to a 2 s poll; check `journalctl --user -u mugen-shell -e`. |
| A new QML singleton is "not a function" after deploy | Quickshell does not watch `qmldir`; deploy now writes it first, but if a reload already ran, change any loaded `.qml` once more. |
| After a deploy the log says `<Name> is not a type` for an inline `component` | Qt keeps a loaded file's inline-component table across hot reloads, so a file that gains inline components fails to reload (the old generation keeps running) until `systemctl --user restart mugen-shell`; a fresh start loads it. |
| Night Light button looks dim / "offline" | `systemctl --user status mugen-display`; `journalctl --user -u mugen-display -e`. |
| Night Light says another app holds the colour transform | only one CTM client can own it (hyprsunset, wlsunset on Hyprland…): quit it, then *Retry* in the panel or `mugen-display retry`. |
| Screen stuck with a colour cast | `mugen-display reset` (neutral, works without the shell); stopping the unit also returns the screen to identity. |
| Changes in `hyprland.lua` vanish after login | that file belongs to the `mugen-shell` package and is re-synced every login. Put changes in `configs/user-overrides.lua`. |
| No video wallpapers / spectrum | `mpvpaper` / `libcava` + `mugen-audio` missing (`doctor` → packages). |
| Power Profiles panel inert | `systemctl status power-profiles-daemon`. |
| Recorder says dependency missing | `gpu-screen-recorder` and `ffmpeg` (packages). Recordings go to `XDG_VIDEOS_DIR`. |
| NVIDIA `review` in doctor | kernel module and userspace versions differ: reboot after a driver update; if it persists, reinstall the matching driver packages yourself. |
| `vaapi` warning | `LIBVA_DRIVER_NAME=nvidia` is set but `libva-nvidia-driver` is not installed: install it or drop the line from `local.lua`. |
| Graph outdated | `make graph-status`, then `make graph-update` (or `make graph` after deleting files). |
| `qmllint` warnings | thousands of `unqualified`/import warnings are expected (Quickshell's type info is incomplete); validate fails only on critical/syntax errors. |
