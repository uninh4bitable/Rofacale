# Third-party notices

## Mugen Shell — MIT
`config/quickshell/mugen-shell/` is derived from https://github.com/tmy7533018/mugen-shell
(commit pinned in `upstream.env`), including its icons, branding images and shaders, with local
modifications (`docs/UPSTREAM.md`). `home/.zshrc` sources the upstream zsh snippet at runtime
(not copied).
Built packages (`mugen-shell`, `mugen-ai`, `mugen-audio`) come from upstream source.

```
MIT License

Copyright (c) 2026 tmy7533018

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is furnished
to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Metropolis font — SIL Open Font License 1.1
`config/quickshell/mugen-shell/assets/fonts/metropolis/Metropolis-Bold.otf`; the license text is
next to it (`SIL Open Font License.txt`).

## CAVA "Orion" shaders — MIT
`config/cava/shaders/orion_*.frag`, © 2026 rezky_nightky (SPDX header kept in each file).

## Colour profile preview photo — public domain
`config/quickshell/mugen-shell/assets/textures/profile-preview.jpg` is cropped, graded and resized from
"Sunset at Fort Ord National Monument" by the Bureau of Land Management California (Flickr
52978516212), a work of the U.S. federal government in the public domain:
https://commons.wikimedia.org/wiki/File:Sunset_at_Fort_Ord_National_Monument_(52978516212).jpg

## Lilith compositor — GPL-3.0-or-later
`compositor/lilith/` holds patches against, and configuration headers derived from, Lilith
(https://github.com/ohto121/lilith, commit pinned in `upstream.env`), © 2026 wh1tepearl, umix11.
Lilith derives from dwl, dwm, sway and tinywl, whose notices ship as `LICENSE.dwl`, `LICENSE.dwm`,
`LICENSE.sway` and `LICENSE.tinywl` in its source tree. The patches and headers are distributed
under the same GPL-3.0-or-later. `scripts/lilith/build.sh` builds the compositor from the pinned
upstream source; no Lilith binary is committed.

## Lilith rice by ceapeapea — no license stated
https://github.com/ceapeapea/lilith-dotfiles (commit pinned in `upstream.env`) carries no license
file, so no file of its own is copied. The configuration headers under `compositor/lilith/config/`
are Lilith's (GPL, above; `config_animation.h` is unchanged upstream), with values chosen to match
the rice's look: its colour roles, borders and spawn-region style, and Gallant Raster Term at 13 pt
in foot. Credit to ceapeapea for the look this session follows.

## wlroots 0.19 — MIT; fcft, foot — MIT
Built from pinned upstream tags into `~/.local/opt/lilith` by `scripts/lilith/build.sh`;
not redistributed here, apart from the small wlroots patches in `compositor/wlroots/patches`. wlroots © 2017–2023 Drew DeVault, Jari Vetoniemi and contributors;
fcft and foot © 2019 Daniel Eklöf.

## Gallant Raster Term — BSD-2-Clause
Installed by `scripts/lilith/build.sh fonts` from https://github.com/NanoBillion/gallant (commit
pinned in `upstream.env`) together with its `LICENSE`, © 2025 Jens Schweikhardt; derived from the
Sun Gallant console font distributed with FreeBSD. Not redistributed here.
`scripts/greeter/greeter.sh install` copies the installed font and its `LICENSE` into the SDDM
theme on the same machine (`/usr/share/sddm/themes/lilith-mugen/fonts/`).

## wlr-gamma-control-unstable-v1 protocol — MIT-style (X11)
`native/mugen-display/protocols/wlr-gamma-control-unstable-v1.xml`, © 2015 Giulio Camuffo,
© 2018 Simon Ser; the permission notice is kept inside the file.

## Wayland protocol definitions for the test clients — MIT-style (X11)
`tests/lilith/clients/*/protocols/*.xml`: xdg-shell, presentation-time, pointer-constraints,
relative-pointer and tearing-control from wayland-protocols, virtual-keyboard-unstable-v1, and
wlr-virtual-pointer-unstable-v1 (© 2019 Josef Gajdusek). Each file keeps its copyright and
permission notice.

## Not included (user-supplied)
- Wallpapers: no redistribution license; put your own in `~/.local/share/mugen-shell/wallpapers/`.
- `Skyrim-by-ru5tyshark-cursors` cursor theme (by ru5tyshark; replaced hand-of-evil): license unknown; `user-overrides.lua` and the Lilith session only use
  it if you installed it (`scripts/cursor-theme.sh` installs it from your own archive).
  `scripts/greeter/greeter.sh install` copies your installed copy (its `cursors/` and index files)
  to `/usr/share/icons/` for the login screen.
- Fonts other than Metropolis (M PLUS 2, JetBrains Mono Nerd, GoogleSansCode Nerd, Noto Emoji)
  are installed from Arch/AUR packages under their own licenses.
