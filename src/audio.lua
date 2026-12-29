-- Audio & Music Synthesizer for Planet X3 LÖVE2D Port
-- Supports:
--   1. AdLib / OPL2 (YM3812) 6-channel 2-operator FM synthesis (A_*.BIN) [Primary]
--   2. PC Speaker square-wave synthesis (S_*.BIN) [Fallback] + PC Speaker SFX (SOUNDS.BIN)
-- Stream format & OPL2 register mapping ported from px3_ose/src/audio/soundsys.s (shiru8bit).

local bit = require("bit")
local band, rshift = bit.band, bit.rshift
local assets = require("src.assets")
local sbyte = string.byte
local sin, floor, abs, pi = math.sin, math.floor, math.abs, math.pi

local M = {}

local SAMPLE_RATE = 22050
local TICK_HZ = 72.8077
local SAMPLES_PER_TICK = floor(SAMPLE_RATE / TICK_HZ)
local PIT_CLOCK = 1193182.0
local OPL_CLOCK = 49716.0

local ADLIB_TRACK_FILES = {
    [0] = "A_MENU.BIN",
    [1] = "A_MUS01.BIN",
    [2] = "A_MUS02.BIN",
    [3] = "A_MUS03.BIN",
    [4] = "A_MUS04.BIN",
    [5] = "A_MUS05.BIN",
    [6] = "A_MUS06.BIN",
    [7] = "A_MUS07.BIN",
    [8] = "A_WIN.BIN",
    [9] = "A_LOSE.BIN",
}

local SPEAKER_TRACK_FILES = {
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

-- OPL2 frequency multiplier table (bits 0..3 of register 0x20/0x23)
local OPL_MULT = {
    [0]=0.5, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 10, 12, 12, 15, 15
}

-- shiru8bit's 0..15 volume -> OPL2 Total Level (0..63) table from soundsys.s
local ADLIB_VOL_TL = {
    [0]=63, 48, 40, 34, 30, 27, 24, 22, 19, 16, 14, 11, 8, 6, 3, 0
}

-- Precompute OPL2 Total Level (0..63) -> linear amplitude (0.75 dB per step)
local OPL_TL_GAIN = {}
for tl = 0, 63 do
    if tl >= 63 then
        OPL_TL_GAIN[tl] = 0.0
    else
        OPL_TL_GAIN[tl] = 10 ^ (-0.75 * tl / 20.0)
    end
end

-- Precompute OPL2 Feedback (0..7) scaling factors (in radians)
local OPL_FB_SCALE = {
    [0] = 0.0,
    [1] = pi / 16,
    [2] = pi / 8,
    [3] = pi / 4,
    [4] = pi / 2,
    [5] = pi,
    [6] = pi * 2,
    [7] = pi * 4,
}

-- Precompute 4 OPL2 waveforms (1024-entry lookup tables for fast synthesis)
-- 0 = full sine, 1 = half-sine, 2 = abs-sine, 3 = quarter-sine (pulse-sine)
local WAVE_SIZE = 1024
local WAVE_MASK = WAVE_SIZE - 1
local OPL_WAVES = { [0] = {}, [1] = {}, [2] = {}, [3] = {} }
for i = 0, WAVE_SIZE - 1 do
    local p = i / WAVE_SIZE
    local s = sin(2.0 * pi * p)
    OPL_WAVES[0][i] = s
    OPL_WAVES[1][i] = (p < 0.5) and s or 0.0
    OPL_WAVES[2][i] = abs(s)
    OPL_WAVES[3][i] = (p < 0.25 or (p >= 0.5 and p < 0.75)) and abs(s) or 0.0
end

local function read_u16(data, pos)
    local lo = sbyte(data, pos) or 0
    local hi = sbyte(data, pos + 1) or 0
    return lo + hi * 256
end

-- =========================================================================
-- PC SPEAKER STREAM DECODER (SFX + Fallback Music)
-- =========================================================================

local function decode_speaker_stream(data, start_off, max_frames)
    local frames = {}
    local nframes = 0
    local ptr = start_off + 1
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
            -- loop marker
        elseif op == 0xFC then
            if ret_ptr ~= 0 then ptr = ret_ptr; ret_ptr = 0 end
        elseif op == 0xFD then
            local target = read_u16(data, ptr); ptr = ptr + 2
            ret_ptr = ptr; prev_ref = target + 1; ptr = prev_ref
        elseif op == 0xD3 then
            local back = sbyte(data, ptr) or 1; ptr = ptr + 1
            ret_ptr = ptr; prev_ref = ptr - 2 - back; ptr = prev_ref
        elseif op == 0xD7 then
            if prev_ref ~= 0 then ret_ptr = ptr; ptr = prev_ref end
        elseif op >= 0xC0 and op <= 0xCF then
            vol = op - 0xC0
        elseif op == 0xD0 then
            local lo = sbyte(data, ptr) or 0; ptr = ptr + 1
            pitch = floor(pitch / 256) * 256 + lo; vol = 15
        elseif op == 0xD1 then
            local hi = sbyte(data, ptr) or 0; ptr = ptr + 1
            pitch = (pitch % 256) + hi * 256; vol = 15
        elseif op == 0xD2 then
            pitch = read_u16(data, ptr); ptr = ptr + 2; vol = 15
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

local function speaker_frames_to_source(frames, gain, looping)
    local nframes = #frames
    if nframes == 0 then return nil end
    local total_samples = nframes * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, 1)
    local phase = 0
    local sample_idx = 0

    for f = 1, nframes do
        local fr = frames[f]
        local period, vol = fr[1], fr[2]
        local freq = (period > 20 and vol > 0) and (PIT_CLOCK / period) or 0
        if freq > 9000 then freq = 0 end
        local amp = (freq > 0) and (gain * (vol / 15)) or 0
        local step = freq / SAMPLE_RATE

        for _ = 1, SAMPLES_PER_TICK do
            if amp > 0 then
                phase = phase + step
                if phase >= 1.0 then phase = phase - floor(phase) end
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

