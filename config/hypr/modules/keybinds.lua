-----------------------------
------ DEFAULT APPS ---------
-----------------------------

local apps = {
    terminal     = "kitty",
    fileManager  = "nautilus",
    browser      = "brave-guard",       -- gated: polkit face/password auth on cold launch
    editor       = "cursor",
    notes        = "obsidian",          -- gated: ~/.local/bin/obsidian wraps the real AppImage
    audioManager = "pavucontrol",
    calculator   = "gnome-calculator",
    taskManager  = "gnome-system-monitor",
}

local mainMod = "SUPER"

-- Sorting rule (the author, 2026-12-04): Super + key = the shell. Super + Ctrl + key = apps. Super + Shift + key = sub-items,
-- and shell things whose plain key is taken or that are used less. Alt combinations = tasks inside apps.

-----------------------------
------- WINDOW MANAGEMENT ---
-----------------------------

hl.bind(mainMod .. " + Q",
    hl.dsp.window.close())

hl.bind(mainMod .. " + F",
    hl.dsp.window.fullscreen())

hl.bind(mainMod .. " + T",
    hl.dsp.window.float({ action = "toggle" }))

hl.bind(mainMod .. " + M",
    hl.dsp.window.move({ workspace = "special:minimized" }))

hl.bind(mainMod .. " + SHIFT + M",
    hl.dsp.workspace.toggle_special("minimized"))

hl.bind(mainMod .. " + BACKSLASH",
    hl.dsp.layout("togglesplit"))

-----------------------------
----------- FOCUS -----------
-----------------------------

hl.bind(mainMod .. " + left",   hl.dsp.focus({ direction = "left"  }))
hl.bind(mainMod .. " + right",  hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",     hl.dsp.focus({ direction = "up"    }))
hl.bind(mainMod .. " + down",   hl.dsp.focus({ direction = "down"  }))

-----------------------------
------- MOUSE CONTROLS ------
-----------------------------

hl.bind(mainMod .. " + mouse:272",
    hl.dsp.window.drag(),   { mouse = true })

hl.bind(mainMod .. " + SHIFT + mouse:272",
    hl.dsp.window.resize(), { mouse = true })

-- Screen zoom — Super + Shift + scroll
local zoom = 1.0

local function setZoom(delta)
    zoom = math.max(1.0, math.min(3.0, zoom + delta))
    hl.config({
        cursor = {
            zoom_factor = zoom
        }
    })
end

hl.bind(mainMod .. " + SHIFT + mouse_up",
    function()
        setZoom(0.4)
    end)

hl.bind(mainMod .. " + SHIFT + mouse_down",
    function()
        setZoom(-0.4)
    end)

-- Reset zoom
hl.bind(mainMod .. " + SHIFT + Z",
    function()
        zoom = 1.0
        hl.config({
            cursor = {
                zoom_factor = 1.0
            }
        })
    end)

-----------------------------
------- SCREEN ZOOM ---------
-----------------------------

-- Trackpad: Super + Shift + pinch
-- Pinch outward  -> zoom in
-- Pinch inward   -> zoom out
-- Zoom follows the gesture continuously

hl.gesture({
    fingers = 2,
    direction = "pinchout",
    mods = "SUPER SHIFT",
    action = "cursorZoom",
    zoom_level = "1",
    mode = "live",
})

hl.gesture({
    fingers = 2,
    direction = "pinchin",
    mods = "SUPER SHIFT",
    action = "cursorZoom",
    zoom_level = "1",
    mode = "live",
})

-----------------------------
------- WORKSPACES ----------
-----------------------------

-- straight workspace switch — used to route through "qs ipc call bar mod N"
-- for context-sensitive action-center nav; that context (BarState.qml) is
-- gone, so this is now just hl.dsp.focus directly, same as 10 already was.
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,
        hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key,
        hl.dsp.window.move({ workspace = i }))
end

hl.bind(mainMod .. " + TAB",
    hl.dsp.focus({ workspace = "e+1" }))

hl.bind(mainMod .. " + SHIFT + TAB",
    hl.dsp.focus({ workspace = "e-1" }))

hl.bind(mainMod .. " + mouse_down",
    hl.dsp.focus({ workspace = "e+1" }))

hl.bind(mainMod .. " + mouse_up",
    hl.dsp.focus({ workspace = "e-1" }))

-----------------------------
------- SHELL & BAR ---------
-----------------------------

hl.bind(mainMod .. " + L",
    hl.dsp.global("hyprshell:lock"))   -- the veil sweeps in at once, then the lock engages (hypridle keeps the immediate `lock`)

