-- Balatro-inspired 2D Post-Processing CRT Fragment Shader for LÖVE2D 11.x+
-- Renders the full game scene to a full-screen canvas and applies individually tunable
-- barrel distortion, horizontal scanlines, RGB shadow mask, chromatic aberration,
-- phosphor bloom, analog vignette, and subtle 60Hz flicker.

local M = {}

local SHADER_CODE = [[
extern number time;
extern vec2 resolution;
extern number crt_intensity;
extern number curvature;
extern number scanline_weight;
extern bool bloom_enabled;
extern number mask_strength;
extern number aberration;
extern number vignette_strength;
extern bool flicker_enabled;

vec2 warp_uv(vec2 uv) {
    if (curvature <= 0.01) {
        return uv;
    }
    vec2 cc = uv * 2.0 - 1.0;
    vec2 offset = abs(cc.yx) / max(curvature, 1.5);
    cc = cc + cc * offset * offset * crt_intensity;
    return cc * 0.5 + 0.5;
}

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords) {
    if (crt_intensity <= 0.001) {
        return Texel(tex, texture_coords) * color;
    }

    // 1. Barrel Distortion (Screen Curvature) + Rounded Bezel Cutoff
    vec2 uv = warp_uv(texture_coords);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }

    float bezel = 1.0;
    if (curvature > 0.01) {
        vec2 edge = min(uv, 1.0 - uv);
        bezel = smoothstep(0.0, 0.006 * crt_intensity + 0.001, edge.x)
              * smoothstep(0.0, 0.008 * crt_intensity + 0.001, edge.y);
    }

    // 4. Chromatic Aberration (gentle quadratic RGB convergence offset so text stays readable)
    vec3 col;
    if (aberration > 0.001) {
        vec2 centered = uv - 0.5;
        float dist2 = dot(centered, centered);
        float ca_shift = (0.0005 + 0.0028 * dist2) * aberration * crt_intensity;
        float r = Texel(tex, clamp(vec2(uv.x + ca_shift, uv.y), 0.001, 0.999)).r;
        float g = Texel(tex, uv).g;
        float b = Texel(tex, clamp(vec2(uv.x - ca_shift, uv.y), 0.001, 0.999)).b;
        col = vec3(r, g, b);
    } else {
        col = Texel(tex, uv).rgb;
    }

    // 5. Phosphor Bloom / Halation (warm highlight glow around bright pixels)
    if (bloom_enabled) {
        vec2 texel = 1.0 / max(resolution, vec2(1.0));
        vec3 glow = vec3(0.0);
        vec2 offsets[8];
        offsets[0] = vec2(-1.5, -1.5);
        offsets[1] = vec2( 0.0, -2.0);
        offsets[2] = vec2( 1.5, -1.5);
        offsets[3] = vec2(-2.0,  0.0);
        offsets[4] = vec2( 2.0,  0.0);
        offsets[5] = vec2(-1.5,  1.5);
        offsets[6] = vec2( 0.0,  2.0);
        offsets[7] = vec2( 1.5,  1.5);

        for (int i = 0; i < 8; i++) {
            vec3 s = Texel(tex, clamp(uv + offsets[i] * texel * 1.25, 0.001, 0.999)).rgb;
            float luma = dot(s, vec3(0.299, 0.587, 0.114));
            float hi = smoothstep(0.60, 1.0, luma);
            glow += s * hi;
        }
        glow *= (1.0 / 8.0);
        vec3 warm_tint = vec3(1.06, 1.00, 0.92);
        col += glow * warm_tint * (0.32 * crt_intensity);
    }

    // 2. Horizontal Scanlines (modulated along Y-axis scaled to vertical resolution)
    if (scanline_weight > 0.001) {
        float scan_freq = min(resolution.y, 480.0);
        float scan_wave = 0.5 + 0.5 * sin(uv.y * scan_freq * 3.14159265 * 2.0);
        float scan_factor = 1.0 - (scanline_weight * crt_intensity) * (1.0 - scan_wave);
        col *= scan_factor;
    }

    // 3. RGB Shadow Mask / Aperture Grille (subtle 3-subpixel phosphor triad)
    if (mask_strength > 0.001) {
        float triad = mod(floor(uv.x * resolution.x), 3.0);
        vec3 mask = vec3(0.96, 0.96, 0.96);
        if (triad < 0.5) {
            mask = vec3(1.08, 0.94, 0.94);
        } else if (triad < 1.5) {
            mask = vec3(0.94, 1.08, 0.94);
        } else {
            mask = vec3(0.94, 0.94, 1.08);
        }
        col *= mix(vec3(1.0), mask, mask_strength * 0.75 * crt_intensity);
    }

    // 6. Analog Vignette & Subtle 60Hz Flicker
    if (vignette_strength > 0.001) {
        float vig_raw = uv.x * uv.y * (1.0 - uv.x) * (1.0 - uv.y) * 16.0;
        float vig = pow(clamp(vig_raw, 0.0, 1.0), 0.20);
        col *= mix(1.0, vig, vignette_strength * 0.65 * crt_intensity);
    }

    if (flicker_enabled) {
        float flicker = 1.0 + (0.005 * crt_intensity) * sin(time * 60.0);
        col *= flicker;
    }

    // Slight brightness compensation proportional to active darkening
    col *= (1.0 + (0.18 * scanline_weight + 0.06 * mask_strength) * crt_intensity);

    return vec4(col * bezel, 1.0) * color;
}
]]

