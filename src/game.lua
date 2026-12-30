-- Planet X3 core simulation & game logic.
-- The minerals must flow. He who controls the crystals controls Planet X3.
-- Ported from px3_ose/src/maingame/{game,builder,backgrnd,radar,menus,windows,savegame,gameover}.s

local bit = require("bit")
local band, bor = bit.band, bit.bor
local assets = require("src.assets")
local renderer_mod = require("src.renderer")
local pathfind = require("src.pathfind")
local settings = require("src.settings")
local i18n = require("src.i18n")
local MP = require("src.mp")

local M = {}

-- Resource cost tables (0-indexed, matching COST_MIN / COST_GAS / COST_NRG in game.s + 16..23 Protoids)
local COST_MIN = { [0]=20, 25, 5, 16, 32, 50, 48, 35, 16, 30, 40, 3, 4, 16, 30, 0,  40, 28, 20, 35, 12, 22, 38, 14 }
local COST_GAS = { [0]=5,  5,  0, 0,  10, 10, 10, 10, 2,  5,  10, 0, 0, 32, 5,  0,  0,  0,  0,  0,  0,  0,  5,  0  }
local COST_NRG = { [0]=5,  0,  0, 3,  12, 10, 10, 10, 1,  3,  5,  1, 2, 32, 5,  30, 5,  0,  0,  5,  0,  2,  4,  3  }

-- Building construction tables (0..7 Human, 16..19 Playable Protoid)
-- 0=HQ, 1=PowerStation, 2=SolarPanel, 3=GasRefinery, 4=Radar, 5=Factory, 6=MissileSilo, 7=Smelter
-- 16=ProtFactory, 17=BioExtractor, 18=EnergyCore, 19=PyramidHQ
local BDATA_TYPE    = { [0]=20,  22,  23,  24,  21,  25,  26,  27,  [16]=38,  [17]=36,  [18]=39,  [19]=33  }
local BDATA_AI      = { [0]=4,   1,   2,   10,  0,   0,   0,   8,   [16]=0,   [17]=56,  [18]=57,  [19]=55  }
local BDATA_HEALTH  = { [0]=200, 150, 75,  125, 100, 175, 220, 145, [16]=175, [17]=150, [18]=150, [19]=250 }
local BDATA_TILE_TL = { [0]=124, 120, 122, 126, 108, 104, 138, 106, [16]=186, [17]=184, [18]=188, [19]=204 }
local BDATA_SPEED   = { [0]=10,  10,  6,   7,   10,  15,  15,  8,   [16]=12,  [17]=9,   [18]=8,   [19]=12  }

-- Directional tiles per unit_type (matching DIR_TILE_* in game.s)
local DIR_TILE_UP    = { [3]=0x8E, [4]=0x5F, [10]=0x5B }
local DIR_TILE_DOWN  = { [3]=0x8F, [4]=0x61, [10]=0x5D }
local DIR_TILE_LEFT  = { [1]=0x50, [2]=0x58, [3]=0x8C, [4]=0x5E, [5]=0xA8, [6]=0xAA, [7]=0xAD, [8]=0x52, [9]=0x54, [10]=0x5A }
local DIR_TILE_RIGHT = { [1]=0x51, [2]=0x59, [3]=0x8D, [4]=0x60, [5]=0xA9, [6]=0xAB, [7]=0xAE, [8]=0x53, [9]=0x55, [10]=0x5C }

-- Abortable AI types (matching CANABORT in game.s + modern AI 44/45 + playable Protoid 50..53)
local CANABORT = {
    [3]=true, [5]=true, [6]=true, [7]=true, [13]=true, [14]=true, [15]=true,
    [16]=true, [17]=true, [22]=true, [24]=true, [25]=true, [26]=true,
    [40]=true, [41]=true, [42]=true, [44]=true, [45]=true,
    [50]=true, [51]=true, [52]=true, [53]=true,
}

-- Enemy building tables (matching PROTBLD_* in backgrnd.s)
local PROTBLD_TILE = { [0]=0xCC, 0xB8, 0xCE, 0xBA, 0xBC }
local PROTBLD_AI   = { [0]=29,   32,   33,   34,   35   }
local PROTBLD_TYPE = { [0]=33,   36,   37,   38,   39   }

local SENTRY_ORDER_X = { 3,6,9,0,6,3,9,0,1,8,8,1 }
local SENTRY_ORDER_Y = { 0,9,3,6,0,9,6,3,1,8,1,8 }

local WATER_TILES = { [0x08]=true, [0x09]=true, [0x10]=true, [0x11]=true, [0x18]=true, [0x19]=true, [0x1A]=true }
local MINERAL_TILES = { [0x06]=true, [0x07]=true, [0x0C]=true, [0x0D]=true, [0x0E]=true, [0x0F]=true }
local GAS_VENT_TILES = { [0x24]=true, [0x25]=true, [0x2C]=true, [0x2D]=true }

local DIFF_NAMES = { [0]="EASY", [1]="NORM", [2]="HARD" }
local CLIMATE_NAMES = { [1]="GRASSY  ", [2]="SNOWY   ", [3]="DESERT  " }

function M.new(renderer, audio)
    local self = setmetatable({}, { __index = M })
    self.renderer = renderer
    self.audio = audio

    self.maps = assets.load_maplist()
    self.tiledata_cache = {}
    self.mirrors_cache = {}

    -- Settings
    self.map_idx = 1         -- 1..#maps
    self.climate_idx = 1     -- index into current map's climates
    self.tile_set = self.maps[1].climates[1] or 1
    self.game_diff = 1       -- 0=EASY, 1=NORM, 2=HARD
    self.mirror_h = false
    self.mirror_v = false
    self.screen_width = 19   -- 19=STD, 11=REDUCED (classic mode)
    self.control_mode = "modern" -- "modern" (RTS camera + mouse) or "classic" (pure DOS controls)
    self.dynamic_view = true -- true=dynamic widescreen playfield, false=classic 320x200
    self.view_tiles_w = 19
    self.view_tiles_h = 9
    self.video_trans = true
    self.edge_scroll = true
    self.show_minimap = true

    -- Mouse hover, box-select, minimap drag, order pings & camera pan state
    self.hover_cx = nil
    self.hover_cy = nil
    self.hover_cmd_row = nil
    self.hover_quick_btn = nil
    self.alert_cooldown = 0
    self.last_alert_x = nil
    self.last_alert_y = nil
    self.panning = false
    self.pan_accum_x = 0
    self.pan_accum_y = 0
    self.edge_accum_x = 0
    self.edge_accum_y = 0
    self.key_cam_x = 0
    self.key_cam_y = 0
    self.minimap_dragging = false
    self.box_drag = { active = false, x1 = 0, y1 = 0, x2 = 0, y2 = 0 }
    self.selected_group = nil
    self.pings = {}
    self.unit_paths = {}
    self.rally_points = {}
    self.build_queue = {}
    self.fog_of_war = false
    self.fog_map = {}
    self.fog_timer = 0
    self.game_speed = 1.0

    -- Multiplayer lobby & browser state (2-4 players)
    self.mp_ctrl = MP.new()
    self.mp_active = false
    self.mp_is_host = false
    self.local_player = 1
    self.mp_mode = 1
    self.mp_winner_team = 1
    self.unit_owner = {}
    for i = 0, 215 do self.unit_owner[i] = 0 end
    self.player_team = { 1, 2, 3, 4 }
    self.player_color = { 1, 2, 3, 4 }
    self.p_res = {}
    self.mp = {
        player_name = "COMMANDER",
        join_addr = "",
        room_id = nil,
        local_slot = 1,
        mode_idx = 1, -- 1=PVP FFA, 2=PVP 2V2, 3=CO-OP VS AI
        lan_rooms = {},
        status_msg = "",
        slots = {
            { kind = "human", name = "COMMANDER", color = 1, team = 1, ready = true },
            { kind = "open",  name = "",          color = 2, team = 2, ready = false },
            { kind = "open",  name = "",          color = 3, team = 1, ready = false },
            { kind = "open",  name = "",          color = 4, team = 2, ready = false },
        },
        chat = {},
        chat_input = "",
    }

    -- Load persisted user preferences
    local cfg = settings.load()
    i18n.set_lang(cfg.language or "en")
    self.control_mode = (cfg.control_mode == "classic") and "classic" or "modern"
    self.dynamic_view = cfg.dynamic_view
    self.edge_scroll  = cfg.edge_scroll
    self.show_minimap = cfg.minimap
    self.fog_of_war   = cfg.fog_of_war or false
    self.game_speed   = cfg.game_speed or 1.0
    self.renderer.zoom = cfg.zoom
    self.renderer.scanlines = cfg.scanlines
    if self.renderer.crt then
        local c = self.renderer.crt
        c.crt_intensity     = cfg.crt_intensity
        c.curvature         = cfg.crt_curvature
        c.scanline_weight   = cfg.crt_scanlines
        c.bloom_enabled     = cfg.crt_bloom
        c.mask_strength     = cfg.crt_mask
        c.aberration        = cfg.crt_aberration
        c.vignette_strength = cfg.crt_vignette
        c.flicker_enabled   = cfg.crt_flicker
    end
    if cfg.color_mode and cfg.color_mode ~= "vga" then
        self.renderer:set_color_mode(cfg.color_mode)
    end
    self.audio.mode      = cfg.audio_mode or "win95"
    self.audio.music_on  = cfg.music_on
    self.audio.sfx_on    = cfg.sfx_on
    self.audio.music_vol = cfg.music_vol or 100
    self.audio.sfx_vol   = cfg.sfx_vol or 80

    -- State machine: "intro", "settings", "credits", "playing", "radar", "game_menu", "popup", "gameover"
    self.state = "intro"
    self.menu_sel = 1
    self.popup_lines = nil
    self.popup_return_state = "game_menu"

    -- Simulation timer (18.2065 Hz)
    self.tick_accum = 0
    self.tick_interval = 1 / 18.2065

    -- Game state arrays (0..255)
    self:clear_all_units()
    self.map = {}
    self.tiledata = self:get_tiledata(self.tile_set)

    self.selected_unit = 0
    self.qty_minerals = 100
    self.qty_gas = 20
    self.qty_energy = 20
    self.map_offs_x = 0
    self.map_offs_y = 0

    self.browse_mode = false
    self.browse_cx = 0
    self.browse_cy = 0
    self.browse_moved = false
    self.browse_callback = nil
    self.big_cursor_mode = false
    self.selected_tile = 0
    self.hilite_mode = 0
    self.build_menu_page = nil

    self.last_attack_x = 0
    self.last_attack_y = 0

    self.clock_ticks = 0
    self.clock_minutes = 0
    self.clock_hours = 0

    self.unit_count_timer = 1
    self.unit_count_plunits = 0
    self.unit_count_plbldg = 0
    self.unit_count_enunits = 0
    self.unit_count_enbldg = 0
    self.end_game_detected = false

    self.info_msgs = { "", "", "" }
    self.info_timer1 = 0
    self.info_timer2 = 5

    self.audio:play_music(0)
    return self
end

function M:save_settings()
    settings.save({
        audio_mode   = self.audio.mode,
        color_mode   = self.renderer.color_mode,
        control_mode = self.control_mode,
        dynamic_view = self.dynamic_view,
        zoom         = self.renderer.zoom,
        music_on     = self.audio.music_on,
        sfx_on       = self.audio.sfx_on,
        music_vol    = self.audio.music_vol,
        sfx_vol      = self.audio.sfx_vol,
        edge_scroll  = self.edge_scroll,
        scanlines    = self.renderer.scanlines,
        minimap      = self.show_minimap,
        fog_of_war   = self.fog_of_war,
        game_speed   = self.game_speed,
        language     = i18n.get_lang(),
        crt_intensity     = self.renderer.crt and self.renderer.crt.crt_intensity or 0.70,
        crt_curvature     = self.renderer.crt and self.renderer.crt.curvature or 5.5,
        crt_scanlines     = self.renderer.crt and self.renderer.crt.scanline_weight or 0.25,
        crt_bloom         = self.renderer.crt and self.renderer.crt.bloom_enabled or true,
        crt_mask          = self.renderer.crt and self.renderer.crt.mask_strength or 0.40,
        crt_aberration    = self.renderer.crt and self.renderer.crt.aberration or 0.25,
        crt_vignette      = self.renderer.crt and self.renderer.crt.vignette_strength or 0.45,
        crt_flicker       = self.renderer.crt and self.renderer.crt.flicker_enabled or true,
    })
end

function M:cycle_game_speed()
    if self.game_speed < 1.25 then self.game_speed = 1.5
    elseif self.game_speed < 1.75 then self.game_speed = 2.0
    else self.game_speed = 1.0 end
    self:save_settings()
end

-- Sight radius per player unit/building type (for Fog of War)
local SIGHT_RADIUS = {
    [1]=6, [2]=6, [3]=6, [4]=7, [8]=6, [9]=10, [10]=12,
    [20]=8, [21]=12, [22]=6, [23]=5, [24]=6, [25]=7, [26]=7, [27]=6, [32]=7,
}

function M:reset_fog_of_war()
    self.fog_map = {}
    for i = 0, 32767 do self.fog_map[i] = 0 end
    self:update_fog_of_war()
end

-- Multiplayer ownership & team helpers (zero overhead in singleplayer)

function M:is_own_unit(u, pid)
    if not u then return false end
    if self.mp_active then
        return (self.unit_owner[u] or 0) == (pid or self.local_player)
    end
    return u < 64
end

function M:is_friendly_unit(u, pid)
    if not u then return false end
    if self.mp_active then
        local own = self.unit_owner[u] or 0
        if own == 0 then return false end
        local p = pid or self.local_player
        return (self.player_team[own] or own) == (self.player_team[p] or p)
    end
    return u < 64
end

function M:is_enemy_unit(u, pid)
    if not u or self.unit_type[u] == 0 then return false end
    if self.mp_active then
        local own = self.unit_owner[u] or 0
        if own == 0 then return true end
        local p = pid or self.local_player
        return (self.player_team[own] or own) ~= (self.player_team[p] or p)
    end
    return u >= 64 and u <= 195
end

function M:is_mobile_unit(u)
    local ut = self.unit_type[u] or 0
    return ut >= 1 and ut <= 10
end

function M:copy_unit_slot(src, dst)
    self.unit_type[dst]       = self.unit_type[src]
    self.unit_tile[dst]       = self.unit_tile[src]
    self.unit_tile_under[dst] = self.unit_tile_under[src]
    self.unit_health[dst]     = self.unit_health[src]
    self.unit_ai[dst]         = self.unit_ai[src]
    self.unit_timer[dst]      = self.unit_timer[src]
    self.unit_x[dst]          = self.unit_x[src]
    self.unit_y[dst]          = self.unit_y[src]
    self.unit_dest_x[dst]     = self.unit_dest_x[src]
    self.unit_dest_y[dst]     = self.unit_dest_y[src]
    self.unit_alt_x[dst]      = self.unit_alt_x[src]
    self.unit_alt_y[dst]      = self.unit_alt_y[src]
    self.unit_gen_a[dst]      = self.unit_gen_a[src]
    self.unit_gen_b[dst]      = self.unit_gen_b[src]
    self.unit_gen_c[dst]      = self.unit_gen_c[src]
    self.unit_working[dst]    = self.unit_working[src]
    self.unit_owner[dst]      = self.unit_owner[src] or 0
end

function M:alloc_player_slot(owner, is_bldg)
    if self.mp_active then
        local rng = MP.SLOT_RANGES[owner or 1]
        if not rng then return nil end
        return self:find_free_slot(is_bldg and rng.bld_a or rng.mob_a, is_bldg and rng.bld_b or rng.mob_b)
    end
    return self:find_free_slot(is_bldg and 20 or 0, is_bldg and 63 or 19)
end

function M:with_player_res(pid, fn)
    if not self.mp_active or not pid or pid == 1 or not self.p_res[pid] then
        return fn()
    end
    local s_min, s_gas, s_nrg = self.qty_minerals, self.qty_gas, self.qty_energy
    local pr = self.p_res[pid]
    self.qty_minerals, self.qty_gas, self.qty_energy = pr.min, pr.gas, pr.nrg
    local ok, r1, r2 = pcall(fn)
    pr.min, pr.gas, pr.nrg = self.qty_minerals, self.qty_gas, self.qty_energy
    self.qty_minerals, self.qty_gas, self.qty_energy = s_min, s_gas, s_nrg
    if not ok then error(r1) end
    return r1, r2
end

function M:update_fog_of_war()
    if not self.fog_of_war then return end
    local fm = self.fog_map
    -- Demote previously visible (2) to explored (1)
    for i = 0, 32767 do
        if fm[i] == 2 then fm[i] = 1 end
    end
    -- Reveal circles around all friendly units & buildings (0..195 in MP, 0..63 in SP)
    local umax = self.mp_active and 195 or 63
    for u = 0, umax do
        local ut = self.unit_type[u]
        if ut ~= 0 and self:is_friendly_unit(u, self.local_player) then
            local cx, cy = self.unit_x[u], self.unit_y[u]
            local r = SIGHT_RADIUS[ut] or 6
            local r2 = r * r
            local y1 = math.max(0, cy - r)
            local y2 = math.min(127, cy + r)
            local x1 = math.max(0, cx - r)
            local x2 = math.min(255, cx + r)
            for y = y1, y2 do
                local dy2 = (y - cy) * (y - cy)
                local row = y * 256
                for x = x1, x2 do
                    local dx = x - cx
                    if dx * dx + dy2 <= r2 then
                        fm[row + x] = 2
                    end
                end
            end
        end
    end
end

