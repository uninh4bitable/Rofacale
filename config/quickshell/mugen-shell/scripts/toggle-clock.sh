#!/usr/bin/env bash
# Toggle the desk clock window (clock-shell.qml); a separate quickshell process, like the calendar.

set -uo pipefail

SHELL_PATH="$(dirname "$0")/../clock-shell.qml"
source "$(dirname "$0")/detached-window.sh"
# shellcheck disable=SC2034  # read by window_place in detached-window.sh
WINDOW_SIZE="360 200"  # the window's implicit size, for Lilith placement

window_lock toggle-clock

if window_is_open "clock-shell\.qml"; then
    window_unlock
    pkill -f "clock-shell\.qml"
    exit 0
fi

window_launch "$SHELL_PATH"
