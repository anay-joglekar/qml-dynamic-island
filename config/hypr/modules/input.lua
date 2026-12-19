---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,

        sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

        touchpad = {
            natural_scroll = true,
            scroll_factor = 0.07,
        },
    },
})

-- Gestures: native Hyprland (modules/gestures.lua) — 3-finger workspace L/R +
-- volume U/D, 4-finger brightness U/D + hub/wallpaper L/R.
-- Fusuma has been removed (it conflicted with hl.gesture and shifted finger
-- count by +1 when both were listening at once — don't reintroduce it
-- alongside hl.gesture without expecting that same conflict back).

-- Example per-device config
-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Devices/ for more
hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.5,
})