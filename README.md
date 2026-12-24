# Rofacale (Beta)

Arch Linux desktop made of two parts:

- **Rofacale**, a fork of [Lilith](https://github.com/ohto121/lilith), the dwl-based
  infinite-canvas Wayland compositor (patches: `docs/LILITH.md`). It is the only graphical session.
- **Birthday**, a desktop shell that is nothing but characters: lines of code, and rotten flesh
  growing around them. One Rust program without toolkit or GPU, about 2 MiB, asleep until something
  changes. It began as [Mugen Shell](https://github.com/tmy7533018/mugen-shell).

> Beta: it changes often. The compositor keeps its upstream name, `lilith`, in code and paths.

- **Game Mode** — one key drops the compositor's animations and the shell's motion to zero.
- **Power profiles, Night Light, recorder** — one key each on the number pad.
- **Screen recorder** — hardware-encoded (`gpu-screen-recorder`), survives the shell, with its
  recordings listed next to the screenshots.
- **Lock screen** of its own, **app theme export** to Thunar/GTK/foot,
  automatic **crimson palette** for red wallpapers.

Details: [docs/FEATURES.md](docs/FEATURES.md) · look and motion rules: [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

> Screenshots are not included yet.

## Performance

Measured on the test laptop with the local sampler `mugen-sentinel`
([docs/SENTINEL.md](docs/SENTINEL.md)): a clean desktop, three 60 s idle windows and
20 minutes of samples, the same protocol before and after each change.

| Idle desktop | Before (Stage 01) | After Stage 02 |
|---|---:|---:|
| Shell memory (PSS) | 200.7 MiB | 116.1 MiB (−42 %) |
| Shell CPU | 0.15 % | 0.15 % |
| Whole system RAM in use | 1431 MiB | 1332 MiB |
| Swap · NVIDIA GPU suspended · Intel RC6 | 0 · 100 % · 99.7 % | 0 · 100 % · 99.8 % |

Those are of the shell that ran in Quickshell. The one of today, alone in a private session, takes
about 2 MiB (PSS) at rest and 3 MiB with a panel open, where that one took 112–168 (D58). The whole
desktop has not been measured again yet.

Stage 03 cuts the helper processes the shell starts while a panel is active, without
changing what it shows: audio changes 763 → 86 a minute, the open wallpaper picker
510 → 80, music position reads 61 → 10, measured in private test sessions with
`scripts/lilith/test-pulse.sh`. Method and limits:
[Stage 02](docs/PULSE.md), [Stage 03](docs/CORTEX.md).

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
keep that license. Birthday, in `native/birthday-shell/` and `config/birthday/shell/`, began as **Mugen Shell by
tmy7533018** ([upstream](https://github.com/tmy7533018/mugen-shell), MIT); what came from there is
listed in [docs/UPSTREAM.md](docs/UPSTREAM.md). Third-party components: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
This repository is released under the MIT License ([LICENSE](LICENSE)).
