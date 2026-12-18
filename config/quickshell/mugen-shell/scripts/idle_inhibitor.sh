#!/usr/bin/env bash
# Entry point of Lilith's compiled Super+Shift+I binding.
set -euo pipefail
exec "$(dirname "$0")/qs-ipc.sh" caffeine toggle
