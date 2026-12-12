#!/usr/bin/env bash
# Toggle the floating calendar (--open raises an open one instead of closing it); a separate quickshell process keeps the bar responsive.

set -uo pipefail

# Resolved from this script's own location, so it cannot disagree with whoever launched it.
SHELL_PATH="$(dirname "$0")/../calendar-shell.qml"
source "$(dirname "$0")/detached-window.sh"
# shellcheck disable=SC2034  # read by window_place in detached-window.sh
WINDOW_SIZE="900 560"  # the window's implicit size, for Lilith placement

window_lock toggle-calendar

if window_is_open "calendar-shell\.qml"; then
    window_unlock
    if [[ "${1:-}" == "--open" ]]; then
        "$(dirname "$0")/raise-window.sh" "Mugen Calendar"
    else
        pkill -f "calendar-shell\.qml"
    fi
    exit 0
fi

window_launch "$SHELL_PATH"
