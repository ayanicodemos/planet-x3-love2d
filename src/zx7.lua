-- ZX7 decompressor in LuaJIT.
-- Honestly feels like folding space with a Guild Navigator, except with Elias gamma codes.
-- Original format by Einar Saukas, 8086 version in px3_ose/src/3rdparty/zx7_8086.s.

local bit = require("bit")
local band, bor, lshift, rshift = bit.band, bit.bor, bit.lshift, bit.rshift
local sbyte, schar, tconcat = string.byte, string.char, table.concat
local unpack = unpack or table.unpack

local M = {}

--- Decompress a ZX7 compressed binary string.
-- @param data string Compressed bytes
-- @return string Decompressed bytes
function M.decompress(data)
    local len = #data
    if len == 0 then return "" end

    local out = {}
    local out_n = 0
    local idx = 1
    local bitmask = 0
    local bitval = 0

    local function next_bit()
        bitmask = rshift(bitmask, 1)
        if bitmask == 0 then
            bitmask = 0x80
            bitval = sbyte(data, idx) or 0
            idx = idx + 1
        end
        return band(bitval, bitmask) ~= 0 and 1 or 0
    end

    -- First byte is always a literal
    out_n = out_n + 1
    out[out_n] = sbyte(data, idx)
    idx = idx + 1

    while idx <= len + 1 do
        if next_bit() == 0 then
            -- Literal byte
            if idx > len then break end
            out_n = out_n + 1
            out[out_n] = sbyte(data, idx)
            idx = idx + 1
        else
            -- Sequence: Elias gamma length
            local n = 0
            while next_bit() == 0 do
                n = n + 1
                if n >= 16 then break end
            end
            if n >= 16 then
                -- End marker
                break
            end

            local length = 1
            for _ = 1, n do
                length = bor(lshift(length, 1), next_bit())
            end
            length = length + 1

            -- Offset
            local off = sbyte(data, idx) or 0
            idx = idx + 1
            if band(off, 0x80) ~= 0 then
                off = band(off, 0x7F)
                local extra = 0
                for _ = 1, 4 do
                    extra = bor(lshift(extra, 1), next_bit())
                end
                off = bor(lshift(extra, 7), off) + 128
            end
            off = off + 1

            -- Copy previous bytes (byte-by-byte to support overlapping matches)
            for _ = 1, length do
                local src_pos = out_n - off + 1
                out_n = out_n + 1
                out[out_n] = out[src_pos] or 0
            end
        end
    end

    -- Convert byte array to string in chunks to avoid stack overflow on unpack
    local chunks = {}
    local chunk_n = 0
    local i = 1
    while i <= out_n do
        local j = i + 4095
        if j > out_n then j = out_n end
        chunk_n = chunk_n + 1
        chunks[chunk_n] = schar(unpack(out, i, j))
        i = j + 1
    end
    return tconcat(chunks)
end

return M
