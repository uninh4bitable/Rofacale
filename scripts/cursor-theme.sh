#!/usr/bin/env bash
# Installs an Xcursor theme you own and completes it, so every program finds each cursor in it.
#   scripts/cursor-theme.sh [--root DIR] [ARCHIVE]
# ARCHIVE: a .tar (any compression) holding one theme directory (cursors/; index.theme is written when absent). It is extracted to
# $XDG_DATA_HOME/icons only when that theme is not installed yet; without it the installed
# Skyrim-by-ru5tyshark-cursors is completed. --root DIR works on DIR instead of $XDG_DATA_HOME/icons (tests).
#
# Toolkits ask for CSS names first ("default", "help", "nwse-resize"). A name missing from the
# theme is looked up in the theme called "default", which inherits Adwaita on Arch: Chromium,
# Electron and GTK under X11 then draw Adwaita's arrow over their windows. wlroots has no such
# fallback for most cursor-shape-v1 names and shows no cursor. Each missing name becomes a link
# to the theme's own equivalent; files of the theme are never changed. The user's "default"
# theme then inherits this one, for programs started without XCURSOR_THEME. Size: 24 (small; the theme has 24, 32, 48 and 64 px), as in
# config/lilith/session.sh.
set -euo pipefail

root="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
test_root=0
if [[ "${1:-}" == --root ]]; then
  root=${2:?--root needs a directory}
  test_root=1
  shift 2
fi
archive=${1:-}
name=Skyrim-by-ru5tyshark-cursors
size=24

if [[ -n "$archive" ]]; then
  # One top directory, no absolute paths or "..". Links point to a name in cursors/, or are
  # absolute paths ending in /cursors/NAME (the author's home): those become relative below.
  entries=$(tar -tf "$archive")
  links=$(tar -tvf "$archive" | awk '$1 ~ /^l/ {print $NF}')
  name=${entries%%/*}
  if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ ]] || grep -qv "^$name/" <<< "$entries" \
      || grep -qE '(^|/)\.\.(/|$)' <<< "$entries" || grep -qvE '^([^/]+|/.*/cursors/[^/]+)$' <<< "$links"; then
    echo "cursor-theme: $archive is not a single Xcursor theme directory" >&2
    exit 1
  fi
  if [[ -e "$root/$name" ]]; then
    echo "cursor-theme: $root/$name exists, keeping it"
  else
    mkdir -p "$root"
    tmp=$(mktemp -d "$root/.$name.XXXXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xf "$archive" -C "$tmp" --no-same-owner --no-same-permissions
    [[ -d "$tmp/$name/cursors" ]] || {
      echo "cursor-theme: $archive has no $name/cursors" >&2
      exit 1
    }
    while IFS= read -r -d '' l; do
      t=$(readlink "$l")
      ln -sfn "${t##*/}" "$l"
    done < <(find "$tmp/$name/cursors" -type l -lname '/*' -print0)
    # Some archives ship cursor.theme with an Inherits naming a theme that does not exist.
    [[ -f "$tmp/$name/index.theme" ]] || printf '[Icon Theme]\nName=%s\n' "$name" > "$tmp/$name/index.theme"
    mv -T "$tmp/$name" "$root/$name"
    echo "cursor-theme: installed $root/$name"
  fi
fi

dir="$root/$name/cursors"
[[ -d "$dir" ]] || { echo "cursor-theme: no theme at $root/$name" >&2; exit 1; }

# missing name: equivalents in order of preference (the theme's own names).
added=()
while read -r want have; do
  [[ -e "$dir/$want" || -L "$dir/$want" ]] && continue
  IFS=, read -ra targets <<< "$have"
  for target in "${targets[@]}"; do
    if [[ -e "$dir/$target" ]]; then
      ln -s "$target" "$dir/$want"
      added+=("$want")
      break
    fi
  done
done <<'EOF'
default left_ptr
arrow left_ptr
top_left_arrow left_ptr
help question_arrow,whats_this
dnd-ask question_arrow,whats_this
cell plus,cross
move fleur,size_all
all-resize size_all,fleur
grab openhand
hand1 openhand
hand pointing_hand,hand2
nesw-resize size_bdiag
nwse-resize size_fdiag
bd_double_arrow size_bdiag
fd_double_arrow size_fdiag
h_double_arrow size_hor
v_double_arrow size_ver
ul_angle top_left_corner
ur_angle top_right_corner
ll_angle bottom_left_corner
lr_angle bottom_right_corner
circle forbidden
EOF
echo "cursor-theme: $name: ${#added[@]} names linked${added[*]:+ (${added[*]})}"

def="$root/default/index.theme"
if [[ ! -e "$def" ]]; then
  mkdir -p "$root/default"
  printf '[Icon Theme]\nInherits=%s\n' "$name" > "$def"
  echo "cursor-theme: $def inherits $name"
elif ! grep -qx "Inherits=$name" "$def"; then
  echo "cursor-theme: $def exists and inherits another theme; left as is"
fi

# GTK 3 on Wayland and the settings portal take the cursor from gsettings, not settings.ini.
if ((!test_root)) && command -v gsettings > /dev/null; then
  gsettings set org.gnome.desktop.interface cursor-theme "$name"
  gsettings set org.gnome.desktop.interface cursor-size "$size"
  echo "cursor-theme: gsettings cursor $name $size"
fi
