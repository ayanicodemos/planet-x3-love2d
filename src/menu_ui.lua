-- Dynamic Native-HD Widescreen Menu, Visual Map Selector, Settings & 4-Player Multiplayer Lobby UI.
-- Renders directly at native window resolution (ww x wh) with crisp TrueType fonts and responsive layout!

local bit = require("bit")
local band = bit.band
local assets = require("src.assets")
local palette = require("src.palette")

local M = {}

-- Team colors for the 4-player lobby (P1 Blue, P2 Red, P3 Green, P4 Gold)
M.TEAM_COLORS = {
    { name = "Blue",  r = 0.22, g = 0.56, b = 1.00 },
    { name = "Red",   r = 0.96, g = 0.28, b = 0.26 },
    { name = "Green", r = 0.24, g = 0.86, b = 0.42 },
    { name = "Gold",  r = 0.98, g = 0.80, b = 0.20 },
}

local CLIMATE_LABEL = { [1] = "Grassy", [2] = "Snowy", [3] = "Desert" }
local CLIMATE_TAG_COL = {
    [1] = { 0.26, 0.78, 0.38 },
    [2] = { 0.48, 0.84, 1.00 },
    [3] = { 0.94, 0.72, 0.34 },
}
local DIFF_LABEL = { [0] = "Easy", [1] = "Normal", [2] = "Hard" }
local MP_MODES = { "PvP FFA", "PvP 2v2", "Co-op vs AI" }

-- Tile sets for tactical map preview coloring
local WATER_TILES   = { [0x08]=true, [0x09]=true, [0x10]=true, [0x11]=true, [0x18]=true, [0x19]=true, [0x1A]=true }
local MINERAL_TILES = { [0x06]=true, [0x07]=true, [0x0C]=true, [0x0D]=true, [0x0E]=true, [0x0F]=true }
local GAS_TILES     = { [0x24]=true, [0x25]=true, [0x2C]=true, [0x2D]=true }
local PROTBLD_TILES = { [0xCC]=true, [0xB8]=true, [0xCE]=true, [0xBA]=true, [0xBC]=true }

function M.new()
    local self = setmetatable({}, { __index = M })
    self.preview_cache = {}
    self.hitboxes = {}
    self.hover_id = nil
    self.map_scroll = 0
    self.active_input = nil
    self.blink_t = 0
    self.font_scale_key = 0
    self.font_lg = nil
    self.font_md = nil
    self.font_sm = nil
    return self
end

function M:ensure_fonts(ui_s)
    local key = math.floor(ui_s * 10 + 0.5)
    if self.font_scale_key ~= key or not self.font_md then
        self.font_scale_key = key
        self.font_lg = love.graphics.newFont(math.max(16, math.floor(22 * ui_s)))
        self.font_md = love.graphics.newFont(math.max(12, math.floor(15 * ui_s)))
        self.font_sm = love.graphics.newFont(math.max(10, math.floor(12 * ui_s)))
    end
end

function M:update(dt)
    self.blink_t = self.blink_t + dt
end

local function trim(s)
    return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

--- Generate (and cache) a 256x128 satellite tactical preview Image straight from a .MAP file.
function M:get_map_preview(map_code, climate, mirror_h, mirror_v)
    local key = string.format("%s_%d_%d_%d", map_code, climate or 1, mirror_h and 1 or 0, mirror_v and 1 or 0)
    if self.preview_cache[key] then
        return self.preview_cache[key]
    end

    local raw_map = assets.load_map(map_code)
    local lut = palette.RADAR_LUT

    local c_land, c_foliage, c_road, c_water
    if climate == 2 then
        c_land    = { 0.66, 0.85, 0.94 }
        c_foliage = { 0.28, 0.48, 0.60 }
        c_road    = { 0.48, 0.56, 0.64 }
        c_water   = { 0.10, 0.22, 0.58 }
    elseif climate == 3 then
        c_land    = { 0.78, 0.62, 0.36 }
        c_foliage = { 0.52, 0.38, 0.22 }
        c_road    = { 0.62, 0.46, 0.28 }
        c_water   = { 0.12, 0.36, 0.64 }
    else
        c_land    = { 0.14, 0.44, 0.22 }
        c_foliage = { 0.07, 0.26, 0.12 }
        c_road    = { 0.56, 0.38, 0.20 }
        c_water   = { 0.10, 0.28, 0.74 }
    end

    local id = love.image.newImageData(256, 128)
    for y = 0, 127 do
        local sy = mirror_v and (127 - y) or y
        local row = sy * 256
        for x = 0, 255 do
            local sx = mirror_h and (255 - x) or x
            local t = raw_map[row + sx] or 0
            local m = lut[t] or 0
            local r, g, b
            if t == 0x7C or t == 0x7D then
                r, g, b = 0.25, 0.78, 1.00
            elseif PROTBLD_TILES[t] then
                r, g, b = 1.00, 0.25, 0.25
            elseif MINERAL_TILES[t] then
                r, g, b = 0.40, 0.92, 1.00
            elseif GAS_TILES[t] then
                r, g, b = 1.00, 0.55, 0.15
            elseif WATER_TILES[t] or band(m, 1) ~= 0 then
                r, g, b = c_water[1], c_water[2], c_water[3]
            elseif band(m, 4) ~= 0 then
                r, g, b = 0.95, 0.32, 0.18
            elseif t == 0x1B or (t >= 0x30 and t <= 0x3F) then
                r, g, b = c_road[1], c_road[2], c_road[3]
            elseif band(m, 2) ~= 0 or t == 0x04 or t == 0x05 then
                r, g, b = c_foliage[1], c_foliage[2], c_foliage[3]
            else
                r, g, b = c_land[1], c_land[2], c_land[3]
            end
            id:setPixel(x, y, r, g, b, 1)
        end
    end

    local img = love.graphics.newImage(id)
    img:setFilter("nearest", "nearest")
    self.preview_cache[key] = img
    return img
end

-- --- Crisp Native-HD Sci-Fi UI Primitives ---

