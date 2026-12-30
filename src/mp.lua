-- Multiplayer Match Controller & Host-Authoritative Sync Engine (2-4 Players).
-- Handles LAN discovery, ENet Lobby sync, PvP FFA / PvP 2v2 / Co-op spawns,
-- Client command forwarding, Map tile deltas, and 15 Hz state snapshots.

local Net = require("src.net")
local MenuUI = require("src.menu_ui")
local MP_SPAWNS = require("src.mp_spawns")

local M = {}

-- Unit slot ranges per player in multiplayer (fits cleanly inside 0..195; 196..215 = projectiles)
-- Each player gets 16 mobile slots + 16 building slots; Protoids get 128..195 in Co-op!
M.SLOT_RANGES = {
    [1] = { mob_a = 0,  mob_b = 15,  bld_a = 16,  bld_b = 31 },
    [2] = { mob_a = 32, mob_b = 47,  bld_a = 48,  bld_b = 63 },
    [3] = { mob_a = 64, mob_b = 79,  bld_a = 80,  bld_b = 95 },
    [4] = { mob_a = 96, mob_b = 111, bld_a = 112, bld_b = 127 },
}

-- Team color tints applied to human sprites in multiplayer
M.TEAM_TINTS = {
    [1] = { 1.00, 1.00, 1.00 }, -- Blue (original)
    [2] = { 1.00, 0.55, 0.52 }, -- Red
    [3] = { 0.56, 1.00, 0.62 }, -- Green
    [4] = { 1.00, 0.92, 0.48 }, -- Gold
}

function M.new()
    local self = setmetatable({}, { __index = M })
    self.net = Net.new()
    self.snap_timer = 0
    self.tile_deltas = {}
    self.tile_delta_count = 0
    self.match_over_sent = false
    return self
end

function M:is_host()
    return self.net.role == "host"
end

function M:is_client()
    return self.net.role == "client"
end

function M:is_connected()
    return self.net:is_active()
end

function M:disconnect(game)
    self.net:close()
    game.mp_active = false
    game.mp_is_host = false
    game.local_player = 1
    self.tile_deltas = {}
    self.tile_delta_count = 0
    self.match_over_sent = false
end

--- Record a map tile change on the Host so it gets reliably pushed to all clients.
function M:record_tile(x, y, val)
    if self.net.role ~= "host" then return end
    local key = y * 256 + x
    if self.tile_deltas[key] == nil then
        self.tile_delta_count = self.tile_delta_count + 1
    end
    self.tile_deltas[key] = val
end

-- --- Host / Join / Lobby Flow ---

function M:open_browser(game)
    self:disconnect(game)
    self.net:start_lan_listener()
    game.mp.lan_rooms = {}
    game.mp.status_msg = self.net.available
        and "SCANNING LAN... OR ENTER ROOM ID / IP"
        or "WARNING: LUA-ENET MISSING IN THIS LOVE BUILD"
end

