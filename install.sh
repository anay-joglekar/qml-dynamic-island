#!/usr/bin/env bash
# Symlink config/* into ~/.config. Existing real dirs are backed up first.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
mkdir -p "$CFG"

# fill in this machine's home folder and user name
grep -rlE '__HOME__|__USER__' "$REPO/config" "$REPO/scripts" | while read -r f; do
    sed -i "s|__HOME__|$HOME|g; s|__USER__|$USER|g" "$f"
done

echo "Linking from $REPO/config → $CFG"
for src in "$REPO"/config/*; do
    name="$(basename "$src")"
    dest="$CFG/$name"
    if [ -L "$dest" ]; then
        rm "$dest"
    elif [ -e "$dest" ]; then
        backup="$dest.pre-hyprshell.$(date +%s)"
        mv "$dest" "$backup"
        echo "  backed up existing $name → $(basename "$backup")"
    fi
    ln -s "$src" "$dest"
    echo "  linked $name"
done

echo
echo "Done. Then:  hyprctl reload  &&  qs -d -n"
