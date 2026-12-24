# Stage 04 · Mugen Cortex

> Written for the shell that ran in Quickshell, until D58 (2026-12-23). Kept for its method and numbers.

Deployed locally from `migration/lilith`, 2026-12-20. The installed Stage 03.5 tree
matched all 303 shell files at `1707049` before the changes. The installation is
a versioned shell directory reached through the usual configuration link. It
remains there. The deploy replaced only the three managers after installing
the two client binaries. Quickshell advanced one generation with its PID
unchanged, retained Caffeine and reported no load error. A later login
started with Caffeine off. The scoped allocator and both clients were verified.
The accepted [Stage 03 reference](CORTEX.md#result-2026-12-20-accepted) remains
the last clean desktop measurement. Stage 04 diagnostics and both backup
references are in the ignored host index. The clean capture is pending.

## Design and failure boundaries

**Caffeine.** The bar can unmap in fullscreen. Reusing it would couple inhibition
to that window. [Wayland idle-inhibit](https://wayland.app/protocols/idle-inhibit-unstable-v1)
allows the compositor to suspend inhibition for an invisible surface. In the
matching patched Lilith build, visibility bypass is off. Its idle check uses
scene node coordinates for a mapped tree, also accepts a missing tree and
excludes the surface being destroyed. Pixel occlusion alone does not disable
the tree. Relying on the missing-tree case would bind the implementation to
an accident of this build.

While requested, `birthday-caffeine` creates an input-empty 1×1 bottom layer with
no reservation. It acknowledges configure, commits a transparent
buffer from `wp_single_pixel_buffer_manager_v1`, requests inhibition and completes a roundtrip
before reporting ready. The client blocks on Wayland. No Qt render loop, DRM
client, timer or daemon is needed in this process. Loss of the client destroys
its Wayland objects. Both Rust clients arm a Linux parent-death signal and then
check their parent PID. The shell's ordinary process ownership also handles
reloads. Moving inhibition to `birthday-idle` would require a second ownership
protocol. A logind lock alone cannot suppress compositor idle notifications.

The previous Qt layer stays hidden unless the client exits, a protocol is
missing or readiness takes more than one second. The next activation retries
the native path. The D42 store retains intent across hot reloads only. IPC
reports that intent immediately. Sentinel waits for readiness or the fallback
before publishing on with the shell PID. There can be a short handover between
clients. The state file is no proof that the compositor accepted a request.
Use `idleprobe` for that. Explicit lock and sleep continue through the existing
lock and logind paths.

**Audio.** The deployed Quickshell build filters for exact PipeWire audio node
classes, missing `Audio/Source/Virtual`, and does not expose the active port
used by the headset indicator. Adding a second monitor for those gaps would
duplicate state. The Rust `birthday-audio` executable replaces `pactl subscribe`.
It uses the existing libpulse ABI and PipeWire-Pulse server. One main loop
watches stdin and server, card, sink and source events. It requests server
info and both device lists together, coalesces changes during reads and sends
only changed JSON snapshots. It waits for write completion before the next
command and reads current defaults and mute state for toggles.

QML retains the first-channel percentage, amplification limit, port/name
heuristic, monitor filtering, default flags, microphone controls and menu model
deduplication. A missing helper or disconnected server marks audio unavailable
and retries after two seconds. There is no extra audio monitor or service.
The upstream package `mugen-audio` still supplies the separate `Mugen.Audio`
spectrum module. It does not install the new executable.

**Media.** Quickshell's MPRIS model handles discovery, property changes,
`Seeked`, metadata, status and normal controls. The manager applies the
existing ignore list and priority order during the first 200 ms of discovery,
keeps a surviving selection and preserves the artwork cache and fallbacks.
Quickshell can discover ignored services and read their initial properties.
The shell adds no second bus monitor or recurring query for them.

The [MPRIS Player interface](https://specifications.freedesktop.org/mpris/latest/Player_Interface.html)
does not signal ordinary Position changes. This Quickshell getter extrapolates
from cached data. While a position is displayed (music panel or lock screen),
one bounded `dbus-send` Get at entry or resync and every five seconds during
steady playback catches silent jumps. Drift brings the interval down to one
second. The display still advances once per second using the reported rate.
Late replies cannot replace a more recent seek or track. A player without
Position gets no periodic corrections or optimistic seek result. Keep
`playerctl` for explicit controls with missing capabilities. There is no
resident `dbus-monitor`. A single process for audio, players and Caffeine
would tie three recovery paths and two lifetimes together.

**Other residents.** UPower was active when inspected, with four threads and
about 12.8 MiB RSS. It started about 79 minutes after the shell and was absent
throughout the clean Stage 03 reference. Root-owned PSS was inaccessible.
This does not establish a zero marginal cost at login. Keep the asynchronous
battery read (about six `cat` per minute, previously about 0.5 ms CPU each).
A synchronous read can stall the GUI on ACPI. Keep the event-driven backlight
monitor and its two-second failure fallback. No changes to calendar, recording,
Bluetooth scanning, clock, animations, timers, wallpapers or memory policy.

## Reproduction

Run from the developer worktree. All measurements and exports belong in ignored
`local/sentinel/`. Keep the original shell directory name for attribution.

```bash
set -euo pipefail
umask 077
make native
scripts/lilith/test-clients.sh
mkdir -p local/sentinel
out=$(mktemp -d local/sentinel/cortex.XXXXXXXX)
git archive 1707049 | tar -x -C "$out"
shell=config/quickshell/birthday
export BIRTHDAY_TEST_INTEL=1
for scenario in audio music music-events idle resources cycles; do
    scripts/lilith/test-pulse.sh "$out/$shell" "$scenario" 30
    scripts/lilith/test-pulse.sh "$shell" "$scenario" 30
done
for scenario in integration timer expiry wallpaper; do
    scripts/lilith/test-pulse.sh "$shell" "$scenario" 30
done
scripts/lilith/test-caffeine.sh
scripts/lilith/test-cortex-launcher.sh
scripts/lilith/test-metabolism.sh --allocator
scripts/lilith/test-deploy-reload.sh --from "$out"
scripts/lilith/test-deploy-reload.sh
scripts/lilith/test-drm-warmup.sh "$shell" 3
```

For individual variants, copy the archived shell to a separate directory
ending in `birthday` for each manager. Replace just that manager with the
candidate. Use identical release binaries in PATH for both sides. Alternate
order on repeats. Use the same Intel node, OpenGL, headless Lilith, private
PipeWire and session buses, test player, default settings and disabled panel
autoclose. Keep the source trees unchanged throughout each window. A hot
reload invalidates a window. The integration scenario injects its test-only
IPC and late binary into a disposable copy.

For the installed allocator policy add `BIRTHDAY_TEST_ALLOCATOR=1` to
`test-pulse.sh`. The wrapper checks for jemalloc and the scoped settings
in the running bar. Leave the variable unset for the historical Pulse
comparison. Keep the two series separate.

## Measurements

The following are short Intel sandbox comparisons against the Stage 03.5
export. They measure changes in work under a fixed stimulus. They do not
predict whole-machine RAM, input latency, battery life or idle power. Some
initial trials shared the host with other isolated tests. The confirmation
pairs ran one desktop at a time. Keep raw identifiers, traces and exact file
hashes in the private host index.

### One manager at a time

In the first pair only the Caffeine backend changed. Cold means at least 30 s
after startup with no panel opened. Warm follows two fixed passes over the
13 inline panels and a further 30 s settle. Values below are changes within
a start, off to on, with three-second inventories. Total PSS here includes
the shell, audio subscriber, backlight monitor, player monitor where present
and the inhibitor. The compositor is separate.

| Caffeine enabled | Stage 03.5 | Caffeine only |
|---|---:|---:|
| Added Qt render / Mesa driver / Mesa trace threads | 1 / 2 / 2 | 0 / 0 / 0 |
| Added helper threads / FDs | 0 / 0 | 1 / 4 |
| Cold shell FDs | 55 → 57 | 55 → 60 |
| Cold Lilith FDs | 52 → 59 | 52 → 55 |
| Cold shell DRM resident, MiB | 17.00 → 21.91 | 17.00 → 17.56 |
| Cold shell + helpers PSS change, MiB | +1.80 | +0.60 |
| Warm shell + helpers PSS change, MiB | +6.88 | +0.60 |
| Warm shell DRM resident, MiB | 55.21 → 57.39 | 57.21 → 57.08 |

One transient Qt pool thread appeared on both sides. Count the named render
and driver threads separately. The new child cost 0.57 / 0.55 / 2.33 MiB
PSS / USS / RSS while on, no process while off. The shell uses additional
pipe descriptors. Three compositor descriptors replaced a variable set of
dma-bufs and shared memory. Both sides returned to 52 after release in this
pair. A renderer cache may persist. Warm variation exceeds several of these
deltas. DRM and PSS can account for the same pages. Never add them.

In timed windows, CPU is the percentage of one core consumed by the shell,
its reaped children and surviving subscribers. At 100 Hz one tick in 30 s
is about 0.033 percentage points. The last column counts shell context
switches per minute. Spawn counts are observed lower bounds at 2 ms. The
external stimulus and Sentinel are outside the numerator.

| 30 s window | Shell + children CPU, % | Relevant children started | Switches/min |
|---|---:|---:|---:|
| Ten external volume changes, original | 1.408 | 30 pactl, 10 bash | 12,382 |
| Audio only | 1.037 | 0 | 11,870 |
| Ten next/previous commands, panel closed, original | 0.502 | 40 playerctl | 376 |
| Media only | 0.033 | 0 | 302 |
| Playing with panel open, original | 5.767 | 5 playerctl | 59,988 |
| Media only | 5.667 | 4 dbus-send observed, 5 reads | 60,168 |

* Audio took 112 → 24 ms median from completion of an external volume write
  to observing the value via IPC, five probes. This includes the probe cost.
  Subscriber CPU was 2.42 → 1.09 ms, with 106 → 20 scheduling events in
  the window. The former `pactl` used 0.81 / 0.53 / 5.26 MiB, one thread,
  nine FDs. The replacement used 0.84 / 0.55 / 5.23 MiB, one thread, seven
  FDs. The benefit is in event work and responsiveness.
* Media dropped a resident `dbus-monitor` at 0.22 / 0.19 / 2.61 MiB, one
  thread, four FDs. The fixture counted 30 → 10 property reads for ten
  track changes. With a visible panel the count stayed at five in 30 s,
  changing from GetAll to Get Position. There is no clear CPU difference
  during continuous panel animation. Absolute playhead errors in seconds
  were 0.281 → 0.288 steady, 0.557 → 0.575 at 1.2 s after Seeked and
  0.330 → 0.337 at 6.5 s after a silent jump. Worst of eight samples at
  unannounced 1.5× was 1.432 → 1.131. Paused values stayed fixed.
* Short idle windows on both trees rounded down to zero CPU ticks. Shell
  switches were 28 → 32 per minute. No idle CPU saving can be resolved.
  The two additional stripped programs occupy about 895 KiB on disk
  together and require no new system package on the target.

### Combined candidate

The sequential inventories below use the same state order on each tree.
Memory is in MiB. Triples are PSS / USS / RSS. Helper RSS is a sum of
process counters and can double-count shared libraries. The final column
counts Lilith FDs. Shell DRM counts resident system memory once per client.

| Tree | History | Caffeine | Shell | Helpers | Combined PSS | Shell threads / FDs | Shell DRM | Lilith FDs |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 03.5 | cold | off | 155.04 / 116.95 / 254.94 | 2.24 / 1.45 / 13.46 | 157.28 | 14 / 55 | 16.77 | 52 |
| 04 | cold | off | 155.35 / 117.21 / 255.30 | 2.18 / 1.48 / 10.96 | 157.53 | 15 / 51 | 16.98 | 52 |
| 03.5 | cold | on | 159.56 / 121.47 / 259.46 | 2.24 / 1.45 / 13.46 | 161.80 | 20 / 57 | 21.67 | 56 |
| 04 | cold | on | 155.41 / 117.28 / 255.37 | 2.67 / 1.96 / 13.23 | 158.07 | 16 / 56 | 17.48 | 55 |
| 03.5 | cold | released | 155.46 / 117.37 / 255.36 | 2.24 / 1.45 / 13.46 | 157.70 | 15 / 56 | 21.73 | 52 |
| 04 | cold | released | 155.43 / 117.31 / 255.40 | 2.16 / 1.48 / 10.96 | 157.59 | 16 / 52 | 17.23 | 52 |
| 03.5 | warm | off | 210.29 / 169.41 / 313.77 | 2.24 / 1.45 / 13.46 | 212.53 | 15 / 56 | 53.72 | 52 |
| 04 | warm | off | 229.34 / 188.38 / 333.04 | 2.16 / 1.48 / 10.96 | 231.50 | 18 / 52 | 49.23 | 49 |
| 03.5 | warm | on | 214.69 / 173.80 / 318.17 | 2.24 / 1.45 / 13.46 | 216.92 | 21 / 58 | 55.49 | 59 |
| 04 | warm | on | 229.36 / 188.41 / 333.07 | 2.73 / 2.03 / 13.28 | 232.09 | 19 / 57 | 48.97 | 52 |
| 03.5 | warm | released | 210.28 / 169.37 / 313.93 | 2.24 / 1.45 / 13.46 | 212.51 | 16 / 57 | 55.13 | 52 |
| 04 | warm | released | 229.36 / 188.41 / 333.07 | 2.16 / 1.48 / 10.96 | 231.52 | 19 / 53 | 55.11 | 52 |

The first sequential pair used the private Quickshell executable with its
default allocator settings. Cold with Caffeine off, the combined PSS
difference was +0.25 MiB. Enabling Caffeine cost +4.52 → +0.54 MiB and
+4.90 → +0.50 MiB of shell DRM, measured separately. The two new clients
together used about 1.59 / 1.26 / 7.62 MiB when cold and enabled, two
threads and eleven FDs. Without Caffeine only the audio client remains.
Lilith PSS stayed within 42.16–42.35 MiB in these inventories. Its buffers
rotate in threes, so snapshot FD counts include that variation.

Warm off showed a **+18.97 MiB shell USS difference** in this pair. The
candidate had four Mesa disk threads against one in the reference. Earlier
candidate starts spanned 168.73–184.11 MiB warm USS. Do not attribute that
whole spread to code or dismiss the high value. Track warm retention
separately from the within-start Caffeine cost.

**Metabolism policy on the target.** Two more pairs used the deployed
bar-only jemalloc policy. Each pair started two independent sandboxes at the
same time, reversing launch order on the second pair. Other tests ran on the
host. Compare USS within pairs because PSS is sensitive to which processes
share pages. The harness verifies the allocator mapping and configuration.
Values below are MiB, with the shell and the enabled client shown separately.

| Condition | 03.5 pair 1 | 04 pair 1 | 03.5 pair 2 | 04 pair 2 |
|---|---:|---:|---:|---:|
| Cold shell USS off | 72.87 | 72.30 | 72.28 | 72.89 |
| Cold shell USS on | 79.18 | 72.38 | 78.53 | 72.96 |
| Cold additional inhibitor child USS | 0 | 0.46 | 0 | 0.55 |
| Cold shell DRM increase on activation | 4.96 | 0.00 | 4.79 | 0.56 |
| Warm shell USS off | 94.55 | 93.51 | 93.71 | 94.41 |
| Warm shell USS on | 100.10 | 93.61 | 97.68 | 94.43 |
| Warm additional inhibitor child USS | 0 | 0.54 | 0 | 0.55 |
| Warm shell USS after release | 98.62 | 93.54 | 97.53 | 94.43 |

With this policy the warm off difference changed sign (−1.04 and +0.70 MiB).
The large unscoped difference did not repeat. Both starts went from one
Qt render thread to two on the original and stayed at one with Cortex.
Keep the scoped policy. Verify warm memory again on the installed system
before accepting a desktop result.

### Work across processes

| Combined build, 30 s | Original | Candidate |
|---|---:|---:|
| Volume, shell and children CPU | 1.409% | 1.003% |
| Volume, including private servers and Lilith | 2.086% | 1.454% |
| Volume, PipeWire + Pulse server + WirePlumber CPU time | 95.47 ms | 25.82 ms |
| Volume, shell switches/min | 12,516 | 12,034 |
| Volume, relevant launches / 10 changes | 40 | 0 |
| External write to IPC, median of five | 111 ms | 25 ms |
| Track changes, shell and children CPU | 0.602% | 0.067% |
| Track changes, including private servers, fixture and Lilith | 0.760% | 0.115% |
| Track changes, shell switches/min | 398 | 306 |
| Track changes, relevant launches / 10 changes | 40 | 0 |
| Track changes, GetAll + Get Position calls | 30 | 10 |
| Playing, visible panel, shell and children CPU in a separate pair | 5.30% | 5.40% |

The wider estimate adds matched `schedstat` thread runtimes from Lilith,
the private D-Bus daemons, PipeWire, WirePlumber, PipeWire-Pulse and
the fixture when present. One short-lived WirePlumber thread retired in
each window. Its final fraction is unavailable. Counts exclude the test
driver. The last stimulus can finish just after the sampler exits. One audio
trial coincided with a QML reload and was discarded and repeated. The harness
now rejects such runs. No idle or system RAM claim follows from these figures.

The scoped allocator repeat ran the candidate first with other sandbox
workloads on the host. The wider CPU estimates were 2.053% → 1.577% for
volume and 0.734% → 0.078% for track changes. Volume propagation was
110 → 24 ms. The same forty relevant children per ten events disappeared
in each scenario. These are short measurements at one event every three
seconds. The panel-open figures above remain the better test of continuous
animation cost.

## Verification and remaining checks

* Repository validation and the native release build passed, including
  61 Rust tests, 172 QML files with zero critical diagnostics, six shaders
  and two unit files. Type and style warnings remain, including incomplete
  Quickshell types. The deployment suite passed 114 checks, activation and
  rollback passed, and all four lock-input Qt tests passed. Eight launcher
  fixture cases exercised the guards and generated command with stubbed
  processes and a disposable home.

* `test-caffeine.sh` compared a fresh one-second `ext-idle-notify` probe,
  IPC, the PID-qualified runtime state and Sentinel. No phase mismatches
  across 111 samples with the boundary allowance. It exercised auto-hide,
  presented fullscreen, Super+D into and out of a focused special window,
  three reloads, client death and fallback, cancellation during a delayed
  reload, removal, shell death and startup off. Killing the shell released
  the inhibitor before a new shell started.
* `test-metabolism.sh --allocator` exercised locked input, rejected credentials,
  interrupted authentication, secure lock before mock sleep, delay FD,
  resume, DPMS and inactivity with Caffeine on and off. Tests used the
  disposable PAM and logind fixtures. No actual suspend or live lock.
* The private audio server covered default nodes, a simulated headset,
  virtual microphones, monitor exclusion, hotplug, first-channel percent,
  amplification, mute bursts, IPC writes, external changes, late binary,
  client crash and server loss/return. The MPRIS fixture covered metadata,
  selection, ignored services, player disappearance and return, declared
  and silent rates, seeks, track changes, duration, pause, controls and a
  rejected seek with no Position. No extra reads during the hidden steady
  interval. Missing Position yields expected Quickshell property warnings.
* The Pulse countdown, five expiries, wallpaper creation and edits, three
  panel passes and three Caffeine cycles were checked. The final two panel
  passes ended at 18 shell threads and 52 FDs each. Each enabled interval
  showed 19 threads and 57 FDs, each release 19 and 53. No monotonic growth.
  The sandbox lacks some desktop portals, power services and sockets.
* Disposable reload tests from `1707049` and between candidate generations
  checked one coherent reload, retention, failed loads, interrupted writes,
  rollback, redeploy, no-op and repeated reloads. Native install, idempotence
  and previous-file restore ran against an isolated staging directory.
  Six historical Sentinel reports and three pairwise comparisons replayed
  byte for byte with the original exit codes. The seven synthetic Sentinel
  scenarios were 10-second smoke tests, including fullscreen and soak.
  A separate `--upgrade-broken` run from pre-D42 `7041e83` verified exit 3,
  the surviving old shell, a complete recovery load and restored Caffeine.
* After authorization, use the physical panel at 1080p144. Check real jack
  insertion, Bluetooth profile changes, source routing and reconnect during
  playback and recording. Compare output and mic mute with the mixer. Try
  Firefox, streaming playlists, local players and concurrent players. Check
  art, seek, shortcuts, lock controls and player restarts. Check fullscreen,
  focus, Super+D and auto-hide in a game with Caffeine off and on. Verify
  secure lock before physical suspend, wake, authentication and removal
  of inhibition. Measure real frame timing, Intel RC6 and NVIDIA suspend
  in matching sessions. Sandbox results cannot certify those properties.

## Deployment and rollback

To reproduce the Stage 03.5 upgrade, run `make native`, `make validate`,
`make test` and `make diff C=birthday`. Check that only the three managers
will change. The active shell's PATH must include the chosen binary directory.
Keep a private copy of any previous binaries. The following Bash procedure
limits the install to these two files and avoids unrelated service restarts.
Run only when deploying.

```bash
set -euo pipefail
umask 077
bin=${XDG_BIN_HOME:-$HOME/.local/bin}
mkdir -p "$bin" local/sentinel
saved=$(mktemp -d local/sentinel/cortex-bin.XXXXXXXX)
printf 'Keep this backup directory %s\n' "$saved"
for name in birthday-audio birthday-caffeine; do
    dst=$bin/$name
    if [[ -e $dst || -L $dst ]]; then
        cp -a "$dst" "$saved/$name"
    else
        touch "$saved/$name.absent"
    fi
    tmp=$(mktemp "$bin/.$name.XXXXXXXX")
    install -m 0755 "native/target/release/$name" "$tmp"
    mv -Tf "$tmp" "$dst"
    cmp "native/target/release/$name" "$dst"
done
./deploy.sh --apply -c birthday
```

Keep the printed deployment ID separately. Require one confirmed full-set
reload, unchanged Caffeine request and agreement with the runtime file
after startup. Verify the client PIDs, volume, mic, media and `./doctor.sh --quick`.
Exit 3 means the new generation failed to load. Restore the files even if
the old generation is still running. Avoid manually copying QML into a
watched directory.

To revert, use the specific Cortex ID. Later deploys may have their own backups.
Inspect `./rollback.sh --show ID` and preview `./rollback.sh --restore ID`.
Use `./rollback.sh --restore ID --apply` and confirm the complete Stage 03.5
generation first. Confirm neither helper remains attached. Then restore the
two saved binary entries by same-directory rename. Remove a new binary only
when its matching `.absent` marker exists and its contents still match the
installed build. If deployment never reached QML, revert only the binary
entries already staged. Do not roll back other native binaries.

## Handoff for Stage 05 — Eclipse

Keep the exported Stage 03.5 tree as the comparison source. Follow the
[deferred Sentinel procedure](SENTINEL.md#stage-04-deferred-reference).
Start cold with the same clock and Caffeine settings as the accepted Pulse
capture. Check the native child is actually present while enabled. Keep
independent off/on and warmed sets. Inspect shell and helper PSS, switch
counts, frame timing, descriptor types and DRM residency together. Preserve
the scoped allocator, panel unloading, D42 reload contract, clean startup
off and secure lock path. The clean reference and physical checks are open.
No Stage 05 changes were made.

## Findings for Stage 07 — Arch Minimal Runtime

Recheck who starts UPower on a clean login before treating it as a free
battery source. Record startup time and resident PSS separately. Keep
PipeWire-Pulse, libpulse, D-Bus tools, the spectrum QML module, Quickshell
MPRIS, playerctl for atypical controls, backlight monitoring and existing
lock dependencies in the runtime inventory. Inspect other callers before
considering removal of any command. No new user unit or global service is
required. No packages or policies changed.
