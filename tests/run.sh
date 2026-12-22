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
  # build/ and the Rust target dirs are gigabytes of ignored output; per-case copies would fill /tmp.
  (cd "$SRC" && tar --exclude=./.git --exclude=./graphify-out --exclude=./local --exclude=./tests/.tmp --exclude=./build --exclude=./native/target \
    --exclude='./tests/lilith/clients/*/target' -cf - .) | (mkdir -p "$d/repo" && tar -C "$d/repo" -xf -)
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

# 18 -------------------------------------------------------------------------
# The SDDM login installer against a fake root and a pacman stub: no pkexec, no real system
# path, no package change. The stub logs its arguments and keeps the installed set in a file.
if test_case "18 greeter install/uninstall/rollback in a fake root"; then
  fresh t18
  F="$BASE/t18/root" P="$BASE/t18/pacman"
  T="$F/usr/share/sddm/themes/lilith-mugen" C="$F/etc/sddm.conf.d" D="$F/var/lib/lilith-mugen-greeter"
  K="$F/usr/share/icons/Mugen-Parasite" B="$H/.local/state/dotfiles/greeter-backups"
  mkdir -p "$F/usr/share/sddm/themes/material-you" "$C" "$F/var/lib/sddm/.cache/qml" "$F/var/cache/pacman/pkg"
  echo 'Item {}' > "$F/usr/share/sddm/themes/material-you/Main.qml"
  printf '[Theme]\nCurrent=material-you\n' > "$C/10-material-you.conf"
  touch "$F/var/lib/sddm/.cache/qml/x"
  mkdir -p "$F/usr/share/icons"/{default,old-cursor,foreign}
  touch "$F/usr/share/icons/old-cursor/.lilith-mugen-greeter"
  printf '[Icon Theme]\nInherits=Adwaita\n' > "$F/usr/share/icons/default/index.theme"
  mkdir -p "$H/.local/share/fonts/gallant" "$H/.local/share/icons/Mugen-Parasite/cursors"
  echo ttf > "$H/.local/share/fonts/gallant/GallantRasterTerm.ttf"
  echo bsd > "$H/.local/share/fonts/gallant/LICENSE"
  echo cursor > "$H/.local/share/icons/Mugen-Parasite/cursors/default"
  ln -s default "$H/.local/share/icons/Mugen-Parasite/cursors/left_ptr"
  printf '[Icon Theme]\nName=Mugen Parasite\n' > "$H/.local/share/icons/Mugen-Parasite/index.theme"
  echo 'rm -rf /' > "$H/.local/share/icons/Mugen-Parasite/install"
  printf '%s\n' qt5-quickcontrols qt5-quickcontrols2 qt5-graphicaleffects > "$BASE/t18/pacman.state"
  cat > "$P" <<'EOF'
#!/usr/bin/env bash
d=$(dirname -- "$0")
printf '%s\n' "$*" >> "$d/pacman.log"
case $1 in
  -Qq) grep -qx -- "$2" "$d/pacman.state" && echo "$2" ;;
  -Q) grep -qx -- "$2" "$d/pacman.state" && echo "$2 5.15.19-1" ;;
  -Qk) echo "$2: 0 total files, 0 missing files" ;;
  -Rsp) shift 3; printf '%s\n' "$@" ;;
  -Rns) shift 2; for p in "$@"; do sed -i "/^$p\$/d" "$d/pacman.state"; done ;;
  -S) [[ ! -e "$d/fail-S" ]] || exit 1; shift 3; printf '%s\n' "$@" >> "$d/pacman.state" ;;
