# Third-party notices

## Mugen Shell — MIT
`config/quickshell/mugen-shell/` is derived from https://github.com/tmy7533018/mugen-shell
(commit pinned in `upstream.env`), including its icons, branding images and shaders, with local
modifications (`docs/UPSTREAM.md`). `home/.zshrc` sources the upstream zsh snippet at runtime
(not copied). Built packages (`mugen-shell`, `mugen-ai`, `mugen-audio`) come from upstream source.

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

## Not included (user-supplied)
- Wallpapers: no redistribution license; put your own in `~/.local/share/mugen-shell/wallpapers/`.
- `hand-of-evil` cursor theme: license unknown; `user-overrides.lua` only uses it if you installed it.
- Fonts other than Metropolis (M PLUS 2, JetBrains Mono Nerd, GoogleSansCode Nerd, Noto Emoji)
  are installed from Arch/AUR packages under their own licenses.
