-- Loads original Planet X3 assets straight from disk (ZX7 compressed).
-- If a file is missing, blame the Jawas.

local zx7 = require("src.zx7")
local palette = require("src.palette")

local sbyte = string.byte
local ssub = string.sub
local format = string.format

local M = {}

local ASSET_DIR = "assets/"

local function read_file(name)
    local candidates = {
        ASSET_DIR .. name,
        ASSET_DIR .. name:lower(),
        ASSET_DIR .. name:upper(),
        name,
        name:lower(),
        name:upper(),
    }
    for _, path in ipairs(candidates) do
        local data = love.filesystem.read(path)
        if data then return data end
    end
    error("Failed to load asset: " .. ASSET_DIR .. name)
end

--- Check whether the user's proprietary Planet X3 assets are available.
function M.has_required_assets()
    local req = { "MENU.VGA", "SCREEN1.VGA", "FONT.VGA", "TILE1.VGA", "TILEDAT1.DAT", "MAP00.MAP" }
    for _, name in ipairs(req) do
        local found = love.filesystem.getInfo(ASSET_DIR .. name)
                   or love.filesystem.getInfo(ASSET_DIR .. name:lower())
                   or love.filesystem.getInfo(name)
                   or love.filesystem.getInfo(name:lower())
        if not found then return false, name end
    end
    return true, nil
end

local raw_zx7_cache = {}

local function read_zx7(name)
    if not raw_zx7_cache[name] then
        raw_zx7_cache[name] = zx7.decompress(read_file(name))
    end
    return raw_zx7_cache[name]
end

--- Convert raw 320x200 indexed VGA buffer to a LÖVE Image using the active color palette.
function M.load_screen_image(filename)
    local raw = read_zx7(filename)
    local imgdata = love.image.newImageData(320, 200)
    local pal = palette.ACTIVE
    local len = #raw
    imgdata:mapPixel(function(x, y)
        local idx = y * 320 + x + 1
        local c = idx <= len and sbyte(raw, idx) or 0
        local rgb = pal[c] or pal[0]
        return rgb[1], rgb[2], rgb[3], 1
    end)
    local img = love.graphics.newImage(imgdata)
    img:setFilter("nearest", "nearest")
    return img, imgdata
end

--- Load FONT.VGA (305 bytes = 61 glyphs x 5 bytes, ASCII 32..92, 8x5 1bpp).
function M.load_font()
    local raw = read_zx7("FONT.VGA")
    local glyphs = {}
    for ch = 0, 60 do
        local rows = {}
        local base = ch * 5
        for r = 1, 5 do
            rows[r] = sbyte(raw, base + r) or 0
        end
        glyphs[ch + 32] = rows
    end
    return glyphs
end

--- Load a tileset (1=Grassy, 2=Snowy/Winter, 3=Desert) as 256 opaque and transparent LÖVE Images.
-- Also returns a 256x256 tile atlas for fast batching/drawing.
function M.load_tileset(set_num)
    local fname = format("TILE%d.VGA", set_num)
    local raw = read_zx7(fname)
    local len = #raw
    local pal = palette.ACTIVE
    local trans_tbl = palette.TRANSPARENCY

    -- Create a 16x16 grid of 16x16 tiles = 256x256 atlas (opaque & transparent versions)
    local atlas_opaque_data = love.image.newImageData(256, 256)
    local atlas_trans_data = love.image.newImageData(256, 256)

    for tile = 0, 255 do
        local tx = (tile % 16) * 16
        local ty = math.floor(tile / 16) * 16
        local tbase = tile * 256
        local is_trans = trans_tbl[tile]
        for py = 0, 15 do
            local row_base = tbase + py * 16
            for px = 0, 15 do
                local pos = row_base + px + 1
                local c = pos <= len and sbyte(raw, pos) or 0
                local rgb = pal[c] or pal[0]
                -- Opaque version: palette index 14 becomes black (or grass-like fallback when transparency off)
                atlas_opaque_data:setPixel(tx + px, ty + py, rgb[1], rgb[2], rgb[3], 1)
                -- Transparent version: index 14 has alpha=0 if tile supports transparency
                if is_trans and c == 14 then
                    atlas_trans_data:setPixel(tx + px, ty + py, 0, 0, 0, 0)
                else
                    atlas_trans_data:setPixel(tx + px, ty + py, rgb[1], rgb[2], rgb[3], 1)
                end
            end
        end
    end

    local atlas_opaque = love.graphics.newImage(atlas_opaque_data)
    atlas_opaque:setFilter("nearest", "nearest")
    local atlas_trans = love.graphics.newImage(atlas_trans_data)
    atlas_trans:setFilter("nearest", "nearest")

    local quads = {}
    for tile = 0, 255 do
        local tx = (tile % 16) * 16
        local ty = math.floor(tile / 16) * 16
        quads[tile] = love.graphics.newQuad(tx, ty, 16, 16, 256, 256)
    end

    return {
        opaque = atlas_opaque,
        trans = atlas_trans,
        quads = quads,
    }
