# start: manual
# The real shell: palette, reduced motion and Game Mode through its own script.
shell=$PWD/config/quickshell/mugen-shell
mkdir -p "$SANDBOX"/config/{mugen-shell,lilith} "$SANDBOX"/cache/mugen-shell/wallp
settings=$SANDBOX/config/mugen-shell/settings.json
jq '.appearance.theme="rofacale"' "$shell/settings.default.json" >"$settings"
cp "$roles" "$SANDBOX/cache/mugen-shell/app-theme.json"
XDG_DATA_HOME=$SANDBOX/data XDG_CONFIG_HOME=$SANDBOX/config XDG_CACHE_HOME=$SANDBOX/cache \
  XDG_STATE_HOME=$SANDBOX/state scripts/parasite.sh enable loop 24
"$sb" start --shell "$shell" >/dev/null
link() { readlink "$icons/Mugen-Parasite"; }
change() { jq "$1" "$settings" >"$settings.tmp"; mv "$settings.tmp" "$settings"; }
until_link() { for _ in {1..50}; do [[ $(link) == $1 ]] && sleep 0.3 && return 0; sleep 0.1; done; fail "$2: $(link)"; }
sleep 3.5
vin "move 960 540"; want cycle 1 "with the shell"
pid=$(pgrep -x lilith); first=$(link)
change '.appearance.theme="paper-coffee"'
for _ in {1..50}; do [[ $(link) == "$first" ]] || break; sleep 0.1; done
[[ $(link) != "$first" ]] || fail "palette"
sleep 0.4; vin "rel 1 1"; planes 2 60 coffee; sprites coffee | tee "$res/coffee.txt" | head -1
if grep alien "$res/coffee.txt"; then fail "old colours"; fi
change '.animations.reduceMotion=true'; until_link '*-still-*' "reduced motion"; want cycle 0 "reduced motion"
vin "rel 3 3"; [[ $(field cycle) == 0 ]] || fail "input beats reduced motion"
change '.animations.reduceMotion=false'; until_link '*-loop-*' "motion again"; vin "rel 1 1"; want cycle 1 "motion again"
t=$(date +%s%N)
run "$shell/scripts/game-mode.sh"
[[ $(field cycle) == 0 ]] || fail "Game Mode"
echo "Game Mode on, clock stopped, within $((($(date +%s%N) - t) / 1000000)) ms of launching the script"
until_link '*-still-*' "Game Mode"
a=$(field drawn); vin "rel 30 10 10 7"; sleep 1.5; [[ $(field drawn) == "$a" ]] || fail "drawing in Game Mode"
run "$shell/scripts/game-mode.sh"; until_link '*-loop-*' "after Game Mode"; vin "rel 1 1"; want cycle 1 "after Game Mode"
[[ $(pgrep -x lilith) == "$pid" ]] || fail "Lilith restarted"
[[ $(run gsettings get org.gnome.desktop.interface cursor-size) == 24 ]] || fail "size for GTK"
run gsettings get org.gnome.desktop.interface cursor-theme | grep Mugen-Parasite
if grep -E 'AppThemeExport|Mugen Parasite exited' "$SANDBOX/shell.log"; then fail "shell log"; fi
for _ in {1..20}; do run lilithctl reload-cursor; done
debug | grep -q 'commit_failures=0' || fail "commits"
echo "shell OK"
