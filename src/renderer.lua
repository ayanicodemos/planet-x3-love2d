-- 320x200 Pixel-Perfect VGA Renderer for Planet X3 LÖVE2D Port
-- Coordinates and colors match src/maingame/coords.s and src/maingame/modevars.s (mode_vars_vga)

local bit = require("bit")
local band, rshift = bit.band, bit.rshift
local palette = require("src.palette")
local assets = require("src.assets")

local M = {}

M.W = 320
M.H = 200

-- VGA UI palette indices (from mode_vars_vga in modevars.s)
M.C = {
    BLACK       = 0,
    WHITE       = 15,
    NORM        = 5,    -- dark blue
    NORM_BRIGHT = 13,   -- bright blue
    ALT         = 1,    -- dark red
    ALT_BRIGHT  = 9,    -- bright red
    FRAME       = 167,  -- 0xA7 HUD frame gray
    RADAR_HYDRO = 5,
    RADAR_THERM = 9,
    RADAR_OSC   = 8,
    RADAR_METAL = 10,
    RADAR_MARK  = 15,
    RADAR_FRAME = 15,
}

local function set_pal_color(idx, alpha)
    local c = palette.VGA[idx] or palette.VGA[0]
    love.graphics.setColor(c[1], c[2], c[3], alpha or 1)
end

function M.new()
    local self = setmetatable({}, { __index = M })
    self.canvas = love.graphics.newCanvas(M.W, M.H)
    self.canvas:setFilter("nearest", "nearest")

    self.menu_img = assets.load_screen_image("MENU.VGA")
    self.game_img = assets.load_screen_image("SCREEN1.VGA")
    self.glyphs = assets.load_font()

    -- Pre-render white 1bpp font atlas (61 glyphs x 8x5) for fast tinted drawing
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

    self.tilesets = {}
    self.radar_data = love.image.newImageData(256, 128)
    self.radar_img = love.graphics.newImage(self.radar_data)
    self.radar_img:setFilter("nearest", "nearest")

    return self
end

function M:get_tileset(num)
    if not self.tilesets[num] then
        self.tilesets[num] = assets.load_tileset(num)
    end
    return self.tilesets[num]
end

--- Draw a string using Planet X3's 8x5 pixel font.
function M:draw_text(str, x, y, fg, bg)
    fg = fg or M.C.WHITE
    local len = #str
    if bg ~= nil then
        set_pal_color(bg)
        love.graphics.rectangle("fill", x, y, len * 8, 5)
    end
    set_pal_color(fg)
    for i = 1, len do
        local b = string.byte(str, i)
        if b >= 97 and b <= 122 then b = b - 32 end -- uppercase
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

--- Draw a single 16x16 tile at screen pixel (x, y).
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

--- Draw a 2x2 building icon (4 tiles) in GUI.
function M:draw_tile_big(ts, tile_tl, x, y)
    self:draw_tile(ts, tile_tl, x, y, false)
    self:draw_tile(ts, tile_tl + 1, x + 16, y, false)
    self:draw_tile(ts, tile_tl + 8, x, y + 16, false)
    self:draw_tile(ts, tile_tl + 9, x + 16, y + 16, false)
end

--- Draw 16x16 or 32x32 selection cursor at playfield tile (cx, cy).
function M:draw_cursor(cx, cy, big)
    local x = 8 + cx * 16
    local y = 10 + cy * 16
    local s = big and 32 or 16
    set_pal_color(M.C.WHITE)
    -- Classic corner brackets (4px arms)
    -- Top-left
    love.graphics.rectangle("fill", x, y, 5, 1)
    love.graphics.rectangle("fill", x, y, 1, 5)
    -- Top-right
    love.graphics.rectangle("fill", x + s - 5, y, 5, 1)
    love.graphics.rectangle("fill", x + s - 1, y, 1, 5)
    -- Bottom-left
    love.graphics.rectangle("fill", x, y + s - 1, 5, 1)
    love.graphics.rectangle("fill", x, y + s - 5, 1, 5)
    -- Bottom-right
    love.graphics.rectangle("fill", x + s - 5, y + s - 1, 5, 1)
    love.graphics.rectangle("fill", x + s - 1, y + s - 5, 1, 5)
    love.graphics.setColor(1, 1, 1, 1)
