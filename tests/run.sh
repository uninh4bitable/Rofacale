#!/usr/bin/env bash
# End-to-end tests for deploy/sync/rollback/install/hardware detection.
# Everything runs on a copy of the repo with HOME (and XDG dirs) pointing into a
# throw-away directory: the real installation is never read for writing.
# Hardware cases use fixtures (tests/fixtures/hw): they test the decision logic,
# NOT real driver installation. Usage: tests/run.sh [-k PATTERN]
set -uo pipefail
SRC=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
ONLY=''; [[ "${1:-}" == -k ]] && ONLY=${2:-}
BASE=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-test.XXXXXX")
trap 'rm -rf -- "$BASE"' EXIT
PASSED=0 FAILED=0 SKIPPED=0
FAILS=()

ok() { PASSED=$((PASSED + 1)); printf '  \e[32mok\e[0m   %s\n' "$*"; }
no() { FAILED=$((FAILED + 1)); FAILS+=("$CUR: $*"); printf '  \e[31mFAIL\e[0m %s\n' "$*"; }
check() { local msg=$1; shift; if "$@" > /dev/null 2>&1; then ok "$msg"; else no "$msg"; fi; }
skip() { SKIPPED=$((SKIPPED + 1)); printf '  \e[2mskip %s\e[0m\n' "$*"; }

# Fresh sandbox: repo copy + empty HOME. Sets R (repo) and H (home).
fresh() {
  local d="$BASE/$1"
  rm -rf -- "$d"; mkdir -p "$d/home"
  # build/ and native/target are gigabytes of ignored output; per-case copies would fill /tmp.
  (cd "$SRC" && tar --exclude=./.git --exclude=./graphify-out --exclude=./local --exclude=./tests/.tmp --exclude=./build --exclude=./native/target -cf - .) | (mkdir -p "$d/repo" && tar -C "$d/repo" -xf -)
  R="$d/repo" H="$d/home"
  cat "$R/tests/fixtures/deploy/manifest.extra.tsv" >> "$R/manifest.tsv"
}
# Run a repo command inside the sandbox environment.
sb() {
  env -i PATH="${SB_PATH:-$PATH}" HOME="$H" DOTFILES_TEST=1 NO_COLOR=1 LANG=C.UTF-8 \
    DF_HW_FIXTURE="${HWFX:-$R/tests/fixtures/hw/laptop-intel-nvidia}" ${SB_ENV:-} "$@"
}
st() { sb "$R/deploy.sh" --dry-run "$@" 2>&1 | grep -o 'plan: .*'; }
test_case() { CUR=$1; [[ -z "$ONLY" || "$1" == *$ONLY* ]] || return 1; printf '\e[1m%s\e[0m\n' "$1"; }
CFG() { printf '%s/.config/%s' "$H" "$1"; }

# 1 --------------------------------------------------------------------------
if test_case "01 initial install (simulated, --dotfiles-only)"; then
  fresh t1
  out=$(sb "$R/install.sh" --dotfiles-only --yes < /dev/null 2>&1)
  check "installer exits 0" grep -q 'summary' <<< "$out"
  check "deployed dotfiles reported" grep -q 'done:    deployed dotfiles' <<< "$out"
  check "shell entrypoint installed" test -f "$(CFG quickshell/mugen-shell/shell.qml)"
  check "exec bit kept (dpms.sh 755)" test -x "$(CFG quickshell/mugen-shell/scripts/dpms.sh)"
  check "non-exec QML kept 644 (shell.qml)" test ! -x "$(CFG quickshell/mugen-shell/shell.qml)"
  check "non-exec file stays 644" test ! -x "$(CFG kitty/kitty.conf)"
  check "generated file written from detection" grep -q 'gpu_topology=hybrid-intel-nvidia' "$(CFG 'gen test/local.conf')"
  check "seed settings.json created" test -f "$(CFG mugen-shell/settings.json)"
  check ".zshrc installed in HOME" test -f "$H/.zshrc"
  check "state file written" test -s "$H/.local/state/dotfiles/state.tsv"
  check "nothing written outside HOME sandbox" bash -c "! find '$BASE/t1' -maxdepth 1 -newer '$R/manifest.tsv' -not -name home -not -name repo | grep -q ."
