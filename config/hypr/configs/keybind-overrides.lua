-- Remove existing binds
hl.unbind("SUPER + B")
hl.unbind("SUPER + Q")
hl.unbind("SUPER + D")
hl.unbind("SUPER + Z")

-- Legcord: Super + D
hl.bind("SUPER + D", function()
    local w = hl.get_window("class:legcord")

    if w then
        hl.dispatch(hl.dsp.window.move({
            workspace = "special:legcord",
            window = "class:legcord"
        }))
    else
        -- Same launch as the autostart; the package's command is `legcord`, not `legcord-bin`.
        hl.exec_cmd("legcord --ozone-platform=wayland")
    end

    hl.dispatch(hl.dsp.workspace.toggle_special("legcord"))
end)

-- SONE (TIDAL): Super + Z
hl.bind("SUPER + Z", function()
    local w = hl.get_window("class:sone")

    if w then
        hl.dispatch(hl.dsp.window.move({
            workspace = "special:sone",
            window = "class:sone"
        }))
    else
        hl.exec_cmd("sone")
    end

    hl.dispatch(hl.dsp.workspace.toggle_special("sone"))
end)

-- Zen Browser: Super + Q
hl.bind("SUPER + Q", hl.dsp.exec_cmd("zen-browser"))
