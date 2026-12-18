# Design system

Conventions **as implemented** in `config/quickshell/mugen-shell` (paths below are relative to it).
Read this before building or changing UI; match these instead of inventing new values.

## Palette

**Themes** (Settings ▸ Appearance ▸ Theme, Super+Comma). `Colors.themeCatalog` lists them:
**Automatic**, **Crimson Red**, **Rofacale**, and fixed hue themes **Orange, Yellow, Lime, Green,
Teal, Cyan, Blue, Purple, Magenta, Pink, Gray, White**, and the **Paper** collection (**Coffee,
Royal, Soft Earth, Dark Royalty**). The choice is `appearance.theme` in
`~/.config/mugen-shell/settings.json` (`SettingsManager.themeChoice`); every `Colors` instance
(bar, Settings, lock, clock, calendar) reads it from that file, so there is one effective palette,
`Colors.activeTheme`, and every `raster*` token and the app export follow it.

- **Automatic** (`auto`): colours come from the wallpaper through matugen
  (`$XDG_CACHE_HOME/mugen-shell/colors.json`, applied with a cross-fade). After each wallpaper
  change `scripts/wallpaper-palette.py` samples the image (64×64 via ffmpeg); if ≥ 12 % of pixels
  are saturated red (hue 337°–16°, S ≥ 0.27, V ≥ 0.12) *and* red is ≥ 55 % of the chromatic
  pixels it writes `crimson` to `wallp/shell-palette` (`Colors.wallpaperRed`), and Automatic
  then uses **Rofacale**.
- **Crimson Red** (`crimson`): the original red theme. The raster ramp (`rasterTone`) at hue 0.994
  with full chroma: ground `#0b0303`, face `#1e0909`, deep `#591215`, muted `#9b272b`, text
  `#e03b41`, accent `#fb373e`; urgent stays `#ff685c`; popups `#ae160b10` / `#fff5f5`; kitty keeps
  the static colours of `config/kitty/kitty.conf`; the symbiote derives its ramp from the accent.
- **Rofacale** (`rofacale`): the aggressive Black Crimson set, `rofacale*` tokens in `Colors.qml`.
- **Fixed hue themes**: presets of the same ramp Automatic draws from the wallpaper (`rasterTone`):
  each catalog entry gives `hue`, `chroma` and `neutral` (the lightness lift a grey wallpaper
  gets; Blue 0.15, Purple 0.3, Magenta 0.1, Pink 0.12 so their text reaches ~4.8–5.3 : 1). Gray and
  White have no chroma (lift 0.45 / 1). All surfaces, text, borders, accents and the exported
  Lilith/foot/kitty/GTK/cava/Equibop sets follow; urgent stays red-orange, kitty's ANSI hues keep
  their meaning and only its ground, text, cursor and selection take the theme
  (`Colors.kittyColors`).

