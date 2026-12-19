------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- Explicit positions so logical layout matches the physical desk: the BenQ
-- (DP-2) sits to the author's left, the laptop panel (eDP-1) to its right — the
-- opposite of what "auto" picked, which put eDP-1 left/DP-2 right and made
-- the cursor cross monitor edges backwards.
hl.monitor({
    output   = "DP-2",
    mode     = "preferred",
    position = "0x0",
    scale    = "auto",
})
hl.monitor({
    output   = "eDP-1",
    mode     = "preferred",
    position = "1920x0",
    scale    = "auto",
})
-- Fallback for any other/future output (e.g. laptop-only when DP-2 unplugged).
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})