-- =========================================================================
-- ADLIB / OPL2 6-CHANNEL FM SYNTHESIZER (A_*.BIN)
-- =========================================================================

local function render_adlib_song(raw, master_gain)
    if not raw or #raw < 4 then return nil end
    local num_ch = sbyte(raw, 2) or 0
    if num_ch <= 0 or num_ch > 6 then return nil end

    local dlen = #raw
    local max_frames = floor(TICK_HZ * 90) -- up to 90s per track

    -- Shared virtual register array (36 bytes = 6 channels x 6 regs, $d8..$fb)
    local vregs = {}
    for i = 0, 35 do vregs[i] = 0 end

    -- Per-channel stream & synthesizer state
    local chs = {}
    for c = 1, num_ch do
        local off = read_u16(raw, 3 + (c - 1) * 2)
        chs[c] = {
            ptr = off + 1,
            ret_ptr = 0,
            prev_ref = 0,
            wait = 0,
            done = false,
            vol = 0,
            pitch2 = 0, -- OPL2 F-num + Block + KeyOn
            mod_phase = 0.0,
            car_phase = 0.0,
            fb1 = 0.0,
            fb2 = 0.0,
            env = 0.0,  -- smooth amplitude envelope to avoid clicks
        }
    end

    -- Step all 6 streams together frame-by-frame (because $d8..$fb writes to shared vregs)
    local frame_snapshots = {}
    local nframes = 0

    while nframes < max_frames do
        local any_active = false
        for c = 1, num_ch do
            local ch = chs[c]
            if not ch.done then
                if ch.wait > 0 then
                    ch.wait = ch.wait - 1
                    any_active = true
                else
                    while ch.ptr >= 1 and ch.ptr <= dlen do
                        local op = sbyte(raw, ch.ptr)
                        ch.ptr = ch.ptr + 1
                        if op == 0xFF then
                            ch.done = true
                            break
                        elseif op == 0xFE then
                            -- loop start
                        elseif op == 0xFC then
                            if ch.ret_ptr ~= 0 then ch.ptr = ch.ret_ptr; ch.ret_ptr = 0 end
                        elseif op == 0xFD then
                            local target = read_u16(raw, ch.ptr); ch.ptr = ch.ptr + 2
                            ch.ret_ptr = ch.ptr; ch.prev_ref = target + 1; ch.ptr = ch.prev_ref
                        elseif op == 0xD3 then
                            local back = sbyte(raw, ch.ptr) or 1; ch.ptr = ch.ptr + 1
                            ch.ret_ptr = ch.ptr; ch.prev_ref = ch.ptr - 2 - back; ch.ptr = ch.prev_ref
                        elseif op == 0xD7 then
                            if ch.prev_ref ~= 0 then ch.ret_ptr = ch.ptr; ch.ptr = ch.prev_ref end
                        elseif op >= 0xC0 and op <= 0xCF then
                            ch.vol = op - 0xC0
                        elseif op == 0xD0 or op == 0xD1 then
                            ch.ptr = ch.ptr + 1; ch.vol = 15
                        elseif op == 0xD2 then
                            ch.ptr = ch.ptr + 2; ch.vol = 15
                        elseif op == 0xD4 then
                            local lo = sbyte(raw, ch.ptr) or 0; ch.ptr = ch.ptr + 1
                            ch.pitch2 = floor(ch.pitch2 / 256) * 256 + lo
                        elseif op == 0xD5 then
                            local hi = sbyte(raw, ch.ptr) or 0; ch.ptr = ch.ptr + 1
                            ch.pitch2 = (ch.pitch2 % 256) + hi * 256
                        elseif op == 0xD6 then
                            ch.pitch2 = read_u16(raw, ch.ptr); ch.ptr = ch.ptr + 2
                        elseif op >= 0xD8 and op <= 0xFB then
                            local val = sbyte(raw, ch.ptr) or 0; ch.ptr = ch.ptr + 1
                            vregs[op - 0xD8] = val
                        elseif op >= 0x01 and op <= 0xBF then
                            ch.wait = op - 1
                            any_active = true
                            break
                        end
                    end
                end
            end
        end

        if not any_active then break end

        -- Snapshot channel parameters for this 72.8 Hz tick
        nframes = nframes + 1
        local snap = {}
        for c = 1, num_ch do
            local ch = chs[c]
            local rb = (c - 1) * 6
            snap[c] = {
                ch.vol,
                ch.pitch2,
                vregs[rb],     -- mod mult
                vregs[rb + 1], -- car mult
                vregs[rb + 2], -- mod TL
                vregs[rb + 3], -- feedback + algo
                vregs[rb + 4], -- mod wave
                vregs[rb + 5], -- car wave
            }
        end
        frame_snapshots[nframes] = snap
    end

    if nframes == 0 then return nil end

    -- Synthesize PCM samples
    local total_samples = nframes * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, 1)
    local sample_idx = 0
    local scale_ch = master_gain / 3.2
    local inv_sr = 1.0 / SAMPLE_RATE
    local rad_to_idx = WAVE_SIZE / (2.0 * pi)

    for f = 1, nframes do
        local snap = frame_snapshots[f]
        -- Precompute per-channel constants for this tick
        local c_freq = {}
        local c_mstep = {}
        local c_cstep = {}
        local c_mgain = {}
        local c_target_gain = {}
        local c_fb = {}
        local c_additive = {}
        local c_mwave = {}
        local c_cwave = {}

        for c = 1, num_ch do
            local st = snap[c]
            local vol = st[1]
            local p2 = st[2]
            local fnum = band(p2, 0x03FF)
            local block = band(rshift(p2, 10), 0x07)
            local keyon = band(p2, 0x2000) ~= 0

            if vol > 0 and fnum > 0 then
                local freq = fnum * OPL_CLOCK / (2 ^ (20 - block))
                local mmult = OPL_MULT[band(st[3], 0x0F)]
                local cmult = OPL_MULT[band(st[4], 0x0F)]
                local mtl = band(st[5], 0x3F)
                local fb_idx = band(rshift(st[6], 1), 0x07)
                local additive = band(st[6], 0x01) == 1

                c_freq[c] = freq
                c_mstep[c] = freq * mmult * inv_sr * WAVE_SIZE
                c_cstep[c] = freq * cmult * inv_sr * WAVE_SIZE
                c_mgain[c] = OPL_TL_GAIN[mtl] * (additive and 1.0 or (4.0 * pi))
                c_target_gain[c] = keyon and OPL_TL_GAIN[ADLIB_VOL_TL[vol]] or (OPL_TL_GAIN[ADLIB_VOL_TL[vol]] * 0.5)
                c_fb[c] = OPL_FB_SCALE[fb_idx]
                c_additive[c] = additive
                c_mwave[c] = OPL_WAVES[band(st[7], 0x03)]
                c_cwave[c] = OPL_WAVES[band(st[8], 0x03)]
            else
                c_freq[c] = 0
                c_target_gain[c] = 0
            end
        end

        for _ = 1, SAMPLES_PER_TICK do
            local mix = 0.0
            for c = 1, num_ch do
                local ch = chs[c]
                local tgt = c_target_gain[c]
                -- Fast smooth envelope (matches OPL2 AR=14 / RR=14 without clicks)
                ch.env = ch.env + (tgt - ch.env) * (tgt > ch.env and 0.12 or 0.06)

                if ch.env > 0.0005 and c_freq[c] > 0 then
                    local mw = c_mwave[c]
                    local cw = c_cwave[c]

                    -- Operator 1 (Modulator with self-feedback)
                    local mp = ch.mod_phase + c_mstep[c]
                    if mp >= WAVE_SIZE then mp = mp - WAVE_SIZE end
                    ch.mod_phase = mp

                    local fb_mod = c_fb[c] * 0.5 * (ch.fb1 + ch.fb2) * rad_to_idx
                    local midx = band(floor(mp + fb_mod), WAVE_MASK)
                    local mod_out = mw[midx]
                    ch.fb2 = ch.fb1
                    ch.fb1 = mod_out

                    -- Operator 2 (Carrier)
                    local cp = ch.car_phase + c_cstep[c]
                    if cp >= WAVE_SIZE then cp = cp - WAVE_SIZE end
                    ch.car_phase = cp

                    local out
                    if c_additive[c] then
                        local cidx = band(floor(cp), WAVE_MASK)
                        out = (cw[cidx] + mod_out * c_mgain[c]) * 0.5 * ch.env
                    else
                        local cidx = band(floor(cp + mod_out * c_mgain[c] * rad_to_idx), WAVE_MASK)
                        out = cw[cidx] * ch.env
                    end
                    mix = mix + out
                end
            end

            local sample = mix * scale_ch
            if sample > 0.95 then sample = 0.95 elseif sample < -0.95 then sample = -0.95 end
            sd:setSample(sample_idx, sample)
            sample_idx = sample_idx + 1
        end
    end

    local src = love.audio.newSource(sd, "static")
    src:setLooping(true)
    return src
