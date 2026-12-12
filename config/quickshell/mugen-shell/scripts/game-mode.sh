#!/usr/bin/env bash
set -euo pipefail
state="${XDG_RUNTIME_DIR:?}/mugen-game-mode"
umask 077
exec 9>"$state.lock"
flock 9

old=off
if [[ -f "$state" ]] && [[ $(<"$state") == on ]]; then old=on; fi
next=on
if [[ $old == on ]]; then next=off; fi

write_state() {
    local tmp
    tmp=$(mktemp "$state.XXXXXX")
    printf '%s\n' "$1" > "$tmp"
    mv -f "$tmp" "$state"
}

write_state "$next"
# Lilith has no blur or shadows; Game Mode there stops its animations (inertia stays).
if [[ "${XDG_CURRENT_DESKTOP:-}" == *Lilith* && -n "${LILITH_SOCKET:-}" ]]; then
    # The opposite of the Game Mode state: Game Mode on means animations off.
    anim=on
    if [[ $next == on ]]; then anim=off; fi
    if ! lilithctl animations "$anim" >/dev/null; then
        write_state "$old"
        notify-send "Game Mode" "Could not apply the change in Lilith." || true
        exit 1
    fi
    exit 0
fi
if ! hyprctl reload config-only; then
    write_state "$old"
    notify-send "Game Mode" "Could not apply the change in Hyprland." || true
    exit 1
fi
