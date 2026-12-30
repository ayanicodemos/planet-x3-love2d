-- Audio & music synth for Planet X3.
-- Supports 5 live-selectable modes:
--   WIN95   : Sound Blaster 16 / OPL3-style stereo FM with 4-op detune & warm DAC filter (A_*.BIN)
--   MSX     : MoonSound / OPL4-style stereo FM with harmonic shimmer & spatial reverb (A_*.BIN)
--   ADLIB   : Authentic mono OPL2 YM3812 FM (A_*.BIN)
--   TANDY   : 4-channel SN76489 PSG (3 square + 1 LFSR noise, T_*.BIN)
--   SPEAKER : Classic 1-bit PC Speaker (S_*.BIN + SOUNDS.BIN)
-- Remember: in space no one can hear you scream, unless you pick PC Speaker at max volume.
-- Format ported from shiru8bit's soundsys.s in px3_ose.

local bit = require("bit")
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift
local assets = require("src.assets")
local sbyte = string.byte
local sin, floor, abs, pi = math.sin, math.floor, math.abs, math.pi

local M = {}

local SAMPLE_RATE = 22050
local TICK_HZ = 72.8077
local SAMPLES_PER_TICK = floor(SAMPLE_RATE / TICK_HZ)
local PIT_CLOCK = 1193182.0
local OPL_CLOCK = 49716.0
local PSG_CLOCK = 3579545.0

M.MODES = { "win95", "msx", "adlib", "tandy", "speaker" }
M.MODE_LABELS = {
    win95   = "WIN95  ",
    msx     = "MSX    ",
    adlib   = "ADLIB  ",
    tandy   = "TANDY  ",
    speaker = "SPEAKER",
}

local TRACK_SUFFIXES = {
    [0] = "_MENU.BIN",
    [1] = "_MUS01.BIN",
    [2] = "_MUS02.BIN",
    [3] = "_MUS03.BIN",
    [4] = "_MUS04.BIN",
    [5] = "_MUS05.BIN",
    [6] = "_MUS06.BIN",
    [7] = "_MUS07.BIN",
    [8] = "_WIN.BIN",
    [9] = "_LOSE.BIN",
}

