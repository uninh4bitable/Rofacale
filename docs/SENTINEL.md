# Sentinel

`birthday-sentinel` (`native/sentinel`) measures the running session: memory, processor, graphics and power, from `/proc`,
sysfs and DRM. It only reads. No unit, login hook, network or permanent monitor; `make native` builds it and nothing
installs it. The target is 800 MB (763 MiB) at rest with the operating system included (set on 2026-12-22). It is
**never** a threshold for a regression.

```sh
make native
S=$PWD/native/target/release/birthday-sentinel
"$S" --help
```

Results belong under `local/sentinel/`, which is ignored: they hold process names, PIDs, times and device information.
Arguments, environments, open paths and window titles are not recorded. Use neutral labels and read before sharing.

## The desktop at rest

```sh
make sentinel-baseline
```

It prints a new directory, `local/sentinel/baseline-<UTC>.<suffix>/`, and goes on in the background. Close the terminal and every
other program; stay on AC with a still wallpaper and the usual display settings. If the desktop would sleep or lock meanwhile, caffeine
can be turned on for the whole run where that is safe; note it. Sentinel never changes the idle policy, closes nothing and does not
start while Codex runs.

It looks every five seconds, for up to 15 minutes, until 60 seconds in a row were clean: one Lilith, one shell, no other programs,
agents or test drivers. Then come three windows of 60 s, 20 minutes without a touch, and five minutes of what the shell does. Allow 30
minutes after closing the last program, and do not log out.

- `idle.json`, `report.md`: the three windows. `stability.json`, `stability.md`: the 20 minutes.
- `pulse-shell.json`, `pulse-lilith.json`: helpers started, wake-ups per thread, kinds of descriptors.
- `install.txt`: time, paths, hashes and age of what was measured. `sentinel.log`: what it waited for, and the end.

`"$S" detail FILE.json` writes a table again. Read conditions and warnings of each part. A capture with programs, agents or warnings in it
is kept as `diagnostic`. Nothing is subtracted.

## Two builds

```sh
D=$(mktemp -d "$PWD/local/sentinel/pair.XXXXXXXX")
capture() {
  "$S" baseline "$D/$1.json" --revision "$2" --conditions laptop-static-ac-v1 \
    --profile development-idle --scenario warm-idle --delay 30 \
    --repeat 3 --seconds 60 --interval-ms 5000
  "$S" report "$D/$1.json" > "$D/$1.md"
}
capture before installed-A
# later, after the change and as long a rest
capture after installed-B
"$S" compare "$D/before.json" "$D/after.json" --relative-pct 5 > "$D/delta.md"
```

`--revision` names the **installed** build; the checkout says nothing about it. `--conditions` names the setup (machine, displays, refresh,
wallpaper, power profile, Game Mode, open programs) and has to be the same on both sides. No builds, media or games meanwhile.

`compare` wants the same plan, version, power, GPU and other programs. Gauges are medians within a window, counters rates; then median and median
absolute deviation (MAD) over the windows. A change counts if it is above the **largest** of 5 % of the baseline (`--relative-pct`), three times the
larger MAD, and a floor: 32 MiB global, 4 MiB PSS, USS or resident DRM, 2 descriptors or threads, 0.5 points of processor or render, 1 point of
global busy or RC6. It exits with 0 for no regression, 1 for one, 2 for an error and 3 if the captures cannot be compared or have fewer than three
windows. A borderline result: repeat on alternating builds. No verdict about load that this machine had for other reasons.

## In private

The harness runs the shell of the repository in a headless Lilith with its own PID, network, `/dev`, runtime and home (`bwrap`), one output,
pixman, default settings, and prints the directory of its result.

```sh
scripts/lilith/test-clients.sh
export REVISION=$(git rev-parse --short HEAD)-local
for scenario in cold-idle warm-idle panels panzoom theme fullscreen; do
  scripts/lilith/test-sentinel.sh "$scenario" 30
done
scripts/lilith/test-sentinel.sh soak 1800
"$S" compare a1/run.json,a2/run.json,a3/run.json b1/run.json,b2/run.json,b3/run.json
"$S" frames a1/plock.log
```

Cold is the first window after the compositor can be reached; the others wait six seconds. Independent repeats are separate starts. `--sandbox-root PID`
follows the parents from that process; global counters stay those of the host. For a leak compare plateaus after the same cycles, not
one rise. These loads are synthetic and say nothing about pixels, scan-out or how an animation looks. At least 100 ms between samples, at most 20,000 a run,
24 hours; plan the disk for it.

## One process

`"$S" pulse PID [--seconds 60] [--interval-ms 2]` prints the children it starts, by name, context switches per thread name, processor time and kinds of descriptors.
It polls `/proc/PID/task/*/children`, so a child shorter than an interval can be missed: counts are lower bounds. Switches approximate wake-ups. Use
5 ms or more beside another capture.

```sh
"$S" pulse "$(systemctl --user show birthday.service -p MainPID --value)" --seconds 120 > local/sentinel/pulse.json
```

## What the numbers mean

A file (schema 1) holds the plan, version, revision, start, delay, runs and samples. A missing key is something that could not be read.

| Quantity | Meaning |
|---|---|
| Global | MemTotal − MemAvailable. MemAvailable is an estimate of the kernel. Swap, zram, slab, page tables, shared memory and cache overlap: never add them |
| Processes | PSS, RSS, USS and swap from `smaps_rollup`. Only PSS shares out what is mapped in common |
| Groups | One per process, from names, parents, cgroup and UID: `birthday` is the shell, its helpers and the session's services are `auxiliary`, test drivers `driver`. Look at the raw names |
| Processor | Ticks of a process over the time that passed, 100 % for a core. What is born and gone between two samples cannot be told |
| Graphics | `fdinfo` of known Intel nodes, once per client. Resident, active and shared bytes overlap |
| Presentation | `PLOCK_TRACE` with `PLOCK_LAT=25` records `wp_presentation` of a test window |
| Cost | Sentinel's own memory, scan time and processor time |

Samples follow each other; they are not one moment of the kernel. A process may end or a PID come again in between, which is checked for but not excluded.

## Caffeine

Each sample has `system.shell.caffeine`: `on`, `off` or `unknown`. The shell writes `on PID` or `off PID` to `$XDG_RUNTIME_DIR/birthday-caffeine` whenever its
inhibitor changes; Sentinel believes it if exactly one shell runs and has that PID. `compare` refuses captures whose states differ or are not one known state.
`scripts/lilith/test-caffeine.sh` checks the chain in private: a client of `ext-idle-notify` has to see the compositor go idle exactly when caffeine is off, through
fullscreen, a hidden bar, changes of focus, a helper that dies and a new start.