local function draw_panel(x, y, w, h, alpha, border_col)
    local rad = 6
    -- Soft drop shadow
    love.graphics.setColor(0, 0, 0, 0.40)
    love.graphics.rectangle("fill", x + 3, y + 4, w, h, rad, rad)
    -- Dark glass fill
    love.graphics.setColor(0.04, 0.07, 0.14, alpha or 0.84)
    love.graphics.rectangle("fill", x, y, w, h, rad, rad)
    -- Subtle top sheen
    love.graphics.setColor(0.40, 0.72, 1.0, 0.16)
    love.graphics.rectangle("fill", x + 2, y + 1, w - 4, 2, 2, 2)
    -- Crisp 1px border
    local bc = border_col or { 0.32, 0.60, 0.92, 0.82 }
    love.graphics.setLineWidth(1)
    love.graphics.setColor(bc[1], bc[2], bc[3], bc[4] or 0.82)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, rad, rad)
end

local function draw_label(font, str, x, y, r, g, b, a)
    love.graphics.setFont(font)
    love.graphics.setColor(0, 0, 0, (a or 1) * 0.65)
    love.graphics.print(str or "", math.floor(x) + 1, math.floor(y) + 1)
    love.graphics.setColor(r or 1, g or 1, b or 1, a or 1)
    love.graphics.print(str or "", math.floor(x), math.floor(y))
end

function M:add_button(id, label, x, y, w, h, opts)
    opts = opts or {}
    self.hitboxes[#self.hitboxes + 1] = {
        id = id, x = x, y = y, w = w, h = h, on_click = opts.on_click,
    }
    local hov = (self.hover_id == id) or opts.selected
    local primary = opts.primary
    local danger = opts.danger
    local rad = 5

    if primary then
        if hov then love.graphics.setColor(0.22, 0.58, 0.98, 0.96)
        else        love.graphics.setColor(0.12, 0.40, 0.78, 0.92) end
    elseif danger then
        if hov then love.graphics.setColor(0.80, 0.22, 0.22, 0.95)
        else        love.graphics.setColor(0.50, 0.13, 0.15, 0.88) end
    else
        if hov then love.graphics.setColor(0.15, 0.34, 0.62, 0.94)
        else        love.graphics.setColor(0.06, 0.11, 0.22, 0.84) end
    end
    love.graphics.rectangle("fill", x, y, w, h, rad, rad)

    -- Border
    love.graphics.setLineWidth(hov and 1.5 or 1)
    if hov then
        love.graphics.setColor(1.0, 0.86, 0.34, 1.0)
    elseif primary then
        love.graphics.setColor(0.48, 0.82, 1.0, 0.95)
    elseif danger then
        love.graphics.setColor(0.92, 0.38, 0.38, 0.90)
    else
        love.graphics.setColor(0.30, 0.54, 0.84, 0.78)
    end
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, rad, rad)
    love.graphics.setLineWidth(1)

    local font = opts.font or self.font_md
    love.graphics.setFont(font)
    local tw = font:getWidth(label)
    local th = font:getHeight()
    local tx = (opts.align == "left") and (x + (opts.pad_l or 14)) or (x + (w - tw) / 2)
    local ty = y + (h - th) / 2
    if hov then
        draw_label(font, label, tx, ty, 1.0, 0.96, 0.76, 1)
    else
        draw_label(font, label, tx, ty, 0.95, 0.97, 1.0, 1)
    end
end

function M:add_input_box(id, value, placeholder, x, y, w, h)
    self.hitboxes[#self.hitboxes + 1] = {
        id = id, x = x, y = y, w = w, h = h, is_input = true,
    }
    local active = (self.active_input == id)
    local hov = (self.hover_id == id)
    local rad = 4
    love.graphics.setColor(0.02, 0.04, 0.09, 0.94)
    love.graphics.rectangle("fill", x, y, w, h, rad, rad)
    love.graphics.setLineWidth(active and 1.5 or 1)
    if active then love.graphics.setColor(1.0, 0.86, 0.34, 1.0)
    elseif hov then love.graphics.setColor(0.50, 0.80, 1.0, 0.95)
    else love.graphics.setColor(0.28, 0.48, 0.74, 0.85) end
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, rad, rad)
    love.graphics.setLineWidth(1)

    local font = self.font_md
    love.graphics.setFont(font)
    local th = font:getHeight()
    local ty = y + (h - th) / 2
    local shown = value or ""
    if #shown == 0 and not active then
        draw_label(font, placeholder or "", x + 10, ty, 0.50, 0.58, 0.70, 1)
    else
        draw_label(font, shown, x + 10, ty, 1.0, 1.0, 1.0, 1)
        if active and math.floor(self.blink_t * 2.5) % 2 == 0 then
            local cx = x + 10 + font:getWidth(shown) + 2
            love.graphics.setColor(1.0, 0.86, 0.34, 1)
            love.graphics.rectangle("fill", cx, ty + 1, 2, th - 2)
        end
    end
end

-- --- Main Dynamic-HD Render Entry Point ---

function M:render(renderer, game, ww, wh)
    self.hitboxes = {}
    local ui_s = math.max(0.75, math.min(1.6, math.min(ww / 1280, wh / 720)))
    self:ensure_fonts(ui_s)

    -- Soft vignette on sub-screens; keep title screen background completely clean & unobstructed!
    if game.state ~= "intro" then
        love.graphics.setColor(0.02, 0.04, 0.09, 0.68)
        love.graphics.rectangle("fill", 0, 0, ww, wh)
    end

    if game.state == "intro" then
        self:render_main_menu(game, ww, wh, ui_s)
    elseif game.state == "map_select" then
        self:render_map_select(game, ww, wh, ui_s)
    elseif game.state == "settings" then
        self:render_settings(game, ww, wh, ui_s)
    elseif game.state == "mp_browser" then
        self:render_mp_browser(game, ww, wh, ui_s)
    elseif game.state == "mp_lobby" then
        self:render_mp_lobby(game, ww, wh, ui_s)
    elseif game.state == "credits" then
        self:render_credits(game, ww, wh, ui_s)
    end
end

