#!/usr/bin/env bash
set -euo pipefail
exec lilithctl focus-title "$1" >/dev/null 2>&1
