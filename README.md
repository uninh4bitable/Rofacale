# dotfiles — LitMugen: Lilith + Mugen Shell (crimson)

Arch Linux desktop built on [Lilith](https://github.com/ohto121/lilith) (a dwl-based infinite-canvas
Wayland compositor, patched here: `docs/LILITH.md`) and
[Mugen Shell](https://github.com/tmy7533018/mugen-shell), a Quickshell/QML desktop shell, with a
dark crimson look, organic spring-driven animations and a few extra modules. LitMugen is the only
graphical session; Hyprland is not used.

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

The shell in `config/quickshell/mugen-shell/` is **Mugen Shell by tmy7533018**
([upstream](https://github.com/tmy7533018/mugen-shell), MIT) with local modifications listed in
[docs/UPSTREAM.md](docs/UPSTREAM.md). Third-party components: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
This repository is released under the MIT License ([LICENSE](LICENSE)).
