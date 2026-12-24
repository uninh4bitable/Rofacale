#!/usr/bin/env bash
# Builds what config/discord installs: the flesh as a font, the letters of the terminal at the size of Discord, and the theme of Discord with names for its inks.
# Run it after a change of rules.css or tokens.txt here, or of guts.glsl or flesh.glsl of the terminal (then
# guts_font.py has to follow guts.glsl by hand). The inks themselves come from apply-app-theme.py: write_discord.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$here/../.." && pwd)
out=${1:-$repo/config/discord}
python3 "$here/guts_font.py" "$repo/config/ghostty/flesh.glsl" "$out/BirthdayGuts.ttf" >"$here/guts.txt"
python3 "$here/words_font.py" "${GALLANT:-$HOME/.local/share/fonts/gallant/GallantRasterTerm.ttf}" "$out/BirthdayWords.ttf"
python3 "$here/discord_theme.py" "$here/tokens.txt" "$here/guts.txt" "$here/rules.css" >"$out/birthday.theme.css.in"
