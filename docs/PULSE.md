# Stage 02 delivery · handoff for Stage 03

> Written for the shell that ran in Quickshell, until D58 (2026-12-23). Kept for its method and numbers.

Stage 03 is delivered in [Cortex](CORTEX.md). Keep the [Stage 01 evidence](METABOLISM.md) and
the Stage 02 synthetic controls separate. The host report, traces, lock
previews, rejected variants and QML review live under ignored
`local/sentinel/stage02/`. The source changes and optional user policy can
be evaluated independently.

## Lock first

The former lock depended on a removed AI component. Its import failure prevented
the Wayland lock from being requested. The terminal now uses the shell palette,
pixel geometry, masked input and PAM feedback. It retains the bar morph, clock,
calendar, media controls, power holds and per-output Wayland lock surfaces.
The locker runs separately from the bar. Authentication requires the local PAM
configuration and a working Quickshell build. Check that the built and running
Qt versions match before testing a real lock.

The previous idle client's mode 3 depended on a compositor-specific lock
notification missing from Lilith. [The upstream implementation](https://github.com/hyprwm/hypridle/blob/v0.1.8/src/core/Hypridle.cpp)
also launches the normal pre-sleep command asynchronously. Mugen Idle replaces
it with one Rust process. Wayland tracks idle and honours Caffeine. A blocking
poll covers the compositor, system and user buses, settings changes and child
exits. The session client accepts ScreenSaver cookies and logind idle blocks.
It reads `lockTimer.minutes`, `idle.suspendMinutes` and `idle.dpmsMinutes`
directly from the shell settings. Zero disables the latter two. Replacing
unrelated settings leaves deadlines intact. The defaults are 10, 30 and 0.

On PrepareForSleep it keeps the delay FD through the locker's synchronous
`--instant` confirmation. The lock runs in a separate transient user scope
so restarting the idle client leaves PAM and the lock watcher intact. Resume
reacquires the inhibitor and restores the output. Idle suspend calls `birthday-lock.sh --suspend`. The PID, secure stamp and live
`WlSessionLock.secure` must agree and the locker must be clear of input and
authentication. The independent `--instant` hook prepares for sleep and clears
stale input. The first submission checks logind's `PreparingForSleep`. A failed
probe leaves the locker engaged and allows a retry. If logind is unavailable,
restore its accessibility before trying to unlock. External sleep requests
are subject to [logind's delay limit](https://systemd.io/INHIBITOR_LOCKS/).
A compositor lock failure cannot veto all external sleep requests.

## Ownership and tradeoffs

| Component | Lifetime and verification rationale |
|---|---|
| Bar and tray | Preserve the rendering surface, high-water geometry, animation clocks, motion, shaders, game and fullscreen policy. Clip exiting pages to the same animated face. A smaller surface needs physical frame tests. |
| Panels | Fourteen synchronous inline Loaders share a small exit guard. Remove input on close and recheck opacity and pending writes on the next event turn. A rapid reversal keeps the instance. Display, bookmarks and power profiles already gate on opacity. Loading QML URLs on first use delayed registration and was discarded. |
| Launcher | Keep the unscrolled home view warm for 1.5 seconds after close to amortize rapid reopenings. Skip this for searches, open groups, drags and menus. Home has no duplicate results model. Only the selected tile owns the heartbeat effect. State writes keep the owner alive. Disarm delayed focus after a switch. Keep desktop search IPC synchronous. |
| Notifications | Keep the receiver, history, suppression and hover timers. Load the body through the last opacity frame and bound icon decode sizes for the popup and history. |
| Screenshots and recordings | The screenshot list, directory watcher and delegates belong to the open gallery. Deletion signals a refresh. Keep capture, copy and deletion jobs outside it. Recording inventory is part of the status API and remains live. |
| Clipboard | Drop history previews, search text and thumbnail tokens on teardown. Ignore late reads when closed. Cliphist and the mutation queue retain ownership of the actual data and operations. |
| Wi-Fi and Bluetooth | Keep the page through connect, pair, remove, power and configuration operations. Late Wi-Fi success cannot close a different panel. A draft prevents idle dismissal. |
| Wallpaper | Assign the model to the visible view. Restore selection by path and guard delayed keyboard focus. Keep wallpaper playback, palette extraction and export in their existing owners. |
| Audio | Gate speaker and mic visualization on availability. Reuse the existing monitor restart and debounce for reconnection. Keep the usual visual decay, MPRIS events and Game Mode. |
| Timers, brightness and other controls | Only presentation is disposable. Timer deadlines, brightness events, battery alerts, Caffeine, Night Light, recorder state, calendar and Settings retain their owners. No new idle polling or service. |

The largest synthetic reduction came from allocator policy. The optional
[example](examples/60-mugen-metabolism.conf) applies to user
`birthday.service` only. It limits [jemalloc](https://jemalloc.net/jemalloc.3.html)
arenas and retention and requests ordinary pages in this process. It adds no
background purger. Reclamation still depends on allocation activity. Check
CPU tails, memory recovery and frame times under load before retaining it.
Private helpers inherit the environment. The launcher, IPC, notification
actions, wallpaper script and external viewers drop the scoped variables
before starting programs. The allocator regression verifies this with a
disposable executable whose name contains an equals sign. Do not set them in the session environment or preload a
new allocator.

## Reproduce

From the development checkout with the installed Lilith prefix and built
client fixtures, run the following in a development environment.

```sh
make validate-fast
make validate
make test
make diff C=birthday
scripts/lilith/test-metabolism.sh
scripts/lilith/test-metabolism.sh --allocator
BIRTHDAY_TEST_INTEL=1 scripts/lilith/test-metabolism.sh --allocator
for s in cold-idle warm-idle panels panzoom theme fullscreen; do
  scripts/lilith/test-sentinel.sh "$s" 12
done
scripts/lilith/test-sentinel.sh soak 1800
```

The lifecycle regression requires `vinput` under
`tests/lilith/clients/vinput/target/release/`. It uses a private PID namespace,
virtual keyboard, temporary PAM service, synthetic credentials and mock
power commands. A Rust test-only login manager checks the actual delay FD over
a private D-Bus connection. Its shortened clock is absent from release builds.
The Intel variant exposes one Intel render node in the
private desktop and checks the bar has a render FD. It makes no physical
display or input changes. The Sentinel harness requires the release sampler and
`plock` for fullscreen. Use one isolated session at a time. Compare runs with
the same resolution, renderer, sampling, fixtures and load. The private
control harness records the exact four-way comparison. Headless pixman cannot
establish hardware residency or presentation latency.

## Private Quickshell build

Check `/usr/bin/quickshell --version -vv`. A mismatch can be resolved for
Mugen alone. Follow the [Quickshell build guide](https://quickshell.org/docs/v0.3.2/guide/install-setup/)
and the [Arch recipe for the corresponding release](https://gitlab.archlinux.org/archlinux/packaging/packages/quickshell/-/raw/0.3.2-1/PKGBUILD).
Verify the archive against the package recipe. Build the same release against
the installed Qt with jemalloc, PAM and Wayland session lock enabled. Compare
feature flags and dependencies with the packaged executable. Use
`BIRTHDAY_TEST_QS=/absolute/path/to/quickshell` on the lifecycle tests above
before installing. Keep the source, build log, checksum and rollback information
in private storage.

Install the executable as `~/.local/opt/mugen-quickshell/<version>/bin/quickshell`
with the upstream license. During maintenance, point the sibling `current`
symlink at that version and install the [service override](examples/50-mugen-local-qt.conf)
under the user `birthday.service.d` directory. This example assumes the
stock command line. Inspect existing overrides before applying it. Reload
the user manager. The same path is preferred by the locker, dialogs and IPC
scripts. The scripts fall back to packaged binaries when the link is absent.
The unit explicitly needs the link for as long as its override is in place.
After any Qt update repeat the version and isolated lock checks. To switch
back once the package matches, retire both the override and the link in one
maintenance window, reload the manager and restart the bar. Keep the versioned
copy until the packaged runtime passes the lock tests.

## Authorized deployment only

1. Save the existing user idle configuration and note the running unit, package
   versions and any user overrides. Check `systemctl --user cat birthday.service`,
   `pacman -Q quickshell qt6-base qt6-declarative`, `ldd /usr/bin/quickshell`,
   the PAM service and the pre-sleep hook. Resolve ABI warnings first. Choose an
   unlocked maintenance window with no recording, capture or pending settings
   write and a known recovery path for the session.
2. Build `make native`. Compare the three settings above with the previous
   listener times. Review custom listeners separately before migrating. Preview
   `./deploy.sh --dry-run -c birthday -c birthday-idle -c lilith --prune`.
   The only session-script change should be the idle unit name. Inspect any
   other drift before proceeding. Keep a copy of the previous binary, settings,
   idle config and activation state. Stage `native/target/release/birthday-idle`
   at `~/.local/bin/birthday-idle` with mode 0755. Avoid overwriting a running inode.
3. Hold a temporary sleep inhibitor during maintenance. Stop the former user
   idle client and bar to avoid auto-reloading partial changes. Apply the
   reviewed plan with `--apply` in place of `--dry-run` and add `--no-reload`.
   Record the backup ID. Run `systemctl --user daemon-reload` and
   `systemctl --user start birthday.service birthday-idle.service`. Confirm
   stable PIDs, IPC and the Mugen sleep delay in `systemd-inhibit --list`.
   Retire the old user idle config and mask the old user unit if still installed.
   Recover the previous files and user units on failure. Keep the machine
   attended until the real locker and PAM have been checked.

4. Optionally test the allocator as a second change. Only use it with a
   jemalloc-linked Quickshell and no conflicting policy. Preserve any prior
   file at that path. The sample is outside the manifest.

```sh
drop=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/birthday.service.d/60-mugen-metabolism.conf
test ! -e "$drop" && install -Dm644 docs/examples/60-mugen-metabolism.conf "$drop" &&
  systemctl --user daemon-reload && systemctl --user try-restart birthday.service
```

5. For rollback, remove only the newly added drop-in or restore its backup,
   reload the user manager and try-restart the bar when safe. To revert the
   tree inspect `./rollback.sh --show ID` and `./rollback.sh --restore ID`,
   then use `./rollback.sh --restore ID --apply` and try-restart the bar.
   To revert the idle migration, stop the new unit while the desktop is
   unlocked, restore the previous binary, startup entry, user-unit state and
   saved configuration, reload the user manager and start the previous idle
   client. Apply multiple backup IDs in reverse order. The original tree has
   a known broken locker. Keep the machine attended and verify a working
   locker before relying on sleep after a rollback.

## Physical acceptance

- Confirm all outputs are opaque including after hotplug. Run the installed
  locker manually, verify the secure marker under `$XDG_RUNTIME_DIR/birthday/`,
  retry after a rejection and verify PAM success, cleanup, focus and bar
  restoration. Test idle lock, guarded sleep, external sleep, wake while
  typing, Caffeine and a second sleep. Inspect the private lock log and user
  journal. Never run the PAM fixture against the real desktop.
- Repeat launch, search, navigation, Escape and immediate reversal for every
  panel. Switch palettes mid-transition. Confirm tray, symbiote and
  Cyberpsicosis animation, Game Mode, reduced motion, Settings, calendar,
  popup replacement/history and fullscreen suppression. Cycle wallpaper
  list/grid with static and animated media. Verify playback, source changes,
  microphone, reconnection, brightness, power, Night Light and battery.
- On disposable content only, start and close a recording panel, stop through
  IPC, inspect the gallery, take a screenshot, copy and remove a test item.
  Exercise clipboard deletion during close, timer expiry, a pending Wi-Fi
  connection and Bluetooth pairing. Verify Equibop, XWayland and fullscreen
  keyboard routing. Keep actual personal recordings out of all tests.
- At the same display mode, record first and repeated interaction with a
  high-speed camera. Compare input to first changed frame and full transition,
  missed refreshes and p50/p95 across at least 30 reversals per variant.
  Correlate with Sentinel CPU, DRM and RC6. Reject flicker, blank frames,
  input regressions or lasting growth. Synthetic IPC time measures registration.

## Clean reference

Use [the deferred procedure](SENTINEL.md#stage-02-deferred-reference)
after a stable rollout. Compare the accepted Stage 01 directory in
`local/sentinel/STAGE01.md` with the exact new printed directory. Use
`A` and `B` for those paths, respectively.

```sh
S=$PWD/native/target/release/mugen-sentinel
"$S" detail "$B/idle.json" | cmp - "$B/report.md"
"$S" detail "$B/stability.json" | cmp - "$B/stability.md"
"$S" compare "$A/idle.json" "$B/idle.json" --relative-pct 5 > "$B/delta.md"
```

Inspect warnings, identity and setup throughout, including the first and last
minute of the 20-minute trace. Keep allocator variants separate. Update only
the private host record with accepted results. Carry remaining costs and
unverified physical checks forward. Pulse remains pending.
