#!/usr/bin/env bash
# Reconnect ADB over WiFi using USB as a bridge.
# Plug in USB, run this script, unplug — wireless works.

PHONE_IP="192.168.1.100"
CACHE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/adb-phone-port"
WIFI_PORT=5555

notify() { notify-send "ADB Reconnect" "$1" ${2:+-u "$2"} 2>/dev/null; echo "$1" >&2; }

# Find USB-connected device (non-IP entry that is "device")
USB_SERIAL=$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device" && $1 !~ /:/' | awk '{print $1}' | head -1)

if [[ -z "$USB_SERIAL" ]]; then
    notify "No USB device found — plug in the cable first" critical
    exit 1
fi

notify "USB device found: $USB_SERIAL — switching to WiFi…"

# Drop any stale wireless connection
adb disconnect "${PHONE_IP}" >/dev/null 2>&1

# Switch USB device to TCP mode
adb -s "$USB_SERIAL" tcpip "$WIFI_PORT" >/dev/null 2>&1
sleep 2

# Connect wirelessly
if adb connect "${PHONE_IP}:${WIFI_PORT}" 2>&1 | grep -q "connected"; then
    echo "$WIFI_PORT" > "$CACHE_FILE"
    notify "Connected wirelessly — you can unplug the cable"
    exit 0
else
    notify "Wireless connect failed — check that phone and PC are on the same network" critical
    exit 1
fi