function M:queue_production(bldg, prod_ai, cost_id)
    local cur_ai = self.unit_ai[bldg]
    local ut = self.unit_type[bldg]
    local is_hq = (ut == 20 or ut == 33)
    local is_idle = (ut == 20 and cur_ai == 4) or (ut == 33 and (cur_ai == 55 or cur_ai == 0)) or (not is_hq and cur_ai == 0)

    local q = self.build_queue[bldg]
    if not is_idle and q and #q >= 5 then
        self:write_message("QUEUE IS FULL!")
        self.audio:play_sfx(0)
        return
    end

    if not self:check_resources(cost_id) then return end

    if is_idle then
        self.unit_working[bldg] = 1
        self.unit_ai[bldg] = prod_ai
        self.unit_timer[bldg] = 25
        self.audio:play_sfx(14)
    else
        if not q then q = {}; self.build_queue[bldg] = q end
        q[#q + 1] = { ai = prod_ai, cost = cost_id }
        self.audio:play_sfx(7)
    end
end

function M:toggle_control_mode()
    if self.control_mode == "modern" then
        self.control_mode = "classic"
        self.selected_group = nil
        self.box_drag.active = false
        self.panning = false
        self.minimap_dragging = false
        self.pings = {}
        self.hover_cx, self.hover_cy, self.hover_cmd_row = nil, nil, nil
        self:find_map_offset()
    else
        self.control_mode = "modern"
    end
    self:save_settings()
end

function M:add_ping(tx, ty, kind)
    self.pings[#self.pings + 1] = { x = tx, y = ty, kind = kind or "move", t = 1.0 }
end

function M:center_camera_on(mx, my)
    local tw = self.view_tiles_w or self.screen_width
    local th = self.view_tiles_h or 9
    local max_ox = math.max(0, 256 - tw)
    local max_oy = math.max(0, 128 - th)
    self.map_offs_x = math.max(0, math.min(max_ox, math.floor(mx - tw / 2)))
    self.map_offs_y = math.max(0, math.min(max_oy, math.floor(my - th / 2)))
end

function M:get_tiledata(set_num)
    if not self.tiledata_cache[set_num] then
        self.tiledata_cache[set_num] = assets.load_tiledata(set_num)
    end
    return self.tiledata_cache[set_num]
end

function M:get_mirrors(set_num)
    if not self.mirrors_cache[set_num] then
        self.mirrors_cache[set_num] = assets.load_mirrors(set_num)
    end
    return self.mirrors_cache[set_num]
end

function M:clear_all_units()
    self.unit_type = {}
    self.unit_x = {}
    self.unit_y = {}
    self.unit_dest_x = {}
    self.unit_dest_y = {}
    self.unit_tile = {}
    self.unit_tile_under = {}
    self.unit_health = {}
    self.unit_working = {}
    self.unit_gen_a = {}
    self.unit_gen_b = {}
    self.unit_gen_c = {}
    self.unit_timer = {}
    self.unit_ai = {}
    self.unit_alt_x = {}
    self.unit_alt_y = {}
    for i = 0, 255 do
        self.unit_type[i] = 0
        self.unit_x[i] = 0
        self.unit_y[i] = 0
        self.unit_dest_x[i] = 0
        self.unit_dest_y[i] = 0
        self.unit_tile[i] = 0
        self.unit_tile_under[i] = 1
        self.unit_health[i] = 0
        self.unit_working[i] = 0
        self.unit_gen_a[i] = 0
        self.unit_gen_b[i] = 0
        self.unit_gen_c[i] = 0
        self.unit_timer[i] = 0
        self.unit_ai[i] = 0
        self.unit_alt_x[i] = 0
        self.unit_alt_y[i] = 0
    end
    self.hotkeys = {}
    for i = 0, 9 do self.hotkeys[i] = 0 end
end

function M:map_get(x, y)
    if x < 0 or x > 255 or y < 0 or y > 127 then return 0 end
    return self.map[y * 256 + x] or 0
end

function M:map_set(x, y, val)
    if x < 0 or x > 255 or y < 0 or y > 127 then return end
    self.map[y * 256 + x] = val
    if self.mp_active and self.mp_is_host and self.mp_ctrl then
        self.mp_ctrl:record_tile(x, y, val)
    end
end

function M:write_message(msg)
    self.info_msgs[1] = self.info_msgs[2]
    self.info_msgs[2] = self.info_msgs[3]
    self.info_msgs[3] = msg
    self.info_timer1 = 90
    self.info_timer2 = 0
end

function M:get_clock_string()
    local secs = math.floor((self.clock_ticks * 5) / 91)
    if secs > 59 then secs = 59 end
    return string.format("%02d:%02d:%02d", self.clock_hours, self.clock_minutes, secs)
end

-- Map loading & initialization (warning: desert climate may attract sandworms)

function M:start_new_game()
    self:clear_all_units()
    local minfo = self.maps[self.map_idx]
    self.tile_set = minfo.climates[self.climate_idx] or minfo.climates[1] or 1
    self.tiledata = self:get_tiledata(self.tile_set)
    self.map = assets.load_map(minfo.file)

    -- Apply mirroring if enabled
    if self.mirror_h or self.mirror_v then
        local mir = self:get_mirrors(self.tile_set)
        if self.mirror_h then
            for y = 0, 127 do
                local row = y * 256
                for x = 0, 127 do
                    local a = self.map[row + x]
                    local b = self.map[row + (255 - x)]
                    self.map[row + x] = mir.h[b] or b
                    self.map[row + (255 - x)] = mir.h[a] or a
                end
            end
        end
        if self.mirror_v then
            for y = 0, 63 do
                local r1 = y * 256
                local r2 = (127 - y) * 256
                for x = 0, 255 do
                    local a = self.map[r1 + x]
                    local b = self.map[r2 + x]
                    self.map[r1 + x] = mir.v[b] or b
                    self.map[r2 + x] = mir.v[a] or a
                end
            end
        end
    end

    -- Starting resources by difficulty (from RESET_GAME in game.s)
    if self.game_diff == 0 then
        self.qty_minerals, self.qty_gas, self.qty_energy = 255, 100, 150
    elseif self.game_diff == 1 then
        self.qty_minerals, self.qty_gas, self.qty_energy = 100, 20, 20
    else
        self.qty_minerals, self.qty_gas, self.qty_energy = 35, 15, 10
    end

    self.selected_unit = 0
    self.browse_mode = false
    self.big_cursor_mode = false
    self.hilite_mode = 6
    self.build_menu_page = nil
    self.clock_ticks = 0
    self.clock_minutes = 0
    self.clock_hours = 0
    self.end_game_detected = false
    self.info_msgs = { "", "", "" }

    self.rally_points = {}
    self.build_queue = {}
    self:scan_map_for_initial_units()
    self:reset_fog_of_war()
    self.state = "playing"
    self.renderer:compute_layout(self)
    self:find_map_offset()
    self.audio:play_music(minfo.music or 1)
end

function M:scan_map_for_initial_units()
    local function create_unit(utype, tile, health, x, y, under_dx)
        for i = 0, 19 do
            if self.unit_type[i] == 0 then
                self.unit_type[i] = utype
                self.unit_tile[i] = tile
                self.unit_health[i] = health
                self.unit_x[i] = x
                self.unit_y[i] = y
                self.unit_tile_under[i] = self:map_get(x + under_dx, y)
                if utype == 8 then self.unit_ai[i] = 43; self.unit_timer[i] = 10 end
                return i
            end
        end
    end

    for y = 0, 127 do
        for x = 0, 255 do
            local t = self:map_get(x, y)
            if t == 0x50 then create_unit(1, t, 20, x, y, 1)
            elseif t == 0x51 then create_unit(1, t, 20, x, y, -1)
            elseif t == 0x52 then create_unit(8, t, 10, x, y, 1)
            elseif t == 0x53 then create_unit(8, t, 10, x, y, -1)
            elseif t == 0x54 then create_unit(9, t, 20, x, y, 1)
            elseif t == 0x55 then create_unit(9, t, 20, x, y, -1)
            elseif t == 0x58 then create_unit(2, t, 85, x, y, 1)
            elseif t == 0x59 then create_unit(2, t, 85, x, y, -1)
            elseif t == 0x7C then
                for i = 20, 63 do
                    if self.unit_type[i] == 0 then
                        self.unit_type[i] = 20
                        self.unit_tile[i] = 0x7C
                        self.unit_tile_under[i] = 1
                        self.unit_health[i] = 200
                        self.unit_ai[i] = 4
                        self.unit_timer[i] = 1
                        self.unit_x[i] = x
                        self.unit_y[i] = y
                        break
                    end
                end
            elseif t == 0xCC and self:map_get(x + 1, y) == 0xCD then
                for i = 128, 195 do
                    if self.unit_type[i] == 0 then
                        self.unit_type[i] = 33
                        self.unit_tile[i] = 0xCC
                        self.unit_tile_under[i] = 1
                        self.unit_health[i] = 250
                        self.unit_ai[i] = 29
                        self.unit_timer[i] = ((i * 2) % 256) + 1
                        self.unit_x[i] = x
                        self.unit_y[i] = y
                        break
                    end
                end
            end
        end
    end

    self.unit_count_timer = 1
    self:update_unit_counts()
end

function M:find_map_offset()
    if self.browse_mode then return end
    local su = self.selected_unit
    local ux = self.unit_x[su] or 0
    local uy = self.unit_y[su] or 0
    local tw = self.view_tiles_w or self.screen_width
    local th = self.view_tiles_h or 9
    local half_w = math.floor(tw / 2)
    local half_h = math.floor(th / 2)
    local max_ox = math.max(0, 256 - tw)
    local max_oy = math.max(0, 128 - th)
    local ox = ux - half_w
    if ox < 0 then ox = 0 elseif ox > max_ox then ox = max_ox end
    local oy = uy - half_h
    if oy < 0 then oy = 0 elseif oy > max_oy then oy = max_oy end
    self.map_offs_x = ox
    self.map_offs_y = oy
end

-- Resource checking & helpers ("I'm sorry Dave, I'm afraid you don't have enough minerals.")

function M:check_resources(cost_id)
    local cm = COST_MIN[cost_id] or 0
    local cg = COST_GAS[cost_id] or 0
    local ce = COST_NRG[cost_id] or 0
    if self.qty_minerals < cm or self.qty_gas < cg or self.qty_energy < ce then
        self:write_message("REQ. TO BUILD:")
        self:write_message(string.format("MINERALS:%03d  ", cm))
        self:write_message(string.format("GAS:%03d EN:%03d", cg, ce))
        self.audio:play_sfx(0)
        return false
    end
    self.qty_minerals = self.qty_minerals - cm
    self.qty_gas = self.qty_gas - cg
    self.qty_energy = self.qty_energy - ce
    return true
end

function M:adjust_co_for_building(x, y)
    local t = self:map_get(x, y)
    local attr = self.tiledata.attrib[t] or 0
    if band(attr, 0x40) ~= 0 then x = x - 1 end
    if band(attr, 0x80) ~= 0 then y = y - 1 end
    return x, y
end

function M:find_unit_at(x, y)
    for i = 0, 195 do
        if self.unit_type[i] ~= 0 and self.unit_x[i] == x and self.unit_y[i] == y then
            return i
        end
    end
    return nil
end

function M:can_unit_enter(u, nx, ny)
    if nx < 0 or nx > 255 or ny < 0 or ny > 127 then return false end
    local t = self:map_get(nx, ny)
    local ut = self.unit_type[u]
    local attr = self.tiledata.attrib[t] or 0
    if ut == 10 then -- Fighter Jet flies over all terrain (only avoids colliding with other units/buildings)
        return band(attr, 0x20) == 0
    end
    if ut == 4 then -- Frigate swims on water!
        return WATER_TILES[t] == true
    end
    return band(attr, 0x01) ~= 0
end

function M:move_unit(u, dx, dy, follow_camera)
    local ux, uy = self.unit_x[u], self.unit_y[u]
    local nx, ny = ux + dx, uy + dy
    if not self:can_unit_enter(u, nx, ny) then
        return false
    end
    -- Restore old under-tile
    self:map_set(ux, uy, self.unit_tile_under[u])
    -- Update position & facing tile
    self.unit_x[u] = nx
    self.unit_y[u] = ny
    self.unit_tile_under[u] = self:map_get(nx, ny)
    local ut = self.unit_type[u]
    if dx < 0 and DIR_TILE_LEFT[ut] then self.unit_tile[u] = DIR_TILE_LEFT[ut]
    elseif dx > 0 and DIR_TILE_RIGHT[ut] then self.unit_tile[u] = DIR_TILE_RIGHT[ut]
    elseif dy < 0 and DIR_TILE_UP[ut] then self.unit_tile[u] = DIR_TILE_UP[ut]
    elseif dy > 0 and DIR_TILE_DOWN[ut] then self.unit_tile[u] = DIR_TILE_DOWN[ut]
    end
    self:map_set(nx, ny, self.unit_tile[u])
    -- Only snap camera when driving directly with keyboard arrows (keeps free RTS camera!)
    if follow_camera and u == self.selected_unit then
        self:find_map_offset()
    end
    return true
end

function M:find_free_slot(from, to)
    for i = from, to do
        if self.unit_type[i] == 0 then return i end
    end
    return nil
end

function M:find_delivery_location(bldg, water_only)
    local bx, by = self.unit_x[bldg], self.unit_y[bldg]
    -- Perimeter around 2x2 building
    local offsets = {
        {0, 2}, {1, 2}, {-1, 0}, {-1, 1}, {2, 0}, {2, 1}, {0, -1}, {1, -1}
    }
    for _, o in ipairs(offsets) do
        local x, y = bx + o[1], by + o[2]
        if x >= 0 and x <= 255 and y >= 0 and y <= 127 then
            local t = self:map_get(x, y)
            if water_only then
                if WATER_TILES[t] then return x, y end
            else
                local attr = self.tiledata.attrib[t] or 0
                if band(attr, 0x01) ~= 0 then return x, y end
            end
        end
    end
    return nil, nil
end

-- Main 18.2 Hz simulation loop (no flux capacitor required)

function M:update(dt)
    if self.mp_ctrl then
        self.mp_ctrl:update(self, dt)
    end
    if self.renderer:is_modern_menu(self) then
        self.renderer.menu_ui:update(dt)
        return
    end
    if self.state ~= "playing" and self.state ~= "radar" then
        return
    end

    -- Update visual click pings
    for i = #self.pings, 1, -1 do
        self.pings[i].t = self.pings[i].t - dt * 2.6
        if self.pings[i].t <= 0 then
            table.remove(self.pings, i)
        end
    end

    -- Smooth camera panning in Modern mode (arrow keys + optional edge scrolling)
    if self.state == "playing" and self.control_mode == "modern" then
        local lay = self.renderer.layout
        local max_ox = math.max(0, 256 - lay.tiles_w)
        local max_oy = math.max(0, 128 - lay.tiles_h)

        -- Arrow keys control the camera smoothly in Modern mode
        if not self.browse_mode and not self.build_menu_page then
            local kx, ky = 0, 0
            if love.keyboard.isDown("left")  then kx = kx - 1 end
            if love.keyboard.isDown("right") then kx = kx + 1 end
            if love.keyboard.isDown("up")    then ky = ky - 1 end
            if love.keyboard.isDown("down")  then ky = ky + 1 end
            if kx ~= 0 or ky ~= 0 then
                local kspeed = 24 * dt
                self.key_cam_x = self.key_cam_x + kx * kspeed
                self.key_cam_y = self.key_cam_y + ky * kspeed
                local sx = (self.key_cam_x >= 1) and 1 or ((self.key_cam_x <= -1) and -1 or 0)
                local sy = (self.key_cam_y >= 1) and 1 or ((self.key_cam_y <= -1) and -1 or 0)
                if sx ~= 0 or sy ~= 0 then
                    self.key_cam_x = self.key_cam_x - sx
                    self.key_cam_y = self.key_cam_y - sy
                    self.map_offs_x = math.max(0, math.min(max_ox, self.map_offs_x + sx))
                    self.map_offs_y = math.max(0, math.min(max_oy, self.map_offs_y + sy))
                end
            else
                self.key_cam_x = 0
                self.key_cam_y = 0
            end
        end

        -- Edge scrolling
        if self.edge_scroll and not self.panning and not self.minimap_dragging and love.window.hasMouseFocus() then
            local vx, vy = self.renderer.mouse_vx, self.renderer.mouse_vy
            local margin = 10
            local speed = 22 * dt
            local ex, ey = 0, 0
            if vx >= 0 and vx < lay.vw and vy >= 0 and vy < lay.vh then
                if vx < margin then ex = -speed
                elseif vx > lay.vw - margin then ex = speed end
                if vy < margin then ey = -speed
                elseif vy > lay.vh - margin then ey = speed end
            end
            if ex ~= 0 or ey ~= 0 then
                self.edge_accum_x = self.edge_accum_x + ex
                self.edge_accum_y = self.edge_accum_y + ey
                local sx = (self.edge_accum_x >= 1) and 1 or ((self.edge_accum_x <= -1) and -1 or 0)
                local sy = (self.edge_accum_y >= 1) and 1 or ((self.edge_accum_y <= -1) and -1 or 0)
                if sx ~= 0 or sy ~= 0 then
                    self.edge_accum_x = self.edge_accum_x - sx
                    self.edge_accum_y = self.edge_accum_y - sy
                    self.map_offs_x = math.max(0, math.min(max_ox, self.map_offs_x + sx))
                    self.map_offs_y = math.max(0, math.min(max_oy, self.map_offs_y + sy))
                end
            else
                self.edge_accum_x = 0
                self.edge_accum_y = 0
            end
        end
    end

    -- Multiplayer Client skips local AI simulation; Host snapshots are authoritative!
    if self.mp_active and not self.mp_is_host then
        return
    end

    self.tick_accum = self.tick_accum + dt * (self.game_speed or 1.0)
    while self.tick_accum >= self.tick_interval do
        self.tick_accum = self.tick_accum - self.tick_interval
        self:background_tick()
    end
end

function M:background_tick()
    -- Clock (1092 ticks = 1 minute)
    self.clock_ticks = self.clock_ticks + 1
    if self.clock_ticks >= 1092 then
        self.clock_ticks = 0
        self.clock_minutes = self.clock_minutes + 1
        if self.clock_minutes >= 60 then
            self.clock_minutes = 0
            self.clock_hours = self.clock_hours + 1
        end
    end

    -- Periodic unit count
    self.unit_count_timer = self.unit_count_timer - 1
    if self.unit_count_timer <= 0 then
        self:update_unit_counts()
    end

    -- Info window scroll-off
    if self.info_timer2 < 5 then
        self.info_timer1 = self.info_timer1 - 1
        if self.info_timer1 <= 0 then
            self.info_msgs[1] = self.info_msgs[2]
            self.info_msgs[2] = self.info_msgs[3]
            self.info_msgs[3] = ""
            self.info_timer1 = 8
            self.info_timer2 = self.info_timer2 + 1
        end
    end

    -- Periodic Fog of War refresh (~3x/sec)
    if self.fog_of_war then
        self.fog_timer = self.fog_timer - 1
        if self.fog_timer <= 0 then
            self:update_fog_of_war()
            self.fog_timer = 6
        end
    end

    -- Run unit AIs (slots 0..211)
    for u = 0, 211 do
        if self.unit_type[u] ~= 0 and self.unit_ai[u] ~= 0 then
            self.unit_timer[u] = self.unit_timer[u] - 1
            if self.unit_timer[u] <= 0 then
                self:run_unit_ai(u, self.unit_ai[u])
            end
        end
    end

    -- Unit highlight blink & off-screen attack alert cooldown
    if self.hilite_mode > 0 then
        self.hilite_mode = self.hilite_mode - 1
    end
    if self.alert_cooldown > 0 then
        self.alert_cooldown = self.alert_cooldown - 1
    end

    if self.end_game_detected and not self.mp_active then
        self.state = "gameover"
        if self.unit_count_plbldg > 0 then
            self.audio:play_music(8) -- Win
        else
            self.audio:play_music(9) -- Lose
        end
    end
end

function M:update_unit_counts()
    self.unit_count_timer = 128
    local pu, pb, eu, eb = 0, 0, 0, 0
    if self.mp_active then
        for i = 0, 195 do
            local ut = self.unit_type[i]
            if ut ~= 0 then
                if self:is_own_unit(i, self.local_player) then
                    if ut >= 20 then pb = pb + 1 else pu = pu + 1 end
                elseif self:is_enemy_unit(i, self.local_player) then
                    if ut >= 20 then eb = eb + 1 else eu = eu + 1 end
                end
            end
        end
        self.unit_count_plunits = pu
        self.unit_count_plbldg = pb
        self.unit_count_enunits = eu
        self.unit_count_enbldg = eb
        return
    end
    for i = 0, 19 do if self.unit_type[i] ~= 0 then pu = pu + 1 end end
    for i = 20, 63 do if self.unit_type[i] ~= 0 then pb = pb + 1 end end
    for i = 64, 127 do if self.unit_type[i] ~= 0 then eu = eu + 1 end end
    for i = 128, 195 do if self.unit_type[i] ~= 0 then eb = eb + 1 end end
    self.unit_count_plunits = pu
    self.unit_count_plbldg = pb
    self.unit_count_enunits = eu
    self.unit_count_enbldg = eb
    if pb == 0 or eb == 0 then
        self.end_game_detected = true
    end
end

-- Unit & building AI routines (definitely not Skynet, probably)

function M:run_unit_ai(u, ai)
    if ai == 1 then -- Power Station
        self.unit_timer[u] = 90
        local own = self.mp_active and (self.unit_owner[u] or 1) or 1
        local pmin = self.mp_active and 16 or 20
        local pmax = self.mp_active and 127 or 63
        local count = 0
        for p = pmin, pmax do
            if self.unit_type[p] == 23 and self.unit_gen_a[p] == u and (not self.mp_active or self:is_own_unit(p, own)) then
                count = count + 1
            end
        end
        self.unit_gen_a[u] = count
        if count > 0 then
            self:with_player_res(own, function()
                self.qty_energy = math.min(255, self.qty_energy + count)
            end)
        end

    elseif ai == 2 then -- Solar Panel
        self.unit_timer[u] = 60
        local own = self.mp_active and (self.unit_owner[u] or 1) or 1
        local pmin = self.mp_active and 16 or 20
        local pmax = self.mp_active and 127 or 63
        local ux, uy = self.unit_x[u], self.unit_y[u]
        local linked = 0
        for p = pmin, pmax do
            if self.unit_type[p] == 22 and (not self.mp_active or self:is_own_unit(p, own)) then
                if math.abs(self.unit_x[p] - ux) <= 6 and math.abs(self.unit_y[p] - uy) <= 6 then
                    linked = p
                    break
                end
            end
        end
        self.unit_gen_a[u] = linked

    elseif ai == 3 then -- Missile Silo arming
        self.unit_timer[u] = 45
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            self.unit_working[u] = 0
            self.unit_ai[u] = 0
            self.unit_gen_a[u] = 1 -- ARMED
            self.audio:play_sfx(13)
        end

    elseif ai == 4 then -- Headquarters idle
        self.unit_timer[u] = 255

    elseif ai == 5 or ai == 13 then -- Traveller with bounded A* pathfinding (5=exact, 13=adjacent)
        self.unit_timer[u] = (self.unit_type[u] == 10) and 2 or ((self.unit_type[u] == 9) and 3 or 6)
        local ux, uy = self.unit_x[u], self.unit_y[u]
        local dest_x, dest_y = self.unit_dest_x[u], self.unit_dest_y[u]
        local adx, ady = math.abs(dest_x - ux), math.abs(dest_y - uy)
        if (ai == 5 and adx == 0 and ady == 0) or (ai == 13 and adx <= 1 and ady <= 1) then
            local next_ai = self.unit_gen_a[u]
            self.unit_ai[u] = next_ai
            self.unit_timer[u] = 2
            self.unit_gen_a[u] = 0
            self.unit_paths[u] = nil
            return
        end

        local path = self.unit_paths[u]
        if not path or #path == 0 then
            path = pathfind.find_path(ux, uy, dest_x, dest_y, function(nx, ny)
                return self:can_unit_enter(u, nx, ny)
            end, ai == 13, 450)
            self.unit_paths[u] = path
        end

        local moved = false
        if path and #path > 0 then
            local step = path[1]
            local sdx, sdy = step[1] - ux, step[2] - uy
            if math.abs(sdx) + math.abs(sdy) == 1 and self:move_unit(u, sdx, sdy, false) then
                table.remove(path, 1)
                moved = true
            else
                -- Path blocked dynamically (e.g. another unit); recompute once
                self.unit_paths[u] = nil
                path = pathfind.find_path(ux, uy, dest_x, dest_y, function(nx, ny)
                    return self:can_unit_enter(u, nx, ny)
                end, ai == 13, 450)
                self.unit_paths[u] = path
                if path and #path > 0 then
                    local s2 = path[1]
                    if self:move_unit(u, s2[1] - ux, s2[2] - uy, false) then
                        table.remove(path, 1)
                        moved = true
                    end
                end
            end
        end

        if not moved then
            self.unit_alt_x[u] = self.unit_alt_x[u] + 1
            if self.unit_alt_x[u] > 4 then
                self.unit_ai[u] = (self.unit_type[u] == 8) and 43 or 0
                self.unit_alt_x[u] = 0
                self.unit_paths[u] = nil
            end
        else
            self.unit_alt_x[u] = 0
        end

    elseif ai == 6 or ai == 7 or ai == 22 or ai == 24 or ai == 40 or ai == 41 or ai == 42 or ai == 50 or ai == 51 or ai == 52 then
        -- Unit production (Human Factory/HQ + Playable Protoid Pyramid/ProtFactory) with Build Queue!
        self.unit_timer[u] = (ai >= 50) and 20 or 25
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            local water_only = (ai == 24)
            local sx, sy = self:find_delivery_location(u, water_only)
            local own = self.mp_active and (self.unit_owner[u] or 1) or 1
            local slot = self:alloc_player_slot(own, false)
            if not slot then
                if own == self.local_player then
                    self:write_message("MAX UNIT      ")
                    self:write_message("LIMIT REACHED ")
                    self.audio:play_sfx(0)
                end
            elseif not sx then
                if own == self.local_player then
                    self:write_message("FACTORY EXIT  ")
                    self:write_message("IS BLOCKED!   ")
                    self.audio:play_sfx(0)
                end
            else
                local spec = {
                    [6]  = { t=1,  tile=0x50, hp=20,  ai=0  }, -- Builder
                    [7]  = { t=2,  tile=0x58, hp=85,  ai=0  }, -- Tank
                    [22] = { t=3,  tile=0x8C, hp=180, ai=0  }, -- Heavy Tank
                    [24] = { t=4,  tile=0x5E, hp=150, ai=0  }, -- Frigate
                    [40] = { t=10, tile=0x5A, hp=45,  ai=0  }, -- Fighter Jet!
                    [41] = { t=9,  tile=0x54, hp=20,  ai=0  }, -- Scout
                    [42] = { t=8,  tile=0x52, hp=10,  ai=43 }, -- Soldier
                    [50] = { t=5,  tile=0xA8, hp=50,  ai=0  }, -- Protoid Worker
                    [51] = { t=6,  tile=0xAA, hp=100, ai=0  }, -- Protoid Warrior
                    [52] = { t=7,  tile=0xAD, hp=180, ai=0  }, -- Protoid Tank
                }
                local sp = spec[ai]
                self.unit_type[slot] = sp.t
                self.unit_owner[slot] = own
                self.unit_tile[slot] = sp.tile
                self.unit_health[slot] = sp.hp
                self.unit_x[slot] = sx
                self.unit_y[slot] = sy
                self.unit_tile_under[slot] = self:map_get(sx, sy)
                self.unit_ai[slot] = sp.ai
                self.unit_timer[slot] = 10
                self:map_set(sx, sy, sp.tile)
                -- Send newly produced unit to building's Rally Point if set!
                local rp = self.rally_points[u]
                if rp then
                    self.unit_dest_x[slot] = rp.x
                    self.unit_dest_y[slot] = rp.y
                    self.unit_gen_a[slot] = sp.ai
                    self.unit_ai[slot] = 5
                    self.unit_paths[slot] = nil
                    self.unit_timer[slot] = 4
                end
                self.audio:play_sfx(13)
            end

            -- Pop next queued unit if build queue has pending items!
            local q = self.build_queue[u]
            if q and #q > 0 then
                local nxt = table.remove(q, 1)
                self.unit_working[u] = 1
                self.unit_ai[u] = nxt.ai
                self.unit_timer[u] = 25
            else
                self.unit_working[u] = 0
                local bt = self.unit_type[u]
                self.unit_ai[u] = (bt == 20 and 4) or (bt == 33 and 55) or 0
            end
        end

    elseif ai == 8 then -- Smelter searching for minerals
        self.unit_timer[u] = 30
        local bx, by = self.unit_x[u], self.unit_y[u]
        local offsets = { {-1,0}, {-1,1}, {2,0}, {2,1}, {0,-1}, {1,-1}, {0,2}, {1,2} }
        for _, o in ipairs(offsets) do
            local x, y = bx + o[1], by + o[2]
            local t = self:map_get(x, y)
            if MINERAL_TILES[t] then
                self.unit_dest_x[u] = x
                self.unit_dest_y[u] = y
                self.unit_ai[u] = 9
                self.unit_working[u] = 1
                self.unit_timer[u] = 20
                return
            end
        end

    elseif ai == 9 then -- Smelter refining minerals
        self.unit_timer[u] = 20
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            local mx, my = self.unit_dest_x[u], self.unit_dest_y[u]
            local t = self:map_get(mx, my)
            if MINERAL_TILES[t] then
                local yield = (t == 0x06 or t == 0x07) and 25 or 12
                local own = self.mp_active and (self.unit_owner[u] or 1) or 1
                self:with_player_res(own, function()
                    self.qty_minerals = math.min(255, self.qty_minerals + yield)
                end)
                self:map_set(mx, my, 0x01) -- grass
            end
            self.unit_working[u] = 0
            self.unit_ai[u] = 8
        end

    elseif ai == 10 then -- Gas Refinery
        self.unit_timer[u] = 120
        local own = self.mp_active and (self.unit_owner[u] or 1) or 1
        self:with_player_res(own, function()
            self.qty_gas = math.min(255, self.qty_gas + 2)
        end)

    elseif ai == 11 then -- Projectile
        self:ai_projectile(u)

    elseif ai == 12 then -- Small explosion cleanup (overlay only, never touches map)
        self.unit_type[u] = 0
        self.unit_ai[u] = 0

    elseif ai == 14 then -- Builder constructing 2x2 building
        self:ai_construction(u)

    elseif ai == 15 then -- Builder pickup
        local tx, ty = self.unit_dest_x[u], self.unit_dest_y[u]
        local t = self:map_get(tx, ty)
        local attr = self.tiledata.attrib[t] or 0
        if band(attr, 0x10) ~= 0 and not WATER_TILES[t] then
            self.unit_gen_c[u] = t
            self:map_set(tx, ty, 0x01)
            self.audio:play_sfx(18)
        else
            self:write_message("CANNOT MOVE   ")
            self:write_message("THIS OBJECT!  ")
            self.audio:play_sfx(0)
        end
        self.unit_ai[u] = 0

    elseif ai == 16 then -- Builder dropoff
        local tx, ty = self.unit_dest_x[u], self.unit_dest_y[u]
        local t = self:map_get(tx, ty)
        local attr = self.tiledata.attrib[t] or 0
        if band(attr, 0x01) ~= 0 and self.unit_gen_c[u] ~= 0 then
            self:map_set(tx, ty, self.unit_gen_c[u])
            self.unit_gen_c[u] = 0
            self.audio:play_sfx(18)
        else
            self:write_message("SOMETHING IS  ")
            self:write_message("IN THE WAY!   ")
            self.audio:play_sfx(0)
        end
        self.unit_ai[u] = 0

    elseif ai == 17 then -- Builder bulldoze
        local tx, ty = self.unit_dest_x[u], self.unit_dest_y[u]
        local t = self:map_get(tx, ty)
        local attr = self.tiledata.attrib[t] or 0
        if band(attr, 0x04) ~= 0 then
            local dest = self.tiledata.destruct[t] or 0x02
            self:map_set(tx, ty, dest)
            self.audio:play_sfx(11)
        else
            self:write_message("CAN'T BULLDOZE")
            self:write_message("THAT!         ")
            self.audio:play_sfx(0)
        end
        self.unit_ai[u] = 0

    elseif ai == 18 then -- Alien / Playable Sentry Pod (anti-ground + anti-air defense!)
        self.unit_timer[u] = 24
        self:ai_auto_shoot(u, 0, 63, 6, 5, 16, 0xB6)

    elseif ai == 19 then -- Tank Self-Destruct
        self.unit_timer[u] = 3
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            local x, y = self.unit_x[u], self.unit_y[u]
            self:kill_unit(u)
            self:spawn_large_explosion(x, y)
        end

    elseif ai == 20 then -- Large explosion
        self:ai_large_explosion(u)

    elseif ai == 21 then -- Nuclear missile falling ("Nuke the entire site from orbit. It's the only way to be sure.")
        self.unit_timer[u] = 1
        self.unit_gen_a[u] = self.unit_gen_a[u] - 1
        if self.unit_gen_a[u] <= 0 then
            local x, y = self.unit_x[u], self.unit_y[u]
            self.unit_type[u] = 0
            self.unit_ai[u] = 0
            self:spawn_large_explosion(x, y)
            self:spawn_large_explosion(math.max(1, x - 2), y)
            self:spawn_large_explosion(math.min(254, x + 2), y)
        end

    elseif ai == 23 then -- Heavy Tank Sentry Mode
        self.unit_timer[u] = 18
        self:ai_auto_shoot(u, 64, 195, 5, 4, 40, 0xB6)

    elseif ai == 25 then -- Builder build wall
        local tx, ty = self.unit_dest_x[u], self.unit_dest_y[u]
        if self:check_resources(11) then
            self:map_set(tx, ty, 0x6F) -- brick wall
            self.audio:play_sfx(14)
        end
        self.unit_ai[u] = 0

    elseif ai == 26 then -- Builder build bridge
        local tx, ty = self.unit_dest_x[u], self.unit_dest_y[u]
        if WATER_TILES[self:map_get(tx, ty)] and self:check_resources(12) then
            self:map_set(tx, ty, 0x1B) -- bridge
            self.audio:play_sfx(14)
        end
        self.unit_ai[u] = 0

    elseif ai == 27 then -- Convert to Sentry Mode (Heavy Tank tile + 8 -> 0x94..0x97)
        self.unit_timer[u] = 6
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            self.unit_working[u] = 0
            self.unit_type[u] = 32
            local nt = self.unit_tile[u] + 8
            self.unit_tile[u] = nt
            self:map_set(self.unit_x[u], self.unit_y[u], nt)
            self.unit_ai[u] = 23
            self.unit_timer[u] = 10
        end

    elseif ai == 28 then -- Convert to Assault Mode (Sentry Tank tile - 8 -> 0x8C..0x8F)
        self.unit_timer[u] = 6
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            self.unit_working[u] = 0
            self.unit_type[u] = 3
            local nt = self.unit_tile[u] - 8
            self.unit_tile[u] = nt
            self:map_set(self.unit_x[u], self.unit_y[u], nt)
            self.unit_ai[u] = 0
        end

    elseif ai == 29 then -- Protoid Pyramid AI
        self:ai_pyramid(u)

    elseif ai == 30 then -- Protoid Sentry construction
        self.unit_timer[u] = 90
        self.unit_gen_a[u] = self.unit_gen_a[u] + 1
        if self.unit_gen_a[u] == 1 then
            self.unit_tile_under[u] = self:map_get(self.unit_x[u], self.unit_y[u])
            self:map_set(self.unit_x[u], self.unit_y[u], 0xDF)
        elseif self.unit_gen_a[u] >= 5 then
            self.unit_type[u] = 30
            self.unit_ai[u] = 18
            self.unit_tile[u] = 0xAF -- Real SENTRY POD tile!
            self.unit_health[u] = 100
            self:map_set(self.unit_x[u], self.unit_y[u], 0xAF)
        end

    elseif ai == 31 then -- Protoid Building construction
        self:ai_prot_const(u)

    elseif ai == 32 or ai == 33 or ai == 34 then -- Protoid spawners
        self.unit_timer[u] = math.max(120, 240 - self.game_diff * 45)
        self:spawn_protoid_unit(u, ai)

    elseif ai == 35 then -- Protoid other building
        self.unit_timer[u] = 255

    elseif ai == 36 or ai == 37 or ai == 39 then -- Protoid warriors (clone / adv / tank)
        self:ai_protoid_warrior(u, ai)

    elseif ai == 38 then -- Weapon recharge
        self.unit_gen_c[u] = 0
        self.unit_ai[u] = (self.unit_type[u] == 8) and 43 or 0

    elseif ai == 43 then -- Idle Soldier auto-fire (brave redshirts doing their best)
        self.unit_timer[u] = 18
        self:ai_auto_shoot(u, 64, 195, 4, 4, 8, 0xB7)

    elseif ai == 53 then -- Playable Protoid Worker deploys a Sentry Pod (0xAF) nearby
        self.unit_timer[u] = 8
        self.unit_working[u] = self.unit_working[u] + 1
        if self.unit_working[u] >= 11 then
            local ux, uy = self.unit_x[u], self.unit_y[u]
            local own = self.unit_owner[u] or 1
            local px, py = nil, nil
            for _, o in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1}, {1,1}, {-1,1} }) do
                local nx, ny = ux + o[1], uy + o[2]
                if nx >= 1 and nx <= 254 and ny >= 1 and ny <= 126 then
                    local t = self:map_get(nx, ny)
                    if band(self.tiledata.attrib[t] or 0, 0x01) ~= 0 then
                        px, py = nx, ny
                        break
                    end
                end
            end
            local slot = px and self:alloc_player_slot(own, true) or nil
            if slot and px then
                self.unit_type[slot] = 30 -- Sentry Pod
                self.unit_owner[slot] = own
                self.unit_tile[slot] = 0xAF
                self.unit_tile_under[slot] = self:map_get(px, py)
                self.unit_health[slot] = 100
                self.unit_ai[slot] = 18 -- Automated Sentry Pod turret!
                self.unit_timer[slot] = 10
                self.unit_x[slot] = px
                self.unit_y[slot] = py
                self:map_set(px, py, 0xAF)
                self.audio:play_sfx(13)
            end
            self.unit_ai[u] = 0
            self.unit_working[u] = 0
        end

    elseif ai == 55 then -- Playable Protoid Pyramid HQ passive trickle
        self.unit_timer[u] = 120
        local own = self.unit_owner[u] or 1
        self:with_player_res(own, function()
            self.qty_minerals = math.min(255, self.qty_minerals + 2)
            self.qty_energy   = math.min(255, self.qty_energy + 1)
        end)

    elseif ai == 56 then -- Playable Protoid Bio-Extractor (passive mineral income!)
        self.unit_timer[u] = 95
        local own = self.unit_owner[u] or 1
        self:with_player_res(own, function()
            self.qty_minerals = math.min(255, self.qty_minerals + 6)
        end)

    elseif ai == 57 then -- Playable Protoid Energy Core (passive energy + gas!)
        self.unit_timer[u] = 95
        local own = self.unit_owner[u] or 1
        self:with_player_res(own, function()
            self.qty_energy = math.min(255, self.qty_energy + 5)
            self.qty_gas    = math.min(255, self.qty_gas + 2)
        end)

    elseif ai == 44 then -- Modern Attack-Chase AI: pursue enemy and keep firing until destroyed!
        self:ai_attack_chase(u)

    elseif ai == 45 then -- Modern Builder Auto-Harvest: gather minerals -> Smelter (waits if full!)
        self:ai_auto_harvest(u)
    end
