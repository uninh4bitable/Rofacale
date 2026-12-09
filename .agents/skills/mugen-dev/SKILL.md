---
name: mugen-dev
description: Engineering procedure for Mugen Shell (Quickshell/QML) and its Hyprland Lua overrides in this dotfiles repo — feature work, component navigation, animation, and performance diagnosis. Use when a task changes or investigates files under config/quickshell/mugen-shell/ or config/hypr/, or asks about a shell component, singleton, animation, shader or frame-time problem. Not for deploy-only or docs-only tasks.
---

# Mugen Shell development

Source of truth is the code; the indexes only tell you where to look. Pair with the official
`qt-qml` skill (QML best practices) when writing QML and `qt-qml-review` before committing QML.

## 1. Locate (cheapest first, stop when answered)
| Need | Command |
|---|---|
| component API + uses / used-by | `make qml Q=<Name>` |
| who depends on X (depth n) | `scripts/dev/qmlmap.py usedby <Name> -d 2` |
| one file's section of the QML index | `graphify section "components/…/<File>.qml"` |
| sh/py/lua/json symbol | `graphify def <X>` · `graphify callers <X>` |
| a Quickshell type's real API | `rg -n '/<Type> 0' -B4 -A80 -g '*.qmltypes' /usr/lib/qt6/qml/Quickshell` (props, signals, methods, `prototype:`) |
| Qt type behaviour | `scripts/ai/qt-docs.sh search "<q>" 6.12`, then `read <file.html> [member]` |
| visual rules | `graphify section "Motion"` / `"Glass and blur"` / `"Rules for new UI"` (docs/DESIGN_SYSTEM.md) |

Never guess a Quickshell API from memory: check the qmltypes. Singletons live in `lib/`
(`pragma Singleton`, registered by directory import). Semantic LSP navigation was evaluated and
rejected for QML here (qmlls misses cross-directory references) — use qmlmap + `rg`.

## 2. Change
- Reuse tokens: durations/easings from `lib/Motion.qml` (`Motion.dur(ms)`, `fast`, `standard`,
  `gentle`, `easeOut`…), colours from `lib/Colors.qml`, radii from Motion. No literal durations or hex.
- Honour `Motion.reduced` (Game Mode / reduce-motion) and `Motion.ambient` for idle animation.
- Do not redesign: crimson palette, wet-glass blur, organic/symbiote transitions, tray, workspaces,
  battery profiles, Game Mode and screen recording keep their current look unless the task says so.
- New QML/asset file under `config/` → add to `manifest.tsv`. `*.frag` edit → `make shaders`.
- Host values (monitor, GPU, device) → `configs/local.lua` or `local/`, never shared files.

## 3. QML performance rules (defaults; break one only with a stated reason or a measurement)
Budget: 144 Hz ≈ 6.94 ms per frame on this machine; a reference, not a promise.
- Bindings: keep them cheap and pure; no JS loops, allocations or `Qt.binding` chains in hot
  properties. Typed properties (`int`, `real`, `bool`) over `var`. Watch for binding loops in logs.
- Reactive over polling: signals, `Connections`, `FileView` watches, Quickshell services. A `Timer`
  needs a reason; never < 100 ms unless driving an on-screen animation, and `running` only while visible.
- Lifecycles: `Loader { active: … }` / `asynchronous` for heavy, rarely shown UI; avoid create/destroy
  churn in repeaters; reuse delegates. `Process`: one owner, stop it on close, no orphaned children.
- Rendering: avoid overdraw (stacked translucent full-size layers), unneeded `clip`, `layer.enabled`
  and `ShaderEffect`/`MultiEffect` passes on large items; `Image.sourceSize` set to display size.
  Canvas: repaint only on change (`requestPaint` from signals), never per frame without need.
- Animations: interruptible (`Behavior`/`SmoothedAnimation`/springs retarget mid-flight), symmetric
  open/close/reverse, no state jumps on rapid toggles; stop ambient loops when hidden or `Motion.reduced`.
- GUI thread: no synchronous file/process work in handlers; use `Process`/`FileView` async paths.

## 4. Diagnose performance (evidence before change)
1. Static first: `python3 -I <qt-qml-review>/references/lint-scripts/qt_qml_lint.py --summary --diff=HEAD`
   (PRF/IMG/BND rules), plus `qmlmap usedby` to see who rebuilds when a singleton changes.
2. Runtime numbers need the user: the live desktop must not get a second shell or preview without
   asking. Proposed, user-run: `QSG_RENDER_TIMING=1` or `QSG_VISUALIZE=overdraw` on a test instance
   (`qs -p <worktree path>`), `quickshell` logs for binding loops/warnings, `nvidia-smi`/`intel_gpu_top`.
3. Compare before/after with the same scenario; report frame-time or CPU numbers, not impressions.
`qt-qml-profiler` does not apply: Quickshell ships without a QML debugger hook.

## 5. Validate (all must pass before handing back)
`make validate-fast` → for QML/shaders/Hyprland: `make validate` (qmllint, qsb byte-equality,
`Hyprland --verify-config` on a throw-away tree) → `make diff C=<component>` to show the installed
delta. Never `./deploy.sh --apply` unless the user asked. After integration: `make graph-update`.
