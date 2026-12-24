# Mugen Sentinel · 01/16

> The captures and the scenarios `pulse`, `drm-warmup` and `cortex-launcher` below are of the shell that ran in
> Quickshell, until D58 (2026-12-23); their scripts went with it.

Local Linux sampler for Rofacale (Lilith) and Birthday. It reads the
running session. Only the separate test harness drives a private headless session.
No unit, login hook, network, package installation, deployment or permanent monitor.
The experimental target is 800 MB (763 MiB) at rest and includes the OS; it was 700 until 2026-12-22.
It is **never** a regression threshold.

## Build and inspect

Run in the Lilith development worktree. The binary is a developer tool, built by
`make native` and deliberately outside the install/restart list. For a smaller build
use `cargo build --manifest-path native/Cargo.toml --locked --release -p mugen-sentinel`.
The libc, serde and serde_json packages are already in the workspace lockfile.

```sh
make native
S=$PWD/native/target/release/mugen-sentinel
umask 077
mkdir -p local/sentinel
"$S" audit config/birthday/shell > local/sentinel/source.md
"$S" audit "$HOME/.config/birthday/shell" > local/sentinel/installed.md
scripts/dev/qmlmap.py usedby BatteryManager -d 2
make qml Q=Bar
```

The lexical audit lists file and line candidates. It can miss multi-line declarations
or count strings and block comments. Check the QML and its loaders, bindings and signal
sources. Only runtime evidence can establish activity. The historical
`MUGEN_SHELL_OPTIMIZATION_HANDOFF.md` predates removal of components. In particular
`docs/reports/lilith/bench-lilith-real-dgpu-off.json` includes Yura and mugen-ai.
Keep `scripts/lilith/session-bench.sh` and `scripts/dev/shell-bench.sh` for their original
formats. Their initial PID lists, rounded totals and different scopes cannot serve as
Sentinel references. Session-bench may invoke a vendor utility. Sentinel never invokes it.

## Passive references

Use a native terminal on the host with access to the real /proc. A container may
expose global RAM while hiding the desktop. Record the **installed** build in
`--revision`. A checkout SHA alone cannot identify a deployed copy. Give each
different setup a distinct `--conditions` identifier (machine, displays, refresh,
wallpaper, power profile, game mode, renderer, shell settings, open workload).
Use the same setup identifier across revisions. Avoid builds, media, games and interaction
even for development-idle. Allow a fixed settling period. Inspect the reports before
drawing conclusions.

```sh
D=$(mktemp -d "$PWD/local/sentinel/pair.XXXXXXXX")
capture() {
  "$S" baseline "$D/$1.json" --revision "$2" --conditions laptop-static-ac-v1 \
    --profile development-idle --scenario warm-idle --delay 30 \
    --repeat 3 --seconds 60 --interval-ms 5000
  "$S" report "$D/$1.json" > "$D/$1.md"
}
capture before installed-A
# Later, after a separately authorized change and equivalent settling
capture after installed-B
"$S" compare "$D/before.json" "$D/after.json" --relative-pct 5 > "$D/delta.md"
```

### Stage 01 definitive reference

Finish all Codex sessions first. If a managed Codex app-server remains and
no other work depends on it, stop it from a normal terminal with
`codex app-server daemon stop`. Confirm with `pgrep -x codex`. The launcher refuses to start if Codex is still
visible and prints the remaining PIDs. It never terminates them. From this worktree
with the release build present, run

```sh
make sentinel-baseline
```

The launcher prints a fresh ignored `local/sentinel/stage01-<UTC>.<suffix>/` path.
Close the terminal and all other external apps. Keep AC connected, a static
wallpaper and the same display settings. Ensure the desktop can stay awake and
unlocked for the test. If appropriate in a secure setting, manually enable
Caffeine for the whole run and restore it afterwards. Record that choice.
Sentinel never changes idle policy. No app is closed automatically.

The detached sampler checks the inventory every five seconds for up to 15 minutes.
It needs 60 continuous seconds of clear checks with one Lilith and one Mugen.
Detected apps, agents and test drivers reset the countdown. The 60 s gate is
external to each phase, so their individual delay_s fields are zero. Then it takes
three consecutive 60 s windows followed by one 1200 s soak without interaction.
Allow 25 minutes after closing the last app. Do not log out. Terminal environments
that kill a whole cgroup on exit can interrupt nohup/setsid.

