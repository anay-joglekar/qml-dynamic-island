#!/usr/bin/env python3
"""Parse all installed .desktop files and emit a JSON array of launchable apps."""
import os, json, re, glob

HOME = os.path.expanduser("~")

# ── Icon resolution ───────────────────────────────────────────────────────────
# Pre-resolve icon names to absolute file paths so QML never has to guess.
# Search order mirrors GTK / Rofi: Papirus SVG first (best coverage),
# then hicolor (system + flatpak exports), then pixmaps catch-all.

_ICON_SEARCHES = [
    # Papirus — extensive SVG set for packaged apps
    ("/usr/share/icons/Papirus/64x64/apps",      [".svg", ".png"]),
    ("/usr/share/icons/Papirus/128x128/apps",    [".svg", ".png"]),
    # Papirus non-apps categories (devices, mimetypes, etc. used by some .desktop files)
    ("/usr/share/icons/Papirus/64x64/devices",   [".svg", ".png"]),
    ("/usr/share/icons/Papirus/64x64/mimetypes", [".svg", ".png"]),
    ("/usr/share/icons/Papirus/64x64/places",    [".svg", ".png"]),
    ("/usr/share/icons/Papirus/64x64/status",    [".svg", ".png"]),
    # System hicolor scalable (flatpaks commonly ship SVGs here)
    ("/usr/share/icons/hicolor/scalable/apps", [".svg"]),
    # System hicolor raster — largest sizes first
    ("/usr/share/icons/hicolor/256x256/apps",  [".png"]),
    ("/usr/share/icons/hicolor/128x128/apps",  [".png"]),
    ("/usr/share/icons/hicolor/64x64/apps",    [".png", ".svg"]),
    ("/usr/share/icons/hicolor/48x48/apps",    [".png"]),
    # Flatpak system-wide icon exports
    ("/var/lib/flatpak/exports/share/icons/hicolor/512x512/apps",  [".png"]),
    ("/var/lib/flatpak/exports/share/icons/hicolor/256x256/apps",  [".png"]),
    ("/var/lib/flatpak/exports/share/icons/hicolor/128x128/apps",  [".png"]),
    ("/var/lib/flatpak/exports/share/icons/hicolor/scalable/apps", [".svg"]),
    # Flatpak per-user icon exports
    (f"{HOME}/.local/share/flatpak/exports/share/icons/hicolor/512x512/apps",  [".png"]),
    (f"{HOME}/.local/share/flatpak/exports/share/icons/hicolor/scalable/apps", [".svg"]),
    # User hicolor
    (f"{HOME}/.local/share/icons/hicolor/128x128/apps", [".png", ".svg"]),
    (f"{HOME}/.local/share/icons/hicolor/64x64/apps",   [".png", ".svg"]),
    # Pixmaps catch-all
    ("/usr/share/pixmaps", [".png", ".svg", ".xpm"]),
]

def find_icon(name):
    """Return absolute path for icon name, or empty string if not found."""
    if not name:
        return ""
    if os.path.isabs(name):
        return name if os.path.exists(name) else ""
    for dir_path, exts in _ICON_SEARCHES:
        for ext in exts:
            p = os.path.join(dir_path, name + ext)
            if os.path.exists(p):
                return p
    return ""

# ── Desktop file parser ───────────────────────────────────────────────────────

def parse_desktop(path):
    props = {}
    in_main = False
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.rstrip()
                if line == "[Desktop Entry]":
                    in_main = True
                elif line.startswith("["):
                    in_main = False
                elif in_main and "=" in line and not line.startswith("#"):
                    k, v = line.split("=", 1)
                    props[k.strip()] = v.strip()
    except Exception:
        return None

    if props.get("Type") != "Application":
        return None
    if props.get("NoDisplay", "").lower() == "true":
        return None
    if props.get("Hidden", "").lower() == "true":
        return None

    name = props.get("Name", "")
    exec_cmd = props.get("Exec", "")
    if not name or not exec_cmd:
        return None

    # Strip desktop entry field codes (%u %F %i etc.)
    exec_cmd = re.sub(r"\s*%[uUfFdDnNiIcCkvm]\b", "", exec_cmd).strip()
    # Drop env-var prefix wrappers (some flatpaks add these)
    if exec_cmd.startswith("env "):
        exec_cmd = exec_cmd[4:]

    icon_name = props.get("Icon", "")
    icon_path = find_icon(icon_name)

    return {
        "id":        os.path.basename(path)[:-len(".desktop")],
        "wmclass":   props.get("StartupWMClass", ""),
        "name":      name,
        "exec":      exec_cmd,
        # Resolved absolute path when found; bare name as QML fallback otherwise
        "icon":      icon_path or icon_name,
        "comment":   props.get("Comment", ""),
        "generic":   props.get("GenericName", ""),
        "categories":props.get("Categories", ""),
        "keywords":  props.get("Keywords", ""),
        "terminal":  props.get("Terminal", "false").lower() == "true",
    }

# ── Scan dirs ─────────────────────────────────────────────────────────────────
# System dirs first, then flatpak exports, then user dir last so user entries
# can override system ones (same key = basename of .desktop file).

dirs = [
    "/usr/share/applications",
    "/usr/local/share/applications",
    "/var/lib/flatpak/exports/share/applications",
    f"{HOME}/.local/share/flatpak/exports/share/applications",
    f"{HOME}/.local/share/applications",
]

apps = {}
for d in dirs:
    for path in sorted(glob.glob(os.path.join(d, "*.desktop"))):
        key = os.path.basename(path)
        app = parse_desktop(path)
        if app:
            apps[key] = app

result = sorted(apps.values(), key=lambda x: x["name"].lower())
print(json.dumps(result))