local MODE_PREFIX = {
    win95   = "A",
    msx     = "A",
    adlib   = "A",
    tandy   = "T",
    speaker = "S",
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
    OPL_TL_GAIN[tl] = (tl >= 63) and 0.0 or (10 ^ (-0.75 * tl / 20.0))
end

-- Precompute SN76489 attenuation (0..15: 0=max, 15=off, 2 dB per step)
local PSG_VOL_GAIN = {}
for a = 0, 15 do
    PSG_VOL_GAIN[a] = (a >= 15) and 0.0 or (10 ^ (-2.0 * a / 20.0))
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

-- Precompute 4 OPL2 waveforms (1024-entry lookup tables)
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

-- PC Speaker stream decoder (beep boop R2-D2 energy)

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

-- Shared OPL2/FM stream parser (used by ADLIB, WIN95, and MSX modes)

local function parse_adlib_snapshots(raw)
    if not raw or #raw < 4 then return nil, 0 end
    local num_ch = sbyte(raw, 2) or 0
    if num_ch <= 0 or num_ch > 6 then return nil, 0 end

    local dlen = #raw
    local max_frames = floor(TICK_HZ * 90)
    local vregs = {}
    for i = 0, 35 do vregs[i] = 0 end

    local chs = {}
    for c = 1, num_ch do
        local off = read_u16(raw, 3 + (c - 1) * 2)
        chs[c] = {
            ptr = off + 1, ret_ptr = 0, prev_ref = 0,
            wait = 0, done = false, vol = 0, pitch2 = 0,
        }
    end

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
                            ch.done = true; break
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
                            ch.wait = op - 1; any_active = true; break
                        end
                    end
                end
            end
        end

        if not any_active then break end
        nframes = nframes + 1
        local snap = {}
        for c = 1, num_ch do
            local ch = chs[c]
            local rb = (c - 1) * 6
            snap[c] = {
                ch.vol, ch.pitch2,
                vregs[rb], vregs[rb + 1], vregs[rb + 2],
                vregs[rb + 3], vregs[rb + 4], vregs[rb + 5],
            }
        end
        frame_snapshots[nframes] = snap
    end

    return frame_snapshots, num_ch
end

-- AdLib / OPL2 mono, WIN95 (SB16 OPL3 Stereo), and MSX (MoonSound OPL4-style Stereo)

local PAN_WIN95 = { 0.0, -0.45, 0.45, -0.25, 0.25, 0.0 }
local PAN_MSX   = { 0.0, -0.60, 0.60, -0.35, 0.35, 0.0 }

local function render_fm_song(raw, master_gain, profile)
    local frame_snapshots, num_ch = parse_adlib_snapshots(raw)
    if not frame_snapshots or #frame_snapshots == 0 then return nil end

    local nframes = #frame_snapshots
    local is_stereo = (profile == "win95" or profile == "msx")
    local is_win95  = (profile == "win95")
    local is_msx    = (profile == "msx")

    local total_samples = nframes * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, is_stereo and 2 or 1)
    local scale_ch = master_gain / 3.2
    local inv_sr = 1.0 / SAMPLE_RATE
    local rad_to_idx = WAVE_SIZE / (2.0 * pi)
    local sine_wave = OPL_WAVES[0]

    local chs = {}
    for c = 1, num_ch do
        local pan = is_msx and (PAN_MSX[c] or 0) or (is_win95 and (PAN_WIN95[c] or 0) or 0)
        chs[c] = {
            mod_phase = 0.0, car_phase = 0.0,
            detune_phase = 0.0, harm_phase = 0.0,
            fb1 = 0.0, fb2 = 0.0, env = 0.0,
            pan_l = (1.0 - pan) * 0.5,
            pan_r = (1.0 + pan) * 0.5,
        }
    end

    -- SB16 analog output low-pass state (WIN95)
    local lp_l, lp_r = 0.0, 0.0

    -- Short spatial stereo reverb delay lines (MSX / MoonSound vibe)
    local del_l_len, del_r_len = 926, 1477 -- ~42ms & ~67ms at 22050 Hz
    local del_l, del_r = {}, {}
    local del_li, del_ri = 0, 0
    if is_msx then
        for i = 0, del_l_len - 1 do del_l[i] = 0.0 end
        for i = 0, del_r_len - 1 do del_r[i] = 0.0 end
    end

    local sample_idx = 0

    for f = 1, nframes do
        local snap = frame_snapshots[f]
        local c_freq, c_mstep, c_cstep, c_dstep, c_hstep, c_mgain = {}, {}, {}, {}, {}, {}
        local c_target_gain, c_fb, c_additive, c_mwave, c_cwave = {}, {}, {}, {}, {}

        for c = 1, num_ch do
            local st = snap[c]
            local vol, p2 = st[1], st[2]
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
                c_dstep[c] = c_cstep[c] * 1.0028 -- OPL3 4-op style gentle chorus detune
                -- MSX harmonic layer: sub-octave punch on bass, crystalline 2x shimmer on leads
                c_hstep[c] = (freq < 180) and (freq * 0.5 * inv_sr * WAVE_SIZE) or (freq * 2.0 * inv_sr * WAVE_SIZE)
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
            local mix_l, mix_r = 0.0, 0.0
            for c = 1, num_ch do
                local ch = chs[c]
                local tgt = c_target_gain[c]
                ch.env = ch.env + (tgt - ch.env) * (tgt > ch.env and 0.12 or 0.06)

                if ch.env > 0.0005 and c_freq[c] > 0 then
                    local mw, cw = c_mwave[c], c_cwave[c]
                    local mp = ch.mod_phase + c_mstep[c]
                    if mp >= WAVE_SIZE then mp = mp - WAVE_SIZE end
                    ch.mod_phase = mp

                    local fb_mod = c_fb[c] * 0.5 * (ch.fb1 + ch.fb2) * rad_to_idx
                    local midx = band(floor(mp + fb_mod), WAVE_MASK)
                    local mod_out = mw[midx]
                    ch.fb2 = ch.fb1
                    ch.fb1 = mod_out

                    local cp = ch.car_phase + c_cstep[c]
                    if cp >= WAVE_SIZE then cp = cp - WAVE_SIZE end
                    ch.car_phase = cp

                    local out
                    if c_additive[c] then
                        out = (cw[band(floor(cp), WAVE_MASK)] + mod_out * c_mgain[c]) * 0.5 * ch.env
                    else
                        local cidx = band(floor(cp + mod_out * c_mgain[c] * rad_to_idx), WAVE_MASK)
                        out = cw[cidx] * ch.env
                    end

                    if is_win95 then
                        -- Blend subtle 4-op detuned voice for classic Sound Blaster 16 thickness
                        local dp = ch.detune_phase + c_dstep[c]
                        if dp >= WAVE_SIZE then dp = dp - WAVE_SIZE end
                        ch.detune_phase = dp
                        local d_out = cw[band(floor(dp + mod_out * c_mgain[c] * 0.55 * rad_to_idx), WAVE_MASK)] * ch.env
                        out = out * 0.78 + d_out * 0.30
                        mix_l = mix_l + out * ch.pan_l * 1.45
                        mix_r = mix_r + out * ch.pan_r * 1.45
                    elseif is_msx then
                        -- Blend MoonSound-inspired harmonic layer (sub-bass / crystalline shimmer)
                        local hp = ch.harm_phase + c_hstep[c]
                        if hp >= WAVE_SIZE then hp = hp - WAVE_SIZE end
                        ch.harm_phase = hp
                        local h_amt = (c_freq[c] < 180) and 0.32 or 0.22
                        local h_out = sine_wave[band(floor(hp), WAVE_MASK)] * ch.env * h_amt
                        out = out * 0.80 + h_out
                        mix_l = mix_l + out * ch.pan_l * 1.45
                        mix_r = mix_r + out * ch.pan_r * 1.45
                    else
                        mix_l = mix_l + out
                    end
                end
            end

            if is_stereo then
                local sl = mix_l * scale_ch
                local sr = mix_r * scale_ch

                if is_win95 then
                    -- Gentle SB16 analog warmth low-pass filter
                    lp_l = lp_l + (sl - lp_l) * 0.68
                    lp_r = lp_r + (sr - lp_r) * 0.68
                    sl, sr = lp_l, lp_r
                elseif is_msx then
                    -- Cross-coupled stereo spatial reverb
                    local rl = del_l[del_li]
                    local rr = del_r[del_ri]
                    del_l[del_li] = sl + rr * 0.25
                    del_r[del_ri] = sr + rl * 0.25
                    del_li = (del_li + 1) % del_l_len
                    del_ri = (del_ri + 1) % del_r_len
                    sl = sl * 0.86 + rl * 0.28
                    sr = sr * 0.86 + rr * 0.28
                end

                if sl > 0.95 then sl = 0.95 elseif sl < -0.95 then sl = -0.95 end
                if sr > 0.95 then sr = 0.95 elseif sr < -0.95 then sr = -0.95 end
                sd:setSample(sample_idx, 1, sl)
                sd:setSample(sample_idx, 2, sr)
            else
                local sample = mix_l * scale_ch
                if sample > 0.95 then sample = 0.95 elseif sample < -0.95 then sample = -0.95 end
                sd:setSample(sample_idx, sample)
            end
            sample_idx = sample_idx + 1
        end
    end

    local src = love.audio.newSource(sd, "static")
    src:setLooping(true)
    return src
