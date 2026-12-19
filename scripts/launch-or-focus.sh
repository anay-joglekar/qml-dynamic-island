#!/bin/bash
# launch-or-focus.sh <exec_string> [is_terminal=0|1]
# If a window with a matching class is already open, focus it.
# Otherwise launch the application normally.

exec_str="$1"
is_terminal="${2:-0}"

# Extract the base binary name (strip path and args)
exec_base="${exec_str%% *}"
exec_base="${exec_base##*/}"

# Look for an existing window whose class or initialClass contains the binary name
address=$(hyprctl clients -j 2>/dev/null | python3 - <<PYEOF
import json, sys
try:
    clients = json.load(sys.stdin)
    base = "$exec_base".lower()
    match = next(
        (c for c in clients
         if base in c.get("class", "").lower()
         or base in c.get("initialClass", "").lower()),
        None
    )
    print(match["address"] if match else "")
except Exception:
    print("")
PYEOF
)

if [ -n "$address" ]; then
    hyprctl dispatch "hl.dsp.focus({ window = \"address:$address\" })"
elif [ "$is_terminal" = "1" ]; then
    kitty -e bash -c "$exec_str" &
else
    bash -c "$exec_str" &
fi