end

function M:ai_attack_chase(u)
    local target = self.unit_gen_b[u]
    local ut = self.unit_type[u]
    local own = self.mp_active and (self.unit_owner[u] or 1) or 1
    if not target or self.unit_type[target] == 0 or not self:is_enemy_unit(target, own) then
        self.unit_ai[u] = (ut == 8) and 43 or 0
        self.unit_gen_b[u] = 0
        self.unit_paths[u] = nil
        return
    end

    local ux, uy = self.unit_x[u], self.unit_y[u]
    local tx, ty = self.unit_x[target], self.unit_y[target]
    local rx = (ut == 10 or ut == 8) and 4 or 5
    local ry = 4

    if math.abs(tx - ux) <= rx and math.abs(ty - uy) <= ry then
        -- In range: fire and wait for weapon cooldown!
        local dmg = (ut == 3 or ut == 7) and 50 or ((ut == 10) and 22 or ((ut == 8) and 8 or 25))
        local ptile = (ut == 3 or ut == 7 or ut == 10) and 0xB6 or 0xB7
        self.last_attack_x, self.last_attack_y = tx, ty
        self:spawn_projectile(ux, uy, tx, ty, target, dmg, ptile)
        self.unit_timer[u] = (ut == 10) and 12 or ((ut == 8) and 14 or 10)
        self.unit_paths[u] = nil
        return
    end

    -- Out of range: chase enemy using A*
    self.unit_timer[u] = (ut == 10) and 2 or ((ut == 9) and 3 or 5)
    local path = self.unit_paths[u]
    if not path or #path == 0 then
        path = pathfind.find_path(ux, uy, tx, ty, function(nx, ny)
            return self:can_unit_enter(u, nx, ny)
        end, true, 350)
        self.unit_paths[u] = path
    end
    if path and #path > 0 then
        local step = path[1]
        if self:move_unit(u, step[1] - ux, step[2] - uy, false) then
            table.remove(path, 1)
        else
            self.unit_paths[u] = nil
        end
    end