function M:render_main_menu(game, ww, wh, s)
    local bw = math.floor(320 * s)
    local bh = math.floor(42 * s)
    local gap = math.floor(10 * s)
    local pad = math.floor(18 * s)
    local total_h = 5 * bh + 4 * gap
    local bx = math.floor((ww - bw) / 2)
    local by = math.floor(wh * 0.54)
    if by + total_h + pad + 26 > wh then
        by = math.max(math.floor(wh * 0.42), wh - total_h - pad - 30)
    end

    draw_panel(bx - pad, by - pad, bw + pad * 2, total_h + pad * 2, 0.74)

    local btns = {
        { id = "main_sp",   label = "Single Player", primary = true,
          on_click = function() game:open_map_select() end },
        { id = "main_mp",   label = "Multiplayer (2-4 Players)",
          on_click = function() game:open_mp_browser() end },
        { id = "main_set",  label = "Game Settings",
          on_click = function() game.state = "settings"; game.menu_sel = 1; game.audio:play_sfx(9) end },
        { id = "main_cred", label = "Credits",
          on_click = function() game.state = "credits"; game.audio:play_sfx(9) end },
        { id = "main_exit", label = "Exit Game", danger = true,
          on_click = function() love.event.quit() end },
    }

    for i, b in ipairs(btns) do
        self:add_button(b.id, b.label, bx, by + (i - 1) * (bh + gap), bw, bh, {
            primary = b.primary,
            danger = b.danger,
            selected = (game.menu_sel == i and not self.hover_id),
            on_click = b.on_click,
        })
    end

    -- Crisp footer badges
    draw_label(self.font_sm, "F2: Palette   |   F3: CRT Scanlines   |   F11: Fullscreen", 18, wh - self.font_sm:getHeight() - 12, 0.82, 0.90, 1.0, 0.90)
    local ver = "Planet X3 LÖVE2D  •  v1.2 Modern RTS"
    draw_label(self.font_sm, ver, ww - self.font_sm:getWidth(ver) - 18, wh - self.font_sm:getHeight() - 12, 1.0, 0.88, 0.42, 0.95)
end

