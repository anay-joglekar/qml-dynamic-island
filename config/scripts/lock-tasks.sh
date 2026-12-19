#!/usr/bin/env bash
# Outputs incomplete Google Tasks, one per line.
# Requires one-time setup: run `python3 ~/.config/scripts/google-tasks.py --auth`
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if command -v python3 &>/dev/null && [[ -f "$SCRIPT_DIR/google-tasks.py" ]]; then
    python3 "$SCRIPT_DIR/google-tasks.py" 2>/dev/null | head -4
fi
# Output nothing if not set up (shows "All clear" on the card)