- `idle.json` and `report.md` cover the three windows.
- `stability.json` and `stability.md` cover the 20-minute trace.
- `sentinel.log` records blockers and completion. `install.txt` records launch UTC,
  shell path and fingerprints of Sentinel, installed Lilith and settings.

Both Markdown tables are generated after sampling. Regenerate either with
`"$S" detail FILE.json`. Check conditions and warnings separately for each phase.
The declared setup does not prove refresh, wallpaper or screen state.
A single soak provides a trajectory, not an independent regression verdict.

Clean captures with detected apps, agents or warnings are retained as
`diagnostic`. Check the group labels in the raw sample, including unusual services,
detached apps and processes hidden by permissions. This guard cannot prove idleness.
No global subtraction of apps, agents, caches or observer. No simulated clean number.
`bench` defaults to one window and `baseline` to three. Both use exclusive 0600
creation. Interrupted files can be incomplete and are never silently replaced.
Data includes process names, PID, timing, device information and user-supplied labels.
Keep all outputs under ignored `local/`, use neutral labels and review before sharing.
Arguments, environment contents, open file paths and window titles are not exported.

## Synthetic workloads

Requires the existing Lilith prefix, release lilithctl, Quickshell, jq and optional
Bubblewrap with user namespaces. No fallback to the live display. The harness wraps
`scripts/lilith/sandbox.sh` in private PID, network, /dev, runtime, HOME and temporary
directories. This also isolates signal-based theme reloads. It uses the repo shell,
default settings, one headless output, pixman and Qt software rendering. Each invocation
prints its new private result directory. IPC-cycled timer panels, camera movement,
palette changes and a fullscreen continuously committing client are synthetic loads.
A successful command does not prove the final pixels, hardware scanout or animation quality.

```sh
scripts/lilith/test-clients.sh
export REVISION=$(git rev-parse --short HEAD)-local
for scenario in cold-idle warm-idle panels panzoom theme fullscreen; do
  scripts/lilith/test-sentinel.sh "$scenario" 30
done
scripts/lilith/test-sentinel.sh soak 1800
```

Cold means the first window after the private compositor becomes reachable, with no
settling. Warm scenarios wait six seconds in this harness. Neither drops OS caches.
For real cold-idle run `baseline --repeat 1` with a consistent launch offset on three
independent logins. For independent synthetic repeats launch the harness three times.
Use comma-separated paths for either side of `compare` or for `report`.

```sh
"$S" compare a1/run.json,a2/run.json,a3/run.json b1/run.json,b2/run.json,b3/run.json
"$S" frames a1/plock.log
```

`--sandbox-root PID` follows current parent links from the named process on each
sample. The harness uses the private PID namespace's init to include detached Lilith
and test drivers. Global counters remain host-wide and informational in sandbox.
The soak repeats panel cycles. Inspect peak, end minus start, and the full time
series after warm-up. A single increase can be a cache filling. Compare plateaus
after identical cycles and cooldowns before claiming a leak. Increase the interval
for longer sessions (100 ms minimum, 20,000 intervals per run, up to 24 h). Raw
inventories stream to disk. Plan disk space from a short pilot at the same cadence.

## Activity of one process (Stage 03)

`pulse PID [--seconds 60] [--interval-ms 2]` prints one JSON window (schema `pulse-1`):
the descendants the process starts, counted by `comm`, context switches per thread name,
CPU and reaped child CPU, thread counts and descriptor kinds (`dmabuf`, `socket`,
`anon:eventfd`… never paths). It polls `/proc/PID/task/*/children`, so a child shorter
than one interval can be missed: counts are a lower bound. Voluntary plus involuntary
switches approximate wakeups; they are not timer or interrupt counts. Arguments,
environment and open paths are not read. The observer costs CPU at 2 ms; use 5 ms or
more beside a reference capture.

```sh
"$S" pulse "$(systemctl --user show birthday.service -p MainPID --value)" --seconds 120 > local/sentinel/pulse.json
```