end

function M:find_nearest_smelter_drop(ux, uy, owner)
    local best_smelter, best_sd = nil, 1e9
    local best_dx, best_dy = nil, nil
    local offsets = { {-1,0}, {-1,1}, {2,0}, {2,1}, {0,-1}, {1,-1}, {0,2}, {1,2} }

    local smin = self.mp_active and 16 or 20
    local smax = self.mp_active and 127 or 63
    for s = smin, smax do
        if self.unit_type[s] == 27 and (not self.mp_active or self:is_own_unit(s, owner)) then
            local sx, sy = self.unit_x[s], self.unit_y[s]
            local sd = math.abs(sx - ux) + math.abs(sy - uy)
            if sd < best_sd then
                best_sd = sd
                best_smelter = s
                best_dx, best_dy = nil, nil
                for _, o in ipairs(offsets) do
                    local dx, dy = sx + o[1], sy + o[2]
                    if dx >= 0 and dx <= 255 and dy >= 0 and dy <= 127 then
                        local t = self:map_get(dx, dy)
                        local attr = self.tiledata.attrib[t] or 0
                        if band(attr, 0x01) ~= 0 and not MINERAL_TILES[t] and not WATER_TILES[t] then
                            best_dx, best_dy = dx, dy
                            break
                        end
                    end
                end
            end
        end
    end
    return best_smelter, best_dx, best_dy
end

function M:is_near_any_smelter(x, y)
    local smin = self.mp_active and 16 or 20
    local smax = self.mp_active and 127 or 63
    for s = smin, smax do
        if self.unit_type[s] == 27 then
            local sx, sy = self.unit_x[s], self.unit_y[s]
            if x >= sx - 1 and x <= sx + 2 and y >= sy - 1 and y <= sy + 2 then
                return true
            end
        end
    end
    return false
end

function M:has_approach_tile(u, gx, gy)
    local ux, uy = self.unit_x[u], self.unit_y[u]
    for dy = -1, 1 do
        for dx = -1, 1 do
            if not (dx == 0 and dy == 0) then
                local nx, ny = gx + dx, gy + dy
                if nx >= 0 and nx <= 255 and ny >= 0 and ny <= 127 then
                    if (nx == ux and ny == uy) or self:can_unit_enter(u, nx, ny) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

function M:find_nearest_pickup_mineral(u, cx, cy, skip_key)
    local best_score, bx, by = 1e9, nil, nil
    local r = 32
    local x1 = math.max(0, cx - r)
    local x2 = math.min(255, cx + r)
    local y1 = math.max(0, cy - r)
    local y2 = math.min(127, cy + r)
    for y = y1, y2 do
        local row = y * 256
        for x = x1, x2 do
            if not skip_key or (row + x) ~= skip_key then
                local t = self.map[row + x] or 0
                if MINERAL_TILES[t] then
                    local attr = self.tiledata.attrib[t] or 0
                    local can_pick = (band(attr, 0x10) ~= 0)
                    local can_bull = (band(attr, 0x04) ~= 0)
                    if (can_pick or can_bull) and not self:is_near_any_smelter(x, y) and self:has_approach_tile(u, x, y) then
                        local d = math.abs(x - cx) + math.abs(y - cy)
                        -- Slight preference (+3) for already-pickupable rocks, but break nearby boulders instead of marching far away!
                        local score = d + (can_pick and 0 or 3)
                        if score < best_score then
                            best_score, bx, by = score, x, y
                        end
                    end
                end
            end
        end
    end
    return bx, by
end

function M:ai_step_adjacent(u, gx, gy)
    local ux, uy = self.unit_x[u], self.unit_y[u]
    local path = self.unit_paths[u]
    if not path or #path == 0 then
        path = pathfind.find_path(ux, uy, gx, gy, function(nx, ny)
            return self:can_unit_enter(u, nx, ny)
        end, true, 400)
        self.unit_paths[u] = path
    end
    if path and #path > 0 then
        local step = path[1]
        if self:move_unit(u, step[1] - ux, step[2] - uy, false) then
            table.remove(path, 1)
            return true
        else
            self.unit_paths[u] = nil
        end
    end
    return false
end

function M:ai_auto_harvest(u)
    self.unit_timer[u] = 6
    local ux, uy = self.unit_x[u], self.unit_y[u]
    local carry = self.unit_gen_c[u] or 0

    local own = self.mp_active and (self.unit_owner[u] or 1) or 1

    if carry ~= 0 then
        -- Phase 2: Deliver mineral to nearest Smelter (wait if full!)
        local smelter, dx, dy = self:find_nearest_smelter_drop(ux, uy, own)
        if not smelter then
            self.unit_ai[u] = 0
            self.unit_paths[u] = nil
            return
        end
        if not dx then
            -- Smelter perimeter is currently full: move near Smelter and wait patiently!
            local sx, sy = self.unit_x[smelter], self.unit_y[smelter]
            if math.abs(sx - ux) > 3 or math.abs(sy - uy) > 3 then
                self:ai_step_adjacent(u, sx, sy)
            else
                self.unit_timer[u] = 15 -- Check again soon for an open slot
            end
            return
        end

        -- Free slot around Smelter found!
        if math.abs(dx - ux) <= 1 and math.abs(dy - uy) <= 1 and not (dx == ux and dy == uy) then
            local t = self:map_get(dx, dy)
            local attr = self.tiledata.attrib[t] or 0
            if band(attr, 0x01) ~= 0 then
                self:map_set(dx, dy, carry)
                self.unit_gen_c[u] = 0
                self.unit_paths[u] = nil
                self.unit_dest_x[u] = 0
                self.unit_dest_y[u] = 0
                return
            end
        end
        -- If standing on the exact drop tile, step aside first
        if dx == ux and dy == uy then
            if not self:move_unit(u, -1, 0, false) and not self:move_unit(u, 1, 0, false)
               and not self:move_unit(u, 0, -1, false) then
                self:move_unit(u, 0, 1, false)
            end
            self.unit_paths[u] = nil
            return
        end
        self:ai_step_adjacent(u, dx, dy)
    else
        -- Phase 1: Find & pick up mineral (or auto-bulldoze large boulders 0x0E/0x0F first!)
        local smelter, dx, _ = self:find_nearest_smelter_drop(ux, uy, own)
        local mx, my = self.unit_dest_x[u], self.unit_dest_y[u]
        local cur_t = self:map_get(mx, my)
        local cur_attr = self.tiledata.attrib[cur_t] or 0
        local is_boulder = MINERAL_TILES[cur_t] and band(cur_attr, 0x10) == 0 and band(cur_attr, 0x04) ~= 0

        if not smelter then
            -- Even without a Smelter, allow finishing an explicit right-click boulder break
            if not is_boulder then
                self.unit_ai[u] = 0
                self.unit_paths[u] = nil
                return
            end
        elseif not dx then
            -- Smelter perimeter is completely full: wait until space opens before fetching!
            self.unit_timer[u] = 18
            return
        end

        local valid_target = MINERAL_TILES[cur_t]
            and (band(cur_attr, 0x10) ~= 0 or band(cur_attr, 0x04) ~= 0)
            and not self:is_near_any_smelter(mx, my)
        if not valid_target then
            mx, my = self:find_nearest_pickup_mineral(u, ux, uy)
            if not mx then
                self.unit_ai[u] = 0
                self.unit_paths[u] = nil
                return
            end
            self.unit_dest_x[u] = mx
            self.unit_dest_y[u] = my
            self.unit_paths[u] = nil
        end

        if math.abs(mx - ux) <= 1 and math.abs(my - uy) <= 1 then
            local t = self:map_get(mx, my)
            local attr = self.tiledata.attrib[t] or 0
            if MINERAL_TILES[t] and band(attr, 0x10) ~= 0 then
                if not smelter then
                    self.unit_ai[u] = 0
                    self.unit_paths[u] = nil
                    return
                end
                self.unit_gen_c[u] = t
                self:map_set(mx, my, 0x01)
                self.unit_paths[u] = nil
                return
            elseif MINERAL_TILES[t] and band(attr, 0x04) ~= 0 then
                -- Auto-bulldoze large boulder (0x0F -> 0x0E -> 0x0D) until pickupable!
                local dest = self.tiledata.destruct[t] or 0x0D
                self:map_set(mx, my, dest)
                self.unit_timer[u] = 10
                if self:is_own_unit(u, self.local_player) then
                    self.audio:play_sfx(11)
                end
                return
            end
        end

        if not self:ai_step_adjacent(u, mx, my) then
            -- Target is blocked (e.g. inner boulder in a cluster or across water):
            -- First check if there's an adjacent mineral/boulder we can work on right here!
            local adj_x, adj_y = nil, nil
            for dy = -1, 1 do
                for ddx = -1, 1 do
                    if not (ddx == 0 and dy == 0) then
                        local nx, ny = ux + ddx, uy + dy
                        local nt = self:map_get(nx, ny)
                        if MINERAL_TILES[nt] and not self:is_near_any_smelter(nx, ny) then
                            local na = self.tiledata.attrib[nt] or 0
                            if band(na, 0x10) ~= 0 or band(na, 0x04) ~= 0 then
                                adj_x, adj_y = nx, ny
                                break
                            end
                        end
                    end
                end
                if adj_x then break end
            end

            if adj_x then
                self.unit_dest_x[u] = adj_x
                self.unit_dest_y[u] = adj_y
                self.unit_paths[u] = nil
            else
                -- Otherwise pick a different reachable mineral (skipping the blocked one)
                local nmx, nmy = self:find_nearest_pickup_mineral(u, ux, uy, my * 256 + mx)
                if nmx then
                    self.unit_dest_x[u] = nmx
                    self.unit_dest_y[u] = nmy
                    self.unit_paths[u] = nil
                else
                    self.unit_ai[u] = 0
                    self.unit_paths[u] = nil
                end
            end
        end
    end
end

function M:ai_construction(u)
    self.unit_timer[u] = BDATA_SPEED[self.unit_gen_b[u]] or 10
    local step = self.unit_gen_c[u]
    local bx, by = self.unit_dest_x[u], self.unit_dest_y[u]
    -- Ensure builder is not standing inside the 2x2 footprint
    local ux, uy = self.unit_x[u], self.unit_y[u]
    if ux >= bx and ux <= bx + 1 and uy >= by and uy <= by + 1 then
        if not self:move_unit(u, -1, 0) and not self:move_unit(u, 0, -1)
           and not self:move_unit(u, 2, 0) then
            self:move_unit(u, 0, 2)
        end
    end
    if step == 0 then
        -- Lay concrete & construction zone
        self:map_set(bx, by, 0x88)
        self:map_set(bx + 1, by, 0x89)
        self:map_set(bx, by + 1, 0x90)
        self:map_set(bx + 1, by + 1, 0x91)
    end
    step = step + 1
    self.unit_gen_c[u] = step
    self.unit_working[u] = math.min(10, step)

    if step >= 10 then
        local bidx = self.unit_gen_b[u]
        local tl = BDATA_TILE_TL[bidx]
        self:map_set(bx, by, tl)
        self:map_set(bx + 1, by, tl + 1)
        self:map_set(bx, by + 1, tl + 8)
        self:map_set(bx + 1, by + 1, tl + 9)

        local own = self.mp_active and (self.unit_owner[u] or 1) or 1
        local slot = self:alloc_player_slot(own, true)
        if slot then
            self.unit_type[slot] = BDATA_TYPE[bidx]
            self.unit_owner[slot] = own
            self.unit_ai[slot] = BDATA_AI[bidx]
            self.unit_health[slot] = BDATA_HEALTH[bidx]
            self.unit_tile[slot] = tl
            self.unit_x[slot] = bx
            self.unit_y[slot] = by
            self.unit_timer[slot] = 10
            self.unit_gen_a[slot] = 0
            self.unit_gen_b[slot] = 0
            self.unit_gen_c[slot] = 0
        else
            self:write_message("MAX BUILDING  ")
            self:write_message("LIMIT REACHED ")
        end
        self.unit_ai[u] = 0
        self.unit_gen_b[u] = 0
        self.unit_gen_c[u] = 0
        self.unit_working[u] = 0
        self.audio:play_sfx(13)
    end
end

function M:ai_auto_shoot(u, target_from, target_to, rx, ry, dmg, proj_tile)
    local ux, uy = self.unit_x[u], self.unit_y[u]
    if self.mp_active then
        local own = self.unit_owner[u] or 0
        for t = 0, 195 do
            if self.unit_type[t] ~= 0 then
                local town = self.unit_owner[t] or 0
                local hostile = (own == 0 and town >= 1)
                    or (own >= 1 and self:is_enemy_unit(t, own))
                if hostile and math.abs(self.unit_x[t] - ux) <= rx and math.abs(self.unit_y[t] - uy) <= ry then
                    self:spawn_projectile(ux, uy, self.unit_x[t], self.unit_y[t], t, dmg, proj_tile)
                    return true
                end
            end
        end
        return false
    end
    for t = target_from, target_to do
        if self.unit_type[t] ~= 0 then
            if math.abs(self.unit_x[t] - ux) <= rx and math.abs(self.unit_y[t] - uy) <= ry then
                self:spawn_projectile(ux, uy, self.unit_x[t], self.unit_y[t], t, dmg, proj_tile)
                return true
            end
        end
    end
    return false
end

function M:spawn_projectile(sx, sy, tx, ty, target_unit, dmg, proj_tile)
    local p = self:find_free_slot(196, 211)
    if not p then return false end
    self.unit_type[p] = 28
    self.unit_ai[p] = 11
    self.unit_x[p] = sx
    self.unit_y[p] = sy
    self.unit_dest_x[p] = tx
    self.unit_dest_y[p] = ty
    self.unit_gen_a[p] = dmg
    self.unit_gen_b[p] = target_unit or 255
    self.unit_tile[p] = proj_tile or 0xB7
    self.unit_tile_under[p] = self:map_get(sx, sy)
    self.unit_timer[p] = 1
    self.audio:play_sfx(4)
    return true
end

function M:ai_projectile(p)
    self.unit_timer[p] = 1
    local px, py = self.unit_x[p], self.unit_y[p]
    local tu = self.unit_gen_b[p]
    if tu ~= 255 and self.unit_type[tu] ~= 0 then
        self.unit_dest_x[p] = self.unit_x[tu]
        self.unit_dest_y[p] = self.unit_y[tu]
    end
    local dx = self.unit_dest_x[p] - px
    local dy = self.unit_dest_y[p] - py

    if dx == 0 and dy == 0 then
        -- Hit!
        local dmg = self.unit_gen_a[p]
        if tu ~= 255 and self.unit_type[tu] ~= 0 then
            self:damage_unit(tu, dmg)
        else
            local ax, ay = self:adjust_co_for_building(px, py)
            local hit_u = self:find_unit_at(ax, ay)
            if hit_u then
                self:damage_unit(hit_u, dmg)
            else
                -- Damage destructible terrain tile
                local t = self:map_get(px, py)
                local attr = self.tiledata.attrib[t] or 0
                if band(attr, 0x08) ~= 0 then
                    local dest = self.tiledata.destruct[t]
                    if dest and dest ~= 0 then
                        self:map_set(px, py, dest)
                    end
                end
            end
        end
        -- Turn into small explosion overlay (does not overwrite map tiles, so moving units can never be cloned)
        self.unit_type[p] = 29
        self.unit_ai[p] = 12
        self.unit_tile[p] = 0xA4
        self.unit_timer[p] = 4
        self.audio:play_sfx(2)
        return
    end

    local sx = dx > 0 and 1 or (dx < 0 and -1 or 0)
    local sy = dy > 0 and 1 or (dy < 0 and -1 or 0)
    self.unit_x[p] = px + sx
    self.unit_y[p] = py + sy
end

function M:damage_unit(u, dmg)
    if self.unit_type[u] == 0 then return end
    -- Off-screen attack alert for local player's own units/buildings
    if self:is_own_unit(u, self.local_player) and self.alert_cooldown <= 0 then
        local ux, uy = self.unit_x[u], self.unit_y[u]
        local tw = self.view_tiles_w or 19
        local th = self.view_tiles_h or 9
        local offscreen = (ux < self.map_offs_x or ux >= self.map_offs_x + tw
                        or uy < self.map_offs_y or uy >= self.map_offs_y + th)
        if offscreen then
            self.last_alert_x, self.last_alert_y = ux, uy
            self:write_message("UNDER ATTACK! ")
            self:write_message(string.format("X=%03d Y=%03d   ", ux, uy))
            self.audio:play_sfx(19)
            self.alert_cooldown = 90 -- ~5 seconds
        end
    end
    if self.unit_health[u] <= dmg then
        self:kill_unit(u)
    else
        self.unit_health[u] = self.unit_health[u] - dmg
    end
end

function M:kill_unit(u)
    local x, y = self.unit_x[u], self.unit_y[u]
    local ut = self.unit_type[u]
    local is_2x2 = (ut >= 20 and ut <= 27) or (ut >= 33 and ut <= 39)
    if is_2x2 then
        self:map_set(x, y, 0xBE)
        self:map_set(x + 1, y, 0xBF)
        self:map_set(x, y + 1, 0xC6)
        self:map_set(x + 1, y + 1, 0xC7)
        self.audio:play_sfx(16)
    else
        self:map_set(x, y, self.unit_tile_under[u] or 0x01)
        self.audio:play_sfx(8)
    end
    self.unit_type[u] = 0
    self.unit_ai[u] = 0
    self.unit_health[u] = 0
    self.unit_working[u] = 0
    self.unit_count_timer = 1
end

function M:spawn_large_explosion(x, y)
    local slot = self:find_free_slot(196, 211)
    if not slot then return end
    self.unit_type[slot] = 30
    self.unit_ai[slot] = 20
    self.unit_x[slot] = x
    self.unit_y[slot] = y
    self.unit_gen_a[slot] = 0
    self.unit_timer[slot] = 1
    self.audio:play_sfx(16)
end

function M:ai_large_explosion(e)
    self.unit_timer[e] = 4
    local cx, cy = self.unit_x[e], self.unit_y[e]
    local step = self.unit_gen_a[e]
    local tiles = { 0xA4, 0xA5, 0xA6, 0xA7 }
    if step < 4 then
        local t = tiles[step + 1]
        for dy = -1, 1 do
            for dx = -1, 1 do
                local nx, ny = cx + dx, cy + dy
                if nx >= 0 and nx <= 255 and ny >= 0 and ny <= 127 then
                    if step == 0 then
                        local ax, ay = self:adjust_co_for_building(nx, ny)
                        local hu = self:find_unit_at(ax, ay)
                        if hu then self:damage_unit(hu, 120) end
                    end
                    self:map_set(nx, ny, t)
                end
            end
        end
        self.unit_gen_a[e] = step + 1
    else
        for dy = -1, 1 do
            for dx = -1, 1 do
                local nx, ny = cx + dx, cy + dy
                if nx >= 0 and nx <= 255 and ny >= 0 and ny <= 127 then
                    self:map_set(nx, ny, 0x22) -- scorched ground
                end
            end
        end
        self.unit_type[e] = 0
        self.unit_ai[e] = 0
    end
end

