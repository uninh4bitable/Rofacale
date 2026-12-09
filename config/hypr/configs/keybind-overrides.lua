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
        hl.exec_cmd("legcord-bin")
    end

    hl.dispatch(hl.dsp.workspace.toggle_special("legcord"))
end)

-- TIDAL: Super + Z
hl.bind("SUPER + Z", function()
    local w = hl.get_window("class:tidal-hifi")

    if w then
        hl.dispatch(hl.dsp.window.move({
            workspace = "special:tidal",
            window = "class:tidal-hifi"
        }))
    else
        hl.exec_cmd("tidal-hifi")
    end

    hl.dispatch(hl.dsp.workspace.toggle_special("tidal"))
end)

-- Zen Browser: Super + Q
hl.bind("SUPER + Q", hl.dsp.exec_cmd("zen-browser"))
