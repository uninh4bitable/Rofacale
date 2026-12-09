# Deployment, reverse sync, backups, rollback

All four tools are **dry-run by default**; writing needs `--apply`.

```bash
./deploy.sh                        # plan for everything
./deploy.sh -c mugen-shell --diff  # plan + unified diff for one component
./deploy.sh -c mugen-shell --apply # write it (backup first, then minimal reload)
./sync.sh                          # what was edited in the installed copy
./sync.sh --apply                  # import those edits into the repo
./rollback.sh --list               # backups
./rollback.sh --restore last --apply
```

Make equivalents: `make deploy-check|diff|deploy APPLY=1|sync-check|sync APPLY=1|rollback-list|rollback APPLY=1`, with `C=<component>`.

## Manifest

`manifest.tsv`, TAB-separated: `component source target policy options`.

- **target roots**: `@CONFIG` `@DATA` `@STATE` `@CACHE` (XDG variables, defaults when unset or
  relative) and `@HOME`. Targets must stay under `$HOME`; `..`, `//`, `./`, tabs and newlines
  are rejected when the manifest is loaded.
- **policy**: `managed` (kept equal to the repo), `seed` (copied once, then machine-owned),
  `generated` (like seed; content from `local/<source>` if present, else the `gen=` script).
- **options**: `reload=hyprland|quickshell|systemd-user|none`, `root-link` (the target root may be
  a symlink, e.g. a checkout; writes still must stay inside its real path), `private`
  (never imported by sync), `host`, `exclude=glob;glob`.
- Exec bits come from the repo file mode. Directory entries deploy every file under them except
  global excludes (`__pycache__`, `*.pyc`, `.qmlls.ini`, editor backups).

Adding a component = one manifest line (+ its packages in `packages/packages.tsv`).

## Three-way classification

For every managed file: **R** repo hash, **L** installed hash, **B** hash recorded at the last
deploy/sync (`$XDG_STATE_HOME/dotfiles/state.tsv`). Hash = sha256 + exec bit.

| Status | Condition | deploy | sync |
|---|---|---|---|
| `IN_SYNC` | L = R | records B | — |
| `CREATE` | L absent, no B | writes | `NOT_INSTALLED` |
| `UPDATE` | L = B ≠ R | writes | — |
| `LIVE_CHANGED` | R = B ≠ L | skips | imports |
| `CONFLICT` | all differ, or no B and L ≠ R | skips (`--force` takes repo) | skips (`--force` takes installed) |
| `LIVE_DELETED` | L absent, R = B | skips (`--force` recreates) | — |
| `REPO_DELETED` | file removed from repo, L = B | kept (`--prune` removes) | — |
| `UNSAFE` | symlink escape, non-regular target, link in path | refuses to apply | refuses |
| `SEED_KEPT` | seed/generated target exists | never touched | `MACHINE_OWNED` if it differs |

`deploy.sh --apply --adopt` records the installed files as B without writing anything: use it
once on a machine whose configs predate the repo, so intentional repo edits show as `UPDATE`.

## Writes

Each file: backup pre-image → copy to `.dotfiles-tmp.*` in the same directory → `chmod` →
`mv` (atomic rename). A failure stops the run, leaves no temp file, marks the backup `FAILED`,
saves state for the files already written and prints the rollback command. Re-running deploy
finishes the rest. Files are never deleted except by `--prune` or a rollback of a creation.

## Backups

`$XDG_STATE_HOME/dotfiles/backups/<timestamp>-<pid>-<op>/` (outside the repo):
`meta` (op, date, repo commit, args, complete/failed), `index.tsv`
(`n  before-hash  after-hash  target`), `files/<n>` (pre-image, `cp -p`). Never committed,
never indexed. Prune old ones by hand when `make doctor` shows them growing.

## Rollback

`--restore ID|last` lists each file as `RESTORE`, `ALREADY` or `CONFLICT` (changed after that
operation). Restore puts back the pre-image, or removes the file if the operation created it;
it only touches files listed in that backup, re-validates every target against the manifest,
and is itself backed up (so it can be undone). `--only PATH` restores a single file.

## Reverse sync and privacy

`sync.sh` never imports: `private`/seed/generated entries, files with private names
(`.env*`, keys, `*history*`, databases, `auth.json`, cookies…), or files whose content matches the
privacy scanner (private keys, API tokens, credential assignments, MAC addresses, absolute
`$HOME` paths). Those show as `PRIVATE_NAME` / `FLAGGED_*` with line numbers but never the value.
`--allow-flagged` exists for false positives: review the file first. New files that exist only in
an installed directory are listed as `NEW_LIVE` and imported with `--new`.

## Reload after deploy

| reload= | Action (live session only) |
|---|---|
| `hyprland` | `Hyprland --verify-config`; reload with `hyprctl reload` only if it verifies |
| `quickshell` | none: Quickshell watches its config and hot-reloads by itself |
| `systemd-user` | `systemctl --user daemon-reload`; changed timers `try-restart` |
| `none` | nothing (apps read the file on next start) |

`--no-reload` skips all of it. Never done automatically: restarting Hyprland, logging out,
rebooting, restarting `mugen-shell.service`, or touching the transient `mugen-screenrec`
unit (an active recording lives there). Environment changes in `local.lua` (`hl.env`) only
reach apps started after the next login.

Shaders: QML loads `*.frag.qsb`. After editing a `.frag`, run `make shaders` before deploying;
`make validate` fails when a `.qsb` does not match its source.
