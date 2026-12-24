# Stage 02 handoff · Metabolism

> Written for the shell that ran in Quickshell, until D58 (2026-12-23). Kept for its method and numbers.

No desktop changes in Stage 01. Start from [Sentinel](SENTINEL.md) and the
private measurements under `local/sentinel/` on the measuring host. Check the
session and installed source again. A release prefix and the versioned Quickshell
link are separate from the checkout. Never pool the legacy JSON reports, a private
pixman run and a real desktop. The accepted clean reference is linked in the private host record.

## Stage 01 acceptance

Use [the one-shot launcher](SENTINEL.md#stage-01-definitive-reference) for matched repeats. The two earlier development-idle captures are separate controls.
The repeat raised a PSS/USS alert on the same shell process and showed a second
transition back to higher render activity. This is insufficient evidence of a leak.

The first detached attempt still contained two Codex app-server processes
throughout and was correctly classified as diagnostic. Shell CPU was stable and
Intel residency high, so use it for context only. The host table and exact values
are in ignored `local/sentinel/STAGE01.md`. The final run passed both phases. Both reports reproduced from the raw traces.
No sustained idle growth in Mugen or Lilith PSS/USS, thread or descriptor counts
was observed over 20 minutes. Focus future tests on steady resident costs and
retention after controlled interactions. This idle run cannot establish panel-cycle
behavior or physical presentation timing.

The replacement launcher waits for a 60 s clear inventory. In addition to the
three baseline windows, check `stability.json` and `stability.md` for a continuous
1200 s trace with 241 samples. Compare first and last minute medians, peaks,
PSS/USS, FDs, threads and GPU residency. Check for lock, power changes, late
applications or process restarts. Reject contaminated phases. A monotonic rise
needs reproduction before attribution. Do not pool the soak with the idle runs.

Only adopt a completed `local/sentinel/stage01-*/idle.json` with profile
`clean-idle`, three 60 s runs, 13 samples each, no warnings and the matching
`report.md`. Verify AC, suspended NVIDIA, stable display and shell state and
absence of external or agent workloads across all samples. Check the per-window
CPU and render spread before drawing performance conclusions. Keep the selected
directory and setup notes in the private host record. Never select by lowest RAM.

## Evidence first

At the Stage 01 source snapshot, the lexical inventory found 174 QML files,
92 Timer and 110 Process declarations, 19 literal repeat flags, 45 Connections,
24 Loader, 16 singleton pragmas, 4 FrameAnimation, 6 ShaderEffect and 2
ShaderEffectSource declarations. These include lock, settings, calendar and other
conditional surfaces. Rebuild with `make graph-update`. Follow instantiation via
`make qml Q=Bar` and `scripts/dev/qmlmap.py usedby BatteryManager -d 2`.
The old 287-file inventory, prior assistant instance and old help text about
wakeup proxies are poor guides to the current desktop.

Before attributing any change, reproduce the first live development-idle finding.
The bar's anonymous PSS dominated its file-backed share, while CPU and Intel render
activity fell together mid-capture with little PSS movement. Check a longer settled
window, current panel and tray state, visible media and notification activity. Avoid
assigning the transition to a timer without a controlled reproduction. The largest
auxiliaries were the policy agent, file manager daemon and input method. Treat
these as separate functional budgets. The MPRIS and brightness helper processes
were small by comparison. Check the host-only table in `local/sentinel/STAGE01.md`.

The order below prioritizes observed activity and falsifiable experiments.
Potential impact is qualitative. No savings have been measured.

| Priority and evidence | Candidate and possible impact | Risk and experiment |
|---|---|---|
| 1 · Reproduced in isolated timer-panel cycles | `components/bar/BarPanels.qml:54–70` loads TimerContent by mode. Mugen CPU rose during cycles, PSS stepped after first open and FDs/threads were flat in the smoke run. Check retention, creation cost and hidden work across the other loaders, including launcher at 92 and clipboard at 347. | High UX risk from delaying first paint or losing state. Compare cold first open, warm cycles, a 30 min soak and post-close plateau. Check PSS, USS, peak, FDs, threads, render time and visible open/close. A step on first use alone is not a leak. |
| 2 · Live objects in the bar and observed helper processes in the sandbox | `windows/Bar.qml:277–419` instantiates managers including two Cava owners. `MusicPlayerManager.qml:441,530` subscribes via dbus-monitor with conditional position polling. `BrightnessManager.qml:101–116,144` uses udevadm with a conditional 2 s fallback. Both helper names appeared in the isolated process tree. Investigate steady private pages and idle client activity. | High risk of stale media or brightness. Compare stopped, playing, visible and closed states and reconnects. Check helper start ticks, reaped CPU, RSS vs PSS, monitor recovery and controls. A manager instance does not establish an active visualizer. |
| 3 · Source-confirmed periodic paths | `BatteryManager.qml:53–58,87` declares a 10 s refresh with a child cat. `NotificationManager.qml:190` updates labels once a minute. `WallpaperManager.qml:219` polls only while the picker is open. Potential small periodic CPU and process creation cost. | Preserve low battery warnings, timestamps, hotplug and picker refresh. Compare long windows, CPU ticks reaped and task creations with a separate high-frequency diagnostic. Polling at 5 s misses short children. Avoid synchronous ACPI work on the GUI thread. |
| 4 · Theme and cache paths | `lib/Colors.qml:14` watches and caches the seed. `AppThemeExport.qml:75–97` debounces Python exports. `WallpaperTile.qml:73–77` and `CrossfadeArt.qml:86–89` bound source sizes and enable caching. Investigate repeated decoding, thumbnail and export bursts after theme changes. | Medium risk of stale themes, art or transient flashes. Measure theme cycles and cooldown, compare anonymous/file PSS and Intel resident memory. Verify visual parity and app theme propagation in isolation. |
| 5 · GPU hypotheses only | `components/ui/Tray.qml:167`, `TrayMotion.qml:76` and `TraySymbiote.qml:125–153` gate frame clocks and a live texture. Test whether hidden, raster and fullscreen states actually quiesce. | High visual risk. Correlate render-engine deltas, residency and RC6, inspect real presentation separately. Software headless cannot prove hardware savings. Preserve motion, reversed transitions and reduced-motion behavior. |

Paths are relative to `config/quickshell/birthday/`. Check updated lines against the audit.
Check system services and kernel allocations separately before attributing a global
gap to QML. Do not sum RSS, shared or GPU bytes into global memory.

## Entry and exit checks

1. Obtain clean-idle and development-idle references separately, at least 3 × 60 s each.
   Record installed identity, display mode, wallpaper, power and background load. A
   direct refresh target of 144 Hz gives about 6.94 ms per frame, not a measured result.
2. Predeclare one hypothesis and primary metric, then alternate reference and candidate
   with the same scenario, settling and sampling interval. Include observer cost and
   coverage. Keep all machine-specific tables, logs and screenshots outside Git.
3. Use the sandbox drivers for active tests. Confirm appearance, animation continuity,
   IPC, reconnects, panel lifetime, Game Mode and fullscreen input. Verify physical
   presentation, GPU memory and power behavior on appropriate hardware separately.
4. Reject unsupported wins. Check repeated absolute and relative deltas against MAD,
   inspect outliers and pressure, and explain remaining differences before attribution.
   The eventual total-memory target has no bearing on individual regression verdicts.

## Stage 02 outcome

The investigation above records the starting hypotheses. See [Stage 02 delivery
and handoff](PULSE.md) for the implemented changes, checks and deployment gates.
Machine-specific comparisons stay in ignored `local/sentinel/stage02/REPORT.md`.
