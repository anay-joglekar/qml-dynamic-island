#!/usr/bin/env bash
# brightness.sh up|down — adjusts the monitor the mouse is on (follow_mouse=1, so that's the
# focused one). The laptop panel (eDP/LVDS/DSI) goes through brightnessctl + the island OSD; ANY
# other monitor — home, office, dock — goes over DDC/CI, whatever connector it shows up on.
#
# DDC/CI is slow (~0.6 s a step) and the keys auto-repeat much faster, so one ddcutil per keypress
# piled up on the I2C bus lock and kept stepping for seconds after release. Instead each press is
# only recorded; a single worker (flock) applies what has built up as one relative step, at most
# MAX_STEPS per round, and drops the rest.
dir=$1
IFS=$'\t' read -r mon desc <<<"$(hyprctl monitors -j | jq -r '.[] | select(.focused) | [.name, .description] | @tsv')"

case $mon in
    eDP*|LVDS*|DSI*)
        if [ "$dir" = up ]; then sign=+; else sign=-; fi
        brightnessctl -e4 -n2 set "5%$sign"
        qs ipc call osd bri "$dir"
        exit 0 ;;
esac

STEP=5        # % per press
MAX_STEPS=3   # presses honoured per ~0.6 s round
RUN=${XDG_RUNTIME_DIR:-/tmp}
pend=$RUN/brightness-ddc.pending
lock=$RUN/brightness-ddc.lock
# the i2c bus is not stable across boots, re-plugs or docks, and is NOT the connector's own `ddc`
# symlink, so ask ddcutil which bus carries this connector. Cached per connector + monitor model,
# so swapping monitors never reuses the wrong bus; "none" (no DDC/CI) is only trusted for a minute.
busfile=$RUN/brightness-ddc.$(printf '%s %s' "$mon" "$desc" | tr -c 'A-Za-z0-9' _).bus

find_bus() {
    ddcutil detect 2>/dev/null | awk -v c="$mon" '
        /I2C bus:/ { b = $NF }
        $1 == "DRM_connector:" && $2 ~ ("-" c "$") { sub(/.*i2c-/, "", b); print b; exit }'
}

resolve_bus() {
    local b
    b=$(cat "$busfile" 2>/dev/null)
    if [ "$b" = none ] && [ -z "$(find "$busfile" -mmin -1 2>/dev/null)" ]; then b=; fi
    if [ -z "$b" ]; then
        b=$(find_bus)
        echo "${b:-none}" > "$busfile"
        [ -z "$b" ] && notify-send -u low -t 2500 "Brightness" "$mon has no DDC/CI brightness control"
    fi
    [ "$b" = none ] && b=
    printf '%s' "$b"
}

apply() {   # apply <+|-> <percent>
    ddcutil --bus "$bus" --noverify setvcp 10 "$1" "$2" 2>/dev/null && return 0
    rm -f "$busfile"                    # stale bus (monitor or dock changed): look it up once more
    bus=$(resolve_bus)
    [ -n "$bus" ] && ddcutil --bus "$bus" --noverify setvcp 10 "$1" "$2" 2>/dev/null
}

if [ "$dir" = up ]; then printf + >> "$pend"; else printf - >> "$pend"; fi

exec 9>"$lock"
while :; do
    flock -n 9 || exit 0          # a worker is running — it will pick this press up
    bus=$(resolve_bus)
    while mv "$pend" "$pend.work" 2>/dev/null; do
        up=$(tr -cd + < "$pend.work" | wc -c)
        down=$(tr -cd - < "$pend.work" | wc -c)
        rm -f "$pend.work"
        [ -z "$bus" ] && continue     # no DDC/CI here: drop the presses
        n=$((up - down))
        [ "$n" -gt "$MAX_STEPS" ] && n=$MAX_STEPS
        [ "$n" -lt "-$MAX_STEPS" ] && n=-$MAX_STEPS
        [ "$n" -eq 0 ] && continue
        if [ "$n" -gt 0 ]; then sign=+; else sign=-; n=$((-n)); fi
        apply "$sign" $((n * STEP))
    done
    flock -u 9
    [ -e "$pend" ] || exit 0      # a press landed while releasing — go round again
done