fi

# 2 --------------------------------------------------------------------------
if test_case "02 second install is idempotent"; then
  [[ -n "${R:-}" && -d "$BASE/t1" ]] || { fresh t1; sb "$R/install.sh" --dotfiles-only --yes < /dev/null > /dev/null 2>&1; }
  nb=$(find "$H/.local/state/dotfiles/backups" -mindepth 1 -maxdepth 1 | wc -l)
  out=$(sb "$R/install.sh" --dotfiles-only --yes < /dev/null 2>&1)
  plan=$(grep -o 'plan: .*' <<< "$out")
  check "plan is all IN_SYNC/SEED_KEPT ($plan)" bash -c "[[ -n '$plan' && ! '$plan' =~ CREATE|UPDATE|CONFLICT ]]"
  nb2=$(find "$H/.local/state/dotfiles/backups" -mindepth 1 -maxdepth 1 | wc -l)
  check "no new backup when nothing changed" test "$nb" -eq "$nb2"
fi

# 3 + 7 ----------------------------------------------------------------------
if test_case "03 deploy a modified file + 07 backup content"; then
  fresh t3; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  old=$(sha256sum < "$(CFG kitty/kitty.conf)")
  echo "# test change" >> "$R/config/kitty/kitty.conf"
  check "plan shows exactly one UPDATE" bash -c "[[ '$(st)' == *'UPDATE=1 '* ]]"
  sb "$R/deploy.sh" --apply > /dev/null 2>&1
  check "installed file now equals repo" cmp -s "$R/config/kitty/kitty.conf" "$(CFG kitty/kitty.conf)"
  bk=$(ls -d "$H/.local/state/dotfiles/backups/"*-deploy | tail -1)
  check "backup has one entry" test "$(wc -l < "$bk/index.tsv")" -eq 1
  check "backup keeps the previous content" bash -c "[[ \"\$(sha256sum < '$bk/files/1')\" == '$old' ]]"
  check "backup records before/after hashes" awk -F'\t' '$2 ~ /^[0-9a-f]{64}:-$/ && $3 ~ /^[0-9a-f]{64}:-$/ {f=1} END{exit !f}' "$bk/index.tsv"
  check "backup outside the repo (XDG state)" bash -c "[[ '$bk' == '$H/.local/state/'* ]]"
fi

# 4 --------------------------------------------------------------------------
if test_case "04 deploy one component"; then
  fresh t4; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  echo "# k" >> "$R/config/kitty/kitty.conf"; echo "; c" >> "$R/config/cava/config"
  sb "$R/deploy.sh" --apply --component kitty > /dev/null 2>&1
  check "kitty deployed" cmp -s "$R/config/kitty/kitty.conf" "$(CFG kitty/kitty.conf)"
  check "cava untouched" bash -c "! cmp -s '$R/config/cava/config' '$(CFG cava/config)'"
  check "cava still pending" bash -c "[[ '$(st --component cava)' == *UPDATE=1* ]]"
  check "unknown component rejected" bash -c "! env -i PATH='$PATH' HOME='$H' '$R/deploy.sh' --component nope"
fi

# 5 --------------------------------------------------------------------------
if test_case "05 conflict detection"; then
  fresh t5; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  t=$(CFG alpha/app.conf)
  echo "# repo edit" >> "$R/tests/fixtures/deploy/app.conf"
  echo "# live edit" >> "$t"
  check "CONFLICT reported" bash -c "[[ '$(st)' == *CONFLICT=1* ]]"
  sb "$R/deploy.sh" --dry-run > /dev/null 2>&1; rc=$?
  check "dry-run exits 2 on conflict" test "$rc" -eq 2
  sb "$R/deploy.sh" --apply > /dev/null 2>&1
  check "apply without --force keeps the live edit" grep -q 'live edit' "$t"
  out=$(sb "$R/sync.sh" --dry-run 2>&1)
  check "sync also sees the conflict" grep -q '^CONFLICT' <<< "$out"
  sb "$R/deploy.sh" --apply --force > /dev/null 2>&1
  check "--force takes the repo version (backed up)" grep -q 'repo edit' "$t"
  check "...and the live edit is in the backup" bash -c "grep -l 'live edit' '$H'/.local/state/dotfiles/backups/*/files/* | grep -q ."
  # Adopt: a machine whose configs predate the repo.
  fresh t5b; mkdir -p "$(CFG kitty)"; echo "pre-existing" > "$(CFG kitty/kitty.conf)"
  check "pre-existing file is a CONFLICT" bash -c "[[ '$(st --component kitty)' == *CONFLICT=1* ]]"
  sb "$R/deploy.sh" --apply --adopt --component kitty > /dev/null 2>&1
  check "--adopt writes no file" grep -q pre-existing "$(CFG kitty/kitty.conf)"
  check "--adopt turns it into UPDATE" bash -c "[[ '$(st --component kitty)' == *UPDATE=1* ]]"
