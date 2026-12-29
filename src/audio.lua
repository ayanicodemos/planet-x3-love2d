-- PC Speaker Audio & Music Synthesizer for Planet X3 LÖVE2D Port
-- Decodes shiru8bit's SOUNDS.BIN and S_*.BIN stream format (see src/audio/soundsys.s)
-- and synthesizes square waves via LÖVE SoundData.

local assets = require("src.assets")
local sbyte = string.byte

local M = {}

local SAMPLE_RATE = 22050
local TICK_HZ = 72.8077
local SAMPLES_PER_TICK = math.floor(SAMPLE_RATE / TICK_HZ)
local PIT_CLOCK = 1193182.0

local TRACK_FILES = {
    [0] = "S_MENU.BIN",
    [1] = "S_MUS01.BIN",
    [2] = "S_MUS02.BIN",
    [3] = "S_MUS03.BIN",
    [4] = "S_MUS04.BIN",
    [5] = "S_MUS05.BIN",
    [6] = "S_MUS06.BIN",
    [7] = "S_MUS07.BIN",
    [8] = "S_WIN.BIN",
    [9] = "S_LOSE.BIN",
}

local function read_u16(data, pos)
    local lo = sbyte(data, pos) or 0
    local hi = sbyte(data, pos + 1) or 0
    return lo + hi * 256
end

--- Decode a single PC Speaker stream into an array of {period, vol} frames (at 72.8 Hz).
local function decode_stream(data, start_off, max_frames)
    local frames = {}
    local nframes = 0
    local ptr = start_off + 1 -- 1-indexed
    local ret_ptr = 0
    local prev_ref = 0
    local pitch = 0
    local vol = 0
    local dlen = #data

    while ptr >= 1 and ptr <= dlen and nframes < max_frames do
        local op = sbyte(data, ptr)
        ptr = ptr + 1

        if op == 0xFF then
            break
        elseif op == 0xFE then
            -- loop start marker (ignore during linear render)
        elseif op == 0xFC then
            if ret_ptr ~= 0 then
                ptr = ret_ptr
                ret_ptr = 0
            end
        elseif op == 0xFD then
            local target = read_u16(data, ptr)
            ptr = ptr + 2
            ret_ptr = ptr
            prev_ref = target + 1
            ptr = prev_ref
        elseif op == 0xD3 then
            local back = sbyte(data, ptr) or 1
            ptr = ptr + 1
            ret_ptr = ptr
            prev_ref = ptr - 2 - back
            ptr = prev_ref
        elseif op == 0xD7 then
            if prev_ref ~= 0 then
                ret_ptr = ptr
                ptr = prev_ref
            end
        elseif op >= 0xC0 and op <= 0xCF then
            vol = op - 0xC0
        elseif op == 0xD0 then
            local lo = sbyte(data, ptr) or 0
            ptr = ptr + 1
            pitch = math.floor(pitch / 256) * 256 + lo
            vol = 15
        elseif op == 0xD1 then
            local hi = sbyte(data, ptr) or 0
            ptr = ptr + 1
            pitch = (pitch % 256) + hi * 256
            vol = 15
        elseif op == 0xD2 then
            pitch = read_u16(data, ptr)
            ptr = ptr + 2
            vol = 15
        elseif op == 0xD4 or op == 0xD5 then
            ptr = ptr + 1
        elseif op == 0xD6 then
            ptr = ptr + 2
        elseif op >= 0xD8 and op <= 0xFB then
            ptr = ptr + 1
        elseif op >= 0x01 and op <= 0xBF then
            for _ = 1, op do
                nframes = nframes + 1
                frames[nframes] = { pitch, vol }
                if nframes >= max_frames then break end
            end
        end
    end

    return frames
end

--- Synthesize frames (list of {period, vol}) into a LÖVE Source.
local function frames_to_source(frames, gain, looping)
    local nframes = #frames
    if nframes == 0 then return nil end
    local total_samples = nframes * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, 1)
    local phase = 0
    local sample_idx = 0

    for f = 1, nframes do
        local fr = frames[f]
        local period = fr[1]
        local vol = fr[2]
        local freq = (period > 20 and vol > 0) and (PIT_CLOCK / period) or 0
        if freq > 9000 then freq = 0 end
        local amp = (freq > 0) and (gain * (vol / 15)) or 0
        local step = freq / SAMPLE_RATE

        for _ = 1, SAMPLES_PER_TICK do
            if amp > 0 then
                phase = phase + step
                if phase >= 1.0 then phase = phase - math.floor(phase) end
                sd:setSample(sample_idx, phase < 0.5 and amp or -amp)
            else
                sd:setSample(sample_idx, 0)
            end
            sample_idx = sample_idx + 1
        end
    end

    local src = love.audio.newSource(sd, "static")
    if looping then src:setLooping(true) end
    return src
