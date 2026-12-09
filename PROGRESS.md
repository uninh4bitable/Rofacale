# PROGRESS

Bootstrap log. Machine-specific findings live in `local/NOTES.md` (gitignored).

## Status (2026-12-09): phases 1–10 done; local commits only, nothing published

| Phase | State | Output |
|---|---|---|
| 1 Discovery | done | live layout, ownership of each file, tool versions → `local/NOTES.md` |
| 2 Workspace | done | shell tree (449 files) + user configs copied with modes; originals untouched |
| 3 Sanitization | done | `.zshrc` home path generalised; host block → `configs/local.lua`; settings location verified empty |
| 4 Architecture | done | `manifest.tsv`, `packages/packages.tsv`, `upstream.env`, `lib/` |
| 5 Deployment | done | `deploy.sh` `sync.sh` `rollback.sh` `uninstall.sh`, state/backups under `$XDG_STATE_HOME/dotfiles` |
| 6 Installer | done | `install.sh`, `lib/hw.sh`, `scripts/hw/gen-hypr-local.sh`, `doctor.sh` |
| 7 AI context | done | `AGENTS.md`, `CLAUDE.md`, Graphify AST graph, QML index (`make qml-index`), post-commit hook |
| 8 Validation | done | `make validate` 0 fail; `make test` 16 scenarios pass |
| 9 Docs & Git | done | `README`, `docs/`, `LICENSE`, `THIRD_PARTY_NOTICES`; repo-local git identity, logical local commits |
| 10 First deploy | done | `hypr`, `hypr-local`, `zsh` applied on this machine (backup `20261209T145433-2651-deploy`); all components IN_SYNC |

## Next steps (need the user)

1. Optional packages (sudo): `sudo pacman -S --needed libva-nvidia-driver shellcheck gitleaks`,
   then `make validate` (enables shellcheck + gitleaks) and `make doctor` (VA-API warning should clear).
2. Publishing (later session): install `github-cli`, `gh auth login`, run gitleaks over the history,
   review `git ls-files`, create the remote and push. Commit email is public once pushed.