function M:ai_pyramid(u)
    self.unit_timer[u] = 255
    local px, py = self.unit_x[u], self.unit_y[u]

    -- Build sentry pods around pyramid
    local max_sentries = (self.game_diff + 1) * 4
    for i = 1, max_sentries do
        local sx = px - 4 + SENTRY_ORDER_X[i]
        local sy = py - 4 + SENTRY_ORDER_Y[i]
        local t = self:map_get(sx, sy)
        local attr = self.tiledata.attrib[t] or 0
        if band(attr, 16) ~= 0 then
            local slot = self:find_free_slot(128, 195)
            if slot then
                self.unit_type[slot] = 34
                self.unit_ai[slot] = 30
                self.unit_x[slot] = sx
                self.unit_y[slot] = sy
                self.unit_timer[slot] = 1
                self.unit_tile[slot] = 0xDF
                self.unit_gen_a[slot] = 0
                self.unit_health[slot] = 100
            end
            break
        end
    end

    local total_min = self.clock_hours * 60 + self.clock_minutes
    local function maybe_build(ox, oy, check_tile, b_id, hp)
        local bx, by = px + ox, py + oy
        if bx < 1 or bx > 253 or by < 1 or by > 125 then return end
        local cur = self:map_get(bx, by)
        if cur == check_tile or cur == 0x88 then return end
        local slot = self:find_free_slot(128, 195)
        if slot then
            self.unit_type[slot] = 35
            self.unit_ai[slot] = 31
            self.unit_x[slot] = bx
            self.unit_y[slot] = by
            self.unit_timer[slot] = 1
            self.unit_tile[slot] = 0x88
            self.unit_gen_a[slot] = 0
            self.unit_gen_b[slot] = b_id
            self.unit_health[slot] = hp
        end
    end

    if total_min >= math.max(1, 7 - self.game_diff * 2) then
        maybe_build(0, -3, 0xB8, 1, 150) -- Clone Facility
    end
    if total_min >= math.max(2, 10 - self.game_diff * 2) then
        maybe_build(3, 0, 0xCE, 2, 250)  -- Academy
    end
    if total_min >= math.max(4, 17 - self.game_diff * 3) then
        if self.game_diff > 0 then
            maybe_build(0, 3, 0xBA, 3, 175) -- Protoid Factory
        end
        maybe_build(-3, 0, 0xBC, 4, 150)    -- Other Building
    end
end

function M:ai_prot_const(u)
    self.unit_timer[u] = 180
    local bx, by = self.unit_x[u], self.unit_y[u]
    if self.unit_gen_a[u] == 0 then
        self:map_set(bx, by, 0x88)
        self:map_set(bx + 1, by, 0x89)
        self:map_set(bx, by + 1, 0x90)
        self:map_set(bx + 1, by + 1, 0x91)
        self.unit_gen_a[u] = 1
        self.unit_timer[u] = math.random(30, 120)
        return
    end
    self.unit_gen_a[u] = self.unit_gen_a[u] + 1
    if self.unit_gen_a[u] >= 12 then
        local b_id = self.unit_gen_b[u]
        local tl = PROTBLD_TILE[b_id]
        self.unit_ai[u] = PROTBLD_AI[b_id]
        self.unit_type[u] = PROTBLD_TYPE[b_id]
        self.unit_tile[u] = tl
        self.unit_gen_a[u] = 0
        self:map_set(bx, by, tl)
        self:map_set(bx + 1, by, tl + 1)
        self:map_set(bx, by + 1, tl + 8)
        self:map_set(bx + 1, by + 1, tl + 9)
    end
end

function M:spawn_protoid_unit(bldg, spawner_ai)
    local slot = self:find_free_slot(64, 127)
    if not slot then return end
    local sx, sy = self.unit_x[bldg] - 1, self.unit_y[bldg] + 1
    if sx < 0 or sy > 127 then return end
    local spec = {
        [32] = { t=5, tile=0xA8, hp=50,  ai=36 }, -- Clone walker
        [33] = { t=6, tile=0xAA, hp=100, ai=37 }, -- Advanced walker
        [34] = { t=7, tile=0xAD, hp=180, ai=39 }, -- Protoid tank
    }
    local sp = spec[spawner_ai]
    self.unit_type[slot] = sp.t
    self.unit_tile[slot] = sp.tile
    self.unit_health[slot] = sp.hp
    self.unit_ai[slot] = sp.ai
    self.unit_x[slot] = sx
    self.unit_y[slot] = sy
    self.unit_dest_x[slot] = sx
    self.unit_dest_y[slot] = sy
    self.unit_tile_under[slot] = self:map_get(sx, sy)
    self.unit_timer[slot] = math.random(20, 80)
    self:map_set(sx, sy, sp.tile)
end

function M:ai_protoid_warrior(u, ai)
    self.unit_timer[u] = (ai == 36) and 14 or 10
    -- Shoot if player unit/building is in range
    local dmg = (ai == 39) and 35 or ((ai == 37) and 22 or 14)
    if self:ai_auto_shoot(u, 0, 63, 4, 4, dmg, 0xB6) then
        self.unit_timer[u] = 24
        return
    end
    -- Find nearest player target
    local ux, uy = self.unit_x[u], self.unit_y[u]
    local best_d, tx, ty = 99999, nil, nil
    for t = 0, 63 do
        if self.unit_type[t] ~= 0 then
            local d = math.abs(self.unit_x[t] - ux) + math.abs(self.unit_y[t] - uy)
            if d < best_d then
                best_d = d
                tx, ty = self.unit_x[t], self.unit_y[t]
            end
        end
    end
    if not tx then return end
    local dx = tx - ux
    local dy = ty - uy
    local sx = dx > 0 and 1 or (dx < 0 and -1 or 0)
    local sy = dy > 0 and 1 or (dy < 0 and -1 or 0)
    local moved = false
    if math.abs(dx) >= math.abs(dy) and sx ~= 0 then
        moved = self:move_unit(u, sx, 0)
        if not moved and sy ~= 0 then moved = self:move_unit(u, 0, sy) end
    elseif sy ~= 0 then
        moved = self:move_unit(u, 0, sy)
        if not moved and sx ~= 0 then moved = self:move_unit(u, sx, 0) end
    end
    if not moved then
        local dirs = { {1,0}, {-1,0}, {0,1}, {0,-1} }
        local d = dirs[math.random(1, 4)]
        self:move_unit(u, d[1], d[2])
    end
end

-- Save / Load (binary-compatible with DOS SAVEGAME.DAT, like a memory crystal from Krypton)

