-----------------------------
------- GESTURES ------------
-----------------------------

-- Native Hyprland trackpad gestures (Lua, since 0.55) — replaces Fusuma
-- entirely. Fusuma could only fire once per completed gesture; these use
-- Hyprland's live start/update/finish callbacks to react continuously to
-- the swipe, and the "workspace" action gets Hyprland's built-in 1:1
-- follow-the-finger animation for free.
--
-- SENSITIVITY: VOLUME_SENSITIVITY / BRIGHTNESS_SENSITIVITY below are the
-- knobs — they're the percent changed per pixel of vertical swipe motion
-- per update tick. Smaller = less sensitive (more swipe needed for the same
-- change). Lowered from the initial 0.25 default per feedback that it felt
-- too fast/twitchy.

-- 3-finger left/right → workspace switch, 1:1 with the swipe.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- 3-finger up/down → volume, scaling with how far you've swiped.
local VOLUME_SENSITIVITY = 0.12
local function volume_gesture(deltaY)
    local change = -VOLUME_SENSITIVITY * deltaY   -- swipe up (negative delta.y) → louder
    local pct = math.floor(math.abs(change) + 0.5)
    if pct < 1 then return end
    if change > 0 then
        hl.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ " .. pct .. "%+ ; qs ipc call osd vol up")
    else
        hl.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ " .. pct .. "%- ; qs ipc call osd vol down")
    end
end
hl.gesture({
    fingers = 3,
    direction = "vertical",
    action = {
        start  = function(e) volume_gesture(e.delta.y) end,
        update = function(e) volume_gesture(e.delta.y) end,
    }
})

-- 4-finger up/down → brightness, same live-scaling pattern as volume.
local BRIGHTNESS_SENSITIVITY = 0.12
local function brightness_gesture(deltaY)
    local change = -BRIGHTNESS_SENSITIVITY * deltaY
    local pct = math.floor(math.abs(change) + 0.5)
    if pct < 1 then return end
    if change > 0 then
        hl.exec_cmd("brightnessctl -c backlight set " .. pct .. "%+ ; qs ipc call osd bri up")
    else
        hl.exec_cmd("brightnessctl -c backlight set " .. pct .. "%- ; qs ipc call osd bri down")
    end
end
hl.gesture({
    fingers = 4,
    direction = "vertical",
    action = {
        start  = function(e) brightness_gesture(e.delta.y) end,
        update = function(e) brightness_gesture(e.delta.y) end,
    }
})

-- 4-finger right → wallpaper picker (real replacement: Super+P's launcher
-- mode). 4-finger left used to open a "hub" launcher that had no island
-- replacement and pointed at ~/.config/rofi/, deleted along with the old
-- Rofi launcher layer years ago — this gesture has been silently broken
-- ever since (flagged since the very first Phase 0 review, never fixed
-- until now). Freed rather than replaced; nothing to point it at.
hl.gesture({ fingers = 4, direction = "right",
    action = function() hl.exec_cmd("qs ipc call launcher wallpaper") end })
