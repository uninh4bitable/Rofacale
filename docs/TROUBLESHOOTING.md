# Troubleshooting

Start with `./doctor.sh` (read-only). Each line is `OK`, `WARN`, `FAIL` or `INFO`.

| Symptom | Check / fix |
|---|---|
| `deploy` shows `CONFLICT` | `./deploy.sh --diff -c <comp>`. Keep the installed edit: `./sync.sh --apply --force -c <comp>`. Keep the repo: `./deploy.sh --apply --force -c <comp>` (backed up). |
| Every existing file is `CONFLICT` on a new machine | configs predate the repo: `./deploy.sh --apply --adopt` once (writes state only), then deploy. |
| `UNSAFE` | a symlink on the path leads outside `$HOME` or outside its entry root, or the target is not a regular file. Fix the link by hand; deploy never writes through it. |
| `LIVE_CHANGED` | the installed file was edited in place; import with `./sync.sh --apply` or overwrite with `--force`. |
| `FLAGGED_*` in sync | the privacy scanner matched (line numbers shown, values hidden). Remove the secret from the installed file or keep it in `local/`. |
| Deploy failed mid-way | it printed `./rollback.sh --restore <id>`; or just re-run deploy to finish. |
| Bar did not change after an install | the program is read when it starts: `systemctl --user restart birthday`. Its log: `journalctl --user -u birthday -e`. |
| `ENOENT: birthday-display` in the display panel | `systemctl --user status birthday-display`; `journalctl --user -u birthday-display -e`. |
| Night Light says another app holds the gamma ramps | only one gamma client can own an output (wlsunset, gammastep…): quit it, then `birthday-display retry`. |
| Screen stuck with a colour cast | `birthday-display reset` (neutral, works without the shell); stopping the unit also returns the gamma ramps to identity. |
| No video wallpapers, no volume panel | `mpvpaper`, `birthday-audio` missing (`doctor` → packages). |
| Performance mode does nothing | `systemctl status power-profiles-daemon`. |
| Recorder says dependency missing | `gpu-screen-recorder` and `ffmpeg` (packages). Recordings go to `XDG_VIDEOS_DIR`. |
| NVIDIA `review` in doctor | kernel module and userspace versions differ: reboot after a driver update; if it persists, reinstall the matching driver packages yourself. |
| `vaapi` warning | `LIBVA_DRIVER_NAME=nvidia` is set but `libva-nvidia-driver` is not installed: install it or drop the line from `local.lua`. |
| Graph outdated | `make graph-status`, then `make graph-update` (or `make graph` after deleting files). |
