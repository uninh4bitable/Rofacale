#!/usr/bin/env bash
# Sourced by toggle-*.sh: one lock per window makes the open check and the launch a single step.

source "$(dirname "${BASH_SOURCE[0]}")/qs-runtime.sh"

window_lock() {
    local lock_file="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/mugen-shell/$1.lock"
    mkdir -p "$(dirname "$lock_file")"
    exec 9>"$lock_file"
    flock 9
}

window_unlock() {
    exec 9>&-
}

window_is_open() {
    pgrep -f "$1" >/dev/null 2>&1
}

# Lilith holds each new window until a region is dragged for it; a shell window instead asks to
# be centred on the focused output at its own size (WINDOW_SIZE="W H"), so it opens at once.
# Does nothing outside Lilith or without a size.
window_place() {
    [[ "${XDG_CURRENT_DESKTOP:-}" == *Lilith* && -n "${LILITH_SOCKET:-}" && -n "${WINDOW_SIZE:-}" ]] || return 0
    local w h geo
    read -r w h <<< "$WINDOW_SIZE"
    geo=$(lilithctl state 2>/dev/null | jq -r --argjson w "$w" --argjson h "$h" '
        (.outputs | map(select(.focused)) | first // .[0]) as $o
        | if $o == null then empty else
          "\($o.x + (($o.width - $w) / 2 | floor)) \($o.y + (($o.height - $h) / 2 | floor)) \($w) \($h)" end') || return 0
    [[ -n "$geo" ]] && lilithctl place $geo >/dev/null 2>&1
    return 0
}

# Returns once the child has exec'd: until then it carries this script's argv and pgrep cannot see it.
window_launch() {
    local shell_path=$1 pid argv deadline=$((SECONDS + 5))
    window_place
    setsid nohup "$runner" -p "$shell_path" -d >/dev/null 2>&1 9>&- &
    pid=$!
    disown 2>/dev/null || true
    while ((SECONDS < deadline)); do
        [[ -d /proc/$pid ]] || return 0
        argv=$(tr '\0' ' ' 2>/dev/null <"/proc/$pid/cmdline")
        [[ "$argv" == *"$shell_path"* ]] && return 0
        [[ -z "$argv" && "$(sed 's/.*) //; s/ .*//' "/proc/$pid/stat" 2>/dev/null)" == Z ]] && return 0
        sleep 0.02
    done
}
