# Mugen Shell on Lilith

## Baseline and scope

The development worktree is dotfiles-lilith, migration/lilith at 4d959ec plus pre-existing edits through compositor patch 0043. Main and holy-wood-dotfiles are separate trees. The installed Quickshell path links to ~/mugen-shell/shell. It matched the current QML sources with extra legacy tray, display and shader files. The installed Lilith and its build tree are under ~/.local/opt/lilith and ~/.local/src/lilith-stack/lilith-build. No active desktop processes or DRM devices are exposed here.

Graphify found the window scripts, lock tile and wallpaper pipeline. qmlmap and direct checks showed a fixed canvas row, an eager weather manager, a separate assistant session, a chat loader retained after first use, and an idle monitor using systemctl, dbus-monitor and four timers. The systemd user links enable both the assistant server and a distinct calendar notifier. The local CLI is shared by calendar and album art. Initial inventory counts 287 QML files, 143 Timer, 177 Process, 72 Connections, 35 Loader and 20 pragma Singleton declarations. These are source counts, including conditional components.

Quickshell 0.3.2 warns about its Qt 6.12.0 build against 6.12.1. AF_UNIX bind fails with EPERM for the private session bus and Quickshell IPC. A headless Lilith launch stopped at D-Bus setup. No /dev/dri, direct GPU, VRAM, wakeup or real session estimates. Qt offscreen cannot create a PanelWindow. The Settings process works independently with a private HOME/XDG, the same settings and cached palette, software renderer, empty media session, Game Mode off and no wallpaper player. Seven fresh opens including harness setup, samples 650 ms after Configuration Loaded. Baseline median 203 ms, RSS 109680 KiB, PSS 61989 KiB, shared clean 58916 KiB, shared dirty 0, 4 threads, 23 FDs, no remaining child. One 6 s idle sample gave 0 CPU ticks and 26 context switches.

## Implementation and verification plan

