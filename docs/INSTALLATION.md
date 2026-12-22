# Install Mugen Shell for Lilith

## Switch an existing Lilith desktop

From Stage 04 onward the shell expects the Rust programs `mugen-audio` and
`mugen-caffeine` on its PATH. Build and install them before switching the QML.
The upstream package named `mugen-audio` supplies the spectrum QML module only.
See [Cortex deployment and rollback](ECLIPSE.md#deployment-and-rollback) for
an update confined to those two binaries and the shell.

From the repo, preview the change and then activate it. Use a text console outside the graphical
session if possible. A running shell may watch settings or save its old preferences again.

```bash
./deploy.sh --activate-lilith
./deploy.sh --activate-lilith --apply
```

The command prints a release ID. Keep it for rollback. It needs Bash 5, jq, GNU tar and GNU
coreutils with `mv --exchange --no-copy`. The configuration directory and the entries being
exchanged must be on the same filesystem. No package builds, service restarts or logouts occur.

- The shell is staged in `~/.config/.mugen-versions/ID/shell`. A single rename switches
  `~/.config/quickshell/mugen-shell` to the new tree. This excludes old panels, scripts, assets
  and local additions from runtime. An existing `~/mugen-shell/shell` checkout stays intact.
  The release holds its own copy in `previous-tree` plus the original link in `swap/shell`.
  An old ordinary directory moves directly to `swap/shell`.
- Activation installs `~/.config/lilith/startup.sh` and migrates the private
  `~/.config/mugen-shell/settings.json`. It drops the retired assistant, weather, glass, blur,
  layout, workspace and unused appearance preferences. It keeps the clock, calendar, recording,
  idle, lock events, bar auto-hide, wallpaper video fit and playback choices, and unknown keys.
  Invalid JSON or unsafe target links abort activation. Backups can contain private data.
- Activation masks `mugen-ai.service` for the user and saves its old default-target link, if any.
  This applies to future user-manager starts, including logins outside Lilith. A currently running
  server may remain until the user manager exits. The `mugen-ai` CLI still handles calendar
  events and album art. The separate minute timer for local event notifications, calendar database,
  credentials and caches stay in place.
- The activation only changes those paths and their deployment state. Use [LILITH.md](LILITH.md)
  for compositor builds and other session configuration. The paths above follow XDG overrides.

At the next login choose **Lilith (Mugen)**. Check the release with `./doctor.sh --quick`.
Subsequent normal `./deploy.sh -c mugen-shell` runs use the new release as the sync base.
Use activation again for updates that retire files. Ordinary per-file deployments can leave
untracked files behind and write through a checkout symlink.

### Roll back a shell release

```bash
./deploy.sh --restore-lilith ID
./deploy.sh --restore-lilith ID --apply
```

Replace `ID` with the printed identifier. Restore the newest active release first. This puts back
the original shell entry, changed settings, startup script, service links and deployment baseline.
Changes made after activation remain in the release directory. For example, if you changed migrated
settings, the later file moves to `swap/settings`. Review the preview before applying. The same
commands can undo an interrupted activation once it has printed its ID. Keep the versions directory
and the old checkout while they are in use. Neither is automatically pruned.

## Fresh Arch install

Use an up-to-date Arch Linux system or derivative with the official repositories, a normal
user with sudo, Git and base-devel. An AUR helper such as paru or yay is optional. Without one,
the installer lists missing AUR packages for manual review.

```bash
./install.sh --dry-run
./install.sh
scripts/lilith/build.sh all
./doctor.sh --quick
```

Run `~/.config/lilith/session.sh` from a TTY, or install the display-manager launcher following
[LILITH.md](LILITH.md). The installer checks hardware and proposes official packages through
`pacman -Syu --needed`. Privileged steps require confirmation. See [HARDWARE.md](HARDWARE.md)
for driver handling. The compositor and its pinned stack build into `~/.local/opt/lilith`.

The SDDM login theme installs on its own: `scripts/greeter/greeter.sh install` (one admin prompt)
replaces material-you and follows the shell's theme from then on. See [GREETER.md](GREETER.md).

The installer keeps installed Mugen packages. On a new build it verifies the Git pin and the
upstream PKGBUILD hash, shows a temporary recipe diff, then uses makepkg and proposes
`pacman -U`. The recipe omits Hyprland, hypridle, the Hyprland portal, the extra still wallpaper
daemon, the Hyprland config data and writer (`mugen-shell-sync`) and the upstream login wrapper,
and marks the result `pkgrel=1.2`. It retains the lock PAM file, user units, audio plugin, CLI and
palette templates. Review the filter again when updating `upstream.env`. Machines that still have
Hyprland: `docs/LILITH.md` → "Removing Hyprland".

A full install deploys other dotfiles separately, activates the shell as described above, installs
native tools, seeds missing templates and enables the shell, event notification timer and display
unit for later use. The session starts the Rust `mugen-idle` user unit. It reads Mugen's
settings directly. Personal wallpapers
belong in `~/.local/share/mugen-shell/wallpapers/`. The cursor is generated:
`scripts/parasite.sh enable` ([MUGEN_PARASITE.md](MUGEN_PARASITE.md)). Seed overrides in `local/` follow the repo's relative paths.

| Option | Effect |
|---|---|
| `--dry-run` | Preview steps |
| `--dotfiles-only` | Ordinary per-file deploy, without packages, activation, settings migration or service changes |
| `--no-drivers` | Skip GPU drivers and microcode |
| `--no-aur` | List pending AUR packages |
| `--with apps,gaming,shell-extras,files,input-method,dev` or `--with all` | Select optional groups in `packages/packages.tsv` |
| `-c NAME` | Limit the per-file deploy to selected components and skip release activation |
| `--yes` | Accept routine prompts, including activation on a full install |

## Other updates and removal

Use `./deploy.sh --diff -c NAME` and `./deploy.sh --apply --no-reload -c NAME` for individual
components. `./rollback.sh --list` lists their backups. Native binaries have separate
`make native-install APPLY=1` and `make native-rollback APPLY=1` targets. These can restart
a running display unit.

To remove the shell release, use its dedicated restore command first. Preview unrelated managed
file removal with `./uninstall.sh` and use `./uninstall.sh --apply` only after reviewing the list.
Edited files and packages are retained. See [DEPLOYMENT.md](DEPLOYMENT.md) for per-file backups.
