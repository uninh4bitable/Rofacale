# Design system

Conventions **as implemented** in `native/birthday-shell/src` (paths below are relative to it).
Read this before building or changing anything that shows; match these instead of inventing values.

The shell is code, and what grows around code left to rot. A panel is lines of a program on black,
the bar one line of it, cut into what crawls there. It is flesh: guts that fold over each other, cysts, sinew, drips. Both are characters and
nothing else. There are no icons, no pictures and no shapes, and the marks of the tray are spelled in letters
too; the one exception is the cover of a song, which is the real picture. Nothing in the shell is an eye: that is the wallpaper's.

## Print

| Rule | Value |
|---|---|
| Cell | 6 × 9 px and six bytes: a character, its ink, its light, its size, and the tissue behind it with its ink (`grid.rs`) |
| Text | twice the size, two by two cells, on bare ground in a panel, cut into the flesh in the bar (`body::cut`): the tissue goes on between and behind the letters, which have the colour of the theme, a wet upper edge and 1 px of shadow |
| Letters | `letters.rs`, printable ASCII only, written by `scripts/dev/code-font.py` |
| Inks | `PALE`, `ROSE`, `PINK`, `BLOOD`, `DUSK`, `URGENT`, `FAINT` on `GROUND`, made from the theme |
| Flesh | four kinds of tissue in twelve shades each; the darker the shade, the lighter its letters (`LETTERS`) |

## Words

Everything is written as source: `volume = 40;`, `return again()`, `// 6500K`, `exec("fire")`.

- What can be pressed is a word (`ui.rs`). It is brighter under the pointer or the arrow keys. No boxes.
- What is chosen is pale, what could be is pink, what only informs is dusk and stands in a comment.
- A quantity is a tube of flesh between brackets (`Ui::gauge`): press, drag or turn the wheel.
- What cannot be done is an error with the name C gives it: `ENOENT: birthday-display`.
- What destroys work is asked twice, in place. What ends the session is held for 700 ms.
- Nothing in the bar is white but what is new: names and values have the colour of the theme (`body::cut`).
- The bar is one line: `[x y]`, `0x43 12%` (C), `0x52 15%` (R), the time. Caffeine is its one mark: a `.` that is a `:` while it is on.

## Flesh

There is one body (`body.rs`, D61), and it is all there is: a ring of 64 points on springs, and fourteen
guts, ten cysts and a few feelers that live along it. They are the same ones from the start of the shell
to its end. The bar is what they are when the ring lies tight around its words, and it never stops moving.

- **It turns into a panel**, whole. In 0.1 s the guts have swallowed the words of the bar; the ring goes
  where the new words need it, and they part. Nothing of the bar is left meanwhile, and nothing lies over it.
- **It closes** the same way: it swallows the panel, pulls itself together, and the line comes up again.
- **Four manners** (`Mode::manner`). *Unfold*, for what is large: five lobes heave up. *Climb*, for lists:
  from one end to the other. *Boil*, for popups and menus: a blister that bursts. *Clench*, for what is
  small: a cramp.
- **Each panel is as large as its words** (`panel::size`), and so is the flesh around it (`Shape::girth`).
  A player of music takes 92 characters by 10, not a page. Do not give two panels a size because it is at hand.
- The outline is lumpy and never a tween: it overshoots, breathes in waves, and leans towards the pointer.
- What is torn is ragged. A hole with a smooth edge looks like an eye.
- A frame lays the guts anew as round tubes with a depth, and only what is seen is lit. A glint is as broad
  as the gut is thin (`shine`), or it would jump from letter to letter.
- **On a light ground it is ink**: thick in the folds, white where it is wet (`letter`), and pictures keep
  their light (`Ui::picture`). The other way round it is a negative.

**It hides like a slug** (`bar.autoHide`, `swarm.rs`, D66): waves run through it, it is drawn out to both sides, thin
between its heaps, and goes over the edge of the screen, 1.45 s. It has no legs and does not fall to pieces: all that
moves is the one outline, so nothing is ever put in its place. When the pointer touches the edge (`EDGE`, 6 px) it wells up
and gathers itself, 1.15 s. For a panel it comes up in the middle, no more of it than the bar is, and the panel grows out
of that: seen after 0.05 s, read after 0.55 s. Hidden, nothing is drawn.

