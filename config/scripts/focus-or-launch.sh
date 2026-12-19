#!/bin/bash
# Focus an existing window of class $1, else launch $2.
# CRITICAL: this Hyprland uses the Lua config backend, where `hyprctl dispatch X`
# is evaluated as `hl.dispatch(X)` Lua. The legacy `dispatch workspace N` form is
# invalid Lua and fails silently — the focus MUST be dispatched as below.
CLASS="$1"
CMD="$2"
WORKSPACE=$(hyprctl clients -j 2>/dev/null \
  | jq -r --arg c "$CLASS" \
    '.[] | select(.class | ascii_downcase | contains($c | ascii_downcase))
     | .workspace.id' \
  | head -1)
if [ -n "$WORKSPACE" ] && [ "$WORKSPACE" != "null" ]; then
  hyprctl dispatch "hl.dsp.focus({ workspace = $WORKSPACE })"
else
  eval "$CMD &"
  disown
fi
