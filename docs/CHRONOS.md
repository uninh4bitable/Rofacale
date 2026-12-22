# Chronos — try, confirm and undo a layout

Chronos remembers where windows were on the canvas. Super+Ctrl+Z puts them back as they were
before the last gesture, Super+Ctrl+Shift+Z undoes that. Lilith patch 0048 reads and places the
windows; everything remembered is in `native/spatial` (Rust, linked into the compositor).

## What one step is
- A drag, a resize, a window sent to another output, a new window that pushed others away, or a
  confirmed proposal. A step lasts until the last window it moved is at rest, so undoing a push
  brings the whole chain back.
- It holds the geometry that changed and, if the same gesture changed them, camera, zoom and focus.
- Looking around (pan, zoom, bookmarks, focus) is not a step.
- Undo leaves the camera alone if it shows any window that came back. Otherwise the camera returns
  to where the gesture was made.
- During a glide, undo stops the windows first. During a drag it answers `busy`.
- Fullscreen is not undone. The window's place on the canvas underneath is.
- Closed windows are never reopened. The others in their steps still return. On an output that is
  gone, windows stay where they were taken and only recover position and size there.
- Restored windows are placed at once, without a glide.

The history keeps 64 steps and at most 2 MiB, in memory only: no titles, no pictures, nothing on
disk. A new step drops what could be redone.

## Commands
Coordinates are canvas units with `[0 0]` at the top left of the view of Super+Home; they do not
depend on the camera. IDs are those of `lilithctl state`. An ID is never used again.

| `lilithctl chronos …` | |
|---|---|
| *(nothing)* | JSON: steps to undo and redo, bytes, proposal, points |
| `windows` | JSON: ID and box of every window on the canvas |
| `undo`, `redo` | as the keys |
| `propose ID X Y W H …` | hold a layout; no window moves |
| `preview`, `preview off` | show or hide its outlines, in the accent of the palette |
| `confirm`, `cancel` | place it as one step, or forget it |
| `point save NAME` | name the current layout (up to 32; letters, digits, `-`, `_`, `.`) |
| `point propose NAME` | propose that layout for its windows that still live |
| `point delete NAME` | |

Example: `lilithctl chronos point save trabajo`, move things around, then
`lilithctl chronos point propose trabajo && lilithctl chronos confirm`.

While the session is locked only the first form is answered.

## Cost
No timer and no process. With no gesture open, a frame checks one flag. A gesture copies 40 bytes
per window when it starts and when it ends.

## Tests
`cargo test -p spatial` (1 000 gestures against a model, 200 random histories with closing and
reused slots, bounds) and `scripts/lilith/test-chronos.sh PREFIX` (real windows and keys: drag,
push, mid-flight undo, fullscreen, a client that does not answer, closing in between).
