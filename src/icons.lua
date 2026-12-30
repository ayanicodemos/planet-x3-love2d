-- Procedural 16x16 pixel-art action icons for the Modern RTS command bar.
-- Built from palette.ACTIVE indices so they automatically adapt to VGA, EGA,
-- CGA, Tandy, Composite, and Hercules modes.

local palette = require("src.palette")

local M = {}

-- Palette key legend (indices into palette.ACTIVE):
--   . = transparent
--   K = 0   (black outline)
--   W = 15  (bright white)
--   G = 7   (light gray / steel)
--   D = 8   (dark gray / shadow)
--   B = 13  (bright blue / cyan energy)
--   b = 5   (dark blue)
--   R = 9   (bright red)
--   r = 1   (dark red)
--   Y = 10  (bright yellow / gold)
--   O = 6   (brown / orange / bronze)
--   E = 12  (bright green)
--   e = 4   (dark green)
local COLOR_MAP = {
    K = 0,
    W = 15,
    G = 7,
    D = 8,
    B = 13,
    b = 5,
    R = 9,
    r = 1,
    Y = 10,
    O = 6,
    E = 12,
    e = 4,
}

local PATTERNS = {
    -- Wrench & hammer (Build menu)
    build = {
        "....KKKK........",
        "...KGGWWK..KKK..",
        "..KGGKKWWKKYYYK.",
        "..KGK..KWKYYYYK.",
        "..KGGKKWWKYYYYK.",
        "...KKGGWWKKYYK..",
        ".....KGGWK.KK...",
        "....KGGWK.KOOK..",
        "...KGGWK..KOOK..",
        "..KGGWK...KOOK..",
        ".KGGWK....KOOK..",
        ".KGWK.....KOOK..",
        ".KGK......KOOK..",
        "..K.......KOOK..",
        "...........KK...",
        "................",
    },

    -- Bulldozer blade clearing rubble
    bulldoze = {
        "................",
        ".........KKKK...",
        "........KYYYYK..",
        "..KKKKKKKYYYYK..",
        ".KYYYYYYKYYBBK..",
        ".KYWWWWYKYYBBK..",
        ".KYYYYYYKYYYYK..",
        ".KYYYYYYKYYYYK..",
        ".KDDDDDDKKKKKK..",
        "KGGGGGGGGGGGK...",
        "KGKDKGKDKGKDK...",
        ".KKKKKKKKKKK....",
        "...........KDDK.",
        "..........KDGGDK",
        "...........KKKK.",
        "................",
    },

    -- Glowing crystal + upward arrow (Pickup)
    pickup = {
        ".......KK.......",
        "......KWWK......",
        ".....KWWWWK.....",
        "....KWWYYWWK....",
        "......KYYK......",
        "......KYYK......",
        ".......KK.......",
        "......KBBK......",
        ".....KBWWBK.....",
        "....KBBWWBBK....",
        "...KBBBWWBBBK...",
        "....KBBBBBBK....",
        ".....KbBBbK.....",
        "......KbbK......",
        ".......KK.......",
        "................",
    },

    -- Crystal dropping into tray (Drop Off)
    dropoff = {
        "......KBBK......",
        ".....KBWWBK.....",
        "....KBBWWBBK....",
        ".....KBBBBK.....",
        "......KbbK......",
        ".......KK.......",
        "......KYYK......",
        "......KYYK......",
        "....KWWYYWWK....",
        ".....KWWWWK.....",
        "......KWWK......",
        "..K....KK....K..",
        "..KGGGGGGGGGGK..",
        "..KDDDDDDDDDDK..",
        "..KKKKKKKKKKKK..",
        "................",
    },

    -- Red targeting crosshair with hot core (Auto Attack)
    auto_attack = {
        ".......KK.......",
        "......KRRK......",
        "....KKKRRKKK....",
        "...KRRKRRKRRK...",
        "..KRRK.KK.KRRK..",
        "..KRK..YY..KRK..",
        ".KRRK.YWWY.KRRK.",
        "KRRRRKYWWYKRRRRK",
        "KRRRRKYWWYKRRRRK",
        ".KRRK.YWWY.KRRK.",
        "..KRK..YY..KRK..",
        "..KRRK.KK.KRRK..",
        "...KRRKRRKRRK...",
        "....KKKRRKKK....",
        "......KRRK......",
        ".......KK.......",
    },

    -- Yellow/white precision reticle (Manual Attack)
    manual_attack = {
        "................",
        ".KKKK......KKKK.",
        ".KYYK......KYYK.",
        ".KYKK......KKYK.",
        ".KK....KK....KK.",
        "......KYYK......",
        ".....KYWWYK.....",
        "....KYWKKWYK....",
        "....KYWKKWYK....",
        ".....KYWWYK.....",
        "......KYYK......",
        ".KK....KK....KK.",
        ".KYKK......KKYK.",
        ".KYYK......KYYK.",
        ".KKKK......KKKK.",
        "................",
    },

    -- Fiery blast / danger core (Self Destruct)
    self_destruct = {
        ".......KK.......",
        "..KK..KYYK..KK..",
        "..KYK.KYYK.KYK..",
        "...KYKKRRKKYK...",
        "....KRRRRRRK....",
        ".KKKRRYYYYRRKKK.",
        ".KYYRYWWWWYRYYK.",
        "..KKRYWWWWYRKK..",
        "..KKRYWWWWYRKK..",
        ".KYYRYWWWWYRYYK.",
        ".KKKRRYYYYRRKKK.",
        "....KRRRRRRK....",
        "...KYKKRRKKYK...",
        "..KYK.KYYK.KYK..",
        "..KK..KYYK..KK..",
        ".......KK.......",
    },

    -- Bold red X (Abort / Cancel)
    abort = {
        "................",
        ".KKKK......KKKK.",
        ".KRRRK....KRRRK.",
        ".KWRRRK..KRRRWK.",
        "..KWRRRKKRRRWK..",
        "...KWRRRRRRWK...",
        "....KWRRRRWK....",
        ".....KRRRRK.....",
        ".....KRRRRK.....",
        "....KRRRRRRK....",
        "...KRRrKKrRRK...",
        "..KRRrK..KrRRK..",
        ".KRRrK....KrRRK.",
        ".KrrK......KrrK.",
        ".KKKK......KKKK.",
        "................",
    },

    -- Launching ICBM rocket with flame (Launch Missile)
    launch = {
        ".......KK.......",
        "......KWWK......",
        ".....KWRRWK.....",
        ".....KWWWWK.....",
        ".....KWGGWK.....",
        ".....KWGGWK.....",
        "....KKWGGWKK....",
        "...KRRWGGWRRK...",
        "...KRRWGGWRRK...",
        "...KKKWWWWKKK...",
        "......KYYK......",
        ".....KYYYYK.....",
        "....KRRYYRRK....",
        "...KRR.YY.RRK...",
        "....K..YY..K....",
        "................",
    },

    -- Warhead / missile schematic (Build Missile)
    build_nuke = {
        "................",
        ".......KK.......",
        "......KYYK......",
        ".....KYYYYK.....",
        ".....KGGGGK.....",
        ".....KGWWGK.....",
        ".....KGWWGK.....",
        ".....KGGGGK.....",
        "....KKGGGGKK....",
        "...KDDGGGGDDK...",
        "...KDDGGGGDDK...",
        "...KDDKKKKDDK...",
        "....KK....KK....",
        "..KYYYYYYYYYYK..",
        "..KKKKKKKKKKKK..",
        "................",
    },

    -- Radar: Metallic scan (gold sweep & blip)
    radar_metal = {
        "....KKKKKKKK....",
        "..KKDDDDDDDDKK..",
        ".KDDKKKKKKKKDDK.",
        ".KDKKbbbbbbKKDK.",
        "KDKKbbYbbbbbKKDK",
        "KDKbbbYYbbbbK.DK",
        "KDKbbbbYYbbbK.DK",
        "KDKbbbbbYYbbK.DK",
        "KDKbbbbbbWWbK.DK",
        "KDKbbbbbbbbbK.DK",
        "KDKKbbYbbbbbKKDK",
        ".KDKKbbbbbbKKDK.",
        ".KDDKKKKKKKKDDK.",
        "..KKDDDDDDDDKK..",
        "....KKKKKKKK....",
        "................",
    },

    -- Radar: Hydroscan (water wave)
    radar_hydro = {
        "....KKKKKKKK....",
        "..KKDDDDDDDDKK..",
        ".KDDKKKKKKKKDDK.",
        ".KDKKbbbbbbKKDK.",
        "KDKKbbBbbBbbKKDK",
        "KDKbBWBbBWBbK.DK",
        "KDKbBbbBbbBbK.DK",
        "KDKbbbbbbbbbK.DK",
        "KDKbbBbbBbbbK.DK",
        "KDKbBWBbBWBbK.DK",
        "KDKKbbbbbbbbKKDK",
        ".KDKKbbbbbbKKDK.",
        ".KDDKKKKKKKKDDK.",
        "..KKDDDDDDDDKK..",
        "....KKKKKKKK....",
        "................",
    },

    -- Radar: Thermal scan (red/yellow heat signature)
    radar_therm = {
        "....KKKKKKKK....",
        "..KKDDDDDDDDKK..",
        ".KDDKKKKKKKKDDK.",
        ".KDKKrrrrrrKKDK.",
        "KDKKrrRRRRrrKKDK",
        "KDKrrRYYYYRrrKDK",
        "KDKrRYWWWWYRrKDK",
        "KDKrRYWWWWYRrKDK",
        "KDKrrRYYYYRrrKDK",
        "KDKrrrRRRRrrrKDK",
        "KDKKrrrrrrrrKKDK",
        ".KDKKrrrrrrKKDK.",
        ".KDDKKKKKKKKDDK.",
        "..KKDDDDDDDDKK..",
        "....KKKKKKKK....",
        "................",
    },

    -- Radar: Oscillate scan (green/white sine wave)
    radar_osc = {
        "....KKKKKKKK....",
        "..KKDDDDDDDDKK..",
        ".KDDKKKKKKKKDDK.",
        ".KDKKeeeeeeKKDK.",
        "KDKKeeEeeeeeKKDK",
        "KDKeeEWEeeeeK.DK",
        "KDKeeEeeEeeeK.DK",
        "KDKeeeeeEeeeK.DK",
        "KDKeeeeeeEeeK.DK",
        "KDKeeeeeeEWEK.DK",
        "KDKKeeeeeeEeKKDK",
        ".KDKKeeeeeeKKDK.",
        ".KDDKKKKKKKKDDK.",
        "..KKDDDDDDDDKK..",
        "....KKKKKKKK....",
        "................",
    },

    -- Double chevron >> (Next/Prev build page)
    more = {
        "................",
        "................",
        "..KKK....KKK....",
        "..KWWK...KWWK...",
        "...KWWK...KWWK..",
        "....KWWK...KWWK.",
        ".....KWWK...KWWK",
        "......KWWK...KWW",
        "......KWWK...KWW",
        ".....KWWK...KWWK",
        "....KWWK...KWWK.",
        "...KWWK...KWWK..",
        "..KWWK...KWWK...",
        "..KKK....KKK....",
        "................",
        "................",
    },
}

local function build_icon_image(pattern)
    local h = #pattern
    local w = #pattern[1]
    local id = love.image.newImageData(w, h)
    local pal = palette.ACTIVE
    for y = 1, h do
        local row = pattern[y]
        for x = 1, w do
            local ch = row:sub(x, x)
            local col_idx = COLOR_MAP[ch]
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

--- Build (or rebuild after a palette switch) all 16x16 action icons.
function M.build_all()
    local imgs = {}
    for name, pat in pairs(PATTERNS) do
        imgs[name] = build_icon_image(pat)
    end
    return imgs
end

return M