function M.new()
    local self = setmetatable({}, { __index = M })
    self.time = 0.0
    self:reset_defaults()
    self.width  = 0
    self.height = 0
    self.canvas = nil
    self.shader = nil

    local ok, sh = pcall(love.graphics.newShader, SHADER_CODE)
    if ok and sh then
        self.shader = sh
    end

    local w, h = love.graphics.getDimensions()
    self:resize(w, h)
    return self
end

function M:reset_defaults()
    self.crt_intensity     = 0.70
    self.curvature         = 5.5   -- 0 = flat, higher = subtler curve, lower = stronger curve
    self.scanline_weight   = 0.25
    self.bloom_enabled     = true
    self.mask_strength     = 0.40
    self.aberration        = 0.25
    self.vignette_strength = 0.45
    self.flicker_enabled   = true
end

function M:resize(w, h)
    w = math.max(1, math.floor(w or love.graphics.getWidth()))
    h = math.max(1, math.floor(h or love.graphics.getHeight()))
    if self.width == w and self.height == h and self.canvas then
        return
    end
    self.width = w
    self.height = h
    self.canvas = love.graphics.newCanvas(w, h)
    self.canvas:setFilter("linear", "linear")
    if self.shader then
        self.shader:send("resolution", { w, h })
    end
end

function M:update(dt)
    self.time = self.time + (dt or 0)
end

function M:begin_draw()
    local w, h = love.graphics.getDimensions()
    if w ~= self.width or h ~= self.height or not self.canvas then
        self:resize(w, h)
    end
    love.graphics.setCanvas(self.canvas)
    love.graphics.clear(0, 0, 0, 1)
end

function M:end_draw()
    love.graphics.setCanvas()
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setColor(1, 1, 1, 1)

    if self.shader then
        self.shader:send("time", self.time)
        self.shader:send("resolution", { self.width, self.height })
        self.shader:send("crt_intensity", self.crt_intensity)
        self.shader:send("curvature", self.curvature)
        self.shader:send("scanline_weight", self.scanline_weight)
        self.shader:send("bloom_enabled", self.bloom_enabled)
        self.shader:send("mask_strength", self.mask_strength)
        self.shader:send("aberration", self.aberration)
        self.shader:send("vignette_strength", self.vignette_strength)
        self.shader:send("flicker_enabled", self.flicker_enabled)
        love.graphics.setShader(self.shader)
        love.graphics.draw(self.canvas, 0, 0)
        love.graphics.setShader()
    else
        love.graphics.draw(self.canvas, 0, 0)
    end
end

return M