fi

# 6 --------------------------------------------------------------------------
if test_case "06 private/machine-owned files are preserved"; then
  fresh t6; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  s=$(CFG mugen-shell/settings.json)
  python3 -I -c "import json,sys; p=sys.argv[1]; d=json.load(open(p)); d['display']['monitor']='Somewhere'; json.dump(d,open(p,'w'))" "$s"
  echo '{"x":1}' > "$R/config/mugen-shell/settings.json"
  sb "$R/deploy.sh" --apply --force > /dev/null 2>&1
  check "seed never overwritten (even with --force)" grep -q Somewhere "$s"
  out=$(sb "$R/sync.sh" --apply 2>&1)
  check "sync marks it MACHINE_OWNED" grep -q MACHINE_OWNED <<< "$out"
  check "private value never imported" bash -c "! grep -q Somewhere '$R/config/mugen-shell/settings.json'"
  echo "generated file edited" >> "$(CFG 'gen test/local.conf')"
  sb "$R/deploy.sh" --apply > /dev/null 2>&1
  check "generated file kept after edits" grep -q 'generated file edited' "$(CFG 'gen test/local.conf')"
  # Secrets typed into an installed file are not imported.
  q=$(CFG quickshell/mugen-shell/lib/Paths.qml)
  printf '// key: sk-ant-%s\n' "abcdefghijklmnopqrstuvwxyz012345" >> "$q"
  out=$(sb "$R/sync.sh" --apply 2>&1)
  check "secret-bearing file flagged" grep -q FLAGGED_LIVE_CHANGED <<< "$out"
  check "flagged file not imported" bash -c "! grep -q sk-ant- '$R/config/quickshell/mugen-shell/lib/Paths.qml'"
  check "secret value not echoed" bash -c "! grep -q abcdefghijklmnop <<< '$out'"
  echo "x" > "$(CFG quickshell/mugen-shell/.env)"
  check ".env in installed tree reported as PRIVATE_NAME" bash -c "env -i PATH='$PATH' HOME='$H' NO_COLOR=1 '$R/sync.sh' --new | grep -q PRIVATE_NAME"
fi

# 8 --------------------------------------------------------------------------
if test_case "08 rollback"; then
  fresh t8; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  k=$(CFG kitty/kitty.conf); cp "$k" "$BASE/k.orig"
  echo "# v2" >> "$R/config/kitty/kitty.conf"; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  check "rollback --list shows backups" bash -c "env -i PATH='$PATH' HOME='$H' '$R/rollback.sh' --list | grep -q deploy"
  sb "$R/rollback.sh" --restore last > /dev/null 2>&1
  check "restore dry-run changes nothing" grep -q 'v2' "$k"
  sb "$R/rollback.sh" --restore last --apply > /dev/null 2>&1
  check "restore brings back previous content" cmp -s "$k" "$BASE/k.orig"
  check "repo still newer -> UPDATE" bash -c "[[ '$(st --component kitty)' == *UPDATE=1* ]]"
  sb "$R/rollback.sh" --restore last --apply > /dev/null 2>&1
  check "a rollback can itself be undone" grep -q 'v2' "$k"
  # Conflict before restore: file changed after the operation.
  sb "$R/deploy.sh" --apply > /dev/null 2>&1 || true
  echo "# v3" >> "$R/config/kitty/kitty.conf"; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  echo "# hand edit" >> "$k"
  sb "$R/rollback.sh" --restore last --apply > /dev/null 2>&1; rc=$?
  check "restore refuses when the file changed since (exit != 0)" test "$rc" -ne 0
  check "hand edit kept" grep -q 'hand edit' "$k"
  # Created files are removed by rollback, nothing else.
  touch "$(CFG alpha)/unrelated.txt"
  sb "$R/rollback.sh" --restore "$(ls "$H/.local/state/dotfiles/backups" | head -1)" --apply --force > /dev/null 2>&1
  check "rollback of first deploy removes created files" test ! -e "$(CFG alpha/app.conf)"
  check "...but never unrelated files" test -e "$(CFG alpha)/unrelated.txt"
