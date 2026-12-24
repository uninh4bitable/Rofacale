# Tethers — a limb of flesh between two windows

A limb grows out of one window and takes hold of another. From then on the two hang on each other: loose, nothing happens; drawn, one
pulls the other along. [Nexus](NEXUS.md) groups are rigid, several windows that move as one. A tether is elastic: both ends stay free, and
one of them can be anywhere.

| | |
|---|---|
| Super+A | flesh comes out of the focused window and gropes after the pointer |
| then Super+A over another window, or a click on it | it takes hold of that one. If the two are bound already it lets go |
| then Escape, a click beside, the same window again, or 30 s | it draws back |
| Super+Shift+A | it hauls in what hangs on this window, beside it and in view, from however far. Again: all of it goes back to where it was |
| Super+Ctrl+A | the view and the focus follow it to the other window; again, back, or on to the next one if there are more |

- **It is a leash, with slack**: a quarter more than the way it was bound over (`tetherslack`), at least 180. Drag a window beyond that and
  the other one comes; what is heavy comes later and slower, and what is in its way is shoved aside (D22, D23).
- **It never tears by accident.** It lets go when it is told to, when one of its windows closes, or when one goes to another output.
- **A window that wants attention says so through it**: three lumps run to the window at the other end, also from out of view.
- **What hangs together goes together** into the [black hole](ABYSS.md) and out of it. A group on one end is hauled and pulled as one body.
- Undo (Super+Ctrl+Z) takes a haul back in one step. Where [Chronos](CHRONOS.md) puts windows the flesh gets longer instead of tugging at them.
- Eight at a time, and as many on one window as there are. A fullscreen window shows none. With the animations off it hangs still, and all keys work.

`lilithctl tether` lists them as JSON; `reach`, `link ID ID`, `cut ID`, `haul [ID]` and `follow [ID]` do what the keys do. In `lilithctl state` every
client has `tethers`, how many it holds. All of it is in memory only and ends with the compositor.

## The physics

- **The windows** move by the one solver that all windows have (`inertia.h`). `glide_tug` changes speeds and nothing else, before a step of it, and
  only along the tether: what one end gets the other gives, by their masses. It is a muscle and not a spring: it slows down what comes too
  fast, so nothing is flung against the other window. Then friction, collisions and shoves are what they always are. The window in the hand has no
  mass that could be moved, and a pull that moves nothing for 0.3 s ends until something changes.
- **Hauling** is a hand on the guest (`glide_haul`): it takes up the slack, draws, and lets down. What gives way is shoved, what cannot is
  climbed over and makes room afterwards, as for a new window.
- **The limb** (`native/limb`): 22 masses on a rope with weight and drag, 240 steps a second. It has a tone, takes in what hangs loose and
  gives way when it is drawn. Its volume stays, so it gets thin and sinewy. The pointer pushes it, a moving view leaves it behind.
- **At its ends** it lies on the window with a palm and six fingers that shut when it pulls. The rest is below all windows and covers nothing
  that somebody reads, except while it reaches or hauls.

## How it looks

The flesh of the guts ([LILITH.md](LILITH.md), D80), with their 6x9 letters, their twelve shades and their four tissues, mixed from the palette. Its
own: folds while it is loose and cords while it is drawn, boils, sores, and maggots. Each character is one texel (`tether_flesh`), and what is
on the screen is only printed from that (`tether_print`).

On a light ground (inverted colours, a paper theme without the wall) the guts turn their shades around, as a print does. A body cannot: its light would be
below, and it looked like smoke. So `tether_dye` has raw meat for the day, lit from above, a third of it in the state of the theme, and never so bright
that it does not stand out; and its shadow darkens what it falls on, instead of being a letter.

## What it costs

At rest nothing: no frame is asked for, the limb is not worked out, and the compositor used no CPU time in 3 s (0 ticks of 10 ms). Its skin creeps on, at most
24 times a second, only in frames that something else has caused. Out of view it is not worked out either, and still pulls.

While it moves, a frame costs 0.2 ms of CPU, and on the Intel GPU at 1920x1080, across 800 pixels, at most 2.5 ms: 0.7 for its characters, 0.7
for printing the body and 1.1 for the two grips, each measured with a glFinish of its own, which makes them dearer than they are together. Only
its own boxes are damaged. The programs and textures exist while there is a limb and go with the last one.

## Where it is

| | |
|---|---|
| which windows are bound, and where a guest lands | `native/spatial/src/tether.rs`, 6 tests |
| the limb and its shape | `native/limb`, 12 tests |
| what it does to the windows | `glide_tug`, `glide_haul` in `src/inertia.h`; `tests/lilith/inertia.c` |
| nodes, frames, keys, drawing | `src/tether.h`, Lilith patch 0064 |
| on real windows | `scripts/lilith/test-tether.sh PREFIX` |

`lilithctl debug` has a line for all of them and one for each: `awake` is how many move, `way` whether it hauls (1 here, 2 arrived, 3 back).
