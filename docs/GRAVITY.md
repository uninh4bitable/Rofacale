# Gravity — see where windows will go before dropping one

Off by default. `lilithctl gravity on` replaces the live push of Super+drag for this session:
while a window is held nothing else moves, outlines show where the windows in its way will go,
and dropping it does exactly that. `lilithctl gravity off` returns to the push.

- The dropped window stays where it is dropped, without a throw. Each window in its way takes the
  shortest step that clears the ones settled before it, nearest first, and may push others on.
  They end 12 canvas units apart. The same windows always give the same result.
- A [Nexus](NEXUS.md) group moves as one rigid body. Folded groups take no part.
- `lilithctl gravity anchor ID` holds a window in place (`free ID` lets go); the others go round it.
- Dropped on an anchored window there is no solution: the held window gets the urgent border, no
  outline shows, and only the held window moves.
- Windows that overlapped before the drag may go on overlapping. Dialogs and fullscreen windows
  neither push nor are pushed. Super+Ctrl+drag never pushes.
- A new window makes the others make room in the same way.
- One [Chronos](CHRONOS.md) step holds the whole chain.

`lilithctl gravity` answers with JSON: whether it is on, the anchors, the plan being shown and
whether it is a conflict.

## Cost
None while nothing is held. During a drag the plan is worked out at most once per frame. For a
chain (release build, p99 of 2 000 updates): 2 windows 0.4 µs, 10 windows 4 µs, 100 windows
0.25 ms, 250 windows 1.6 ms.

## Tests
`cargo test -p spatial --test gravity` (chains of 2, 10 and 100, 1 000 random layouts with groups
and anchors; `--release -- --ignored --nocapture` measures the cost) and
`scripts/lilith/test-gravity.sh PREFIX` (real windows: plan against result, closing mid-drag).
