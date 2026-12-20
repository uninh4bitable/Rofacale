#!/usr/bin/env bash
# Static validation of the repo. Read-only for the installed system.
# Usage: scripts/validate.sh [--fast]
#   --fast  skip qmllint, shader recompilation and the native build
set -uo pipefail
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$REPO/lib/dotfiles.sh"
FAST=0; [[ "${1:-}" == --fast ]] && FAST=1
cd "$REPO" || exit 1

FAILS=0 WARNS=0
pass() { printf '%sPASS%s %-14s %s\n' "$DF_C_G" "$DF_C_0" "$1" "$2"; }
warn() { printf '%sWARN%s %-14s %s\n' "$DF_C_Y" "$DF_C_0" "$1" "$2"; WARNS=$((WARNS + 1)); }
fail() { printf '%sFAIL%s %-14s %s\n' "$DF_C_R" "$DF_C_0" "$1" "$2"; FAILS=$((FAILS + 1)); }
skip() { printf '%sSKIP%s %-14s %s\n' "$DF_C_D" "$DF_C_0" "$1" "$2"; }
TMP=$(mktemp -d); trap 'rm -rf -- "$TMP"' EXIT

# Files that would be published: tracked + untracked-but-not-ignored.
if git rev-parse --git-dir > /dev/null 2>&1; then
  # git ls-files also lists tracked files removed from this working tree.
  # Keep broken links visible to validation while skipping absent sources.
  FILES=()
  while IFS= read -r -d '' f; do
    [[ -e "$f" || -L "$f" ]] && FILES+=("$f")
  done < <(git ls-files -z -co --exclude-standard)
else
  mapfile -d '' FILES < <(find . -type f -not -path './.git/*' -not -path './local/*' -not -path './graphify-out/*' -printf '%P\0')
fi
of_ext() { local e; for f in "${FILES[@]}"; do for e in "$@"; do [[ "$f" == *"$e" ]] && { printf '%s\0' "$f"; break; }; done; done; }

