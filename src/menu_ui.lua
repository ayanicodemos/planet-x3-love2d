-- Dynamic Native-HD Widescreen Menu, Visual Map Selector, Settings & 4-Player Multiplayer Lobby UI.
-- Renders directly at native window resolution (ww x wh) with crisp TrueType fonts and responsive layout!

local bit = require("bit")
local band = bit.band
local assets = require("src.assets")
local palette = require("src.palette")
local i18n = require("src.i18n")
local t = i18n.t

local M = {}

-- Team colors for the 4-player lobby (P1 Blue, P2 Red, P3 Green, P4 Gold)
M.TEAM_COLORS = {
    { key = "col_blue",  r = 0.22, g = 0.56, b = 1.00 },
    { key = "col_red",   r = 0.96, g = 0.28, b = 0.26 },
    { key = "col_green", r = 0.24, g = 0.86, b = 0.42 },
    { key = "col_gold",  r = 0.98, g = 0.80, b = 0.20 },
}

local CLIMATE_TAG_COL = {
    [1] = { 0.26, 0.78, 0.38 },
    [2] = { 0.48, 0.84, 1.00 },
    [3] = { 0.94, 0.72, 0.34 },
}

local function climate_label(c) return t("clim_" .. tostring(c or 1)) end
local function diff_label(d) return t("diff_" .. tostring(d or 1)) end
local function mp_mode_label(m) return t("mode_" .. tostring(m or 1)) end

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
    self.guide_tab = 1
    self.settings_tab = 1
    self.active_input = nil
    self.blink_t = 0
    self.font_scale_key = 0
    self.font_lg = nil
    self.font_md = nil
    self.font_sm = nil
    self.flag_imgs = {}
    for _, l in ipairs(i18n.LANGS) do
        if love.filesystem.getInfo(l.flag) then
            local ok, img = pcall(love.graphics.newImage, l.flag)
            if ok and img then
                img:setFilter("nearest", "nearest")
                self.flag_imgs[l.code] = img
            end
        end
    end
    return self
end