end

--- Load TILEDAT{1..3}.DAT (3840 bytes: 3072 names + 256 attrib + 256 destruct + 256 strength).
function M.load_tiledata(set_num)
    local raw = read_zx7(format("TILEDAT%d.DAT", set_num))
    local names = {}
    local attrib = {}
    local destruct = {}
    local strength = {}

    for t = 0, 255 do
        local s = ssub(raw, t * 12 + 1, t * 12 + 12)
        names[t] = s
        attrib[t] = sbyte(raw, 3072 + t + 1) or 0
        destruct[t] = sbyte(raw, 3328 + t + 1) or 0
        strength[t] = sbyte(raw, 3584 + t + 1) or 0
    end

    return {
        names = names,
        attrib = attrib,
        destruct = destruct,
        strength = strength,
    }
end

--- Load mirror LUTs (512 bytes: 256 H-mirror + 256 V-mirror).
function M.load_mirrors(set_num)
    local raw = read_file(format("mirrors%d.dat", set_num))
    local h = {}
    local v = {}
    for t = 0, 255 do
        h[t] = sbyte(raw, t + 1) or t
        v[t] = sbyte(raw, 256 + t + 1) or t
    end
    return { h = h, v = v }
end

--- Load a map (256x128 = 32768 bytes) into a 0-indexed table map[y * 256 + x].
function M.load_map(map_code)
    local raw
    if map_code == "13" and love.filesystem.getInfo(ASSET_DIR .. "MAP13.RAW") then
        raw = read_file("MAP13.RAW")
    else
        raw = read_zx7(format("MAP%s.MAP", map_code))
    end
    local map = {}
    for i = 0, 32767 do
        map[i] = sbyte(raw, i + 1) or 0
    end
    return map
end

--- Parse 512-byte maplist.bin.
function M.load_maplist()
    local raw = read_file("maplist.bin")
    -- Layout from game.s:
    -- 0..7:   "px3maps:"
    -- 8..15:  "mapnames"
    -- 16..335: 20 x 16-byte map names
    -- 336..343: "mapfiles"
    -- 344..383: 20 x 2-byte map file numbers
    -- 384..391: "tilesetA"
    -- 392..411: 20 x 1-byte primary tileset ('1','2','3')
    -- 412..419: "tilesetB"
    -- 420..439: 20 x 1-byte alt1 tileset
    -- 440..447: "tilesetC"
    -- 448..467: 20 x 1-byte alt2 tileset
    -- 468..475: "mapmusic"
    -- 476..495: 20 x 1-byte music track ('1'..'7')
    -- 496..503: "num_maps"
    -- 504..505: 2-byte ASCII count
    local num_maps = tonumber(ssub(raw, 505, 506)) or 13
    local maps = {}
    for i = 0, num_maps - 1 do
        local name = ssub(raw, 17 + i * 16, 17 + i * 16 + 15)
        local file = ssub(raw, 345 + i * 2, 345 + i * 2 + 1)
        local tsA = tonumber(ssub(raw, 393 + i, 393 + i)) or 1
        local tsB = tonumber(ssub(raw, 421 + i, 421 + i)) or 0
        local tsC = tonumber(ssub(raw, 449 + i, 449 + i)) or 0
        local mus = tonumber(ssub(raw, 477 + i, 477 + i)) or 1
        local climates = { tsA }
        if tsB > 0 then climates[#climates + 1] = tsB end
        if tsC > 0 then climates[#climates + 1] = tsC end
        maps[i + 1] = {
            index = i,
            name = name,
            file = file,
            climates = climates,
            music = mus,
        }
    end
    return maps
end

--- Load raw ZX7-decompressed binary file (for SOUNDS.BIN or S_*.BIN).
function M.load_raw_zx7(filename)
    local path = ASSET_DIR .. filename
    if not love.filesystem.getInfo(path) then
        path = ASSET_DIR .. filename:upper()
        if not love.filesystem.getInfo(path) then
            return nil
        end
    end
    local data = love.filesystem.read(path)
    if not data then return nil end
    return zx7.decompress(data)
end

--- Load an optional user-supplied PNG/JPG image from assets/ (e.g. menu_hd.png).
-- Returns nil gracefully if absent so open-source builds work without it.
function M.load_optional_image(filename)
    local candidates = {
        ASSET_DIR .. filename,
        ASSET_DIR .. filename:lower(),
        filename,
    }
    for _, path in ipairs(candidates) do
        if love.filesystem.getInfo(path) then
            local ok, img = pcall(love.graphics.newImage, path)
            if ok and img then
                img:setFilter("linear", "linear")
                return img
            end
        end
    end
    return nil
end

return M
