-- Renderer for Planet X3 (classic 320x200 + dynamic widescreen TARDIS mode).
-- Bigger on the inside, still 100% crunchy nearest-neighbor pixels.

local bit = require("bit")
local band, rshift = bit.band, bit.rshift
local palette = require("src.palette")
local assets = require("src.assets")
local icons_mod = require("src.icons")
local MenuUI = require("src.menu_ui")
local i18n = require("src.i18n")

local M = {}

M.W = 320
M.H = 200

-- VGA UI palette indices (from mode_vars_vga in modevars.s)
M.C = {
    BLACK       = 0,
    WHITE       = 15,
    GRAY_LIGHT  = 7,
    GRAY_DARK   = 8,
    NORM        = 5,    -- dark blue
    NORM_BRIGHT = 13,   -- bright blue
    ALT         = 1,    -- dark red
    ALT_BRIGHT  = 9,    -- bright red
    YELLOW      = 10,
    FRAME       = 167,  -- 0xA7 HUD frame gray
    RADAR_HYDRO = 5,
    RADAR_THERM = 9,
    RADAR_OSC   = 8,
    RADAR_METAL = 10,
    RADAR_MARK  = 15,
    RADAR_FRAME = 15,
}

local function set_pal_color(idx, alpha)
    local c = palette.ACTIVE[idx] or palette.ACTIVE[0]
    love.graphics.setColor(c[1], c[2], c[3], alpha or 1)
end

--- Build a pixel-art cursor image from an ASCII pattern using active palette indices.
local function build_cursor_image(pattern, color_map)
    local h = #pattern
    local w = #pattern[1]
    local id = love.image.newImageData(w, h)
    local pal = palette.ACTIVE
    for y = 1, h do
        local row = pattern[y]
        for x = 1, w do
            local ch = row:sub(x, x)
            local col_idx = color_map[ch]
            if col_idx ~= nil then
                local c = pal[col_idx] or pal[0]
                id:setPixel(x - 1, y - 1, c[1], c[2], c[3], 1)
            else
                id:setPixel(x - 1, y - 1, 0, 0, 0, 0)
            end
        end
    end
    local img = love.graphics.newImage(id)
    img:setFilter("nearest", "nearest")
    return img
end

function M.new()
    local self = setmetatable({}, { __index = M })
    self.zoom = 2 -- Default 2x pixel scale in dynamic mode (adjustable 1x..4x via wheel)
    self.vw = M.W
    self.vh = M.H
    self.canvas = love.graphics.newCanvas(M.W, M.H)
    self.canvas:setFilter("nearest", "nearest")

    self.menu_img = assets.load_screen_image("MENU.VGA")
    self.menu_hd_img = assets.load_optional_image("menu_hd.png")
    self.menu_ui = MenuUI.new()
    self.hud_unicode_queue = {}
    self.hud_font_size = 0
    self.hud_font = nil
    self.game_img = assets.load_screen_image("SCREEN1.VGA")
    -- Quads to reuse authentic top & bottom HUD artwork from SCREEN1.VGA in dynamic mode
    self.hud_top_quad = love.graphics.newQuad(0, 0, 320, 10, 320, 200)
    self.hud_bot_quad = love.graphics.newQuad(0, 154, 320, 46, 320, 200)

    self.glyphs = assets.load_font()

    -- Pre-render white 1bpp font atlas (61 glyphs x 8x5)
    local font_data = love.image.newImageData(61 * 8, 5)
    for i = 0, 60 do
        local rows = self.glyphs[i + 32]
        if rows then
            for y = 0, 4 do
                local b = rows[y + 1]
                for x = 0, 7 do
                    if band(rshift(b, 7 - x), 1) == 1 then
                        font_data:setPixel(i * 8 + x, y, 1, 1, 1, 1)
                    else
                        font_data:setPixel(i * 8 + x, y, 0, 0, 0, 0)
                    end
                end
            end
        end
    end
    self.font_img = love.graphics.newImage(font_data)
    self.font_img:setFilter("nearest", "nearest")
    self.font_quads = {}
    for i = 0, 60 do
        self.font_quads[i + 32] = love.graphics.newQuad(i * 8, 0, 8, 5, 61 * 8, 5)
    end

    self.color_mode = "vga"
    palette.set_mode(self.color_mode)

    -- Custom VGA pixel-art mouse cursors (rebuilt when color mode changes)
    self:rebuild_cursors()

    self.tilesets = {}
    self.radar_data = love.image.newImageData(256, 128)
    self.radar_img = love.graphics.newImage(self.radar_data)
    self.radar_img:setFilter("nearest", "nearest")

    -- Live minimap (128x64, 2x2 map tiles per pixel)
    self.minimap_data = love.image.newImageData(128, 64)
    self.minimap_img = love.graphics.newImage(self.minimap_data)
    self.minimap_img:setFilter("nearest", "nearest")
    self.minimap_timer = 0
    self.minimap_rect = nil
    self.quick_btns = nil
    self.scanlines = false

    -- Dynamic layout state (updated every frame)
    self.layout = {
        vw = 320, vh = 200,
        hud_x = 0, hud_bot_y = 154,
        pf_x = 8, pf_y = 10,
        tiles_w = 19, tiles_h = 9,
        dynamic = false,
    }
    self.mouse_vx = -100
    self.mouse_vy = -100
    self.view_ox = 0
    self.view_oy = 0
    self.view_scale = 1

    return self
end

function M:rebuild_cursors()
    -- Rebuild 16x16 Modern action icons alongside cursors so they match the active palette
    self.action_icons = icons_mod.build_all()

    -- Retro sci-fi mouse pointer (would not look out of place on a Colonial Viper HUD)
    self.cursor_arrow = build_cursor_image({
        "KK.........",
        "KWK........",
        "KWWK.......",
        "KWGWK......",
        "KWBGGK.....",
        "KWWBGGK....",
        "KWGGGGGk...",
        "KWGWGGGK...",
        "KWWKKKKK...",
        "KWK.KGGK...",
        "KK...KGGK..",
        ".....KGGK..",
        "......KK...",
    }, { K = 0, k = 0, W = 15, G = 7, B = 13 })

    -- Stay on target... stay on target!
    self.cursor_target = build_cursor_image({
        ".....KWWK....",
        ".....KRWK....",
        ".....KRYK....",
        "......KK.....",
        ".............",
        "KKKK.....KKKK",
        "WRYK..Y..KYRW",
        "KKKK.....KKKK",
        ".............",
        "......KK.....",
        ".....KRYK....",
        ".....KRWK....",
        ".....KWWK....",
    }, { K = 0, W = 15, R = 9, Y = 10 })
end

function M:get_color_mode_label()
    return palette.COLOR_LABELS[self.color_mode] or "VGA 256 "
end

function M:set_color_mode(mode)
    self.color_mode = mode
    palette.set_mode(mode)
    self.tilesets = {}
    self.menu_img = assets.load_screen_image("MENU.VGA")
    self.menu_hd_img = assets.load_optional_image("menu_hd.png")
    self.menu_ui = MenuUI.new()
    self.hud_unicode_queue = {}
    self.hud_font_size = 0
    self.hud_font = nil
    self.game_img = assets.load_screen_image("SCREEN1.VGA")
    self:rebuild_cursors()
end

