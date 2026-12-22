# Morphosis — a map that stays readable when zoomed out

Off by default. `lilithctl morphosis on` lets windows that became too small to read turn into cards
with the name of their program; `off` returns to the plain zoom, which is never changed otherwise.

- A card starts to show below zoom 0.60 if the window is also smaller than 460 × 460 output pixels
  in area, and is opaque from zoom 0.45 and 340 × 340. In between the two blend, depending on the
  size alone: there is no timer, and a resting zoom cannot flicker.
- Behind an opaque card the client is not drawn and gets no frame callbacks, as when it is covered.
  It keeps running and keeps its memory.
- The members of a [Nexus](NEXUS.md) group are joined by lines to their leader.
- A click on a card brings its window up at full size, or as large as fits. That click is not
  passed on; the next one is the window's. Super+drag moves the window as usual.
- Windows in fullscreen, the special workspace and unmanaged X11 windows never turn.
- The name is drawn once per card by the bar's font. No picture of a window is kept. Icons are not
  shown: the compositor has no icon loader and the shell does not draw on the canvas.

## Tests
`scripts/lilith/test-morphosis.sh PREFIX`: identical pixels when off and at zoom 1, swinging around
the thresholds, clicks, dragging, fullscreen, folding and closing from a card.
