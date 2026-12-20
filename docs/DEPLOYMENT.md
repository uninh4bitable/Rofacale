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
- **options**: `reload=quickshell|systemd-user|none`, `root-link` (the target root may be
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
| `quickshell` | one explicit reload of the whole set, after the last write (below) |
| `systemd-user` | `systemctl --user daemon-reload`; changed timers `try-restart` |
| `none` | nothing (apps read the file on next start) |

`--no-reload` skips all of it. Never done automatically: restarting Lilith, logging out,
rebooting, restarting `mugen-shell.service`, or touching the transient `mugen-screenrec`
unit (an active recording lives there). Environment changes in `~/.config/lilith/session.local`
only reach apps started after the next login.

### Quickshell: one reload of the complete set

Quickshell hot-reloads when a watched file's content changes. It reloads on the first write
and misses events while that load runs, because each generation has its own watcher. A file
replaced by rename, as every deploy write is, is only noted as deleted, and its content is
checked on the next directory event. When the rename's own directory event arrives first, the
last file written goes unnoticed (Quickshell `src/core/generation.cpp`). A `touch` afterwards
changes nothing, because it reloads only on content. So a multi-file deploy used to leave the
shell on a mix of old and new files. Matching hashes on disk did not show it.

The shell answers `qs -p ROOT ipc call shell …` (`shell.qml`):

| Call | Effect |
|---|---|
| `hold` | `Quickshell.watchFiles = false`; expires after 120 s if the caller dies |
| `release` | watching on again; no reload |
| `reload` | `Quickshell.reload(false)`, which loads every file as it is now |
| `status` | `{generation, error, watching, pid}`: generation counts completed loads; error is the last failed load |

For each running shell whose files it will write, `deploy.sh --apply` does the following:
1. Hold.
2. Write everything. The order is `qmldir`, the rest in plan order, then the root `shell.qml`.
3. Call `reload`.
4. Wait up to 20 s (`DF_QS_WAIT_S`) for the generation to advance.

The result is one of these:
- **Loaded.** It reports "Quickshell reloaded the full set (generation N)".
- **Failed load.** Quickshell keeps the previous generation running. The deploy prints the error
  and exits 3; roll back or fix and deploy again.
- **Write fails part way.** The EXIT trap releases the hold without reloading, so the old
  generation keeps running.
- **No shell running.** The deploy warns and exits 0: the shell loads the files when it starts.

`rollback.sh --apply` follows the same steps. `--no-reload` skips the hold as well, so a
running shell then picks up the files as before. The lock screen, `lock-shell.qml`, is a
separate config that runs only while the session is locked, so it needs no reload.

Upgrade from a shell without the `shell` target (Stage 03). Such a shell cannot be held: it
reloads by itself on the first write and misses writes made while it loads. The first live
upgrade on 2026-12-20 hit this. With `shell.qml` written second, the old shell loaded the new
`shell.qml` before the new `Bar.qml` existed, failed, and kept its old generation. The deploy
waited 20 s and reported no shell. Now:

1. The root `shell.qml` is written last.
2. Before that write, the deploy waits until the old shell has finished the load the earlier
   writes started. It reads the shell's own log (`quickshell log`) for the last
   `Reloading configuration` / `Configuration Loaded` / `Failed to load configuration` event.
3. The final write starts a load of the complete set. To make sure the shell notices that last
   replace, the deploy creates and removes a `.dotfiles-tmp.*` file in the config root, as
   every atomic write does, and repeats this every 2 s while it waits. Each such event makes the
   shell compare its files with what it loaded. Only the new `shell.qml` has the `shell` target,
   so a shell that answers it is running that load. This upgrade reloads two or three times.
   Tearing down the old generations prints the old `Motion.qml` warnings for the last time.
4. If that load fails, the old generation keeps running, and the deploy prints the load error
   and exits 3. A shell that never answers is also an error.
5. If this deploy did not write `shell.qml` because an earlier one already had, a load that
   began part way through could answer. The deploy then reloads once more under reload control.

The partial loads in between run the new managers next to the old `shell.qml`. Caffeine then
has no persistent store and keeps its own state, so it still works. The deploy turns Caffeine
back on if it was on before, whether the upgrade succeeds or fails. `rollback.sh` writes in the
same order.

`scripts/lilith/test-deploy-reload.sh` checks this against a real shell in a disposable Lilith.
Six files carry IPC probes; the shell must answer the new revision from all of them after
exactly one reload. The script covers these deploys:
- consecutive and back-to-back deploys;
- a deploy with no changes;
- a set that fails to load;
- a write that fails part way;
- rollbacks.

`--engine` runs an older checkout's engine. `--from` upgrades from an older checkout's shell, and
`--upgrade-broken` first deploys a set that fails to load onto that shell.

### Caffeine across reloads

The inhibitor's on/off state is a `PersistentProperties` in `shell.qml`
(`reloadableId: "caffeine"`), so a hot reload keeps it. A new process or a new session starts
with it off, as it always has. The deploy records `caffeine active` before writing. If a reload
ever comes back with it off, for example on the upgrade from a shell without persistence, the
deploy turns it back on.

Shaders: QML loads `*.frag.qsb`. After editing a `.frag`, run `make shaders` before deploying;
`make validate` fails when a `.qsb` does not match its source.
