-- Planet X3 LÖVE2D Port
-- Engage! (Make it so, Number One.)

local Assets   = require("src.assets")
local Renderer = require("src.renderer")
local Audio    = require("src.audio")
local Game     = require("src.game")
local CRT      = require("src.crt_shader")

local renderer, audio, game, crt
local missing_asset = nil

function love.load()
    love.graphics.setDefaultFilter("nearest", "nearest")
    love.keyboard.setKeyRepeat(true)
    math.randomseed(os.time())

    local ok, miss = Assets.has_required_assets()
    if not ok then
        -- Create assets/ folder in LÖVE save directory so users can drop their PX3 files right in!
        love.filesystem.createDirectory("assets")
        love.mouse.setVisible(true)
        missing_asset = miss
        return
    end

    love.mouse.setVisible(false) -- Use custom VGA pixel-art cursor
    crt      = CRT.new()
    renderer = Renderer.new()
    renderer.crt = crt
    audio    = Audio.new()
    game     = Game.new(renderer, audio)
end

function love.resize(w, h)
    if crt then crt:resize(w, h) end
end

function love.update(dt)
    if missing_asset then return end
    if dt > 0.2 then dt = 0.2 end
    if crt then crt:update(dt) end
    game:update(dt)
end

function love.draw()
    if missing_asset then
        local save_dir = love.filesystem.getSaveDirectory() .. "/assets"
        love.graphics.clear(0.06, 0.08, 0.14, 1)
        love.graphics.setColor(1, 0.9, 0.4, 1)
        love.graphics.print("Planet X3 (LÖVE2D Port) — Missing Game Assets", 40, 40, 0, 1.6, 1.6)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.print(
            "Could not find required Planet X3 file: " .. tostring(missing_asset) .. "\n\n" ..
            "Because this port is open-source, commercial Planet X3 assets are not bundled.\n" ..
            "Please copy the files from your legitimate copy of Planet X3 (PX3 folder):\n" ..
            "  *.VGA, *.MAP, TILEDAT*.DAT, SOUNDS.BIN, A_*.BIN, T_*.BIN, S_*.BIN\n\n" ..
            "into this folder (created automatically for you):\n\n" ..
            "  " .. save_dir .. "\n\n" ..
            "Then restart the game!  (Press ESC to quit, or O to open that folder)",
            40, 95, 0, 1.15, 1.15
        )
        return
    end
    if crt and renderer.scanlines then
        crt:begin_draw()
        renderer:render(game)
        crt:end_draw()
    else
        renderer:render(game)
    end
end

function love.keypressed(key)
    if missing_asset then
        if key == "escape" then
            love.event.quit()
        elseif key == "o" then
            love.system.openURL("file://" .. love.filesystem.getSaveDirectory() .. "/assets")
        end
        return
    end
    if key == "f11" then
        love.window.setFullscreen(not love.window.getFullscreen())
        return
    elseif key == "f2" then
        -- Enter the Matrix (or CGA cyan/magenta, which is arguably worse for your eyes)
        renderer:cycle_color_mode()
        game:save_settings()
        audio:play_sfx(7)
        return
    elseif key == "f3" then
        -- Optional CRT scanlines for peak 1993 monitor nostalgia
        renderer.scanlines = not renderer.scanlines
        game:save_settings()
        audio:play_sfx(7)
        return
    elseif key == "f4" then
        -- Cycle game simulation speed (locked by Host during multiplayer!)
        if not game.mp_active then
            game:cycle_game_speed()
            audio:play_sfx(7)
        else
            audio:play_sfx(0)
        end
        return
    end
    game:keypressed(key)
end

function love.textinput(text)
    if missing_asset then return end
    game:textinput(text)
end

function love.mousepressed(x, y, button)
    if missing_asset then return end
    local vx, vy = renderer:screen_to_virtual(x, y)
    game:mousepressed(vx, vy, button)
end

function love.mousereleased(x, y, button)
    if missing_asset then return end
    local vx, vy = renderer:screen_to_virtual(x, y)
    game:mousereleased(vx, vy, button)
end

function love.mousemoved(x, y, dx, dy)
    if missing_asset then return end
    local vx, vy = renderer:screen_to_virtual(x, y)
    game:mousemoved(vx, vy, dx, dy)
end

function love.wheelmoved(wx, wy)
    if missing_asset then return end
    if wy ~= 0 then
        if renderer:is_modern_menu(game) then
            game:wheelmoved(wy)
        elseif game.dynamic_view and game.state == "playing" then
            renderer:adjust_zoom(wy)
            renderer:compute_layout(game)
            game:save_settings()
        end
    end
end
