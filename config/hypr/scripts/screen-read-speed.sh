#!/usr/bin/env bash
# Usage: screen-read-speed.sh up|down — change the screen-read speech speed by 25 wpm.
set -u

speedfile="$HOME/.config/screen-read/speed"
mkdir -p "$(dirname "$speedfile")"

speed=$(cat "$speedfile" 2>/dev/null || echo 200)
case "${1:-}" in
    up)   speed=$((speed + 25)) ;;
    down) speed=$((speed - 25)) ;;
    *)    echo "usage: $0 up|down" >&2; exit 2 ;;
esac
[ "$speed" -lt 80 ] && speed=80
[ "$speed" -gt 450 ] && speed=450

echo "$speed" > "$speedfile"
notify-send -t 1500 "Screen read speed" "$speed words/min"
