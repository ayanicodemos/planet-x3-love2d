-- Persistent user settings for Planet X3 LÖVE2D Port.
-- Saved in LÖVE's user directory as px3_settings.txt (plain key=value, zero dependencies).

local M = {}

local FILENAME = "px3_settings.txt"

local DEFAULTS = {
    audio_mode   = "win95",
    color_mode   = "vga",
    control_mode = "modern",
    dynamic_view = true,
    zoom         = 2,
    music_on     = true,
    sfx_on       = true,
    music_vol    = 100,
    sfx_vol      = 80,
    edge_scroll  = true,
    scanlines    = false,
    minimap      = true,
    fog_of_war   = false,
    game_speed   = 1.0,
    language     = "en",
    crt_intensity     = 0.70,
    crt_curvature     = 5.5,
    crt_scanlines     = 0.25,
    crt_bloom         = true,
    crt_mask          = 0.40,
    crt_aberration    = 0.25,
    crt_vignette      = 0.45,
    crt_flicker       = true,
}

function M.load()
    local cfg = {}
    for k, v in pairs(DEFAULTS) do cfg[k] = v end

    local data = love.filesystem.read(FILENAME)
    if not data then return cfg end

    for line in data:gmatch("[^\r\n]+") do
        local k, v = line:match("^([%w_]+)=(.+)$")
        if k and DEFAULTS[k] ~= nil then
            local def = DEFAULTS[k]
            if type(def) == "boolean" then
                cfg[k] = (v == "true")
            elseif type(def) == "number" then
                cfg[k] = tonumber(v) or def
            else
                cfg[k] = v
            end
        end
    end
    return cfg
end

function M.save(cfg)
    local lines = {}
    for k, _ in pairs(DEFAULTS) do
        local v = cfg[k]
        if v ~= nil then
            lines[#lines + 1] = k .. "=" .. tostring(v)
        end
    end
    table.sort(lines)
    love.filesystem.write(FILENAME, table.concat(lines, "\n") .. "\n")
end

return M
