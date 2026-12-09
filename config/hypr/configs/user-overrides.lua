-- Machine-specific settings (GPU environment, monitors) live in configs/local.lua.
-- It is generated per machine by the dotfiles installer (scripts/hw/gen-hypr-local.sh)
-- and never committed. A missing file is fine: Hyprland then uses its defaults.
do
    local localConfig = MUGEN_CONFIG_HOME .. "/hypr/configs/local.lua"
    local fh = io.open(localConfig, "r")
    if fh then
        fh:close()
        local ok, err = pcall(dofile, localConfig)
        if not ok then
            hl.exec_cmd("notify-send 'Hyprland' 'configs/local.lua failed: " .. tostring(err):gsub("'", "") .. "'")
        end
    end
end

-- Cursor: only when the theme is installed, so other machines keep their default.
do
    local name, size = "hand-of-evil", "40"
    local home = os.getenv("HOME") or ""
    local dataHome = os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")
    for _, dir in ipairs({ dataHome .. "/icons", home .. "/.icons", "/usr/share/icons" }) do
        local fh = io.open(dir .. "/" .. name .. "/index.theme", "r")
        if fh then
            fh:close()
            hl.env("XCURSOR_THEME", name)
            hl.env("XCURSOR_SIZE", size)
            hl.config({ cursor = { enable_hyprcursor = false } })
            break
        end
    end
end

-- Legcord
hl.window_rule({
    name = "Legcord scratchpad",
    match = { class = "legcord" },
    workspace = "special:legcord silent",
    float = true,
    size = { 1140, 750 },
    center = true,
})

-- TIDAL
hl.window_rule({
    name = "TIDAL scratchpad",
    match = { class = "tidal-hifi" },
    workspace = "special:tidal silent",
    float = true,
    size = { 924, 693 },
    center = true,
})

-- AUTOSTART
hl.on("hyprland.start", function()
    hl.exec_cmd("legcord --disable-gpu --ozone-platform=wayland")
end)

hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c 'dbus-update-activation-environment --systemd HYPRLAND_INSTANCE_SIGNATURE && hyprshade auto'")
end)

-- Keep blur behind the bar, but exclude the low-coverage pixels along its animated edge.
hl.layer_rule({
    name = "mugen-shell-blur-edge",
    match = { namespace = "^quickshell$" },
    blur = true,
    ignore_alpha = 0.12,
})

hl.config({ decoration = { active_opacity = 0.70, inactive_opacity = 0.70 } })
hl.bind("SUPER + G", hl.dsp.exec_cmd("bash " .. MUGEN_CONFIG_HOME .. "/quickshell/mugen-shell/scripts/game-mode.sh"))

-- Apply the temporary game preset after the user's normal settings.
local runtime = os.getenv("XDG_RUNTIME_DIR")
local gameMode = runtime and io.open(runtime .. "/mugen-game-mode", "r")
if gameMode then
    local enabled = gameMode:read("*l") == "on"
    gameMode:close()
    if enabled then
        hl.config({
            animations = { enabled = false },
            decoration = { blur = { enabled = false }, shadow = { enabled = false } },
        })
    end
end

-- Thunar and the screen-share picker paint the shell's glass themselves (scripts/apply-app-theme.py):
-- their background already carries the bar's alpha, so the global window opacity would only fade their text.
hl.window_rule({ name = "mugen-glass-thunar", match = { class = "^(thunar)$" }, opacity = "1.0 override 1.0 override" })
hl.window_rule({ name = "mugen-glass-share-picker", match = { class = "^(hyprland-share-picker)$" }, opacity = "1.0 override 1.0 override" })
hl.window_rule({ name = "mugen-glass-file-dialogs", match = { class = "^(xdg-desktop-portal-gtk)$" }, opacity = "1.0 override 1.0 override" })
hl.window_rule({ name = "mugen-glass-file-dialog-titles", match = { title = "^(Open Files?|Save As|Save a File|Pick Files|Select Files?|Upload Files?|Open Folder|Select Folder)$" }, opacity = "1.0 override 1.0 override" })
