#!/usr/bin/env bash
# Persistent wireless ADB connection for Nothing Phone 3a Pro.
#
# Strategy (in order):
#   1. Try port 5555 — stable if a previous session ran `adb tcpip 5555`
#   2. Try the last-known random wireless-debugging port (saved in ~/.cache)
#   3. Port-scan 30000–44999 (the range Android uses for wireless debugging)
#
# On any successful connect, run `adb tcpip 5555` so the NEXT session
# can always start at step 1 without scanning.

PHONE_IP="192.168.1.100"
CACHE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/adb-phone-port"

connected=false

try_connect() {
    local addr="$1"
    if adb connect "$addr" 2>&1 | grep -q "connected"; then
        echo "$addr"
        connected=true
        return 0
    fi
    return 1
}

# ── 1. Stable port ─────────────────────────────────────────────────────────
if try_connect "${PHONE_IP}:5555"; then
    :

# ── 2. Last-known wireless-debugging port ──────────────────────────────────
elif [[ -f "$CACHE_FILE" ]]; then
    cached_port="$(cat "$CACHE_FILE")"
    if try_connect "${PHONE_IP}:${cached_port}"; then
        :
    fi
fi

# ── 3. Port scan (slow fallback — Android uses 30000–44999 range) ──────────
if ! $connected; then
    echo "Port scan starting — ensure Wireless Debugging is ON on the phone…" >&2
    for port in $(seq 30000 44999); do
        if (echo >/dev/tcp/"$PHONE_IP"/"$port") 2>/dev/null; then
            if try_connect "${PHONE_IP}:${port}"; then
                echo "$port" > "$CACHE_FILE"
                break
            fi
        fi
    done
fi

# ── Promote to stable port for next session ────────────────────────────────
if $connected; then
    sleep 1
    adb tcpip 5555 >/dev/null 2>&1
    notify-send "ADB" "Phone connected (${PHONE_IP})" 2>/dev/null
    exit 0
else
    notify-send "ADB" "Could not connect — is Wireless Debugging on?" -u critical 2>/dev/null
    exit 1
fi
