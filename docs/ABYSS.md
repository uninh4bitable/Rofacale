# Abyss — a black hole that keeps windows

Nine places outside of the canvas, one for each number key. Nobody goes there: a black hole takes a window away and gives it back
to where the pointer is, out of the other end of the screen. The pupil of the [Real Wall](REAL_WALL.md) eye is a black hole too: it tears in two, and when the
smaller one has done its work the two go around each other and merge.

| | |
|---|---|
| Super+Shift+1…9 | the hole takes the focused window to that place |
| Super+1…9 | it gives back all that are there. If none are, it takes back those that came from there: the same key puts them away again |
| Super+0, Super+Shift+0 | the pupil itself becomes the hole, and everything that is stored goes around it, each with a letter, its place and its title |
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
- **Whoever asks for a stored window gets it**: Super+M with TIDAL in there, or `lilithctl focus`. A program that asks for attention by
  itself stays where it is, but the eye twitches, and it has `urgent` in the list.
- **A window that is out of view is taken before everybody's eyes.** The hole pulls it in over the edge of the screen on the side where it lies,
  from however far away.
- A fullscreen window comes back in fullscreen. One that ends in there is gone; on its way out it falls back in.
- Eight to a place, 24 in all (`config/config_abyss.h`). When there is no room, or nothing to give, the eye twitches and nothing
  else happens. The window above the canvas (Super+D) cannot be stored.

`lilithctl abyss` lists them as JSON; `send N [ID]`, `call N`, `bring ID|APP_ID` and `orbit` do what the keys do. In `lilithctl state`
every client has `abyss`, 0 or its place. All of it is in memory only and ends with the compositor, as its windows do.

## What it costs

A stored window is a client whose node is off: no frame, no frame callback, and it is told that it is suspended, on which browsers and
toolkits stop drawing. A program that computes or plays music goes on doing so. What is kept is its last picture, a buffer of the
client's own, and with that it comes out at once. The compositor has no timer for any of this and draws nothing.

The hole exists from its birth until it is swallowed, three and a half seconds, and with it the pictures of its windows. What it is drawn with
is made once, when the session starts, and stays. On the Intel GPU at 1920x1080 a frame of it takes 2.4 ms on average, some 1 ms of which
is the disc, and 5 to 7 at worst; two to three times that when the machine has other work. A key makes nobody wait: the way of a window takes 20 ms
to compute, and is computed a few moments in each frame while the hole is still coming out of the eye.

## What happens when

Each thing goes over into the next one, at the pace that its weight allows. Seconds after the key, at `animations 1`:

| | takes | gives |
|---|---|---|
| the pupil shakes, and tears | 0.00 to 0.35 | the same |
| the window feels the hole | from 0.35 on, while the hole still swings out | is thrown from then on |
| the hole is in its place, and the sinew snaps | 0.73 | 0.73 |
| the window is gone, or there | 2.05 | 1.78; one can read it after 1.1 |
| the hole falls back | 2.1 | 1.75 |
| the two are one | 3.16 | 2.78 |
| the eye has it | 3.63 | 3.25 |

The merger, from where the pupil catches it, is the only part that was too long (D84: 2.5 s). It takes 1.4 s, as the two go round once instead of
twice. None of it goes faster.

What the hole has hold of goes with it, wherever it is (`slip` in `gl.rs`), and what still stands does not. At both ends of its way, while it
hardly moves, a window lies below the hole like those that stand there and is bent like them. So there is nothing to see when the one takes over from the other.

## Two matters

**The hole is printed.** It has the grid, the letters and the inks of the eye (`glyphs` and `ink` of `native/real-wall`): 6 by 9 pixels a place,
fifteen letters from `.` to `@` for more and more light, and five inks from ash through flesh to blood that dries. For each letter a texel is
weighed (`gl.rs`): six rays through it, what they bring from the disc, and what of the wall is behind. The hole gets the place where it
hides the wall or outshines it; the bent wall is made of letters too, each as heavy and as red as what is there.

**A window is a window.** It never turns into letters, neither one that falls nor one that stands beside the hole. It is its own picture on a sheet
of 60 by 42 meshes in space: it peels off the desk, winds around its way, is drawn out, goes around the hole, and what is written on it can be read until it tears. It is lit
from the side of the hole and glistens as something wet does, its back is raw flesh, and what is lifted throws a shadow on what lies below. Near the hole
gravity reddens and darkens it. Where it is drawn out too far it tears into threads along its way, whose edges glow. What
stands on the desk is bent pixel by pixel. At both ends of its way the sheet is exactly the window.

What is behind the hole is drawn before its letters, and what is in front of it after them. What falls in rides on the disc, and only the
shadow hides it. On a wall with inverted colours light is still light: the hole is printed on the dark of the letters there.

## The physics

- **Light** (`geodesic.rs`): the paths of light around a Schwarzschild hole, u'' = 3/2 u² − u, integrated once into a table. What is
  behind it is seen along them: the real desktop, bent, with the ring where light has gone all the way round. The shadow has the
  radius 2.598 r_s, as it must.
- **It spins** (`kerr.rs`), at 0.96 of what is possible. So its shadow is no circle: it is flat on the side that comes towards us, with
  the outline that Bardeen found in 1973, and what is seen through the space around it is dragged along. It is seen 83° from its axis: the
  near side of the disc crosses the shadow as a band, and the far side is lifted over and under it.
