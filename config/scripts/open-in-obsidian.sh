#!/bin/bash
# Default opener for .md files. A file inside a vault Obsidian knows opens in Obsidian:
# in a new tab of the running window if there is one (then that workspace is focused), else a fresh launch.
# Any other .md file opens in the text editor.
f=$(realpath -- "$1") || exit 1
in_vault=""
while IFS= read -r v; do
  [ -n "$v" ] && case "$f" in "$v"/*) in_vault=1 ;; esac
done < <(jq -r '.vaults[].path' ~/.config/obsidian/obsidian.json 2>/dev/null)
if [ -z "$in_vault" ]; then
  exec gtk-launch org.gnome.TextEditor "$f"
fi
uri="obsidian://open?path=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$f")&paneType=tab"
if hyprctl clients -j 2>/dev/null | jq -e '.[]|select(.class|ascii_downcase|contains("obsidian"))' >/dev/null; then
  ~/.local/bin/obsidian "$uri" >/dev/null 2>&1 &
  disown
  ~/.config/scripts/focus-or-launch.sh obsidian :
else
  ~/.local/bin/obsidian "$uri" >/dev/null 2>&1 &
  disown
fi