end

--- Build radar scan texture from current map and scan bitmask.
function M:build_radar_image(map, mask, color_idx, self_x, self_y)
    local lut = palette.RADAR_LUT
    local col = palette.VGA[color_idx] or palette.VGA[15]
    local mark = palette.VGA[M.C.RADAR_MARK]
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
    -- White marker for radar station itself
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

--- Render the entire current game state onto the 320x200 canvas, then blit to window.
function M:render(game)
    love.graphics.setCanvas(self.canvas)
    love.graphics.clear(0, 0, 0, 1)

    if game.state == "intro" or game.state == "settings" or game.state == "credits" then
        self:render_intro(game)
    elseif game.state == "gameover" then
        self:render_gameover(game)
    else
        self:render_gameplay(game)
    end

    love.graphics.setCanvas()

    -- Blit 320x200 canvas scaled crisply with letterboxing
    local ww, wh = love.graphics.getDimensions()
    local scale = math.min(ww / M.W, wh / M.H)
    local ox = math.floor((ww - M.W * scale) / 2)
    local oy = math.floor((wh - M.H * scale) / 2)
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.canvas, ox, oy, 0, scale, scale)

    -- Store viewport transform for mouse picking
    self.view_ox = ox
    self.view_oy = oy
    self.view_scale = scale
end

