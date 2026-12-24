# Stage 03 delivery · handoff for Stage 04

> Written for the shell that ran in Quickshell, until D58 (2026-12-23). Kept for its method and numbers.

Stage 03, Mugen Pulse, makes the shell's resident sources follow events instead of
fixed polls where the event is reliable and cheaper in total, helpers included
(D41). It keeps every feature, animation and refresh rate, and Stage 02's memory
work (D38–D40, [Pulse](PULSE.md)). See the [accepted reference](#result-2026-12-20-accepted)
and Stage 03.5 notes below. The next set of experiments is in the
[Stage 04 delivery](ECLIPSE.md).

## What changed

| Source | Before | After |
|---|---|---|
| Countdown (`lib/TimerManager.qml`) | 200 ms poll while a timer runs | one wake per displayed second, re-armed 10 ms after each boundary and at `endTime`; display and alarm timing unchanged |
| Audio (`AudioManager.qml`) | per `pactl subscribe` burst, eight helper pipelines (`pactl`, `grep`, `awk`, `tr`… about 37 processes, 43 ms CPU) | one `pactl -f json` snapshot of server, sinks and sources (4 processes, 8 ms); device lists rebuilt only when they change; overlapping requests coalesce |
| Music position (`MusicPlayerManager.qml`) | `playerctl position` every second while the panel shows a playing track | playhead extrapolated every second as before; re-read at once on `Seeked`, player or track change and debounced bus events, then every 5 s while the player keeps time (within 5 %, at least 50 ms), every second otherwise |
| Wallpaper thumbnails (`WallpaperManager.qml`, `scripts/sync-wallpaper-thumbs.sh`) | every 2 s with the picker open: list, then a thumbnail sync forking `tr` per file | the same 2 s list now carries modification times; the sync runs only when the list or a time changes, and reads colours with a shell builtin |
| IPC (`lib/IpcRouter.qml`) | `music now_playing` without playhead | adds `position` and `duration` (what the open panel shows) |

Everything else was audited and kept; see [Kept polling](#kept-polling).

New tools, none resident:

- `mugen-sentinel pulse PID` ([Sentinel](SENTINEL.md#activity-of-one-process-stage-03)):
  children started by name, context switches per thread, CPU, threads and
  descriptor kinds over one window. `stage03` adds five minutes of it to the clean
  reference.
- `scripts/lilith/test-pulse.sh`: one shell tree in a disposable Lilith with a
  private PipeWire, session bus and the test MPRIS player
  `tests/lilith/clients/mprisd`; measurement plus functional checks per scenario.

## Evidence

Private headless Lilith on the Intel render node (`BIRTHDAY_TEST_INTEL=1`, as the
desktop renders), default settings, panel auto-close off. `A` is the Stage 02
tree frozen before any change, `B` this tree. Runs alternate A and B; each value is
the median of the runs shown, a 60 s window unless noted. Wakeups are voluntary
plus involuntary context switches of the shell's threads; spawns are a lower bound
(5 ms polling of the child list). Raw JSON stays under ignored `local/sentinel/`.

| Scenario (runs A/B) | Measure | A (Stage 02) | B (Stage 03) |
|---|---|---:|---:|
| Idle (3/3) | shell CPU % · switches/min · spawns/min | 0.00 · 44 · 6 | 0.02 · 46 · 5 |
| Countdown running, panel closed (3/3) | main-thread switches/min · all threads · CPU % | 886 · 2193 · 0.23 | 670 · 2063 · 0.22 |
| Countdown expiry (2×5 / 2×5) | start → `alerting` seen over IPC, median of 10 (2 s timer) | 2.027 s | 2.023 s |
| Audio, one change every 3 s (2/2) | helper processes/min | 763 (`bash`, `grep`, `pactl` 180 each, `tr` 60…) | 86 (`pactl` 60, `bash` 20) |
| | CPU ticks of reaped helpers · shell CPU % | 86 · 1.08 | 18 · 1.02 |
| | volume key → shell value, median of 10 | 0.114 s | 0.114 s |
| Music panel open, playing (2/2) | `playerctl` runs/min | 61 | 10 |
| | playhead error after `Seeked` | 0.96 s | 0.05–0.10 s |
| | worst error at 1.5× rate · after a silent jump | 1.44 · 0.71 s | 1.29 · 0.81 s |
| Wallpaper picker open, 18 files (2/2) | spawns/min | 510 (`bash` 313–353, `tr` 134–148) | 80 (`bash` 30–38, `find`, `sort` ~20) |
| | shell switches/min · reaped helper ticks | 778 · 87 | 184 · 12 |

Functional checks passed for A and B in every run (28 runs, no failure). Music
CPU (about 5.5 % in both) is the open panel's own animation in a software-paced
headless output, not the position source. Idle CPU is below the 10 ms tick
resolution in both.

The live session (read-only, 15 minutes, clock seconds and Caffeine on) showed
the same idle profile as the sandbox: 0.13 % CPU, about 6 main-thread wakes a
second, two render threads at the one frame a second the seconds clock needs,
and one `cat` every 10 s from the battery read. Nothing else was spawned.

## Kept polling

| Source | Why it stays |
|---|---|
| Battery, `cat` of sysfs every 10 s | a cold read of the pair is an ACPI EC round trip (about 8 ms) under any mechanism; the spawn adds about 0.5 ms per 10 s. UPower would D-Bus-activate a resident system daemon (inactive here); a blocking `FileView` read would stall the GUI thread |
| Clock, one frame a second | the setting shows seconds; without it the bar redraws once a minute |
| `pactl subscribe`, `dbus-monitor` (MPRIS), `udevadm monitor` (backlight) | already event sources; about 0 CPU, 0.3–1.7 MiB PSS each |
| Notifications and calendar, 60 s | date roll-over and relative times; negligible |
| Wallpaper list, 2 s while the picker is open | `find -L` follows symlinked folders two levels deep, which one directory watch does not cover; the list is three short processes and runs only while the picker is open; the expensive sync is what became event-led |
| Bluetooth RSSI, recorder tick, lock animations | run only while scanning, recording or locked |
| Brightness 2 s, lock 60 s | fallbacks that run only when their monitor has failed |

## Threads and descriptors

Stage 02's clean reference had Mugen at 19 threads (Stage 01: 16) and Lilith at 122
descriptors (114). Repeated private sessions of the Stage 01 tree, the Stage 02
tree and this tree, with 3 rounds of 15 panels and 3 Caffeine cycles, showed:

- Lilith stays at 52 descriptors in every tree and round without Caffeine.
- The shell returns to its baseline after each round. The first round adds pooled
  Qt threads that expire after 30 s. Mesa's shader-cache queues (`disk$N`) vary
  between runs (2–4) independently of the tree.
- Caffeine on maps a 1×1 inhibitor window with its own GL context: +1 render
  thread, +2 `gdrv0`, +2 `traceq0` (5 threads) in the shell, and +7 descriptors in
  Lilith (6 dma-buf, 1 shm). All of it goes away when Caffeine is turned off, in
  every cycle.

The live session runs with Caffeine on. Neither earlier capture recorded the
Caffeine state, so the most likely reading of +3 threads and +8 descriptors is
Caffeine on at the Stage 02 capture, partly offset by `disk$N` variance. It is
consistent with the evidence, not proven; it is not a leak and not growth. The
`stage03` capture records Caffeine, the seconds setting and descriptor kinds so
the next comparison can attribute them.

## Tests

- `scripts/lilith/test-pulse.sh` scenarios pass on B: countdown remaining and
  expiry latency (5 runs); wallpaper first sync, a new file, an in-place edit and
  the list; audio latency of 5 volume changes, value, default-sink switch, mic,
  `set_volume` IPC, server loss and recovery; music steady, `Seeked`, a silent jump,
  1.5× rate, pause, resume and player reads; 3 rounds of panel and Caffeine cycles.
- `cargo test --locked -p mugen-sentinel` (unit and CLI, including a `pulse`
  fixture), clippy and rustfmt clean; `mprisd` clippy clean.
- `make validate`, `make validate-fast`, `qmllint` without new warnings (AudioManager
  36 → 4, MusicPlayerManager 20 → 19), shellcheck on the new scripts. The thumbnail
  script output is byte-identical to the previous one, including a colour file
  without a final newline and an empty one.

## Limits and regressions

- No known functional regression. A silent playhead jump (a player that changes
  position without `Seeked`, which MPRIS requires) is corrected within 5 s instead
  of 1 s; any track, status or player change still re-reads at once.
- Not checked on the physical desktop: real audio hardware hot-plug, Bluetooth
  sinks, real MPRIS players (Spotify, browsers, mpv) and the recorder. Run the
  checks below before accepting.
- The sandbox renders without vsync to a headless output; frame counts there are
  not presentation measurements.

## Deploy and rollback

Only when the user asks; never while recording or with a pending settings write.

```sh
./deploy.sh --dry-run -c birthday     # expect 6 UPDATE, nothing else
./deploy.sh --apply -c birthday       # prints the backup ID; Quickshell reloads
```

Then check on the desktop: a countdown to expiry and its alarm, volume and mute
keys with the OSD, a sink switch and a headset, microphone mute, a music track with
seek, pause and a player change, the wallpaper picker with a new file, and `qs-ipc.sh
music now_playing`. Rollback: `./rollback.sh --show ID`, then `./rollback.sh
--restore ID --apply`. Nothing else is touched: no unit, package, Lilith or setting.

## Deferred reference

After deploying and a stable day, close external apps and run
`make sentinel-pulse` ([procedure](SENTINEL.md#stage-03-deferred-reference)). Compare
with the Stage 02 directory from `local/sentinel/STAGE02.md` as in
[Pulse](PULSE.md#clean-reference), and read `pulse-shell.json` and
`pulse-lilith.json` beside `install.txt` (Caffeine, seconds). Record accepted
results only in the private host index.

### Result (2026-12-20, accepted)

Pulse was deployed and captured on a fresh boot with Caffeine on, as for Stage 02.
Both reports replay exactly. `compare` against Stage 02 returns 0. Against Stage 01
it returns 1, only for the two alerts Stage 02 already had (+3 shell threads,
+8 compositor descriptors). Both stay fixed over 280 samples.

| Idle median | Stage 01 | Stage 02 | Stage 03 | 03 vs 02 |
|---|---:|---:|---:|---:|
| Global RAM MiB | 1430.94 | 1332.43 | 1318.34 | −1.06 % |
| Shell PSS / USS MiB | 200.72 / 185.06 | 116.10 / 100.88 | 116.06 / 100.88 | −0.04 % / 0.00 % |
| Shell CPU % (20 min, with children) | 0.163 | 0.157 | 0.171 | +1 tick/min, within range |
| Shell threads / FDs | 16 / 65 | 19 / 62 | 19 / 62 | = |
| Lilith PSS MiB / FDs | 40.58 / 114 | 40.62 / 122 | 40.58 / 122 | −0.11 % / = |
| Shell PSS drift over 20 min, MiB | −0.106 | +0.215 | +0.016 | flatter |

Without a Stage 02 equivalent, the clean `pulse` window of Stage 03 sets the first
baseline:
- **Shell activity (300 s at 5 ms):** 0.13 % CPU; 6 `cat`/min for the battery and no
  other spawns; the three resident monitors.
- **Context switches per thread:** main 345/min, Wayland events 241/min, render 60/min.

Two results are not effects of Pulse:
- **Shell GPU memory** fell from 45.3 to 24.8 MiB, and render engine time fell 37 %.
  On a fresh start in the sandbox both trees show the same 16.4 MiB, and the live
  shell is back at 45.8 MiB after an hour of use. This memory follows what has
  been shown since boot.
- **System-wide context switches (+7 %) and I/O pressure** follow the later start of
  sampling after boot. The shell and Lilith kept their CPU.

## Handoff for Stage 04 (Cortex)

Inputs, not plans; Stage 03 did not start any of them.

- Caffeine costs a GL context in the shell and seven compositor descriptors for a
  1×1 window. `birthday-idle` already talks to Wayland idle and logind; an inhibitor
  owned there would remove the window.
- The battery decision assumes UPower stays inactive. If another component starts
  UPower anyway, its `PropertiesChanged` signals become the cheaper source.
- Audio and music now run one helper per event burst. A native backend owning
  PipeWire and MPRIS state (Rust, D12) would remove those processes and the
  `dbus-monitor` and `pactl subscribe` children; measure it against these numbers.
- Managers live in the shell process and are created eagerly. Their split into a
  backend is Stage 04's question; the lifetimes of D38 and these sources are the
  baseline to keep.
- Tools: `mugen-sentinel pulse`, `test-pulse.sh` and the A/B protocol above;
  the accepted Stage 03 capture is the reference to beat.

Found while deploying and capturing Stage 03, fixed in Stage 03.5 (Deployment Hardening):
- **Partial reload.** Quickshell reloads only on content changes and misses files written
  during a load. It can also miss the last file replaced by rename until the next directory
  event, so the final `touch shell.qml` did nothing. A multi-file deploy left the shell
  on a mix of old and new files. Now `deploy.sh` and `rollback.sh` hold the watcher, write the
  set, call `shell reload` and wait for the new generation; a failed load fails the deploy and
  keeps the previous generation running (D42, [DEPLOYMENT.md](DEPLOYMENT.md#quickshell-one-reload-of-the-complete-set)).
  `scripts/lilith/test-deploy-reload.sh` reproduces the old behaviour (`--engine` an export of
  Stage 03) and checks the new one.
- **Caffeine and reloads.** The state is a `PersistentProperties` in `shell.qml`, so it survives
  hot reloads and deploys. A process restart and a new session still start with it off. The
  deploy restores it if a reload ever comes back without it.
- **Caffeine record.** Every Sentinel sample records `on`, `off` or `unknown`. The source is a
  file the running shell publishes with its own PID, read from that shell's runtime directory.
  `compare` refuses mismatched states, and old captures replay unchanged. `test-caffeine.sh`
  checks that the record matches what the compositor reports through `ext-idle-notify`.
- **Motion warnings on reload.** The old `Motion` singleton kept a reference to the destroyed
  `SettingsManager`, and its two bindings re-ran in a torn-down context. `SettingsManager` now
  clears the reference when it is destroyed. Animations and timing are unchanged.
- **GPU memory comparisons.** The shell's DRM memory follows panel history. Captures now
  declare `HISTORY=cold|warm` and record the shell's age. `panel-warmup.sh` gives a fixed
  history, and `test-drm-warmup.sh` measures both states on fresh starts
  ([SENTINEL.md](SENTINEL.md#cold-and-warm-gpu-memory)).

Cortex starts from these rules:
- Deploy with `./deploy.sh --apply -c birthday`. Expect "Quickshell reloaded the full set";
  exit 3 means the shell kept the previous files.
- Capture with Caffeine recorded and the history declared.