function M:cycle_color_mode()
    local modes = palette.COLOR_MODES
    local next_idx = 1
    for i, m in ipairs(modes) do
        if m == self.color_mode then
            next_idx = (i % #modes) + 1
            break
        end
    end
    self:set_color_mode(modes[next_idx])
end

function M:adjust_zoom(delta)
    if delta > 0 then
        self.zoom = math.min(4, self.zoom + 1)
    elseif delta < 0 then
        self.zoom = math.max(1, self.zoom - 1)
    end
end

function M:ensure_canvas(w, h)
    if self.vw ~= w or self.vh ~= h then
        self.vw = w
        self.vh = h
        self.canvas = love.graphics.newCanvas(w, h)
        self.canvas:setFilter("nearest", "nearest")
    end
end

function M:is_modern_menu(game)
    if game.control_mode ~= "modern" then return false end
    local st = game.state
    return st == "intro" or st == "map_select" or st == "settings"
        or st == "credits" or st == "mp_browser" or st == "mp_lobby"
        or st == "how_to_play"
end

function M:is_modern_overlay(game)
    return game.control_mode == "modern" and (game.state == "game_menu" or game.state == "popup")
end

function M:compute_layout(game)
    local ww, wh = love.graphics.getDimensions()
    local is_gameplay_screen = (game.state == "playing" or game.state == "radar"
        or game.state == "game_menu" or game.state == "popup")

    if self:is_modern_menu(game) then
        -- Native dynamic HD resolution (1:1 window pixels) for crisp modern menus!
        self.layout.vw = ww
        self.layout.vh = wh
        self.layout.hud_x = 0
        self.layout.hud_bot_y = wh - 46
        self.layout.pf_x = 0
        self.layout.pf_y = 0
        self.layout.tiles_w = 19
        self.layout.tiles_h = 9
        self.layout.dynamic = true
        return self.layout
    end

    if is_gameplay_screen and game.dynamic_view then
        local z = self.zoom
        local vw = math.max(320, math.floor(ww / z))
        local vh = math.max(200, math.floor(wh / z))
        -- If window is smaller than 320*z, fall back to fitting 320x200
        if ww < 320 * z or wh < 200 * z then
            local fit = math.min(ww / 320, wh / 200)
            vw = math.max(320, math.floor(ww / math.max(0.5, fit)))
            vh = math.max(200, math.floor(wh / math.max(0.5, fit)))
        end
        local play_h = vh - 56 -- 10px top bar + 46px bottom HUD
        local tw = math.max(11, math.min(256, math.floor(vw / 16)))
        local th = math.max(9, math.min(128, math.floor(play_h / 16)))
        local pf_x = math.floor((vw - tw * 16) / 2)
        local pf_y = 10 + math.floor((play_h - th * 16) / 2)
        local hud_x = math.floor((vw - 320) / 2)
        local hud_bot_y = vh - 46

        self.layout.vw = vw
        self.layout.vh = vh
        self.layout.hud_x = hud_x
        self.layout.hud_bot_y = hud_bot_y
        self.layout.pf_x = pf_x
        self.layout.pf_y = pf_y
        self.layout.tiles_w = tw
        self.layout.tiles_h = th
        self.layout.dynamic = true
    else
        self.layout.vw = 320
        self.layout.vh = 200
        self.layout.hud_x = 0
        self.layout.hud_bot_y = 154
        self.layout.pf_x = 8
        self.layout.pf_y = 10
        self.layout.tiles_w = game.screen_width
        self.layout.tiles_h = 9
        self.layout.dynamic = false
    end

    game.view_tiles_w = self.layout.tiles_w
    game.view_tiles_h = self.layout.tiles_h
    return self.layout
end

function M:get_tileset(num)
    if not self.tilesets[num] then
        self.tilesets[num] = assets.load_tileset(num)
    end
    return self.tilesets[num]
end

function M:ensure_hud_font(sz)
    local lang = i18n.get_lang()
    sz = math.max(8, math.min(28, math.floor(sz + 0.5)))
    local key = lang .. "_" .. tostring(sz)
    if self.hud_font_key ~= key or not self.hud_font then
        self.hud_font_key = key
        local primary_path
        local fb_path
        local fsz = sz
        if lang == "ja" then
            primary_path = "ui/fonts/x8y12pxDenkiChip.ttf"
            fb_path = "ui/fonts/DroidSansFallbackFull.ttf"
            fsz = math.max(12, math.floor(sz * 1.15))
        elseif lang == "he" then
            primary_path = "ui/fonts/PublicPixel.ttf"
            fb_path = "ui/fonts/NotoSansHebrew-Regular.ttf"
            fsz = math.max(8, math.floor(sz * 0.85))
        else
            primary_path = "ui/fonts/NotoSans-Regular.ttf"
        end
        local f
        if primary_path and love.filesystem.getInfo(primary_path) then
            local ok, nf = pcall(love.graphics.newFont, primary_path, fsz, "mono")
            if ok and nf then f = nf end
        end
        if not f then f = love.graphics.newFont(fsz) end
        f:setFilter("nearest", "nearest")
        if fb_path and love.filesystem.getInfo(fb_path) and f.setFallbacks then
            local ok, fbf = pcall(love.graphics.newFont, fb_path, fsz)
            if ok and fbf then
                fbf:setFilter("nearest", "nearest")
                pcall(f.setFallbacks, f, fbf)
            end
        end
        self.hud_font = f
    end
end

function M:draw_text(str, x, y, fg, bg)
    fg = fg or M.C.WHITE
    local orig_len = #str
    local tr = i18n.translate_hud(str)
    local has_unicode = (tr ~= str) and (tr:find("[\128-\255]") ~= nil)
    if has_unicode then
        if bg ~= nil then
            set_pal_color(bg)
            love.graphics.rectangle("fill", x, y, orig_len * 8, 5)
            love.graphics.setColor(1, 1, 1, 1)
        end
        self.hud_unicode_queue[#self.hud_unicode_queue + 1] = {
            text = i18n.visual(tr),
            x = x,
            y = y,
            w = orig_len * 8,
            fg = fg,
        }
        return
    end
    str = tr
    local len = #str
    if bg ~= nil then
        set_pal_color(bg)
        love.graphics.rectangle("fill", x, y, math.max(orig_len, len) * 8, 5)
    end
    set_pal_color(fg)
    for i = 1, len do
        local b = string.byte(str, i)
        if b >= 97 and b <= 122 then b = b - 32 end
        local q = self.font_quads[b]
        if q then
            love.graphics.draw(self.font_img, q, x + (i - 1) * 8, y)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function M:draw_rect(x, y, w, h, col)
    set_pal_color(col or M.C.BLACK)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(1, 1, 1, 1)
end

function M:draw_tile(ts, tile_id, x, y, transparent)
    local q = ts.quads[tile_id]
    if not q then return end
    love.graphics.setColor(1, 1, 1, 1)
    if transparent then
        love.graphics.draw(ts.trans, q, x, y)
    else
        love.graphics.draw(ts.opaque, q, x, y)
    end
end

function M:draw_tile_big(ts, tile_tl, x, y)
    self:draw_tile(ts, tile_tl, x, y, false)
    self:draw_tile(ts, tile_tl + 1, x + 16, y, false)
    self:draw_tile(ts, tile_tl + 8, x, y + 16, false)
    self:draw_tile(ts, tile_tl + 9, x + 16, y + 16, false)
end

--- Draw a 2x2 building tile scaled to 16x16 for Modern HUD action buttons.
function M:draw_tile_big_half(ts, tile_tl, x, y)
    love.graphics.setColor(1, 1, 1, 1)
    local offsets = { {0, 0, 0}, {1, 8, 0}, {8, 0, 8}, {9, 8, 8} }
    for _, o in ipairs(offsets) do
        local q = ts.quads[tile_tl + o[1]]
        if q then
            love.graphics.draw(ts.opaque, q, x + o[2], y + o[3], 0, 0.5, 0.5)
        end
    end
end

function M:draw_cursor(cx, cy, big, color_idx)
    local x = self.layout.pf_x + cx * 16
    local y = self.layout.pf_y + cy * 16
    local s = big and 32 or 16
    set_pal_color(color_idx or M.C.WHITE)
    love.graphics.rectangle("fill", x, y, 5, 1)
    love.graphics.rectangle("fill", x, y, 1, 5)
    love.graphics.rectangle("fill", x + s - 5, y, 5, 1)
    love.graphics.rectangle("fill", x + s - 1, y, 1, 5)
    love.graphics.rectangle("fill", x, y + s - 1, 5, 1)
    love.graphics.rectangle("fill", x, y + s - 5, 1, 5)
    love.graphics.rectangle("fill", x + s - 5, y + s - 1, 5, 1)
    love.graphics.rectangle("fill", x + s - 1, y + s - 5, 1, 5)
    love.graphics.setColor(1, 1, 1, 1)
end

function M:build_radar_image(map, mask, color_idx, self_x, self_y)
    local lut = palette.RADAR_LUT
    local col = palette.ACTIVE[color_idx] or palette.ACTIVE[15]
    local mark = palette.ACTIVE[M.C.RADAR_MARK]
    local r, g, b = col[1], col[2], col[3]
    for y = 0, 127 do
        local row = y * 256
        for x = 0, 255 do
            local t = map[row + x] or 0
            if band(lut[t] or 0, mask) ~= 0 then
                self.radar_data:setPixel(x, y, r, g, b, 1)
            else
                self.radar_data:setPixel(x, y, 0, 0, 0, 1)
            end
        end
    end
    for dx = 0, 3 do
        local px = math.min(255, math.max(0, self_x + dx))
        local py = math.min(127, math.max(0, self_y))
        self.radar_data:setPixel(px, py, mark[1], mark[2], mark[3], 1)
        if py + 1 <= 127 then
            self.radar_data:setPixel(px, py + 1, mark[1], mark[2], mark[3], 1)
        end
    end
    self.radar_img:replacePixels(self.radar_data)
end

function M:render(game)
    local lay = self:compute_layout(game)
    local ww, wh = love.graphics.getDimensions()
    local modern_menu = self:is_modern_menu(game)

    if modern_menu then
        -- Direct native-resolution HD rendering (no low-res canvas scaling!)
        self.vw, self.vh = ww, wh
        self.view_ox, self.view_oy, self.view_scale = 0, 0, 1
        local mx, my = love.mouse.getPosition()
        self.mouse_vx, self.mouse_vy = mx, my

        love.graphics.clear(0.02, 0.03, 0.06, 1)
        love.graphics.setColor(1, 1, 1, 1)

        -- Cover-scale HD background artwork so it fills any aspect ratio with zero black bars
        local bg = self.menu_hd_img or self.menu_img
        local bw, bh = bg:getDimensions()
        local bscale = math.max(ww / bw, wh / bh)
        local bx = math.floor((ww - bw * bscale) / 2)
        local by = math.floor((wh - bh * bscale) / 2)
        love.graphics.draw(bg, bx, by, 0, bscale, bscale)

        -- Render dynamic native-HD menu UI on top
        self.menu_ui:render(self, game, ww, wh)

        -- Draw crisp 2x pixel-art cursor on top
        if mx >= 0 and my >= 0 and mx < ww and my < wh then
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(self.cursor_arrow, math.floor(mx), math.floor(my), 0, 2, 2)
        end

        -- Optional CRT scanlines (F3)
        if self.scanlines then
            love.graphics.setColor(0, 0, 0, 0.18)
            for sy = 0, wh - 1, 3 do
                love.graphics.rectangle("fill", 0, sy, ww, 1)
            end
            love.graphics.setColor(1, 1, 1, 1)
        end
        return
    end

    self:ensure_canvas(lay.vw, lay.vh)

    -- Compute viewport transform for mouse coordinate conversion
    local scale = math.min(ww / lay.vw, wh / lay.vh)
    local ox = math.floor((ww - lay.vw * scale) / 2)
    local oy = math.floor((wh - lay.vh * scale) / 2)
    self.view_ox = ox
    self.view_oy = oy
    self.view_scale = scale

    -- Update virtual mouse position
    local mx, my = love.mouse.getPosition()
    self.mouse_vx, self.mouse_vy = self:screen_to_virtual(mx, my)

    self.hud_unicode_queue = {}
    love.graphics.setCanvas(self.canvas)
    love.graphics.clear(0, 0, 0, 1)
    if game.state == "intro" or game.state == "settings" or game.state == "credits" then
        self:render_intro(game)
    elseif game.state == "gameover" then
        self:render_gameover(game)
    else
        self:render_gameplay(game)
    end

    local modern_overlay = self:is_modern_overlay(game)
    -- Draw custom VGA pixel-art mouse cursor on top of everything (skip on canvas if HD overlay draws its own)
    if not modern_overlay then
        self:render_mouse_cursor(game)
    end

    love.graphics.setCanvas()

    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.canvas, ox, oy, 0, scale, scale)

    -- Flush translated Unicode HUD texts at crisp native resolution!
    if #self.hud_unicode_queue > 0 then
        self:ensure_hud_font(5.2 * scale)
        local f = self.hud_font
        local rtl = i18n.is_rtl()
        love.graphics.setFont(f)
        local fh = f:getHeight()
        for _, it in ipairs(self.hud_unicode_queue) do
            local tw = f:getWidth(it.text)
            local maxw = math.max(it.w * scale, 24)
            local xscale = (tw > maxw and tw > 0) and (maxw / tw) or 1.0
            local draw_w = tw * xscale
            local sx = rtl
                and math.floor(ox + it.x * scale + math.max(0, maxw - draw_w))
                or  math.floor(ox + it.x * scale)
            local sy = math.floor(oy + it.y * scale + (5 * scale - fh) * 0.5)
            love.graphics.setColor(0, 0, 0, 0.75)
            love.graphics.print(it.text, sx + 1, sy + 1, 0, xscale, 1)
            set_pal_color(it.fg)
            love.graphics.print(it.text, sx, sy, 0, xscale, 1)
        end
        love.graphics.setColor(1, 1, 1, 1)
        self.hud_unicode_queue = {}
    end

    -- Optional retro CRT scanlines (F3)
    if self.scanlines then
        local dw = lay.vw * scale
        local dh = lay.vh * scale
        love.graphics.setColor(0, 0, 0, 0.24)
        local step = math.max(2, math.floor(scale))
        for sy = oy, oy + dh - 1, step do
            love.graphics.rectangle("fill", ox, sy, dw, 1)
        end
        love.graphics.setColor(1, 1, 1, 1)
    end

    -- Native-HD Modern in-game ESC menu & popup modal drawn crisp over the battlefield!
    if modern_overlay then
        if game.state == "game_menu" then
            self.menu_ui:render_game_menu(game, ww, wh)
        elseif game.state == "popup" then
            self.menu_ui:render_popup(game, ww, wh)
        end
        if mx >= 0 and my >= 0 and mx < ww and my < wh then
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(self.cursor_arrow, math.floor(mx), math.floor(my), 0, 2, 2)
        end
    end
