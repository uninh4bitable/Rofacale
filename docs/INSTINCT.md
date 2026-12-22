# Instinct — a place offered to a new window

Off by default. When it is on, a new window that has a usual place gets an outline there and one
line at the bottom of the output saying why. The window stays where it opened until you answer.

| | |
|---|---|
| Super+Alt+Y | accept: the window goes there, as one step of [Chronos](CHRONOS.md) |
| Super+Alt+N | dismiss, this once |
| Super+Alt+M | mute this pair of programs |

The offer goes away by itself after 12 seconds, or when any window is moved.

## Where an offer comes from
1. **Your rules**: `lilithctl instinct rule zen kitty right`.
2. **Habits**, only with `lilithctl instinct learn on`. Each time you drop a window by hand, every
   other program on that canvas counts one example: beside it (at most 64 units away) on some side, or
   not. A side is offered from 5 examples and 80 % on (`need N PERCENT`). The last 20 examples of a
   pair count, so a new habit replaces an old one.

Not counted: windows moved by requests, Gravity, wormholes or an accepted offer, and drops that
you undo. No offer is made for dialogs, for a window whose region you drew, or where the
place is taken.

## What is kept
`~/.local/state/lilith/instinct`, a short text file: the switches, rules, mutes and at most 64 pairs of
program names (`app_id`) with sides. Never titles, contents, commands or times. Nothing is
written until you ask for something to be kept. `lilithctl instinct` shows all of it, `forget [APP]` deletes
habits, `off` and `learn off` stop each half.

There is no daemon, network or model. The one timer runs from the opening of a window to the end
of its offer.

## Tests
`cargo test -p spatial --test instinct` (steady, mixed and changing habits, judged on the placements
that come after the learning) and `scripts/lilith/test-instinct.sh PREFIX`.