`scripts/lilith/test-pulse.sh SHELL_DIR SCENARIO [SECONDS]` measures one shell tree in a
disposable Lilith with a private PipeWire (null nodes made with `pw-cli`), session bus and
the test MPRIS player `tests/lilith/clients/mprisd`. Build with `make native` and
`scripts/lilith/test-clients.sh`. The timed scenarios are `idle`, `timer`, `wallpaper`,
`audio`, `music` and `music-events`. They save a three-second `inventory.json` before
`pulse.json`, resident child CPU time and scheduling counts in `resident-{start,end}`
and per-thread data for the private servers in `server-{start,end}` (nanoseconds,
times scheduled). Match thread IDs and check for turnover before subtracting.
`expiry`, `integration`, `resources` and `cycles` use their own probes instead.
All save `checks.log` under private `local/sentinel/pulse-*` and fail on failed assertions.
Default settings, panel auto-close off.
`BIRTHDAY_TEST_INTEL=1` renders on the Intel node as the desktop does.
`BIRTHDAY_TEST_ALLOCATOR=1` additionally applies the Stage 02 bar-only allocator
settings and verifies jemalloc at runtime. To compare trees, copy
the reference tree under `local/` (bwrap hides `/tmp`), alternate A and B, repeat, and
compare medians. Results and the A/B protocol of Stage 03: [Cortex handoff](CORTEX.md).

## Data contract and limits

Schema 1 JSON contains plan, version, revision, Unix start, delay, runs and samples
(zero-based repetition, monotonic offset, scan duration, raw system and inventory,
and adjacent-sample activity). Missing keys/null signify unavailable. Full reports
are Markdown on stdout. For instance, inspect the first process tree and the Mugen
trajectory with

```sh
jq '.samples[0].inventory.processes | to_entries[] | [.key,.value.ppid,.value.name,.value.group,.value.rollup_error]' run.json
jq -r '.samples[] | [.repetition,.at_s,(.inventory.processes[] | select(.group=="mugen") | .memory_kib.Pss,.threads,.fds)] | @tsv' run.json
```

| Quantity | Interpretation |
|---|---|
| Global | MemTotal − MemAvailable in KiB, converted to MiB for reporting. MemAvailable is a kernel estimate. SwapTotal − SwapFree, zram original/compressed/allocated, Slab, SUnreclaim, KernelStack, PageTables, Shmem and cache overlap or are subsets. Never add them to used RAM. |
| Processes | smaps_rollup PSS, RSS, USS (private clean + dirty), shared clean + dirty, PSS breakdown, swap and SwapPss. Hugetlb excluded from the clean/dirty formulas. Only PSS apportions common mappings. Shared/RSS sums can repeat pages. No reconciliation to global RAM. VmRSS fallback is marked as an estimate. Partial totals cover readable members only. Kernel threads are counted separately. |
| Groups | Names, Quickshell invocation, ancestry, cgroup and UID give one heuristic group per process. Helpers of Mugen count separately. The private launcher and its infrastructure count as driver. Inspect raw names, parents and start ticks. An app can be a service or reparent itself. |
| CPU and activity | Per-process utime + stime in ticks over elapsed time, 100% per core. Reaped child ticks are independent diagnostics and overlap sampled children. CPU for processes born and lost between scans cannot be attributed. Identity includes PID, start ticks and name. System busy uses the first eight counters excluding idle and iowait from busy. Interrupts, context switches and task creations per second are separate from wakeups. PSI uses deltas of total microseconds. |
| Graphics | Only known Intel node links lead to fdinfo reads. Per-device/client IDs deduplicate FDs. Owners across groups share one record. Engine ns deltas measure client work, potentially over 100% summed. Total, resident, active, shared and purgeable bytes overlap and are never added to RAM. Clients can share buffers. RC6 uses per-GT residency deltas. NVIDIA uses PCI runtime_status only, even when active. No VRAM or power inference. |
| Presentation | Optional PLOCK_TRACE with PLOCK_LAT=25 captures wp_presentation for the test surface. Timestamps and client pre-commit time use the protocol clock. The frames command includes warm-up, reports interval and commit-to-presentation percentiles, discard count and nonzero refresh hints. Unresolved feedback at exit is absent. The existing plock summary skips initial samples. No callback, render counter or headless timestamp establishes physical latency, input latency or 144 Hz. |
| Cost | Observer PSS/RSS, peak lifetime RSS via VmHWM, scan wall time and process CPU clock during each capture including serialization and flush, excluding setup and final reporting. The cost of running test clients is separate. Kernel work, cache effects, file writes and effects on scheduling are not fully attributable. |

Samples are sequential, not an atomic kernel snapshot. Process exit or reuse can
race any procfs read. Identity is rechecked before accepting a row. Partial rates
use observed intervals and report coverage. FDs include sampler descriptors for
the observer. A short-lived child, FD reuse, PID reuse within one tick or an
unreadable process can still escape detection. Review warnings and raw samples.

