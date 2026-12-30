-- Multiplayer networking layer for Planet X3 (LÖVE2D Port).
-- Dual transport:
--   1. Built-in lua-enet (UDP) + luasocket LAN auto-discovery for local network & Direct IP/VPN.
--   2. Pure-Lua RFC 6455 WebSocket Relay over Cloudflare Workers Durable Objects (TCP port 80)
--      for zero-config Internet 6-digit Room IDs that bypass CGNAT & firewalls!

local bit = require("bit")
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift
local ok_enet, enet = pcall(require, "enet")
local ok_sock, socket = pcall(require, "socket")

local M = {}

M.GAME_PORT  = 31337
M.LAN_PORT   = 31338
M.RELAY_HOST = "px3-tracker.ayanicodemos.workers.dev"
M.RELAY_PORT = 80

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

-- =========================================================================
-- Minimal Non-Blocking RFC 6455 WebSocket Client (Pure Lua + luasocket TCP)
-- =========================================================================

local WS = {}
WS.__index = WS

local function random_ws_key()
    local bytes = {}
    for i = 1, 16 do
        bytes[i] = string.char(math.random(0, 255))
    end
    local raw = table.concat(bytes)
    if love and love.data and love.data.encode then
        return love.data.encode("string", "base64", raw)
    end
    return "dGhlIHNhbXBsZSBub25jZQ=="
end

function WS.connect(host, port, path)
    if not ok_sock then return nil, "LUASOCKET UNAVAILABLE" end
    local tcp = socket.tcp()
    if not tcp then return nil, "TCP INIT FAILED" end
    tcp:settimeout(5)
    local ok, err = tcp:connect(host, port)
    if not ok then
        pcall(function() tcp:close() end)
        return nil, "RELAY CONNECT FAILED: " .. tostring(err)
    end
    pcall(function() tcp:setoption("tcp-nodelay", true) end)

    local req = table.concat({
        "GET " .. path .. " HTTP/1.1",
        "Host: " .. host,
        "Upgrade: websocket",
        "Connection: Upgrade",
        "Sec-WebSocket-Key: " .. random_ws_key(),
        "Sec-WebSocket-Version: 13",
        "", "",
    }, "\r\n")
    local sent, serr = tcp:send(req)
    if not sent then
        pcall(function() tcp:close() end)
        return nil, "HANDSHAKE SEND FAILED: " .. tostring(serr)
    end

    -- Read HTTP 101 response headers
    local hdr = ""
    while not hdr:find("\r\n\r\n", 1, true) do
        local chunk, rerr, partial = tcp:receive(1)
        if chunk then
            hdr = hdr .. chunk
        elseif partial and #partial > 0 then
            hdr = hdr .. partial
        else
            pcall(function() tcp:close() end)
            return nil, "HANDSHAKE FAILED: " .. tostring(rerr)
        end
        if #hdr > 4096 then
            pcall(function() tcp:close() end)
            return nil, "BAD HANDSHAKE"
        end
    end
    local status_line = hdr:match("^([^\r\n]+)") or ""
    if not status_line:find("101", 1, true) then
        pcall(function() tcp:close() end)
        return nil, "RELAY REJECTED: " .. status_line
    end

    tcp:settimeout(0) -- Non-blocking for game loop!
    return setmetatable({ tcp = tcp, buf = "", send_buf = "", ping_t = 0, closed = false }, WS)
end

function WS:flush_send()
    if self.closed or not self.tcp or #self.send_buf == 0 then return true end
    local sent, err, last = self.tcp:send(self.send_buf, 1)
    if sent then
        self.send_buf = ""
        return true
    elseif err == "timeout" then
        if last and last > 0 then
            self.send_buf = self.send_buf:sub(last + 1)
        end
        return true
    else
        self:close()
        return false
    end
end

