#!/usr/bin/env bash
# Usage: qs-ipc.sh <target> <function> [args...]
# Distro packages install the binary as `qs` or as `quickshell`, and the bar
# bridge dies silently on the systems that only have the latter.
set -uo pipefail

source "$(dirname "$0")/qs-runtime.sh"

exec "$runner" -c mugen-shell ipc call "$@"