## Regression policy

Compare like setups only. Plan, version, power/GPU and background inventory sets
must agree. A changed target identity, missed sampling deadline or other warning
invalidates the verdict. This test cannot control ambient load or prove statistical
significance. For development-idle inspect agent and application CPU and PSS first.
Metrics use within-window medians for gauges and elapsed rates for counters, then
median and median absolute deviation (MAD) across windows. Compare unrounded data.
Relative delta uses absolute baseline magnitude, undefined at zero.

For gated metrics a change must exceed the **maximum** of 5% of the baseline
(configurable), three times the larger MAD and an absolute floor. Floors are 32 MiB
global, 4 MiB PSS/USS or resident DRM, 2 FDs/threads, 0.5 percentage points of CPU
or render and 1 point of global busy or RC6 (lower RC6 is worse). CPU and resource
gates apply to Lilith, Mugen, auxiliaries and XWayland. The rest are informational.
Exit 0 means no detected regression on covered gates, 1 regression, 2 usage/I/O/schema
error and 3 incompatible, incomplete or fewer than three windows per side. A baseline
with a missing optional metric on both sides says nothing about that metric.
Repeat borderline signals on alternating builds. See [Metabolism](METABOLISM.md).

### Stage 02 deferred reference

After deploying and verifying the selected configuration, repeat the Stage 01
definitive reference procedure with `make sentinel-metabolism`. This uses
`stage02`, revision `installed-B` and a new private `local/sentinel/stage02-*/`
directory. It also records selected installed shell hashes, the main PID,
the running shell and idle executables with their hashes, user drop-in paths
and the two allocator variables when present. Build the release sampler first. Keep separate directories
for the default and optional allocator and record which process settings were
actually in effect. See [the acceptance steps](PULSE.md#clean-reference).

### Stage 03 deferred reference

After deploying Pulse, run `make sentinel-pulse`. It is the same clean protocol with
`stage03` and revision `installed-C`, then five minutes of `pulse` on the shell
(`pulse-shell.json`, 5 ms) and a descriptor and thread record of Lilith
(`pulse-lilith.json`). `install.txt` adds the Pulse file hashes, the Caffeine state and
`clock.showSeconds`. In Stage 03 Caffeine maps a second shell window (a render thread, two Mesa driver
thread pairs, about seven compositor descriptors) and seconds redraw the bar every second.
Compare like with like. See [the acceptance steps](CORTEX.md#deferred-reference).

### Stage 04 deferred reference

Use the Stage 01 clean procedure after installing and verifying Cortex. Start with
a fresh login, no opened panels, at least 30 seconds settled. Record AC, display,
wallpaper, allocator, clock seconds, UPower state and Caffeine. Use the IPC toggle
if needed to keep the panel history cold. Check that the system can remain awake
and secure for the entire run. Leave the idle and lock policy intact.

```sh
make sentinel-cortex HISTORY=cold
# On a separate start, only after the two fixed panel passes below
make sentinel-cortex HISTORY=warm
```

Run one command per session. Use the same Caffeine state throughout each run.
Repeat each history separately with Caffeine off and on when the existing idle
policy permits it. Label a run interrupted by lock, sleep or display power changes
diagnostic. Never defeat locking to finish a measurement.

Run `scripts/lilith/test-cortex-launcher.sh` to test the launcher in a disposable
home with a stub sampler. The launcher requires explicit history, one known Caffeine state and a single
audio client. When enabled it requires the native inhibitor. It records the
installed manager hashes and the running helper executable paths and hashes.
Inspect them before accepting a reference. A run using the Qt fallback is a
separate diagnostic. Stage 04 uses `installed-D`, the same clean gate, 3 × 60 s,
1200 s stability and 300 s of Pulse. Allow 30 minutes after closing the last app.
Results stay under ignored `local/sentinel/stage04-*/`. Check `sentinel.log`, both
reports, per-sample states, helper lifetimes and the two Pulse files. Compare
`idle.json` only with a matching history and known state. Older reports without
per-sample Caffeine remain readable. See [Stage 04](ECLIPSE.md) for limitations.

### Caffeine state

Each sample records Caffeine as `system.shell.caffeine`: `on`, `off` or `unknown`. Each run
records the states it saw (`runs[].caffeine`). The source is the file that the running shell
publishes whenever its inhibitor changes: `$XDG_RUNTIME_DIR/birthday-caffeine`, as `on PID` or
`off PID`. It is written from `IdleInhibitorManager.isInhibited`, so it states what the shell
asked the compositor for. From Stage 04 the IPC answer is the retained request
during startup. The file publishes on after the Wayland roundtrip or Qt fallback
activation. During handover it keeps the last published state. Only an independent
idle notification probe tests the compositor's effective decision.

Sentinel finds the runtime directory in the shell's own environment and accepts the file only
when exactly one shell runs and the file names that shell's PID. A missing shell, several
shells, a stale file or a shell older than Stage 03.5 all give `unknown`. A change during a run
adds the warning `caffeine changed`.

`report` prints the states. `compare` prints both sides and treats captures as incompatible
when both recorded Caffeine and they differ, or when either side is not a single known state.
Captures from before the field have no claim either way and replay unchanged.
`install.txt` also notes the IPC answer (`caffeine active`) at launch.

`scripts/lilith/test-caffeine.sh` checks the whole chain in a disposable Lilith. A fresh
`ext-idle-notify` client (`tests/lilith/clients/idleprobe`, 1 s) must see the compositor go
idle exactly when Caffeine is off. The IPC answer, the published file and every Sentinel sample
must agree. The run covers these phases:
- off, then on;
- three hot reloads while on;
- fullscreen, auto-hide, focus changes, Super+D and failure of the Wayland client;
- cancellation while a replacement client is starting and loss of the shell;
- off again, which checks that no inhibitor is left behind;
- a process restart, which starts off.

### Cold and warm GPU memory

The shell's DRM resident memory holds glyph atlases, textures and pipelines for everything
shown since it started. It grows with panel history and does not shrink when panels close.
Two captures of the same code can differ by tens of MiB for that reason alone. Neither state
is an improvement or a regression of the code.

- **Cold:** the shell started, nothing opened since, at least 30 s settled. The Pulse
  reference showed this state only by chance.
- **Warm:** after `scripts/lilith/panel-warmup.sh SHELL_DIR 2`. This opens and closes the
  thirteen inline bar panels in a fixed order, twice. It is visible on the desktop it drives.

On three fresh starts of the Stage 03.5 tree (2026-12-20), cold was 17 376 KiB every time. Warm
ranged from 50.8 to 57.1 MiB, a spread of 6.2 MiB, depending on what each panel loaded. Use cold
as the reference state. Compare warm captures only as repeated sets.

Declare the state you used: `make sentinel-pulse HISTORY=cold|warm`. `install.txt` records it
together with the shell's age. `scripts/lilith/test-drm-warmup.sh [SHELL_DIR] [BOOTS]` measures
both states on BOOTS fresh starts on the Intel node. The spread inside each column is the
noise, and the step from cold to warm is the cache. Compare GPU memory only between captures
that share both the state and the code path that drew them.

## Night variants

From the private candidate copy run `make sentinel-night ACTION=status`, then
`ACTION=replay` with agents closed, then `ACTION=report`. Set `NIGHT` to the
directory containing `current`, `idtree`, `bench` and `sweep` or let the tool
walk up to `current` and `PLAN.md`. Use `JSON=1` (binary flag `--json`) for
paths, hashes and per-window details. Status and report only read the run.
Replay takes `replay.lock`, calls the private sweep once per missing window
and resumes after Ctrl-C. Use `LIMIT=6` for six windows. Keep `SECS` (default
15) and `ALLOW_AGENTS` consistent across commands. The binary exits 3 for
active Codex or Claude unless `ALLOW_AGENTS=1` selects separate labelled data.

Each numbered child may declare a `scenarios` array in its stage JSON
(default idle, motion, window, zoomed, pan). Replay measures adjacent pairs
and the endpoints in AB, BA, AB order. Optional `stages/interactions.json`
contains arrays of four stage IDs, e.g. `[["R0","X","Y","XY"]]`. Only a
regression confined to the combined variant counts as an interaction.
Each slot under `current/evidence/bench/night-*` needs a unique successful
result, matching runtime identity and an atomic `identity.json` with matching
before/after hashes. Older unassigned captures stay separate.

For each cost metric compare three matched windows per side. A signal requires
three differences with the same sign and an absolute median delta strictly
above both 3 × (MAD A + MAD B) and 2% of the absolute baseline median for
`*_mib`, 5% otherwise. Positive means higher cost. Inspect frame/commit rates
alongside workload fidelity. Virtual results never certify physical acceptance.