function M:host_room(game)
    local ok, err = self.net:start_host(Net.GAME_PORT)
    if not ok then
        game.mp.status_msg = "HOST FAILED: " .. tostring(err)
        game.audio:play_sfx(0)
        return false
    end

    local rid = string.format("%06d", math.random(100000, 999999))
    game.mp.room_id = rid
    game.mp.local_slot = 1
    game.mp.slots = {
        { kind = "human", name = (#game.mp.player_name > 0) and game.mp.player_name or "COMMANDER", color = 1, team = 1, faction = "humans", ready = true },
        { kind = "open",  name = "", color = 2, team = 2, faction = "protoids", ready = false },
        { kind = "open",  name = "", color = 3, team = 1, faction = "humans",   ready = false },
        { kind = "open",  name = "", color = 4, team = 2, faction = "protoids", ready = false },
    }
    game.mp.chat = {}
    game:add_lobby_chat("SYSTEM", "HOSTING ROOM " .. rid .. " (LAN + CLOUDFLARE)")
    local rok, rerr = self.net:connect_relay_host(rid)
    if rok then
        game:add_lobby_chat("SYSTEM", "INTERNET RELAY ONLINE! SHARE ID: " .. rid)
    else
        game:add_lobby_chat("SYSTEM", "LAN ONLY (RELAY: " .. tostring(rerr) .. ")")
    end
    game.state = "mp_lobby"
    game.audio:play_sfx(9)
    return true
end

function M:join_room(game, target)
    local ok, info = self.net:connect(target)
    if not ok then
        game.mp.status_msg = tostring(info)
        game.audio:play_sfx(0)
        return false
    end
    game.mp.status_msg = "CONNECTING TO " .. tostring(info) .. "..."
    game.audio:play_sfx(7)
    return true
end

function M:broadcast_lobby(game)
    if self.net.role ~= "host" then return end
    local mp = game.mp
    local fields = {
        mp.room_id or "000000",
        tostring(game.map_idx),
        tostring(game.climate_idx),
        tostring(mp.mode_idx),
        game.fog_of_war and "1" or "0",
        string.format("%.1f", game.game_speed),
    }
    for s = 1, 4 do
        local sl = mp.slots[s]
        fields[#fields + 1] = sl.kind
        fields[#fields + 1] = sl.name
        fields[#fields + 1] = tostring(sl.color)
        fields[#fields + 1] = tostring(sl.team)
        fields[#fields + 1] = sl.ready and "1" or "0"
        fields[#fields + 1] = sl.faction or "humans"
    end
    self.net:broadcast(Net.encode_msg("LOBBY", fields), true)
end

function M:send_chat(game, msg)
    if self.net.role == "host" then
        local who = game.mp.slots[1].name
        game:add_lobby_chat(who, msg)
        self.net:broadcast(Net.encode_msg("CHAT", { who, msg }), true)
    elseif self.net.role == "client" then
        self.net:send_to_host(Net.encode_msg("CHAT", { game.mp.player_name, msg }), true)
    end
end

function M:send_client_slot_toggle(game, action)
    if self.net.role == "client" then
        self.net:send_to_host(Net.encode_msg("SLOT", { action }), true)
    end
end

-- --- Starting a 2-4 Player Match ---

local function find_clear_spawn(game, cx, cy)
    -- Spiral outward from (cx, cy) to find a flat buildable 4x4 patch for HQ + Builder
    for r = 0, 48, 2 do
        for dy = -r, r, 2 do
            for dx = -r, r, 2 do
                if math.abs(dx) == r or math.abs(dy) == r then
                    local x = math.max(6, math.min(248, cx + dx))
                    local y = math.max(6, math.min(120, cy + dy))
                    local ok = true
                    for oy = -1, 2 do
                        for ox = -1, 2 do
                            local t = game:map_get(x + ox, y + oy)
                            local attr = game.tiledata.attrib[t] or 0
                            if bit.band(attr, 0x02) == 0 then
                                ok = false
                                break
                            end
                        end
                        if not ok then break end
                    end
                    if ok then return x, y end
                end
            end
        end
    end
    return math.max(6, math.min(248, cx)), math.max(6, math.min(120, cy))
end

local MINERAL_ROCKS = { 0x0C, 0x0D, 0x0E, 0x0F }
local MINERAL_SET = { [0x06]=true, [0x07]=true, [0x0C]=true, [0x0D]=true, [0x0E]=true, [0x0F]=true }

local function count_nearby_minerals(game, cx, cy, radius)
    local rocks, crystals = 0, 0
    local y1, y2 = math.max(0, cy - radius), math.min(127, cy + radius)
    local x1, x2 = math.max(0, cx - radius), math.min(255, cx + radius)
    for y = y1, y2 do
        for x = x1, x2 do
            local t = game:map_get(x, y)
            if t == 0x06 or t == 0x07 then
                crystals = crystals + 1
            elseif t >= 0x0C and t <= 0x0F then
                rocks = rocks + 1
            end
        end
    end
    return rocks, crystals
end

local function spawn_resources(game, min_pt, gas_pt, target_rocks, target_crystals, hq_x, hq_y)
    if gas_pt then
        local gx = math.max(4, math.min(250, gas_pt.x))
        local gy = math.max(4, math.min(122, gas_pt.y))
        -- Authentic 4x4 rounded dirt transition patch around the 2x2 Gas Vent (matches MAP00 P1 vent!)
        local vent_patch = {
            { 0x01, 0x20, 0x21, 0x01 },
            { 0x20, 0x24, 0x25, 0x23 },
            { 0x23, 0x2C, 0x2D, 0x29 },
            { 0x28, 0x23, 0x29, 0x01 },
        }
        for oy = 0, 3 do
            for ox = 0, 3 do
                game:map_set(gx - 1 + ox, gy - 1 + oy, vent_patch[oy + 1][ox + 1])
            end
        end
    end

    if min_pt then
        local mx = math.max(8, math.min(247, min_pt.x))
        local my = math.max(8, math.min(119, min_pt.y))
        local want_rocks = math.max(36, math.min(90, target_rocks or 65))
        local want_crys  = math.max(5,  math.min(12, target_crystals or 7))
        local total = want_rocks + want_crys

        -- Collect organic oval candidate tiles around (mx, my), avoiding HQ 6x6 and Gas Vent 5x5
        local spots = {}
        for dy = -7, 7 do
            for dx = -9, 9 do
                local nx = (dx / 9.2)
                local ny = (dy / 7.2)
                local dist2 = nx * nx + ny * ny
                if dist2 <= 1.05 then
                    local x, y = mx + dx, my + dy
                    if x >= 3 and x <= 252 and y >= 3 and y <= 124 then
                        local near_hq = hq_x and (math.abs(x - hq_x) <= 3 and math.abs(y - hq_y) <= 3)
                        local near_gas = gas_pt and (math.abs(x - gas_pt.x) <= 2 and math.abs(y - gas_pt.y) <= 2)
                        local t = game:map_get(x, y)
                        local attr = game.tiledata.attrib[t] or 0
                        if not near_hq and not near_gas and not MINERAL_SET[t] and bit.band(attr, 0x02) ~= 0 then
                            -- Deterministic jitter so the field looks natural like hand-painted maps
                            local h = ((x * 73856093 + y * 19349663) % 1000) / 1000.0
                            spots[#spots + 1] = { x = x, y = y, score = dist2 + h * 0.55 }
                        end
                    end
                end
            end
        end
        table.sort(spots, function(a, b) return a.score < b.score end)

        local placed = 0
        for i = 1, math.min(#spots, total) do
            local sp = spots[i]
            local tile
            if placed < want_crys then
                tile = (placed % 2 == 0) and 0x06 or 0x07 -- rich red/blue crystals near center
            else
                tile = MINERAL_ROCKS[((sp.x + sp.y * 3 + i) % 4) + 1]
            end
            game:map_set(sp.x, sp.y, tile)
            placed = placed + 1
        end
    end
end

local function spawn_player_base(game, pid, sx, sy, pad_tile, faction)
    local rng = M.SLOT_RANGES[pid]
    -- Clear a clean 6x6 open grass zone around HQ so player can move and build freely
    for oy = -2, 3 do
        for ox = -2, 3 do
            game:map_set(sx + ox, sy + oy, 0x01)
        end
    end
    -- Place walkable concrete pad around 2x2 HQ (copied from P1's HQ pad, or grass)
    local floor_tile = pad_tile or 0x01
    for oy = -1, 2 do
        for ox = -1, 2 do
            game:map_set(sx + ox, sy + oy, floor_tile)
        end
    end

    if faction == "protoids" then
        -- Protoid Pyramid HQ (0xCC, 0xCD, 0xD4, 0xD5) + 2 starting Protoid Workers!
        game:map_set(sx,     sy,     0xCC)
        game:map_set(sx + 1, sy,     0xCD)
        game:map_set(sx,     sy + 1, 0xD4)
        game:map_set(sx + 1, sy + 1, 0xD5)

        local hq = rng.bld_a
        game.unit_type[hq] = 33 -- Pyramid HQ
        game.unit_owner[hq] = pid
        game.unit_tile[hq] = 0xCC
        game.unit_tile_under[hq] = floor_tile
        game.unit_health[hq] = 250
        game.unit_ai[hq] = 55 -- Playable Protoid Pyramid passive trickle
        game.unit_timer[hq] = 20
        game.unit_x[hq] = sx
        game.unit_y[hq] = sy

        for w = 0, 1 do
            local bx, by = sx + w, math.min(126, sy + 2)
            local b = rng.mob_a + w
            game.unit_type[b] = 5 -- Protoid Worker
            game.unit_owner[b] = pid
            game.unit_tile[b] = 0xA8
            game.unit_tile_under[b] = floor_tile
            game.unit_health[b] = 50
            game.unit_ai[b] = 0
            game.unit_timer[b] = 1
            game.unit_x[b] = bx
            game.unit_y[b] = by
            game:map_set(bx, by, 0xA8)
        end
        return hq, rng.mob_a
    end

    -- Human 2x2 HQ tiles (0x7C, 0x7D, 0x84, 0x85)
    game:map_set(sx,     sy,     0x7C)
    game:map_set(sx + 1, sy,     0x7D)
    game:map_set(sx,     sy + 1, 0x84)
    game:map_set(sx + 1, sy + 1, 0x85)

    local hq = rng.bld_a
    game.unit_type[hq] = 20
    game.unit_owner[hq] = pid
    game.unit_tile[hq] = 0x7C
    game.unit_tile_under[hq] = floor_tile
    game.unit_health[hq] = 200
    game.unit_ai[hq] = 4
    game.unit_timer[hq] = 1
    game.unit_x[hq] = sx
    game.unit_y[hq] = sy

    -- Spawn starting Builder just below HQ on open floor
    local bx, by = sx, math.min(126, sy + 2)
    local b = rng.mob_a
    game.unit_type[b] = 1
    game.unit_owner[b] = pid
    game.unit_tile[b] = 0x50
    game.unit_tile_under[b] = floor_tile
    game.unit_health[b] = 20
    game.unit_ai[b] = 0
    game.unit_timer[b] = 1
    game.unit_x[b] = bx
    game.unit_y[b] = by
    game:map_set(bx, by, 0x50)
    return hq, b
end

function M:start_mp_match_host(game)
    if self.net.role ~= "host" then return end
    self.net:stop_lan()
    self.match_over_sent = false

    local mp = game.mp
    -- Configure player teams & resources
    game.mp_active = true
    game.mp_is_host = true
    game.local_player = 1
    game.mp_mode = mp.mode_idx -- 1=FFA, 2=2V2, 3=COOP
    game.player_team = {}
    game.player_color = {}
    game.player_faction = {}
    game.p_res = {}
    for p = 1, 4 do
        local sl = mp.slots[p]
        game.player_color[p] = sl.color or p
        game.player_faction[p] = sl.faction or "humans"
        if mp.mode_idx == 1 then
            game.player_team[p] = p
        elseif mp.mode_idx == 2 then
            game.player_team[p] = sl.team or ((p % 2 == 1) and 1 or 2)
        else
            game.player_team[p] = 1 -- Co-op: all humans on team 1!
        end
    end

    -- Load base map & P1 starting units
    game:start_new_game()
    game.end_game_detected = false
    game.mp_active = true
    game.mp_is_host = true
    game.local_player = 1

    for p = 1, 4 do
        game.p_res[p] = { min = game.qty_minerals, gas = game.qty_gas, nrg = game.qty_energy }
    end

    -- Assign ownership of P1's initial units & relocate buildings into 16..31
    game.unit_owner = {}
    for i = 0, 215 do game.unit_owner[i] = 0 end

    local p1_hq_x, p1_hq_y = 60, 48
    local new_bld = M.SLOT_RANGES[1].bld_a
    for u = 0, 63 do
        if game.unit_type[u] ~= 0 then
            if u >= 20 then
                -- Move P1 building into 16..31
                if u ~= new_bld then
                    game:copy_unit_slot(u, new_bld)
                    game.unit_type[u] = 0
                end
                game.unit_owner[new_bld] = 1
                if game.unit_type[new_bld] == 20 then
                    p1_hq_x, p1_hq_y = game.unit_x[new_bld], game.unit_y[new_bld]
                end
                new_bld = new_bld + 1
            else
                game.unit_owner[u] = 1
            end
        end
    end

    -- In PvP modes, clear Protoid units/buildings so players battle each other!
    if mp.mode_idx ~= 3 then
        for u = 64, 195 do
            if game.unit_type[u] ~= 0 then
                local ux, uy = game.unit_x[u], game.unit_y[u]
                if game.unit_type[u] >= 33 then
                    game:map_set(ux, uy, 0x01)
                    game:map_set(ux + 1, uy, 0x01)
                    game:map_set(ux, uy + 1, 0x01)
                    game:map_set(ux + 1, uy + 1, 0x01)
                else
                    game:map_set(ux, uy, 0x01)
                end
                game.unit_type[u] = 0
                game.unit_owner[u] = 0
            end
        end
    else
        -- Co-op: relocate any Protoid units from 64..127 into 128..195 so P3/P4 slots are free
        local dst = 128
        for u = 64, 127 do
            if game.unit_type[u] ~= 0 then
                while dst <= 195 and game.unit_type[dst] ~= 0 do dst = dst + 1 end
                if dst <= 195 then
                    game:copy_unit_slot(u, dst)
                    game.unit_owner[dst] = 0
                end
                game.unit_type[u] = 0
            end
        end
    end

    -- Spawn bases for connected human players (and optional extra slots) in opposite quadrants
    local opp_x = (p1_hq_x < 128) and 214 or 40
    local opp_y = (p1_hq_y < 64)  and 96  or 28
    local targets = {
        [2] = { opp_x, opp_y },
        [3] = { opp_x, p1_hq_y },
        [4] = { p1_hq_x, opp_y },
    }
    if mp.mode_idx == 3 then
        -- Co-op: spawn allies closer to P1
        targets[2] = { math.min(242, p1_hq_x + 14), p1_hq_y }
        targets[3] = { p1_hq_x, math.min(116, p1_hq_y + 12) }
        targets[4] = { math.max(10, p1_hq_x - 14), p1_hq_y }
    end

    -- Detect authentic walkable concrete pad tile right next to P1's HQ
    local pad_tile = game:map_get(p1_hq_x - 1, p1_hq_y)
    local pad_attr = game.tiledata.attrib[pad_tile] or 0
    if bit.band(pad_attr, 0x01) == 0 then
        pad_tile = 0x01 -- fallback to open grass if non-walkable
    end

    -- Use pre-analyzed balanced map spawns (with automatic mirroring support!) + ensure minerals & gas
    local minfo = game.maps[game.map_idx]
    local pre = MP_SPAWNS[minfo.file]
    local function tx_pt(pt)
        if not pt then return nil end
        return {
            x = game.mirror_h and (255 - pt.x) or pt.x,
            y = game.mirror_v and (127 - pt.y) or pt.y,
        }
    end

    -- Measure P1's nearby mineral richness so every player gets the exact same resource balance!
    local p1_rocks, p1_crys = count_nearby_minerals(game, p1_hq_x, p1_hq_y, 22)
    local target_rocks = math.max(48, math.min(90, p1_rocks))
    local target_crys  = math.max(6,  math.min(12, p1_crys))

    -- If P1 selected Protoids, replace P1's Human HQ & units with a Protoid Pyramid + 2 Workers!
    if game.player_faction[1] == "protoids" then
        for u = 0, 31 do
            if game.unit_type[u] ~= 0 then
                local ux, uy = game.unit_x[u], game.unit_y[u]
                game:map_set(ux, uy, game.unit_tile_under[u] or 0x01)
                game.unit_type[u] = 0
                game.unit_owner[u] = 0
            end
        end
        spawn_player_base(game, 1, p1_hq_x, p1_hq_y, pad_tile, "protoids")
        game.selected_unit = M.SLOT_RANGES[1].mob_a
    end

    -- Ensure P1 also has minerals & gas if map spawn lacks them
    if pre and pre[1] then
        spawn_resources(game, tx_pt(pre[1].add_min), tx_pt(pre[1].add_gas), target_rocks, target_crys, p1_hq_x, p1_hq_y)
    end

    for p = 2, 4 do
        if mp.slots[p].kind == "human" then
            local sx, sy
            local min_pt, gas_pt = nil, nil
            if mp.mode_idx ~= 3 and pre and pre[p] then
                local sp = tx_pt(pre[p])
                sx, sy = sp.x, sp.y
                min_pt = tx_pt(pre[p].add_min)
                gas_pt = tx_pt(pre[p].add_gas)
            else
                sx, sy = find_clear_spawn(game, targets[p][1], targets[p][2])
                min_pt = { x = math.min(244, sx + 9), y = sy }
                gas_pt = { x = sx, y = math.max(8, sy - 9) }
            end
            spawn_player_base(game, p, sx, sy, pad_tile, game.player_faction[p])
            -- Even if the map had a few scattered rocks, top up to match P1's mineral richness!
            local cur_r, cur_c = count_nearby_minerals(game, sx, sy, 22)
            local need_r = math.max(0, target_rocks - cur_r)
            local need_c = math.max(0, target_crys - cur_c)
            if (need_r + need_c) >= 12 then
                local mpos = min_pt or { x = (sx < 128) and (sx + 10) or (sx - 10), y = sy }
                spawn_resources(game, mpos, gas_pt, need_r, need_c, sx, sy)
            elseif gas_pt then
                spawn_resources(game, nil, gas_pt, 0, 0, sx, sy)
            end
        end
    end

    if game.fog_of_war then game:reset_fog_of_war() end

    -- Broadcast START packet to all clients with match config & their assigned player_id
    for peer, pid in pairs(self.net.peers) do
        local fields = {
            tostring(pid),
            tostring(game.map_idx),
            tostring(game.climate_idx),
            game.mirror_h and "1" or "0",
            game.mirror_v and "1" or "0",
            tostring(mp.mode_idx),
            game.fog_of_war and "1" or "0",
            string.format("%.1f", game.game_speed),
            tostring(game.player_color[1]), tostring(game.player_color[2]),
            tostring(game.player_color[3]), tostring(game.player_color[4]),
            tostring(game.player_team[1]),  tostring(game.player_team[2]),
            tostring(game.player_team[3]),  tostring(game.player_team[4]),
        }
        self.net:send_to_peer(peer, Net.encode_msg("START", fields), true)
    end

    -- Flush initial base-placement tile deltas & first full unit snapshot immediately!
    self:flush_tile_deltas()
    self:broadcast_snapshot(game)
end

-- --- Client-Side Command Sending ---

function M:send_cmd_rclick(squad, tx, ty)
    local ids = {}
    for i = 1, #squad do ids[#ids + 1] = tostring(squad[i]) end
    self.net:send_to_host(Net.encode_msg("CMD", { "RCLICK", table.concat(ids, ","), tostring(tx), tostring(ty) }), true)
end

function M:send_cmd_key(su, key)
    self.net:send_to_host(Net.encode_msg("CMD", { "KEY", tostring(su), tostring(key) }), true)
end

function M:send_cmd_build(su, bidx, bx, by)
    self.net:send_to_host(Net.encode_msg("CMD", { "BUILD", tostring(su), tostring(bidx), tostring(bx), tostring(by) }), true)
end

function M:send_cmd_tile_action(su, ai_code, tx, ty)
    self.net:send_to_host(Net.encode_msg("CMD", { "ACT", tostring(su), tostring(ai_code), tostring(tx), tostring(ty) }), true)
end

-- --- Host-Side Client Command Execution ---

function M:exec_client_cmd(game, pid, fields)
    local kind = fields[1]
    if kind == "RCLICK" then
        local id_str = fields[2] or ""
        local tx = tonumber(fields[3]) or 0
        local ty = tonumber(fields[4]) or 0
        local squad = {}
        for tok in id_str:gmatch("%d+") do
            local u = tonumber(tok)
            if u and game.unit_type[u] ~= 0 and game.unit_owner[u] == pid then
                squad[#squad + 1] = u
            end
        end
        if #squad > 0 then
            game:exec_rclick_for_player(pid, squad, tx, ty)
        end
    elseif kind == "KEY" then
        local su = tonumber(fields[2])
        local key = fields[3]
        if su and game.unit_type[su] ~= 0 and game.unit_owner[su] == pid then
            game:exec_unit_key_for_player(pid, su, key)
        end
    elseif kind == "BUILD" then
        local su = tonumber(fields[2])
        local bidx = tonumber(fields[3])
        local bx = tonumber(fields[4])
        local by = tonumber(fields[5])
        if su and game.unit_type[su] ~= 0 and game.unit_owner[su] == pid then
            game:exec_build_for_player(pid, su, bidx, bx, by)
        end
    elseif kind == "ACT" then
        local su = tonumber(fields[2])
        local ai_code = tonumber(fields[3])
        local tx = tonumber(fields[4]) or 0
        local ty = tonumber(fields[5]) or 0
        if su and ai_code and game.unit_type[su] ~= 0 and game.unit_owner[su] == pid then
            game.unit_dest_x[su] = tx
            game.unit_dest_y[su] = ty
            game.unit_gen_a[su] = ai_code
            game.unit_ai[su] = 13
            game.unit_timer[su] = 2
        end
    end
end

-- --- Tile Deltas & 15 Hz Unit/Resource Snapshots ---

function M:flush_tile_deltas()
    if self.net.role ~= "host" or self.tile_delta_count == 0 then return end
    local chunk = {}
    for key, val in pairs(self.tile_deltas) do
        chunk[#chunk + 1] = key .. ":" .. val
        if #chunk >= 64 then
            self.net:broadcast(Net.encode_msg("TILE", { table.concat(chunk, ",") }), true)
            chunk = {}
        end
    end
    if #chunk > 0 then
        self.net:broadcast(Net.encode_msg("TILE", { table.concat(chunk, ",") }), true)
    end
    self.tile_deltas = {}
    self.tile_delta_count = 0
end

function M:broadcast_snapshot(game)
    if self.net.role ~= "host" then return end
    -- Keep P1 resources synced into p_res[1]
    if game.p_res and game.p_res[1] then
        game.p_res[1].min = game.qty_minerals
        game.p_res[1].gas = game.qty_gas
        game.p_res[1].nrg = game.qty_energy
    end

    local ulist = {}
    for u = 0, 215 do
        local ut = game.unit_type[u]
        if ut and ut ~= 0 then
            ulist[#ulist + 1] = string.format("%d,%d,%d,%d,%d,%d,%d,%d,%d",
                u, ut, game.unit_owner[u] or 0,
                game.unit_x[u] or 0, game.unit_y[u] or 0,
                game.unit_tile[u] or 0, game.unit_health[u] or 0,
                game.unit_ai[u] or 0, game.unit_working[u] or 0)
        end
    end

    local rlist = {}
    for p = 1, 4 do
        local pr = game.p_res and game.p_res[p] or { min = 0, gas = 0, nrg = 0 }
        rlist[#rlist + 1] = string.format("%d,%d,%d", pr.min or 0, pr.gas or 0, pr.nrg or 0)
    end

    local fields = {
        tostring(game.clock_hours or 0),
        tostring(game.clock_minutes or 0),
        tostring(game.clock_ticks or 0),
        table.concat(rlist, ";"),
        table.concat(ulist, ";"),
    }
    self.net:broadcast(Net.encode_msg("SNAP", fields), false)
end

function M:apply_snapshot(game, fields)
    game.clock_hours   = tonumber(fields[1]) or game.clock_hours
    game.clock_minutes = tonumber(fields[2]) or game.clock_minutes
    game.clock_ticks   = tonumber(fields[3]) or game.clock_ticks

    -- Update resources
    local rstr = fields[4] or ""
    local p = 1
    for entry in rstr:gmatch("[^;]+") do
        local m, g, n = entry:match("(%d+),(%d+),(%d+)")
        if m then
            game.p_res[p] = { min = tonumber(m), gas = tonumber(g), nrg = tonumber(n) }
        end
        p = p + 1
    end
    local my_res = game.p_res[game.local_player]
    if my_res then
        game.qty_minerals = my_res.min
        game.qty_gas = my_res.gas
        game.qty_energy = my_res.nrg
    end

    -- Reset unit_type and repopulate active units from authoritative snapshot
    local seen = {}
    local ustr = fields[5] or ""
    for entry in ustr:gmatch("[^;]+") do
        local u, ut, own, ux, uy, tl, hp, ai, wrk =
            entry:match("(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)")
        u = tonumber(u)
        if u then
            seen[u] = true
            game.unit_type[u] = tonumber(ut)
            game.unit_owner[u] = tonumber(own)
            game.unit_x[u] = tonumber(ux)
            game.unit_y[u] = tonumber(uy)
            game.unit_tile[u] = tonumber(tl)
            game.unit_health[u] = tonumber(hp)
            game.unit_ai[u] = tonumber(ai)
            game.unit_working[u] = tonumber(wrk)
        end
    end
    for u = 0, 215 do
        if not seen[u] then
            game.unit_type[u] = 0
            game.unit_owner[u] = 0
        end
    end

    -- Ensure client always has a valid own unit selected
    if game.unit_type[game.selected_unit] == 0 or game.unit_owner[game.selected_unit] ~= game.local_player then
        local rng = M.SLOT_RANGES[game.local_player]
        if rng then
            for u = rng.mob_a, rng.bld_b do
                if game.unit_type[u] ~= 0 and game.unit_owner[u] == game.local_player then
                    game.selected_unit = u
                    break
                end
            end
        end
    end

    if game.fog_of_war then game:update_fog_of_war() end
end

-- --- Per-Frame Network Pump ---

function M:update(game, dt)
    -- 1. LAN discovery (Browser & Lobby Host)
    if game.state == "mp_browser" then
        game.mp.lan_rooms = self.net:poll_lan(dt, nil)
    elseif game.state == "mp_lobby" and self.net.role == "host" then
        local count = 0
        for s = 1, 4 do if game.mp.slots[s].kind == "human" then count = count + 1 end end
        local minfo = game.maps[game.map_idx]
        self.net:poll_lan(dt, {
            host_name = game.mp.slots[1].name,
            players = count,
            map_name = (minfo.name or ""):gsub("^MAP:", ""):gsub("%s+$", ""),
            room_id = game.mp.room_id,
        })
    end

    if not self.net:is_active() then return end

    -- 2. Pump ENet packets
    self.net:poll({
        on_connect = function(peer)
            if self.net.role == "host" then
                -- Assign first open slot (2..4)
                local assigned = nil
                for s = 2, 4 do
                    if game.mp.slots[s].kind == "open" then
                        assigned = s
                        break
                    end
                end
                if not assigned or game.state ~= "mp_lobby" then
                    pcall(function() peer:disconnect() end)
                    return
                end
                self.net.peers[peer] = assigned
                self.net.pid_to_peer[assigned] = peer
                game.mp.slots[assigned].kind = "human"
                game.mp.slots[assigned].name = "PLAYER " .. assigned
                game.mp.slots[assigned].ready = false
                self.net:send_to_peer(peer, Net.encode_msg("WELCOME", { tostring(assigned) }), true)
                game:add_lobby_chat("SYSTEM", "PLAYER " .. assigned .. " JOINED!")
                self:broadcast_lobby(game)
                game.audio:play_sfx(7)
            elseif self.net.role == "client" then
                -- Identify ourselves with our Callsign
                self.net:send_to_host(Net.encode_msg("HELLO", { game.mp.player_name }), true)
                game.mp.status_msg = "CONNECTED! ENTERING LOBBY..."
            end
        end,

        on_disconnect = function(peer)
            if self.net.role == "host" then
                local pid = self.net.peers[peer]
                if pid then
                    self.net.peers[peer] = nil
                    self.net.pid_to_peer[pid] = nil
                    local pname = game.mp.slots[pid].name
                    game.mp.slots[pid].kind = "open"
                    game.mp.slots[pid].name = ""
                    game.mp.slots[pid].ready = false
                    game:add_lobby_chat("SYSTEM", (pname ~= "" and pname or ("P" .. pid)) .. " LEFT")
                    self:broadcast_lobby(game)
                end
            elseif self.net.role == "client" then
                self:disconnect(game)
                game.mp.status_msg = "DISCONNECTED FROM HOST"
                if game.state == "mp_lobby" or game.state == "playing" then
                    game.state = "mp_browser"
                    self:open_browser(game)
                    game.mp.status_msg = "DISCONNECTED FROM HOST"
                end
            end
        end,

        on_receive = function(peer, tag, f)
            if self.net.role == "host" then
                local pid = self.net.peers[peer]
                if not pid then return end
                if tag == "HELLO" then
                    local nm = (f[1] or ""):sub(1, 12)
                    if #nm > 0 then game.mp.slots[pid].name = nm end
                    self:broadcast_lobby(game)
                elseif tag == "CHAT" then
                    local who = game.mp.slots[pid].name
                    local msg = (f[2] or ""):sub(1, 32)
                    game:add_lobby_chat(who, msg)
                    self.net:broadcast(Net.encode_msg("CHAT", { who, msg }), true)
                elseif tag == "SLOT" then
                    local act = f[1]
                    local sl = game.mp.slots[pid]
                    if act == "color" then
                        sl.color = (sl.color % #MenuUI.TEAM_COLORS) + 1
                    elseif act == "team" and game.mp.mode_idx == 2 then
                        sl.team = (sl.team == 1) and 2 or 1
                    elseif act == "faction" then
                        sl.faction = (sl.faction == "protoids") and "humans" or "protoids"
                    elseif act == "ready" then
                        sl.ready = not sl.ready
                    end
                    self:broadcast_lobby(game)
                elseif tag == "CMD" and game.state == "playing" then
                    self:exec_client_cmd(game, pid, f)
                end
            elseif self.net.role == "client" then
                if tag == "WELCOME" then
                    game.mp.local_slot = tonumber(f[1]) or 2
                    game.mp.chat = {}
                    game.state = "mp_lobby"
                    game.audio:play_sfx(9)
                elseif tag == "LOBBY" then
                    game.mp.room_id = f[1] or "000000"
                    game.map_idx = tonumber(f[2]) or game.map_idx
                    game.climate_idx = tonumber(f[3]) or 1
                    game.mp.mode_idx = tonumber(f[4]) or 1
                    game.fog_of_war = (f[5] == "1")
                    game.game_speed = tonumber(f[6]) or 1.0
                    local idx = 7
                    for s = 1, 4 do
                        game.mp.slots[s] = {
                            kind    = f[idx] or "open",
                            name    = f[idx + 1] or "",
                            color   = tonumber(f[idx + 2]) or s,
                            team    = tonumber(f[idx + 3]) or 1,
                            ready   = (f[idx + 4] == "1"),
                            faction = f[idx + 5] or "humans",
                        }
                        idx = idx + 6
                    end
                elseif tag == "CHAT" then
                    game:add_lobby_chat(f[1] or "PLAYER", f[2] or "")
                elseif tag == "START" then
                    local my_pid = tonumber(f[1]) or 2
                    game.map_idx = tonumber(f[2]) or 1
                    game.climate_idx = tonumber(f[3]) or 1
                    game.mirror_h = (f[4] == "1")
                    game.mirror_v = (f[5] == "1")
                    game.mp_mode = tonumber(f[6]) or 1
                    game.fog_of_war = (f[7] == "1")
                    game.game_speed = tonumber(f[8]) or 1.0
                    game.player_color = { tonumber(f[9]) or 1, tonumber(f[10]) or 2, tonumber(f[11]) or 3, tonumber(f[12]) or 4 }
                    game.player_team  = { tonumber(f[13]) or 1, tonumber(f[14]) or 2, tonumber(f[15]) or 3, tonumber(f[16]) or 4 }
                    game.p_res = { {min=100,gas=20,nrg=20}, {min=100,gas=20,nrg=20}, {min=100,gas=20,nrg=20}, {min=100,gas=20,nrg=20} }

                    game:start_new_game()
                    game.mp_active = true
                    game.mp_is_host = false
                    game.local_player = my_pid
                    game.unit_owner = {}
                    for i = 0, 215 do game.unit_owner[i] = 0 end
                    if game.fog_of_war then game:reset_fog_of_war() end
                elseif tag == "TILE" and game.state == "playing" then
                    local tstr = f[1] or ""
                    for kv in tstr:gmatch("[^,]+") do
                        local k, v = kv:match("(%d+):(%d+)")
                        if k and v then
                            game.map[tonumber(k)] = tonumber(v)
                        end
                    end
                elseif tag == "SNAP" and game.state == "playing" then
                    local had_sel = (game.unit_type[game.selected_unit] ~= 0 and game.unit_owner[game.selected_unit] == game.local_player)
                    self:apply_snapshot(game, f)
                    -- Center camera on our newly assigned HQ/Builder on the first snapshot!
                    if not had_sel and game.unit_type[game.selected_unit] ~= 0 then
                        game:center_camera_on(game.unit_x[game.selected_unit], game.unit_y[game.selected_unit])
                    end
                elseif tag == "OVER" then
                    game.mp_winner_team = tonumber(f[1]) or 1
                    game.state = "gameover"
                    local won = (game.player_team[game.local_player] == game.mp_winner_team)
                    game.audio:play_music(won and 8 or 9)
                end
            end
        end,
    })

    -- 3. Host periodic tile delta flush & 10 Hz state snapshots during gameplay
    if self.net.role == "host" and game.state == "playing" then
        self:flush_tile_deltas()
        self.snap_timer = self.snap_timer + dt
        if self.snap_timer >= 0.10 then
            self.snap_timer = 0
            self:broadcast_snapshot(game)
            self:check_mp_victory(game)
        end
    end
end

function M:check_mp_victory(game)
    if self.match_over_sent or not game.mp_active then return end
    if game.mp_mode == 3 then
        -- Co-op: humans win if no Protoids remain; lose if no human buildings remain
        local prot_alive, hum_bldg = 0, 0
        for u = 0, 195 do
            if game.unit_type[u] ~= 0 then
                local own = game.unit_owner[u] or 0
                if own == 0 then prot_alive = prot_alive + 1
                elseif game.unit_type[u] >= 20 and game.unit_type[u] <= 27 then hum_bldg = hum_bldg + 1 end
            end
        end
        if prot_alive == 0 or hum_bldg == 0 then
            self.match_over_sent = true
            local win_team = (prot_alive == 0) and 1 or 0
            game.mp_winner_team = win_team
            self.net:broadcast(Net.encode_msg("OVER", { tostring(win_team) }), true)
            game.state = "gameover"
            game.audio:play_music((win_team == 1) and 8 or 9)
        end
    else
        -- PvP FFA / 2v2: count distinct teams with at least 1 unit or building alive
        local alive_teams = {}
        local count = 0
        local last_team = 1
        for u = 0, 127 do
            if game.unit_type[u] ~= 0 then
                local own = game.unit_owner[u] or 0
                if own >= 1 and own <= 4 then
                    local tm = game.player_team[own] or own
                    if not alive_teams[tm] then
                        alive_teams[tm] = true
                        count = count + 1
                        last_team = tm
                    end
                end
            end
        end
        -- Only trigger victory if there were multiple players/teams and <= 1 remains
        local human_count = 0
        for s = 1, 4 do if game.mp.slots[s].kind == "human" then human_count = human_count + 1 end end
        if human_count >= 2 and count <= 1 then
            self.match_over_sent = true
            game.mp_winner_team = last_team
            self.net:broadcast(Net.encode_msg("OVER", { tostring(last_team) }), true)
            game.state = "gameover"
            local won = (game.player_team[game.local_player] == last_team)
            game.audio:play_music(won and 8 or 9)
        end
    end
end

return M