- **Paper** (`paper-*`, `Colors.paperSets`): four fixed sets after their reference images,
  ink on paper. Coffee `#f6efe6`/`#5b4b3c`, Royal `#ffffff`/`#772a29`, Soft Earth
  `#fdf4f3` with sage `#8caa9d` borders and darker sage text (`#3f6355`), Dark Royalty `#772a29`
  with black accents and borders and pale-rose text (black on maroon is under 2 : 1). Three are
  light (`Colors.lightTheme`): GTK, foot and kitty switch polarity with them without the old Dark
  Mode setting. Unfocused window borders are a lighter ink, not the paper tone, since every
  window in the references wears a dark rule; terminal selections are the accent block with the
  paper as text. The wallpaper is the same ASCII rendering
  as every other theme (same glyphs, levels and picture), but each set's `ink` prints the glyphs
  straight from the paper to the ink, with no faint cell ground: that ground, and the old
  luminance inversion, turned flat areas into tinted blocks on paper. Stills and videos (the mpv
  shader's `paper` parameter) alike.
- **Ink themes** (`Colors.inkTheme`: Crimson Red, Rofacale, Paper) draw every panel in their own
  tones; the others keep the shell's default night touches (calendar sky, blue scan chips).

A named theme ignores the wallpaper: `change-wallpaper.sh` skips matugen and the red detection
(the wallpaper itself still changes and is re-rendered in the theme). Choosing Automatic again
runs `change-wallpaper.sh --refresh-palette` once, which regenerates the current wallpaper's
palette. `Colors.crimsonWallpaper` means "a crimson-family theme is in force" (Crimson Red or
Rofacale); `Colors.rofacale` selects the Rofacale tokens.

| Rofacale token | Value | Use |
|---|---|---|
| `rofacaleGround` / `crimsonBase` | `#060001` / `#0a0001` @0.68 | root background / inset faces |
| `rofacaleFace` / `rofacaleRaised` | `#120102` / `#1a0104` | main / secondary surface |
| `rofacaleDeep` | `#58000f` | selection, inactive rules, chip borders |
| `rofacaleActive` | `#8c001a` | accent (`rasterAccent`, glow, chips) |
| `rofacaleBorder` | `#a8001f` | focused window border, panel rules (`rasterBorderFocus`) |
| `rofacaleHover` | `#c80025` | hover, foot cursor/URLs/selection text (`rasterHighlight`) |
| `rofacaleTermRed` | `#c4003c` | terminal bright red (foot `bright1`, kitty `color9`): bluer than the text |
| `rofacaleUrgent` | `#ff1a38` | urgent / danger |
| `rofacaleText` / `rofacaleSecondary` / `rofacaleMuted` | `#e80c2c` / `#c40c2a` / `#b00a25` | text: 4.4 / 3.3 / 2.9 : 1 on the face |

On every other theme `rasterHighlight` and `rasterBorderFocus` equal the accent. On Rofacale
foot's bright tones are scaled darker (`brightScale` 0.52 in the export) so they do not turn pink,
the symbiote takes `Colors.symbioteTones` (symbiote body `#7a0016`) instead of its derived ramp, and
kitty gets `Colors.kittyColors` through `~/.config/kitty/mugen-theme.conf`, which `kitty.conf`
includes last (`apply-app-theme.py` writes it, empty for the other themes, and sends kitty SIGUSR1).

Crimson is a palette, not a lock: settings still win. The glass opacity scales the crimson face
(`crimsonFaceAlpha`: 0.82 → 0.68, 0 → 0, 1 → 1), light mode gets a neutral-warm light face
(`surfaceBaseLight`) and the light token set. The bar itself never draws an
outline, on any palette: the tray menu grows out of the bar's shape and cannot carry one.
Only the backdrop base gradient and the accent stay crimson. `MugenSurface.matte` now means
"no border by default, no glass fade"; it no longer paints a fixed-colour face.

Otherwise the dark/light token sets in `Colors.qml` apply (`darkSurfaceGlass`, `darkTextPrimary`,
… / `light…`), with `onLightSurface` switching text to dark ink over bright window tints.
`danger` = `dangerOnDark` rgba(0.95,0.55,0.65) / `dangerOnLight`.

Components receive the palette as a `theme` property (an instance of `Colors`) rather than
importing a global; follow that pattern.

Outside the shell kitty's static colours are Crimson Red (`#080608` background, `#d8d0d2` text, cursor/URLs `#b31235`, selection `#8f102c`), overridden per theme as above; cava gradient `#3d0000 → #910000 → #6e0f00`,
fastfetch keys `#3d0000 / #570000 / #6e0f00`.

**Symbiote liquid palette** (power-profile and Night Light selectors, `assets/shaders/symbiote.frag`).
The shader takes eight `tone*` uniforms; `SymbioteSelector.qml` derives them from `baseColor`
(`theme.glowPrimary`) by moving the crimson reference set — core `#45000D`, deep `#800018`, body
`#DC143C`, intense `#EF2345`, highlight `#FF667A`, shadow `#210006`, ink `#050001`, specular tint
`#FFDBE0` — by the hue and saturation offset between `baseColor` and `#DC143C`, keeping each
tone's luma. Crimson reproduces the reference set exactly; any other theme gets the same light
structure in its own hue, and a theme change cross-fades with `glowPrimary`. Do not hard-code
colours in the shader again.

## Surfaces

- The session draws the raster look (`lib/Style.qml`, `raster: true`): square, 1 px-ruled opaque
  faces and no compositor blur (Lilith has none, and the blur settings were removed with Hyprland,
  D34). Glass opacities survive only as the palette's face alphas.
- `components/ui/MugenSurface.qml` is the standard panel face (`theme`, `baseColor`, `showBorder`;
  raster face colour from the palette). `MatteSurface.qml` is the
  opaque variant (`#070608`).

## Shape

`lib/Motion.qml` radii: panel 24, section 20, card 12, small 8. Bar (settings): height 57,
radius 13, margins 10 × 6.

## Typography

`lib/Typography.qml`: UI `M PLUS 2`, code `M PLUS 1 Code`; sizes tiny 10, small 11, normal 13,
large 15, huge 18 (× `scale`); full weight ladder Thin…Black. Terminal: GoogleSansCode Nerd Font
10.5. Bundled: Metropolis Bold (OFL) in `assets/fonts/`.

## Motion

All durations come from `lib/Motion.qml` and scale with the user's speed setting:

| Token | ms | Use |
|---|---|---|
| `micro` | 150 | colour/opacity ticks, hover tint |
| `fast` | 200 | hover scale, chip toggles |
| `standard` | 300 | fades, most state changes |
| `gentle` | 400 | content cross-fades |
| `slow` | 600 | panels growing, big fades |
| `drift` | 850 | full panel slides |
| `sweep` | 1000 | whole-bar reshapes |

Easing: `easeOut` OutCubic (default), `easeMove` InOutCubic (A→B), `easeOrganic` InOutSine
(breathing), `easeArrive` OutExpo, `easeSpring` OutBack (sparingly).

**Game Mode and reduced motion.** `Motion.gameMode` reads `$XDG_RUNTIME_DIR/mugen-game-mode`;
when on, `speed = 0` and `reduced = true`. `ambient` (looping decoration) is off when reduced or
paused. Every new animation must respect `Motion.reduced` (jump to the end state) and stop
ambient loops when `!Motion.ambient`. Game Mode also turns Lilith's animations off
(`scripts/game-mode.sh` → `lilithctl animations off`).

## Organic motion: springs

The newer components animate with **critically damped springs on plain properties**, not
fixed-duration animations, so any interruption continues from the current position and velocity:

- `components/ui/TraySpring.qml` — exact solution of x'' + 2ζωx' + ω²(x − target) = 0; retargeting
  changes only the force. Tuning in `TrayTuning.qml` (time to cover 99 % of a step, e.g. open 705 ms,
  close 505 ms at normal speed).
- The spring clock stops at rest; shaders get no uniform updates once settled (no idle redraws).
- One-shot flourishes are additive and start/end at rest, so hover in/out mid-flight never jumps.

The tray, power-profile and Game Mode components follow this approach; `TraySpring` is the reusable implementation for new organic motion.

## Signature components (local)

| Component | Technique |
|---|---|
| Power profiles (`bar/right/PowerProfileButton.qml`, `content/PowerProfileContent.qml`, `SymbioteSelector.qml`, `assets/shaders/symbiote.frag`) | one glyph morphing point-by-point between bolt / S-circle / leaf (same two closed loops of four cubics); selector is a crimson liquid SDF: a body, swelling masses and four tapered Bézier tendrils merged with smooth-min, lit as a dome with specular highlights, a **wet rim** and outer glow; labels turn to ink where the liquid covers them; `glow` (default 1) softens the halo and rim where a panel holds many other controls |
| Game Mode (`bar/right/GameModeButton.qml`) | controller glyph of two articulated halves; hover springs them apart around an energy core; on: compress, lock, charge runs around the shell; off: charge drains |
| Tray menus (`ui/TrayMenu*.qml`, `TraySplineSpan.qml`) | rail and menu share one filled spline on the bar surface; shoulders open first, lower edge follows, neck narrows on release; text inks in per row (`FEATURES.md`) |
| Tray symbiote (`ui/TraySymbiote.qml`, `assets/shaders/tray-symbiote-haze.frag`) | the power-profile liquid's motion on any axis, drawn like the dim workspace lights (`Workspaces.hasWindowsColor` in `blob.frag`): `glowPrimary` at alpha 0.18–0.40 by field density over the surface's own glass, edge blurred from 7 px inside to 4 px outside the outline, no rim, lighting or glow: menu rows (vertical; covered glyphs turn black) and the hovered tray icon (horizontal); one scalar field with a single outline (no part draws its own edge): a lens pooled toward the pointer at rest; on a move a drop is pulled out ahead while the body stays attached, joined by a neck and filaments rooted inside the body; the body chases the drop (not the slot), a lagging drain spring moves the volume across and a slower settle spring keeps the landed mass pooled wide before it gathers in; all springs slow and critically damped (thick slime, no bounce); icons swell with a width-first spring |
| Night Light (`bar/right/NightLightButton.qml`) | drawn like its neighbours: outlines in the 24-unit space on the family's 1.8 stroke (CurveRenderer), text colour at rest, accent when lit; the body is one loop of five cubics that is a sun's disc, a full moon, every exact shadow bite and the crescent, so the morph is continuous: the disc swells and its edge swallows the rays from the inside (nearest the shadow first, turning as they go), then a shadow disc slides in and bites it through its phases; the two rays the shadow reaches first gather to points and travel on a curve into the bite as stars; lit, a charge with a bright head runs round the outline as on the Game Mode controller and stays partial while the schedule fades; the halo is a gradient fill, not a glow pass; Automatic adds a satellite with a comet trail on a 24-hour orbit (midnight at the bottom) that sweeps in on arrival, laps on hover and shows the night window; the lit colour is `theme.accent` turned at most 24° toward amber, the halo alone takes the night white point; hover holds a pose and plays one flourish per form (a lit wave round the rays, a glint along the crescent and a twinkle), nothing loops |
| Display panel (`content/DisplayContent.qml`, `assets/shaders/display-preview.frag`) | text is one ink, the clock's source token `textPrimary`, at four opacities (primary .94, secondary .74, tertiary .62, disabled .40; never the clock's `textPrimaryBright`, which clamps to #FFFFFF on crimson); one grid of label column, controls and a value column snug to the tracks; the power-profile liquid selector at `glow: 0.35`; sliders with a cool→warm gradient over an ink groove, clipped at the handle; profile cards are hairline-framed tiles of one shared landscape photo (`assets/textures/profile-preview.jpg`, decoded once at card size) put through the engine's own maths at twice each profile's strength so thumbnails read apart, then one glass finish (vignette, top sheen) identical on every card; every uniform eased; Custom carries a small on-dark slider mark; the selection (accent wash, fine ring, the selector's underline under the name) springs between cards and the profile note travels under it; engine status and the recovery actions sit apart in a darker footer well; the panel grows through the bar morph when Custom opens its controls |
| Recorder (`bar/left/ScreenRecordButton.qml`, `common/RecordRig.qml`) | shutter press: dot ducks, springs past rest, ring answers with one ripple |
| Blobs (`common/BlobEffect.qml`, `assets/shaders/blob.frag`) | layered SDF blobs on a shared, visibility-gated clock |
| Glow (`common/GlowText.qml`, `GlowSvgIcon.qml`) | text/icons with optional glow (`glowColor`, `glowRadius`, `glowSpread`) |

## Interaction patterns

- Icon buttons: `components/common/IconButton.qml` (`iconSource` or `iconText`, optional `rig`
  for animated icons, hover/pressed opacity, `clicked`/`rightClicked`).
- Destructive actions on user work ask twice (recording gallery trash).
- Panels open from the bar; galleries (screenshots, recordings) share `content/gallery/MediaGallery.qml`.
- Tray: hover to reveal, right-click pins, arrows/Enter/Escape for keyboard use.

## Rules for new UI

1. Colours from `theme`/`Colors` tokens; no literal hex except component-local shader palettes.
2. Durations/easing from `Motion`; springs for anything the pointer can interrupt.
3. Respect `Motion.reduced`, `Motion.ambient`, Game Mode.
4. Faces via `MugenSurface`; radii from `Motion.radius*`.
5. Shaders: animate via uniforms driven from QML; compile with `make shaders`.
   A running shell keeps the shader it first loaded from a URL: a hot reload picks up new QML but
   not a rebuilt `.qsb` at the same path. Restart the shell, or rename the shader when it changes.
