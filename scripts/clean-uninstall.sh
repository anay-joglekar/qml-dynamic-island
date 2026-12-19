#!/usr/bin/env bash
# clean-uninstall.sh <AppName> <ExecBinary>
# Finds the pacman package, shows what will be removed (deps + orphans), confirms, then wipes.

APP_NAME="${1:-}"
EXEC_BIN="${2:-}"

HR="────────────────────────────────────────────────"

echo ""
echo "  Clean Uninstall"
echo "  $HR"
echo "  App   : $APP_NAME"
[ -n "$EXEC_BIN" ] && echo "  Binary: $EXEC_BIN"
echo ""

# ── Package detection ──────────────────────────────────────────────────────
PKG=""

# 1. Owner lookup by binary path (most reliable)
if [ -n "$EXEC_BIN" ]; then
    PKG=$(pacman -Qqo "$(command -v "$EXEC_BIN" 2>/dev/null)" 2>/dev/null | head -1)
fi

# 2. Exact name match (lowercase)
if [ -z "$PKG" ] && [ -n "$APP_NAME" ]; then
    LOWER=$(echo "$APP_NAME" | tr '[:upper:]' '[:lower:]')
    PKG=$(pacman -Qq "$LOWER" 2>/dev/null | head -1)
fi

# 3. Fuzzy name search
if [ -z "$PKG" ] && [ -n "$APP_NAME" ]; then
    LOWER=$(echo "$APP_NAME" | tr '[:upper:]' '[:lower:]')
    PKG=$(pacman -Qq 2>/dev/null | grep -i "^${LOWER}" | head -1)
    [ -z "$PKG" ] && PKG=$(pacman -Qq 2>/dev/null | grep -i "${LOWER}" | head -1)
fi

# 4. Manual fallback
if [ -z "$PKG" ]; then
    echo "  Could not detect package automatically."
    echo ""
    printf "  Enter package name (Enter to cancel): "
    read -r PKG
    if [ -z "$PKG" ]; then
        echo ""
        echo "  Cancelled."
        echo ""
        read -rp "  Press Enter to close… " _
        exit 0
    fi
fi

# Verify the package actually exists
if ! pacman -Qi "$PKG" &>/dev/null; then
    echo "  Package '$PKG' is not installed."
    echo ""
    printf "  Enter correct package name (Enter to cancel): "
    read -r PKG
    if [ -z "$PKG" ] || ! pacman -Qi "$PKG" &>/dev/null; then
        echo ""
        echo "  Cancelled."
        echo ""
        read -rp "  Press Enter to close… " _
        exit 0
    fi
fi

# ── Preview ────────────────────────────────────────────────────────────────
echo "  Package: $PKG"
echo ""
echo "  Packages to remove (with unused dependencies):"
echo ""
pacman -Rns --print "$PKG" 2>/dev/null | sed 's/^/    /' \
    || echo "    (preview unavailable — check manually)"
echo ""

ORPHANS=$(pacman -Qtdq 2>/dev/null)
if [ -n "$ORPHANS" ]; then
    ORPHAN_COUNT=$(echo "$ORPHANS" | wc -l)
    echo "  Orphaned packages that will also be cleaned ($ORPHAN_COUNT):"
    echo "$ORPHANS" | sed 's/^/    /'
    echo ""
fi

# ── Confirm ────────────────────────────────────────────────────────────────
printf "  Remove $PKG and clean all orphans? [y/N] "
read -r CONFIRM
echo ""

if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    echo "  Cancelled."
    echo ""
    read -rp "  Press Enter to close… " _
    exit 0
fi

# ── Uninstall ──────────────────────────────────────────────────────────────
echo "  $HR"
echo "  Removing $PKG…"
echo ""
sudo pacman -Rns "$PKG"
PACMAN_EXIT=$?

if [ $PACMAN_EXIT -ne 0 ]; then
    echo ""
    echo "  pacman exited with error $PACMAN_EXIT."
    echo ""
    read -rp "  Press Enter to close… " _
    exit $PACMAN_EXIT
fi

# Clean orphans produced by the removal
ORPHANS=$(pacman -Qtdq 2>/dev/null)
if [ -n "$ORPHANS" ]; then
    echo ""
    echo "  Cleaning orphaned packages…"
    echo ""
    echo "$ORPHANS" | sudo pacman -Rns -
fi

echo ""
echo "  $HR"
echo "  Done. $PKG and its unique dependencies have been removed."
echo ""
read -rp "  Press Enter to close… " _