esac
EOF
  chmod +x "$P"
  G() { SB_ENV="GREETER_ROOT=$F GREETER_PACMAN=$P" sb "$R/scripts/greeter/greeter.sh" "$@"; }
  rc=0; G install > "$BASE/t18/install.log" 2>&1 || rc=$?
  check "install exits 0" test "$rc" -eq 0
  ((rc == 0)) || tail -n 5 "$BASE/t18/install.log" | sed 's/^/       /'
  check "theme installed with its shaders" test -f "$T/Main.qml" -a -f "$T/metadata.desktop" -a -f "$T/shaders/ascii.frag.qsb"
  check "Gallant and its LICENSE in fonts/" test -f "$T/fonts/GallantRasterTerm.ttf" -a -f "$T/fonts/LICENSE"
  check "conf selects the theme" grep -qx 'Current=lilith-mugen' "$C/10-lilith-mugen.conf"
  check "conf names the copied cursor" grep -qx 'CursorTheme=Mugen-Parasite' "$C/10-lilith-mugen.conf"
  check "conf runs the login on Wayland" grep -qx 'DisplayServer=wayland' "$C/10-lilith-mugen.conf"
  check "conf starts weston's kiosk shell" grep -qx 'CompositorCommand=weston --shell=kiosk' "$C/10-lilith-mugen.conf"
  check "weston installed for the login" grep -qx -- '-S --needed --noconfirm weston' "$BASE/t18/pacman.log"
  check "cursor lines stay in [Theme]" \
    test "$(awk '/^\[/{s=$0} /^CursorTheme=/{print s}' "$C/10-lilith-mugen.conf")" == "[Theme]"
  check "theme.conf.user links into the data dir" test "$(readlink "$T/theme.conf.user")" == "$D/theme.conf.user"
  check "data dir is 755" test "$(stat -c %a "$D")" == 755
  check "cursor copied with links resolved, marked" test -f "$K/cursors/left_ptr" -a ! -L "$K/cursors/left_ptr" -a -f "$K/.lilith-mugen-greeter"
  check "the earlier cursor goes, foreign ones stay" test ! -e "$F/usr/share/icons/old-cursor" -a -d "$F/usr/share/icons/foreign"
  check "the system default follows the cursor" grep -qx 'Inherits=Mugen-Parasite' "$F/usr/share/icons/default/index.theme"
  check "only the cursor theme's own files are copied" test -f "$K/index.theme" -a ! -e "$K/install"
  check "material-you and its conf removed" test ! -e "$F/usr/share/sddm/themes/material-you" -a ! -e "$C/10-material-you.conf"
  check "SDDM's QML cache removed" test ! -e "$F/var/lib/sddm/.cache"
  check "backup holds material-you" bash -c 'tar -tf "$1"/*/material-you.tar | grep -q "material-you/Main.qml"' _ "$B"
  check "the three Qt5 packages removed" grep -qx -- '-Rns --noconfirm qt5-quickcontrols qt5-quickcontrols2 qt5-graphicaleffects' "$BASE/t18/pacman.log"
  check "dotfiles backups left alone" test ! -e "$H/.local/state/dotfiles/backups"
  before=$(cd "$F" && find . | sort)
  rc=0; G install > "$BASE/t18/install2.log" 2>&1 || rc=$?
  check "second install exits 0" test "$rc" -eq 0
  check "second install leaves the same files" test "$before" == "$(cd "$F" && find . | sort)"
  rc=0; G uninstall > /dev/null 2>&1 || rc=$?
  check "uninstall exits 0" test "$rc" -eq 0
  check "uninstall removes theme, conf, data dir and its cursor" test ! -e "$T" -a ! -e "$C/10-lilith-mugen.conf" -a ! -e "$D" -a ! -e "$K"
  check "uninstall gives the system default back" grep -qx 'Inherits=Adwaita' "$F/usr/share/icons/default/index.theme"
  check "material-you stays absent" test ! -e "$F/usr/share/sddm/themes/material-you"
  rc=0; G rollback last > "$BASE/t18/rollback.log" 2>&1 || rc=$?
  check "rollback exits 0" test "$rc" -eq 0
  check "rollback restores material-you" test -f "$F/usr/share/sddm/themes/material-you/Main.qml"
  check "rollback restores its conf" grep -qx 'Current=material-you' "$C/10-material-you.conf"
  check "rollback reinstalls the Qt5 packages" grep -qx -- '-S --needed --noconfirm qt5-quickcontrols qt5-quickcontrols2 qt5-graphicaleffects' "$BASE/t18/pacman.log"
  check "rollback leaves no lilith-mugen conf" test ! -e "$C/10-lilith-mugen.conf"
  rc=0; env -i PATH="$PATH" HOME="$H" "$R/scripts/greeter/greeter.sh" --root uninstall "$(id -un)" "$H" - < /dev/null > /dev/null 2>&1 || rc=$?
  check "--root refuses to run outside pkexec" test "$rc" -ne 0
  mkdir -p "$B/20000101T000000-1" "$BASE/t18/evil/etc"
  echo x > "$BASE/t18/evil/etc/evil"
  tar -C "$BASE/t18/evil" -cf "$B/20000101T000000-1/material-you.tar" etc/evil
  rc=0; G rollback 20000101T000000-1 > /dev/null 2>&1 || rc=$?
  check "rollback refuses a tar reaching outside material-you" test "$rc" -ne 0 -a ! -e "$F/etc/evil"
  # "last" is the newest backup that holds material-you, even when a newer one only lists packages.
  rc=0; G install > /dev/null 2>&1 || rc=$?
  check "install again after a rollback" test "$rc" -eq 0
  mkdir -p "$B/29991231T235959-1"
  echo 'qt5-quickcontrols 5.15.19-1 -' > "$B/29991231T235959-1/packages.txt"
  rc=0; G rollback last > /dev/null 2>&1 || rc=$?
  check "rollback last prefers a backup holding material-you" test "$rc" -eq 0 -a -f "$F/usr/share/sddm/themes/material-you/Main.qml"
  # A rollback that cannot bring the packages back changes nothing.
  rm -rf "$B/29991231T235959-1"
  mkdir -p "$F/usr/share/sddm/themes/material-you"
  echo 'Item {}' > "$F/usr/share/sddm/themes/material-you/Main.qml"
  printf '[Theme]\nCurrent=material-you\n' > "$C/10-material-you.conf"
  G install > /dev/null 2>&1 || true
  touch "$BASE/t18/fail-S"
  rc=0; G rollback last > /dev/null 2>&1 || rc=$?
  check "rollback without its packages changes nothing" \
    test "$rc" -ne 0 -a -f "$T/Main.qml" -a -f "$C/10-lilith-mugen.conf" -a ! -e "$F/usr/share/sddm/themes/material-you"
  rm -f "$BASE/t18/fail-S"
  G uninstall > /dev/null 2>&1 || true
  # Without qt6-shadertools (an optional dev package) the committed .qsb files are used as they are.
  rc=0; SB_ENV="GREETER_ROOT=$F GREETER_PACMAN=$P GREETER_QSB=$BASE/t18/no-qsb" sb "$R/scripts/greeter/greeter.sh" install \
    > "$BASE/t18/noqsb.log" 2>&1 || rc=$?
  check "install without qsb goes on" test "$rc" -eq 0 -a -f "$T/shaders/ascii.frag.qsb"
  check "install without qsb says the shaders were not checked" grep -q 'shaders not checked' "$BASE/t18/noqsb.log"
  G uninstall > /dev/null 2>&1 || true
  # Without weston the login stays on X11 rather than a screen nothing can draw.
  sed -i '/^weston$/d' "$BASE/t18/pacman.state"
  touch "$BASE/t18/fail-S"
  rc=0; G install > "$BASE/t18/noweston.log" 2>&1 || rc=$?
  check "install without weston keeps the login on X11" \
    bash -c 'test "$1" -eq 0 -a -f "$2" && ! grep -q DisplayServer "$2"' _ "$rc" "$C/10-lilith-mugen.conf"
  rm -f "$BASE/t18/fail-S"
  G uninstall > /dev/null 2>&1 || true
  ln -s "$BASE/t18/elsewhere" "$D"
  rc=0; G install > /dev/null 2>&1 || rc=$?
  check "install refuses a symlinked data dir" test "$rc" -ne 0 -a ! -e "$BASE/t18/elsewhere" -a ! -e "$T"
