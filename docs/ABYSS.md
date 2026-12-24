# Abyss — a black hole that keeps windows

Nine places outside of the canvas, one for each number key. Nobody goes there: a black hole takes a window away and gives it back
to where the pointer is, out of the other end of the screen. The [Real Wall](REAL_WALL.md) eye bears it, throws it and commands it from afar.

| | |
|---|---|
| Super+Shift+1…9 | the hole takes the focused window to that place |
| Super+1…9 | it gives back all that are there. If none are, it takes back those that came from there: the same key puts them away again |
| Super+0 | everything that is stored circles the eye, each with a letter, its place and its title |
| there: a letter, a click, arrows or Tab and Return | that window comes, alone, whatever place it is in |
| there: 1…9 | that whole place comes |
| there: Escape, 0, a click beside them, or 30 s | they go back |
| the same key while something is on its way | turns it around where it is |

- **What the key asks for has happened when it is released.** The focus is already on the next window, or on the one that comes. The
  hole only shows it, and nothing has to wait for it.
- **They come to the pointer**, as a new window does (D77, `spawnatcursor`): the last one used around it, and those that were stored with it
  in their places to that one. Other ones go beside them, as near as there is room, so that none hides another whole. All of them are in
  view, on the output in use, and the one under the pointer has the keyboard. Where one of the same size lies there already, that keeps an
  edge to be seen by.
- **The hole opens across from the pointer**: at its place mirrored through the middle of the output, for both ways. So it never lies on what one
  looks at, and the windows cross the desk. Near the middle, where the iris is, it goes outwards on that side until the iris is free.
- **What belongs together goes together**: a group of [Nexus](NEXUS.md), windows on a [tether](TETHERS.md), and a window with its dialogs.
- **Whoever asks for a stored window gets it**: Super+Z with SONE in there, or `lilithctl focus`. A program that asks for attention by
  itself stays where it is, but the eye twitches, and it has `urgent` in the list.
- A fullscreen window comes back in fullscreen. One that ends in there is gone; on its way out it falls back in.
- Eight to a place, 24 in all (`config/config_abyss.h`). When there is no room, or nothing to give, the eye twitches and nothing
  else happens. The window above the canvas (Super+D) cannot be stored.

`lilithctl abyss` lists them as JSON; `send N [ID]`, `call N`, `bring ID|APP_ID` and `orbit` do what the keys do. In `lilithctl state`
every client has `abyss`, 0 or its place. All of it is in memory only and ends with the compositor, as its windows do.

## What it costs

A stored window is a client whose node is off: no frame, no frame callback, and it is told that it is suspended, on which browsers and
toolkits stop drawing. A program that computes or plays music goes on doing so. What is kept is its last picture, a buffer of the
client's own, and with that it comes out at once. The compositor has no timer for any of this and draws nothing.

The hole exists from its birth until it has evaporated, about two seconds, and with it every program and texture. On the Intel GPU
at 1920x1080 a frame of it took 2.0 to 3.1 ms with a window or 14 in orbit, up to 4.1 with one of the whole screen, and 10.1 at worst.
Making it takes 28 to 33 ms and each window 12 more, 17 to 23 if it fills the screen, before anything moves. It costs what the smaller one of D78
did, as light is followed along six rays for a letter and not for each of its 54 pixels.

## It is printed

Nothing of it is a picture. It has the grid, the letters and the inks of the eye (`glyphs` and `ink` of `native/real-wall`): 6 by 9 pixels a
place, fifteen letters from `.` to `@` for more and more light, and five inks from ash through flesh to blood that dries. A place has one
letter and one shade, and nothing finer is drawn, so edges are steps of whole letters (`gl.rs`):

1. The windows that fall are read once, each place compared with every letter of the terminal, as windows are that open and close. What is
   written there falls as it was written; where there is nothing, they are made of code. The tide moves the letters. It
   does not draw them out: where the window is drawn out, they repeat.
2. For each letter of the hole a texel is weighed: six rays through it, what they bring from the rings, and what of the desk is behind.
   The brighter one gets the place. So the bent desk is made of letters too, each as heavy and as red as what is there.
3. The letters are printed.

On a wall with inverted colours it is printed on the dark of the letters there, for light to be light. Only the shadow is dark without a
letter: where a ring glows too little for one, the wall is seen through it.

## The physics

- **Light** (`geodesic.rs`): the paths of light around a Schwarzschild hole, u'' = 3/2 u² − u, integrated once into a table. What is
  behind it is seen along them: the real desktop, bent, with the ring where light has gone all the way round. The shadow has the
  radius 2.598 r_s, as it must.
- **It spins** (`kerr.rs`), at 0.96 of what is possible. So its shadow is no circle: it is flat on the side that comes towards us, with
  the outline that Bardeen found in 1973, and what is seen through the space around it is dragged along. It is seen 73° from its axis, so
  that the inner ring crosses the shadow as a blade of light. No eye has that.
- **The disc is torn.** Such a hole turns the plane of every orbit that does not lie in its equator, faster the nearer it is (Lense and
  Thirring), and tears a disc into rings that stand in planes of their own and turn against each other. There are three, each seen through
  the same bent light, over and under the shadow. Their colour is shifted by g = √(1 − 3/2 r) / (1 − Ωλ), gravity and motion together.
- **It is made of sinew**, not of gas: cords that wind along the orbit, wet, with embers in the cracks. Shreds hang from the inner edge of
  each ring into the one below. A heartbeat runs through all of it from the outside in. What is hottest is ash, what cools is blood: the
  blade and the side that comes towards us are pale, and the other side goes out.
- **While it gives something back it throws jets** along its axis, wound up by the spin, as holes do that are fed.
- **The window** (`tide.rs`): 26 by 18 masses on springs, under the gravity of Paczyński and Wiita, which has the last stable orbit
  and the capture of a real hole. The near side is pulled harder than the far one, which is all that a tide is: it is drawn out, wound
  up by the disc, and shines where it is torn. The dragging falls off with the cube of the distance, so from the other end of the screen
  most of the way is a straight fall. Nothing in it is a curve that somebody drew.
- **Coming out** is the same motion backwards: a white hole is a black one with time reversed. So it can be turned around anywhere.
- **It ends by evaporating**, as Hawking has it: its radius goes with the third root of the time that is left, so it shrinks slowly and then all
  at once, and the last of it is light.
- **The choice** (`cards.rs`): orbits after Kepler, the inner ones faster.
- What is not real: that it lets anything out, and that the desk stands. On the panel r_s is some 4 mm, which takes half the mass of the
  Earth.

## The eye

The hole is a thing of its own, and the eye keeps its pupil. The eye looks first to where the hole has to go, strains, and bears it at the
rim of its iris, where it swells and trembles; then the lids fly open and the hole is thrown. From there on the eye commands it: the pupil
is a slit that points at the hole, the gaze moves ahead and the hole follows, and the blood runs in or out with the windows. At the end the lids
close on it, it goes out, and the eye blinks at the light. The hole takes a place where it does not cover the iris that looks at it.

With another wall the hole comes out of nothing. With the animations off (Game Mode) there is none, and all keys work.

## Where it is

`native/black-hole` has the motion and the drawing (`include/black_hole.h`); `src/abyss.h` of patch 0061 the windows, the keys and the
node, painted inside the frame like the transitions of windows (wlroots patch 0002); `native/real-wall/src/life.rs` the eye (`feel`, `wink`).
Decisions D76, D78 and D81.

    scripts/lilith/test-abyss.sh PREFIX [OUT_DIR]      # on real windows, two outputs
    cargo test --manifest-path native/Cargo.toml -p black-hole -p real-wall