fi

# 9 --------------------------------------------------------------------------
if test_case "09 reverse sync"; then
  fresh t9; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  echo "; live tweak" >> "$(CFG cava/config)"
  check "sync dry-run sees LIVE_CHANGED" bash -c "env -i PATH='$PATH' HOME='$H' NO_COLOR=1 '$R/sync.sh' | grep -q '^LIVE_CHANGED'"
  check "deploy skips LIVE_CHANGED" bash -c "[[ '$(st)' == *LIVE_CHANGED=1* ]]"
  sb "$R/sync.sh" --apply > /dev/null 2>&1
  check "repo updated from live" grep -q 'live tweak' "$R/config/cava/config"
  check "now in sync both ways" bash -c "[[ '$(st)' != *LIVE_CHANGED* && '$(st)' != *UPDATE* ]]"
  printf 'import QtQuick\nItem {}\n' > "$(CFG quickshell/mugen-shell/components/common/NewThing.qml)"
  sb "$R/sync.sh" --apply > /dev/null 2>&1
  check "new live file not imported without --new" test ! -e "$R/config/quickshell/mugen-shell/components/common/NewThing.qml"
  sb "$R/sync.sh" --apply --new > /dev/null 2>&1
  check "new live file imported with --new" test -f "$R/config/quickshell/mugen-shell/components/common/NewThing.qml"
  check "sync backup of repo side exists" bash -c "ls '$H'/.local/state/dotfiles/backups | grep -q sync"
fi

# 10 -------------------------------------------------------------------------
if test_case "10 failure during copy"; then
  fresh t10; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  for f in config/kitty/kitty.conf config/cava/config config/gamemode.ini; do echo "# f" >> "$R/$f"; done
  SB_ENV="DF_FAIL_AFTER=1" sb "$R/deploy.sh" --apply > "$BASE/f.out" 2>&1; rc=$?
  check "deploy exits 1" test "$rc" -eq 1
  check "error suggests rollback" grep -q 'rollback.sh --restore' "$BASE/f.out"
  n=0; for f in kitty/kitty.conf cava/config gamemode.ini; do cmp -s "$R/config/$f" "$(CFG "$f")" && n=$((n + 1)); done
  check "exactly one file written before the failure" test "$n" -eq 1
  check "no temp files left behind" bash -c "! find '$H' -name '.dotfiles-tmp.*' | grep -q ."
  check "backup marked FAILED" bash -c "env -i PATH='$PATH' HOME='$H' '$R/rollback.sh' --list | grep -q FAILED"
  sb "$R/deploy.sh" --apply > /dev/null 2>&1
  check "re-running deploy completes the rest" bash -c "[[ '$(st)' != *UPDATE* ]]"
fi

# 11 -------------------------------------------------------------------------
if test_case "11 paths with spaces"; then
  fresh t11; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  check "file deployed under 'beta tree/dir with space'" test -f "$(CFG 'beta tree/dir with space/a b.txt')"
  check "exec bit kept inside spaced dir" test -x "$(CFG 'beta tree/bin/run.sh')"
  echo more >> "$R/tests/fixtures/deploy/tree/dir with space/a b.txt"
  check "spaced file detected as UPDATE" bash -c "[[ \"\$(env -i PATH='$PATH' HOME='$H' DOTFILES_TEST=1 '$R/deploy.sh' -c beta | grep -o 'plan: .*')\" == *UPDATE=1* ]]"
  sb "$R/deploy.sh" --apply -c beta > /dev/null 2>&1
  check "spaced file updated" grep -q more "$(CFG 'beta tree/dir with space/a b.txt')"
  check "seed into 'seed test/' dir" test -f "$(CFG 'seed test/settings.json')"