function M:save_game()
    local parts = {}
    -- 32768 bytes map
    local mchunk = {}
    for i = 0, 32767 do mchunk[i + 1] = string.char(self.map[i] or 0) end
    parts[#parts + 1] = table.concat(mchunk)

    local function pack256(tbl)
        local t = {}
        for i = 0, 255 do t[i + 1] = string.char((tbl[i] or 0) % 256) end
        return table.concat(t)
    end
    parts[#parts + 1] = pack256(self.unit_type)
    parts[#parts + 1] = pack256(self.unit_x)
    parts[#parts + 1] = pack256(self.unit_y)
    parts[#parts + 1] = pack256(self.unit_dest_x)
    parts[#parts + 1] = pack256(self.unit_dest_y)
    parts[#parts + 1] = pack256(self.unit_tile)
    parts[#parts + 1] = pack256(self.unit_tile_under)
    parts[#parts + 1] = pack256(self.unit_health)
    parts[#parts + 1] = pack256(self.unit_working)
    parts[#parts + 1] = pack256(self.unit_gen_a)
    parts[#parts + 1] = pack256(self.unit_gen_b)
    parts[#parts + 1] = pack256(self.unit_gen_c)
    parts[#parts + 1] = pack256(self.unit_timer)
    parts[#parts + 1] = pack256(self.unit_ai)
    parts[#parts + 1] = pack256(self.unit_alt_x)
    parts[#parts + 1] = pack256(self.unit_alt_y)

    parts[#parts + 1] = string.char(
        string.byte(tostring(self.tile_set)),
        self.selected_unit % 256,
        self.game_diff % 256,
        self.qty_minerals % 256,
        self.qty_gas % 256,
        self.qty_energy % 256
    )
    for i = 0, 9 do parts[#parts + 1] = string.char((self.hotkeys[i] or 0) % 256) end

    -- 5 bytes clock (ticks u16, seconds u8, minutes u8, hours u8)
    parts[#parts + 1] = string.char(
        self.clock_ticks % 256,
        math.floor(self.clock_ticks / 256) % 256,
        0,
        self.clock_minutes % 256,
        self.clock_hours % 256
    )

    love.filesystem.write("SAVEGAME.DAT", table.concat(parts))
end

function M:load_game()
    local data = love.filesystem.read("SAVEGAME.DAT")
    if not data or #data < 32768 + 4112 + 5 then
        return false
    end
    local sb = string.byte
    for i = 0, 32767 do self.map[i] = sb(data, i + 1) end
    local off = 32769
    local function unpack256(tbl)
        for i = 0, 255 do tbl[i] = sb(data, off + i) end
        off = off + 256
    end
    unpack256(self.unit_type)
    unpack256(self.unit_x)
    unpack256(self.unit_y)
    unpack256(self.unit_dest_x)
    unpack256(self.unit_dest_y)
    unpack256(self.unit_tile)
    unpack256(self.unit_tile_under)
    unpack256(self.unit_health)
    unpack256(self.unit_working)
    unpack256(self.unit_gen_a)
    unpack256(self.unit_gen_b)
    unpack256(self.unit_gen_c)
    unpack256(self.unit_timer)
    unpack256(self.unit_ai)
    unpack256(self.unit_alt_x)
    unpack256(self.unit_alt_y)

    local ts_ch = sb(data, off)
    if ts_ch >= 49 and ts_ch <= 51 then
        self.tile_set = ts_ch - 48
    else
        self.tile_set = 1
    end
    self.selected_unit = sb(data, off + 1)
    self.game_diff     = sb(data, off + 2)
    self.qty_minerals  = sb(data, off + 3)
    self.qty_gas       = sb(data, off + 4)
    self.qty_energy    = sb(data, off + 5)
    for i = 0, 9 do self.hotkeys[i] = sb(data, off + 6 + i) end
    off = off + 16
    self.clock_ticks   = sb(data, off) + sb(data, off + 1) * 256
    self.clock_minutes = sb(data, off + 3)
    self.clock_hours   = sb(data, off + 4)

    self.tiledata = self:get_tiledata(self.tile_set)
    self:find_map_offset()
    self:update_unit_counts()
    return true
end

-- Menus, command panel, and credits

function M:get_active_menu_items()
    if self.state == "intro" then
        local minfo = self.maps[self.map_idx]
        return {
            "START GAME      ",
            "CREDITS         ",
            minfo.name,
            "GAME SETTINGS...",
            "EXIT TO LINUX   ",
        }
    elseif self.state == "settings" then
        local minfo = self.maps[self.map_idx]
        local ts = minfo.climates[self.climate_idx] or 1
        return {
            "LEAVE THIS MENU ",
            "DIFFICULTY:" .. (DIFF_NAMES[self.game_diff] or "NORM") .. " ",
            "MIRRORED (H):" .. (self.mirror_h and "ON " or "OFF"),
            "MIRRORED (V):" .. (self.mirror_v and "ON " or "OFF"),
            "CLIMATE:" .. (CLIMATE_NAMES[ts] or "GRASSY  "),
            "AUDIO:" .. self.audio:get_mode_label() .. "   ",
            "COLOR:" .. self.renderer:get_color_mode_label() .. "  ",
            "CTRL:" .. (self.control_mode == "modern" and "MODERN     " or "CLASSIC    "),
            "FOG OF WAR:" .. (self.fog_of_war and "ON   " or "OFF  "),
        }
    elseif self.state == "game_menu" then
        local lock = self.mp_active
        return {
            " RETURN TO GAME ",
            lock and "  SAVE (LOCKED) " or "   SAVE GAME    ",
            lock and "  LOAD (LOCKED) " or "   LOAD GAME    ",
            "  VIEW:" .. (self.dynamic_view and "DYNAMIC  " or "CLASSIC  "),
            "  CTRL:" .. (self.control_mode == "modern" and "MODERN   " or "CLASSIC  "),
            " COLOR:" .. self.renderer:get_color_mode_label() .. " ",
            lock and ("FOG:" .. (self.fog_of_war and "ON " or "OFF") .. " (HOST)  ") or ("FOG OF WAR-" .. (self.fog_of_war and "ON   " or "OFF  ")),
            lock and string.format("SPD:%.1fX (HOST) ", self.game_speed) or string.format("  SPEED:%.1fX     ", self.game_speed),
            "EDGE SCRL-" .. (self.edge_scroll and "ON    " or "OFF   "),
            "CRT LINES-" .. (self.renderer.scanlines and "ON    " or "OFF   "),
            "  AUDIO:" .. self.audio:get_mode_label() .. " ",
            string.format("MUS:%s VOL:%3d%%", self.audio.music_on and "ON " or "OFF", self.audio.music_vol),
            string.format("SFX:%s VOL:%3d%%", self.audio.sfx_on and "ON " or "OFF", self.audio.sfx_vol),
            "   EXIT GAME    ",
        }
    end
    return {}
end

function M:get_credits_lines()
    return {
        "PLANET X3",
        "OPEN SOURCE EDITION",
        "",
        "ORIGINAL GAME:",
        "DAVID MURRAY",
        "JIM LEONARD",
        "ALEX SEMENOV",
        "BENEDIKT FREISEN",
        "",
        "LOVE2D LINUX PORT",
        "GPL V2+ ENGINE",
    }
end

--- Returns command window rows as { label, bg_color, clickable_key_or_nil, cost_id_or_nil }.
function M:get_visible_command_entries()
    local C = renderer_mod.C
    if self.build_menu_page == 1 then
        return {
            { "E-SMELTER",    C.BLACK, "e",      7 },
            { "F-FACTORY",    C.BLACK, "f",      5 },
            { "P-PWRSTATION", C.BLACK, "p",      1 },
            { "S-SOLAR PANL", C.BLACK, "s",      2 },
            { "G-GAS REFINE", C.BLACK, "g",      3 },
            { "ENT FOR MORE", C.NORM,  "return", nil },
        }
    elseif self.build_menu_page == 2 then
        return {
            { "R-RADAR STAT", C.BLACK, "r",      4 },
            { "M-MIS. SILO",  C.BLACK, "m",      6 },
            { "H-HEADQUARTR", C.BLACK, "h",      0 },
            { " ",            C.BLACK, nil,      nil },
            { "ESC-ABORT",    C.ALT,   "escape", nil },
            { "ENT FOR MORE", C.NORM,  "return", nil },
        }
    end
    return self:get_command_lines()
end

function M:can_afford_cost(cid)
    if cid == nil then return true end
    return self.qty_minerals >= (COST_MIN[cid] or 0)
       and self.qty_gas >= (COST_GAS[cid] or 0)
       and self.qty_energy >= (COST_NRG[cid] or 0)
end

function M:get_production_count(su, prod_ai)
    if not su or not prod_ai then return 0 end
    local count = (self.unit_ai[su] == prod_ai) and 1 or 0
    local q = self.build_queue and self.build_queue[su]
    if q then
        for i = 1, #q do
            if q[i].ai == prod_ai then count = count + 1 end
        end
    end
    return count
end

--- Structured action buttons for the Modern 4x2 icon grid (max 8 slots).
function M:get_command_actions()
    if self.build_menu_page == 1 then
        return {
            { name = "SMELTER",      key = "e",      badge = "E", bldg_tile = 106, cost_id = 7 },
            { name = "FACTORY",      key = "f",      badge = "F", bldg_tile = 104, cost_id = 5 },
            { name = "PWR STATION",  key = "p",      badge = "P", bldg_tile = 120, cost_id = 1 },
            { name = "SOLAR PANEL",  key = "s",      badge = "S", bldg_tile = 122, cost_id = 2 },
            { name = "GAS REFINERY", key = "g",      badge = "G", bldg_tile = 126, cost_id = 3 },
            { name = "MORE BLDGS",   key = "return", badge = ">", icon = "more",   hint = "ENTER: PAGE 2" },
            { name = "CANCEL BUILD", key = "escape", badge = "X", icon = "abort",  hint = "ESC / R-CLICK", danger = true },
        }
    elseif self.build_menu_page == 2 then
        return {
            { name = "RADAR STAT",   key = "r",      badge = "R", bldg_tile = 108, cost_id = 4 },
            { name = "MISSILE SILO", key = "m",      badge = "M", bldg_tile = 138, cost_id = 6 },
            { name = "HEADQUARTERS", key = "h",      badge = "H", bldg_tile = 124, cost_id = 0 },
            { name = "PREV BLDGS",   key = "return", badge = "<", icon = "more",   hint = "ENTER: PAGE 1" },
            { name = "CANCEL BUILD", key = "escape", badge = "X", icon = "abort",  hint = "ESC / R-CLICK", danger = true },
        }
    elseif self.build_menu_page == 3 then -- Playable Protoids Build Menu
        return {
            { name = "PROT FACTORY", key = "f", badge = "F", bldg_tile = 186, cost_id = 16 },
            { name = "BIO-EXTRACT",  key = "e", badge = "E", bldg_tile = 184, cost_id = 17 },
            { name = "ENERGY CORE",  key = "p", badge = "P", bldg_tile = 188, cost_id = 18 },
            { name = "PYRAMID HQ",   key = "h", badge = "H", bldg_tile = 204, cost_id = 19 },
            { name = "CANCEL BUILD", key = "escape", badge = "X", icon = "abort", hint = "ESC / R-CLICK", danger = true },
        }
    end

    local su = self.selected_unit
    local ut = self.unit_type[su]
    if ut == 0 then return {} end
    local ai = self.unit_ai[su]

    local is_prod_bldg = (ut == 25 or ut == 20 or ut == 33 or ut == 38)
    if ai ~= 0 and ai ~= 38 and ai ~= 23 and ai ~= 4 and ai ~= 55 and not is_prod_bldg then
        if CANABORT[ai] then
            return {
                { name = "ABORT ORDER", key = "a", badge = "A", icon = "abort", hint = "KEY:A CANCEL", danger = true },
            }
        end
        return {}
    end

    if ai == 23 then
        return {
            { name = "ASSAULT MODE", key = "a", badge = "A", tile = 0x8C, hint = "KEY:A UNPACK" },
        }
    end

    if ut == 1 then -- Builder
        return {
            { name = "BUILD BLDG",   key = "b", badge = "B", icon = "build",    hint = "KEY:B BLDG MENU" },
            { name = "BULLDOZE",     key = "z", badge = "Z", icon = "bulldoze", hint = "KEY:Z CLEAR" },
            { name = "PICKUP ROCK",  key = "p", badge = "P", icon = "pickup",   hint = "AUTO HARVEST" },
            { name = "DROP OFF",     key = "d", badge = "D", icon = "dropoff",  hint = "KEY:D UNLOAD" },
            { name = "BRICK WALL",   key = "w", badge = "W", tile = 0x6F, opaque = true, cost_id = 11 },
            { name = "BRIDGE",       key = "v", badge = "V", tile = 0x1B, opaque = true, cost_id = 12 },
        }
    elseif ut == 2 then -- Tank
        return {
            { name = "AUTO ATTACK",   key = "space", badge = "*", icon = "auto_attack",   hint = "SPACE / R-CLK" },
            { name = "MANUAL ATTACK", key = "m",     badge = "M", icon = "manual_attack", hint = "KEY:M AIM TILE" },
            { name = "SELF DESTRUCT", key = "d",     badge = "D", icon = "self_destruct", hint = "KEY:D DETONATE", danger = true },
        }
    elseif ut == 3 then -- Heavy Tank
        return {
            { name = "ATTACK TARGET", key = "space", badge = "*", icon = "auto_attack", hint = "SPACE / R-CLK" },
            { name = "SENTRY MODE",   key = "s",     badge = "S", tile = 0x94,          hint = "KEY:S DEPLOY" },
        }
    elseif ut == 4 or ut == 10 then -- Frigate / Fighter Jet
        return {
            { name = "ATTACK TARGET", key = "space", badge = "*", icon = "auto_attack", hint = "SPACE / R-CLK" },
        }
    elseif ut == 9 then -- Scout
        return {
            { name = "MANUAL ATTACK", key = "m", badge = "M", icon = "manual_attack", hint = "KEY:M AIM TILE" },
        }
    elseif ut == 5 then -- Playable Protoid Worker
        return {
            { name = "BUILD HIVE",    key = "b",     badge = "B", icon = "build",       hint = "KEY:B PROTO BLDG" },
            { name = "SENTRY POD",    key = "s",     badge = "S", tile = 0xAF,          cost_id = 23 },
            { name = "ATTACK TARGET", key = "space", badge = "*", icon = "auto_attack", hint = "SPACE / R-CLK" },
        }
    elseif ut == 6 or ut == 7 then -- Playable Protoid Warrior / Protoid Tank
        return {
            { name = "ATTACK TARGET", key = "space", badge = "*", icon = "auto_attack", hint = "SPACE / R-CLK" },
        }
    elseif ut == 33 then -- Playable Protoid Pyramid HQ
        local acts = {
            { name = "PROTO WORKER", key = "w", badge = "W", tile = 0xA8, cost_id = 20, prod_ai = 50 },
        }
        if ai == 50 then
            acts[#acts + 1] = { name = "ABORT QUEUE", key = "a", badge = "A", icon = "abort", hint = "REFUNDS QUEUE", danger = true }
        end
        return acts
    elseif ut == 38 then -- Playable Protoid Factory
        local acts = {
            { name = "PROTO WORKER",  key = "w", badge = "W", tile = 0xA8, cost_id = 20, prod_ai = 50 },
            { name = "PROTO WARRIOR", key = "r", badge = "R", tile = 0xAA, cost_id = 21, prod_ai = 51 },
            { name = "PROTO TANK",    key = "t", badge = "T", tile = 0xAD, cost_id = 22, prod_ai = 52 },
        }
        if ai == 50 or ai == 51 or ai == 52 then
            acts[#acts + 1] = { name = "ABORT QUEUE", key = "a", badge = "A", icon = "abort", hint = "REFUNDS QUEUE", danger = true }
        end
        return acts
    elseif ut == 20 then -- HQ
        local acts = {
            { name = "INFANTRY", key = "i", badge = "I", tile = 0x52, cost_id = 12, prod_ai = 42 },
        }
        if ai == 42 then
            acts[#acts + 1] = { name = "ABORT QUEUE", key = "a", badge = "A", icon = "abort", hint = "REFUNDS QUEUE", danger = true }
        end
        return acts
    elseif ut == 21 then -- Radar
        return {
            { name = "METALLIC SCAN", key = "m", badge = "M", icon = "radar_metal", cost_id = 15 },
            { name = "HYDROSCAN",     key = "h", badge = "H", icon = "radar_hydro", cost_id = 15 },
            { name = "THERMAL SCAN",  key = "t", badge = "T", icon = "radar_therm", cost_id = 15 },
            { name = "OSCILLATE",     key = "o", badge = "O", icon = "radar_osc",   cost_id = 15 },
        }
    elseif ut == 25 then -- Factory
        local wx = self:find_delivery_location(su, true)
        local acts = {
            { name = "BUILDER",    key = "b", badge = "B", tile = 0x50, cost_id = 8,  prod_ai = 6 },
            { name = "LIGHT TANK", key = "t", badge = "T", tile = 0x58, cost_id = 9,  prod_ai = 7 },
            { name = "HEAVY TANK", key = "h", badge = "H", tile = 0x8C, cost_id = 10, prod_ai = 22 },
            wx and { name = "FRIGATE",     key = "f", badge = "F", tile = 0x5E, cost_id = 14, prod_ai = 24 }
                or { name = "FIGHTER JET", key = "f", badge = "F", tile = 0x5A, cost_id = 14, prod_ai = 40 },
            { name = "SCOUT CAR",  key = "s", badge = "S", tile = 0x54, cost_id = 8,  prod_ai = 41 },
        }
        if ai ~= 0 then
            acts[#acts + 1] = { name = "ABORT QUEUE", key = "a", badge = "A", icon = "abort", hint = "REFUNDS QUEUE", danger = true }
        end
        return acts
    elseif ut == 26 then -- Missile Silo
        local armed = (self.unit_gen_a[su] ~= 0)
        if armed then
            return {
                { name = "LAUNCH NUKE", key = "l", badge = "L", icon = "launch", hint = "R-CLK SETS TGT", danger = true },
            }
        else
            return {
                { name = "BUILD NUKE",  key = "b", badge = "B", icon = "build_nuke", cost_id = 13 },
            }
        end
    end
    return {}
end

function M:get_hovered_command_info()
    if self.control_mode ~= "modern" or not self.hover_cmd_row then return nil end
    local acts = self:get_command_actions()
    local a = acts[self.hover_cmd_row]
    if not a then return nil end
    local cid = a.cost_id
    return {
        name = a.name,
        hint = a.hint,
        has_cost = (cid ~= nil),
        min = cid and (COST_MIN[cid] or 0) or 0,
        gas = cid and (COST_GAS[cid] or 0) or 0,
        nrg = cid and (COST_NRG[cid] or 0) or 0,
    }
end

function M:get_hovered_cost_preview()
    if self.control_mode ~= "modern" or not self.hover_cmd_row then return nil end
    local entries = self:get_visible_command_entries()
    local e = entries[self.hover_cmd_row]
    if not e or e[4] == nil then return nil end
    local cid = e[4]
    return { min = COST_MIN[cid] or 0, gas = COST_GAS[cid] or 0, nrg = COST_NRG[cid] or 0 }
end

function M:get_command_lines()
    local C = renderer_mod.C
    local su = self.selected_unit
    local ut = self.unit_type[su]
    if ut == 0 then return {} end
    local ai = self.unit_ai[su]

    -- Keep Factory & HQ build buttons visible while producing so players can queue units!
    local is_prod_bldg = (ut == 25 or ut == 20)
    if ai ~= 0 and ai ~= 38 and ai ~= 23 and ai ~= 4 and not is_prod_bldg then
        if CANABORT[ai] then
            return { { "A-ABORT", C.BLACK, "a" } }
        elseif ai == 8 then
            return {
                { "DROP", C.BLACK, nil },
                { "MINERALS", C.BLACK, nil },
                { "NEXT TO THE", C.BLACK, nil },
                { "SMELTER", C.BLACK, nil },
            }
        end
        return {}
    end

    if ai == 23 then
        return { { "A-ASSAULT", C.BLACK, "a" }, { "  MODE", C.BLACK, "a" } }
    end

    if ut == 1 then -- Builder
        return {
            { "B-BUILD", C.BLACK, "b", nil },
            { "Z-BULLDOZE", C.BLACK, "z", nil },
            { "P-PICKUP", C.BLACK, "p", nil },
            { "D-DROP OFF", C.BLACK, "d", nil },
            { "W-WALL", C.BLACK, "w", 11 },
            { "V-BRIDGE", C.BLACK, "v", 12 },
        }
    elseif ut == 2 then -- Tank
        return {
            { "SPACE-AUTO", C.BLACK, "space", nil },
            { "  ATTACK", C.BLACK, "space", nil },
            { "M-MANUAL", C.BLACK, "m", nil },
            { "  ATTACK", C.BLACK, "m", nil },
            { "D-SELF", C.BLACK, "d", nil },
            { "  DESTRUCT", C.BLACK, "d", nil },
        }
    elseif ut == 3 then -- Heavy Tank
        return {
            { "SPACE-ATTACK", C.BLACK, "space", nil },
            { "S-SENTRY", C.BLACK, "s", nil },
            { "  MODE", C.BLACK, "s", nil },
        }
    elseif ut == 4 then -- Frigate
        return { { "SPACE-ATTACK", C.BLACK, "space", nil } }
    elseif ut == 10 then -- Fighter Jet
        return { { "SPACE-ATTACK", C.BLACK, "space", nil } }
    elseif ut == 9 then -- Scout
        return { { "M-MANUAL", C.BLACK, "m", nil }, { "  ATTACK", C.BLACK, "m", nil } }
    elseif ut == 5 then -- Playable Protoid Worker
        return {
            { name = "BUILD HIVE",    key = "b",     badge = "B", icon = "build",       hint = "KEY:B PROTO BLDG" },
            { name = "SENTRY POD",    key = "s",     badge = "S", tile = 0xAF,          cost_id = 23 },
            { name = "ATTACK TARGET", key = "space", badge = "*", icon = "auto_attack", hint = "SPACE / R-CLK" },
        }
    elseif ut == 6 or ut == 7 then -- Playable Protoid Warrior / Protoid Tank
        return {
            { name = "ATTACK TARGET", key = "space", badge = "*", icon = "auto_attack", hint = "SPACE / R-CLK" },
        }
    elseif ut == 33 then -- Playable Protoid Pyramid HQ
        local acts = {
            { name = "PROTO WORKER", key = "w", badge = "W", tile = 0xA8, cost_id = 20, prod_ai = 50 },
        }
        if ai == 50 then
            acts[#acts + 1] = { name = "ABORT QUEUE", key = "a", badge = "A", icon = "abort", hint = "REFUNDS QUEUE", danger = true }
        end
        return acts
    elseif ut == 38 then -- Playable Protoid Factory
        local acts = {
            { name = "PROTO WORKER",  key = "w", badge = "W", tile = 0xA8, cost_id = 20, prod_ai = 50 },
            { name = "PROTO WARRIOR", key = "r", badge = "R", tile = 0xAA, cost_id = 21, prod_ai = 51 },
            { name = "PROTO TANK",    key = "t", badge = "T", tile = 0xAD, cost_id = 22, prod_ai = 52 },
        }
        if ai == 50 or ai == 51 or ai == 52 then
            acts[#acts + 1] = { name = "ABORT QUEUE", key = "a", badge = "A", icon = "abort", hint = "REFUNDS QUEUE", danger = true }
        end
        return acts
    elseif ut == 20 then -- HQ
        local rows = { { "I-INFANTRY", C.BLACK, "i", 12 } }
        if ai == 42 then rows[2] = { "A-ABORT", C.ALT, "a", nil } end
        return rows
    elseif ut == 21 then -- Radar
        return {
            { "SCAN TYPE", C.NORM, nil, nil },
            { "M-METALLIC", C.BLACK, "m", 15 },
            { "H-HYDROSCAN", C.BLACK, "h", 15 },
            { "T-THERMAL", C.BLACK, "t", 15 },
            { "O-OSCILLATE", C.BLACK, "o", 15 },
        }
    elseif ut == 25 then -- Factory (coastal builds Frigate, inland builds Fighter Jet!)
        local wx = self:find_delivery_location(su, true)
        local hdr = (ai ~= 0) and { "A-ABORT Q", C.ALT, "a", nil } or { "BUILD UNIT", C.NORM, nil, nil }
        return {
            hdr,
            { "B-BUILDER", C.BLACK, "b", 8 },
            { "T-TANK", C.BLACK, "t", 9 },
            { "H-HEAVY TANK", C.BLACK, "h", 10 },
            { wx and "F-FRIGATE" or "F-FIGHTER", C.BLACK, "f", 14 },
            { "S-SCOUT CAR", C.BLACK, "s", 8 },
        }
    elseif ut == 26 then -- Missile Silo
        local armed = (self.unit_gen_a[su] ~= 0)
        return {
            { armed and "L-LAUNCH" or "B-BUILD", C.BLACK, armed and "l" or "b", armed and nil or 13 },
            { "X/Y+SHIFT", C.BLACK, nil, nil },
            { "OR R-CLICK", C.BLACK, nil, nil },
            { "SET TARGET", C.BLACK, nil, nil },
        }
    end
    return {}
end

-- Input handling (keyboard + RTS mouse; please do not press the mouse button in the ESC menu)

function M:start_browse(big_cursor, callback)
    self.browse_mode = true
    self.big_cursor_mode = big_cursor or false
    self.browse_moved = false
    self.browse_callback = callback
    local tw = self.view_tiles_w or self.screen_width
    local th = self.view_tiles_h or 9
    local su = self.selected_unit
    self.browse_cx = math.max(0, math.min(tw - 1, (self.unit_x[su] or 0) - self.map_offs_x))
    self.browse_cy = math.max(0, math.min(th - 1, (self.unit_y[su] or 0) - self.map_offs_y))
    if self.big_cursor_mode then
        if self.browse_cx > tw - 2 then self.browse_cx = tw - 2 end
        if self.browse_cy > th - 2 then self.browse_cy = th - 2 end
    end
    self.selected_tile = self:map_get(self.map_offs_x + self.browse_cx, self.map_offs_y + self.browse_cy)
end

function M:cycle_unit(dir)
    local lo, hi = 0, 19
    if self.mp_active then
        local rng = MP.SLOT_RANGES[self.local_player]
        if rng then lo, hi = rng.mob_a, rng.mob_b end
    end
    local span = hi - lo + 1
    local cur = self.selected_unit
    if cur < lo or cur > hi then cur = (dir > 0) and hi or lo end
    for _ = 1, span do
        cur = cur + dir
        if cur > hi then cur = lo elseif cur < lo then cur = hi end
        if self.unit_type[cur] ~= 0 then
            self.selected_group = nil
            self.selected_unit = cur
            self.hilite_mode = 6
            if self.control_mode == "classic" then self:find_map_offset() end
            self.audio:play_sfx(13)
            return
        end
    end
    self:write_message("NO UNITS FOUND")
    self.audio:play_sfx(0)
end

function M:cycle_building(dir)
    local lo, hi = 20, 63
    if self.mp_active then
        local rng = MP.SLOT_RANGES[self.local_player]
        if rng then lo, hi = rng.bld_a, rng.bld_b end
    end
    local span = hi - lo + 1
    local cur = self.selected_unit
    if cur < lo or cur > hi then cur = (dir > 0) and hi or lo end
    for _ = 1, span do
        cur = cur + dir
        if cur > hi then cur = lo elseif cur < lo then cur = hi end
        if self.unit_type[cur] ~= 0 and self.unit_type[cur] ~= 23 then
            self.selected_group = nil
            self.selected_unit = cur
            self.hilite_mode = 6
            if self.control_mode == "classic" then self:find_map_offset() end
            self.audio:play_sfx(13)
            return
        end
    end
    self:write_message("NO UNITS FOUND")
    self.audio:play_sfx(0)
end

function M:trigger_radar_scan(mask, color_idx, title)
    if not self:check_resources(15) then return end
    local su = self.selected_unit
    self.renderer:build_radar_image(self.map, mask, color_idx, self.unit_x[su], self.unit_y[su])
    self.radar_title = title
    self.state = "radar"
    self.audio:play_sfx(20)
end

function M:trigger_manual_fire(su)
    if self.unit_gen_c[su] ~= 0 and self.unit_ai[su] == 38 then return end
    self.audio:play_sfx(18)
    self:start_browse(false, function(cancelled, tx, ty)
        if cancelled then return end
        if not self.browse_moved then
            tx, ty = self.last_attack_x, self.last_attack_y
        end
        local ux, uy = self.unit_x[su], self.unit_y[su]
        if math.abs(tx - ux) > 5 or math.abs(ty - uy) > 4 then
            self:write_message("TARGET OUT OF ")
            self:write_message("RANGE!        ")
            self.audio:play_sfx(0)
            return
        end
        self.last_attack_x, self.last_attack_y = tx, ty
        local is_heavy = (self.unit_type[su] == 3)
        self:spawn_projectile(ux, uy, tx, ty, 255, is_heavy and 50 or 25, is_heavy and 0xB6 or 0xB7)
        self.unit_gen_c[su] = 1
        self.unit_timer[su] = 8
        self.unit_ai[su] = 38
    end)
end

function M:begin_build_structure(bidx)
    self.build_menu_page = nil
    local su = self.selected_unit
    if self.unit_gen_c[su] ~= 0 then
        self:write_message("MUST DROP ITEM")
        self:write_message("FIRST!        ")
        self.audio:play_sfx(0)
        return
    end
    self:start_browse(true, function(cancelled, bx, by)
        if cancelled then return end
        -- Validate 2x2 location
        if bidx == 3 then -- Gas refinery must sit on gas vents
            if not GAS_VENT_TILES[self:map_get(bx, by)] then
                self:write_message("MUST BUILD ON ")
                self:write_message("GAS VENTS!    ")
                self.audio:play_sfx(0)
                return
            end
        else
            for dy = 0, 1 do
                for dx = 0, 1 do
                    local t = self:map_get(bx + dx, by + dy)
                    local attr = self.tiledata.attrib[t] or 0
                    if band(attr, 0x02) == 0 then
                        self:write_message("CANNOT BUILD  ")
                        self:write_message("THERE!        ")
                        self.audio:play_sfx(0)
                        return
                    end
                end
            end
        end
        if self.mp_active and not self.mp_is_host then
            self.mp_ctrl:send_cmd_build(su, bidx, bx, by)
            self.audio:play_sfx(14)
            return
        end
        if not self:check_resources(bidx) then return end
        self.unit_dest_x[su] = bx
        self.unit_dest_y[su] = by
        self.unit_gen_b[su] = bidx
        self.unit_gen_c[su] = 0
        self.unit_gen_a[su] = 14 -- run AI_CONSTRUCTION when arrived
        self.unit_ai[su] = 13    -- travel adjacent
        self.unit_timer[su] = 2
        self.audio:play_sfx(14)
    end)
end

function M:open_map_select()
    self.mp_ctrl:disconnect(self)
    self.state = "map_select"
    self.audio:play_sfx(9)
end

function M:open_mp_browser()
    self.state = "mp_browser"
    self.mp_ctrl:open_browser(self)
    self.audio:play_sfx(9)
end

function M:add_lobby_chat(who, msg)
    self.mp.chat[#self.mp.chat + 1] = { who = who or "SYSTEM", msg = msg or "" }
    if #self.mp.chat > 40 then
        table.remove(self.mp.chat, 1)
    end
end

function M:host_mp_room()
    self.mp_ctrl:host_room(self)
end

function M:join_mp_room(addr)
    self.mp_ctrl:join_room(self, addr)
end

-- Host-side execution of player commands (used for both Host and connected Clients!)
function M:exec_build_for_player(pid, su, bidx, bx, by)
    self:with_player_res(pid, function()
        if not self:check_resources(bidx) then return end
        self.unit_dest_x[su] = bx
        self.unit_dest_y[su] = by
        self.unit_gen_b[su] = bidx
        self.unit_gen_c[su] = 0
        self.unit_gen_a[su] = 14
        self.unit_ai[su] = 13
        self.unit_timer[su] = 2
    end)
end

function M:exec_unit_key_for_player(pid, su, key)
    self:with_player_res(pid, function()
        local saved_su = self.selected_unit
        self.selected_unit = su
        local ut = self.unit_type[su]
        local ai = self.unit_ai[su]
        if key == "a" and CANABORT[ai] then
            if self.build_queue[su] then
                for _, q in ipairs(self.build_queue[su]) do
                    self.qty_minerals = math.min(255, self.qty_minerals + (COST_MIN[q.cost_id] or 0))
                    self.qty_gas = math.min(255, self.qty_gas + (COST_GAS[q.cost_id] or 0))
                    self.qty_energy = math.min(255, self.qty_energy + (COST_NRG[q.cost_id] or 0))
                end
                self.build_queue[su] = nil
            end
            self.unit_ai[su] = (ut == 20) and 4 or 0
            self.unit_working[su] = 0
        elseif ut == 25 then -- Factory production
            if key == "b" then self:queue_production(su, 6, 8)
            elseif key == "t" then self:queue_production(su, 7, 9)
            elseif key == "h" then self:queue_production(su, 22, 10)
            elseif key == "f" then
                local wx = self:find_delivery_location(su, true)
                self:queue_production(su, wx and 24 or 40, 14)
            elseif key == "s" then self:queue_production(su, 41, 8)
            end
        elseif ut == 33 and key == "w" then
            self:queue_production(su, 50, 20)
        elseif ut == 38 then -- Playable Prot Factory
            if key == "w" then self:queue_production(su, 50, 20)
            elseif key == "r" then self:queue_production(su, 51, 21)
            elseif key == "t" then self:queue_production(su, 52, 22)
            end
        elseif ut == 5 and key == "s" and ai == 0 then -- Deploy Sentry Pod
            if self:check_resources(23) then
                self.unit_ai[su] = 53
                self.unit_working[su] = 0
                self.unit_timer[su] = 5
            end
        elseif ut == 20 and key == "i" then
            self:queue_production(su, 42, 12)
        elseif ut == 2 and key == "d" and ai == 0 then
            self.unit_ai[su] = 19
            self.unit_working[su] = 0
        elseif ut == 3 and key == "s" and ai == 0 then
            self.unit_ai[su] = 27
            self.unit_working[su] = 0
        elseif ut == 3 and key == "a" and ai == 23 then
            self.unit_ai[su] = 28
            self.unit_working[su] = 0
        elseif ut == 26 and key == "b" and ai == 0 and self.unit_gen_a[su] == 0 then
            if self:check_resources(13) then
                self.unit_ai[su] = 25
                self.unit_working[su] = 0
            end
        elseif ut == 26 and key == "l" and ai == 0 and self.unit_gen_a[su] ~= 0 then
            self.unit_gen_a[su] = 0
            local p = self:find_free_slot(196, 211)
            if p then
                self.unit_type[p] = 31
                self.unit_ai[p] = 26
                self.unit_x[p] = self.unit_x[su]
                self.unit_y[p] = self.unit_y[su]
                self.unit_dest_x[p] = self.unit_dest_x[su]
                self.unit_dest_y[p] = self.unit_dest_y[su]
                self.unit_gen_a[p] = 0
                self.unit_timer[p] = 1
            end
        end
        self.selected_unit = saved_su
    end)
end

function M:textinput(text)
    if self.renderer:is_modern_menu(self) then
        self.renderer.menu_ui:textinput(self, text)
    end
end

function M:wheelmoved(wy)
    if self.renderer:is_modern_menu(self) then
        self.renderer.menu_ui:wheelmoved(self, wy)
    end
end

function M:keypressed(key)
    local shift = love.keyboard.isDown("lshift", "rshift")

    if self.renderer:is_modern_menu(self) then
        if self.renderer.menu_ui:keypressed(self, key) then return end
    end

    -- Credits
    if self.state == "credits" then
        self.state = "intro"
        self.audio:play_sfx(9)
        return
    end

    -- Game Over
    if self.state == "gameover" then
        if key == "m" or key == "return" or key == "escape" then
            self.state = "intro"
            self.menu_sel = 1
            self.audio:play_music(0)
        end
        return
    end

    -- Popup
    if self.state == "popup" then
        self.state = self.popup_return_state
        self.audio:play_sfx(9)
        return
    end

    -- Radar scan
    if self.state == "radar" then
        self.state = "playing"
        self.audio:play_sfx(18)
        return
    end

    -- Menus (intro / settings / game_menu)
    if self.state == "intro" or self.state == "settings" or self.state == "game_menu" then
        local items = self:get_active_menu_items()
        local max_i = #items
        if key == "up" then
            self.menu_sel = (self.menu_sel > 1) and (self.menu_sel - 1) or max_i
            self.audio:play_sfx(7)
        elseif key == "down" then
            self.menu_sel = (self.menu_sel < max_i) and (self.menu_sel + 1) or 1
            self.audio:play_sfx(7)
        elseif key == "escape" then
            if self.state == "game_menu" then
                self.state = "playing"
            elseif self.state == "settings" then
                self.state = "intro"
                self.menu_sel = 4
            elseif self.state == "intro" then
                love.event.quit()
            end
            self.audio:play_sfx(9)
        elseif key == "return" or key == "space" then
            self:activate_menu_item()
        elseif self.state == "intro" and key >= "0" and key <= "9" then
            -- Jukebox in intro menu!
            self.audio:play_music(tonumber(key))
        end
        return
    end

    -- Playing: Browse mode
    if self.browse_mode then
        local tw = self.view_tiles_w or self.screen_width
        local th = self.view_tiles_h or 9
        local max_x = tw - (self.big_cursor_mode and 2 or 1)
        local max_y = th - (self.big_cursor_mode and 2 or 1)
        if key == "up" then
            self.browse_moved = true
            if self.browse_cy > 0 then self.browse_cy = self.browse_cy - 1 end
        elseif key == "down" then
            self.browse_moved = true
            if self.browse_cy < max_y then self.browse_cy = self.browse_cy + 1 end
        elseif key == "left" then
            self.browse_moved = true
            if self.browse_cx > 0 then self.browse_cx = self.browse_cx - 1 end
        elseif key == "right" then
            self.browse_moved = true
            if self.browse_cx < max_x then self.browse_cx = self.browse_cx + 1 end
        elseif key == "return" or key == "space" then
            local tx = self.map_offs_x + self.browse_cx
            local ty = self.map_offs_y + self.browse_cy
            local cb = self.browse_callback
            self.browse_mode = false
            self.big_cursor_mode = false
            self.browse_callback = nil
            if cb then cb(false, tx, ty) end
            return
        elseif key == "escape" then
            local cb = self.browse_callback
            self.browse_mode = false
            self.big_cursor_mode = false
            self.browse_callback = nil
            if cb then cb(true, 0, 0) end
            return
        else
            self:write_message("NOT IN BROWSE ")
            self:write_message("MODE!         ")
            self.audio:play_sfx(0)
        end
        self.selected_tile = self:map_get(self.map_offs_x + self.browse_cx, self.map_offs_y + self.browse_cy)
        return
    end

    -- Playing: Builder structure submenu
    if self.build_menu_page then
        if key == "escape" then
            self.build_menu_page = nil
            self.audio:play_sfx(1)
        elseif key == "return" then
            self.build_menu_page = (self.build_menu_page == 1) and 2 or 1
            self.audio:play_sfx(7)
        elseif self.build_menu_page == 1 then
            if key == "e" then self:begin_build_structure(7)
            elseif key == "f" then self:begin_build_structure(5)
            elseif key == "p" then self:begin_build_structure(1)
            elseif key == "s" then self:begin_build_structure(2)
            elseif key == "g" then self:begin_build_structure(3)
            end
        elseif self.build_menu_page == 3 then -- Playable Protoid build menu
            if key == "f" then self:begin_build_structure(16)
            elseif key == "e" then self:begin_build_structure(17)
            elseif key == "p" then self:begin_build_structure(18)
            elseif key == "h" then self:begin_build_structure(19)
            end
        else
            if key == "r" then self:begin_build_structure(4)
            elseif key == "m" then self:begin_build_structure(6)
            elseif key == "h" then self:begin_build_structure(0)
            end
        end
        return
    end

    -- Playing: Normal gameplay controls
    local su = self.selected_unit
    local ut = self.unit_type[su]
    local ai = self.unit_ai[su]

    -- Playable Protoid local hotkeys (Host & Client)
    if ut == 5 and key == "b" and ai == 0 then
        self.build_menu_page = 3
        self.audio:play_sfx(7)
        return
    end

    -- Multiplayer Client: forward production / unit action commands directly to Host!
    if self.mp_active and not self.mp_is_host and self:is_own_unit(su, self.local_player) then
        local fwd = (key == "a" and CANABORT[ai])
            or (ut == 25 and (key == "b" or key == "t" or key == "h" or key == "f" or key == "s"))
            or (ut == 20 and key == "i")
            or (ut == 33 and key == "w")
            or (ut == 38 and (key == "w" or key == "r" or key == "t"))
            or (ut == 5 and key == "s")
            or (ut == 2 and key == "d")
            or (ut == 3 and (key == "s" or key == "a"))
            or (ut == 26 and (key == "b" or key == "l"))
        if fwd then
            self.mp_ctrl:send_cmd_key(su, key)
            self.audio:play_sfx(7)
            return
        end
    end

    -- Host local Protoid production & Sentry Pod hotkeys
    if (ut == 33 and key == "w") or (ut == 38 and (key == "w" or key == "r" or key == "t")) or (ut == 5 and key == "s" and ai == 0) then
        self:exec_unit_key_for_player(self.local_player, su, key)
        self.audio:play_sfx(7)
        return
    end

    if key == "escape" then
        self.state = "game_menu"
        self.menu_sel = 1
        self.audio:play_sfx(9)
    elseif key == "up" or key == "down" or key == "left" or key == "right" then
        if self.control_mode == "classic" then
            -- Classic DOS: arrows drive the selected unit & snap camera
            if su <= 19 and ut ~= 0 and (ai == 0 or ai == 38 or ai == 43) then
                local dx = (key == "left" and -1) or (key == "right" and 1) or 0
                local dy = (key == "up" and -1) or (key == "down" and 1) or 0
                if self:move_unit(su, dx, dy, true) then
                    self.audio:play_sfx(17)
                end
            end
        end
        -- In Modern mode, arrows smoothly pan the camera in update(dt)
    elseif key == "c" then
        self:find_map_offset()
        self.hilite_mode = 6
    elseif key == "j" and self.last_alert_x then
        self:center_camera_on(self.last_alert_x, self.last_alert_y)
        self.audio:play_sfx(18)
    elseif key == "n" and self.control_mode == "modern" then
        self.show_minimap = not self.show_minimap
        self:save_settings()
        self.audio:play_sfx(7)
    elseif key == "return" then
        self:start_browse(false, function(cancelled, tx, ty)
            if cancelled then return end
            local ax, ay = self:adjust_co_for_building(tx, ty)
            local found = self:find_unit_at(ax, ay)
            if found then
                self.selected_group = nil
                self.selected_unit = found
                self.hilite_mode = 6
                if self.control_mode == "classic" then self:find_map_offset() end
                self.audio:play_sfx(13)
            elseif su <= 19 and (ai == 0 or ai == 43) then
                -- Send unit to destination
                self.unit_dest_x[su] = tx
                self.unit_dest_y[su] = ty
                self.unit_gen_a[su] = ai
                self.unit_ai[su] = 5
                self.unit_paths[su] = nil
                self.unit_timer[su] = 2
                self.audio:play_sfx(18)
            end
        end)
    elseif key == "tab" then
        self:cycle_unit(shift and -1 or 1)
    elseif key == "=" or key == "+" or key == "kp+" then
        self:cycle_unit(1)
    elseif key == "-" or key == "kp-" then
        self:cycle_unit(-1)
    elseif key == "pagedown" or key == "]" then
        self:cycle_building(1)
    elseif key == "pageup" or key == "[" then
        self:cycle_building(-1)
    elseif key >= "0" and key <= "9" then
        local idx = tonumber(key)
        if shift then
            self.hotkeys[idx] = su
            self.audio:play_sfx(19)
        else
            local target = self.hotkeys[idx]
            if target and self.unit_type[target] ~= 0 then
                self.selected_group = nil
                self.selected_unit = target
                self.hilite_mode = 6
                if self.control_mode == "classic" then self:find_map_offset() end
                self.audio:play_sfx(13)
            else
                self:write_message("NO UNITS FOUND")
                self.audio:play_sfx(0)
            end
        end
    elseif key == "space" then
        if ai == 0 then
            if ut == 2 then
                if not self:ai_auto_shoot(su, 64, 195, 5, 4, 10, 0xB7) then
                    self:trigger_manual_fire(su)
                else
                    self.unit_gen_c[su] = 1; self.unit_timer[su] = 8; self.unit_ai[su] = 38
                end
            elseif ut == 3 or ut == 4 or ut == 10 then
                self:trigger_manual_fire(su)
            end
        end
    elseif key == "a" then
        if ut == 32 then
            if ai == 28 then
                self.unit_working[su] = 0; self.unit_ai[su] = 23
            else
                self.unit_ai[su] = 28; self.unit_working[su] = 1; self.unit_timer[su] = 2
                self.audio:play_sfx(6)
            end
        elseif CANABORT[ai] then
            -- Refund queued items if aborting Factory/HQ production
            local q = self.build_queue[su]
            if q then
                for _, item in ipairs(q) do
                    local cid = item.cost
                    self.qty_minerals = math.min(255, self.qty_minerals + (COST_MIN[cid] or 0))
                    self.qty_gas      = math.min(255, self.qty_gas + (COST_GAS[cid] or 0))
                    self.qty_energy   = math.min(255, self.qty_energy + (COST_NRG[cid] or 0))
                end
                self.build_queue[su] = nil
            end
            self.unit_ai[su] = (ut == 8) and 43 or ((ut == 20) and 4 or 0)
            self.unit_working[su] = 0
            self.unit_gen_c[su] = (ai == 14) and 0 or self.unit_gen_c[su]
            self.audio:play_sfx(1)
        end
    elseif key == "b" then
        if ut == 1 and ai == 0 then
            self.build_menu_page = 1
            self.audio:play_sfx(18)
        elseif ut == 25 then
            self:queue_production(su, 6, 8)
        elseif ut == 26 and ai == 0 and self.unit_gen_a[su] == 0 and self:check_resources(13) then
            self.unit_working[su] = 1; self.unit_ai[su] = 3; self.unit_timer[su] = 45
            self.audio:play_sfx(14)
        end
    elseif key == "t" then
        if ut == 21 then
            self:trigger_radar_scan(4, renderer_mod.C.RADAR_THERM, "SHOWING THERMAL SIGNATURES")
        elseif ut == 25 then
            self:queue_production(su, 7, 9)
        end
    elseif key == "h" then
        if ut == 21 then
            self:trigger_radar_scan(1, renderer_mod.C.RADAR_HYDRO, "SHOWING H20 FORMATION")
        elseif ut == 25 then
            self:queue_production(su, 22, 10)
        end
    elseif key == "m" then
        if ut == 21 then
            self:trigger_radar_scan(8, renderer_mod.C.RADAR_METAL, "SHOWING METALLIC OBJECTS")
        elseif (ut == 2 or ut == 9 or ut == 10) and ai == 0 then
            self:trigger_manual_fire(su)
        end
    elseif key == "o" then
        if ut == 21 then
            self:trigger_radar_scan(2, renderer_mod.C.RADAR_OSC, "SHOWING CRYSTALINE STRUCTURES")
        end
    elseif key == "f" then
        if ut == 25 then
            if self:find_delivery_location(su, true) then
                self:queue_production(su, 24, 14) -- Coastal Factory -> Frigate
            else
                self:queue_production(su, 40, 14) -- Inland Factory -> Fighter Jet!
            end
        end
    elseif key == "s" then
        if ut == 3 and ai == 0 then
            self.unit_ai[su] = 27; self.unit_working[su] = 1; self.unit_timer[su] = 2
            self.audio:play_sfx(6)
        elseif ut == 25 then
            self:queue_production(su, 41, 8)
        end
    elseif key == "i" then
        if ut == 20 then
            self:queue_production(su, 42, 12)
        end
    elseif key == "d" then
        if ut == 1 and ai == 0 and self.unit_gen_c[su] ~= 0 then
            self:start_browse(false, function(cancelled, tx, ty)
                if cancelled then return end
                if self.mp_active and not self.mp_is_host then
                    self.mp_ctrl:send_cmd_tile_action(su, 16, tx, ty)
                    return
                end
                self.unit_dest_x[su] = tx; self.unit_dest_y[su] = ty
                self.unit_gen_a[su] = 16; self.unit_ai[su] = 13; self.unit_timer[su] = 2
            end)
        elseif ut == 2 and ai == 0 then
            self.unit_ai[su] = 19; self.unit_timer[su] = 3; self.unit_working[su] = 1
            self.audio:play_sfx(21)
        end
    elseif key == "p" then
        if ut == 1 and ai == 0 and self.unit_gen_c[su] == 0 then
            self:start_browse(false, function(cancelled, tx, ty)
                if cancelled then return end
                if self.mp_active and not self.mp_is_host then
                    self.mp_ctrl:send_cmd_tile_action(su, 15, tx, ty)
                    return
                end
                self.unit_dest_x[su] = tx; self.unit_dest_y[su] = ty
                self.unit_gen_a[su] = 15; self.unit_ai[su] = 13; self.unit_timer[su] = 2
            end)
        end
    elseif key == "z" then
        if ut == 1 and ai == 0 then
            self:start_browse(false, function(cancelled, tx, ty)
                if cancelled then return end
                if self.mp_active and not self.mp_is_host then
                    self.mp_ctrl:send_cmd_tile_action(su, 17, tx, ty)
                    return
                end
                self.unit_dest_x[su] = tx; self.unit_dest_y[su] = ty
                self.unit_gen_a[su] = 17; self.unit_ai[su] = 13; self.unit_timer[su] = 2
            end)
        end
    elseif key == "w" then
        if ut == 1 and ai == 0 then
            self:start_browse(false, function(cancelled, tx, ty)
                if cancelled then return end
                if self.mp_active and not self.mp_is_host then
                    self.mp_ctrl:send_cmd_tile_action(su, 25, tx, ty)
                    return
                end
                self.unit_dest_x[su] = tx; self.unit_dest_y[su] = ty
                self.unit_gen_a[su] = 25; self.unit_ai[su] = 13; self.unit_timer[su] = 2
            end)
        end
    elseif key == "v" then
        if ut == 1 and ai == 0 then
            self:start_browse(false, function(cancelled, tx, ty)
                if cancelled then return end
                if self.mp_active and not self.mp_is_host then
                    self.mp_ctrl:send_cmd_tile_action(su, 26, tx, ty)
                    return
                end
                self.unit_dest_x[su] = tx; self.unit_dest_y[su] = ty
                self.unit_gen_a[su] = 26; self.unit_ai[su] = 13; self.unit_timer[su] = 2
            end)
        end
    elseif key == "l" then
        if ut == 26 and ai == 0 and self.unit_gen_a[su] ~= 0 then
            self.unit_gen_a[su] = 0
            local slot = self:find_free_slot(196, 211)
            if slot then
                self.unit_type[slot] = 31
                self.unit_ai[slot] = 21
                self.unit_x[slot] = self.unit_dest_x[su]
                self.unit_y[slot] = self.unit_dest_y[su]
                self.unit_timer[slot] = 1
                self.unit_gen_a[slot] = 50
                self.audio:play_sfx(5)
            end
        end
    elseif key == "x" and ut == 26 and ai == 0 then
        self.unit_dest_x[su] = (self.unit_dest_x[su] + (shift and -1 or 1)) % 256
        self.audio:play_sfx(18)
    elseif key == "y" and ut == 26 and ai == 0 then
        self.unit_dest_y[su] = (self.unit_dest_y[su] + (shift and -1 or 1)) % 128
        self.audio:play_sfx(18)
    end
end

function M:activate_menu_item()
    local sel = self.menu_sel
    if self.state == "intro" then
        if sel == 1 then
            self.audio:play_sfx(9)
            self:start_new_game()
        elseif sel == 2 then
            self.audio:play_sfx(9)
            self.state = "credits"
        elseif sel == 3 then
            self.map_idx = (self.map_idx % #self.maps) + 1
            self.climate_idx = 1
            self.audio:play_sfx(7)
        elseif sel == 4 then
            self.audio:play_sfx(9)
            self.state = "settings"
            self.menu_sel = 1
        elseif sel == 5 then
            love.event.quit()
        end
    elseif self.state == "settings" then
        if sel == 1 then
            self.audio:play_sfx(9)
            self.state = "intro"
            self.menu_sel = 4
        elseif sel == 2 then
            self.game_diff = (self.game_diff + 1) % 3
            self.audio:play_sfx(7)
        elseif sel == 3 then
            self.mirror_h = not self.mirror_h
            self.audio:play_sfx(7)
        elseif sel == 4 then
            self.mirror_v = not self.mirror_v
            self.audio:play_sfx(7)
        elseif sel == 5 then
            local cl = self.maps[self.map_idx].climates
            self.climate_idx = (self.climate_idx % #cl) + 1
            self.audio:play_sfx(7)
        elseif sel == 6 then
            self.audio:cycle_mode()
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 7 then
            self.renderer:cycle_color_mode()
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 8 then
            self:toggle_control_mode()
            self.audio:play_sfx(7)
        elseif sel == 9 then
            self.fog_of_war = not self.fog_of_war
            self:save_settings()
            self.audio:play_sfx(7)
        end
    elseif self.state == "game_menu" then
        if sel == 1 then
            self.audio:play_sfx(9)
            self.state = "playing"
        elseif sel == 2 then
            if self.mp_active then self.audio:play_sfx(0); return end
            self:save_game()
            self.popup_lines = { "GAME IS SAVED!", "PRESS ANY KEY" }
            self.popup_return_state = "game_menu"
            self.state = "popup"
            self.audio:play_sfx(9)
        elseif sel == 3 then
            if self.mp_active then self.audio:play_sfx(0); return end
            local ok = self:load_game()
            self.popup_lines = ok and { "GAME IS LOADED!", "PRESS ANY KEY" } or { "NO SAVE FOUND!", "PRESS ANY KEY" }
            self.popup_return_state = "game_menu"
            self.state = "popup"
            self.audio:play_sfx(9)
        elseif sel == 4 then
            self.dynamic_view = not self.dynamic_view
            self.renderer:compute_layout(self)
            if self.control_mode == "classic" then self:find_map_offset() end
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 5 then
            self:toggle_control_mode()
            self.audio:play_sfx(7)
        elseif sel == 6 then
            self.renderer:cycle_color_mode()
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 7 then
            if self.mp_active then self.audio:play_sfx(0); return end
            self.fog_of_war = not self.fog_of_war
            if self.fog_of_war then self:reset_fog_of_war() end
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 8 then
            if self.mp_active then self.audio:play_sfx(0); return end
            self:cycle_game_speed()
            self.audio:play_sfx(7)
        elseif sel == 9 then
            self.edge_scroll = not self.edge_scroll
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 10 then
            self.renderer.scanlines = not self.renderer.scanlines
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 11 then
            self.audio:cycle_mode()
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 12 then
            if self.audio.music_on then
                if self.audio.music_vol <= 25 then
                    self.audio:set_music_on(false)
                else
                    self.audio:cycle_music_volume()
                end
            else
                self.audio:set_music_volume(100)
                self.audio:set_music_on(true)
            end
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 13 then
            if self.audio.sfx_on then
                if self.audio.sfx_vol <= 25 then
                    self.audio.sfx_on = false
                else
                    self.audio:cycle_sfx_volume()
                end
            else
                self.audio.sfx_vol = 100
                self.audio.sfx_on = true
            end
            self:save_settings()
            self.audio:play_sfx(7)
        elseif sel == 14 then
            if self.mp_ctrl then self.mp_ctrl:disconnect(self) end
            self.state = "intro"
            self.menu_sel = 1
            self.audio:play_music(0)
        end
    end
end

--- Full RTS mouse movement: menu hover, command button hover, tile hover, browse tracking, and middle-drag pan.
function M:mousemoved(vx, vy, dx, dy)
    if self.renderer:is_modern_menu(self) then
        self.renderer.menu_ui:mousemoved(vx, vy)
        return
    elseif self.renderer:is_modern_overlay(self) then
        local mx, my = love.mouse.getPosition()
        self.renderer.menu_ui:mousemoved(mx, my)
        return
    end
    if self.state == "intro" or self.state == "settings" then
        local count = #self:get_active_menu_items()
        if vx >= 96 and vx <= 224 and vy >= 142 and vy < 142 + count * 6 then
            local row = math.floor((vy - 142) / 6) + 1
            if row >= 1 and row <= count then self.menu_sel = row end
        end
        return
    elseif self.state == "game_menu" then
        local count = #self:get_active_menu_items()
        local mx = self.renderer.menu_box_x or 96
        local my = self.renderer.menu_box_y or 60
        if vx >= mx and vx <= mx + 128 and vy >= my and vy < my + count * 6 then
            local row = math.floor((vy - my) / 6) + 1
            if row >= 1 and row <= count then self.menu_sel = row end
        end
        return
    end

    if self.state ~= "playing" or self.control_mode == "classic" then
        self.hover_cx, self.hover_cy, self.hover_cmd_row = nil, nil, nil
        return
    end

    local lay = self.renderer.layout
    local hx = lay.hud_x
    local by_off = lay.hud_bot_y - 154

    -- Minimap drag camera jump (works with both docked 84x42 and floating 128x64 minimap)
    if self.minimap_dragging and self.renderer.minimap_rect then
        local mm = self.renderer.minimap_rect
        local mx = math.max(0, math.min(255, math.floor((vx - mm.x) * (256 / mm.w))))
        local my = math.max(0, math.min(127, math.floor((vy - mm.y) * (128 / mm.h))))
        self:center_camera_on(mx, my)
        return
    end

    -- Left quick-panel button hover
    self.hover_quick_btn = nil
    if self.renderer.quick_btns then
        for i, b in ipairs(self.renderer.quick_btns) do
            if vx >= b.x and vx < b.x + b.w and vy >= b.y and vy < b.y + b.h then
                self.hover_quick_btn = i
                break
            end
        end
    end

    -- Box-select drag update
    if self.box_drag.active then
        self.box_drag.x2 = vx
        self.box_drag.y2 = vy
    end

    -- Middle-mouse camera pan
    if self.panning then
        local scale = self.renderer.view_scale or 1
        self.pan_accum_x = self.pan_accum_x - (dx / scale)
        self.pan_accum_y = self.pan_accum_y - (dy / scale)
        local step_x = math.floor(self.pan_accum_x / 16)
        local step_y = math.floor(self.pan_accum_y / 16)
        if step_x ~= 0 or step_y ~= 0 then
            self.pan_accum_x = self.pan_accum_x - step_x * 16
            self.pan_accum_y = self.pan_accum_y - step_y * 16
            local max_ox = math.max(0, 256 - lay.tiles_w)
            local max_oy = math.max(0, 128 - lay.tiles_h)
            self.map_offs_x = math.max(0, math.min(max_ox, self.map_offs_x + step_x))
            self.map_offs_y = math.max(0, math.min(max_oy, self.map_offs_y + step_y))
        end
    end

    -- Command window hover (4x2 icon grid in Modern mode)
    local cmd_x = hx + 224
    local cmd_y = by_off + 164
    if vx >= cmd_x and vx < cmd_x + 96 and vy >= cmd_y and vy < cmd_y + 36 then
        local col = math.floor((vx - cmd_x) / 24)
        local row = math.floor((vy - cmd_y) / 18)
        self.hover_cmd_row = row * 4 + col + 1
    else
        self.hover_cmd_row = nil
    end

    -- Playfield tile hover & live browse cursor tracking
    local cx = math.floor((vx - lay.pf_x) / 16)
    local cy = math.floor((vy - lay.pf_y) / 16)
    if cx >= 0 and cx < lay.tiles_w and cy >= 0 and cy < lay.tiles_h then
        self.hover_cx, self.hover_cy = cx, cy
        if self.browse_mode then
            local max_x = lay.tiles_w - (self.big_cursor_mode and 2 or 1)
            local max_y = lay.tiles_h - (self.big_cursor_mode and 2 or 1)
            self.browse_cx = math.max(0, math.min(max_x, cx))
            self.browse_cy = math.max(0, math.min(max_y, cy))
            self.browse_moved = true
            self.selected_tile = self:map_get(self.map_offs_x + self.browse_cx, self.map_offs_y + self.browse_cy)
        end
    else
        self.hover_cx, self.hover_cy = nil, nil
    end
end

function M:mousereleased(vx, vy, button)
    if button == 3 then
        self.panning = false
    elseif button == 1 then
        if self.minimap_dragging then
            self.minimap_dragging = false
            return
        end
        if self.box_drag.active then
            self.box_drag.active = false
            local b = self.box_drag
            local lay = self.renderer.layout
            if math.abs(b.x2 - b.x1) >= 6 or math.abs(b.y2 - b.y1) >= 6 then
                -- Box select all own mobile units inside rectangle
                local rx1, rx2 = math.min(b.x1, b.x2), math.max(b.x1, b.x2)
                local ry1, ry2 = math.min(b.y1, b.y2), math.max(b.y1, b.y2)
                local grp = {}
                local first = nil
                local count = 0
                local umax = self.mp_active and 127 or 19
                for u = 0, umax do
                    if self.unit_type[u] ~= 0 and self:is_own_unit(u, self.local_player) and self:is_mobile_unit(u) then
                        local ux = lay.pf_x + (self.unit_x[u] - self.map_offs_x) * 16 + 8
                        local uy = lay.pf_y + (self.unit_y[u] - self.map_offs_y) * 16 + 8
                        if ux >= rx1 and ux <= rx2 and uy >= ry1 and uy <= ry2 then
                            grp[u] = true
                            count = count + 1
                            if not first then first = u end
                        end
                    end
                end
                if count > 0 then
                    self.selected_group = (count > 1) and grp or nil
                    self.selected_unit = first
                    self.hilite_mode = 6
                    self.build_menu_page = nil
                    self.audio:play_sfx(13)
                end
            else
                -- Single click: select own unit or building at tile
                local cx = math.floor((vx - lay.pf_x) / 16)
                local cy = math.floor((vy - lay.pf_y) / 16)
                if cx >= 0 and cx < lay.tiles_w and cy >= 0 and cy < lay.tiles_h then
                    local tx = self.map_offs_x + cx
                    local ty = self.map_offs_y + cy
                    local ax, ay = self:adjust_co_for_building(tx, ty)
                    local found = self:find_unit_at(ax, ay)
                    if found and self:is_own_unit(found, self.local_player) then
                        self.selected_group = nil
                        self.selected_unit = found
                        self.hilite_mode = 6
                        self.build_menu_page = nil
                        self.audio:play_sfx(13)
                    end
                end
            end
        end
    end
end

--- Full RTS mouse click handler:
--  Left click (1): Select unit/building, click command buttons, confirm browse/build/aim, click menus.
--  Right click (2): Move selected unit, fire directly at enemy in range, aim missile silo, or cancel browse/menu.
--  Middle click (3): Drag to pan camera.
function M:mousepressed(vx, vy, button)
    if self.renderer:is_modern_menu(self) then
        self.renderer.menu_ui:mousepressed(self, vx, vy, button)
        return
    elseif self.renderer:is_modern_overlay(self) then
        if button == 2 then
            if self.state == "game_menu" then
                self.state = "playing"; self.audio:play_sfx(9)
            elseif self.state == "popup" then
                self.state = self.popup_return_state or "game_menu"; self.audio:play_sfx(9)
            end
            return
        end
        local mx, my = love.mouse.getPosition()
        self.renderer.menu_ui:mousepressed(self, mx, my, button)
        return
    end
    -- Dismiss screens on click
    if self.state == "credits" or self.state == "popup" or self.state == "radar" then
        self:keypressed("return")
        return
    elseif self.state == "gameover" then
        self:keypressed("m")
        return
    end

    if self.state == "intro" or self.state == "settings" then
        if button == 2 and self.state == "settings" then
            self:keypressed("escape")
            return
        end
        if button ~= 1 then return end
        local count = #self:get_active_menu_items()
        if vx >= 96 and vx <= 224 and vy >= 142 and vy < 142 + count * 6 then
            self.menu_sel = math.floor((vy - 142) / 6) + 1
            self:activate_menu_item()
        end
        return
    elseif self.state == "game_menu" then
        if button == 2 then
            self:keypressed("escape")
            return
        end
        if button ~= 1 then return end
        local count = #self:get_active_menu_items()
        local mx = self.renderer.menu_box_x or 96
        local my = self.renderer.menu_box_y or 60
        if vx >= mx and vx <= mx + 128 and vy >= my and vy < my + count * 6 then
            self.menu_sel = math.floor((vy - my) / 6) + 1
            self:activate_menu_item()
        end
        return
    end

    if self.state ~= "playing" or self.control_mode == "classic" then return end

    if button == 3 then
        self.panning = true
        self.pan_accum_x = 0
        self.pan_accum_y = 0
        return
    end

    local lay = self.renderer.layout
    local hx = lay.hud_x
    local by_off = lay.hud_bot_y - 154

    -- Right-click cancels browse mode or build submenu
    if button == 2 then
        if self.browse_mode or self.build_menu_page then
            self:keypressed("escape")
            return
        end
    end

    -- Click on left quick-action panel buttons (UNIT / BLDG / CTR / MENU)
    if button == 1 and self.renderer.quick_btns then
        for _, b in ipairs(self.renderer.quick_btns) do
            if vx >= b.x and vx < b.x + b.w and vy >= b.y and vy < b.y + b.h then
                self:keypressed(b.key)
                return
            end
        end
    end

    -- Click on live minimap (Left: jump camera; Right: move/attack order across map!)
    if self.renderer.minimap_rect then
        local mm = self.renderer.minimap_rect
        if vx >= mm.x - 2 and vx <= mm.x + mm.w + 2 and vy >= mm.y - 2 and vy <= mm.y + mm.h + 2 then
            local mx = math.max(0, math.min(255, math.floor((vx - mm.x) * (256 / mm.w))))
            local my = math.max(0, math.min(127, math.floor((vy - mm.y) * (128 / mm.h))))
            if button == 1 then
                self.minimap_dragging = true
                self:center_camera_on(mx, my)
            elseif button == 2 then
                self:issue_right_click_order(mx, my)
            end
            return
        end
    end

    -- Left-click on INFORMATION box jumps to last off-screen attack alert!
    if button == 1 and self.last_alert_x and vx >= hx and vx < hx + 114 and vy >= by_off + 176 and vy < by_off + 200 then
        self:center_camera_on(self.last_alert_x, self.last_alert_y)
        self.audio:play_sfx(18)
        return
    end

    -- Left-click on Command Window buttons (4x2 icon grid in Modern mode)
    local cmd_x = hx + 224
    local cmd_y = by_off + 164
    if button == 1 and vx >= cmd_x and vx < cmd_x + 96 and vy >= cmd_y and vy < cmd_y + 36 then
        local col = math.floor((vx - cmd_x) / 24)
        local row = math.floor((vy - cmd_y) / 18)
        local idx = row * 4 + col + 1
        local acts = self:get_command_actions()
        local act = acts[idx]
        if act and act.key then
            self:keypressed(act.key)
        end
        return
    end

    -- Playfield click
    local cx = math.floor((vx - lay.pf_x) / 16)
    local cy = math.floor((vy - lay.pf_y) / 16)
    if cx < 0 or cx >= lay.tiles_w or cy < 0 or cy >= lay.tiles_h then return end

    local tx = self.map_offs_x + cx
    local ty = self.map_offs_y + cy

    if button == 1 then
        if self.browse_mode then
            local max_x = lay.tiles_w - (self.big_cursor_mode and 2 or 1)
            local max_y = lay.tiles_h - (self.big_cursor_mode and 2 or 1)
            tx = self.map_offs_x + math.max(0, math.min(max_x, cx))
            ty = self.map_offs_y + math.max(0, math.min(max_y, cy))
            local cb = self.browse_callback
            self.browse_moved = true
            self.browse_mode = false
            self.big_cursor_mode = false
            self.browse_callback = nil
            if cb then cb(false, tx, ty) end
        else
            -- Start box-select drag (resolves to single click or squad select on release)
            self.box_drag.active = true
            self.box_drag.x1 = vx
            self.box_drag.y1 = vy
            self.box_drag.x2 = vx
            self.box_drag.y2 = vy
        end
    elseif button == 2 then
        self:issue_right_click_order(tx, ty)
    end
end

function M:exec_rclick_for_player(pid, squad, tx, ty)
    local su = squad[1]
    local ut = self.unit_type[su]
    local ai = self.unit_ai[su]

    if #squad == 1 and (ut == 25 or ut == 20 or ut == 33 or ut == 38) then
        self.rally_points[su] = { x = tx, y = ty }
        return "move"
    end

    if #squad == 1 and ut == 26 and ai == 0 then
        self.unit_dest_x[su] = tx
        self.unit_dest_y[su] = ty
        return "attack"
    end

    local ax, ay = self:adjust_co_for_building(tx, ty)
    local target = self:find_unit_at(ax, ay)
    local is_enemy = (target and self:is_enemy_unit(target, pid))
    local clicked_tile = self:map_get(tx, ty)
    local clicked_attr = self.tiledata.attrib[clicked_tile] or 0
    local is_mineral = (MINERAL_TILES[clicked_tile] and (band(clicked_attr, 0x10) ~= 0 or band(clicked_attr, 0x04) ~= 0))

    local spread = {
        {0,0}, {1,0}, {-1,0}, {0,1}, {0,-1},
        {1,1}, {-1,1}, {1,-1}, {-1,-1},
        {2,0}, {-2,0}, {0,2}, {0,-2},
    }
    local ordered_any = false
    local attack_any = false

    for idx, u in ipairs(squad) do
        local u_t = self.unit_type[u]
        local u_ai = self.unit_ai[u]
        if self:is_mobile_unit(u) and (u_ai == 0 or u_ai == 43 or u_ai == 5 or u_ai == 38 or u_ai == 44 or u_ai == 45) then
            if is_enemy and (u_t == 2 or u_t == 3 or u_t == 4 or u_t == 5 or u_t == 6 or u_t == 7 or u_t == 8 or u_t == 9 or u_t == 10) then
                self.unit_gen_b[u] = target
                self.unit_ai[u] = 44
                self.unit_paths[u] = nil
                self.unit_timer[u] = 1
                attack_any = true
            elseif u_t == 1 and is_mineral then
                self.unit_dest_x[u] = tx
                self.unit_dest_y[u] = ty
                self.unit_ai[u] = 45
                self.unit_paths[u] = nil
                self.unit_timer[u] = 1
                ordered_any = true
            else
                local off = spread[((idx - 1) % #spread) + 1]
                self.unit_dest_x[u] = math.max(0, math.min(255, tx + off[1]))
                self.unit_dest_y[u] = math.max(0, math.min(127, ty + off[2]))
                self.unit_gen_a[u] = (u_t == 8) and 43 or 0
                self.unit_ai[u] = 5
                self.unit_paths[u] = nil
                self.unit_timer[u] = 2
                ordered_any = true
            end
        end
    end

    if attack_any then return "attack"
    elseif ordered_any then return "move" end
    return nil
end

function M:issue_right_click_order(tx, ty)
    -- Collect squad units (either box-selected group or single selected_unit)
    local squad = {}
    if self.selected_group then
        for u, _ in pairs(self.selected_group) do
            if self.unit_type[u] ~= 0 and self:is_own_unit(u, self.local_player) then
                squad[#squad + 1] = u
            end
        end
        table.sort(squad)
    end
    if #squad == 0 then
        if self:is_own_unit(self.selected_unit, self.local_player) then
            squad[1] = self.selected_unit
        else
            return
        end
    end

    -- Multiplayer Client forwards order to Host and plays immediate local feedback!
    if self.mp_active and not self.mp_is_host then
        self.mp_ctrl:send_cmd_rclick(squad, tx, ty)
        local ax, ay = self:adjust_co_for_building(tx, ty)
        local target = self:find_unit_at(ax, ay)
        local is_enemy = (target and self:is_enemy_unit(target, self.local_player))
        self:add_ping(tx, ty, is_enemy and "attack" or "move")
        self.audio:play_sfx(is_enemy and 7 or 17)
        return
    end

    local kind = self:exec_rclick_for_player(self.local_player, squad, tx, ty)
    if kind then
        self:add_ping(tx, ty, kind)
        self.audio:play_sfx((kind == "attack") and 7 or 17)
    end
end

return M