end

-- =========================================================================
-- PC SPEAKER FALLBACK MUSIC SYNTHESIZER (S_*.BIN)
-- =========================================================================

local function render_speaker_song(raw, gain)
    if not raw or #raw < 4 then return nil end
    local num_ch = sbyte(raw, 2) or 0
    if num_ch <= 0 or num_ch > 6 then return nil end

    local ch_frames = {}
    local max_len = 0
    for c = 1, num_ch do
        local off = read_u16(raw, 3 + (c - 1) * 2)
        local fr = decode_speaker_stream(raw, off, 72 * 45)
        ch_frames[c] = fr
        if #fr > max_len then max_len = #fr end
    end
    if max_len == 0 then return nil end

    local total_samples = max_len * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, 1)
    local phases = {}
    for c = 1, num_ch do phases[c] = 0 end

    local ch_gain = gain / math.max(1, num_ch)
    local sample_idx = 0
    for f = 1, max_len do
        local steps, amps = {}, {}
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
                    if p >= 1.0 then p = p - floor(p) end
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

-- =========================================================================
-- PUBLIC INTERFACE
-- =========================================================================

function M.new()
    local self = setmetatable({}, { __index = M })
    self.music_on = true
    self.sfx_on = true
    self.sfx_sources = {}
    self.music_cache = {}
    self.current_music = nil
    self.current_track = -1

    -- Pre-synthesize all sound effects from SOUNDS.BIN
    local ok, raw = pcall(assets.load_raw_zx7, "SOUNDS.BIN")
    if ok and raw and #raw >= 4 then
        local count = sbyte(raw, 2) or 0
        for i = 0, count - 1 do
            local off = read_u16(raw, 3 + i * 2)
            local fr = decode_speaker_stream(raw, off, 250)
            local src = speaker_frames_to_source(fr, 0.22, false)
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

    local src = self.music_cache[track_id]
    if src == nil then
        -- Prefer AdLib / OPL2 (A_*.BIN), fallback to PC Speaker (S_*.BIN)
        local adlib_fn = ADLIB_TRACK_FILES[track_id]
        if adlib_fn then
            local ok, raw = pcall(assets.load_raw_zx7, adlib_fn)
            if ok and raw then
                src = render_adlib_song(raw, 0.45)
            end
        end
        if not src then
            local spk_fn = SPEAKER_TRACK_FILES[track_id]
            if spk_fn then
                local ok, raw = pcall(assets.load_raw_zx7, spk_fn)
                if ok and raw then
                    src = render_speaker_song(raw, 0.14)
                end
            end
        end
        self.music_cache[track_id] = src or false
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