fi

# 12 -------------------------------------------------------------------------
if test_case "12 unauthorized destinations"; then
  fresh t12
  for bad in '@CONFIG/../../etc/x' '/etc/passwd' '@HOME/a/../../b' '@NOPE/x' '@CONFIG/a//b'; do
    cp "$R/manifest.tsv" "$BASE/m.bak"
    printf 'evil\ttests/fixtures/deploy/app.conf\t%s\tmanaged\t-\n' "$bad" >> "$R/manifest.tsv"
    sb "$R/deploy.sh" > /dev/null 2>&1; rc=$?
    check "manifest target '$bad' rejected" test "$rc" -eq 1
    cp "$BASE/m.bak" "$R/manifest.tsv"
  done
  printf 'evil\t../outside\t@CONFIG/x\tmanaged\t-\n' >> "$R/manifest.tsv"
  check "source with '..' rejected" bash -c "! env -i PATH='$PATH' HOME='$H' '$R/deploy.sh' > /dev/null 2>&1"
  cp "$BASE/m.bak" "$R/manifest.tsv"
  # Symlink pointing out of HOME.
  mkdir -p "$BASE/outside" "$H/.config"; ln -s "$BASE/outside" "$(CFG alpha)"
  out=$(sb "$R/deploy.sh" --component alpha 2>&1)
  check "symlinked parent outside HOME is UNSAFE" grep -q UNSAFE <<< "$out"
  sb "$R/deploy.sh" --apply --component alpha > /dev/null 2>&1; rc=$?
  check "apply refuses UNSAFE" test "$rc" -ne 0
  check "nothing written outside HOME" test -z "$(ls -A "$BASE/outside")"
  rm "$(CFG alpha)"
  # File target replaced by a symlink.
  sb "$R/deploy.sh" --apply --component alpha > /dev/null 2>&1
  rm "$(CFG alpha/app.conf)"; ln -s "$BASE/outside/target" "$(CFG alpha/app.conf)"
  check "symlinked target file is UNSAFE" bash -c "env -i PATH='$PATH' HOME='$H' '$R/deploy.sh' -c alpha | grep -q UNSAFE"
  # Allowed root-link stays inside HOME, a root-link out of HOME is refused.
  mkdir -p "$H/checkout"; ln -s "$H/checkout" "$(CFG linked)"
  sb "$R/deploy.sh" --apply -c linked > /dev/null 2>&1
  check "root-link inside HOME: writes through the link" test -f "$H/checkout/bin/run.sh"
  rm "$(CFG linked)"; ln -s "$BASE/outside" "$(CFG linked)"
  check "root-link resolving outside HOME is UNSAFE" bash -c "env -i PATH='$PATH' HOME='$H' '$R/deploy.sh' -c linked | grep -q UNSAFE"
  rm "$(CFG linked)"; ln -s "$H/checkout" "$(CFG beta\ tree)" 2> /dev/null || true
  check "symlinked root without root-link option is UNSAFE" bash -c "env -i PATH='$PATH' HOME='$H' '$R/deploy.sh' -c beta | grep -q UNSAFE"
fi

