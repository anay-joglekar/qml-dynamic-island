--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- and https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/

-- Example window rules that are useful

hl.window_rule({
    name = "chatgpt-webapp-float",

    match = {
        class = "brave-chatgpt.com__-Default",
    },

    float = true,
    -- move = { 499, 730 },
    move = { 500, 720 },
    size = { 433, 162 },
})

hl.window_rule({
    -- Ignore maximize requests from all apps. You'll probably like this.
    name           = "suppress-maximize-events",
    match          = { class = ".*" },

    suppress_event = "maximize",
})

hl.window_rule({
    name  = "satty-floating",
    match = {
        class = "com.gabm.satty",
    },

    float = true,

    size = { 800, 600 },
})

hl.window_rule({
    match = {
        class = "swayimg",
    },

    float = true,
    center = true,
    size = { (1920/2.2), (1080/2.2) },
})

hl.window_rule({
    name  = "satty-center",
    match = {
        class = "com.gabm.satty",
    },

    center = true,

    size = { 1100, 720 },

})

hl.window_rule({
    name  = "scrcpy-phone-mirror",
    match = { class = "scrcpy" },

    float = true,
    size  = { 358, 790 },
    move  = { 71, 68 },
})

hl.window_rule({
    -- Fix some dragging issues with XWayland
    name     = "fix-xwayland-drags",
    match    = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

hl.layer_rule({
    -- Make the layer shell panel on the bottom layer, so it doesn't get in the way of floating windows.
    name = "notification-animations",
    match = { namespace = "swanc-control-center" },
    animation = "slide-top",
})


-- Acrylic glass for the QuickShell control center (translucent panel + Hyprland blur)
hl.layer_rule({
    name = "qs-control-blur",
    match = { namespace = "qs-control" },
    blur = true,
})
hl.layer_rule({
    name = "qs-control-ignorealpha",
    match = { namespace = "qs-control" },
    ignore_alpha = 0.3,
})

-- Liquid-glass Control Center sample (translucent panel + Hyprland blur)
hl.layer_rule({
    name = "qs-glass-blur",
    match = { namespace = "qs-glass-demo" },
    blur = true,
})
hl.layer_rule({
    name = "qs-glass-ignorealpha",
    match = { namespace = "qs-glass-demo" },
    ignore_alpha = 0.1,
})

-- Terminal touchpad scroll: full-screen apps (Claude Code) grab the mouse, so kitty's own multiplier
-- does nothing there and only this factor counts. It replaces input.touchpad.scroll_factor for these windows.
hl.window_rule({
    match = { class = "^(kitty|sys-audit)$" },
    scroll_touchpad = 0.8,
})
