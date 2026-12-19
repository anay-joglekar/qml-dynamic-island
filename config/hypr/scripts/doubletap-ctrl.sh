#!/usr/bin/env bash
# Double-tap Left Ctrl (alone) → locate the cursor.
# Bound via a release-trigger bind on Control_L; each tap calls this script,
# which compares against the last tap's timestamp to detect the pair.

STAMP_FILE="/tmp/hypr-doubletap-ctrl"
THRESHOLD_MS=400

now_ms=$(($(date +%s%N) / 1000000))
last_ms=$(cat "$STAMP_FILE" 2>/dev/null || echo 0)

if (( now_ms - last_ms <= THRESHOLD_MS )); then
    echo 0 > "$STAMP_FILE"
    qs ipc call cursor find
else
    echo "$now_ms" > "$STAMP_FILE"
fi