end

-- Max HP lookup per unit_type for health bars
local MAX_HP = {
    [1]=20, [2]=85, [3]=180, [4]=150, [5]=50, [6]=100, [7]=180, [8]=10, [9]=20, [10]=45,
    [20]=200, [21]=100, [22]=150, [23]=75, [24]=125, [25]=175, [26]=220, [27]=145,
    [30]=100, [32]=180, [33]=250, [34]=100, [35]=200, [36]=150, [37]=250, [38]=175, [39]=150,
}

function M:update_minimap(game)
    local map = game.map
    local lut = palette.RADAR_LUT
    local pal = palette.ACTIVE
    local fog_on = game.fog_of_war
    local fm = game.fog_map
    local c_land   = pal[79]  or {0.09, 0.43, 0.27}
    local c_water  = pal[5]   or {0.0, 0.0, 0.67}
    local c_rock   = pal[8]   or {0.33, 0.33, 0.33}
    local c_lava   = pal[9]   or {1.0, 0.33, 0.33}
    local c_player = pal[11]  or {0.33, 1.0, 0.33}
    local c_enemy  = pal[9]   or {1.0, 0.33, 0.33}

    for my = 0, 63 do
        local row = (my * 2) * 256
        for mx = 0, 127 do
            local key = row + mx * 2
            local fv = fog_on and (fm[key] or 0) or 2
            if fv == 0 then
                self.minimap_data:setPixel(mx, my, 0, 0, 0, 1)
            else
                local t = map[key] or 0
                local m = lut[t] or 0
                local col = c_land
                if band(m, 1) ~= 0 then col = c_water
                elseif band(m, 4) ~= 0 then col = c_lava
                elseif band(m, 2) ~= 0 then col = c_rock
                end
                local dim = (fv == 1) and 0.55 or 1.0
                self.minimap_data:setPixel(mx, my, col[1] * dim, col[2] * dim, col[3] * dim, 1)
            end
        end
    end

    -- Plot player units/buildings (team colors in MP, green in SP) and visible enemies
    local tc_list = MenuUI.TEAM_COLORS
    for u = 0, 195 do
        if game.unit_type[u] ~= 0 then
            local ux, uy = game.unit_x[u], game.unit_y[u]
            local is_friend = game:is_friendly_unit(u, game.local_player)
            local show = is_friend or (not fog_on) or ((fm[uy * 256 + ux] or 0) == 2)
            if show then
                local mx = math.min(127, math.max(0, math.floor(ux / 2)))
                local my = math.min(63, math.max(0, math.floor(uy / 2)))
                local r, g, b
                if game.mp_active then
                    local own = game.unit_owner[u] or 0
                    if own >= 1 and own <= 4 then
                        local tc = tc_list[game.player_color[own] or own] or tc_list[1]
                        r, g, b = tc.r, tc.g, tc.b
                    else
                        r, g, b = c_enemy[1], c_enemy[2], c_enemy[3]
                    end
                else
                    local col = (u < 64) and c_player or c_enemy
                    r, g, b = col[1], col[2], col[3]
                end
                self.minimap_data:setPixel(mx, my, r, g, b, 1)
                if game.unit_type[u] >= 20 then
                    if mx < 127 then self.minimap_data:setPixel(mx + 1, my, r, g, b, 1) end
                    if my < 63  then self.minimap_data:setPixel(mx, my + 1, r, g, b, 1) end
                end
            end
        end
    end

    self.minimap_img:replacePixels(self.minimap_data)
