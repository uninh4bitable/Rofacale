# Installation

## Requirements

- Arch Linux or a derivative using the official Arch repositories (`/etc/os-release` `ID`/`ID_LIKE`
  contains `arch`), x86_64, up to date (`sudo pacman -Syu`).
- A normal user with `sudo`. **Do not run the installer as root.**
- `git`, `base-devel` (for the upstream packages and AUR builds).
- Optional: an AUR helper (`paru` or `yay`). Without one, AUR packages are listed as pending.
- A display manager that lists Wayland sessions (e.g. SDDM), or start `mugen-shell-session` from a TTY.

## Install

```bash
git clone <this repository> ~/Projects/dotfiles
cd ~/Projects/dotfiles
./install.sh --dry-run        # read the plan first
./install.sh                  # do it
```

Steps (each re-checks what is already there, so re-running is safe and resumes an
interrupted install):

1. **preflight** — distribution, user, bash ≥ 5, core tools.
2. **hardware** — `lib/hw.sh` report, saved to `$XDG_STATE_HOME/dotfiles/hardware.env`.
3. **packages** — missing official packages are installed with `sudo pacman -Syu --needed …`
   (a full upgrade, because Arch does not support partial upgrades); you confirm first.
   AUR packages go through your helper, which shows each PKGBUILD. Oh My Zsh is cloned with git
   into `~/.oh-my-zsh` (its `curl | sh` installer is not used).
4. **upstream** — if `mugen-shell`, `mugen-ai`, `mugen-audio` are not installed, upstream Mugen
   Shell is cloned at the commit pinned in `upstream.env` (verified), built with `makepkg` as your
   user, and installed with `sudo pacman -U` after confirmation.
5. **drivers** — see `HARDWARE.md`. A working driver is never replaced. Proposed packages are
   shown and need confirmation; legacy NVIDIA branches and microcode are reported, not automated.
6. **dotfiles** — `deploy.sh`. Existing files that differ are shown; replacing them keeps a backup
   of each (`./rollback.sh --restore last --apply` undoes it). Machine-specific
   `~/.config/hypr/configs/local.lua` is generated from detection.
7. **services** — builds and installs `mugen-display` (needs `rust`) and enables its user unit;
   the legacy `hyprshade.timer` is disabled once the engine runs; `power-profiles-daemon`
   (system, confirmed).
   `mugen-shell.service` and `mugen-ai.service` are enabled by `mugen-shell-session` at first login.
8. **checks** — `./doctor.sh --quick`, then a summary of done / skipped / pending items.

Then pick the **Mugen Shell** session in your display manager.

## Options

| Option | Effect |
|---|---|
| `--dry-run` | print every step and command; change nothing |
| `--dotfiles-only` | only deploy configuration (no packages, drivers, services) |
| `--no-drivers` | never touch GPU drivers or microcode |
| `--no-aur` | skip AUR packages (listed as pending) |
| `--with apps,gaming,shell-extras,files,input-method,dev` or `--with all` | optional package groups (`packages/packages.tsv`) |
| `-c NAME` | deploy only one component (repeatable; `make components`) |
| `--yes` | answer routine prompts; privileged prompts still ask |

## Private and per-machine values

Nothing personal ships in the repo. After installing:

- Weather location, bar layout and other preferences: the shell's Settings panel
  (stored in `~/.config/mugen-shell/settings.json`, never overwritten by deploy).
- AI backend keys: `~/.config/mugen-ai/.env` (template: `/usr/share/mugen-ai/.env.example`).
- Wallpapers: put images/videos in `~/.local/share/mugen-shell/wallpapers/`.
- Monitors / GPU environment: edit `~/.config/hypr/configs/local.lua` (generated once).
- To keep your own versions of seed/generated files in your clone, place them under `local/`
  with the repo path (e.g. `local/config/hypr/configs/local.lua`); `local/` is gitignored.
- Cursor: `user-overrides.lua` applies the `hand-of-evil` cursor theme only if it is installed;
  otherwise your default cursor stays. Install any cursor theme you own and change the name there.

## Update

```bash
git pull
./deploy.sh --diff        # review
./deploy.sh --apply
```

To move to a newer upstream Mugen Shell: update `MUGEN_UPSTREAM_COMMIT`, merge upstream `shell/`
changes into `config/quickshell/mugen-shell` (see `UPSTREAM.md`), rebuild the packages
(`makepkg` in the upstream checkout's `arch/mugen-shell`), validate, deploy.

Native components rebuild separately: `make native` (fmt, clippy, tests, release build), then
`make native-install APPLY=1` (keeps the previous binary as `~/.local/bin/mugen-display.prev`;
`make native-rollback APPLY=1` puts it back).

### Back to hyprshade

```bash
systemctl --user disable --now mugen-display.service   # the screen returns to identity
systemctl --user enable --now hyprshade.timer
hyprshade auto
```

`hyprshade` must be installed (`./install.sh --with legacy`); its files stay deployed.

## Uninstall

```bash
./uninstall.sh            # preview: files still identical to what was deployed
./uninstall.sh --apply    # remove them (backed up); edited files are kept
./rollback.sh --list      # the first deploy's backup holds your pre-install files
```

Packages are not removed; remove them with `pacman -Rns` if you want.