- [x] Remove unused modes, managers, assets, settings domains, legacy dispatch and wallpaper plumbing. Verify consumers and deployment inventory. (qml-refs, qmllint 0 critical, 105 deploy tests)
- [x] Inspect session lock and PAM independently of media and exercise isolated focus recovery. (4/4; real-world trigger still unproven)
- [x] Restore the eye using Quickshell Wayland idle inhibition. (rendered in the sandbox; idle timeout on real hardware still to observe)
- [x] Compact Settings, exercise lazy pages and compare isolated startup and closure. (one Loader for the selected page, heavy pages async, process quits on close; the settings worker's last edit was not adopted, see below)
- [x] Verify scripts, QML, critical activation paths and rollback. Record outstanding hardware tests. (below)

## Changes and focused tests

The fixed Lilith canvas row now instantiates its actual controls directly. Removed both unused side sections, their layout catalog and traditional workspace model. Removed assistant, weather, power popup, blur, module backdrop, surface controls, mode toggling, unused wallpaper adjustments, slideshow and awww transitions. The lock screen's own power actions are separate from the bar popup. mpvpaper genuinely supports keepaspect and panscan, so video sizing survives. Lilith handles stills, including bridge frames. The palette keeps the installed black bar, themed frame and dynamic ramp. Game Mode still uses the runtime flag and lilithctl animations. The settings watcher now reads through FileView, preserves unknown keys, serializes saves and refuses to overwrite malformed input. Wi-Fi and Bluetooth monitors are scoped to their views. Cava is scoped to actual visualizers.

The former keyboard sink called forceActiveFocus only on construction. A competing Qt item could retain focus across reactivation and swallow even the first key with a deferred restore. LockInput keeps local focus synchronously, independently of the media subtree. Tests reproduce the failure with competing focus and after a wake. MPRIS cannot authorize entry. The existing WlSessionLock and PamContext remain, with unlock only on PamResult.Success. The installed compositor routes the selected lock surface on creation and monitor re-enable. The exact real-world trigger and correlation with playback remain unproven. No credentials used. The private Qt mock covered failed authentication, retry and wake with/without media. Run QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software qmltestrunner -input tests/lock.

Git 16e8508 supplied the eye rig. The fixed canvas ordering omitted it. A transparent one-pixel bottom PanelWindow is mapped only for Caffeine, with empty input and no exclusive zone. The bar itself unmaps in fullscreen. Lilith checks enabled scene coordinates in checkidleinhibitor. A bottom layer stays below clients and avoids a fullscreen overlay. The icon and IPC read the enabled Quickshell IdleInhibitor bound to the live QWindow. The protocol has no server acknowledgement of policy. See [Quickshell](https://quickshell.org/docs/v0.3.0/types/Quickshell.Wayland/IdleInhibitor/) and [Wayland](https://wayland.app/protocols/idle-inhibit-unstable-v1). The session starts hypridle unconditionally. No persisted inhibition, stop/start toggle, dbus-monitor, polling or periodic blink. Exit releases the Wayland object. Manual lock and before-sleep remain separate.

## Resumed by Claude (2026-12-14), after Astra hit the usage limit

Kept all of Astra's work. Integrated from the worker worktrees in `/tmp/mugen-opt`: the hardened
`lib/lilith-activation.sh` and `tests/lilith-activation.sh` (install worker). Not adopted: the
settings worker's in-flight `SettingsFrame.qml` delayed `Binding` and `WifiSection.qml` edit (its test
hung, unverified; the shipped Loader already meets the spec). That worker's sandbox Quickshell
(`/tmp/mugen-opt/settings-test-managers`) was still running and was left alone.

Added: the Hyprland removal (`HYPRLAND_PURGE_HANDOFF.md`, D34), gamma-only `mugen-display`
(installed live), `fresh()` excludes `build/` and `native/target` in `tests/run.sh` (they filled the
tmpfs: 45/66 → 105/0), `make test` uses the Qt 6 `qmltestrunner` (`/usr/bin/qmltestrunner` is Qt 5
and exits 1 silently), the glob-safe systemd check in `validate.sh`, docs.

Verified: `make validate` 0 fail (1 warn: qml-index, refreshed by `make graph-update`);
`tests/run.sh` 105/105; `tests/lilith-activation.sh` pass; lock tests 4/4;
`./deploy.sh --activate-lilith` dry run clean on the live HOME.

Measured (isolated headless Lilith sandbox, 1920×1080, 25 s settle, 60 s window, same config copy;
not a real session):

| shell | RSS KiB | PSS KiB | threads | FDs | DRM KiB | CPU ticks/60 s | ctx sw | children |
|---|---|---|---|---|---|---|---|---|
| installed `~/mugen-shell/shell` | 215676 | 132070 | 15 | 74 | 75408 | 9 | 514 | 6 |
| repo shell (this work) | 210816 | 127646 | 15 | 54 | 75792 | 8 | 494 | 2 |

Children went from dbus-monitor ×4 + udevadm + rfkill to one MPRIS dbus-monitor + udevadm (Wi-Fi
and Bluetooth monitors only while their views are open). The live session also runs a separate
`yura-shell` Quickshell (about 137 MB RSS) and a hypridle `dbus-monitor`; both go with activation.
Not measured: VRAM on the NVIDIA GPU (the session renders on the iGPU), a real-session before/after
(needs activation and a re-login), Settings open time after Astra's change.

Pending (user): activation and re-login, then the purge steps in `HYPRLAND_PURGE_HANDOFF.md`;
on real hardware: Caffeine through an idle timeout, lock with media playing, screen recording.
Cursor: the task asked for Hand of Evil at 40, but D33 (same day, user's request) switched to
Skyrim at 24; left as D33 says. Going back is the rename D33 describes.

## Real session after activation (2026-12-14 23:50, `docs/reports/lilith/bench-litmugen-after.json`)

`scripts/lilith/session-bench.sh -d 60`, idle, same tool as `bench-lilith-real-dgpu-off.json`
(old shell, 2026-12-12). Session processes only (compositor, Xwayland, shells, daemons, portals):

| | session CPU % | RSS MiB | PSS MiB | shell processes |
|---|---|---|---|---|
| before (`bench-lilith-real-dgpu-off`) | 10.38 | 612 | 363 | mugen-shell 155 + yura-shell 84 PSS, mugen-ai 14 |
| after (`bench-litmugen-after`) | 0.79 | 476 | 276 | mugen-shell 167 PSS |

The main shell's PSS rose 12 MiB only because it no longer shares Qt pages with yura-shell (RSS is
216 MiB in both). Shell: 20 threads, 63 FDs, 3 event-driven children (MPRIS dbus-monitor,
`pactl subscribe`, backlight `udevadm monitor`), 4 CPU ticks in 30 s idle; Settings not running.
System "memory used" (2.1 GiB at the time) is dominated by apps outside the session: Equibop
736 MiB PSS, Claude Code 228 MiB. VRAM: the session renders on the Intel GPU; the NVIDIA GPU stayed
suspended (0 % awake), so there is no shell VRAM on it to measure.

A/B for the "1.0 GB idle" report (2026-12-14 23:58, isolated sandbox, same compositor and settings,
40 s settle, two runs each, main shell only): old tree PSS 183/178 MiB, MemAvailable drop
272/240 MiB; new tree 180/170 MiB, 246/218 MiB; i915 memory 56 MiB in all four. The old session
also ran yura-shell (84 MiB PSS) and `mugen-ai serve` (14 MiB), which are gone. The live "used"
figure (total − MemAvailable, about 1.0–1.1 GiB without apps) breaks down as: session processes
276 MiB PSS, Intel GPU buffers about 130 MiB (Lilith 93, shell 27), other user daemons about
145 MiB, root services incl. SDDM's Xorg about 200 MiB, kernel about 200 MiB, reserves about
100 MiB. Nothing in it grew with the migration.