end

function M:render_mouse_cursor(game)
    -- In Classic mode, hide the mouse cursor during gameplay (keep it on menus)
    if game.control_mode == "classic" and game.state == "playing" then return end
    local vx, vy = self.mouse_vx, self.mouse_vy
    if vx < 0 or vy < 0 or vx >= self.vw or vy >= self.vh then return end
    love.graphics.setColor(1, 1, 1, 1)
    local use_target = (game.state == "playing" and game.browse_mode)
    if use_target then
        love.graphics.draw(self.cursor_target, math.floor(vx) - 6, math.floor(vy) - 6)
    else
        love.graphics.draw(self.cursor_arrow, math.floor(vx), math.floor(vy))
    end
end

function M:screen_to_virtual(mx, my)
    if not self.view_scale or self.view_scale <= 0 then return -1, -1 end
    return (mx - self.view_ox) / self.view_scale, (my - self.view_oy) / self.view_scale
end

function M:render_intro(game)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.menu_img, 0, 0)

    if game.state == "credits" then
        self:draw_rect(64, 100, 192, 100, M.C.BLACK)
        local credits = game:get_credits_lines()
        local y = 104
        for _, line in ipairs(credits) do
            if y < 190 then
                self:draw_text(line, 68, y, M.C.WHITE, M.C.BLACK)
            end
            y = y + 7
        end
        self:draw_text("PRESS ANY KEY", 104, 192, M.C.WHITE, M.C.NORM)
        return
    end

    local items = game:get_active_menu_items()
    local bx, by = 96, 142
    if #items > 5 then
        self:draw_rect(94, 140, 132, #items * 6 + 4, M.C.BLACK)
    end
    for i, label in ipairs(items) do
        local is_sel = (i == game.menu_sel)
        self:draw_text(label, bx, by + (i - 1) * 6, M.C.WHITE, is_sel and M.C.NORM_BRIGHT or M.C.BLACK)
    end
end

function M:render_gameplay(game)
    local lay = self.layout
    local hx = lay.hud_x
    local hby = lay.hud_bot_y -- 154 in classic, vh-46 in dynamic
    local by_off = hby - 154  -- vertical delta for bottom HUD elements

    if lay.dynamic then
        -- Extend metallic frame seamlessly across full top & bottom bars
        self:draw_rect(0, 0, lay.vw, 10, M.C.FRAME)
        self:draw_rect(0, 0, lay.vw, 1, M.C.GRAY_LIGHT)
        self:draw_rect(0, 9, lay.vw, 1, M.C.GRAY_DARK)

        self:draw_rect(0, hby, lay.vw, 46, M.C.FRAME)
        self:draw_rect(0, hby, lay.vw, 1, M.C.GRAY_LIGHT)
        self:draw_rect(0, hby + 9, lay.vw, 1, M.C.GRAY_DARK)

        -- Blit authentic SCREEN1.VGA top & bottom HUD artwork centered
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.game_img, self.hud_top_quad, hx, 0)
        love.graphics.draw(self.game_img, self.hud_bot_quad, hx, hby)

        -- Subtle zoom & speed indicator on far right of top bar if space allows
        if lay.vw >= 410 then
            local spd = (game.game_speed and game.game_speed ~= 1.0) and string.format("%.1fX ", game.game_speed) or ""
            local tag = spd .. string.format("%dX", self.zoom)
            self:draw_text(tag, lay.vw - #tag * 8 - 4, 2, M.C.WHITE, M.C.FRAME)
        end
    else
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.game_img, 0, 0)
    end

    local ts = self:get_tileset(game.tile_set)

    -- Top HUD: Minerals, Gas, Energy, Clock
    self:draw_text(string.format("%03d", game.qty_minerals), hx + 40, 2, M.C.WHITE, M.C.FRAME)
    self:draw_text(string.format("%03d", game.qty_gas), hx + 120, 2, M.C.WHITE, M.C.FRAME)
    self:draw_text(string.format("%03d", game.qty_energy), hx + 200, 2, M.C.WHITE, M.C.FRAME)
    self:draw_text(game:get_clock_string(), hx + 248, 2, M.C.WHITE, M.C.FRAME)

    -- Coordinates of selected unit
    local su = game.selected_unit
    local ux = game.unit_x[su] or 0
    local uy = game.unit_y[su] or 0
    self:draw_text(string.format("%03d", ux), hx + 40, hby + 3, M.C.WHITE, M.C.FRAME)
    self:draw_text(string.format("%03d", uy), hx + 84, hby + 3, M.C.WHITE, M.C.FRAME)

    -- Playfield or Radar Scan
    if game.state == "radar" then
        self:draw_rect(0, 10, lay.vw, hby - 10, M.C.BLACK)
        local rx = math.floor((lay.vw - 256) / 2)
        local ry = 10 + math.floor(((hby - 10) - 144) / 2)
        self:draw_text("RADAR SCAN RESULTS", rx, ry, M.C.WHITE, M.C.NORM)
        self:draw_text(game.radar_title or "", rx, ry + 6, M.C.WHITE, M.C.BLACK)
        set_pal_color(M.C.RADAR_FRAME)
        love.graphics.rectangle("line", rx - 0.5, ry + 13.5, 257, 129)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.radar_img, rx, ry + 14)
    else
        -- Clear playfield area
        self:draw_rect(0, 10, lay.vw, hby - 10, M.C.BLACK)

        local under_lookup = nil
        if game.video_trans then
            under_lookup = {}
            for i = 0, 211 do
                if game.unit_type[i] ~= 0 then
                    local key = game.unit_y[i] * 256 + game.unit_x[i]
                    under_lookup[key] = game.unit_tile_under[i] or 1
                end
            end
        end

        local tw = lay.tiles_w
        local th = lay.tiles_h
        local ox = game.map_offs_x
        local oy = game.map_offs_y
        local map = game.map
        local trans_tbl = palette.TRANSPARENCY
        local fog_on = game.fog_of_war
        local fm = game.fog_map

        for cy = 0, th - 1 do
            local my = oy + cy
            if my >= 0 and my <= 127 then
                local row = my * 256
                local py = lay.pf_y + cy * 16
                for cx = 0, tw - 1 do
                    local mx = ox + cx
                    if mx >= 0 and mx <= 255 then
                        local px = lay.pf_x + cx * 16
                        local key = row + mx
                        local fv = fog_on and (fm[key] or 0) or 2
                        if fv == 0 then
                            -- Unexplored shroud
                            self:draw_rect(px, py, 16, 16, M.C.BLACK)
                        else
                            local tile = map[key] or 0
                            -- Hide enemy mobile units in explored-but-not-visible fog
                            if fv == 1 and under_lookup and tile >= 0xA8 and tile <= 0xAF then
                                tile = under_lookup[key] or 1
                            end
                            if game.video_trans and trans_tbl[tile] then
                                local bg_tile = (under_lookup and under_lookup[key]) or 1
                                if trans_tbl[bg_tile] then bg_tile = 1 end
                                self:draw_tile(ts, bg_tile, px, py, false)
                                self:draw_tile(ts, tile, px, py, true)
                            else
                                self:draw_tile(ts, tile, px, py, false)
                            end
                            if fv == 1 then
                                love.graphics.setColor(0, 0, 0, 0.45)
                                love.graphics.rectangle("fill", px, py, 16, 16)
                                love.graphics.setColor(1, 1, 1, 1)
                            end
                        end
                    end
                end
            end
        end

        -- Draw projectiles, small explosions, and nuclear missiles as overlay sprites
        for i = 196, 211 do
            local ut = game.unit_type[i]
            if ut == 28 or ut == 29 then
                local mx, my = game.unit_x[i], game.unit_y[i]
                local vis = (not fog_on) or ((fm[my * 256 + mx] or 0) == 2)
                local cx = mx - ox
                local cy = my - oy
                if vis and cx >= 0 and cx < tw and cy >= 0 and cy < th then
                    local px = lay.pf_x + cx * 16
                    local py = lay.pf_y + cy * 16
                    self:draw_tile(ts, game.unit_tile[i], px, py, true)
                end
            elseif ut == 31 then
                local mx = game.unit_x[i]
                local my = game.unit_y[i]
                local h = game.unit_gen_a[i]
                local cx = mx - ox
                local cy = my - oy
                if cx >= 0 and cx < tw and cy >= 0 and cy < th then
                    local px = lay.pf_x + cx * 16
                    local py = lay.pf_y + cy * 16 - h * 2
                    if py >= 10 and py < hby - 8 then
                        self:draw_tile(ts, 0xDF, px, py, true)
                    end
                end
            end
        end

        local is_modern = (game.control_mode == "modern")

        -- Modern-only overlays: team badges, HP bars, squad brackets, click pings, box select, tile hover
        if is_modern then
            -- Draw MP team color badges + HP bars & on-map production/construction progress bars
            for i = 0, 195 do
                local ut = game.unit_type[i]
                if ut ~= 0 then
                    local ux_i, uy_i = game.unit_x[i], game.unit_y[i]
                    local is_friend = game:is_friendly_unit(i, game.local_player)
                    local vis = is_friend or (not fog_on) or ((fm[uy_i * 256 + ux_i] or 0) == 2)
                    local cx = ux_i - ox
                    local cy = uy_i - oy
                    if vis and cx >= 0 and cx < tw and cy >= 0 and cy < th then
                        if game.mp_active then
                            local own = game.unit_owner[i] or 0
                            if own >= 1 and own <= 4 then
                                local tc = MenuUI.TEAM_COLORS[game.player_color[own] or own] or MenuUI.TEAM_COLORS[1]
                                local px_i = lay.pf_x + cx * 16
                                local py_i = lay.pf_y + cy * 16
                                love.graphics.setColor(0, 0, 0, 0.85)
                                love.graphics.rectangle("fill", px_i, py_i, 5, 5)
                                love.graphics.setColor(tc.r, tc.g, tc.b, 1)
                                love.graphics.rectangle("fill", px_i + 1, py_i + 1, 3, 3)
                            end
                        end
                        local is_big = (i >= 20 and i < 64) or (i >= 128 and ut ~= 30 and ut ~= 34)
                        local bw = is_big and 28 or 14
                        local px = lay.pf_x + cx * 16 + (is_big and 2 or 1)
                        local py = lay.pf_y + cy * 16 + 1

                        local max_hp = MAX_HP[ut] or 100
                        local hp = game.unit_health[i] or max_hp
                        local is_hovered = (game.hover_cx == cx and game.hover_cy == cy)
                        local is_sel = (i == su) or (game.selected_group and game.selected_group[i])
                        if hp < max_hp or is_hovered or is_sel then
                            local ratio = math.max(0, math.min(1, hp / max_hp))
                            local fill_w = math.max(1, math.floor(bw * ratio))
                            local col = (ratio > 0.6) and 11 or ((ratio > 0.3) and 10 or 9)
                            set_pal_color(M.C.BLACK)
                            love.graphics.rectangle("fill", px - 1, py - 1, bw + 2, 3)
                            set_pal_color(col)
                            love.graphics.rectangle("fill", px, py, fill_w, 1)
                        end

                        -- On-map progress bar for working player units/buildings
                        local wk = game.unit_working[i] or 0
                        if i < 64 and wk > 0 then
                            local wy = lay.pf_y + cy * 16 + (is_big and 29 or 13)
                            local pr = math.max(0, math.min(1, wk / 10))
                            local pw = math.max(1, math.floor(bw * pr))
                            set_pal_color(M.C.BLACK)
                            love.graphics.rectangle("fill", px - 1, wy - 1, bw + 2, 3)
                            set_pal_color(M.C.NORM_BRIGHT)
                            love.graphics.rectangle("fill", px, wy, pw, 1)
                        end
                    end
                end
            end

            -- Draw selected squad brackets (box select group)
            if game.selected_group then
                for u, _ in pairs(game.selected_group) do
                    if game.unit_type[u] ~= 0 then
                        local cx = game.unit_x[u] - ox
                        local cy = game.unit_y[u] - oy
                        if cx >= 0 and cx < tw and cy >= 0 and cy < th then
                            self:draw_cursor(cx, cy, false, 11)
                        end
                    end
                end
            end

            -- Draw Rally Point flag if selected Factory/HQ has one set
            local rp = game.rally_points and game.rally_points[su]
            if rp then
                local rcx = rp.x - ox
                local rcy = rp.y - oy
                if rcx >= 0 and rcx < tw and rcy >= 0 and rcy < th then
                    local rx = lay.pf_x + rcx * 16 + 8
                    local ry = lay.pf_y + rcy * 16 + 8
                    set_pal_color(M.C.NORM_BRIGHT)
                    love.graphics.rectangle("fill", rx - 1, ry - 5, 1, 10)
                    love.graphics.rectangle("fill", rx, ry - 5, 5, 4)
                    set_pal_color(M.C.WHITE)
                    love.graphics.rectangle("line", rx - 4.5, ry + 1.5, 9, 5)
                end
            end

            -- Draw animated click order pings (green = move, red = attack)
            if game.pings then
                for _, ping in ipairs(game.pings) do
                    local cx = ping.x - ox
                    local cy = ping.y - oy
                    if cx >= 0 and cx < tw and cy >= 0 and cy < th then
                        local px = lay.pf_x + cx * 16 + 8
                        local py = lay.pf_y + cy * 16 + 8
                        local rad = math.max(2, math.floor(ping.t * 14))
                        set_pal_color(ping.kind == "attack" and 9 or 11)
                        love.graphics.rectangle("line", px - rad + 0.5, py - rad + 0.5, rad * 2 - 1, rad * 2 - 1)
                    end
                end
            end

            -- Draw box-select drag rectangle
            if game.box_drag and game.box_drag.active then
                local b = game.box_drag
                local rx = math.min(b.x1, b.x2)
                local ry = math.min(b.y1, b.y2)
                local rw = math.abs(b.x2 - b.x1)
                local rh = math.abs(b.y2 - b.y1)
                if rw >= 3 or rh >= 3 then
                    set_pal_color(11, 0.18)
                    love.graphics.rectangle("fill", rx, ry, rw, rh)
                    set_pal_color(11, 1.0)
                    love.graphics.rectangle("line", rx + 0.5, ry + 0.5, rw, rh)
                end
            end

            -- Subtle mouse tile hover highlight in normal playing mode
            if game.state == "playing" and not game.browse_mode
               and not (game.box_drag and game.box_drag.active)
               and game.hover_cx and game.hover_cx >= 0 and game.hover_cx < tw
               and game.hover_cy and game.hover_cy >= 0 and game.hover_cy < th then
                self:draw_cursor(game.hover_cx, game.hover_cy, false, M.C.GRAY_LIGHT)
            end
        end

        -- Draw browse cursor or selected unit highlight
        if game.browse_mode then
            self:draw_cursor(game.browse_cx, game.browse_cy, game.big_cursor_mode, M.C.YELLOW)
        elseif game.hilite_mode > 0 and (game.hilite_mode % 2 == 1) then
            local hx_u = ux - ox
            local hy_u = uy - oy
            if hx_u >= 0 and hx_u < tw and hy_u >= 0 and hy_u < th then
                local is_big = (su >= 20 and su < 64) or (su >= 128 and game.unit_type[su] ~= 30 and game.unit_type[su] ~= 34)
                self:draw_cursor(hx_u, hy_u, is_big, M.C.WHITE)
            end
        end

        -- Live clickable minimap: docked inside bottom-right HUD bar when space allows!
        if is_modern and lay.dynamic and game.show_minimap then
            self.minimap_timer = self.minimap_timer - 1
            if self.minimap_timer <= 0 then
                self:update_minimap(game)
                self.minimap_timer = 15
            end
            local right_space = lay.vw - (hx + 320)
            local mmx, mmy, mmw, mmh
            if right_space >= 88 then
                -- Docked seamlessly inside the 46px bottom HUD bar (84x42 = exact 2:1 map ratio)
                mmw, mmh = 84, 42
                mmx = lay.vw - mmw - 4
                mmy = hby + 2
            elseif lay.vw >= 380 and (hby - 10) >= 80 then
                -- Fallback floating minimap on narrow windows
                mmw, mmh = 128, 64
                mmx = lay.vw - 132
                mmy = hby - 68
            end
            if mmx then
                self.minimap_rect = { x = mmx, y = mmy, w = mmw, h = mmh }
                -- Recessed retro bezel
                self:draw_rect(mmx - 1, mmy - 1, mmw + 2, mmh + 2, M.C.BLACK)
                set_pal_color(M.C.GRAY_DARK)
                love.graphics.rectangle("line", mmx - 1.5, mmy - 1.5, mmw + 3, mmh + 3)
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.draw(self.minimap_img, mmx, mmy, 0, mmw / 128, mmh / 64)
                -- White camera viewport box on minimap
                local sx_m = mmw / 256
                local sy_m = mmh / 128
                local vx1 = mmx + math.floor(ox * sx_m)
                local vy1 = mmy + math.floor(oy * sy_m)
                local vw1 = math.max(3, math.floor(tw * sx_m))
                local vh1 = math.max(3, math.floor(th * sy_m))
                set_pal_color(M.C.WHITE)
                love.graphics.rectangle("line", vx1 + 0.5, vy1 + 0.5, vw1, vh1)
                love.graphics.setColor(1, 1, 1, 1)
            else
                self.minimap_rect = nil
            end
        else
            self.minimap_rect = nil
        end

        -- Left-side docked quick-action panel (balances the docked minimap on widescreen!)
        if is_modern and lay.dynamic and hx >= 88 then
            local qx, qy = 4, hby + 2
            self:draw_rect(qx, qy, 82, 42, M.C.BLACK)
            set_pal_color(M.C.GRAY_DARK)
            love.graphics.rectangle("line", qx - 0.5, qy - 0.5, 83, 43)
            self:draw_text(string.format("U:%02d B:%02d", game.unit_count_plunits, game.unit_count_plbldg), qx + 4, qy + 3, M.C.WHITE, M.C.BLACK)

            local btns = {
                { label = "UNIT", key = "tab",      x = qx + 2,  y = qy + 13, w = 38, h = 12 },
                { label = "BLDG", key = "pagedown", x = qx + 42, y = qy + 13, w = 38, h = 12 },
                { label = "CTR ", key = "c",        x = qx + 2,  y = qy + 27, w = 38, h = 12 },
                { label = "MENU", key = "escape",   x = qx + 42, y = qy + 27, w = 38, h = 12 },
            }
            self.quick_btns = btns
            for i, b in ipairs(btns) do
                local hov = (game.hover_quick_btn == i)
                self:draw_rect(b.x, b.y, b.w, b.h, hov and M.C.NORM_BRIGHT or M.C.NORM)
                set_pal_color(M.C.GRAY_LIGHT)
                love.graphics.rectangle("line", b.x + 0.5, b.y + 0.5, b.w - 1, b.h - 1)
                self:draw_text(b.label, b.x + 3, b.y + 4, M.C.WHITE, nil)
            end
        else
            self.quick_btns = nil
        end
    end

    -- Info message window (bottom-left of 320px HUD block)
    -- Shows hovered command name + build cost/hint in Modern mode; otherwise message log!
    self:draw_rect(hx, by_off + 176, 114, 24, M.C.BLACK)
    local cmd_info = game:get_hovered_command_info()
    if cmd_info then
        self:draw_text((cmd_info.name or ""):sub(1, 14), hx, by_off + 176, M.C.YELLOW, M.C.BLACK)
        if cmd_info.has_cost then
            local c_min = (game.qty_minerals >= cmd_info.min) and M.C.WHITE or M.C.ALT_BRIGHT
            local c_gas = (game.qty_gas >= cmd_info.gas) and M.C.WHITE or M.C.ALT_BRIGHT
            local c_nrg = (game.qty_energy >= cmd_info.nrg) and M.C.WHITE or M.C.ALT_BRIGHT
            self:draw_text(string.format("MIN:%03d GAS:%02d", cmd_info.min, cmd_info.gas), hx, by_off + 182, c_min, M.C.BLACK)
            self:draw_text(string.format("ENERGY:%03d    ", cmd_info.nrg), hx, by_off + 188, (c_gas == M.C.ALT_BRIGHT or c_nrg == M.C.ALT_BRIGHT) and M.C.ALT_BRIGHT or M.C.WHITE, M.C.BLACK)
        elseif cmd_info.hint then
            self:draw_text(cmd_info.hint:sub(1, 14), hx, by_off + 184, M.C.GRAY_LIGHT, M.C.BLACK)
        end
    else
        for i = 1, 3 do
            local msg = game.info_msgs[i] or ""
            if #msg > 0 then
                self:draw_text(msg:sub(1, 14), hx, by_off + 176 + (i - 1) * 6, M.C.WHITE, M.C.BLACK)
            end
        end
    end

    -- Status window & Command window
    self:render_status_window(game, ts, hx, by_off)
    self:render_command_window(game, ts, hx, by_off)

    -- In-game ESC menu or popup overlay (Classic DOS mode only; Modern draws native-HD modal!)
    if game.state == "game_menu" and not self:is_modern_overlay(game) then
        local items = game:get_active_menu_items()
        local mw, mh = 136, #items * 6 + 4
        local mx = math.floor((lay.vw - mw) / 2)
        local my = math.floor((hby - mh) / 2)
        self.menu_box_x = mx + 4
        self.menu_box_y = my + 2
        self:draw_rect(mx, my, mw, mh, M.C.BLACK)
        set_pal_color(M.C.GRAY_LIGHT)
        love.graphics.rectangle("line", mx - 0.5, my - 0.5, mw + 1, mh + 1)
        for i, label in ipairs(items) do
            local is_sel = (i == game.menu_sel)
            self:draw_text(label, mx + 4, my + 2 + (i - 1) * 6, M.C.WHITE, is_sel and M.C.NORM_BRIGHT or M.C.BLACK)
        end
    elseif game.state == "popup" and not self:is_modern_overlay(game) then
        local mw, mh = 136, 56
        local mx = math.floor((lay.vw - mw) / 2)
        local my = math.floor((hby - mh) / 2)
        self:draw_rect(mx, my, mw, mh, M.C.BLACK)
        set_pal_color(M.C.GRAY_LIGHT)
        love.graphics.rectangle("line", mx - 0.5, my - 0.5, mw + 1, mh + 1)
        for i, line in ipairs(game.popup_lines or {}) do
            self:draw_text(line, mx + 12, my + 16 + (i - 1) * 6, M.C.WHITE, M.C.BLACK)
        end
    end
