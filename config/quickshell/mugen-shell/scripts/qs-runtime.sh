# shellcheck shell=bash
# Sourced by Mugen entry points, including those started directly by the compositor.
# Keep a private Qt-compatible build out of the desktop and child applications' PATH.
runner="$HOME/.local/opt/mugen-quickshell/current/bin/quickshell"
if [[ ! -x $runner ]]; then
    if command -v qs >/dev/null 2>&1; then
        runner=qs
    elif command -v quickshell >/dev/null 2>&1; then
        runner=quickshell
    else
        echo "mugen-shell: neither qs nor quickshell is on PATH" >&2
        exit 1
    fi
fi