**It bears the windows and eats them** (`Body::labour`, D72): the guts that do it are drawn by the compositor and come out from under the
bar, and what the bar adds is what that does to a body. It cramps (`BIRTH`, `FEAST`): the middle is torn up, the ends are drawn in, a shudder
goes through the skin, and the last gulp is the largest. If it was hidden it wells up for that, and sinks as soon as it is over.
What they have got hold of drags it to that side.

**It feels the machine it lives on** (D77). A program that was started and has no window yet is carried (`Body::expect`): a belly grows in the
middle and is kicked from within, until it is born or `TERM` is over. Its heart beats 48 times a minute on an idle machine and 150 times on
one at its limit, and it crawls faster (`Body::senses`, from the counters that the bar shows anyway). Full memory bloats it. It takes seconds to
come to feel that. The words stay readable throughout, and none of it draws a frame that would not have been drawn.

**Every theme is another state of the same meat** (`theme::palette`, D67): raw in a red one, starved of air in blue, cyan and
purple, rotten in green, fat and bile in yellow and orange, bled dry in white and grey. The muscle has the colour of the theme and is most of
what is seen; fat stays pale, what is rotten olive, the folds raw red, and there is blood in the veins (livid where the
meat itself is red). A theme must be known at a glance, and never be only a coloured thing.

**It is a part of the wall** (`theme::ink`, D68). While Real Wall is on, the shell prints with the inks of that (`real_wall::ink::Ink`, the
same code): on black, also under a paper theme; with inverted colours on the light of the theme, in black, the flesh in shades of
that ground with only a trace of its own colours, and what is wet in the light ink of the eye. A paper theme is paper only without the
wall. Never give the shell a ground that the wall does not have.

`Flesh::world` is the ruined scene of the lock. That one is laid once and only lit.

## Motion

| Token (`main.rs`, `lock.rs`, `body.rs`) | Value | Use |
|---|---|---|
| `RUSH` | every frame of a 60 Hz monitor, every second one from 100 Hz up | while the body changes its shape |
| `NEAR` | 42 ms, 24 a second | the pointer moves over it, and until 1.5 s after it changed its shape |
| `PACE` | 66 ms, 15 a second: the step of the eye | always else, bar or panel |
| `GULP` | 0.10 s, 0.15 s from a panel | until nothing of the old words is left |
| `Manner::parts` | 0.15 to 0.50 s | when it begins to part, and when all of the new ones can be read |
| `BREATH` | 280 ms | a step of the lock after 20 s without a key |

It stands still when nobody can see it: under a fullscreen window, hidden, locked, or with the
monitor off. **Game Mode and reduced motion** (`App::motion`): panels are there or not there, flesh is still, and
at rest nothing runs at all.
The user's speed (`animations.speed`: `slow` 1.8, `normal` 1, `fast` 0.5; `instant` counts as reduced) scales all of
it through `App::tempo`, the lock, the login, and the windows and camera of Lilith (`lilithctl animations SCALE`).

## Palette

**Themes** (Settings ▸ Appearance ▸ Theme, Super+Comma). `THEMES` in `theme.rs` lists them:
**Automatic**, **Crimson Red**, **Rofacale**, and fixed hue themes **Orange, Yellow, Lime, Green,
Teal, Cyan, Blue, Purple, Magenta, Pink, Gray, White**, and the **Paper** collection (**Coffee,
Royal, Soft Earth, Dark Royalty**). The choice is `appearance.theme` in
`~/.config/birthday/settings.json`; the shell, the lock
and the export to the other programs all make their colours from it with `theme::roles`.

- **Automatic** (`auto`): colours come from the wallpaper through matugen
  (`$XDG_CACHE_HOME/birthday/colors.json`, applied with a cross-fade). After each wallpaper
  change `scripts/wallpaper-palette.py` samples the image (64×64 via ffmpeg); if ≥ 12 % of pixels
  are saturated red (hue 337°–16°, S ≥ 0.27, V ≥ 0.12) *and* red is ≥ 55 % of the chromatic
  pixels it writes `crimson` to `wallp/shell-palette`, and Automatic
  then uses **Rofacale**.