end

-- Tandy / PCjr SN76489 PSG synth (3 square voices + 1 noisy droid percussion channel)

local function render_tandy_song(raw, master_gain)
    if not raw or #raw < 4 then return nil end
    local num_ch = sbyte(raw, 2) or 0
    if num_ch <= 0 or num_ch > 4 then return nil end

    local dlen = #raw
    local max_frames = floor(TICK_HZ * 90)
    local noise_reg = 0xE4

    local chs = {}
    for c = 1, num_ch do
        local off = read_u16(raw, 3 + (c - 1) * 2)
        chs[c] = {
            ptr = off + 1, ret_ptr = 0, prev_ref = 0,
            wait = 0, done = false, vol = 15, pitch2 = 0,
        }
    end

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
                            ch.done = true; break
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
                            ch.ptr = ch.ptr + 1
                        elseif op == 0xD2 then
                            ch.ptr = ch.ptr + 2
                        elseif op == 0xD4 then
                            local lo = sbyte(raw, ch.ptr) or 0; ch.ptr = ch.ptr + 1
                            ch.pitch2 = floor(ch.pitch2 / 256) * 256 + lo
                        elseif op == 0xD5 then
                            local hi = sbyte(raw, ch.ptr) or 0; ch.ptr = ch.ptr + 1
                            ch.pitch2 = (ch.pitch2 % 256) + hi * 256
                        elseif op == 0xD6 then
                            ch.pitch2 = read_u16(raw, ch.ptr); ch.ptr = ch.ptr + 2
                        elseif op == 0xD8 then
                            noise_reg = sbyte(raw, ch.ptr) or 0xE4; ch.ptr = ch.ptr + 1
                        elseif op >= 0xD9 and op <= 0xFB then
                            ch.ptr = ch.ptr + 1
                        elseif op >= 0x01 and op <= 0xBF then
                            ch.wait = op - 1; any_active = true; break
                        end
                    end
                end
            end
        end

        if not any_active then break end
        nframes = nframes + 1
        local snap = { noise = noise_reg }
        for c = 1, num_ch do
            snap[c] = { chs[c].vol, chs[c].pitch2 }
        end
        frame_snapshots[nframes] = snap
    end

    if nframes == 0 then return nil end

    local total_samples = nframes * SAMPLES_PER_TICK
    local sd = love.sound.newSoundData(total_samples, SAMPLE_RATE, 16, 1)
    local phases = { 0, 0, 0, 0 }
    local lfsr = 0x4000
    local ch_gain = master_gain / 3.5
    local sample_idx = 0

    for f = 1, nframes do
        local snap = frame_snapshots[f]
        local steps, amps = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
        local ch3_div = 16

        for c = 1, math.min(3, num_ch) do
            local st = snap[c]
            local atten = band(st[1], 0x0F)
            local p2 = st[2]
            local n_lo = band(p2, 0x0F)
            local n_hi = band(rshift(p2, 8), 0x3F)
            local div = n_lo + n_hi * 16
            if c == 3 and div > 0 then ch3_div = div end
            if atten < 15 and div > 1 then
                local freq = PSG_CLOCK / (32.0 * div)
                if freq <= 9500 then
                    steps[c] = freq / SAMPLE_RATE
                    amps[c] = PSG_VOL_GAIN[atten] * ch_gain
                end
            end
        end

        local white_noise = true
        if num_ch >= 4 and snap[4] then
            local atten = band(snap[4][1], 0x0F)
            if atten < 15 then
                local nr = snap.noise or 0xE4
                white_noise = band(nr, 0x04) ~= 0
                local nf = band(nr, 0x03)
                local ndiv = (nf == 0 and 16) or (nf == 1 and 32) or (nf == 2 and 64) or ch3_div
                local nfreq = PSG_CLOCK / (32.0 * math.max(1, ndiv))
                steps[4] = nfreq / SAMPLE_RATE
                amps[4] = PSG_VOL_GAIN[atten] * ch_gain * 0.85
            end
        end

        for _ = 1, SAMPLES_PER_TICK do
            local mix = 0.0
            for c = 1, 3 do
                if amps[c] > 0 then
                    local p = phases[c] + steps[c]
                    if p >= 1.0 then p = p - floor(p) end
                    phases[c] = p
                    mix = mix + (p < 0.5 and amps[c] or -amps[c])
                end
            end
            if amps[4] > 0 then
                local p = phases[4] + steps[4]
                if p >= 1.0 then
                    p = p - floor(p)
                    local fb = white_noise and bxor(band(lfsr, 1), band(rshift(lfsr, 1), 1)) or band(lfsr, 1)
                    lfsr = bor(rshift(lfsr, 1), lshift(fb, 14))
                end
                phases[4] = p
                mix = mix + ((band(lfsr, 1) == 1) and amps[4] or -amps[4])
            end
            if mix > 0.95 then mix = 0.95 elseif mix < -0.95 then mix = -0.95 end
            sd:setSample(sample_idx, mix)
            sample_idx = sample_idx + 1
        end
    end

    local src = love.audio.newSource(sd, "static")
    src:setLooping(true)
    return src