function WS:send_frame(opcode, payload)
    if self.closed or not self.tcp then return false end
    payload = payload or ""
    local n = #payload
    local m1, m2, m3, m4 = math.random(0, 255), math.random(0, 255), math.random(0, 255), math.random(0, 255)
    local mask = { m1, m2, m3, m4 }

    local hdr = { string.char(bor(0x80, opcode)) }
    if n < 126 then
        hdr[#hdr + 1] = string.char(bor(0x80, n))
    elseif n < 65536 then
        hdr[#hdr + 1] = string.char(bor(0x80, 126), band(rshift(n, 8), 0xFF), band(n, 0xFF))
    else
        hdr[#hdr + 1] = string.char(
            bor(0x80, 127), 0, 0, 0, 0,
            band(rshift(n, 24), 0xFF), band(rshift(n, 16), 0xFF),
            band(rshift(n, 8), 0xFF), band(n, 0xFF)
        )
    end
    hdr[#hdr + 1] = string.char(m1, m2, m3, m4)

    local out = {}
    for i = 1, n do
        local b = string.byte(payload, i)
        out[i] = string.char(bxor(b, mask[((i - 1) % 4) + 1]))
    end
    -- Append complete frame to send_buf so a frame is NEVER split/corrupted on TCP timeout!
    self.send_buf = self.send_buf .. table.concat(hdr) .. table.concat(out)
    return self:flush_send()
end

function WS:send(text)
    return self:send_frame(0x01, text)
end

function WS:poll_messages()
    if self.closed or not self.tcp then return {}, true end

    -- Always flush any queued outbound bytes first
    self:flush_send()

    -- Drain available bytes from TCP socket without blocking
    for _ = 1, 16 do
        local data, err, partial = self.tcp:receive(8192)
        if data and #data > 0 then
            self.buf = self.buf .. data
        else
            if partial and #partial > 0 then
                self.buf = self.buf .. partial
            end
            if err == "closed" then
                self.closed = true
                break
            end
            break
        end
    end

    -- Parse complete RFC 6455 frames from buffer
    local msgs = {}
    while #self.buf >= 2 do
        local b1 = string.byte(self.buf, 1)
        local b2 = string.byte(self.buf, 2)
        local opcode = band(b1, 0x0F)
        local masked = band(b2, 0x80) ~= 0
        local plen = band(b2, 0x7F)
        local hdr_len = 2

        if plen == 126 then
            if #self.buf < 4 then break end
            plen = lshift(string.byte(self.buf, 3), 8) + string.byte(self.buf, 4)
            hdr_len = 4
        elseif plen == 127 then
            if #self.buf < 10 then break end
            plen = lshift(string.byte(self.buf, 7), 24)
                 + lshift(string.byte(self.buf, 8), 16)
                 + lshift(string.byte(self.buf, 9), 8)
                 + string.byte(self.buf, 10)
            hdr_len = 10
        end

        local mask_off = hdr_len
        if masked then hdr_len = hdr_len + 4 end
        if #self.buf < hdr_len + plen then break end

        local payload = self.buf:sub(hdr_len + 1, hdr_len + plen)
        if masked and plen > 0 then
            local m = {
                string.byte(self.buf, mask_off + 1),
                string.byte(self.buf, mask_off + 2),
                string.byte(self.buf, mask_off + 3),
                string.byte(self.buf, mask_off + 4),
            }
            local dec = {}
            for i = 1, plen do
                dec[i] = string.char(bxor(string.byte(payload, i), m[((i - 1) % 4) + 1]))
            end
            payload = table.concat(dec)
        end
        self.buf = self.buf:sub(hdr_len + plen + 1)

        if opcode == 0x01 or opcode == 0x02 then
            msgs[#msgs + 1] = payload
        elseif opcode == 0x08 then
            self:close()
            break
        elseif opcode == 0x09 then
            -- Ping -> Pong
            self:send_frame(0x0A, payload)
        end
    end

    return msgs, self.closed
end

function WS:close()
    if not self.closed then
        self.closed = true
        if self.tcp then
            pcall(function() self.tcp:close() end)
            self.tcp = nil
        end
    end
end

-- =========================================================================
-- Unified Net Controller (ENet LAN/Direct IP + Cloudflare WebSocket Relay)
-- =========================================================================

function M.new()
    local self = setmetatable({}, { __index = M })
    self.available = ok_enet or ok_sock
    self.role = "none" -- "none" | "host" | "client"
    self.host = nil
    self.bound_port = M.GAME_PORT
    self.server_peer = nil
    self.peers = {}          -- [peer] = player_id (2..4) on host (both ENet & WS virtual peers!)
    self.pid_to_peer = {}    -- [player_id] = peer on host
    self.ws = nil            -- Cloudflare WebSocket Relay connection (Host or Client)
    self.ws_peers = {}       -- [ws_id] = virtual peer table on Host
    self.ws_connect_fired = false
    self.lan_sock = nil
    self.lan_bcast_timer = 0
    self.lan_rooms = {}
    self.last_error = nil
    return self
end

function M:is_active()
    return self.role == "host" or self.role == "client"
end

function M:close()
    if self.role == "client" and self.server_peer and not self.server_peer._is_ws then
        pcall(function() self.server_peer:disconnect_now() end)
    elseif self.role == "host" and self.host then
        for peer, _ in pairs(self.peers) do
            if not peer._ws_id then
                pcall(function() peer:disconnect_now() end)
            end
        end
    end
    if self.host then
        pcall(function() self.host:flush() end)
        pcall(function() self.host:destroy() end)
        self.host = nil
        collectgarbage("collect")
    end
    if self.ws then
        self.ws:close()
        self.ws = nil
    end
    self.ws_peers = {}
    self.ws_connect_fired = false
    self.server_peer = nil
    self.peers = {}
    self.pid_to_peer = {}
    self.role = "none"
    self:stop_lan()
end

-- --- LAN Auto-Discovery (UDP Broadcast on ports 31338..31341) ---

function M:start_lan_listener()
    if not ok_sock or self.lan_sock then return end
    for p = M.LAN_PORT, M.LAN_PORT + 3 do
        local s = socket.udp()
        if s then
            pcall(function() s:setoption("reuseaddr", true) end)
            pcall(function() s:setoption("broadcast", true) end)
            s:settimeout(0)
            if s:setsockname("0.0.0.0", p) then
                self.lan_sock = s
                return
            end
            pcall(function() s:close() end)
        end
    end
end

function M:start_lan_broadcaster()
    if not ok_sock or self.lan_sock then return end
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
        if self.role == "none" then self:start_lan_listener() end
        if not self.lan_sock then return {} end
    end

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

-- --- Host & Client Lifecycle (ENet LAN + Cloudflare WebSocket Relay) ---

function M:start_host(port)
    self:close()
    if ok_enet then
        local base_port = port or M.GAME_PORT
        for p = base_port, base_port + 8 do
            local ok, cand = pcall(enet.host_create, "*:" .. tostring(p), 4, 2)
            if ok and cand then
                self.host = cand
                self.bound_port = p
                break
            end
        end
    end
    self.role = "host"
    self:start_lan_broadcaster()
    return true
end

--- Open Cloudflare WebSocket Relay tunnel so Internet players can join by 6-digit Room ID!
function M:connect_relay_host(room_id)
    if self.role ~= "host" then return false, "NOT HOST" end
    if self.ws then self.ws:close(); self.ws = nil end
    local ws, err = WS.connect(M.RELAY_HOST, M.RELAY_PORT, "/ws?id=" .. tostring(room_id) .. "&role=host")
    if not ws then
        return false, err
    end
    self.ws = ws
    self.ws_peers = {}
    return true
end

function M:connect(target)
    local addr = (target or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if #addr == 0 then
        return false, "Enter a Room ID or IP address."
    end

    -- 6-digit Room ID: prefer LAN if discovered locally, otherwise connect via online relay
    if addr:match("^%d%d%d%d%d%d$") then
        local found_lan = nil
        for _, rm in pairs(self.lan_rooms) do
            if rm.room_id == addr then
                found_lan = rm.addr
                break
            end
        end
        if found_lan and ok_enet then
            addr = found_lan
        else
            self:close()
            local ws, err = WS.connect(M.RELAY_HOST, M.RELAY_PORT, "/ws?id=" .. addr .. "&role=client")
            if not ws then
                self.last_error = err
                return false, "Could not connect to room " .. addr .. "."
            end
            self.ws = ws
            self.server_peer = { _is_ws = true }
            self.ws_connect_fired = false
            self.role = "client"
            return true, "Room " .. addr
        end
    end

    -- Direct IP / LAN ENet connection
    if not ok_enet then
        return false, "Multiplayer is unavailable in this build."
    end
    if not addr:find(":", 1, true) then
        addr = addr .. ":" .. tostring(M.GAME_PORT)
    end
    self:close()

    local ok, h = pcall(enet.host_create, nil, 1, 2)
    if not ok or not h then
        return false, "Could not start connection."
    end
    local cok, peer = pcall(function() return h:connect(addr, 2) end)
    if not cok or not peer then
        return false, "Invalid Room ID or address."
    end
    self.host = h
    self.server_peer = peer
    self.role = "client"
    return true, addr
end

-- --- Sending Messages ---

function M:send_to_peer(peer, data, reliable)
    if not peer then return end
    if peer._ws_id then
        if self.ws and not self.ws.closed then
            self.ws:send(tostring(peer._ws_id) .. "|" .. data)
        end
        return
    end
    local ch = reliable and 0 or 1
    local flag = reliable and "reliable" or "unsequenced"
    pcall(function() peer:send(data, ch, flag) end)
end

function M:broadcast(data, reliable, exclude_peer)
    if self.role ~= "host" then return end
    local has_ws = false
    for peer, _ in pairs(self.peers) do
        if peer ~= exclude_peer then
            if peer._ws_id then
                has_ws = true
            else
                self:send_to_peer(peer, data, reliable)
            end
        end
    end
    if has_ws and self.ws and not self.ws.closed then
        if exclude_peer and exclude_peer._ws_id then
            for peer, _ in pairs(self.peers) do
                if peer._ws_id and peer ~= exclude_peer then
                    self.ws:send(tostring(peer._ws_id) .. "|" .. data)
                end
            end
        else
            self.ws:send("ALL|" .. data)
        end
    end
end

function M:send_to_host(data, reliable)
    if self.role ~= "client" then return end
    if self.ws and not self.ws.closed then
        self.ws:send(data)
        return
    end
    if self.server_peer and not self.server_peer._is_ws then
        self:send_to_peer(self.server_peer, data, reliable)
    end
end

-- --- Non-Blocking Event Pump (ENet + WebSocket Relay) ---

function M:poll(callbacks)
    -- 1. Pump ENet events (LAN / Direct IP)
    if self.host then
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

    -- 2. Pump Cloudflare WebSocket Relay events
    if self.ws then
        if self.role == "client" and not self.ws_connect_fired then
            self.ws_connect_fired = true
            if callbacks.on_connect then callbacks.on_connect(self.server_peer) end
        end

        local msgs, closed = self.ws:poll_messages()
        for _, raw in ipairs(msgs) do
            if self.role == "host" then
                local kind, rest = raw:match("^([^|]+)|(.*)$")
                if kind == "JOIN" then
                    local wsid = tonumber(rest)
                    if wsid then
                        local vpeer = { _ws_id = wsid, disconnect = function() end }
                        self.ws_peers[wsid] = vpeer
                        if callbacks.on_connect then callbacks.on_connect(vpeer) end
                    end
                elseif kind == "LEAVE" then
                    local wsid = tonumber(rest)
                    local vpeer = wsid and self.ws_peers[wsid]
                    if vpeer then
                        self.ws_peers[wsid] = nil
                        if callbacks.on_disconnect then callbacks.on_disconnect(vpeer) end
                    end
                elseif kind == "MSG" then
                    local wsid_s, payload = rest:match("^([^|]+)|(.*)$")
                    local vpeer = self.ws_peers[tonumber(wsid_s)]
                    if vpeer and payload then
                        local tag, fields = M.decode_msg(payload)
                        if tag and callbacks.on_receive then
                            callbacks.on_receive(vpeer, tag, fields)
                        end
                    end
                end
            elseif self.role == "client" then
                local tag, fields = M.decode_msg(raw)
                if tag and callbacks.on_receive then
                    callbacks.on_receive(self.server_peer, tag, fields)
                end
            end
        end

        if closed then
            if self.role == "client" then
                self.ws = nil
                if callbacks.on_disconnect then callbacks.on_disconnect(self.server_peer) end
            elseif self.role == "host" then
                for _, vpeer in pairs(self.ws_peers) do
                    if callbacks.on_disconnect then callbacks.on_disconnect(vpeer) end
                end
                self.ws_peers = {}
                self.ws = nil
            end
        end
    end
end

return M
