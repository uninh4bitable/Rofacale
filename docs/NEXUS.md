# Nexus — windows that belong together, and a look elsewhere

A group is a set of windows that moves as one body. Lilith patch 0049 (`src/nexus.h`) does what
is seen; which windows form a group is kept in `native/spatial` (Rust, linked into the compositor).
The shell holds nothing: restarting it changes no group.

## Keys
| | |
|---|---|
| Super+Alt+G | join the focused window with the one focused before it |
| Super+Alt+U | take the focused window out of its group |
| Super+Alt+F | fold its group into one symbol, or unfold the one under the pointer (or the last folded) |
| hold Super+Alt+1…9 | look at that bookmark; letting go returns |
| left click during a visit | stay there. Any other button or key goes back |
| click on a symbol | unfold. Super+drag on it moves the group |

The regions are the bookmarks that Super+Shift+1…9 already save: position and zoom.

## Groups
- A window is in one group at most. A group of one is dissolved.
- Dragging a member drags all, and the group pushes others as one body. Nothing pushes a member
  away from the rest, and a dropped group does not glide.
- They change output and tag together, as far apart as they were. A drag is one step of
  [Chronos](CHRONOS.md) for the whole group.
- Folded windows keep running and keep their place, get no focus and are skipped by Super+Tab. Asking for one
  (`lilithctl focus`, an activation) unfolds the group. If the leader closes, the next one leads.
- Never grouped: fullscreen windows, the special workspace, unmanaged X11 windows, popups, layers.
  A group with a member in fullscreen cannot be folded.
- Groups last as long as the compositor. Nothing is written to disk.

## Visits
The camera goes to the place and comes back to where it was. Meanwhile the keyboard stays with the
window that had it and the pointer reaches no window, so nothing at the place visited receives an event.
A visit is no step of Chronos. It ends by itself when the session locks, the tag changes or its
output disappears, and it is refused during a drag, a pointer lock, a popup's grab, with the
special workspace open or with a window in fullscreen.

## Requests
`lilithctl nexus` answers with everything; `lilithctl subscribe` then sends one line per change:
`{"event":"nexus","version":1,"revision":7,"group":{…}}`. A reader that finds a gap in `revision` asks again.

| `lilithctl nexus …` | |
|---|---|
| *(nothing)* | JSON: version, revision, groups |
| `link ID ID…` | join these windows; the first one's group, if it has one, takes the others |
| `unlink ID`, `dissolve GROUP` | |
| `fold`, `unfold`, `toggle GROUP` | |
| `focus GROUP` | show the whole group and focus its leader |
| `name GROUP NAME` | letters, digits, `-`, `_`, `.` |

`lilithctl visit X Y ZOOM [OUTPUT]`, then `visit stay` or `visit back`; `lilithctl mark peek N` is
what the key runs and is refused once the key is up. `state` gives every window its `group` and `folded`.

## Cost
No timer and no work per frame: windows carry a copy of their group that is refreshed when a group changes.

## Tests
`cargo test -p spatial` and `scripts/lilith/test-nexus.sh PREFIX`.
