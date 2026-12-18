# Known limitations

- **Installer coverage.** Tested end to end only in `--dotfiles-only` mode against a temporary
  `HOME`, plus `--dry-run` of the full flow. Package, AUR, upstream-build and driver steps were
  not executed during development (they change the system). Treat the first full run on a new
  machine as supervised.
- **Hardware.** Real-hardware validation: one hybrid Intel + NVIDIA Turing laptop (detection only).
  Other topologies are covered by fixtures that test decision logic, not drivers.
- **Arch derivatives.** Only distributions using the official Arch repositories are expected to
  work. Distributions with their own driver tooling (Manjaro's `mhwd`, CachyOS kernels) may need
  `--no-drivers`.
- **Upstream sync is manual.** The shell is vendored whole; moving to a newer upstream commit means
  merging by hand (`docs/UPSTREAM.md`).
- **QML in Graphify.** No native extractor: QML relations live in `docs/generated/` (regex-based,
  import-resolved). Dynamic `Loader` sources, JS-built commands and objects passed through
  properties are not resolved.
- **Graph deletions.** `graphify update` refuses to shrink the graph unless forced; after deleting
  files use `make graph` (forced rebuild).
- **Reload granularity.** Environment variables set in `session.local` reach only apps started after
  the next login. Quickshell reload is Quickshell's own file watcher.
- **Backups grow.** No automatic pruning of `$XDG_STATE_HOME/dotfiles/backups`.
- **Privacy scanner** is pattern-based (no gitleaks in this environment). It can miss novel token
  formats and can flag harmless strings (`--allow-flagged` after review). Run gitleaks before publishing
  if available.
- **Assets not shipped.** Wallpapers and the cursor theme (`Skyrim-by-ru5tyshark-cursors`) have no clear redistribution
  license; users supply their own.
- **Cursor size.** The theme ships 24, 32, 48 and 64 px and the session uses 24. Its `forbidden`
  cursor (also `not-allowed`, `no-drop`) holds 64 px bitmaps at every size, so it is drawn large.
- **Performance.** `deploy.sh` hashes every managed file (~470) on each run: a few seconds.
