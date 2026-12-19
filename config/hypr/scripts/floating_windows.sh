#!/usr/bin/env bash

WIDTH=1100
HEIGHT=720

hyprctl dispatch togglefloating
sleep 0.05

if hyprctl activewindow -j | jq -e '.floating == true' >/dev/null; then
    hyprctl dispatch resizeactive exact "$WIDTH" "$HEIGHT"
    hyprctl dispatch centerwindow

    # Optional:
    # hyprctl dispatch pin active
    # hyprctl dispatch moveactive exact 400 200
fi