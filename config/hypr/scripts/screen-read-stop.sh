#!/usr/bin/env bash
# Super+J: stop screen-read speech. Also sourced by screen-read.sh before a new read.
pidfile="${XDG_RUNTIME_DIR:-/tmp}/screen-read.pid"

if [ -f "$pidfile" ]; then
    kill -- "-$(cat "$pidfile")" 2>/dev/null   # whole piper | paplay process group
    rm -f "$pidfile"
fi