local function make_unicode_font(sz)
    local main_path = "ui/fonts/NotoSans-Regular.ttf"
    local heb_path  = "ui/fonts/NotoSansHebrew-Regular.ttf"
    local cjk_path  = "ui/fonts/DroidSansFallbackFull.ttf"
    local f
    if love.filesystem.getInfo(main_path) then
        local ok, nf = pcall(love.graphics.newFont, main_path, sz)
        if ok and nf then f = nf end
    end
    if not f then f = love.graphics.newFont(sz) end
    local fallbacks = {}
    if love.filesystem.getInfo(heb_path) then
        local ok, hf = pcall(love.graphics.newFont, heb_path, sz)
        if ok and hf then fallbacks[#fallbacks + 1] = hf end
    end
    if love.filesystem.getInfo(cjk_path) then
        local ok, jf = pcall(love.graphics.newFont, cjk_path, sz)
        if ok and jf then fallbacks[#fallbacks + 1] = jf end
    end
    if #fallbacks > 0 and f.setFallbacks then
        pcall(f.setFallbacks, f, unpack(fallbacks))
    end
    return f
end

function M:ensure_fonts(ui_s)
    local key = math.floor(ui_s * 10 + 0.5)
    if self.font_scale_key ~= key or not self.font_md then
        self.font_scale_key = key
        self.font_lg = make_unicode_font(math.max(16, math.floor(22 * ui_s)))
        self.font_md = make_unicode_font(math.max(12, math.floor(15 * ui_s)))
        self.font_sm = make_unicode_font(math.max(10, math.floor(12 * ui_s)))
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
    local vis = i18n.visual(str or "")
    love.graphics.setFont(font)
    love.graphics.setColor(0, 0, 0, (a or 1) * 0.65)
    love.graphics.print(vis, math.floor(x) + 1, math.floor(y) + 1)
    love.graphics.setColor(r or 1, g or 1, b or 1, a or 1)
    love.graphics.print(vis, math.floor(x), math.floor(y))
end

-- Draw text left-aligned in LTR, or right-aligned inside [x, x + box_w] in RTL (Hebrew).
local function draw_label_box(font, str, x, y, box_w, r, g, b, a)
    local vis = i18n.visual(str or "")
    local dx = x
    if i18n.is_rtl() and box_w then
        dx = x + math.max(0, box_w - font:getWidth(vis))
    end
    love.graphics.setFont(font)
    love.graphics.setColor(0, 0, 0, (a or 1) * 0.65)
    love.graphics.print(vis, math.floor(dx) + 1, math.floor(y) + 1)
    love.graphics.setColor(r or 1, g or 1, b or 1, a or 1)
    love.graphics.print(vis, math.floor(dx), math.floor(y))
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
    local vis_lbl = i18n.visual(label)
    local tw = font:getWidth(vis_lbl)
    local th = font:getHeight()
    local tx
    if opts.align == "left" then
        tx = i18n.is_rtl() and (x + w - tw - (opts.pad_l or 14)) or (x + (opts.pad_l or 14))
    else
        tx = x + (w - tw) / 2
    end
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
        draw_label_box(font, placeholder or "", x + 10, ty, w - 20, 0.50, 0.58, 0.70, 1)
    else
        local vis = i18n.visual(shown)
        local sw = font:getWidth(vis)
        local tx = i18n.is_rtl() and (x + w - 10 - sw) or (x + 10)
        draw_label(font, shown, tx, ty, 1.0, 1.0, 1.0, 1)
        if active and math.floor(self.blink_t * 2.5) % 2 == 0 then
            local cx = i18n.is_rtl() and (tx - 4) or (tx + sw + 2)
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
    elseif game.state == "how_to_play" then
        self:render_how_to_play(renderer, game, ww, wh, ui_s)
    elseif game.state == "credits" then
        self:render_credits(game, ww, wh, ui_s)
    end
end

function M:render_main_menu(game, ww, wh, s)
    local bw = math.floor(320 * s)
    local bh = math.floor(36 * s)
    local gap = math.floor(7 * s)
    local pad = math.floor(14 * s)
    local total_h = 6 * bh + 5 * gap
    local bx = math.floor((ww - bw) / 2)
    local by = math.floor(wh * 0.50) + math.floor(20 * s)
    if by + total_h + pad + 26 > wh then
        by = math.max(math.floor(wh * 0.44), wh - total_h - pad - 28)
    end

    draw_panel(bx - pad, by - pad, bw + pad * 2, total_h + pad * 2, 0.74)

    -- Top-right language flags bar
    local fw = math.floor(40 * s)
    local fh = math.floor(23 * s)
    local fgap = math.floor(8 * s)
    local fpad = math.floor(8 * s)
    local nflags = #i18n.LANGS
    local bar_w = nflags * fw + (nflags - 1) * fgap + fpad * 2
    local bar_h = fh + fpad * 2
    local bar_x = ww - bar_w - math.floor(16 * s)
    local bar_y = math.floor(14 * s)
    draw_panel(bar_x, bar_y, bar_w, bar_h, 0.72)

    local cur_lang = i18n.get_lang()
    for i, lang in ipairs(i18n.LANGS) do
        local fx = bar_x + fpad + (i - 1) * (fw + fgap)
        local fy = bar_y + fpad
        local fid = "lang_flag_" .. lang.code
        self.hitboxes[#self.hitboxes + 1] = {
            id = fid, x = fx - 2, y = fy - 2, w = fw + 4, h = fh + 4,
            on_click = function()
                i18n.set_lang(lang.code)
                game:save_settings()
                game.audio:play_sfx(7)
            end,
        }
        local active = (cur_lang == lang.code)
        local hov = (self.hover_id == fid)
        local img = self.flag_imgs[lang.code]
        if img then
            love.graphics.setColor(1, 1, 1, (active or hov) and 1.0 or 0.76)
            love.graphics.draw(img, fx, fy, 0, fw / img:getWidth(), fh / img:getHeight())
        end
        if active then
            love.graphics.setLineWidth(2)
            love.graphics.setColor(1.0, 0.86, 0.34, 1.0)
            love.graphics.rectangle("line", fx - 1.5, fy - 1.5, fw + 3, fh + 3, 2, 2)
            love.graphics.setLineWidth(1)
        elseif hov then
            love.graphics.setColor(0.55, 0.85, 1.0, 0.95)
            love.graphics.rectangle("line", fx - 1, fy - 1, fw + 2, fh + 2, 2, 2)
        end
    end

    local btns = {
        { id = "main_sp",   label = t("sp"), primary = true,
          on_click = function() game:open_map_select() end },
        { id = "main_mp",   label = t("mp"),
          on_click = function() game:open_mp_browser() end },
        { id = "main_htp",  label = t("htp"),
          on_click = function() self.guide_tab = 1; game.state = "how_to_play"; game.audio:play_sfx(9) end },
        { id = "main_set",  label = t("settings"),
          on_click = function() game.state = "settings"; game.menu_sel = 1; game.audio:play_sfx(9) end },
        { id = "main_cred", label = t("credits"),
          on_click = function() game.state = "credits"; game.audio:play_sfx(9) end },
        { id = "main_exit", label = t("exit_game"), danger = true,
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
    draw_label(self.font_sm, t("footer_keys"), 18, wh - self.font_sm:getHeight() - 12, 0.82, 0.90, 1.0, 0.90)
    local ver = "v1.2"
    draw_label(self.font_sm, ver, ww - self.font_sm:getWidth(ver) - 18, wh - self.font_sm:getHeight() - 12, 1.0, 0.88, 0.42, 0.95)
end

function M:render_map_select(game, ww, wh, s)
    local rtl = i18n.is_rtl()
    local m = math.floor(24 * s)
    local top_h = math.floor(48 * s)
    local back_w = math.floor(130 * s)
    draw_panel(m, m, ww - m * 2, top_h, 0.86)
    draw_label_box(self.font_lg, t("ms_title"), m + 18, m + (top_h - self.font_lg:getHeight()) / 2, ww - m * 2 - 36, 1.0, 0.90, 0.40, 1)
    local back_x = rtl and (m + 10) or (ww - m - back_w - 10)
    self:add_button("ms_back", t("back_esc"), back_x, m + math.floor(8 * s), back_w, top_h - math.floor(16 * s), {
        on_click = function() game.state = "intro"; game.menu_sel = 1; game.audio:play_sfx(9) end,
    })

    local content_y = m + top_h + math.floor(14 * s)
    local content_h = wh - content_y - m
    local left_w = math.floor(math.min(380 * s, (ww - m * 2) * 0.34))
    local gap = math.floor(16 * s)
    local rw = (ww - m * 2) - left_w - gap
    local lx = rtl and (ww - m - left_w) or m
    local rx = rtl and m or (m + left_w + gap)

    -- Map List Panel
    draw_panel(lx, content_y, left_w, content_h, 0.86)
    draw_label_box(self.font_sm, t("ms_avail", #game.maps), lx + 14, content_y + 12, left_w - 28, 0.55, 0.84, 1.0, 1)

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
            self:add_button("map_" .. mi, mname, lx + 12, ry, left_w - 24, row_h, {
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
            local tag_x = rtl and (lx + left_w - 28) or (lx + 20)
            love.graphics.rectangle("fill", tag_x, ry + math.floor((row_h - 10) / 2), 8, 10, 2, 2)
        end
    end

    -- Right Panel: Live Tactical Map Preview + Match Options
    draw_panel(rx, content_y, rw, content_h, 0.86)

    local minfo = game.maps[game.map_idx]
    local clim = minfo.climates[game.climate_idx] or 1
    local title = trim(minfo.name):gsub("^MAP:", "")
    draw_label(self.font_lg, title, rx + 18, content_y + 12, 1.0, 0.90, 0.42, 1)
    local cc = CLIMATE_TAG_COL[clim] or CLIMATE_TAG_COL[1]
    local cl_txt = climate_label(clim)
    draw_label(self.font_md, cl_txt, rx + rw - self.font_md:getWidth(i18n.visual(cl_txt)) - 18, content_y + 16, cc[1], cc[2], cc[3], 1)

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
        { t("leg_hq"), {0.25, 0.78, 1.0} },
        { t("leg_prot"), {1.0, 0.25, 0.25} },
        { t("leg_cryst"), {0.40, 0.92, 1.0} },
        { t("leg_gas"), {1.0, 0.55, 0.15} },
    }
    local lx_cur = px
    for _, it in ipairs(leg_items) do
        love.graphics.setColor(it[2][1], it[2][2], it[2][3], 1)
        love.graphics.rectangle("fill", lx_cur, leg_y + 3, 9, 9, 2, 2)
        draw_label(self.font_sm, it[1], lx_cur + 14, leg_y, 0.82, 0.88, 0.96, 1)
        lx_cur = lx_cur + 14 + self.font_sm:getWidth(i18n.visual(it[1])) + math.floor(22 * s)
    end

    -- 2x3 Option Buttons
    local opt_y = leg_y + math.floor(24 * s)
    local ogap = math.floor(10 * s)
    local ow = math.floor((rw - 36 - ogap) / 2)
    local oh = math.floor(34 * s)
    local o1x = rx + 18
    local o2x = o1x + ow + ogap

    self:add_button("ms_clim", t("opt_clim", climate_label(clim)), o1x, opt_y, ow, oh, {
        on_click = function()
            local cl = game.maps[game.map_idx].climates
            game.climate_idx = (game.climate_idx % #cl) + 1
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("ms_diff", t("opt_diff", diff_label(game.game_diff)), o2x, opt_y, ow, oh, {
        on_click = function() game.game_diff = (game.game_diff + 1) % 3; game.audio:play_sfx(7) end,
    })
    self:add_button("ms_mh", t("opt_mh", game.mirror_h and t("on") or t("off")), o1x, opt_y + oh + ogap, ow, oh, {
        on_click = function() game.mirror_h = not game.mirror_h; game.audio:play_sfx(7) end,
    })
    self:add_button("ms_mv", t("opt_mv", game.mirror_v and t("on") or t("off")), o2x, opt_y + oh + ogap, ow, oh, {
        on_click = function() game.mirror_v = not game.mirror_v; game.audio:play_sfx(7) end,
    })
    self:add_button("ms_fog", t("opt_fog", game.fog_of_war and t("on") or t("off")), o1x, opt_y + 2 * (oh + ogap), ow, oh, {
        on_click = function() game.fog_of_war = not game.fog_of_war; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("ms_spd", t("opt_spd", game.game_speed), o2x, opt_y + 2 * (oh + ogap), ow, oh, {
        on_click = function() game:cycle_game_speed(); game.audio:play_sfx(7) end,
    })

    local start_h = math.floor(42 * s)
    self:add_button("ms_start", t("start_mission"), rx + 18, content_y + content_h - start_h - 14, rw - 36, start_h, {
        primary = true,
        font = self.font_lg,
        on_click = function() game.audio:play_sfx(9); game:start_new_game() end,
    })
end

function M:render_settings(game, ww, wh, s)
    local rtl = i18n.is_rtl()
    local pw = math.min(ww - 48, math.floor(960 * s))
    local ph = math.min(wh - 48, math.floor(580 * s))
    local px = math.floor((ww - pw) / 2)
    local py = math.floor((wh - ph) / 2)
    local back_w = math.floor(136 * s)

    draw_panel(px, py, pw, ph, 0.88)
    draw_label_box(self.font_lg, t("settings"), px + 22, py + 16, pw - 44, 1.0, 0.90, 0.40, 1)
    local back_x = rtl and (px + 18) or (px + pw - back_w - 18)
    self:add_button("set_back", t("back_esc"), back_x, py + 14, back_w, math.floor(32 * s), {
        on_click = function() game.state = "intro"; game.menu_sel = 4; game.audio:play_sfx(9) end,
    })

    local col_gap = math.floor(24 * s)
    local col_w = math.floor((pw - 44 - col_gap) / 2)
    local c1x = rtl and (px + 22 + col_w + col_gap) or (px + 22)
    local c2x = rtl and (px + 22) or (px + 22 + col_w + col_gap)

    -- 2-Tab switcher: General | CRT Shader
    local tab_y = py + math.floor(54 * s)
    local tab_h = math.floor(32 * s)
    local tab_g = math.floor(10 * s)
    local tab_w = math.floor((pw - 44 - tab_g) / 2)
    local t1x = rtl and (px + 22 + tab_w + tab_g) or (px + 22)
    local t2x = rtl and (px + 22) or (px + 22 + tab_w + tab_g)
    self:add_button("set_t_gen", t("set_tab_gen"), t1x, tab_y, tab_w, tab_h, {
        primary = (self.settings_tab == 1), selected = (self.settings_tab == 1),
        on_click = function() self.settings_tab = 1; game.audio:play_sfx(7) end,
    })
    self:add_button("set_t_crt", t("set_tab_crt"), t2x, tab_y, tab_w, tab_h, {
        primary = (self.settings_tab == 2), selected = (self.settings_tab == 2),
        on_click = function() self.settings_tab = 2; game.audio:play_sfx(7) end,
    })

    local y0 = py + math.floor(116 * s)
    local bh = math.floor(36 * s)
    local step = bh + math.floor(8 * s)

    if self.settings_tab == 2 and game.renderer.crt then
        local c = game.renderer.crt
        local function cycle_val(cur, list)
            for i, v in ipairs(list) do
                if math.abs(cur - v) < 0.02 then return list[(i % #list) + 1] end
            end
            return list[1]
        end
        local function pct_or_off(v)
            if v <= 0.001 then return t("off") end
            return string.format("%d%%", math.floor(v * 100 + 0.5))
        end
        local curv_vals = { 0, 7.5, 5.5, 4.0, 3.0 }
        local function curv_label(v)
            if v <= 0.01 then return t("crt_curv_0")
            elseif v >= 7.0 then return t("crt_curv_1")
            elseif v >= 5.0 then return t("crt_curv_2")
            elseif v >= 3.5 then return t("crt_curv_3")
            else return t("crt_curv_4") end
        end

        self:add_button("crt_master", t("crt_master", game.renderer.scanlines and t("on") or t("off")), c1x, y0 + 0 * step, col_w, bh, {
            primary = game.renderer.scanlines,
            on_click = function() game.renderer.scanlines = not game.renderer.scanlines; game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_int", t("crt_int", math.floor(c.crt_intensity * 100 + 0.5)), c1x, y0 + 1 * step, col_w, bh, {
            on_click = function() c.crt_intensity = cycle_val(c.crt_intensity, { 0.25, 0.50, 0.70, 0.85, 1.00 }); game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_curv", t("crt_curv", curv_label(c.curvature)), c1x, y0 + 2 * step, col_w, bh, {
            on_click = function() c.curvature = cycle_val(c.curvature, curv_vals); game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_scan", t("crt_scan", pct_or_off(c.scanline_weight)), c1x, y0 + 3 * step, col_w, bh, {
            on_click = function() c.scanline_weight = cycle_val(c.scanline_weight, { 0, 0.15, 0.25, 0.35, 0.50 }); game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_mask", t("crt_mask", pct_or_off(c.mask_strength)), c1x, y0 + 4 * step, col_w, bh, {
            on_click = function() c.mask_strength = cycle_val(c.mask_strength, { 0, 0.25, 0.40, 0.70, 1.00 }); game:save_settings(); game.audio:play_sfx(7) end,
        })

        self:add_button("crt_aberr", t("crt_aberr", pct_or_off(c.aberration)), c2x, y0 + 0 * step, col_w, bh, {
            on_click = function() c.aberration = cycle_val(c.aberration, { 0, 0.25, 0.50, 0.75, 1.00 }); game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_bloom", t("crt_bloom", c.bloom_enabled and t("on") or t("off")), c2x, y0 + 1 * step, col_w, bh, {
            on_click = function() c.bloom_enabled = not c.bloom_enabled; game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_vig", t("crt_vig", pct_or_off(c.vignette_strength)), c2x, y0 + 2 * step, col_w, bh, {
            on_click = function() c.vignette_strength = cycle_val(c.vignette_strength, { 0, 0.25, 0.45, 0.75, 1.00 }); game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_flick", t("crt_flick", c.flicker_enabled and t("on") or t("off")), c2x, y0 + 3 * step, col_w, bh, {
            on_click = function() c.flicker_enabled = not c.flicker_enabled; game:save_settings(); game.audio:play_sfx(7) end,
        })
        self:add_button("crt_reset", t("crt_reset"), c2x, y0 + 4 * step, col_w, bh, {
            danger = true,
            on_click = function() c:reset_defaults(); game:save_settings(); game.audio:play_sfx(9) end,
        })

        local done_w = math.floor(240 * s)
        local done_h = math.floor(42 * s)
        self:add_button("set_done", t("save_return"), math.floor(px + (pw - done_w) / 2), py + ph - done_h - 18, done_w, done_h, {
            primary = true,
            on_click = function() game:save_settings(); game.state = "intro"; game.menu_sel = 1; game.audio:play_sfx(9) end,
        })
        return
    end

    draw_label_box(self.font_sm, t("sec_audio"), c1x, y0 - math.floor(20 * s), col_w, 0.50, 0.84, 1.0, 1)
    draw_label_box(self.font_sm, t("sec_display"), c2x, y0 - math.floor(20 * s), col_w, 0.50, 0.84, 1.0, 1)

    self:add_button("set_audio", t("opt_sound", game.audio:get_mode_label()), c1x, y0 + 0 * step, col_w, bh, {
        on_click = function() game.audio:cycle_mode(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_mvol", t("opt_music", game.audio.music_on and t("on") or t("off"), game.audio.music_vol),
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
    self:add_button("set_svol", t("opt_sfx", game.audio.sfx_on and t("on") or t("off"), game.audio.sfx_vol),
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
    self:add_button("set_ctrl", t("opt_ctrl", game.control_mode == "modern" and t("ctrl_modern") or t("ctrl_classic")),
        c1x, y0 + 3 * step, col_w, bh, {
        on_click = function() game:toggle_control_mode(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_lang", t("opt_lang", i18n.get_lang_name()), c1x, y0 + 4 * step, col_w, bh, {
        on_click = function() i18n.cycle_lang(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    draw_label_box(self.font_sm, t("hint_classic"), c1x, y0 + 5 * step + 4, col_w, 0.68, 0.78, 0.90, 1)
    draw_label_box(self.font_sm, t("hint_modern"), c1x, y0 + 5 * step + 22, col_w, 0.68, 0.78, 0.90, 1)

    self:add_button("set_col", t("opt_pal", game.renderer:get_color_mode_label()), c2x, y0 + 0 * step, col_w, bh, {
        on_click = function() game.renderer:cycle_color_mode(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_crt", t("opt_scan", game.renderer.scanlines and t("on") or t("off")), c2x, y0 + 1 * step, col_w, bh, {
        on_click = function() game.renderer.scanlines = not game.renderer.scanlines; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_view", t("opt_view", game.dynamic_view and t("view_dyn") or t("view_cls")), c2x, y0 + 2 * step, col_w, bh, {
        on_click = function() game.dynamic_view = not game.dynamic_view; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_edge", t("opt_edge", game.edge_scroll and t("on") or t("off")), c2x, y0 + 3 * step, col_w, bh, {
        on_click = function() game.edge_scroll = not game.edge_scroll; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_fog", t("opt_fog", game.fog_of_war and t("on") or t("off")), c2x, y0 + 4 * step, col_w, bh, {
        on_click = function() game.fog_of_war = not game.fog_of_war; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("set_spd", t("opt_dspd", game.game_speed), c2x, y0 + 5 * step, col_w, bh, {
        on_click = function() game:cycle_game_speed(); game.audio:play_sfx(7) end,
    })

    local done_w = math.floor(240 * s)
    local done_h = math.floor(42 * s)
    self:add_button("set_done", t("save_return"), math.floor(px + (pw - done_w) / 2), py + ph - done_h - 18, done_w, done_h, {
        primary = true,
        on_click = function() game:save_settings(); game.state = "intro"; game.menu_sel = 1; game.audio:play_sfx(9) end,
    })
end

function M:render_mp_browser(game, ww, wh, s)
    local rtl = i18n.is_rtl()
    local mp = game.mp
    local m = math.floor(24 * s)
    local top_h = math.floor(48 * s)
    local back_w = math.floor(130 * s)

    draw_panel(m, m, ww - m * 2, top_h, 0.86)
    draw_label_box(self.font_lg, t("mp_title"), m + 18, m + (top_h - self.font_lg:getHeight()) / 2, ww - m * 2 - 36, 1.0, 0.90, 0.40, 1)
    self:add_button("mp_back", t("back_esc"), rtl and (m + 10) or (ww - m - back_w - 10), m + math.floor(8 * s), back_w, top_h - math.floor(16 * s), {
        on_click = function() self.active_input = nil; game.mp_ctrl:disconnect(game); game.state = "intro"; game.menu_sel = 2; game.audio:play_sfx(9) end,
    })

    -- Callsign bar
    local bar_y = m + top_h + math.floor(12 * s)
    local bar_h = math.floor(48 * s)
    draw_panel(m, bar_y, ww - m * 2, bar_h, 0.86)
    local inp_w = math.floor(260 * s)
    if rtl then
        local c_lbl = t("callsign")
        local clw = self.font_md:getWidth(i18n.visual(c_lbl))
        draw_label(self.font_md, c_lbl, ww - m - 18 - clw, bar_y + (bar_h - self.font_md:getHeight()) / 2, 0.60, 0.86, 1.0, 1)
        self:add_input_box("player_name", mp.player_name, "COMMANDER", ww - m - 28 - clw - inp_w, bar_y + math.floor(8 * s), inp_w, bar_h - math.floor(16 * s))
        draw_label_box(self.font_sm, t("mp_hint"), m + 18, bar_y + (bar_h - self.font_sm:getHeight()) / 2, (ww - m * 2) - clw - inp_w - 60, 0.72, 0.82, 0.94, 1)
    else
        draw_label(self.font_md, t("callsign"), m + 18, bar_y + (bar_h - self.font_md:getHeight()) / 2, 0.60, 0.86, 1.0, 1)
        self:add_input_box("player_name", mp.player_name, "COMMANDER", m + math.floor(105 * s), bar_y + math.floor(8 * s), inp_w, bar_h - math.floor(16 * s))
        draw_label(self.font_sm, t("mp_hint"), m + math.floor(385 * s), bar_y + (bar_h - self.font_sm:getHeight()) / 2, 0.72, 0.82, 0.94, 1)
    end

    local cy = bar_y + bar_h + math.floor(14 * s)
    local ch = wh - cy - m
    local gap = math.floor(16 * s)
    local lw = math.floor((ww - m * 2 - gap) * 0.52)
    local rw = (ww - m * 2) - lw - gap
    local lx = rtl and (ww - m - lw) or m
    local rx = rtl and m or (m + lw + gap)

    -- Local Games Panel
    draw_panel(lx, cy, lw, ch, 0.86)
    draw_label_box(self.font_md, t("local_games"), lx + 18, cy + 14, lw - 36, 0.52, 0.86, 1.0, 1)
    local ref_w = math.floor(108 * s)
    self:add_button("mp_refresh", t("refresh"), rtl and (lx + 14) or (lx + lw - ref_w - 14), cy + 10, ref_w, math.floor(28 * s), {
        font = self.font_sm,
        on_click = function() mp.status_msg = t("searching_local"); game.audio:play_sfx(7) end,
    })

    if #mp.lan_rooms == 0 then
        draw_label_box(self.font_md, t("no_local_1"), lx + 20, cy + math.floor(68 * s), lw - 40, 0.76, 0.82, 0.90, 1)
        draw_label_box(self.font_sm, t("no_local_2"), lx + 20, cy + math.floor(96 * s), lw - 40, 0.58, 0.68, 0.80, 1)
        draw_label_box(self.font_sm, t("no_local_3"), lx + 20, cy + math.floor(116 * s), lw - 40, 0.58, 0.68, 0.80, 1)
    else
        for i, rm in ipairs(mp.lan_rooms) do
            local ry = cy + math.floor(54 * s) + (i - 1) * math.floor(46 * s)
            local lbl = string.format("%s  (%d/4)  •  %s  [ID: %s]", rm.host, rm.players, rm.map, rm.room_id or "-")
            self:add_button("lan_" .. i, lbl, lx + 16, ry, lw - 32, math.floor(38 * s), {
                align = "left",
                on_click = function() game:join_mp_room(rm.addr) end,
            })
        end
    end

    if mp.status_msg and #mp.status_msg > 0 then
        draw_label_box(self.font_sm, mp.status_msg, lx + 18, cy + ch - 28, lw - 36, 1.0, 0.88, 0.38, 1)
    end

    -- Join / Host Panel
    draw_panel(rx, cy, rw, ch, 0.86)
    draw_label_box(self.font_md, t("join_or_host"), rx + 18, cy + 14, rw - 36, 0.52, 0.86, 1.0, 1)

    draw_label_box(self.font_sm, t("room_id_lbl"), rx + 18, cy + math.floor(54 * s), rw - 36, 0.86, 0.92, 1.0, 1)
    self:add_input_box("join_addr", mp.join_addr, t("room_id_ph"), rx + 18, cy + math.floor(76 * s), rw - 36, math.floor(38 * s))
    self:add_button("mp_join", t("join_room"), rx + 18, cy + math.floor(124 * s), rw - 36, math.floor(40 * s), {
        on_click = function() self.active_input = nil; game:join_mp_room(mp.join_addr) end,
    })

    love.graphics.setColor(0.30, 0.50, 0.78, 0.45)
    love.graphics.rectangle("fill", rx + 18, cy + math.floor(184 * s), rw - 36, 1)

    draw_label_box(self.font_md, t("host_match"), rx + 18, cy + math.floor(202 * s), rw - 36, 0.92, 0.95, 1.0, 1)
    draw_label_box(self.font_sm, t("host_b1"), rx + 18, cy + math.floor(230 * s), rw - 36, 0.68, 0.80, 0.94, 1)
    draw_label_box(self.font_sm, t("host_b2"), rx + 18, cy + math.floor(250 * s), rw - 36, 0.68, 0.80, 0.94, 1)
    draw_label_box(self.font_sm, t("host_b3"), rx + 18, cy + math.floor(270 * s), rw - 36, 0.68, 0.80, 0.94, 1)

    local hb = math.floor(46 * s)
    self:add_button("mp_host", t("host_new"), rx + 18, cy + ch - hb - 20, rw - 36, hb, {
        primary = true,
        font = self.font_lg,
        on_click = function() self.active_input = nil; game:host_mp_room() end,
    })
end

function M:render_mp_lobby(game, ww, wh, s)
    local rtl = i18n.is_rtl()
    local mp = game.mp
    local is_host = game.mp_ctrl:is_host()
    local m = math.floor(24 * s)
    local top_h = math.floor(48 * s)

    draw_panel(m, m, ww - m * 2, top_h, 0.86)
    draw_label_box(self.font_lg, t("lobby_title", mp.room_id or "------"), m + 18, m + (top_h - self.font_lg:getHeight()) / 2, ww - m * 2 - 36, 1.0, 0.90, 0.40, 1)

    local btn_h = top_h - math.floor(16 * s)
    local leave_w = math.floor(110 * s)
    local copy_w = math.floor(110 * s)
    local copy_x = rtl and (m + leave_w + 20) or (ww - m - leave_w - copy_w - 20)
    local leave_x = rtl and (m + 10) or (ww - m - leave_w - 10)
    self:add_button("lb_copy", t("copy_id"), copy_x, m + math.floor(8 * s), copy_w, btn_h, {
        font = self.font_sm,
        on_click = function()
            if love.system and love.system.setClipboardText then
                love.system.setClipboardText(mp.room_id or "")
            end
            game:add_lobby_chat("SYSTEM", t("copied_id", mp.room_id or ""))
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_leave", t("leave"), leave_x, m + math.floor(8 * s), leave_w, btn_h, {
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
    draw_label_box(self.font_sm, t("players_hdr"), m + 16, cy + 12, lw - 32, 0.52, 0.86, 1.0, 1)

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
            or (slot.kind == "ai" and t("protoid_ai") or t("open_slot"))
        local tx = m + 22 + sw + 14
        local col_txt = (slot.kind == "open") and { 0.54, 0.62, 0.74 } or { 1.0, 1.0, 1.0 }
        draw_label(self.font_md, string.format("P%d  %s", idx, pname), tx, sy + math.floor(8 * s), col_txt[1], col_txt[2], col_txt[3], 1)
        draw_label(self.font_sm, t(tc.key), tx, sy + math.floor(29 * s), tc.r, tc.g, tc.b, 1)

        local st_w = math.floor(86 * s)
        local tm_w = math.floor(78 * s)
        local fc_w = math.floor(88 * s)
        local b_h = math.floor(30 * s)
        local b_y = sy + math.floor((slot_h - b_h) / 2)

        -- Faction toggle (Humans vs Protoids!)
        local flbl = (slot.faction == "protoids") and t("fac_protoids") or t("fac_humans")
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

        local tlbl = (mp.mode_idx == 2) and (slot.team == 1 and t("team_a") or t("team_b"))
            or (mp.mode_idx == 3 and t("fac_humans") or t("ffa"))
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

        local slbl = (idx == 1) and t("host_tag")
            or (slot.kind == "open" and t("open_tag") or (slot.kind == "ai" and t("ai_tag") or (slot.ready and t("ready_tag") or t("wait_tag"))))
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
    self:add_input_box("lobby_chat", mp.chat_input, t("chat_ph"), m + 14, cy + ch - inp_h - 14, lw - 28, inp_h)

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

    self:add_button("lb_pmap", t("prev_map"), rx + 16, oy, half_w, oh, {
        font = self.font_sm,
        on_click = function()
            if not is_host then return end
            game.map_idx = ((game.map_idx - 2) % #game.maps) + 1
            game.climate_idx = 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_nmap", t("next_map"), rx + 16 + half_w + og, oy, half_w, oh, {
        font = self.font_sm,
        on_click = function()
            if not is_host then return end
            game.map_idx = (game.map_idx % #game.maps) + 1
            game.climate_idx = 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })

    self:add_button("lb_mode", t("opt_mode", mp_mode_label(mp.mode_idx)), rx + 16, oy + 1 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            mp.mode_idx = (mp.mode_idx % 3) + 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_clim", t("opt_clim", climate_label(clim)), rx + 16, oy + 2 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            local cl = game.maps[game.map_idx].climates
            game.climate_idx = (game.climate_idx % #cl) + 1
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_fog", t("opt_fog", game.fog_of_war and t("on") or t("off")), rx + 16, oy + 3 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            game.fog_of_war = not game.fog_of_war
            game:save_settings()
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })
    self:add_button("lb_spd", t("opt_spd", game.game_speed), rx + 16, oy + 4 * (oh + og), rw - 32, oh, {
        on_click = function()
            if not is_host then return end
            game:cycle_game_speed()
            game.mp_ctrl:broadcast_lobby(game)
            game.audio:play_sfx(7)
        end,
    })

    local sh = math.floor(44 * s)
    local start_lbl = is_host and t("start_match") or t("toggle_ready")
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

function M:render_game_menu(game, ww, wh)
    self.hitboxes = {}
    local s = math.max(0.75, math.min(1.5, math.min(ww / 1280, wh / 720)))
    self:ensure_fonts(s)

    -- Soft dim over the live battlefield
    love.graphics.setColor(0.02, 0.04, 0.09, 0.62)
    love.graphics.rectangle("fill", 0, 0, ww, wh)

    local pw = math.min(ww - 48, math.floor(780 * s))
    local ph = math.min(wh - 48, math.floor(510 * s))
    local px = math.floor((ww - pw) / 2)
    local py = math.floor((wh - ph) / 2)
    draw_panel(px, py, pw, ph, 0.90)

    local rtl = i18n.is_rtl()
    local title = game.mp_active and t("gm_title_mp") or t("gm_title_sp")
    draw_label_box(self.font_lg, title, px + 22, py + 16, pw - 44, 1.0, 0.90, 0.40, 1)
    local res_w = math.floor(154 * s)
    self:add_button("gm_resume_top", t("resume_esc"), rtl and (px + 18) or (px + pw - res_w - 18), py + 14, res_w, math.floor(32 * s), {
        primary = true,
        font = self.font_sm,
        on_click = function() game.state = "playing"; game.audio:play_sfx(9) end,
    })

    local col_gap = math.floor(20 * s)
    local col_w = math.floor((pw - 44 - col_gap) / 2)
    local c1x = rtl and (px + 22 + col_w + col_gap) or (px + 22)
    local c2x = rtl and (px + 22) or (px + 22 + col_w + col_gap)
    local y0 = py + math.floor(82 * s)
    local bh = math.floor(36 * s)
    local step = bh + math.floor(9 * s)
    local lock = game.mp_active

    draw_label_box(self.font_sm, t("sec_match"), c1x, y0 - math.floor(20 * s), col_w, 0.50, 0.84, 1.0, 1)
    draw_label_box(self.font_sm, t("sec_dispaud"), c2x, y0 - math.floor(20 * s), col_w, 0.50, 0.84, 1.0, 1)

    -- Left column
    self:add_button("gm_save", lock and t("save_locked") or t("save_game"), c1x, y0 + 0 * step, col_w, bh, {
        on_click = function()
            if lock then game.audio:play_sfx(0); return end
            game:save_game()
            game.popup_lines = { t("game_saved"), t("press_cont") }
            game.popup_return_state = "game_menu"
            game.state = "popup"
            game.audio:play_sfx(9)
        end,
    })
    self:add_button("gm_load", lock and t("load_locked") or t("load_game"), c1x, y0 + 1 * step, col_w, bh, {
        on_click = function()
            if lock then game.audio:play_sfx(0); return end
            local ok = game:load_game()
            game.popup_lines = ok and { t("game_loaded"), t("press_cont") }
                                  or { t("no_save"), t("save_first") }
            game.popup_return_state = "game_menu"
            game.state = "popup"
            game.audio:play_sfx(9)
        end,
    })
    self:add_button("gm_view", t("opt_view", game.dynamic_view and t("view_dyn") or t("view_cls")), c1x, y0 + 2 * step, col_w, bh, {
        on_click = function()
            game.dynamic_view = not game.dynamic_view
            game.renderer:compute_layout(game)
            if game.control_mode == "classic" then game:find_map_offset() end
            game:save_settings(); game.audio:play_sfx(7)
        end,
    })
    self:add_button("gm_ctrl", t("opt_ctrl_short", game.control_mode == "modern" and t("ctrl_modern") or t("ctrl_classic")), c1x, y0 + 3 * step, col_w, bh, {
        on_click = function() game:toggle_control_mode(); game.audio:play_sfx(7) end,
    })
    self:add_button("gm_fog", t("opt_fog", game.fog_of_war and t("on") or t("off")) .. (lock and t("host_suffix") or ""), c1x, y0 + 4 * step, col_w, bh, {
        on_click = function()
            if lock then game.audio:play_sfx(0); return end
            game.fog_of_war = not game.fog_of_war
            if game.fog_of_war then game:reset_fog_of_war() end
            game:save_settings(); game.audio:play_sfx(7)
        end,
    })
    self:add_button("gm_spd", t("opt_spd", game.game_speed) .. (lock and t("host_suffix") or ""), c1x, y0 + 5 * step, col_w, bh, {
        on_click = function()
            if lock then game.audio:play_sfx(0); return end
            game:cycle_game_speed(); game.audio:play_sfx(7)
        end,
    })

    -- Right column
    self:add_button("gm_col", t("opt_pal", game.renderer:get_color_mode_label()), c2x, y0 + 0 * step, col_w, bh, {
        on_click = function() game.renderer:cycle_color_mode(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("gm_crt", t("opt_scan", game.renderer.scanlines and t("on") or t("off")), c2x, y0 + 1 * step, col_w, bh, {
        on_click = function() game.renderer.scanlines = not game.renderer.scanlines; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("gm_edge", t("opt_edge", game.edge_scroll and t("on") or t("off")), c2x, y0 + 2 * step, col_w, bh, {
        on_click = function() game.edge_scroll = not game.edge_scroll; game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("gm_audio", t("opt_sound", game.audio:get_mode_label()), c2x, y0 + 3 * step, col_w, bh, {
        on_click = function() game.audio:cycle_mode(); game:save_settings(); game.audio:play_sfx(7) end,
    })
    self:add_button("gm_mvol", t("opt_music", game.audio.music_on and t("on") or t("off"), game.audio.music_vol), c2x, y0 + 4 * step, col_w, bh, {
        on_click = function()
            if game.audio.music_on then
                if game.audio.music_vol <= 25 then game.audio:set_music_on(false) else game.audio:cycle_music_volume() end
            else
                game.audio:set_music_volume(100); game.audio:set_music_on(true)
            end
            game:save_settings(); game.audio:play_sfx(7)
        end,
    })
    self:add_button("gm_svol", t("opt_sfx", game.audio.sfx_on and t("on") or t("off"), game.audio.sfx_vol), c2x, y0 + 5 * step, col_w, bh, {
        on_click = function()
            if game.audio.sfx_on then
                if game.audio.sfx_vol <= 25 then game.audio.sfx_on = false else game.audio:cycle_sfx_volume() end
            else
                game.audio.sfx_vol = 100; game.audio.sfx_on = true
            end
            game:save_settings(); game.audio:play_sfx(7)
        end,
    })

    -- Bottom action row
    local bot_y = py + ph - math.floor(54 * s)
    local bot_h = math.floor(38 * s)
    self:add_button("gm_resume", t("return_game"), c1x, bot_y, col_w, bot_h, {
        primary = true,
        on_click = function() game.state = "playing"; game.audio:play_sfx(9) end,
    })
    self:add_button("gm_exit", t("exit_main"), c2x, bot_y, col_w, bot_h, {
        danger = true,
        on_click = function()
            if game.mp_ctrl then game.mp_ctrl:disconnect(game) end
            game.state = "intro"; game.menu_sel = 1; game.audio:play_music(0)
        end,
    })
end

function M:render_popup(game, ww, wh)
    self.hitboxes = {}
    local s = math.max(0.75, math.min(1.5, math.min(ww / 1280, wh / 720)))
    self:ensure_fonts(s)

    love.graphics.setColor(0.02, 0.04, 0.09, 0.65)
    love.graphics.rectangle("fill", 0, 0, ww, wh)

    local pw = math.floor(420 * s)
    local ph = math.floor(170 * s)
    local px = math.floor((ww - pw) / 2)
    local py = math.floor((wh - ph) / 2)
    draw_panel(px, py, pw, ph, 0.92)

    local lines = game.popup_lines or {}
    if lines[1] then
        local tw = self.font_lg:getWidth(i18n.visual(lines[1]))
        draw_label(self.font_lg, lines[1], px + (pw - tw) / 2, py + math.floor(28 * s), 1.0, 0.90, 0.40, 1)
    end
    if lines[2] then
        local tw = self.font_md:getWidth(i18n.visual(lines[2]))
        draw_label(self.font_md, lines[2], px + (pw - tw) / 2, py + math.floor(66 * s), 0.90, 0.94, 1.0, 1)
    end

    local bw, bh = math.floor(140 * s), math.floor(36 * s)
    self:add_button("pop_ok", t("ok"), px + (pw - bw) / 2, py + ph - bh - math.floor(20 * s), bw, bh, {
        primary = true,
        on_click = function()
            game.state = game.popup_return_state or "game_menu"
            game.audio:play_sfx(9)
        end,
    })
end

local GUIDE_TABS = { "tab_1", "tab_2", "tab_3", "tab_4", "tab_5" }

-- Helper: draw a single 16x16 game tile scaled to size `sz`
local function draw_manual_tile(ts, tile_id, x, y, sz, transparent)
    local q = ts and ts.quads[tile_id]
    if not q then return end
    love.graphics.setColor(1, 1, 1, 1)
    local sc = sz / 16
    love.graphics.draw(transparent and ts.trans or ts.opaque, q, math.floor(x), math.floor(y), 0, sc, sc)
end

-- Helper: draw a 2x2 building tile scaled cleanly to `sz x sz`
local function draw_manual_bldg(ts, tile_tl, x, y, sz)
    if not ts then return end
    local half = sz / 2
    local sc = half / 16
    love.graphics.setColor(1, 1, 1, 1)
    local offs = { {0, 0, 0}, {1, half, 0}, {8, 0, half}, {9, half, half} }
    for _, o in ipairs(offs) do
        local q = ts.quads[tile_tl + o[1]]
        if q then
            love.graphics.draw(ts.opaque, q, math.floor(x + o[2]), math.floor(y + o[3]), 0, sc, sc)
        end
    end
end

-- Helper: draw a crisp illustrated manual card (mirrors to RTL automatically in Hebrew!)
function M:draw_manual_card(ts, renderer, x, y, w, h, s, card)
    local rtl = i18n.is_rtl()
    love.graphics.setColor(0.05, 0.09, 0.17, 0.90)
    love.graphics.rectangle("fill", x, y, w, h, 5, 5)
    love.graphics.setColor(0.24, 0.44, 0.72, 0.75)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 5, 5)

    local pad = math.floor(10 * s)
    local isz = math.floor(math.min(h - pad * 2, 46 * s))
    local ix = rtl and (x + w - pad - isz) or (x + pad)
    local iy = y + math.floor((h - isz) / 2)

    -- Dark sprite frame
    love.graphics.setColor(0.02, 0.04, 0.08, 0.95)
    love.graphics.rectangle("fill", ix - 2, iy - 2, isz + 4, isz + 4, 4, 4)
    love.graphics.setColor(0.35, 0.62, 0.92, 0.8)
    love.graphics.rectangle("line", ix - 1.5, iy - 1.5, isz + 3, isz + 3, 4, 4)

    if card.bldg then
        draw_manual_bldg(ts, card.bldg, ix, iy, isz)
    elseif card.tile then
        draw_manual_tile(ts, card.tile, ix, iy, isz, not card.opaque)
    elseif card.icon and renderer.action_icons and renderer.action_icons[card.icon] then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(renderer.action_icons[card.icon], ix, iy, 0, isz / 16, isz / 16)
    end

    local tx = rtl and (x + pad) or (ix + isz + math.floor(12 * s))
    local tw = rtl and (ix - math.floor(12 * s) - tx) or ((x + w - pad) - tx)
    local ty = y + math.floor(7 * s)
    draw_label_box(self.font_md, card.name, tx, ty, tw, 1.0, 0.90, 0.42, 1)

    if card.stats then
        local sw = self.font_sm:getWidth(i18n.visual(card.stats))
        local sx = rtl and (x + pad) or (x + w - pad - sw)
        draw_label(self.font_sm, card.stats, sx, ty + 2, 0.50, 0.86, 1.0, 1)
    end

    local dy = ty + self.font_md:getHeight() + math.floor(4 * s)
    love.graphics.setFont(self.font_sm)
    local _, wrapped = self.font_sm:getWrap(card.desc or "", math.max(60, tw))
    local lh = self.font_sm:getHeight() + 2
    for i = 1, math.min(#wrapped, 3) do
        draw_label_box(self.font_sm, wrapped[i], tx, dy + (i - 1) * lh, tw, 0.88, 0.93, 1.0, 1)
    end
end

function M:render_how_to_play(renderer, game, ww, wh, s)
    local rtl = i18n.is_rtl()
    local ts = renderer:get_tileset(1)
    local m = math.floor(24 * s)
    local top_h = math.floor(46 * s)
    local back_w = math.floor(130 * s)
    draw_panel(m, m, ww - m * 2, top_h, 0.88)
    draw_label_box(self.font_lg, t("man_title"), m + 18, m + (top_h - self.font_lg:getHeight()) / 2, ww - m * 2 - 36, 1.0, 0.90, 0.40, 1)
    self:add_button("htp_back", t("back_esc"), rtl and (m + 10) or (ww - m - back_w - 10), m + math.floor(8 * s), back_w, top_h - math.floor(16 * s), {
        on_click = function() game.state = "intro"; game.menu_sel = 3; game.audio:play_sfx(9) end,
    })

    -- Tab bar (ordered right-to-left in Hebrew!)
    local tab_y = m + top_h + math.floor(10 * s)
    local tab_h = math.floor(34 * s)
    local tab_gap = math.floor(8 * s)
    local tab_w = math.floor((ww - m * 2 - tab_gap * (#GUIDE_TABS - 1)) / #GUIDE_TABS)
    for i, tab_key in ipairs(GUIDE_TABS) do
        local slot = rtl and (#GUIDE_TABS - i) or (i - 1)
        local tx = m + slot * (tab_w + tab_gap)
        self:add_button("htp_tab_" .. i, t(tab_key), tx, tab_y, tab_w, tab_h, {
            primary = (self.guide_tab == i),
            selected = (self.guide_tab == i),
            on_click = function() self.guide_tab = i; game.audio:play_sfx(7) end,
        })
    end

    -- Content panel
    local cy = tab_y + tab_h + math.floor(10 * s)
    local ch = wh - cy - m
    local cw = ww - m * 2
    draw_panel(m, cy, cw, ch, 0.88)

    local pad = math.floor(16 * s)
    local ix = m + pad
    local iy = cy + pad
    local iw = cw - pad * 2
    local ih = ch - pad * 2

    if self.guide_tab == 1 then
        -- TAB 1: CONTROLS & ACTION ICONS
        draw_label_box(self.font_lg, t("t1_hdr"), ix, iy, iw, 1.0, 0.90, 0.42, 1)
        local y = iy + math.floor(32 * s)
        local bullets = { t("t1_b1"), t("t1_b2"), t("t1_b3"), t("t1_b4") }
        for _, b in ipairs(bullets) do
            draw_label_box(self.font_sm, b, ix + 4, y, iw - 8, 0.90, 0.94, 1.0, 1)
            y = y + self.font_sm:getHeight() + math.floor(5 * s)
        end

        y = y + math.floor(8 * s)
        draw_label_box(self.font_md, t("t1_sub"), ix, y, iw, 0.50, 0.86, 1.0, 1)
        y = y + self.font_md:getHeight() + math.floor(8 * s)

        local icon_cards = {
            { icon = "build",         name = t("ic_build_n"), desc = t("ic_build_d") },
            { icon = "bulldoze",      name = t("ic_bull_n"),  desc = t("ic_bull_d") },
            { icon = "pickup",        name = t("ic_pick_n"),  desc = t("ic_pick_d") },
            { icon = "dropoff",       name = t("ic_drop_n"),  desc = t("ic_drop_d") },
            { icon = "auto_attack",   name = t("ic_aatt_n"),  desc = t("ic_aatt_d") },
            { icon = "manual_attack", name = t("ic_matt_n"),  desc = t("ic_matt_d") },
            { icon = "self_destruct", name = t("ic_sdes_n"),  desc = t("ic_sdes_d") },
            { icon = "launch",        name = t("ic_lnch_n"),  desc = t("ic_lnch_d") },
            { icon = "abort",         name = t("ic_abrt_n"),  desc = t("ic_abrt_d") },
        }
        local cols = 3
        local g = math.floor(8 * s)
        local card_w = math.floor((iw - g * (cols - 1)) / cols)
        local rows = math.ceil(#icon_cards / cols)
        local card_h = math.floor(((iy + ih) - y - g * (rows - 1)) / rows)
        for i, c in ipairs(icon_cards) do
            local col = (i - 1) % cols
            if rtl then col = (cols - 1) - col end
            local row = math.floor((i - 1) / cols)
            self:draw_manual_card(ts, renderer, ix + col * (card_w + g), y + row * (card_h + g), card_w, card_h, s, c)
        end

    elseif self.guide_tab == 2 then
        -- TAB 2: ILLUSTRATED RESOURCES & SOLAR ALIGNMENT DIAGRAM
        draw_label_box(self.font_lg, t("t2_hdr"), ix, iy, iw, 1.0, 0.90, 0.42, 1)

        local y = iy + math.floor(32 * s)
        draw_label_box(self.font_md, t("t2_sub"), ix, y, iw, 0.50, 0.86, 1.0, 1)
        y = y + self.font_md:getHeight() + math.floor(8 * s)

        local mins = {
            { tile = 0x06, name = t("m_red"), sub = t("m_red_s") },
            { tile = 0x07, name = t("m_blu"), sub = t("m_blu_s") },
            { tile = 0x0C, name = t("m_srk"), sub = t("m_srk_s") },
            { tile = 0x0D, name = t("m_rks"), sub = t("m_rks_s") },
            { tile = 0x0E, name = t("m_bld"), sub = t("m_bld_s") },
            { tile = 0x0F, name = t("m_big"), sub = t("m_big_s") },
        }
        local mg = math.floor(8 * s)
        local mw = math.floor((iw - mg * (#mins - 1)) / #mins)
        local mh = math.floor(96 * s)
        local tsz = math.floor(40 * s)
        for i, mn in ipairs(mins) do
            local slot = rtl and (#mins - i) or (i - 1)
            local bx = ix + slot * (mw + mg)
            love.graphics.setColor(0.05, 0.09, 0.17, 0.90)
            love.graphics.rectangle("fill", bx, y, mw, mh, 5, 5)
            love.graphics.setColor(0.26, 0.48, 0.76, 0.75)
            love.graphics.rectangle("line", bx + 0.5, y + 0.5, mw - 1, mh - 1, 5, 5)
            draw_manual_tile(ts, mn.tile, bx + (mw - tsz) / 2, y + math.floor(8 * s), tsz, false)
            local nw = self.font_sm:getWidth(i18n.visual(mn.name))
            draw_label(self.font_sm, mn.name, bx + (mw - nw) / 2, y + math.floor(54 * s), 1.0, 0.92, 0.48, 1)
            local sw = self.font_sm:getWidth(i18n.visual(mn.sub))
            draw_label(self.font_sm, mn.sub, bx + (mw - sw) / 2, y + math.floor(72 * s), 0.78, 0.88, 1.0, 1)
        end

        local by = y + mh + math.floor(14 * s)
        local bh = (iy + ih) - by
        local half_w = math.floor((iw - math.floor(14 * s)) / 2)
        local sbox_x = rtl and (ix + half_w + math.floor(14 * s)) or ix
        local pbox_x = rtl and ix or (ix + half_w + math.floor(14 * s))

        -- Smelter + Gas Vent Box
        love.graphics.setColor(0.05, 0.09, 0.17, 0.90)
        love.graphics.rectangle("fill", sbox_x, by, half_w, bh, 5, 5)
        love.graphics.setColor(0.26, 0.48, 0.76, 0.75)
        love.graphics.rectangle("line", sbox_x + 0.5, by + 0.5, half_w - 1, bh - 1, 5, 5)
        draw_label_box(self.font_md, t("t2_smel_hdr"), sbox_x + 14, by + 10, half_w - 28, 0.50, 0.86, 1.0, 1)

        local bsz = math.floor(52 * s)
        local sb_ix = rtl and (sbox_x + half_w - 16 - bsz) or (sbox_x + 16)
        local sb_tx = rtl and (sbox_x + 14) or (sbox_x + 24 + bsz)
        local sb_tw = half_w - bsz - 38
        draw_manual_bldg(ts, 106, sb_ix, by + math.floor(38 * s), bsz)
        draw_label_box(self.font_sm, t("t2_smel_1"), sb_tx, by + math.floor(42 * s), sb_tw, 0.90, 0.94, 1.0, 1)
        draw_label_box(self.font_sm, t("t2_smel_2"), sb_tx, by + math.floor(60 * s), sb_tw, 0.72, 0.92, 0.76, 1)
        draw_label_box(self.font_sm, t("t2_smel_3"), sb_tx, by + math.floor(78 * s), sb_tw, 1.0, 0.88, 0.44, 1)

        local gy = by + math.floor(108 * s)
        if gy + bsz < by + bh - 6 then
            draw_manual_bldg(ts, 0x24, sb_ix, gy, bsz)
            draw_label_box(self.font_sm, t("t2_gas_1"), sb_tx, gy + math.floor(8 * s), sb_tw, 0.90, 0.94, 1.0, 1)
            draw_label_box(self.font_sm, t("t2_gas_2"), sb_tx, gy + math.floor(26 * s), sb_tw, 0.72, 0.92, 0.76, 1)
        end

        -- Power Station + Aligned Solar Panels visual diagram
        love.graphics.setColor(0.05, 0.09, 0.17, 0.90)
        love.graphics.rectangle("fill", pbox_x, by, half_w, bh, 5, 5)
        love.graphics.setColor(0.26, 0.48, 0.76, 0.75)
        love.graphics.rectangle("line", pbox_x + 0.5, by + 0.5, half_w - 1, bh - 1, 5, 5)
        draw_label_box(self.font_md, t("t2_pwr_hdr"), pbox_x + 14, by + 10, half_w - 28, 0.50, 0.86, 1.0, 1)

        local dsz = math.floor(38 * s)
        local dcx = rtl and (pbox_x + half_w - math.floor(114 * s)) or (pbox_x + math.floor(76 * s))
        local dcy = by + math.floor(82 * s)
        draw_manual_bldg(ts, 120, dcx, dcy, dsz)
        draw_manual_bldg(ts, 122, dcx, dcy - dsz, dsz)
        draw_manual_bldg(ts, 122, dcx, dcy + dsz, dsz)
        draw_manual_bldg(ts, 122, dcx - dsz, dcy, dsz)
        draw_manual_bldg(ts, 122, dcx + dsz, dcy, dsz)

        local dtx = rtl and (pbox_x + 14) or (dcx + dsz * 2 + math.floor(18 * s))
        local dtw = rtl and ((dcx - dsz) - dtx - math.floor(14 * s)) or (pbox_x + half_w - 14 - dtx)
        draw_label_box(self.font_sm, t("t2_pwr_1"), dtx, by + math.floor(46 * s), dtw, 0.90, 0.94, 1.0, 1)
        draw_label_box(self.font_sm, t("t2_pwr_2"), dtx, by + math.floor(64 * s), dtw, 0.90, 0.94, 1.0, 1)
        draw_label_box(self.font_sm, t("t2_pwr_3"), dtx, by + math.floor(82 * s), dtw, 0.90, 0.94, 1.0, 1)
        draw_label_box(self.font_sm, t("t2_pwr_4"), dtx, by + math.floor(100 * s), dtw, 0.90, 0.94, 1.0, 1)
        draw_label_box(self.font_sm, t("t2_pwr_5"), dtx, by + math.floor(124 * s), dtw, 1.0, 0.56, 0.48, 1)

    elseif self.guide_tab == 3 then
        -- TAB 3: HUMAN BUILDINGS
        draw_label_box(self.font_lg, t("t3_hdr"), ix, iy, iw, 1.0, 0.90, 0.42, 1)
        local y = iy + math.floor(32 * s)
        local cards = {
            { bldg = 124, name = t("b_hq_n"), stats = "20M 5G 5E | 200HP",  desc = t("b_hq_d") },
            { bldg = 106, name = t("b_sm_n"), stats = "35M 10G 10E | 145HP",desc = t("b_sm_d") },
            { bldg = 126, name = t("b_gs_n"), stats = "16M 0G 3E | 125HP",  desc = t("b_gs_d") },
            { bldg = 120, name = t("b_pw_n"), stats = "25M 5G 0E | 150HP",  desc = t("b_pw_d") },
            { bldg = 104, name = t("b_fc_n"), stats = "50M 10G 10E | 175HP",desc = t("b_fc_d") },
            { bldg = 108, name = t("b_rd_n"), stats = "32M 10G 12E | 100HP",desc = t("b_rd_d") },
            { bldg = 138, name = t("b_ms_n"), stats = "48M 10G 10E | 220HP",desc = t("b_ms_d") },
            { bldg = 122, name = t("b_sp_n"), stats = "5M 0G 0E | 75HP",    desc = t("b_sp_d") },
        }
        local g = math.floor(10 * s)
        local card_w = math.floor((iw - g) / 2)
        local rows = 4
        local card_h = math.floor(((iy + ih) - y - g * (rows - 1)) / rows)
        for i, c in ipairs(cards) do
            local col = (i - 1) % 2
            if rtl then col = 1 - col end
            local row = math.floor((i - 1) / 2)
            self:draw_manual_card(ts, renderer, ix + col * (card_w + g), y + row * (card_h + g), card_w, card_h, s, c)
        end

    elseif self.guide_tab == 4 then
        -- TAB 4: HUMAN UNITS
        draw_label_box(self.font_lg, t("t4_hdr"), ix, iy, iw, 1.0, 0.90, 0.42, 1)
        local y = iy + math.floor(32 * s)
        local cards = {
            { tile = 0x50, name = t("u_bd_n"), stats = "16M 2G 1E | 20HP",  desc = t("u_bd_d") },
            { tile = 0x58, name = t("u_lt_n"), stats = "30M 5G 3E | 85HP",  desc = t("u_lt_d") },
            { tile = 0x8C, name = t("u_ht_n"), stats = "40M 10G 5E | 180HP",desc = t("u_ht_d") },
            { tile = 0x94, name = t("u_sn_n"), stats = t("u_sn_s"),         desc = t("u_sn_d") },
            { tile = 0x5E, name = t("u_fr_n"), stats = "30M 5G 5E | 150HP", desc = t("u_fr_d") },
            { tile = 0x5A, name = t("u_jt_n"), stats = "30M 5G 5E | 45HP",  desc = t("u_jt_d") },
            { tile = 0x54, name = t("u_sc_n"), stats = "16M 2G 1E | 20HP",  desc = t("u_sc_d") },
            { tile = 0x52, name = t("u_in_n"), stats = "4M 0G 2E | 10HP",   desc = t("u_in_d") },
        }
        local g = math.floor(10 * s)
        local card_w = math.floor((iw - g) / 2)
        local rows = 4
        local card_h = math.floor(((iy + ih) - y - g * (rows - 1)) / rows)
        for i, c in ipairs(cards) do
            local col = (i - 1) % 2
            if rtl then col = 1 - col end
            local row = math.floor((i - 1) / 2)
            self:draw_manual_card(ts, renderer, ix + col * (card_w + g), y + row * (card_h + g), card_w, card_h, s, c)
        end

    elseif self.guide_tab == 5 then
        -- TAB 5: PLAYABLE PROTOIDS & MULTIPLAYER
        draw_label_box(self.font_lg, t("t5_hdr"), ix, iy, iw, 1.0, 0.90, 0.42, 1)
        local y = iy + math.floor(30 * s)
        draw_label_box(self.font_sm, t("t5_sub"), ix, y, iw, 0.72, 0.94, 0.78, 1)
        y = y + self.font_sm:getHeight() + math.floor(10 * s)

        local cards = {
            { bldg = 0xCC, name = t("p_hq_n"), stats = "35M 5E | 250HP",    desc = t("p_hq_d") },
            { bldg = 0xBA, name = t("p_fc_n"), stats = "40M 5E | 175HP",    desc = t("p_fc_d") },
            { bldg = 0xB8, name = t("p_ex_n"), stats = "28M | 150HP",       desc = t("p_ex_d") },
            { bldg = 0xBC, name = t("p_ec_n"), stats = "20M | 150HP",       desc = t("p_ec_d") },
            { tile = 0xAF, name = t("p_sp_n"), stats = "14M 3E | 100HP",    desc = t("p_sp_d") },
            { tile = 0xA8, name = t("p_wk_n"), stats = "12M | 50HP",        desc = t("p_wk_d") },
            { tile = 0xAA, name = t("p_wr_n"), stats = "22M 2E | 100HP",    desc = t("p_wr_d") },
            { tile = 0xAD, name = t("p_tk_n"), stats = "38M 5G 4E | 180HP", desc = t("p_tk_d") },
        }
        local g = math.floor(10 * s)
        local card_w = math.floor((iw - g) / 2)
        local rows = 4
        local card_h = math.floor(((iy + ih) - y - g * (rows - 1)) / rows)
        for i, c in ipairs(cards) do
            local col = (i - 1) % 2
            if rtl then col = 1 - col end
            local row = math.floor((i - 1) / 2)
            self:draw_manual_card(ts, renderer, ix + col * (card_w + g), y + row * (card_h + g), card_w, card_h, s, c)
        end
    end
end

function M:render_credits(game, ww, wh, s)
    local pw = math.floor(540 * s)
    local ph = math.floor(460 * s)
    local px = math.floor((ww - pw) / 2)
    local py = math.floor((wh - ph) / 2)
    draw_panel(px, py, pw, ph, 0.88)

    local ttl = t("credits")
    draw_label(self.font_lg, ttl, px + (pw - self.font_lg:getWidth(i18n.visual(ttl))) / 2, py + 22, 1.0, 0.90, 0.40, 1)

    local credits = game:get_credits_lines()
    local y = py + math.floor(68 * s)
    for _, line in ipairs(credits) do
        local tw = self.font_md:getWidth(i18n.visual(line))
        draw_label(self.font_md, line, px + (pw - tw) / 2, y, 0.92, 0.95, 1.0, 1)
        y = y + math.floor(26 * s)
    end

    local bw, bh = math.floor(220 * s), math.floor(40 * s)
    self:add_button("cred_back", t("return_menu"), px + (pw - bw) / 2, py + ph - bh - 20, bw, bh, {
        primary = true,
        on_click = function() game.state = "intro"; game.menu_sel = 5; game.audio:play_sfx(9) end,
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
        if game.state == "map_select" or game.state == "settings" or game.state == "mp_browser" or game.state == "credits" or game.state == "how_to_play" then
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
            game.menu_sel = ((game.menu_sel - 2) % 6) + 1
            game.audio:play_sfx(7)
            return true
        elseif key == "down" then
            game.menu_sel = (game.menu_sel % 6) + 1
            game.audio:play_sfx(7)
            return true
        elseif key == "return" or key == "space" then
            if game.menu_sel == 1 then game:open_map_select()
            elseif game.menu_sel == 2 then game:open_mp_browser()
            elseif game.menu_sel == 3 then self.guide_tab = 1; game.state = "how_to_play"; game.audio:play_sfx(9)
            elseif game.menu_sel == 4 then game.state = "settings"; game.menu_sel = 1; game.audio:play_sfx(9)
            elseif game.menu_sel == 5 then game.state = "credits"; game.audio:play_sfx(9)
            elseif game.menu_sel == 6 then love.event.quit()
            end
            return true
        elseif key == "escape" then
            love.event.quit()
            return true
        end
    elseif game.state == "how_to_play" then
        if key == "escape" then
            game.state = "intro"; game.menu_sel = 3; game.audio:play_sfx(9)
            return true
        elseif key == "left" then
            self.guide_tab = ((self.guide_tab - 2) % #GUIDE_TABS) + 1
            game.audio:play_sfx(7)
            return true
        elseif key == "right" then
            self.guide_tab = (self.guide_tab % #GUIDE_TABS) + 1
            game.audio:play_sfx(7)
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
