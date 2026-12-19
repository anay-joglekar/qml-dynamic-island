#!/bin/sh
# hypridle's idle timeout: lock the screen, unless "keep unlocked" is on (quickshell/island/KeepState.qml)
[ -e "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hyprshell-keep-unlocked" ] && exit 0
exec qs ipc call lock lock
