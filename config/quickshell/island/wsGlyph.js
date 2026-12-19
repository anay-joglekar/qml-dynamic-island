.pragma library

// App class/title -> Nerd-Font glyph codepoint (number) or image-icon slug
// (string). Shared by island/WorkspaceRow.qml (compact notch/pill indicator)
// and island/WorkspaceTabs.qml (the Super+W stadium content). Ported
// verbatim from bar/Workspaces.qml's old-build glyphFor().
function glyphFor(cls, title) {
    var c = String(cls || "").toLowerCase();
    var t = String(title || "").toLowerCase();
    function h(s, k) { return s.indexOf(k) >= 0; }
    if (h(c, "brave") || h(c, "chrome") || h(c, "chromium")) {
        if (h(t, "whatsapp"))  return 0xF232;
        if (h(t, "instagram")) return 0xF16D;
        if (h(t, "youtube"))   return 0xF05C3;
        if (h(t, "messages"))  return 0xF086;
        if (h(t, "canvas"))    return 0xF0474;
        if (h(t, "drive"))     return 0xE246;
        if (h(t, "calendar"))  return 0xF272;
        if (h(t, "weather"))   return 0xF0592;
        if (h(t, "stremio"))   return 0xF170F;
        if (h(t, "spotify"))   return 0xF1BC;
        if (h(t, "twitch"))    return 0xF1E8;
        if (h(t, "snapchat"))  return 0xF2AB;
        if (h(t, "amazon"))    return 0xF270;
        if (h(t, "maps"))      return 0xF05F5;
        if (h(t, "github"))    return 0xe709;
        if (h(t, "claude"))    return "claude";
        if (h(t, "chatgpt"))   return "chatgpt";
        if (h(t, "password"))  return 0xF0306;
        return 0xF9101;
    }
    if (h(c, "code") || h(c, "cursor") || h(c, "zed") || h(c, "vscodium")) return 0xE8DA;
    if (h(c, "whatsapp"))  return 0xF232;
    if (h(c, "instagram")) return 0xF16D;
    if (h(c, "snapchat"))  return 0xF2AB;
    if (h(c, "amazon"))    return 0xF270;
    if (h(c, "scrcpy"))    return 0xED08;
    if (h(c, "spotify"))   return 0xF1BC;
    if (h(c, "stremio"))   return 0xF170F;
    if (h(c, "obsidian"))  return "obsidian";
    if (h(c, "twitch"))    return 0xF1E8;
    if (h(c, "word") || h(c, "winword") || h(c, "office")) return 0xF1392;
    if (h(c, "nautilus") || h(c, "dolphin") || h(c, "thunar") || h(c, "nemo") || h(c, "files") || h(c, "pcmanfm")) return 0xF07B;
    if (h(c, "blueman") || h(c, "bluetooth") || h(c, "overskride")) return 0xF293;
    if (h(c, "settings") || h(c, "control-center") || h(c, "systemsettings") || h(c, "disk") || h(c, "gparted")) return 0xF013;
    if (h(c, "evince") || h(c, "okular") || h(c, "zathura") || h(c, "papers") || h(c, "xreader") || h(c, "pdf")) return 0xE67D;
    if (h(c, "loupe") || h(c, "eog") || h(c, "gwenview") || h(c, "imv") || h(c, "mpv") || h(c, "vlc") || h(c, "totem") || h(c, "viewer")) return 0xEFAB;
    if (h(c, "bitwarden") || h(c, "keepass") || h(c, "1password") || h(c, "proton-pass") || h(c, "passwords")) return 0xF08AC;
    if (h(c, "github"))                     return 0xe709;
    if (h(c, "claude"))                     return "claude";
    if (h(c, "chatgpt") || h(c, "openai"))  return "chatgpt";
    if (h(c, "weather")) return 0xF0592;
    if (h(c, "calendar")) return 0xF272;
    if (h(c, "piper") || h(c, "libratbag") || h(c, "mouse")) return 0xF037D;
    if (h(c, "youtube")) return 0xF05C3;
    if (h(c, "btop") || h(c, "htop") || h(c, "system-monitor") || h(c, "systemmonitor") || h(c, "mission-center") || h(c, "resources")) return 0xF4BC;
    if (h(c, "gedit") || h(c, "text-editor") || h(c, "mousepad") || h(c, "kate") || h(c, "micro") || h(c, "nano")) return 0xF11E7;
    if (h(c, "drive")) return 0xE246;
    if (h(c, "canvas")) return 0xF0474;
    if (h(c, "kitty") || h(c, "alacritty") || h(c, "foot") || h(c, "wezterm") || h(c, "konsole") || h(c, "term")) return 0xE795;
    return 0xF2D0;
}
