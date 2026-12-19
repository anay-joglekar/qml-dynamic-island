#!/bin/sh
# sleep-screens.sh off|on — blank the panels around suspend so the kernel console
# (white cursor) that appears while the GPU driver suspends is never visible.
# Called from hypridle before_sleep_cmd (off) and after_sleep_cmd (on), which
# covers the power menu, lid close and idle routes alike.
case "$1" in
off)
    qs ipc call lock lock >/dev/null 2>&1
    n=0
    while [ $n -lt 30 ] && [ "$(qs ipc call lock isLocked 2>/dev/null)" != true ]; do sleep 0.1; n=$((n+1)); done
    sleep 0.25   # let the lock's last frame land before the panels go dark
    hyprctl dispatch 'hl.dsp.dpms({ action = "off" })' >/dev/null 2>&1
    sleep 0.15   # panels are really dark before logind is released to suspend
    ;;
on)
    hyprctl dispatch 'hl.dsp.dpms({ action = "on" })' >/dev/null 2>&1
    qs ipc call lock refocus >/dev/null 2>&1
    ;;
esac