end

-- PC Speaker fallback music (basically Vogon poetry for your ears, kept for nostalgia)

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

-- Public API

function M.new()
    local self = setmetatable({}, { __index = M })
    self.mode = "win95" -- Default: Sound Blaster 16 / OPL3 Stereo ("win95", "msx", "adlib", "tandy", "speaker")
    self.music_on = true
    self.sfx_on = true
    self.music_vol = 100 -- 25..100
    self.sfx_vol = 80    -- 25..100
    self.sfx_sources = {}
    self.music_cache = { win95 = {}, msx = {}, adlib = {}, tandy = {}, speaker = {} }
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

function M:get_mode_label()
    return M.MODE_LABELS[self.mode] or "WIN95  "
end

function M:cycle_mode()
    local next_idx = 1
    for i, m in ipairs(M.MODES) do
        if m == self.mode then
            next_idx = (i % #M.MODES) + 1
            break
        end
    end
    self.mode = M.MODES[next_idx]
    if self.music_on and self.current_track >= 0 then
        self:play_music(self.current_track)
    end
end

function M:set_music_volume(pct)
    self.music_vol = pct
    if self.current_music then
        self.current_music:setVolume(pct / 100)
    end
end

function M:cycle_music_volume()
    local steps = { 100, 75, 50, 25 }
    local next_v = 100
    for i, v in ipairs(steps) do
        if v == self.music_vol then next_v = steps[(i % #steps) + 1]; break end
    end
    self:set_music_volume(next_v)
end

function M:cycle_sfx_volume()
    local steps = { 100, 75, 50, 25 }
    local next_v = 80
    for i, v in ipairs(steps) do
        if v == self.sfx_vol then next_v = steps[(i % #steps) + 1]; break end
    end
    self.sfx_vol = next_v
end

function M:play_sfx(id)
    if not self.sfx_on then return end
    local src = self.sfx_sources[id]
    if src then
        src:setVolume(self.sfx_vol / 100)
        src:stop()
        src:play()
    end
end

local function load_and_render(mode, track_id)
    local suffix = TRACK_SUFFIXES[track_id]
    if not suffix then return nil end
    local fname = MODE_PREFIX[mode] .. suffix
    local ok, raw = pcall(assets.load_raw_zx7, fname)
    if not ok or not raw then return nil end

    if mode == "win95" or mode == "msx" or mode == "adlib" then
        return render_fm_song(raw, 0.45, mode)
    elseif mode == "tandy" then
        return render_tandy_song(raw, 0.30)
    else
        return render_speaker_song(raw, 0.14)
    end
end

function M:play_music(track_id)
    self.current_track = track_id
    if self.current_music then
        self.current_music:stop()
        self.current_music = nil
    end
    if not self.music_on then return end

    local cache = self.music_cache[self.mode]
    local src = cache[track_id]
    if src == nil then
        src = load_and_render(self.mode, track_id)
        if not src then
            for _, fallback in ipairs(M.MODES) do
                if fallback ~= self.mode then
                    src = load_and_render(fallback, track_id)
                    if src then break end
                end
            end
        end
        cache[track_id] = src or false
    end

    if src then
        self.current_music = src
        src:setLooping(track_id ~= 8 and track_id ~= 9)
        src:setVolume(self.music_vol / 100)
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