# ---- shell syntax
mapfile -d '' SH < <({ of_ext .sh; printf '%s\0' deploy.sh sync.sh rollback.sh install.sh uninstall.sh doctor.sh; } | sort -zu)
bad=0; for f in "${SH[@]}"; do [[ -f "$f" ]] || continue; bash -n "$f" 2> "$TMP/e" || { bad=$((bad + 1)); sed "s|^|  |" "$TMP/e"; }; done
((bad)) && fail bash "$bad file(s) with syntax errors" || pass bash "${#SH[@]} scripts parse"
if command -v shellcheck > /dev/null; then
  # Files without a shebang are sourced bash fragments: check them as bash.
  SC_SHEBANG=() SC_SOURCED=()
  for f in "${SH[@]}"; do if [[ $(head -c2 "$f") == '#!' ]]; then SC_SHEBANG+=("$f"); else SC_SOURCED+=("$f"); fi; done
  { : > "$TMP/sc"; rc=0
    ((${#SC_SHEBANG[@]})) && { shellcheck -S error "${SC_SHEBANG[@]}" >> "$TMP/sc" 2>&1 || rc=1; }
    ((${#SC_SOURCED[@]})) && { shellcheck -S error -s bash "${SC_SOURCED[@]}" >> "$TMP/sc" 2>&1 || rc=1; }
    ((rc == 0)); } && pass shellcheck "no errors" || { fail shellcheck "errors (see below)"; head -40 "$TMP/sc"; }
else skip shellcheck "not installed (pacman -S shellcheck)"; fi

# ---- lua
mapfile -d '' LUA < <(of_ext .lua)
[[ -d local ]] && mapfile -d '' -O "${#LUA[@]}" LUA < <(find local -name '*.lua' -print0)
if command -v luac > /dev/null; then
  bad=0; for f in "${LUA[@]}"; do luac -p "$f" 2> "$TMP/e" || { bad=$((bad + 1)); sed "s|^|  |" "$TMP/e"; }; done
  ((bad)) && fail lua "$bad file(s)" || pass lua "${#LUA[@]} files parse (luac)"
else skip lua "luac missing"; fi

# ---- json / toml / python
bad=0; n=0
while IFS= read -r -d '' f; do n=$((n + 1)); python3 -I -c 'import json,re,sys
t=open(sys.argv[1]).read()
if sys.argv[1].endswith(".jsonc"): t=re.sub(r"^\s*//.*$","",t,flags=re.M)
json.loads(t)' "$f" 2> "$TMP/e" || { bad=$((bad + 1)); echo "  $f: $(tail -1 "$TMP/e")"; }; done < <(of_ext .json .jsonc)
((bad)) && fail json "$bad invalid" || pass json "$n files"
bad=0; n=0
while IFS= read -r -d '' f; do n=$((n + 1)); python3 -I -c 'import tomllib,sys; tomllib.load(open(sys.argv[1],"rb"))' "$f" 2> "$TMP/e" || { bad=$((bad + 1)); echo "  $f: $(tail -1 "$TMP/e")"; }; done < <(of_ext .toml)
((bad)) && fail toml "$bad invalid" || pass toml "$n files"
bad=0; n=0
while IFS= read -r -d '' f; do n=$((n + 1)); python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$f" 2> "$TMP/e" || { bad=$((bad + 1)); echo "  $f: $(tail -1 "$TMP/e")"; }; done < <(of_ext .py)
((bad)) && fail python "$bad invalid" || pass python "$n files parse"

# ---- manifest + coverage
if out=$( (df_manifest_load) 2>&1); then pass manifest "$(grep -cvE '^(#|$)' manifest.tsv) entries valid"; else fail manifest "$out"; fi
uncovered=0
for f in "${FILES[@]}"; do
  [[ "$f" == config/* || "$f" == home/* ]] || continue
  awk -F'\t' -v f="$f" '!/^#/ && NF>=5 && (f==$2 || index(f, $2"/")==1) {found=1} END{exit !found}' manifest.tsv || { echo "  not in manifest: $f"; uncovered=$((uncovered + 1)); }
done
((uncovered)) && fail coverage "$uncovered file(s) under config/ or home/ not deployable" || pass coverage "every config file is mapped"

# ---- permissions, symlinks
bad=0
for f in deploy.sh sync.sh rollback.sh install.sh uninstall.sh doctor.sh scripts/*.sh scripts/*/*.sh scripts/dev/*.py tests/*.sh; do
  [[ -f "$f" ]] || continue; [[ -x "$f" ]] || { echo "  not executable: $f"; bad=$((bad + 1)); }
done
for f in "${FILES[@]}"; do [[ "$f" == config/quickshell/* ]] && continue  # vendored: upstream modes kept as-is
  [[ -x "$f" && -f "$f" ]] && [[ $(head -c2 "$f") != '#!' ]] && [[ "$f" != *.qsb ]] && { echo "  executable without shebang: $f"; bad=$((bad + 1)); }; done
((bad)) && warn perms "$bad issue(s)" || pass perms "entry points executable, no stray +x"
# One allowed shape: .claude/skills/<n> -> ../../.agents/skills/<n> (one skill source for Claude and Codex).
links=$(find . -path ./.git -prune -o -path ./local -prune -o -type l -print | while IFS= read -r l; do
  n=${l#./.claude/skills/}
  [[ "$l" == ./.claude/skills/* && "$n" != */* && "$(readlink "$l")" == "../../.agents/skills/$n" && -f "$l/SKILL.md" ]] || echo "$l"
done | head -5)
[[ -z "$links" ]] && pass symlinks "only skill links into .agents/skills" || fail symlinks "unexpected: $links"

# ---- privacy
flag=0
for f in "${FILES[@]}"; do
  df_private_name "$f" && { echo "  private file name: $f"; flag=$((flag + 1)); }
done
df_privacy_scan "${FILES[@]}" > "$TMP/priv" || true
# The scanner's own pattern table is expected to match itself.
grep -vE '^(lib/dotfiles\.sh|tests/)' "$TMP/priv" | sed 's/^/  /' > "$TMP/priv2"
flag=$((flag + $(wc -l < "$TMP/priv2")))
((flag)) && { fail privacy "$flag hit(s) (values not shown)"; cat "$TMP/priv2"; } || pass privacy "no secrets, keys, MACs or home paths in ${#FILES[@]} files"
if command -v gitleaks > /dev/null; then
  # Working tree (generated/private dirs allowlisted in .gitleaks.toml) and, if any, git history.
  { gitleaks dir --no-banner --redact -c .gitleaks.toml . > "$TMP/gl" 2>&1 &&
    { ! git rev-parse -q --verify HEAD > /dev/null 2>&1 || gitleaks git --no-banner --redact -c .gitleaks.toml . >> "$TMP/gl" 2>&1; }; } \
    && pass gitleaks "clean (tree + history)" || { fail gitleaks "findings (redacted)"; tail -20 "$TMP/gl"; }
else skip gitleaks "not installed; built-in scanner used"; fi

# ---- QML references
SHELL_DIR=config/quickshell/mugen-shell
bad=0
while IFS= read -r ref; do
  [[ -e "$SHELL_DIR/scripts/$ref" ]] || { echo "  missing script: scripts/$ref"; bad=$((bad + 1)); }
done < <(grep -rhoE 'scripts/[A-Za-z0-9_.-]+\.(sh|py|css)' --include='*.qml' "$SHELL_DIR" | sed 's|scripts/||' | sort -u)
while IFS= read -r ref; do
  [[ -n "$(find "$SHELL_DIR" -name "$ref" -print -quit)" ]] || { echo "  missing shader: $ref"; bad=$((bad + 1)); }
done < <(grep -rhoE '[A-Za-z0-9_-]+\.frag\.qsb' --include='*.qml' "$SHELL_DIR" | sort -u)
while IFS= read -r ref; do
  [[ -e "$SHELL_DIR/$ref" ]] || { echo "  missing asset: $ref"; bad=$((bad + 1)); }
done < <(grep -rhoE '"[^"$]*assets/[A-Za-z0-9_./-]+\.(svg|png|otf|ttf|wav|ogg)"' --include='*.qml' "$SHELL_DIR" | tr -d '"' | sed -E 's|^.*(assets/)|\1|' | sort -u)
while IFS= read -r line; do
  f=${line%%:*}; dir=${line#*:}
  [[ -d "$(dirname "$f")/$dir" ]] || { echo "  unresolved import \"$dir\" in ${f#"$SHELL_DIR"/}"; bad=$((bad + 1)); }
done < <(grep -rHoE '^\s*import\s+"[^"]+"' --include='*.qml' "$SHELL_DIR" | sed -E 's/:\s*import\s+"/:/; s/"$//')
((bad)) && fail qml-refs "$bad broken reference(s)" || pass qml-refs "imports, scripts, shaders, literal assets resolve"

# The SDDM login theme: its shader and import paths are relative to the file that names them.
GREETER_DIR=greeter/lilith-mugen
bad=0
while IFS= read -r line; do
  f=${line%%:*}; ref=${line#*:}
  [[ -e "$(dirname "$f")/$ref" ]] || { echo "  missing in ${f#"$GREETER_DIR"/}: $ref"; bad=$((bad + 1)); }
done < <(grep -rHoE '"[^"$]*\.frag\.qsb"' --include='*.qml' "$GREETER_DIR" | tr -d '"'
  grep -rHoE '^\s*import\s+"[^"]+"' --include='*.qml' "$GREETER_DIR" | sed -E 's/:\s*import\s+"/:/; s/"$//')
((bad)) && fail greeter-refs "$bad broken reference(s)" || pass greeter-refs "login theme shaders and imports resolve"

if [[ -f docs/generated/qml-graph.json ]]; then
  stale=$(find "$SHELL_DIR" -name '*.qml' -newer docs/generated/qml-graph.json | wc -l)
  ((stale)) && warn qml-index "$stale QML file(s) newer than the index (make qml-index)" || pass qml-index "up to date"
else warn qml-index "missing (make qml-index)"; fi

if ((!FAST)); then
  QMLLINT=/usr/lib/qt6/bin/qmllint
  if [[ -x "$QMLLINT" ]]; then
    (cd "$SHELL_DIR" && find . -name '*.qml' -print0 | xargs -0 "$QMLLINT" -I . --json "$TMP/ql.json" > /dev/null 2>&1)
    if [[ -s "$TMP/ql.json" ]]; then
      crit=$(jq '[.files[].warnings[] | select(.type=="critical" or .id=="syntax")] | length' "$TMP/ql.json")
      nw=$(jq '[.files[].warnings[] | select(.type=="warning")] | length' "$TMP/ql.json")
      nf=$(jq '.files | length' "$TMP/ql.json")
      if ((crit)); then fail qmllint "$crit critical/syntax error(s)"; jq -r '.files[] | .filename as $f | .warnings[] | select(.type=="critical" or .id=="syntax") | "  \($f):\(.line) \(.message)"' "$TMP/ql.json" | head -20
      else pass qmllint "$nf files, 0 critical ($nw style/type warnings; Quickshell qmltypes are incomplete)"; fi
    else warn qmllint "produced no report"; fi
    (cd "$GREETER_DIR" && find . -name '*.qml' -print0 | xargs -0 "$QMLLINT" -I . --json "$TMP/qlg.json" > /dev/null 2>&1)
    if [[ -s "$TMP/qlg.json" ]]; then
      crit=$(jq '[.files[].warnings[] | select(.type=="critical" or .id=="syntax")] | length' "$TMP/qlg.json")
      nw=$(jq '[.files[].warnings[] | select(.type=="warning")] | length' "$TMP/qlg.json")
      nf=$(jq '.files | length' "$TMP/qlg.json")
      if ((crit)); then fail qmllint-greeter "$crit critical/syntax error(s)"; jq -r '.files[] | .filename as $f | .warnings[] | select(.type=="critical" or .id=="syntax") | "  \($f):\(.line) \(.message)"' "$TMP/qlg.json" | head -20
      else pass qmllint-greeter "$nf files, 0 critical ($nw warnings)"; fi
    else warn qmllint-greeter "produced no report"; fi
  else skip qmllint "qt6-declarative qmllint not found"; fi

  QSB=/usr/lib/qt6/bin/qsb
  if [[ -x "$QSB" ]]; then
    bad=0; n=0
    while IFS= read -r -d '' f; do
      n=$((n + 1))
      "$QSB" --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$TMP/s.qsb" "$f" > "$TMP/e" 2>&1 || { echo "  compile error: $f"; bad=$((bad + 1)); continue; }
      fix='make shaders'; [[ "$f" == greeter/* ]] && fix='scripts/greeter/greeter.sh shaders'
      cmp -s "$TMP/s.qsb" "$f.qsb" || { echo "  stale or missing: $f.qsb ($fix)"; bad=$((bad + 1)); }
    done < <(find "$SHELL_DIR" greeter -name '*.frag' -print0)
    ((bad)) && fail shaders "$bad shader(s)" || pass shaders "$n .frag compile and match their .qsb"
  else skip shaders "qsb missing (qt6-shadertools)"; fi

  if command -v cargo > /dev/null; then
    if out=$(scripts/native.sh check 2>&1); then pass native "cargo fmt, clippy -D warnings, tests ($(grep -o '[0-9]* passed' <<< "$out" | awk '{n+=$1} END{print n+0}') passed)"
    else fail native "scripts/native.sh check"; grep -E '^(error|warning)|FAILED|panicked|Diff in' <<< "$out" | head -10 | sed 's/^/  /'; fi
  else skip native "cargo not installed (rust)"; fi

  if command -v systemd-analyze > /dev/null; then
    units=()
    for u in config/systemd/user/*.service config/systemd/user/*.timer; do [[ -e "$u" ]] && units+=("$u"); done
    if ((${#units[@]} == 0)); then skip systemd "no units"
    elif out=$(systemd-analyze --user verify "${units[@]}" 2>&1); then pass systemd "${#units[@]} units verify"
    else warn systemd "$(head -3 <<< "$out" | tr '\n' ' ')"; fi
  fi
fi

echo "---"
printf 'validate: %d fail, %d warn\n' "$FAILS" "$WARNS"
((FAILS == 0))