function M:render_map_select(game, ww, wh, s)
    local m = math.floor(24 * s)
    local top_h = math.floor(48 * s)
    draw_panel(m, m, ww - m * 2, top_h, 0.86)
    draw_label(self.font_lg, "Single Player — Mission Select", m + 18, m + (top_h - self.font_lg:getHeight()) / 2, 1.0, 0.90, 0.40, 1)
    self:add_button("ms_back", "Back (ESC)", ww - m - math.floor(130 * s) - 10, m + math.floor(8 * s), math.floor(130 * s), top_h - math.floor(16 * s), {
        on_click = function() game.state = "intro"; game.menu_sel = 1; game.audio:play_sfx(9) end,
    })

    local content_y = m + top_h + math.floor(14 * s)
    local content_h = wh - content_y - m
    local left_w = math.floor(math.min(380 * s, (ww - m * 2) * 0.34))
    local gap = math.floor(16 * s)
    local rx = m + left_w + gap
    local rw = (ww - m) - rx

    -- Left Panel: 14 Maps List
    draw_panel(m, content_y, left_w, content_h, 0.86)
    draw_label(self.font_sm, string.format("SELECT MAP (%d AVAILABLE)", #game.maps), m + 14, content_y + 12, 0.55, 0.84, 1.0, 1)

    local row_h = math.floor(34 * s)
    local row_gap = math.floor(5 * s)
    local list_top = content_y + math.floor(36 * s)
    local max_vis = math.max(4, math.floor((content_h - math.floor(48 * s)) / (row_h + row_gap)))
    local max_scroll = math.max(0, #game.maps - max_vis)
    if self.map_scroll > max_scroll then self.map_scroll = max_scroll end
    if self.map_scroll < 0 then self.map_scroll = 0 end

    for idx = 1, math.min(max_vis, #game.maps) do
        local mi = idx + self.map_scroll
        local mp_info = game.maps[mi]
        if mp_info then
            local ry = list_top + (idx - 1) * (row_h + row_gap)
            local is_cur = (mi == game.map_idx)
            local mname = trim(mp_info.name):gsub("^MAP:", "")
            self:add_button("map_" .. mi, mname, m + 12, ry, left_w - 24, row_h, {
                align = "left",
                pad_l = 26,
                selected = is_cur,
                primary = is_cur,
                on_click = function()
                    game.map_idx = mi
                    game.climate_idx = 1
                    game.audio:play_sfx(7)
                end,
            })
            local c1 = mp_info.climates[1] or 1
            local cc = CLIMATE_TAG_COL[c1] or CLIMATE_TAG_COL[1]
            love.graphics.setColor(cc[1], cc[2], cc[3], 1)
            love.graphics.rectangle("fill", m + 20, ry + math.floor((row_h - 10) / 2), 8, 10, 2, 2)
        end
    end

    -- Right Panel: Live Tactical Map Preview + Match Options
    draw_panel(rx, content_y, rw, content_h, 0.86)

    local minfo = game.maps[game.map_idx]
    local clim = minfo.climates[game.climate_idx] or 1
    local title = trim(minfo.name):gsub("^MAP:", "")
    draw_label(self.font_lg, title, rx + 18, content_y + 12, 1.0, 0.90, 0.42, 1)
    local cc = CLIMATE_TAG_COL[clim] or CLIMATE_TAG_COL[1]
    local cl_txt = CLIMATE_LABEL[clim] or "Grassy"
    draw_label(self.font_md, cl_txt, rx + rw - self.font_md:getWidth(cl_txt) - 18, content_y + 16, cc[1], cc[2], cc[3], 1)

    -- Live 256x128 preview preserving exact 2:1 aspect ratio
    local max_pw = rw - 36
    local max_ph = math.max(120, content_h - math.floor(225 * s))
    local pw = math.min(max_pw, max_ph * 2)
    local ph = math.floor(pw / 2)
    local px = rx + math.floor((rw - pw) / 2)
    local py = content_y + math.floor(46 * s)

    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", px - 2, py - 2, pw + 4, ph + 4, 3, 3)
    local pimg = self:get_map_preview(minfo.file, clim, game.mirror_h, game.mirror_v)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(pimg, px, py, 0, pw / 256, ph / 128)
    love.graphics.setColor(0.38, 0.68, 0.96, 0.90)
    love.graphics.rectangle("line", px - 0.5, py - 0.5, pw + 1, ph + 1)

    -- Legend row
    local leg_y = py + ph + math.floor(10 * s)
    local leg_items = {
        { "Human HQ", {0.25, 0.78, 1.0} },
        { "Protoids", {1.0, 0.25, 0.25} },
        { "Crystals", {0.40, 0.92, 1.0} },
        { "Gas Vents", {1.0, 0.55, 0.15} },
    }
    local lx_cur = px
    for _, it in ipairs(leg_items) do
        love.graphics.setColor(it[2][1], it[2][2], it[2][3], 1)
        love.graphics.rectangle("fill", lx_cur, leg_y + 3, 9, 9, 2, 2)
        draw_label(self.font_sm, it[1], lx_cur + 14, leg_y, 0.82, 0.88, 0.96, 1)
        lx_cur = lx_cur + 14 + self.font_sm:getWidth(it[1]) + math.floor(22 * s)
    end

    -- 2x3 Option Buttons
    local opt_y = leg_y + math.floor(24 * s)
    local ogap = math.floor(10 * s)
    local ow = math.floor((rw - 36 - ogap) / 2)
    local oh = math.floor(34 * s)
    local o1x = rx + 18
    local o2x = o1x + ow + ogap

    self:add_button("ms_clim", "Climate: " .. (CLIMATE_LABEL[clim] or "Grassy"), o1x, opt_y, ow, oh, {
        on_click = function()
            local cl = game.maps[game.map_idx].climates
            game.climate_idx = (game.climate_idx % #cl) + 1
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("ms_diff", "Difficulty: " .. (DIFF_LABEL[game.game_diff] or "Normal"), o2x, opt_y, ow, oh, {
        on_click = function() game.game_diff = (game.game_diff + 1) % 3; game.audio:play_sfx(7) end,
    })
    self:add_button("ms_mh", "Mirror Horizontal: " .. (game.mirror_h and "ON" or "OFF"), o1x, opt_y + oh + ogap, ow, oh, {
        on_click = function() game.mirror_h = not game.mirror_h; game.audio:play_sfx(7) end,
    })
    self:add_button("ms_mv", "Mirror Vertical: " .. (game.mirror_v and "ON" or "OFF"), o2x, opt_y + oh + ogap, ow, oh, {
        on_click = function() game.mirror_v = not game.mirror_v; game.audio:play_sfx(7) end,
    })
    self:add_button("ms_fog", "Fog of War: " .. (game.fog_of_war and "ON" or "OFF"), o1x, opt_y + 2 * (oh + ogap), ow, oh, {
        on_click = function() game.fog_of_war = not game.fog_of_war; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("ms_spd", string.format("Game Speed: %.1fx", game.game_speed), o2x, opt_y + 2 * (oh + ogap), ow, oh, {
        on_click = function() game:cycle_game_speed(); game.audio:play_sfx(7) end,
    })

    local start_h = math.floor(42 * s)
    self:add_button("ms_start", "Start Mission", rx + 18, content_y + content_h - start_h - 14, rw - 36, start_h, {
        primary = true,
        font = self.font_lg,
        on_click = function() game.audio:play_sfx(9); game:start_new_game() end,
    })
end

function M:render_settings(game, ww, wh, s)
    local pw = math.min(ww - 48, math.floor(960 * s))
    local ph = math.min(wh - 48, math.floor(580 * s))
    local px = math.floor((ww - pw) / 2)
    local py = math.floor((wh - ph) / 2)

    draw_panel(px, py, pw, ph, 0.88)
    draw_label(self.font_lg, "Game Settings", px + 22, py + 16, 1.0, 0.90, 0.40, 1)
    self:add_button("set_back", "Back (ESC)", px + pw - math.floor(136 * s) - 18, py + 14, math.floor(136 * s), math.floor(32 * s), {
        on_click = function() game.state = "intro"; game.menu_sel = 3; game.audio:play_sfx(9) end,
    })

    local col_gap = math.floor(24 * s)
    local col_w = math.floor((pw - 44 - col_gap) / 2)
    local c1x = px + 22
    local c2x = c1x + col_w + col_gap
    local y0 = py + math.floor(86 * s)
    local bh = math.floor(38 * s)
    local step = bh + math.floor(10 * s)

    draw_label(self.font_sm, "AUDIO & SYNTHESIS", c1x, y0 - math.floor(22 * s), 0.50, 0.84, 1.0, 1)
    draw_label(self.font_sm, "DISPLAY & GAMEPLAY", c2x, y0 - math.floor(22 * s), 0.50, 0.84, 1.0, 1)

    self:add_button("set_audio", "Sound Chip: " .. game.audio:get_mode_label(), c1x, y0 + 0 * step, col_w, bh, {
        on_click = function() game.audio:cycle_mode(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_mvol", string.format("Music: %s (%d%%)", game.audio.music_on and "ON" or "OFF", game.audio.music_vol),
        c1x, y0 + 1 * step, col_w, bh, {
        on_click = function()
            if game.audio.music_on then
                if game.audio.music_vol <= 25 then game.audio:set_music_on(false) else game.audio:cycle_music_volume() end
            else
                game.audio:set_music_volume(100); game.audio:set_music_on(true)
            end
            game:save_settings(); game.audio:play_sfx(7)
        end,
    })
    self:add_button("set_svol", string.format("Sound FX: %s (%d%%)", game.audio.sfx_on and "ON" or "OFF", game.audio.sfx_vol),
        c1x, y0 + 2 * step, col_w, bh, {
        on_click = function()
            if game.audio.sfx_on then
                if game.audio.sfx_vol <= 25 then game.audio.sfx_on = false else game.audio:cycle_sfx_volume() end
            else
                game.audio.sfx_vol = 100; game.audio.sfx_on = true
            end
            game:save_settings(); game.audio:play_sfx(7)
        end,
    })
    self:add_button("set_ctrl", "Control Mode: " .. (game.control_mode == "modern" and "Modern RTS" or "Classic DOS"),
        c1x, y0 + 3 * step, col_w, bh, {
        on_click = function() game:toggle_control_mode(); game.audio:play_sfx(7) end,
    })
    draw_label(self.font_sm, "Classic = authentic 320x200 DOS menus & keyboard", c1x, y0 + 4 * step + 8, 0.68, 0.78, 0.90, 1)
    draw_label(self.font_sm, "Modern = HD menus, mouse RTS, icon bar & Fog of War", c1x, y0 + 4 * step + 26, 0.68, 0.78, 0.90, 1)

    self:add_button("set_col", "Color Palette: " .. game.renderer:get_color_mode_label(), c2x, y0 + 0 * step, col_w, bh, {
        on_click = function() game.renderer:cycle_color_mode(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_crt", "CRT Scanlines: " .. (game.renderer.scanlines and "ON" or "OFF"), c2x, y0 + 1 * step, col_w, bh, {
        on_click = function() game.renderer.scanlines = not game.renderer.scanlines; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_view", "Playfield: " .. (game.dynamic_view and "Dynamic Widescreen" or "Classic 320x200"), c2x, y0 + 2 * step, col_w, bh, {
        on_click = function() game.dynamic_view = not game.dynamic_view; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_edge", "Edge Scroll: " .. (game.edge_scroll and "ON" or "OFF"), c2x, y0 + 3 * step, col_w, bh, {
        on_click = function() game.edge_scroll = not game.edge_scroll; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_fog", "Fog of War: " .. (game.fog_of_war and "ON" or "OFF"), c2x, y0 + 4 * step, col_w, bh, {
        on_click = function() game.fog_of_war = not game.fog_of_war; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_spd", string.format("Default Speed: %.1fx", game.game_speed), c2x, y0 + 5 * step, col_w, bh, {
        on_click = function() game:cycle_game_speed(); game.audio:play_sfx(7) end,
    })

    local done_w = math.floor(240 * s)
    local done_h = math.floor(42 * s)
    self:add_button("set_done", "Save & Return", math.floor(px + (pw - done_w) / 2), py + ph - done_h - 18, done_w, done_h, {
        primary = true,
        on_click = function() game:save_settings(); game.state = "intro"; game.menu_sel = 1; game.audio:play_sfx(9) end,
    })
end

function M:render_mp_browser(game, ww, wh, s)
    local mp = game.mp
    local m = math.floor(24 * s)
    local top_h = math.floor(48 * s)

    draw_panel(m, m, ww - m * 2, top_h, 0.86)
    draw_label(self.font_lg, "Multiplayer — 2 to 4 Players", m + 18, m + (top_h - self.font_lg:getHeight()) / 2, 1.0, 0.90, 0.40, 1)
    self:add_button("mp_back", "Back (ESC)", ww - m - math.floor(130 * s) - 10, m + math.floor(8 * s), math.floor(130 * s), top_h - math.floor(16 * s), {
        on_click = function() self.active_input = nil; game.mp_ctrl:disconnect(game); game.state = "intro"; game.menu_sel = 2; game.audio:play_sfx(9) end,
    })

    -- Callsign bar
    local bar_y = m + top_h + math.floor(12 * s)
    local bar_h = math.floor(48 * s)
    draw_panel(m, bar_y, ww - m * 2, bar_h, 0.86)
    draw_label(self.font_md, "Callsign:", m + 18, bar_y + (bar_h - self.font_md:getHeight()) / 2, 0.60, 0.86, 1.0, 1)
    self:add_input_box("player_name", mp.player_name, "COMMANDER", m + math.floor(105 * s), bar_y + math.floor(8 * s), math.floor(260 * s), bar_h - math.floor(16 * s))
    draw_label(self.font_sm, "Supports LAN Auto-Discovery • Direct IP / Tailscale / ZeroTier • 6-Digit Room ID",
        m + math.floor(385 * s), bar_y + (bar_h - self.font_sm:getHeight()) / 2, 0.72, 0.82, 0.94, 1)

    local cy = bar_y + bar_h + math.floor(14 * s)
    local ch = wh - cy - m
    local gap = math.floor(16 * s)
    local lw = math.floor((ww - m * 2 - gap) * 0.52)
    local rx = m + lw + gap
    local rw = (ww - m) - rx

    -- Left Panel: LAN Games
    draw_panel(m, cy, lw, ch, 0.86)
    draw_label(self.font_md, "LAN Games (Auto-Discover)", m + 18, cy + 14, 0.52, 0.86, 1.0, 1)
    self:add_button("mp_refresh", "Scan LAN", m + lw - math.floor(108 * s) - 14, cy + 10, math.floor(108 * s), math.floor(28 * s), {
        font = self.font_sm,
        on_click = function() mp.status_msg = "Scanning local network (UDP 31338)..."; game.audio:play_sfx(7) end,
    })

    if #mp.lan_rooms == 0 then
        draw_label(self.font_md, "No LAN rooms found yet.", m + 20, cy + math.floor(68 * s), 0.76, 0.82, 0.90, 1)
        draw_label(self.font_sm, "Click 'Host New Game' on the right to start a match,", m + 20, cy + math.floor(96 * s), 0.58, 0.68, 0.80, 1)
        draw_label(self.font_sm, "or join a friend using their Room ID or IP address.", m + 20, cy + math.floor(116 * s), 0.58, 0.68, 0.80, 1)
    else
        for i, rm in ipairs(mp.lan_rooms) do
            local ry = cy + math.floor(54 * s) + (i - 1) * math.floor(46 * s)
            local lbl = string.format("%s  (%d/4)  •  %s  [ID: %s]", rm.host, rm.players, rm.map, rm.room_id or "-")
            self:add_button("lan_" .. i, lbl, m + 16, ry, lw - 32, math.floor(38 * s), {
                align = "left",
                on_click = function() game:join_mp_room(rm.addr) end,
            })
        end
    end

    if mp.status_msg and #mp.status_msg > 0 then
        draw_label(self.font_sm, mp.status_msg, m + 18, cy + ch - 28, 1.0, 0.88, 0.38, 1)
    end

    -- Right Panel: Join / Host
    draw_panel(rx, cy, rw, ch, 0.86)
    draw_label(self.font_md, "Internet & Direct Connect", rx + 18, cy + 14, 0.52, 0.86, 1.0, 1)

    draw_label(self.font_sm, "Enter 6-Digit Room ID or Host IP Address:", rx + 18, cy + math.floor(54 * s), 0.86, 0.92, 1.0, 1)
    self:add_input_box("join_addr", mp.join_addr, "e.g. 482917 or 127.0.0.1", rx + 18, cy + math.floor(76 * s), rw - 36, math.floor(38 * s))
    self:add_button("mp_join", "Join Room", rx + 18, cy + math.floor(124 * s), rw - 36, math.floor(40 * s), {
        on_click = function() self.active_input = nil; game:join_mp_room(mp.join_addr) end,
    })

    love.graphics.setColor(0.30, 0.50, 0.78, 0.45)
    love.graphics.rectangle("fill", rx + 18, cy + math.floor(184 * s), rw - 36, 1)

    draw_label(self.font_md, "Host a New 2–4 Player Match", rx + 18, cy + math.floor(202 * s), 0.92, 0.95, 1.0, 1)
    draw_label(self.font_sm, "• PvP Free-For-All, PvP 2v2, or Co-op vs Protoids", rx + 18, cy + math.floor(230 * s), 0.68, 0.80, 0.94, 1)
    draw_label(self.font_sm, "• Generates Room ID + broadcasts automatically on LAN", rx + 18, cy + math.floor(250 * s), 0.68, 0.80, 0.94, 1)
    draw_label(self.font_sm, "• Host-Authoritative ENet UDP (zero desyncs)", rx + 18, cy + math.floor(270 * s), 0.68, 0.80, 0.94, 1)

    local hb = math.floor(46 * s)
    self:add_button("mp_host", "Host New Game", rx + 18, cy + ch - hb - 38, rw - 36, hb, {
        primary = true,
        font = self.font_lg,
        on_click = function() self.active_input = nil; game:host_mp_room() end,
    })
    draw_label(self.font_sm, "LAN Auto + ENet UDP Ready (Port 31337)", rx + 18, cy + ch - 26, 0.48, 0.88, 0.62, 1)
end

function M:render_mp_lobby(game, ww, wh, s)
    local mp = game.mp
    local is_host = game.mp_ctrl:is_host()
    local m = math.floor(24 * s)
    local top_h = math.floor(48 * s)

    draw_panel(m, m, ww - m * 2, top_h, 0.86)
    draw_label(self.font_lg, "Multiplayer Lobby  •  Room ID: " .. (mp.room_id or "------"), m + 18, m + (top_h - self.font_lg:getHeight()) / 2, 1.0, 0.90, 0.40, 1)

    local btn_h = top_h - math.floor(16 * s)
    local leave_w = math.floor(110 * s)
    local copy_w = math.floor(110 * s)
    self:add_button("lb_copy", "Copy ID", ww - m - leave_w - copy_w - 20, m + math.floor(8 * s), copy_w, btn_h, {
        font = self.font_sm,
        on_click = function()
            if love.system and love.system.setClipboardText then
                love.system.setClipboardText(mp.room_id or "")
            end
            game:add_lobby_chat("SYSTEM", "Copied Room ID " .. (mp.room_id or ""))
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_leave", "Leave", ww - m - leave_w - 10, m + math.floor(8 * s), leave_w, btn_h, {
        danger = true,
        font = self.font_sm,
        on_click = function()
            self.active_input = nil
            game.mp_ctrl:disconnect(game)
            game:open_mp_browser()
        end,
    })

    local cy = m + top_h + math.floor(14 * s)
    local ch = wh - cy - m
    local gap = math.floor(16 * s)
    local lw = math.floor((ww - m * 2 - gap) * 0.56)
    local rx = m + lw + gap
    local rw = (ww - m) - rx

    -- Left Panel: 4 Player Slots + Lobby Chat
    draw_panel(m, cy, lw, ch, 0.86)
    draw_label(self.font_sm, "PLAYERS (CLICK COLOR, TEAM OR SLOT)", m + 16, cy + 12, 0.52, 0.86, 1.0, 1)

    local slot_h = math.floor(52 * s)
    local slot_gap = math.floor(8 * s)
    for idx = 1, 4 do
        local slot = mp.slots[idx]
        local sy = cy + math.floor(34 * s) + (idx - 1) * (slot_h + slot_gap)
        love.graphics.setColor(0.06, 0.10, 0.18, 0.90)
        love.graphics.rectangle("fill", m + 14, sy, lw - 28, slot_h, 5, 5)
        love.graphics.setColor(0.24, 0.44, 0.70, 0.80)
        love.graphics.rectangle("line", m + 14.5, sy + 0.5, lw - 29, slot_h - 1, 5, 5)

        local tc = M.TEAM_COLORS[slot.color] or M.TEAM_COLORS[1]
        local is_me = (idx == (mp.local_slot or 1))
        local sw = math.floor(32 * s)
        self.hitboxes[#self.hitboxes + 1] = {
            id = "slot_col_" .. idx, x = m + 22, y = sy + math.floor((slot_h - sw) / 2), w = sw, h = sw,
            on_click = function()
                if is_host then
                    slot.color = (slot.color % #M.TEAM_COLORS) + 1
                    game.mp_ctrl:broadcast_lobby(game)
                    game.audio:play_sfx(7)
                elseif is_me then
                    game.mp_ctrl:send_client_slot_toggle(game, "color")
                    game.audio:play_sfx(7)
                end
            end,
        }
        love.graphics.setColor(tc.r, tc.g, tc.b, 1)
        love.graphics.rectangle("fill", m + 22, sy + math.floor((slot_h - sw) / 2), sw, sw, 4, 4)
        love.graphics.setColor(1, 1, 1, (self.hover_id == "slot_col_" .. idx) and 1 or 0.5)
        love.graphics.rectangle("line", m + 22.5, sy + math.floor((slot_h - sw) / 2) + 0.5, sw - 1, sw - 1, 4, 4)

        local pname = (slot.kind == "human") and slot.name
            or (slot.kind == "ai" and "Protoid AI" or "Open Slot")
        local tx = m + 22 + sw + 14
        local col_txt = (slot.kind == "open") and { 0.54, 0.62, 0.74 } or { 1.0, 1.0, 1.0 }
        draw_label(self.font_md, string.format("P%d  %s", idx, pname), tx, sy + math.floor(8 * s), col_txt[1], col_txt[2], col_txt[3], 1)
        draw_label(self.font_sm, tc.name, tx, sy + math.floor(29 * s), tc.r, tc.g, tc.b, 1)

        local st_w = math.floor(86 * s)
        local tm_w = math.floor(78 * s)
        local fc_w = math.floor(88 * s)
        local b_h = math.floor(30 * s)
        local b_y = sy + math.floor((slot_h - b_h) / 2)

        -- Faction toggle (Humans vs Protoids!)
        local flbl = (slot.faction == "protoids") and "Protoids" or "Humans"
        self:add_button("slot_fac_" .. idx, flbl, m + lw - 22 - st_w - tm_w - fc_w - 16, b_y, fc_w, b_h, {
            font = self.font_sm,
            danger = (slot.faction == "protoids"),
            on_click = function()
                if is_host then
                    slot.faction = (slot.faction == "protoids") and "humans" or "protoids"
                    game.mp_ctrl:broadcast_lobby(game)
                    game.audio:play_sfx(7)
                elseif is_me then
                    game.mp_ctrl:send_client_slot_toggle(game, "faction")
                    game.audio:play_sfx(7)
                end
            end,
        })

        local tlbl = (mp.mode_idx == 2) and (slot.team == 1 and "Team A" or "Team B")
            or (mp.mode_idx == 3 and "Humans" or "FFA")
        self:add_button("slot_team_" .. idx, tlbl, m + lw - 22 - st_w - tm_w - 8, b_y, tm_w, b_h, {
            font = self.font_sm,
            on_click = function()
                if mp.mode_idx == 2 then
                    if is_host then
                        slot.team = (slot.team == 1) and 2 or 1
                        game.mp_ctrl:broadcast_lobby(game)
                        game.audio:play_sfx(7)
                    elseif is_me then
                        game.mp_ctrl:send_client_slot_toggle(game, "team")
                        game.audio:play_sfx(7)
                    end
                end
            end,
        })

        local slbl = (idx == 1) and "HOST"
            or (slot.kind == "open" and "Open" or (slot.kind == "ai" and "AI" or (slot.ready and "READY" or "Waiting")))
        self:add_button("slot_st_" .. idx, slbl, m + lw - 22 - st_w, b_y, st_w, b_h, {
            font = self.font_sm,
            primary = (idx == 1 or slot.ready),
            on_click = function()
                if is_host and idx > 1 and slot.kind ~= "human" then
                    slot.kind = (slot.kind == "open") and "ai" or "open"
                    game.mp_ctrl:broadcast_lobby(game)
                    game.audio:play_sfx(7)
                elseif not is_host and is_me then
                    game.mp_ctrl:send_client_slot_toggle(game, "ready")
                    game.audio:play_sfx(7)
                end
            end,
        })
    end

    -- Lobby Chat Box
    local chat_y = cy + math.floor(34 * s) + 4 * (slot_h + slot_gap) + math.floor(6 * s)
    local inp_h = math.floor(34 * s)
    local chat_h = math.max(60, (cy + ch - 14 - inp_h - 8) - chat_y)
    love.graphics.setColor(0.02, 0.04, 0.09, 0.90)
    love.graphics.rectangle("fill", m + 14, chat_y, lw - 28, chat_h, 5, 5)
    love.graphics.setColor(0.24, 0.44, 0.70, 0.78)
    love.graphics.rectangle("line", m + 14.5, chat_y + 0.5, lw - 29, chat_h - 1, 5, 5)

    local line_h = self.font_sm:getHeight() + 4
    local max_lines = math.max(1, math.floor((chat_h - 12) / line_h))
    local start_i = math.max(1, #mp.chat - max_lines + 1)
    local row_i = 0
    for i = start_i, #mp.chat do
        local c = mp.chat[i]
        local is_sys = (c.who == "SYSTEM")
        draw_label(self.font_sm, c.who .. ": " .. c.msg, m + 22, chat_y + 6 + row_i * line_h,
            is_sys and 1.0 or 0.86, is_sys and 0.88 or 0.93, is_sys and 0.40 or 1.0, 1)
        row_i = row_i + 1
    end
    self:add_input_box("lobby_chat", mp.chat_input, "Type chat message and press Enter...", m + 14, cy + ch - inp_h - 14, lw - 28, inp_h)

    -- Right Panel: Map Preview & Match Rules
    draw_panel(rx, cy, rw, ch, 0.86)
    local minfo = game.maps[game.map_idx]
    local clim = minfo.climates[game.climate_idx] or 1
    local mname = trim(minfo.name):gsub("^MAP:", "")
    draw_label(self.font_md, mname, rx + 16, cy + 12, 1.0, 0.90, 0.40, 1)

    local max_pw = rw - 32
    local max_ph = math.max(100, ch - math.floor(295 * s))
    local pw = math.min(max_pw, max_ph * 2)
    local ph = math.floor(pw / 2)
    local px = rx + math.floor((rw - pw) / 2)
    local py = cy + math.floor(38 * s)
    local pimg = self:get_map_preview(minfo.file, clim, game.mirror_h, game.mirror_v)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(pimg, px, py, 0, pw / 256, ph / 128)
    love.graphics.setColor(0.38, 0.68, 0.96, 0.90)
    love.graphics.rectangle("line", px - 0.5, py - 0.5, pw + 1, ph + 1)

    local oy = py + ph + math.floor(12 * s)
    local oh = math.floor(32 * s)
    local og = math.floor(8 * s)
    local half_w = math.floor((rw - 32 - og) / 2)

    self:add_button("lb_pmap", "< Prev Map", rx + 16, oy, half_w, oh, {
        font = self.font_sm,
        on_click = function()
            if not is_host then return end
            game.map_idx = ((game.map_idx - 2) % #game.maps) + 1
            game.climate_idx = 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_nmap", "Next Map >", rx + 16 + half_w + og, oy, half_w, oh, {
        font = self.font_sm,
        on_click = function()
            if not is_host then return end
            game.map_idx = (game.map_idx % #game.maps) + 1
            game.climate_idx = 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })

    self:add_button("lb_mode", "Mode: " .. (MP_MODES[mp.mode_idx] or "PvP FFA"), rx + 16, oy + 1 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            mp.mode_idx = (mp.mode_idx % #MP_MODES) + 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_clim", "Climate: " .. (CLIMATE_LABEL[clim] or "Grassy"), rx + 16, oy + 2 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            local cl = game.maps[game.map_idx].climates
            game.climate_idx = (game.climate_idx % #cl) + 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_fog", "Fog of War: " .. (game.fog_of_war and "ON" or "OFF"), rx + 16, oy + 3 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            game.fog_of_war = not game.fog_of_war
            game:save_settings()
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_spd", string.format("Game Speed: %.1fx", game.game_speed), rx + 16, oy + 4 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            game:cycle_game_speed()
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })

    local sh = math.floor(44 * s)
    local start_lbl = is_host and "Start Match" or "Toggle Ready"
    self:add_button("lb_start", start_lbl, rx + 16, cy + ch - sh - 14, rw - 32, sh, {
        primary = true,
        font = self.font_lg,
        on_click = function()
            if is_host then
                game.mp_ctrl:start_mp_match_host(game)
            else
                game.mp_ctrl:send_client_slot_toggle(game, "ready")
                game.audio:play_sfx(7)
            end
        end,
    })
end

function M:render_credits(game, ww, wh, s)
    local pw = math.floor(540 * s)
    local ph = math.floor(460 * s)
    local px = math.floor((ww - pw) / 2)
    local py = math.floor((wh - ph) / 2)
    draw_panel(px, py, pw, ph, 0.88)

    local ttl = "Credits"
    draw_label(self.font_lg, ttl, px + (pw - self.font_lg:getWidth(ttl)) / 2, py + 22, 1.0, 0.90, 0.40, 1)

    local credits = game:get_credits_lines()
    local y = py + math.floor(68 * s)
    for _, line in ipairs(credits) do
        local tw = self.font_md:getWidth(line)
        draw_label(self.font_md, line, px + (pw - tw) / 2, y, 0.92, 0.95, 1.0, 1)
        y = y + math.floor(26 * s)
    end

    local bw, bh = math.floor(220 * s), math.floor(40 * s)
    self:add_button("cred_back", "Return to Menu", px + (pw - bw) / 2, py + ph - bh - 20, bw, bh, {
        primary = true,
        on_click = function() game.state = "intro"; game.menu_sel = 4; game.audio:play_sfx(9) end,
    })
end

-- --- Mouse, Wheel & Text Input Handlers ---

function M:mousemoved(vx, vy)
    self.hover_id = nil
    for i = #self.hitboxes, 1, -1 do
        local b = self.hitboxes[i]
        if vx >= b.x and vx < b.x + b.w and vy >= b.y and vy < b.y + b.h then
            self.hover_id = b.id
            return
        end
    end
end

function M:mousepressed(game, vx, vy, button)
    if button == 2 then
        if game.state == "map_select" or game.state == "settings" or game.state == "mp_browser" or game.state == "credits" then
            self.active_input = nil
            if game.state == "mp_browser" then game.mp_ctrl:disconnect(game) end
            game.state = "intro"
            game.audio:play_sfx(9)
        elseif game.state == "mp_lobby" then
            self.active_input = nil
            game.mp_ctrl:disconnect(game)
            game:open_mp_browser()
        end
        return true
    end
    if button ~= 1 then return false end

    self.active_input = nil
    for i = #self.hitboxes, 1, -1 do
        local b = self.hitboxes[i]
        if vx >= b.x and vx < b.x + b.w and vy >= b.y and vy < b.y + b.h then
            if b.is_input then
                self.active_input = b.id
                game.audio:play_sfx(7)
            elseif b.on_click then
                b.on_click()
            end
            return true
        end
    end
    return false
end

function M:wheelmoved(game, wy)
    if game.state == "map_select" then
        self.map_scroll = self.map_scroll - wy
        return true
    end
    return false
end

function M:textinput(game, text)
    if not self.active_input then return false end
    local clean = text:gsub("[^%w%.:%-%_%s]", "")
    if #clean == 0 then return true end
    local mp = game.mp
    if self.active_input == "player_name" then
        if #mp.player_name < 16 then
            mp.player_name = mp.player_name .. clean
            if mp.slots[1] then mp.slots[1].name = mp.player_name end
        end
    elseif self.active_input == "join_addr" then
        if #mp.join_addr < 28 then
            mp.join_addr = mp.join_addr .. clean
        end
    elseif self.active_input == "lobby_chat" then
        if #mp.chat_input < 48 then
            mp.chat_input = mp.chat_input .. clean
        end
    end
    return true
end

function M:keypressed(game, key)
    if self.active_input then
        local mp = game.mp
        if key == "escape" then
            self.active_input = nil
            return true
        elseif key == "backspace" then
            if self.active_input == "player_name" then
                mp.player_name = mp.player_name:sub(1, -2)
                if mp.slots[1] then mp.slots[1].name = mp.player_name end
            elseif self.active_input == "join_addr" then
                mp.join_addr = mp.join_addr:sub(1, -2)
            elseif self.active_input == "lobby_chat" then
                mp.chat_input = mp.chat_input:sub(1, -2)
            end
            return true
        elseif key == "return" then
            if self.active_input == "lobby_chat" and #mp.chat_input > 0 then
                game.mp_ctrl:send_chat(game, mp.chat_input)
                mp.chat_input = ""
                game.audio:play_sfx(7)
            elseif self.active_input == "join_addr" then
                self.active_input = nil
                game:join_mp_room(mp.join_addr)
            else
                self.active_input = nil
            end
            return true
        end
        return true
    end

    if game.state == "intro" then
        if key == "up" then
            game.menu_sel = ((game.menu_sel - 2) % 5) + 1
            game.audio:play_sfx(7)
            return true
        elseif key == "down" then
            game.menu_sel = (game.menu_sel % 5) + 1
            game.audio:play_sfx(7)
            return true
        elseif key == "return" or key == "space" then
            if game.menu_sel == 1 then game:open_map_select()
            elseif game.menu_sel == 2 then game:open_mp_browser()
            elseif game.menu_sel == 3 then game.state = "settings"; game.menu_sel = 1; game.audio:play_sfx(9)
            elseif game.menu_sel == 4 then game.state = "credits"; game.audio:play_sfx(9)
            elseif game.menu_sel == 5 then love.event.quit()
            end
            return true
        elseif key == "escape" then
            love.event.quit()
            return true
        end
    elseif game.state == "map_select" then
        if key == "escape" then
            game.state = "intro"; game.menu_sel = 1; game.audio:play_sfx(9)
            return true
        elseif key == "up" then
            game.map_idx = ((game.map_idx - 2) % #game.maps) + 1
            game.climate_idx = 1
            if game.map_idx <= self.map_scroll then self.map_scroll = game.map_idx - 1 end
            game.audio:play_sfx(7)
            return true
        elseif key == "down" then
            game.map_idx = (game.map_idx % #game.maps) + 1
            game.climate_idx = 1
            game.audio:play_sfx(7)
            return true
        elseif key == "return" or key == "space" then
            game.audio:play_sfx(9)
            game:start_new_game()
            return true
        end
    elseif game.state == "settings" or game.state == "mp_browser" or game.state == "credits" then
        if key == "escape" then
            if game.state == "mp_browser" then game.mp_ctrl:disconnect(game) end
            game.state = "intro"; game.audio:play_sfx(9)
            return true
        end
    elseif game.state == "mp_lobby" then
        if key == "escape" then
            game.mp_ctrl:disconnect(game)
            game:open_mp_browser()
            return true
        end
    end
    return false
end

return M