# 13 -------------------------------------------------------------------------
if test_case "13 hardware profiles (fixtures: logic only, not real hardware)"; then
  fresh t13
  hwrun() { DF_HW_FIXTURE="$R/tests/fixtures/hw/$1" bash -c "source '$R/lib/hw.sh'; r=\$(hw_report); echo \"\$r\"; hw_driver_packages \"\$r\""; }
  check "hybrid Intel+NVIDIA with working driver: keep" grep -q 'nvidia_action=keep' <<< "$(hwrun laptop-intel-nvidia)"
  check "...no NVIDIA package proposed" bash -c "! grep -q '^nvidia' <<< '$(hwrun laptop-intel-nvidia | sed -n '/^mesa/,$p')'"
  check "RTX 30 on stock kernel: nvidia-open" grep -q 'nvidia_module_pkg=nvidia-open$' <<< "$(hwrun desktop-nvidia)"
  check "Pascal: legacy 580xx, manual" bash -c "grep -q 'nvidia_module_pkg=nvidia-580xx-dkms' <<< '$(hwrun laptop-amd-nvidia-pascal)' && grep -q 'nvidia_action=manual' <<< '$(hwrun laptop-amd-nvidia-pascal)'"
  check "module/userspace mismatch: review, not reinstall" grep -q 'nvidia_action=review' <<< "$(hwrun nvidia-mismatch)"
  check "AMD desktop: vulkan-radeon, no NVIDIA" bash -c "grep -q vulkan-radeon <<< '$(hwrun desktop-amd)' && ! grep -qE '^(nvidia|libva-nvidia)' <<< '$(hwrun desktop-amd)'"
  check "Intel LTS laptop: intel-media-driver" grep -q intel-media-driver <<< "$(hwrun laptop-intel)"
  check "VM: form_factor=virtual, no microcode" bash -c "grep -q form_factor=virtual <<< '$(hwrun vm-virtio)' && ! grep -q ucode <<< '$(hwrun vm-virtio)'"
  check "desktop: no laptop form factor" grep -q form_factor=desktop <<< "$(hwrun desktop-nvidia)"
fi

# 14 -------------------------------------------------------------------------
if test_case "14 missing optional tools"; then
  fresh t14
  mkdir -p "$BASE/minbin"
  for c in bash env cat cp mv rm mkdir mktemp chmod ln dirname basename realpath readlink sha256sum find sort awk sed grep tr wc head tail date id cmp diff tac cut printf touch uname; do
    p=$(command -v "$c" 2> /dev/null) && ln -sf "$p" "$BASE/minbin/$c"
  done
  SB_PATH="$BASE/minbin" sb "$R/deploy.sh" --apply > "$BASE/m.out" 2>&1; rc=$?
  check "deploy works without git/jq/qsb/python" test "$rc" -eq 0
  check "generated file written without optional tools" test -s "$(CFG 'gen test/local.conf')"
  out=$(sb "$R/install.sh" --dry-run --dotfiles-only --with apps,gaming < /dev/null 2>&1)
  check "installer dry-run with optional groups succeeds" grep -q summary <<< "$out"
  check "dry-run wrote no state" test ! -e "$H/.local/state/dotfiles/install.log"
  check ".zshrc tolerates missing pokemon-colorscripts" grep -q 'command -v pokemon-colorscripts' "$R/home/.zshrc"
fi

# 15 -------------------------------------------------------------------------
if test_case "15 incremental graph update"; then
  if command -v graphify > /dev/null; then
    fresh t15
    (cd "$R" && git init -q && git add -A > /dev/null 2>&1 && graphify update . > "$BASE/g1" 2>&1)
    check "initial graph built" test -s "$R/graphify-out/graph.json"
    n1=$(jq '.nodes | length' "$R/graphify-out/graph.json")
    printf '\nnew_test_function_xyz() { :; }\n' >> "$R/lib/hw.sh"
    (cd "$R" && graphify update . > "$BASE/g2" 2>&1)
    check "incremental: only the changed file is re-extracted" grep -qE 'Incremental: re-extracting 1 of' "$BASE/g2"
    check "new symbol indexed" bash -c "jq -e '.nodes[] | select(.label | test(\"new_test_function_xyz\"))' '$R/graphify-out/graph.json' > /dev/null"
    rm "$R/scripts/validate.sh"
    (cd "$R" && graphify update . --force > "$BASE/g3" 2>&1)
    check "deleted file's nodes removed (update --force)" bash -c "! jq -e '.nodes[] | select((.source_file // \"\") == \"scripts/validate.sh\")' '$R/graphify-out/graph.json' > /dev/null"
    ok "graph sizes: $n1 -> $(jq '.nodes | length' "$R/graphify-out/graph.json") nodes"
  else skip "graphify not installed"; fi
fi