-- Keep unlocked, on / off: the idle timer does not lock while it is on
hl.bind(mainMod .. " + SHIFT + L",
    hl.dsp.exec_cmd("qs ipc call keepunlocked toggle"))

hl.bind(mainMod .. " + SPACE",
    hl.dsp.exec_cmd("qs ipc call launcher toggle"))

-- Super+A — expand / collapse the notch.
hl.bind(mainMod .. " + A",
    hl.dsp.exec_cmd("qs ipc call island expand"))

-- Super+Shift+A — alarms, the timer panel's second page (island/AlarmView.qml).
hl.bind(mainMod .. " + SHIFT + A",
    hl.dsp.exec_cmd("qs ipc call alarm toggle"))

-- Super+B — swap the base notch's clock for a battery meter
-- (icon + percentage). Session toggle, not persisted. Was Super+Z.
-- Desktop only — while locked, Z is handled directly inside
-- lock/Lock.qml's lockKeys (same IslandState.baseBattery underneath), not
-- through this bind (the lock screen's own key is still Z). Ordinary keys aren't guaranteed to reach a
-- compositor-level shortcut ahead of the focused session-lock client the
-- way hardware media keys are, so `{locked=true}` here couldn't be trusted
-- — see lockKeys' own comment in Lock.qml.
hl.bind(mainMod .. " + B",
    hl.dsp.exec_cmd("qs ipc call island battery"))

-- Super+W — per-monitor workspace glance (each screen's own current
-- workspace: app icon + number, island/Island.qml's wsGlanceHost).
-- Desktop only — while locked, W is handled directly inside lock/Lock.qml's
-- lockKeys (same WorkspaceState.open underneath). See the Super+B note above.
hl.bind(mainMod .. " + W",
    hl.dsp.exec_cmd("qs ipc call island workspaces"))

-- Super+Shift+W — full all-workspaces overview (every occupied workspace,
-- click to jump — island/WorkspaceTabs.qml). Desktop only, no lock-screen
-- equivalent (unlike Super+W above).
hl.bind(mainMod .. " + SHIFT + W",
    hl.dsp.exec_cmd("qs ipc call island workspacesOverview"))

-- Super+Shift+D / Super+Alt+D — freed. Used to disperse the old bar's
-- pills and cycle battery/clock expansion levels; all of that lived in
-- BarState.qml (deleted 2026-09-12) and had no home in the island redesign.

-- Super+P — media player.
hl.bind(mainMod .. " + P",
    hl.dsp.exec_cmd("qs ipc call bar media"))

-- Super+Shift+H — hide / unhide the top widget (seeps into the bezel).
hl.bind(mainMod .. " + SHIFT + H",
    hl.dsp.exec_cmd("qs ipc call island hide"))

-- Show desktop — workspace 10 is kept permanently empty for this.
hl.bind(mainMod .. " + D",
    hl.dsp.focus({ workspace = 10 }))

-- Every exit bind in a submap gets this: run the command AND force the
-- Hyprland-level reset directly, rather than relying only on QuickShell's own
-- submap-reset round trip (hyprctl dispatch from BarState.qml/MediaState.qml).
-- That round trip can fail to land — exactly what left Super+A's old submap
-- stuck with no way out.
local function exec_then_reset(cmd)
    return function()
        hl.dispatch(hl.dsp.exec_cmd(cmd))
        hl.dispatch(hl.dsp.submap("reset"))
    end
end

-- Media player modal controls.
-- Super+P pins the player open (even with nothing playing) and enters this submap.
-- Space = play/pause · J / L = previous / next track · Left / Right = previous / next source
-- (browser, app, KDE Connect: no-op with one or none) · Up = the left corner button (shuffle, or
-- Picture-in-Picture for a browser) · Down = the right one (the output list) · with the output list
-- open, Up / Down move through the devices and Enter picks one · Alt+Shift+C = copy the link.
-- Each key is a global shortcut handled by MediaState.qml, so it acts on the source the
-- player shows (plain `playerctl` acted on the first player it found).
-- Super+P exits (unpins + resets submap).
hl.define_submap("mediaplayer", function()
    hl.bind("space", hl.dsp.global("hyprshell:media_playpause"))
    hl.bind("j",      hl.dsp.global("hyprshell:media_prev"))
    hl.bind("l",      hl.dsp.global("hyprshell:media_next"))
    hl.bind("left",   hl.dsp.global("hyprshell:media_source_prev"))
    hl.bind("right",  hl.dsp.global("hyprshell:media_source_next"))
    hl.bind("Tab",         hl.dsp.global("hyprshell:media_tab"))
    hl.bind("SHIFT + Tab", hl.dsp.global("hyprshell:media_backtab"))
    hl.bind("up",     hl.dsp.global("hyprshell:media_up"))
    hl.bind("down",   hl.dsp.global("hyprshell:media_down"))
    hl.bind("Return", hl.dsp.global("hyprshell:media_confirm"))
    hl.bind(mainMod .. " + P", exec_then_reset("qs ipc call bar media"))
end)

-- Power menu letter shortcuts. Super+K (below, outside any submap) opens the
-- island "power" mode; PowerState.qml's onOpenChanged reactively enters this
-- submap in lockstep (same pattern as mediaplayer/MediaState above), so it
-- resets correctly no matter how the menu closes (a letter here, Super+K
-- again, or click-away/Esc on the island's scrim).
-- L = lock · S = sleep · R = reboot · U = shutdown.
hl.define_submap("powermenu", function()
    hl.bind("l", exec_then_reset("qs ipc call power lock"))
    hl.bind("s", exec_then_reset("qs ipc call power sleep"))
    -- restart and power off ask first: the letter again (or Enter) does it, so the submap stays
    hl.bind("r", hl.dsp.exec_cmd("qs ipc call power ask reboot"))
    hl.bind("u", hl.dsp.exec_cmd("qs ipc call power ask shutdown"))
    hl.bind(mainMod .. " + K", exec_then_reset("qs ipc call power toggle"))
    hl.bind(mainMod .. " + X", exec_then_reset("qs ipc call power toggle"))
end)

-----------------------------
------- APPS (HIGH FREQ) ----
-----------------------------

hl.bind(mainMod .. " + RETURN",
    hl.dsp.exec_cmd(apps.terminal))

-- Super+C — the island's own month calendar (island/CalendarView.qml,
-- drills into the weather panel). Replaces the old Google-synced
-- LeftCenter/control/Calendar.qml panel, deleted 2026-09-12 — this new one
-- is view-only, no event/task data, until that gets rebuilt properly.
hl.bind(mainMod .. " + C",
    hl.dsp.exec_cmd("qs ipc call island calendar"))

-- Super+Shift+T — Google Tasks list (island "tasks" mode, island/TasksView.qml).
hl.bind(mainMod .. " + SHIFT + T",
    hl.dsp.exec_cmd("qs ipc call tasks toggle"))

-- Super+V — clipboard history mode in launcher.
hl.bind(mainMod .. " + V",
    hl.dsp.exec_cmd("qs ipc call launcher clip"))

-- Super+E — file mode in launcher: the folder tree and file search.
hl.bind(mainMod .. " + E",
    hl.dsp.exec_cmd("qs ipc call launcher files"))

-- Super+N — quick note: the search's write mode, saved into notes/06-quick-notes.
hl.bind(mainMod .. " + N",
    hl.dsp.exec_cmd("qs ipc call launcher showWrite"))

-- Super+Shift+P — wallpaper-panel (the search's wallpaper carousel).
hl.bind(mainMod .. " + SHIFT + P",
    hl.dsp.exec_cmd("qs ipc call launcher wallpaper"))

-- Super+H — Handy dictation: press to start, press again to stop + transcribe
-- (Handy runs in the tray from autostart; this just signals that instance).
-- Was the ChatGPT webapp: brave-guard --app=https://chatgpt.com
hl.bind(mainMod .. " + H",
    hl.dsp.exec_cmd("handy --toggle-transcription"))

-- Super+Shift+N — notification center (past notifications, island "notifs" mode).
hl.bind(mainMod .. " + SHIFT + N",
    hl.dsp.exec_cmd("qs ipc call notifcenter toggle"))

-- Super+Backspace — dismiss the notification toast on screen, flash or persistent (critical).
-- Press again for the next queued one. Dismissed ones go to the Super+Shift+N history.
hl.bind(mainMod .. " + BACKSPACE",
    hl.dsp.exec_cmd("qs ipc call notifs dismiss"))

-- Super+Shift+F — file operations: the notch takes the files on the clipboard onto the shelf and lists them
-- (copy them first, e.g. Ctrl+C in a file manager). Esc (or opening another panel) closes it. The network glance that had this key
-- is still there as `qs ipc call net toggle`; its icons are also in the Super+A panel.
hl.bind(mainMod .. " + SHIFT + F",
    hl.dsp.exec_cmd("qs ipc call shelf toggle"))

-- Super+Shift+C — timer (island "timer" mode: dial, Start Timer; the notch shows a chip while it runs).
hl.bind(mainMod .. " + SHIFT + C",
    hl.dsp.exec_cmd("qs ipc call timer toggle"))

-- Super+X / Super+K — power menu (island "power" mode: Lock/Sleep/Reboot/Shutdown).
hl.bind(mainMod .. " + X",
    hl.dsp.exec_cmd("qs ipc call power toggle"))
hl.bind(mainMod .. " + K",
    hl.dsp.exec_cmd("qs ipc call power toggle"))

-----------------------------
------- APPS (LOW FREQ) -----
-----------------------------

hl.bind("CTRL + " .. mainMod .. " + B",
    hl.dsp.exec_cmd(apps.browser))

hl.bind("CTRL + " .. mainMod .. " + E",
    hl.dsp.exec_cmd(apps.fileManager))

hl.bind("CTRL + " .. mainMod .. " + N",
    hl.dsp.exec_cmd(apps.notes))

hl.bind("CTRL + " .. mainMod .. " + X",
    hl.dsp.exec_cmd(apps.editor))

hl.bind("CTRL + " .. mainMod .. " + V",
    hl.dsp.exec_cmd(apps.audioManager))

hl.bind("CTRL + " .. mainMod .. " + P",
    hl.dsp.exec_cmd("wdisplays"))

hl.bind("CTRL + " .. mainMod .. " + DELETE",
    hl.dsp.exec_cmd(apps.taskManager))

-- Double-tap Left Ctrl (alone) — locate the cursor (highlight animation).
-- Release bind on Control_L; the required mod must name the same key
-- (CTRL + Control_L) or Hyprland won't reliably fire it — a blank-mod
-- bare-key release bind is a known no-op (hyprwm/Hyprland#6946).
-- The script itself detects the double-tap timing.
hl.bind("CTRL + Control_L",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/doubletap-ctrl.sh"),
    { release = true })

-----------------------------
------- SCREENSHOTS ---------
-----------------------------

-- Full screen → clipboard
hl.bind("Print",
    hl.dsp.exec_cmd("hyprshot -m output --raw | wl-copy"))

-- Region → clipboard
hl.bind("CTRL + SHIFT + S",
    hl.dsp.exec_cmd("hyprshot -m region --raw | wl-copy"))

-- Region → satty editor
hl.bind(mainMod .. " + S",
    hl.dsp.exec_cmd("hyprshot -m region --raw | tee >(wl-copy) | satty --filename - --copy-command wl-copy"))

-- OCR — select region, result copied to clipboard
hl.bind(mainMod .. " + O",
    hl.dsp.exec_cmd("apexshot capture area"))

-- Super+G — select region, OCR it, read it aloud (Piper)
hl.bind(mainMod .. " + G",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/screen-read.sh"))

-- Super+J — stop reading
hl.bind(mainMod .. " + J",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/screen-read-stop.sh"))

-- Super+Shift+G / Super+Ctrl+G — screen-read speech faster / slower
hl.bind(mainMod .. " + SHIFT + G",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/screen-read-speed.sh up"))
hl.bind(mainMod .. " + CTRL + G",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/screen-read-speed.sh down"))

-----------------------------
------- MEDIA CONTROLS ------
-----------------------------

hl.bind("XF86AudioRaiseVolume",
    hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ ; qs ipc call osd vol up"),
    { locked = true, repeating = true })

hl.bind("XF86AudioLowerVolume",
    hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- ; qs ipc call osd vol down"),
    { locked = true, repeating = true })

hl.bind("XF86AudioMute",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
    { locked = true })

hl.bind("XF86AudioMicMute",
    hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
    { locked = true })

hl.bind("XF86MonBrightnessUp",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/brightness.sh up"),
    { locked = true, repeating = true })

hl.bind("XF86MonBrightnessDown",
    hl.dsp.exec_cmd("~/.config/hypr/scripts/brightness.sh down"),
    { locked = true, repeating = true })

hl.bind("XF86KbdBrightnessUp",
    hl.dsp.exec_cmd("brightnessctl --device='asus::kbd_backlight' set +1"),
    { locked = true, repeating = true })

hl.bind("XF86KbdBrightnessDown",
    hl.dsp.exec_cmd("brightnessctl --device='asus::kbd_backlight' set 1-"),
    { locked = true, repeating = true })

hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),        { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"),  { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"),  { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),    { locked = true })
