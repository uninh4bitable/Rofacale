# Wormholes — two places on the canvas that lead to each other

There are none until one is made: Super+Alt+W with the pointer where one end shall be, then again
at the other. A small marker with a number shows each end.

| | |
|---|---|
| click a marker | go to the other end |
| hold it | look there; letting go returns (a visit of [Nexus](NEXUS.md): the keyboard stays and no window there receives anything) |
| drop a window on it | the window, or its whole group, lands at the free place nearest to the other end, and the view follows. No other window moves. One [Chronos](CHRONOS.md) step undoes it all |

- Both ends are on one canvas (output and tag). There are at most eight wormholes, kept in memory
  as long as the compositor runs.
- Nothing of the far end is drawn, not even small, until you look there.
- Like any visit it is refused during a lock, a pointer lock, a popup's grab, another drag, with
  the special workspace open or a window in fullscreen. A group with a member in fullscreen is not sent.
- A window that lands on the other marker is not sent on.

`lilithctl wormhole` answers with JSON. `here` sets an end at the pointer, `cancel` drops a single
one, `close ID` removes a wormhole, `send ID END WINDOW` (end 0 or 1) sends a window without the view.

## Tests
`cargo test -p spatial --test wormhole` and `scripts/lilith/test-wormholes.sh PREFIX`.