fi

# 19 -------------------------------------------------------------------------
# The login theme's own tests: the export (python) and the QML components (qmltestrunner on the
# offscreen software backend, where the shaders' fallbacks run). Clean env: no cache lands in HOME.
if test_case "19 greeter unit tests"; then
  fresh t19
  U() { (cd "$R" && env -i PATH="$PATH" HOME="$H" LANG=C.UTF-8 "$@"); }
  rc=0; U python3 -I -m unittest discover -s tests/greeter > "$BASE/t19/py.log" 2>&1 || rc=$?
  check "export tests (python unittest)" test "$rc" -eq 0
  ((rc == 0)) || tail -n 5 "$BASE/t19/py.log" | sed 's/^/       /'
  if [[ -x /usr/lib/qt6/bin/qmltestrunner ]]; then
    rc=0
    U QML_XHR_ALLOW_FILE_READ=1 QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
      /usr/lib/qt6/bin/qmltestrunner -input tests/greeter > "$BASE/t19/qml.log" 2>&1 || rc=$?
    check "QML tests (qmltestrunner)" test "$rc" -eq 0
    ((rc == 0)) || grep -E '^(FAIL|Totals)' "$BASE/t19/qml.log" | head -n 5 | sed 's/^/       /'
  else
    skip "QML tests: no qmltestrunner (qt6-declarative)"
  fi
fi

echo
printf 'tests: %d passed, %d failed, %d skipped\n' "$PASSED" "$FAILED" "$SKIPPED"
for f in "${FAILS[@]}"; do printf '  - %s\n' "$f"; done
((FAILED == 0))
