-- Lightweight bounded A* pathfinder for Planet X3 (256x128 tile grid).
-- Because even a 1990s tank deserves to know how to drive around a rock.

local M = {}

local abs = math.abs
local DIRS = { {1,0}, {-1,0}, {0,1}, {0,-1} }

--- Compute a path from (sx, sy) to (gx, gy) (or adjacent if stop_adjacent=true).
-- @param sx, sy number Start tile
-- @param gx, gy number Goal tile
-- @param can_enter function(x, y) -> boolean
-- @param stop_adjacent boolean Stop when Chebyshev distance <= 1
-- @param max_nodes number Maximum node expansions (default 450)
-- @return table|nil List of {x, y} steps (excluding start), or nil if no path found
function M.find_path(sx, sy, gx, gy, can_enter, stop_adjacent, max_nodes)
    max_nodes = max_nodes or 450
    if sx == gx and sy == gy then return {} end
    if stop_adjacent and abs(sx - gx) <= 1 and abs(sy - gy) <= 1 then return {} end

    local start_key = sy * 256 + sx
    local goal_key  = gy * 256 + gx

    -- Binary min-heap for open set
    local heap_k = { start_key }
    local heap_f = { abs(gx - sx) + abs(gy - sy) }
    local heap_n = 1

    local g_score = { [start_key] = 0 }
    local came_from = {}
    local closed = {}

    local best_key = start_key
    local best_h = abs(gx - sx) + abs(gy - sy)
    local expanded = 0

    local function heap_push(k, f)
        heap_n = heap_n + 1
        local i = heap_n
        heap_k[i] = k
        heap_f[i] = f
        while i > 1 do
            local p = math.floor(i / 2)
            if heap_f[p] <= heap_f[i] then break end
            heap_k[p], heap_k[i] = heap_k[i], heap_k[p]
            heap_f[p], heap_f[i] = heap_f[i], heap_f[p]
            i = p
        end
    end

    local function heap_pop()
        local top_k = heap_k[1]
        heap_k[1] = heap_k[heap_n]
        heap_f[1] = heap_f[heap_n]
        heap_k[heap_n] = nil
        heap_f[heap_n] = nil
        heap_n = heap_n - 1
        local i = 1
        while true do
            local l = i * 2
            local r = l + 1
            local smallest = i
            if l <= heap_n and heap_f[l] < heap_f[smallest] then smallest = l end
            if r <= heap_n and heap_f[r] < heap_f[smallest] then smallest = r end
            if smallest == i then break end
            heap_k[i], heap_k[smallest] = heap_k[smallest], heap_k[i]
            heap_f[i], heap_f[smallest] = heap_f[smallest], heap_f[i]
            i = smallest
        end
        return top_k
    end

    local found_key = nil

    while heap_n > 0 and expanded < max_nodes do
        local cur = heap_pop()
        if not closed[cur] then
            closed[cur] = true
            expanded = expanded + 1

            local cx = cur % 256
            local cy = math.floor(cur / 256)

            if cur == goal_key or (stop_adjacent and abs(cx - gx) <= 1 and abs(cy - gy) <= 1) then
                found_key = cur
                break
            end

            local cg = g_score[cur]
            for d = 1, 4 do
                local nx = cx + DIRS[d][1]
                local ny = cy + DIRS[d][2]
                if nx >= 0 and nx <= 255 and ny >= 0 and ny <= 127 then
                    local nk = ny * 256 + nx
                    if not closed[nk] then
                        local passable = (nk == goal_key and not stop_adjacent and can_enter(nx, ny))
                                      or (nk ~= goal_key and can_enter(nx, ny))
                        if passable then
                            local ng = cg + 1
                            if not g_score[nk] or ng < g_score[nk] then
                                g_score[nk] = ng
                                came_from[nk] = cur
                                local h = abs(gx - nx) + abs(gy - ny)
                                if h < best_h then
                                    best_h = h
                                    best_key = nk
                                end
                                heap_push(nk, ng + h)
                            end
                        end
                    end
                end
            end
        end
    end

    -- Reconstruct path to goal (or closest reachable node if goal was far/blocked)
    local target = found_key or (best_key ~= start_key and best_key or nil)
    if not target then return nil end

    local rev = {}
    local cur = target
    while cur and cur ~= start_key do
        rev[#rev + 1] = { cur % 256, math.floor(cur / 256) }
        cur = came_from[cur]
    end

    local path = {}
    for i = #rev, 1, -1 do
        path[#path + 1] = rev[i]
    end
    return path
end

return M
