# Rofacale (Beta)

Arch Linux desktop made of two parts:

- **Rofacale**, a fork of [Lilith](https://github.com/ohto121/lilith), the dwl-based
  infinite-canvas Wayland compositor (patches: `docs/LILITH.md`). It is the only graphical session.
- **Birthday**, a desktop shell that is nothing but characters: lines of code, and rotten flesh
  growing around them. One Rust program without toolkit or GPU, about 2 MiB, asleep until something
  changes.

> Beta: it changes often. The compositor keeps its upstream name, `lilith`, in code and paths.

- **Game Mode** — one key drops the compositor's animations and the shell's motion to zero.
- **Power profiles, Night Light, recorder** — one key each on the number pad.
- **Screen recorder** — hardware-encoded (`gpu-screen-recorder`), survives the shell, with its
  recordings listed next to the screenshots.
- **Lock screen** of its own, **app theme export** to Thunar/GTK/Ghostty,
  automatic **crimson palette** for red wallpapers.

Details: [docs/FEATURES.md](docs/FEATURES.md) · look and motion rules: [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

> Screenshots are not included yet.

## Performance

The shell alone, in a private session: about 2 MiB (PSS) at rest and 3 MiB with a panel open, no GPU client. While the
bar can be seen it moves at some 15 frames a second, for about 1 % of one core; covered, hidden, locked or in Game Mode it
costs nothing. The local sampler `birthday-sentinel` ([docs/SENTINEL.md](docs/SENTINEL.md)) measures the whole desktop.

## Install

```bash
git clone <this repository> ~/Projects/dotfiles && cd ~/Projects/dotfiles
./install.sh --dry-run   # read the plan
./install.sh             # asks before every sudo step
```

Arch Linux (or a derivative on the official repos), normal user with sudo. The installer
detects your GPU(s), installs missing packages (full upgrade, never a partial one), builds the
shell and the native tools, builds Lilith into
`~/.local/opt/lilith`, backs up any config it replaces, and never swaps a working driver.
Options and details: [docs/INSTALLATION.md](docs/INSTALLATION.md), [docs/HARDWARE.md](docs/HARDWARE.md).

**Tested on:** one Intel + NVIDIA (Turing) hybrid laptop. Other GPU setups are handled by the
detection logic and covered by fixture tests, but have not been run on real hardware —
see [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md).

Wallpapers and cursor themes are not shipped; add your own (`~/.local/share/birthday/wallpapers/`).

## Everyday use

| | |
|---|---|
| `make` | list commands |
| `make doctor` | health check (read-only) |
| `make validate` / `make test` | static checks / end-to-end tests in a temp HOME |
| `make diff C=lilith` · `make deploy APPLY=1 C=lilith` | preview / apply repo changes |
| `make sync-check` · `make sync APPLY=1` | import edits made in the installed copy |
| `make rollback-list` · `make rollback APPLY=1` | undo the last deploy |
| `make graph-update` | code index for AI agents |

How deploy, conflicts, backups and reloads work: [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).
Repository layout: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Working on it (incl. with Claude
Code or Codex): [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md), [AGENTS.md](AGENTS.md).

## Update / uninstall

`git pull && ./deploy.sh --diff && ./deploy.sh --apply` · `./uninstall.sh --apply`
(removes only files still identical to what was deployed; packages stay).

## Credits and license

Rofacale is a fork of **Lilith** by wh1tepearl and umix11
([upstream](https://github.com/ohto121/lilith), GPL-3.0-or-later); its patches in `compositor/lilith/`
keep that license. Birthday and everything else here is our own, released under the MIT License ([LICENSE](LICENSE)),
except for the parts listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