end

--- Synthesize multi-channel PC Speaker song (arpeggiating active channels per tick like soundsys.s).
local function render_song_source(raw, gain)
    if not raw or #raw < 4 then return nil end
    local num_ch = sbyte(raw, 2) or 0
    if num_ch <= 0 or num_ch > 6 then return nil end

    local ch_frames = {}
    local max_len = 0
    for c = 1, num_ch do
        local off = read_u16(raw, 3 + (c - 1) * 2)
        local fr = decode_stream(raw, off, 72 * 45) -- up to 45s per loop
        ch_frames[c] = fr
        if #fr > max_len then max_len = #fr end
    end
    if max_len == 0 then return nil end

    -- Mix channels softly (gives a pleasant polyphonic square-wave rendition of the PC Speaker score)
    local total_samples = max_len * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, 1)
    local phases = {}
    for c = 1, num_ch do phases[c] = 0 end

    local ch_gain = gain / math.max(1, num_ch)
    local sample_idx = 0
    for f = 1, max_len do
        local steps = {}
        local amps = {}
        for c = 1, num_ch do
            local fr = ch_frames[c][f]
            if fr and fr[1] > 20 and fr[2] > 0 then
                local freq = PIT_CLOCK / fr[1]
                if freq <= 8000 then
                    steps[c] = freq / SAMPLE_RATE
                    amps[c] = ch_gain * (fr[2] / 15)
                else
                    steps[c] = 0; amps[c] = 0
                end
            else
                steps[c] = 0; amps[c] = 0
            end
        end

        for _ = 1, SAMPLES_PER_TICK do
            local s = 0
            for c = 1, num_ch do
                if amps[c] > 0 then
                    local p = phases[c] + steps[c]
                    if p >= 1.0 then p = p - math.floor(p) end
                    phases[c] = p
                    s = s + (p < 0.5 and amps[c] or -amps[c])
                end
            end
            sd:setSample(sample_idx, s)
            sample_idx = sample_idx + 1
        end
    end

    local src = love.audio.newSource(sd, "static")
    src:setLooping(true)
    return src
end

function M.new()
    local self = setmetatable({}, { __index = M })
    self.music_on = true
    self.sfx_on = true
    self.sfx_sources = {}
    self.music_cache = {}
    self.current_music = nil
    self.current_track = -1

    -- Load and pre-synthesize all sound effects from SOUNDS.BIN
    local ok, raw = pcall(assets.load_raw_zx7, "SOUNDS.BIN")
    if ok and raw and #raw >= 4 then
        local count = sbyte(raw, 2) or 0
        for i = 0, count - 1 do
            local off = read_u16(raw, 3 + i * 2)
            local fr = decode_stream(raw, off, 250)
            local src = frames_to_source(fr, 0.22, false)
            if src then
                self.sfx_sources[i] = src
            end
        end
    end

    return self
end

function M:play_sfx(id)
    if not self.sfx_on then return end
    local src = self.sfx_sources[id]
    if src then
        src:stop()
        src:play()
    end
end

function M:play_music(track_id)
    self.current_track = track_id
    if self.current_music then
        self.current_music:stop()
        self.current_music = nil
    end
    if not self.music_on then return end

    local fname = TRACK_FILES[track_id]
    if not fname then return end

    local src = self.music_cache[track_id]
    if src == nil then
        local ok, raw = pcall(assets.load_raw_zx7, fname)
        if ok and raw then
            src = render_song_source(raw, 0.14) or false
        else
            src = false
        end
        self.music_cache[track_id] = src
    end

    if src then
        self.current_music = src
        src:setLooping(track_id ~= 8 and track_id ~= 9)
        src:stop()
        src:play()
    end
end

function M:stop_music()
    if self.current_music then
        self.current_music:stop()
    end
end

function M:set_music_on(on)
    self.music_on = on
    if on then
        if self.current_track >= 0 then
            self:play_music(self.current_track)
        end
    else
        self:stop_music()
    end
end

return M