- **Crimson Red** (`crimson`): the original red theme. The raster ramp (`Roles::tone`) at hue 0.994
  with full chroma: ground `#0b0303`, face `#1e0909`, deep `#591215`, muted `#9b272b`, text
  `#e03b41`, accent `#fb373e`; urgent stays `#ff685c`; kitty keeps
  the static colours of `config/kitty/kitty.conf`.
- **Rofacale** (`rofacale`): the aggressive Black Crimson set.
- **Fixed hue themes**: presets of the same ramp Automatic draws from the wallpaper (`Roles::tone`):
  each catalog entry gives `hue`, `chroma` and `neutral` (the lightness lift a grey wallpaper
  gets; Blue 0.15, Purple 0.3, Magenta 0.1, Pink 0.12 so their text reaches ~4.8–5.3 : 1). Gray and
  White have no chroma (lift 0.45 / 1). All surfaces, text, borders, accents and the exported
  Lilith/foot/kitty/GTK/cava sets follow; urgent stays red-orange, kitty's ANSI hues keep
  their meaning and only its ground, text, cursor and selection take the theme.

- **Paper** (`paper-*`): four fixed sets after their reference images,
  ink on paper. Coffee `#f6efe6`/`#5b4b3c`, Royal `#ffffff`/`#772a29`, Soft Earth
  `#fdf4f3` with sage `#8caa9d` borders and darker sage text (`#3f6355`), Dark Royalty `#772a29`
  with black accents and borders and pale-rose text (black on maroon is under 2 : 1). Three are
  light: GTK, foot and kitty switch polarity with them without the old Dark
  Mode setting. Unfocused window borders are a lighter ink, not the paper tone, since every
  window in the references wears a dark rule; terminal selections are the accent block with the
  paper as text. The wallpaper is the same ASCII rendering
  as every other theme (same glyphs, levels and picture), but each set's `ink` prints the glyphs
  straight from the paper to the ink, with no faint cell ground: that ground, and the old
  luminance inversion, turned flat areas into tinted blocks on paper. Stills and videos (the mpv
  shader's `paper` parameter) alike.
A named theme ignores the colours of the wallpaper (the wallpaper itself still changes and is re-rendered in the theme).
Choosing Automatic again runs `birthday-shell wall` once, which works out the current wallpaper's palette.

| Rofacale token | Value | Use |
|---|---|---|
| ground | `#060001` | root background |
| face / raised | `#120102` / `#1a0104` | main / secondary surface |
| deep | `#58000f` | selection, inactive rules, chip borders |
| active | `#8c001a` | accent |
| border | `#a8001f` | focused window border, panel rules |
| hover | `#c80025` | hover, foot cursor/URLs/selection text |
| term red | `#c4003c` | terminal bright red (foot `bright1`, kitty `color9`): bluer than the text |
| urgent | `#ff1a38` | urgent / danger |
| text / secondary / muted | `#e80c2c` / `#c40c2a` / `#b00a25` | text: 4.4 / 3.3 / 2.9 : 1 on the face |

On every other theme the highlight and the focused border equal the accent. On Rofacale
foot's bright tones are scaled darker (`brightScale` 0.52 in the export) so they do not turn pink, and
kitty gets its colours through `~/.config/kitty/birthday-theme.conf`, which `kitty.conf`
includes last (`apply-app-theme.py` writes it, empty for the other themes, and sends kitty SIGUSR1).

Outside the shell kitty's static colours are Crimson Red (`#080608` background, `#d8d0d2` text, cursor/URLs `#b31235`, selection `#8f102c`), overridden per theme as above; cava gradient `#3d0000 → #910000 → #6e0f00`,
fastfetch keys `#3d0000 / #570000 / #6e0f00`.

## Rules for new UI

1. Characters, in the inks above. No picture, no shape, no colour written in the code.
2. The fewest words that say it. What nobody needs to read is not written.
3. Draw only on a change. Anything that moves asks `App::motion` first, and stops when it is not seen.
4. Nothing waits: a helper is run by `Host` and its answer is dealt with when it comes.
5. What a frame costs is the cells that differ. The lock's whole screen is 0.65 ms on the test laptop:
   `cd native && WORLD=/tmp/world.ppm cargo test --release -p birthday-shell world -- --nocapture` draws it and says.
