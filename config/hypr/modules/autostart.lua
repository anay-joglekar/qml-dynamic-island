-------------------
---- AUTOSTART ----
-------------------

-- See https://wiki.hypr.land/Configuring/Basics/Autostart/

-- Autostart necessary processes (like notifications daemons, status bars, etc.)
-- Or execute your favorite apps at launch like this:
--
hl.on("hyprland.start", function ()
   hl.exec_cmd("awww-daemon")
   -- Restore last wallpaper chosen in the QuickShell theme panel
   hl.exec_cmd("sh -c 'sleep 1 && f=$(cat ~/.config/quickshell/wallpaper-prefs.txt 2>/dev/null) && [ -f \"$f\" ] && awww img \"$f\" --transition-type none'")
   hl.exec_cmd("qs -d -n")                  -- QuickShell: bar, notifications, OSD, lock (replaces waybar + swaync)
   hl.exec_cmd("hypridle")                  -- idle timeout lock + before-sleep lock
   hl.exec_cmd("apexshot daemon")           -- screenshot/OCR/recording daemon (D-Bus IPC for recording-control)
   hl.exec_cmd("wl-paste --type text --watch cliphist store")
   hl.exec_cmd("wl-paste --type image --watch cliphist store")
   hl.exec_cmd("blueman-applet")
   hl.exec_cmd("mpris-proxy")               -- Bluetooth earbud gestures
   hl.exec_cmd("handy --start-hidden")      -- speech-to-text, tray only; Super+H toggles dictation
   -- Trackpad gestures are native Hyprland now (modules/gestures.lua) — Fusuma removed.
end)