- **The disc has a body.** Each ray is followed along its bent path through a gas that has a thickness, in up to 60 strides: what is dense hides what is
  behind it, lumps are lit from the middle and dark on their backs. A thin ring at the edge of the shadow is light that has gone all the way round.
  The colour is shifted by g = √(1 − 3/2 r) / (1 − Ωλ), gravity and motion together, so that the side that comes towards us is pale and the
  other one goes out.
- **It is warped, and never still.** Such a hole turns the plane of every orbit that does not lie in its equator, faster the nearer it is (Lense
  and Thirring), and pulls the inner disc into its equator while the outer one goes on leaning (Bardeen and Petterson). So the disc is an S in space,
  which precesses. All of it turns as Kepler has it, the inside faster, and two arms and a heartbeat run through it. When the hole
  moves the outer parts are late.
- **While it gives something back it throws jets** along its axis, wound up by the spin, as holes do that are fed.
- **The hole floats before the desk**, 12 r_s from it, and all is seen from 0.6 screens away. So it pulls a window up as well as over, what comes
  near is large, and what goes behind the hole is small.
- **The window** (`tide.rs`): a skin of 32 by 22 masses on springs, under the gravity of Paczyński and Wiita, which has the last stable orbit
  and the capture of a real hole, in three dimensions. Each knot sticks to its place until more tears at it than it can bear. The near edge is
  pulled the hardest, which is all that a tide is, so it comes off first, and from there the tear runs through the window. What is loose is drawn out, and turns the
  faster the thinner it is, as whoever pulls the arms in: it winds up like a rope. The larger a window, the less of that.
- **Space is a river** (Hamilton and Lisle 2008): near a hole that spins it runs inwards, and round. What comes there is carried along
  in the plane of the disc, before the hole on one side and behind it on the other, and in. Nothing in it is a curve that somebody drew.
- **Whatever the hole pulls pulls the hole.** It leans towards the window that tears at it, its axis is knocked over like that of a top, and it swings back. What it throws
  pushes it back. When it comes to its place it goes a little too far.
- **A sinew ties the two.** It is drawn out of the pupil with the hole, three strands of the same flesh, thinner the longer it is. It holds the hole back,
  snaps, and whips back to both ends. On the way home it reaches for the hole again.
- **Coming out** is the same motion backwards: a white hole is a black one with time reversed. So it can be turned around anywhere, and is laid down
  on the desk from the far edge to the near one. The last part of the way in is the fastest; it is seen slower, as clocks near a hole are from afar.
- **Two of them** (`pair.rs`). Coming home it falls on a parabola around the pupil, which catches it at the nearest point. From there gravitational
  waves carry the energy of the orbit off: the fourth power of the distance falls evenly (Peters 1964) while it goes round as Kepler has it, so
  it goes round once, nearer and faster, in a plane that precesses. Both go around the middle of their masses, so the pupil swings too. The plane of that is seen from the side. When it passes before the pupil it hides it, and when it
  passes behind, its light comes around the pupil as an arc (Einstein). The pupil strips it: what lies outside of its Roche lobe streams
  over in a spiral, and lights the disc of the pupil.
- **They become one.** Near each other both pull the light that passes between them, so their shadows reach out, touch in a neck, and are one shadow
  in one ring of light. That one is larger than either was, out of round, and rings like a struck bell until it is round and still. The waves carry
  momentum to one side, so it gets a kick, and the gaze with it.
- **The waves can be seen.** Space is stretched one way and pressed the other, in two arms that run outwards at one speed. Each place shows
  the orbit as it was when the wave left, so the arms lie closer as the two go faster. They move the letters of the wall and the
  windows by up to a twentieth of the iris and change nothing else.
- **It begins as it ends**, with time reversed: the pupil shakes more and more, draws a neck, tears, and slings the smaller one out in half a turn.
  A real one cannot tear (Hawking 1971); a white hole can.
- **The choice** (`cards.rs`): orbits in depth after Kepler, the inner ones faster. A card behind the hole is far, small, and seen around it, with 0.4 of the
  bending that is due, as nobody could read it otherwise. The orbit waits under the pointer. They come out one after the other, fly a
  little too far, and float; the one that is chosen banks on its way to its place.
- What is not real: that it lets anything out, and that the desk stands. On the panel r_s is some 4 mm, which takes half the mass of the
  Earth.

## The eye

The eye looks to where the hole has to go, and its pupil opens and shakes until it tears. While the smaller hole is near, the pupil bends light and has a
disc; when that is gone it is a pupil again. From there on the eye commands: the pupil is a slit that points at the hole, the gaze moves ahead and
the hole follows, and the blood runs in or out with the windows. When the work is done the gaze takes it home and stays straight ahead, and the pupil
opens round and wakes as a hole. The two merge, it rings, the pupil closes over it, shudders, and blinks. Its way is a curve with one parameter, the angle
that is left, and only the speed on it is computed: a key calls it out again from wherever it is. The hole takes a place where it does not cover the
iris that looks at it.

For the choice it is not let out: the pupil is the hole, the eye stares ahead with its lids wide open, and the windows come out of it and go back in.

With another wall there is no pupil, and the hole opens and closes where it works. With the animations off (Game Mode) there is none, and all keys work.

## Where it is

`native/black-hole` has the motion and the drawing (`include/black_hole.h`); `src/abyss.h` of patch 0061 the windows, the keys and the
node, painted inside the frame like the transitions of windows (wlroots patch 0002); `native/real-wall/src/life.rs` the eye (`feel`, `wink`).
Decisions D76, D78, D81, D83, D84, D86 (rejected) and D88.

    scripts/lilith/test-abyss.sh PREFIX [OUT_DIR]      # on real windows, two outputs
    cargo test --manifest-path native/Cargo.toml -p black-hole -p real-wall
