#!/usr/bin/env bash
# Outputs upcoming Google Calendar events, one per line.
# Format: "HH:MM  Event title"
# Requires one-time setup: pip install gcalcli, then run `gcalcli init`
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Use gcalcli if available
if command -v gcalcli &>/dev/null; then
    gcalcli agenda \
        --nocolor \
        --nodeclined \
        --details none \
        --tsv \
        "$(date +%Y-%m-%d)" \
        "$(date -d '+3 days' +%Y-%m-%d 2>/dev/null || date -v+3d +%Y-%m-%d)" \
        2>/dev/null \
    | awk -F'\t' '{printf "%s  %s\n", $2, $4}' \
    | head -4
    exit 0
fi

# Fallback: Python script using Google Calendar API directly
if command -v python3 &>/dev/null && [[ -f "$SCRIPT_DIR/google-calendar.py" ]]; then
    python3 "$SCRIPT_DIR/google-calendar.py" 2>/dev/null | head -4
    exit 0
fi

# No calendar tool configured — output nothing (shows "No upcoming events")