function M:screen_to_virtual(mx, my)
    if not self.view_scale or self.view_scale <= 0 then return -1, -1 end
    local vx = (mx - self.view_ox) / self.view_scale
    local vy = (my - self.view_oy) / self.view_scale
    return vx, vy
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
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.game_img, 0, 0)

    local ts = self:get_tileset(game.tile_set)

    -- Top HUD: Minerals, Gas, Energy, Clock
    self:draw_text(string.format("%03d", game.qty_minerals), 40, 2, M.C.WHITE, M.C.FRAME)
    self:draw_text(string.format("%03d", game.qty_gas), 120, 2, M.C.WHITE, M.C.FRAME)
    self:draw_text(string.format("%03d", game.qty_energy), 200, 2, M.C.WHITE, M.C.FRAME)
    self:draw_text(game:get_clock_string(), 248, 2, M.C.WHITE, M.C.FRAME)

    -- Coordinates of selected unit
    local su = game.selected_unit
    local ux = game.unit_x[su] or 0
    local uy = game.unit_y[su] or 0
    self:draw_text(string.format("%03d", ux), 40, 157, M.C.WHITE, M.C.FRAME)
    self:draw_text(string.format("%03d", uy), 84, 157, M.C.WHITE, M.C.FRAME)

    -- Playfield or Radar Scan
    if game.state == "radar" then
        self:draw_rect(8, 10, 304, 144, M.C.BLACK)
        self:draw_text("RADAR SCAN RESULTS", 32, 10, M.C.WHITE, M.C.NORM)
        self:draw_text(game.radar_title or "", 32, 16, M.C.WHITE, M.C.BLACK)
        -- Frame around 256x128 radar map at (32, 24)
        set_pal_color(M.C.RADAR_FRAME)
        love.graphics.rectangle("line", 31.5, 23.5, 257, 129)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.radar_img, 32, 24)
    else
        -- Clear playfield if reduced width
        if game.screen_width < 19 then
            self:draw_rect(8, 10, 304, 144, M.C.BLACK)
        end

        -- Build quick lookup of unit under-tiles for transparent compositing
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

        local sw = game.screen_width
        local ox = game.map_offs_x
        local oy = game.map_offs_y
        local map = game.map
        local trans_tbl = palette.TRANSPARENCY

        for cy = 0, 8 do
            local my = oy + cy
            local row = my * 256
            local py = 10 + cy * 16
            for cx = 0, sw - 1 do
                local mx = ox + cx
                local px = 8 + cx * 16
                local key = row + mx
                local tile = map[key] or 0
                if game.video_trans and trans_tbl[tile] then
                    local bg_tile = (under_lookup and under_lookup[key]) or 1
                    if trans_tbl[bg_tile] then bg_tile = 1 end
                    self:draw_tile(ts, bg_tile, px, py, false)
                    self:draw_tile(ts, tile, px, py, true)
                else
                    self:draw_tile(ts, tile, px, py, false)
                end
            end
        end

        -- Draw nuclear missiles / flying objects (slot 196..211 with type 31)
        for i = 196, 211 do
            if game.unit_type[i] == 31 then
                local mx = game.unit_x[i]
                local my = game.unit_y[i]
                local h = game.unit_gen_a[i]
                local cx = mx - ox
                local cy = my - oy
                if cx >= 0 and cx < sw and cy >= 0 and cy < 9 then
                    local px = 8 + cx * 16
                    local py = 10 + cy * 16 - h * 2
                    if py >= 10 and py < 140 then
                        self:draw_tile(ts, 0xDF, px, py, true)
                    end
                end
            end
        end

        -- Draw browse cursor or unit highlight
        if game.browse_mode then
            self:draw_cursor(game.browse_cx, game.browse_cy, game.big_cursor_mode)
        elseif game.hilite_mode > 0 and (game.hilite_mode % 2 == 1) then
            local hx = ux - ox
            local hy = uy - oy
            if hx >= 0 and hx < sw and hy >= 0 and hy < 9 then
                local is_big = (su >= 20 and su < 64) or (su >= 128 and game.unit_type[su] ~= 30 and game.unit_type[su] ~= 34)
                self:draw_cursor(hx, hy, is_big)
            end
        end
    end

    -- Info message window (bottom-left: 3 lines at x=0, y=176..199)
    self:draw_rect(0, 176, 114, 24, M.C.BLACK)
    for i = 1, 3 do
        local msg = game.info_msgs[i] or ""
        if #msg > 0 then
            self:draw_text(msg:sub(1, 14), 0, 176 + (i - 1) * 6, M.C.WHITE, M.C.BLACK)
        end
    end

    -- Status window (bottom-center: x=120, y=164, w=100, h=36)
    self:render_status_window(game, ts)

    -- Command window (bottom-right: x=224, y=164, w=96, h=36)
    self:render_command_window(game)

    -- In-game ESC menu or popup overlay
    if game.state == "game_menu" then
        local items = game:get_active_menu_items()
        self:draw_rect(92, 58, 136, #items * 6 + 4, M.C.BLACK)
        for i, label in ipairs(items) do
            local is_sel = (i == game.menu_sel)
            self:draw_text(label, 96, 60 + (i - 1) * 6, M.C.WHITE, is_sel and M.C.NORM_BRIGHT or M.C.BLACK)
        end
    elseif game.state == "popup" then
        self:draw_rect(92, 58, 136, 56, M.C.BLACK)
        for i, line in ipairs(game.popup_lines or {}) do
            self:draw_text(line, 104, 74 + (i - 1) * 6, M.C.WHITE, M.C.BLACK)
        end
    end
end

function M:render_status_window(game, ts)
    self:draw_rect(120, 164, 100, 36, M.C.BLACK)

    if game.browse_mode then
        self:draw_text("BROWSE MODE", 120, 164, M.C.WHITE, M.C.BLACK)
        local t = game.selected_tile or 0
        local tname = (game.tiledata.names[t] or ""):sub(1, 12)
        self:draw_text(tname, 120, 188, M.C.WHITE, M.C.BLACK)
        self:draw_tile(ts, t, 160, 170, false)
        return
    end

    local su = game.selected_unit
    local ut = game.unit_type[su]
    if ut == 0 then return end

    local tile = game.unit_tile[su] or 0
    local tname = (game.tiledata.names[tile] or ""):sub(1, 12)
    self:draw_text(tname, 120, 164, M.C.WHITE, M.C.BLACK)
    self:draw_tile(ts, tile, 120, 170, false)
    self:draw_text("HEALTH=", 140, 170, M.C.WHITE, M.C.BLACK)
    self:draw_text(string.format("%03d", game.unit_health[su] or 0), 196, 170, M.C.WHITE, M.C.BLACK)
    self:draw_text("UNIT #=", 140, 176, M.C.WHITE, M.C.BLACK)
    self:draw_text(string.format("%03d", su), 196, 176, M.C.WHITE, M.C.BLACK)

    local working = game.unit_working[su] or 0
    if working > 0 then
        self:draw_text("WORKING", 140, 188, M.C.WHITE, M.C.NORM)
        local bar = ""
        for i = 0, 9 do
            bar = bar .. (i < working - 1 and "#" or "-")
        end
        self:draw_text(bar, 128, 194, M.C.WHITE, M.C.BLACK)
        return
    end

    if ut == 1 then -- Builder
        local carry = game.unit_gen_c[su] or 0
        if carry ~= 0 then
            self:draw_text("CARRYING:", 120, 188, M.C.WHITE, M.C.BLACK)
            self:draw_tile(ts, carry, 192, 182, false)
        end
    elseif ut == 20 then -- HQ
        self:draw_text("VEHICLES:", 120, 188, M.C.WHITE, M.C.BLACK)
        self:draw_text("BUILDNGS:", 120, 194, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("%03d", game.unit_count_plunits), 192, 188, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("%03d", game.unit_count_plbldg), 192, 194, M.C.WHITE, M.C.BLACK)
    elseif ut == 22 then -- Power station
        self:draw_text("CONNECTED", 120, 188, M.C.WHITE, M.C.BLACK)
        self:draw_text("PANELS:", 120, 194, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("%03d", game.unit_gen_a[su] or 0), 176, 194, M.C.WHITE, M.C.BLACK)
    elseif ut == 23 then -- Solar panel
        local conn = game.unit_gen_a[su] or 0
        if conn ~= 0 then
            self:draw_text("POWERING", 120, 188, M.C.WHITE, M.C.BLACK)
            self:draw_text("UNIT:", 120, 194, M.C.WHITE, M.C.BLACK)
            self:draw_text(string.format("%03d", conn), 176, 194, M.C.WHITE, M.C.BLACK)
        else
            self:draw_text("NOT", 156, 188, M.C.WHITE, M.C.ALT)
            self:draw_text("CONNECTED!", 128, 194, M.C.WHITE, M.C.ALT)
        end
    elseif ut == 26 then -- Missile silo
        if (game.unit_gen_a[su] or 0) ~= 0 then
            self:draw_text(" ARMED ", 152, 182, M.C.WHITE, M.C.ALT)
        end
        self:draw_text("--TARGET--", 120, 188, M.C.WHITE, M.C.BLACK)
        self:draw_text(string.format("X=%03d Y=%03d", game.unit_dest_x[su] or 0, game.unit_dest_y[su] or 0), 120, 194, M.C.WHITE, M.C.BLACK)
    elseif ut == 27 then -- Smelter
        if game.unit_ai[su] == 8 then
            self:draw_text("SEARCHING", 120, 188, M.C.WHITE, M.C.BLACK)
            self:draw_text("FOR MINERALS", 120, 194, M.C.WHITE, M.C.BLACK)
        end
    end
end

function M:render_command_window(game)
    self:draw_rect(224, 164, 96, 36, M.C.BLACK)

    if game.build_menu_page then
        local lines
        if game.build_menu_page == 1 then
            lines = {
                { "E-SMELTER",    M.C.BLACK },
                { "F-FACTORY",    M.C.BLACK },
                { "P-PWRSTATION", M.C.BLACK },
                { "S-SOLAR PANL", M.C.BLACK },
                { "G-GAS REFINE", M.C.BLACK },
                { "ENT FOR MORE", M.C.NORM  },
            }
        else
            lines = {
                { "R-RADAR STAT", M.C.BLACK },
                { "M-MIS. SILO",  M.C.BLACK },
                { "H-HEADQUARTR", M.C.BLACK },
                { " ",            M.C.BLACK },
                { "ESC-ABORT",    M.C.ALT   },
                { "ENT FOR MORE", M.C.NORM  },
            }
        end
        for i, item in ipairs(lines) do
            self:draw_text(item[1], 224, 164 + (i - 1) * 6, M.C.WHITE, item[2])
        end
        return
    end

    local lines = game:get_command_lines()
    for i, item in ipairs(lines) do
        self:draw_text(item[1], 224, 164 + (i - 1) * 6, M.C.WHITE, item[2] or M.C.BLACK)
    end
end

function M:render_gameover(game)
    local ts = self:get_tileset(game.tile_set)
    local humans_win = (game.unit_count_plbldg > 0)

    if humans_win then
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
