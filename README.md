# Rofacale (Beta)

Arch Linux desktop made of two parts:

- **Rofacale**, a fork of [Lilith](https://github.com/ohto121/lilith), the dwl-based
  infinite-canvas Wayland compositor (patches: `docs/LILITH.md`). It is the only graphical session.
- **Birthday**, a desktop shell based on [Mugen Shell](https://github.com/tmy7533018/mugen-shell)
  (Quickshell/QML).

> Beta: it changes often. Code, paths and packages still use the upstream names (`lilith`,
> `mugen-shell`) for now.

- **Game Mode** — one key drops the compositor's animations and the shell's motion to zero.
- **Power profiles** — morphing bolt/circle/leaf glyph and a liquid "symbiote" selector.
- **Screen recorder** — hardware-encoded (`gpu-screen-recorder`), survives shell reloads, with a
  recording gallery next to the screenshot inventory.
- **Tray menus** drawn as one spline with the bar, **app theme export** to Thunar/GTK/foot,
  automatic **crimson palette** for red wallpapers.

Details: [docs/FEATURES.md](docs/FEATURES.md) · look and motion rules: [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

> Screenshots are not included yet.

## Install

```bash
git clone <this repository> ~/Projects/dotfiles && cd ~/Projects/dotfiles
./install.sh --dry-run   # read the plan
./install.sh             # asks before every sudo step
```

Arch Linux (or a derivative on the official repos), normal user with sudo. The installer
detects your GPU(s), installs missing packages (full upgrade, never a partial one), builds the
pinned upstream Mugen Shell packages without their Hyprland parts, builds Lilith into
`~/.local/opt/lilith`, backs up any config it replaces, and never swaps a working driver.
Options and details: [docs/INSTALLATION.md](docs/INSTALLATION.md), [docs/HARDWARE.md](docs/HARDWARE.md).

**Tested on:** one Intel + NVIDIA (Turing) hybrid laptop. Other GPU setups are handled by the
detection logic and covered by fixture tests, but have not been run on real hardware —
see [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md).

Wallpapers and cursor themes are not shipped; add your own (`~/.local/share/mugen-shell/wallpapers/`).

## Everyday use

| | |
|---|---|
| `make` | list commands |
| `make doctor` | health check (read-only) |
| `make validate` / `make test` | static checks / end-to-end tests in a temp HOME |
| `make diff C=lilith` · `make deploy APPLY=1 C=lilith` | preview / apply repo changes |
| `make sync-check` · `make sync APPLY=1` | import edits made in the installed copy |
| `make rollback-list` · `make rollback APPLY=1` | undo the last deploy |
| `make graph-update` · `make qml Q=TrayMenu` | code index for AI agents |

How deploy, conflicts, backups and reloads work: [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).
Repository layout: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Working on it (incl. with Claude
Code or Codex): [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md), [AGENTS.md](AGENTS.md).

## Update / uninstall

`git pull && ./deploy.sh --diff && ./deploy.sh --apply` · `./uninstall.sh --apply`
(removes only files still identical to what was deployed; packages stay).

## Credits and license

Rofacale is a fork of **Lilith** by wh1tepearl and umix11
([upstream](https://github.com/ohto121/lilith), GPL-3.0-or-later); its patches in `compositor/lilith/`
keep that license. Birthday, in `config/quickshell/mugen-shell/`, is based on **Mugen Shell by
tmy7533018** ([upstream](https://github.com/tmy7533018/mugen-shell), MIT); local modifications are
listed in [docs/UPSTREAM.md](docs/UPSTREAM.md). Third-party components: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
This repository is released under the MIT License ([LICENSE](LICENSE)).
