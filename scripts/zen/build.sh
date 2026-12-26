#!/usr/bin/env bash
# Builds what config/zen installs: the flesh as pictures, and the rules that move them. Run it after a change of rules.css
# or page.css here, or of guts.glsl or flesh.glsl of the terminal (then ../discord/guts_font.py has to follow guts.glsl
# by hand). The inks come from apply-app-theme.py: write_zen; the ones here are those of flesh.glsl, rofacale.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$here/../.." && pwd)
out=${1:-$repo/config/zen}
mkdir -p "$out/birthday"
python3 "$here/flesh.py" "$repo/config/ghostty/flesh.glsl" "$out/birthday"
python3 "$here/build.py" "$here/rules.css" >"$out/birthday/zen.css"
cp "$here/page.css" "$out/birthday/page.css"
python3 "$here/inks.py" "$repo/config/ghostty/flesh.glsl" >"$out/birthday/inks.css"
