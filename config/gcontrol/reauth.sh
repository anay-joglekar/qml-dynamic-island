#!/usr/bin/env bash
# Re-authorizes both Google accounts for gcontrol.
# Runs each auth in a new session (setsid) so terminal events can't kill it.
DIR="$(dirname "$(realpath "$0")")"
PY="$DIR/venv/bin/python"

auth_account() {
    local label="$1"
    local tok="$DIR/token-${label}.json"
    local before; before=$(stat -c %Y "$tok" 2>/dev/null || echo 0)
    local log; log=$(mktemp /tmp/gcontrol-auth.XXXXX)

    echo ""
    echo "══════════════════════════════════════"
    printf   "  %s account\n" "$label"
    echo "══════════════════════════════════════"
    echo "Browser will open and ask you to pick an account (even if"
    echo "you're already signed in) — choose the '$label' account,"
    echo "then click Allow."
    echo "Keep this terminal visible. It will continue automatically."
    echo ""

    # Run in a new session so switching to the browser won't kill it
    setsid "$PY" "$DIR/gcontrol.py" auth "$label" >"$log" 2>&1 &
    local auth_pid=$!

    # Stream output to terminal; exits automatically when auth_pid exits
    tail -f "$log" --pid="$auth_pid" 2>/dev/null

    wait "$auth_pid" 2>/dev/null
    rm -f "$log"

    local after; after=$(stat -c %Y "$tok" 2>/dev/null || echo 0)
    if [ "$after" != "$before" ]; then
        echo ""
        echo "✓ $label authorized!"
        return 0
    else
        echo ""
        echo "✗ $label authorization did not complete — run the script again to retry"
        return 1
    fi
}

# Clear port before each auth, then wait until it's actually free
# (fuser -k only sends the signal; the process needs a moment to release
# the socket, and binding immediately after can race and fail with
# "Address already in use")
wait_port_free() {
    fuser -k 8765/tcp 2>/dev/null || true
    for _ in $(seq 1 20); do
        ss -ltn 2>/dev/null | grep -q ':8765 ' || return 0
        sleep 0.2
    done
}

wait_port_free
auth_account "personal"

wait_port_free
auth_account "school"

echo ""
echo "══════════════════════════════════════"
echo "  Restarting QuickShell…"
echo "══════════════════════════════════════"
pkill qs 2>/dev/null || true
sleep 0.5
nohup qs -d -n >/dev/null 2>&1 &
disown
echo "QuickShell restarted. Calendar and tasks should now load."