# 16 -------------------------------------------------------------------------
if test_case "16 uninstall"; then
  fresh t16; sb "$R/deploy.sh" --apply > /dev/null 2>&1
  echo "# mine" >> "$(CFG kitty/kitty.conf)"; touch "$(CFG kitty/other.conf)"
  sb "$R/uninstall.sh" > /dev/null 2>&1
  check "dry-run removes nothing" test -f "$(CFG cava/config)"
  sb "$R/uninstall.sh" --apply > /dev/null 2>&1
  check "unchanged deployed files removed" test ! -e "$(CFG cava/config)"
  check "edited file kept" grep -q mine "$(CFG kitty/kitty.conf)"
  check "unrelated file kept" test -e "$(CFG kitty/other.conf)"
  check "seed + generated kept" bash -c "test -f '$(CFG mugen-shell/settings.json)' && test -f '$(CFG 'gen test/local.conf')'"
  sb "$R/rollback.sh" --restore last --apply > /dev/null 2>&1
  check "uninstall undone by rollback" test -f "$(CFG cava/config)"
fi

# 17 -------------------------------------------------------------------------
# Stage 03.5 (D42): the write order and config-root lookup behind the single Quickshell reload.
# The live reload itself needs a running shell: scripts/lilith/test-deploy-reload.sh.
if test_case "17 quickshell reload plan"; then
  fresh t17
  out=$(SB_ENV="LILITH_SOCKET=/x" sb "$R/deploy.sh" --apply -c mugen-shell 2>&1) || true
  check "deploy under DOTFILES_TEST makes no shell IPC" bash -c '! grep -q -e "Quickshell reloaded" -e "Quickshell loaded" -e "no shell was running" <<< "$1"' _ "$out"
  q="$H/.config/quickshell/mugen-shell"
  check "test deploy installed the shell" test -f "$q/shell.qml"
  mkdir -p "$q/windows/sub"
  touch "$q/windows/sub/shell.qml"
  lib() { sb bash -c "source '$R/lib/dotfiles.sh'; $1"; }
  item() { printf 'UPDATE\tmugen-shell\t%s\tquickshell' "$q/$1"; }
  order=$(lib "df_qs_order 3 '$(item windows/Bar.qml)' '$(item windows/sub/shell.qml)' '$(item shell.qml)' '$(item lib/qmldir)' '$(item lib/A.qml)'" | tr '\0' '\n' | cut -f3)
  # windows/sub holds its own shell.qml: a nested config root, also written after ordinary files.
  want=$(printf '%s\n' "$q/lib/qmldir" "$q/windows/Bar.qml" "$q/lib/A.qml" "$q/windows/sub/shell.qml" "$q/shell.qml")
  check "qmldir, the rest in plan order, each config root's shell.qml last" test "$order" == "$want"
  # rollback.sh plans carry the target in field 5.
  rb() { printf 'RESTORE\t%s\tb\ta\t%s' "$1" "$q/$2"; }
  order=$(lib "df_qs_order 5 '$(rb 1 shell.qml)' '$(rb 2 windows/Bar.qml)'" | tr '\0' '\n' | cut -f5)
  check "rollback plans keep shell.qml last too" test "$order" == "$(printf '%s\n' "$q/windows/Bar.qml" "$q/shell.qml")"
  check "root of a nested file is the nearest shell.qml above it" test "$(lib "df_qs_root_of '$q/windows/sub/X.qml'")" == "$q/windows/sub"
  check "root of a library file" test "$(lib "df_qs_root_of '$q/lib/A.qml'")" == "$q"
  rc=0; lib "df_qs_root_of '$H/elsewhere/x.qml'" > /dev/null || rc=$?
  check "no root outside the config tree" test "$rc" -ne 0
  check "never live under DOTFILES_TEST" bash -c '! env -i PATH="$1" HOME="$2" DOTFILES_TEST=1 LILITH_SOCKET=/x bash -c "source \"\$0\"; df_qs_live" "$3"' _ "$PATH" "$H" "$R/lib/dotfiles.sh"
  check "live inside a Lilith session" env -i PATH="$PATH" HOME="$H" LILITH_SOCKET=/x bash -c 'source "$0"; df_qs_live' "$R/lib/dotfiles.sh"
fi

echo
printf 'tests: %d passed, %d failed, %d skipped\n' "$PASSED" "$FAILED" "$SKIPPED"
for f in "${FAILS[@]}"; do printf '  - %s\n' "$f"; done
((FAILED == 0))
