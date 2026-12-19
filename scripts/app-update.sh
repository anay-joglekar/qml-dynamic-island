#!/usr/bin/env bash
# app-update.sh <repo|aur|flatpak> <package|flatpak-id> <app name>
# The launcher's update button. Arch does not support updating one official package on its own,
# so a repo app upgrades the whole system; AUR and Flatpak apps update alone.
src="${1:-}" target="${2:-}" name="${3:-$2}"
[[ "$target" =~ ^[A-Za-z0-9][A-Za-z0-9@._+-]*$ ]] || { echo "Not a package name: $target"; read -r; exit 1; }

case "$src" in
    repo)    cmd=(yay -Syu) note="$name is from the official repos, so this upgrades the whole system." ;;
    aur)     cmd=(yay -S --needed -- "$target") note="$name is from the AUR ($target). Only it is updated." ;;
    flatpak) cmd=(flatpak update "$target") note="$name is a Flatpak. Only it is updated." ;;
    *)       echo "Unknown source: $src"; read -r; exit 1 ;;
esac

printf '\n  %s\n  $ %s\n\n' "$note" "${cmd[*]}"
"${cmd[@]}"
status=$?
qs ipc call launcher updatesRefresh >/dev/null 2>&1
printf '\n  %s. Press Enter to close.' "$([ $status = 0 ] && echo Done || echo "Stopped (exit $status)")"
read -r
