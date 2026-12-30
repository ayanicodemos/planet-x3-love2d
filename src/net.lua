-- Multiplayer networking layer for Planet X3 (LÖVE2D Port).
-- Uses built-in lua-enet (reliable/unreliable UDP) + luasocket (LAN discovery & optional Room ID tracker).
-- Host-Authoritative architecture: zero desyncs, tiny bandwidth, supports 2-4 players!

local ok_enet, enet = pcall(require, "enet")
local ok_sock, socket = pcall(require, "socket")
local ok_http, http = pcall(require, "socket.http")

local M = {}

M.GAME_PORT = 31337
M.LAN_PORT  = 31338

-- Minimal flat-table / primitive serializer (safe, no loadstring, tiny wire format)
local function esc(s)
    return (tostring(s or ""):gsub("\\", "\\\\"):gsub("|", "\\p"):gsub("\n", "\\n"))
end

local function unesc(s)
    return (tostring(s or ""):gsub("\\n", "\n"):gsub("\\p", "|"):gsub("\\\\", "\\"))
end

function M.encode_msg(tag, fields)
    local out = { tag }
    if fields then
        for i = 1, #fields do
            out[#out + 1] = esc(fields[i])
        end
    end
    return table.concat(out, "|")
end

function M.decode_msg(str)
    if not str or #str == 0 then return nil, {} end
    local parts = {}
    local start = 1
    while true do
        local pos = str:find("|", start, true)
        if not pos then
            parts[#parts + 1] = unesc(str:sub(start))
            break
        end
        parts[#parts + 1] = unesc(str:sub(start, pos - 1))
        start = pos + 1
    end
    local tag = table.remove(parts, 1)
    return tag, parts
end

function M.new()
    local self = setmetatable({}, { __index = M })
    self.available = ok_enet
    self.role = "none" -- "none" | "host" | "client"
    self.host = nil
    self.bound_port = M.GAME_PORT
    self.server_peer = nil
    self.peers = {}          -- [peer] = player_id (2..4) on host
    self.pid_to_peer = {}    -- [player_id] = peer on host
    self.lan_sock = nil
    self.lan_bcast_timer = 0
    self.lan_rooms = {}      -- [addr] = { host, players, map, addr, seen }
    self.tracker_url = "http://px3-tracker.ayanicodemos.workers.dev"
    self.last_error = nil
    return self
end

--- Detect this machine's LAN IPv4 address (zero-packet UDP route lookup).
function M.get_local_ipv4()
    if not ok_sock then return "127.0.0.1" end
    local s = socket.udp()
    if not s then return "127.0.0.1" end
    pcall(function() s:setpeername("8.8.8.8", 80) end)
    local ip = nil
    pcall(function() ip = s:getsockname() end)
    pcall(function() s:close() end)
    if ip and ip:match("^%d+%.%d+%.%d+%.%d+$") then
        return ip
    end
    return "127.0.0.1"
end

function M:is_active()
    return self.role == "host" or self.role == "client"
end

function M:close()
    if self.role == "client" and self.server_peer then
        pcall(function() self.server_peer:disconnect_now() end)
    elseif self.role == "host" and self.host then
        for peer, _ in pairs(self.peers) do
            pcall(function() peer:disconnect_now() end)
        end
    end
    if self.host then
        pcall(function() self.host:flush() end)
        pcall(function() self.host:destroy() end)
        self.host = nil
        -- Force immediate socket release on Linux so re-hosting works right away
        collectgarbage("collect")
    end
    self.server_peer = nil
    self.peers = {}
    self.pid_to_peer = {}
    self.role = "none"
    self:stop_lan()
end

-- --- LAN Auto-Discovery (UDP Broadcast on port 31338) ---

function M:start_lan_listener()
    if not ok_sock then return end
    if self.lan_sock then return end
    -- Try ports 31338..31341 so multiple instances on the same PC can all listen simultaneously!
    for p = M.LAN_PORT, M.LAN_PORT + 3 do
        local s = socket.udp()
        if s then
            pcall(function() s:setoption("reuseaddr", true) end)
            pcall(function() s:setoption("broadcast", true) end)
            s:settimeout(0)
            local ok = s:setsockname("0.0.0.0", p)
            if ok then
                self.lan_sock = s
                return
            end
            pcall(function() s:close() end)
        end
    end
end

function M:start_lan_broadcaster()
    if not ok_sock then return end
    if self.lan_sock then return end
    local s = socket.udp()
    if not s then return end
    pcall(function() s:setoption("broadcast", true) end)
    s:settimeout(0)
    self.lan_sock = s
    self.lan_bcast_timer = 0
end

function M:stop_lan()
    if self.lan_sock then
        pcall(function() self.lan_sock:close() end)
        self.lan_sock = nil
    end
    self.lan_rooms = {}
end

function M:poll_lan(dt, host_info)
    if not ok_sock then return {} end
    if not self.lan_sock then
        if self.role == "none" then
            self:start_lan_listener()
        end
        if not self.lan_sock then return {} end
    end

    -- Host broadcasts room beacon every 1.0s to ports 31338..31341 (LAN + localhost)
    if self.role == "host" and host_info then
        self.lan_bcast_timer = self.lan_bcast_timer - dt
        if self.lan_bcast_timer <= 0 then
            self.lan_bcast_timer = 1.0
            local msg = M.encode_msg("PX3LAN", {
                host_info.host_name or "COMMANDER",
                tostring(host_info.players or 1),
                host_info.map_name or "RIVER DIVIDE",
                tostring(self.bound_port or M.GAME_PORT),
                host_info.room_id or "",
            })
            for p = M.LAN_PORT, M.LAN_PORT + 3 do
                pcall(function() self.lan_sock:sendto(msg, "255.255.255.255", p) end)
                pcall(function() self.lan_sock:sendto(msg, "127.0.0.1", p) end)
            end
        end
        return {}
    end

    -- Browser listens for beacons
    local now = love.timer.getTime()
    for _ = 1, 16 do
        local data, ip = self.lan_sock:receivefrom()
        if not data then break end
        local tag, f = M.decode_msg(data)
        if tag == "PX3LAN" and ip then
            local port = tonumber(f[4]) or M.GAME_PORT
            local addr = ip .. ":" .. tostring(port)
            self.lan_rooms[addr] = {
                host = f[1] or "HOST",
                players = tonumber(f[2]) or 1,
                map = f[3] or "MAP",
                room_id = f[5] or "",
                addr = addr,
                seen = now,
            }
        end
    end

    -- Prune stale rooms (> 4s without beacon) and return sorted list
    local list = {}
    for addr, rm in pairs(self.lan_rooms) do
        if now - rm.seen > 4.0 then
            self.lan_rooms[addr] = nil
        else
            list[#list + 1] = rm
        end
    end
    table.sort(list, function(a, b) return a.addr < b.addr end)
    return list
end

-- --- Free Cloudflare Workers Mini-Tracker for 6-digit Internet Room IDs ---

function M:register_room_id(room_id)
    if not self.tracker_url or not ok_http then return false end
    local local_ip = M.get_local_ipv4()
    local url = self.tracker_url .. "/host?id=" .. tostring(room_id)
        .. "&port=" .. tostring(self.bound_port or M.GAME_PORT)
        .. "&local=" .. tostring(local_ip)
    http.TIMEOUT = 3
    local body, code = http.request(url)
    return (code == 200 and body ~= nil), body
end

function M:resolve_room_id(room_id)
    if not self.tracker_url or not ok_http then return nil end
    local url = self.tracker_url .. "/join?id=" .. tostring(room_id)
    http.TIMEOUT = 3
    local body, code = http.request(url)
    if code == 200 and body then
        local clean = body:gsub("%s+", "")
        if clean:find(":", 1, true) then
            return clean
        end
    end
    return nil
end

-- --- ENet Host & Client Lifecycle ---

function M:start_host(port)
    self:close()
    if not ok_enet then
        self.last_error = "LUA-ENET NOT AVAILABLE"
        return false, self.last_error
    end
    local base_port = port or M.GAME_PORT
    local h = nil
    local chosen = nil
    for p = base_port, base_port + 8 do
        local ok, cand = pcall(enet.host_create, "*:" .. tostring(p), 4, 2)
        if ok and cand then
            h = cand
            chosen = p
            break
        end
    end
    if not h then
        self.last_error = "PORTS " .. tostring(base_port) .. "-" .. tostring(base_port + 8) .. " IN USE"
        return false, self.last_error
    end
    self.host = h
    self.bound_port = chosen
    self.role = "host"
    self:start_lan_broadcaster()
    return true
end

function M:connect(target)
    if not ok_enet then
        self.last_error = "LUA-ENET NOT AVAILABLE"
        return false, self.last_error
    end

    local addr = (target or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if #addr == 0 then
        return false, "EMPTY ADDRESS"
    end

    -- Resolve 6-digit Room ID BEFORE closing LAN listener (so lan_rooms is still populated!)
    if addr:match("^%d%d%d%d%d%d$") then
        local found_lan = nil
        for _, rm in pairs(self.lan_rooms) do
            if rm.room_id == addr then
                found_lan = rm.addr
                break
            end
        end
        if found_lan then
            addr = found_lan
        else
            local resolved = self:resolve_room_id(addr)
            if resolved then
                addr = resolved
            else
                return false, "ROOM ID " .. addr .. " NOT FOUND"
            end
        end
    elseif not addr:find(":", 1, true) then
        addr = addr .. ":" .. tostring(M.GAME_PORT)
    end

    self:close()

    local ok, h = pcall(enet.host_create, nil, 1, 2)
    if not ok or not h then
        self.last_error = "FAILED TO INIT ENET CLIENT"
        return false, self.last_error
    end
    local cok, peer = pcall(function() return h:connect(addr, 2) end)
    if not cok or not peer then
        self.last_error = "INVALID ADDRESS: " .. addr
        return false, self.last_error
    end
    self.host = h
    self.server_peer = peer
    self.role = "client"
    return true, addr
end

-- --- Sending Messages ---

function M:send_to_peer(peer, data, reliable)
    if not peer then return end
    local ch = reliable and 0 or 1
    local flag = reliable and "reliable" or "unsequenced"
    pcall(function() peer:send(data, ch, flag) end)
end

function M:broadcast(data, reliable, exclude_peer)
    if self.role ~= "host" then return end
    for peer, _ in pairs(self.peers) do
        if peer ~= exclude_peer then
            self:send_to_peer(peer, data, reliable)
        end
    end
end

function M:send_to_host(data, reliable)
    if self.role ~= "client" or not self.server_peer then return end
    self:send_to_peer(self.server_peer, data, reliable)
end

--- Pump ENet events (non-blocking) and invoke callbacks:
--  callbacks = { on_connect(peer), on_disconnect(peer), on_receive(peer, tag, fields) }
function M:poll(callbacks)
    if not self.host then return end
    for _ = 1, 64 do
        local ok, ev = pcall(function() return self.host:service(0) end)
        if not ok or not ev then break end
        if ev.type == "connect" then
            if callbacks.on_connect then callbacks.on_connect(ev.peer) end
        elseif ev.type == "disconnect" then
            if callbacks.on_disconnect then callbacks.on_disconnect(ev.peer) end
        elseif ev.type == "receive" then
            local tag, fields = M.decode_msg(ev.data)
            if tag and callbacks.on_receive then
                callbacks.on_receive(ev.peer, tag, fields)
            end
        end
    end
end

return M