end

function M:render_status_window(game, ts, hx, by_off)
    self:draw_rect(hx + 120, by_off + 164, 100, 36, M.C.BLACK)

    if game.browse_mode then
        self:draw_text("BROWSE MODE", hx + 120, by_off + 164, M.C.WHITE, M.C.BLACK)
        local t = game.selected_tile or 0
        local tname = (game.tiledata.names[t] or ""):sub(1, 12)
        self:draw_text(tname, hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
        self:draw_tile(ts, t, hx + 160, by_off + 170, false)
        return
    end

    local su = game.selected_unit
    local ut = game.unit_type[su]
    if ut == 0 then return end

    local tile = game.unit_tile[su] or 0
    local tname = (game.tiledata.names[tile] or ""):sub(1, 12)
    self:draw_text(tname, hx + 120, by_off + 164, M.C.WHITE, M.C.BLACK)
    self:draw_tile(ts, tile, hx + 120, by_off + 170, false)
    self:draw_text("HEALTH=", hx + 140, by_off + 170, M.C.WHITE, M.C.BLACK)
    self:draw_text(string.format("%03d", game.unit_health[su] or 0), hx + 196, by_off + 170, M.C.WHITE, M.C.BLACK)
    self:draw_text("UNIT #=", hx + 140, by_off + 176, M.C.WHITE, M.C.BLACK)
    self:draw_text(string.format("%03d", su), hx + 196, by_off + 176, M.C.WHITE, M.C.BLACK)

    local working = game.unit_working[su] or 0
    if working > 0 then
        local q = game.build_queue and game.build_queue[su]
        local qn = q and #q or 0
        if qn > 0 then
            self:draw_text(string.format("WORK +%dQ", qn), hx + 136, by_off + 188, M.C.WHITE, M.C.NORM)
        else
            self:draw_text("WORKING", hx + 140, by_off + 188, M.C.WHITE, M.C.NORM)
        end
        local bar = ""
        for i = 0, 9 do
            bar = bar .. (i < working - 1 and "#" or "-")
        end
        self:draw_text(bar, hx + 128, by_off + 194, M.C.WHITE, M.C.BLACK)
        return
    end

    if ut == 1 then
        local carry = game.unit_gen_c[su] or 0
        if carry ~= 0 then
            self:draw_text("CARRYING:", hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
            self:draw_tile(ts, carry, hx + 192, by_off + 182, false)
        end
    elseif ut == 20 then
        self:draw_text("VEHICLES:", hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
        self:draw_text("BUILDNGS:", hx + 120, by_off + 194, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("%03d", game.unit_count_plunits), hx + 192, by_off + 188, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("%03d", game.unit_count_plbldg), hx + 192, by_off + 194, M.C.WHITE, M.C.BLACK)
    elseif ut == 22 then
        self:draw_text("CONNECTED", hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
        self:draw_text("PANELS:", hx + 120, by_off + 194, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("%03d", game.unit_gen_a[su] or 0), hx + 176, by_off + 194, M.C.WHITE, M.C.BLACK)
    elseif ut == 23 then
        local conn = game.unit_gen_a[su] or 0
        if conn ~= 0 then
            self:draw_text("POWERING", hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
            self:draw_text("UNIT:", hx + 120, by_off + 194, M.C.WHITE, M.C.BLACK)
            self:draw_text(string.format("%03d", conn), hx + 176, by_off + 194, M.C.WHITE, M.C.BLACK)
        else
            self:draw_text("NOT", hx + 156, by_off + 188, M.C.WHITE, M.C.ALT)
            self:draw_text("CONNECTED!", hx + 128, by_off + 194, M.C.WHITE, M.C.ALT)
        end
    elseif ut == 26 then
        if (game.unit_gen_a[su] or 0) ~= 0 then
            self:draw_text(" ARMED ", hx + 152, by_off + 182, M.C.WHITE, M.C.ALT)
        end
        self:draw_text("--TARGET--", hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("X=%03d Y=%03d", game.unit_dest_x[su] or 0, game.unit_dest_y[su] or 0), hx + 120, by_off + 194, M.C.WHITE, M.C.BLACK)
    elseif ut == 27 then
        if game.unit_ai[su] == 8 then
            self:draw_text("SEARCHING", hx + 120, by_off + 188, M.C.WHITE, M.C.BLACK)
            self:draw_text("FOR MINERALS", hx + 120, by_off + 194, M.C.WHITE, M.C.BLACK)
        end
    end
end

function M:render_command_window(game, ts, hx, by_off)
    local cmd_x = hx + 224
    local cmd_y = by_off + 164
    self:draw_rect(cmd_x, cmd_y, 96, 36, M.C.BLACK)

    -- Classic mode keeps the authentic 6-line DOS text command list
    if game.control_mode == "classic" then
        local lines = game:get_visible_command_entries()
        for i, item in ipairs(lines) do
            self:draw_text(item[1], cmd_x, cmd_y + (i - 1) * 6, M.C.WHITE, item[2] or M.C.BLACK)
        end
        return
    end

    -- Modern mode: 4x2 pixel-art icon button grid (24x18 per slot)
    local acts = game:get_command_actions()
    if #acts == 0 then
        -- Fall back to informational text when no clickable actions exist (e.g. Smelter hint)
        local lines = game:get_visible_command_entries()
        for i, item in ipairs(lines) do
            self:draw_text(item[1], cmd_x, cmd_y + (i - 1) * 6, M.C.GRAY_LIGHT, item[2] or M.C.BLACK)
        end
        return
    end

    local su = game.selected_unit
    for i = 1, math.min(#acts, 8) do
        local a = acts[i]
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local bx = cmd_x + col * 24
        local by = cmd_y + row * 18
        local bw, bh = 23, 17
        local is_hover = (game.hover_cmd_row == i)
        local affordable = game:can_afford_cost(a.cost_id)

        -- Button background
        local bg
        if is_hover then
            bg = a.danger and M.C.ALT_BRIGHT or M.C.NORM_BRIGHT
        else
            bg = a.danger and M.C.ALT or M.C.NORM
        end
        self:draw_rect(bx, by, bw, bh, bg)

        -- Crisp retro bevel border (top/left highlight, bottom/right shadow)
        set_pal_color(is_hover and M.C.YELLOW or M.C.GRAY_LIGHT)
        love.graphics.rectangle("fill", bx, by, bw, 1)
        love.graphics.rectangle("fill", bx, by, 1, bh)
        set_pal_color(is_hover and M.C.WHITE or M.C.GRAY_DARK)
        love.graphics.rectangle("fill", bx, by + bh - 1, bw, 1)
        love.graphics.rectangle("fill", bx + bw - 1, by, 1, bh)

        -- 16x16 icon or authentic game sprite
        local ix, iy = bx + 1, by + 1
        if a.bldg_tile then
            self:draw_tile_big_half(ts, a.bldg_tile, ix, iy)
        elseif a.tile then
            self:draw_tile(ts, a.tile, ix, iy, not a.opaque)
        elseif a.icon and self.action_icons and self.action_icons[a.icon] then
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(self.action_icons[a.icon], ix, iy)
        end

        -- Dim unaffordable items so players can tell at a glance
        if not affordable then
            love.graphics.setColor(0, 0, 0, 0.58)
            love.graphics.rectangle("fill", bx + 1, by + 1, bw - 2, bh - 2)
        end

        -- Hotkey letter in bottom-right corner
        if a.badge then
            love.graphics.setColor(0, 0, 0, 0.78)
            love.graphics.rectangle("fill", bx + 15, by + 10, 7, 6)
            self:draw_text(a.badge, bx + 16, by + 11, affordable and M.C.WHITE or M.C.GRAY_LIGHT, nil)
        end

        -- Live production queue count badge in top-right corner (Factory & HQ)
        if a.prod_ai then
            local qcnt = game:get_production_count(su, a.prod_ai)
            if qcnt > 0 then
                local qtxt = tostring(math.min(qcnt, 9))
                love.graphics.setColor(0, 0, 0, 0.85)
                love.graphics.rectangle("fill", bx + 15, by + 1, 7, 6)
                self:draw_text(qtxt, bx + 16, by + 2, M.C.YELLOW, nil)
            end
        end
    end
end

function M:render_gameover(game)
    local ts = self:get_tileset(game.tile_set)
    local humans_win
    if game.mp_active then
        humans_win = (game.player_team[game.local_player] == game.mp_winner_team)
    else
        humans_win = (game.unit_count_plbldg > 0)
    end

    if game.mp_active then
        if humans_win then
            self:draw_text("MULTIPLAYER - VICTORY!", 72, 6, M.C.WHITE, M.C.NORM)
        else
            self:draw_text("MULTIPLAYER - DEFEAT!", 76, 6, M.C.WHITE, M.C.ALT)
        end
    elseif humans_win then
        self:draw_text("GAME OVER - HUMANS WIN!", 68, 6, M.C.WHITE, M.C.NORM)
    else
        self:draw_text("GAME OVER - PROTOIDS WIN!", 60, 6, M.C.WHITE, M.C.ALT)
    end

    self:draw_text("HUMANS", 48, 24, M.C.WHITE, M.C.BLACK)
    self:draw_text("PROTOIDS", 200, 24, M.C.WHITE, M.C.BLACK)

    set_pal_color(M.C.WHITE)
    love.graphics.rectangle("fill", 16, 32, 288, 1)
    love.graphics.rectangle("fill", 148, 34, 1, 60)

    self:draw_tile_big(ts, 0x7C, 16, 40)
    self:draw_tile_big(ts, 0xCC, 168, 40)
    self:draw_tile(ts, 0x57, 16, 80, false)
    self:draw_tile(ts, 0xAB, 168, 80, false)

    self:draw_text("BUILDINGS", 56, 40, M.C.WHITE, M.C.BLACK)
    self:draw_text("=" .. string.format("%03d", game.unit_count_plbldg), 56, 48, M.C.WHITE, M.C.BLACK)
    self:draw_text("BUILDINGS", 208, 40, M.C.WHITE, M.C.BLACK)
    self:draw_text("=" .. string.format("%03d", game.unit_count_enbldg), 208, 48, M.C.WHITE, M.C.BLACK)

    self:draw_text("GROUND UNITS", 40, 80, M.C.WHITE, M.C.BLACK)
    self:draw_text("=" .. string.format("%03d", game.unit_count_plunits), 40, 88, M.C.WHITE, M.C.BLACK)
    self:draw_text("GROUND UNITS", 192, 80, M.C.WHITE, M.C.BLACK)
    self:draw_text("=" .. string.format("%03d", game.unit_count_enunits), 192, 88, M.C.WHITE, M.C.BLACK)

    self:draw_text("ELAPSED TIME", 16, 120, M.C.WHITE, M.C.BLACK)
    self:draw_text(game:get_clock_string(), 120, 120, M.C.WHITE, M.C.BLACK)

    self:draw_text("REMAINING RESOURCES:", 16, 136, M.C.WHITE, M.C.BLACK)
    self:draw_text("MINERALS:" .. string.format("%03d", game.qty_minerals), 176, 144, M.C.WHITE, M.C.BLACK)
    self:draw_text("GAS:" .. string.format("%03d", game.qty_gas), 216, 152, M.C.WHITE, M.C.BLACK)
    self:draw_text("ENERGY:" .. string.format("%03d", game.qty_energy), 192, 160, M.C.WHITE, M.C.BLACK)

    self:draw_text("PRESS -M- TO RETURN TO THE MAIN MENU", 16, 180, M.C.WHITE, M.C.NORM)
end

return M
