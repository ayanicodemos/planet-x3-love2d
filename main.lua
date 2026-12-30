-- Planet X3 LÖVE2D Port
-- Engage! (Make it so, Number One.)

local Renderer = require("src.renderer")
local Audio    = require("src.audio")
local Game     = require("src.game")

local renderer, audio, game

function love.load()
    love.graphics.setDefaultFilter("nearest", "nearest")
    love.keyboard.setKeyRepeat(true)
    love.mouse.setVisible(false) -- Use custom VGA pixel-art cursor
    math.randomseed(os.time())

    renderer = Renderer.new()
    audio    = Audio.new()
    game     = Game.new(renderer, audio)
end

function love.update(dt)
    if dt > 0.2 then dt = 0.2 end
    game:update(dt)
end

function love.draw()
    renderer:render(game)
end

function love.keypressed(key)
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
    end
    game:keypressed(key)
end

function love.mousepressed(x, y, button)
    local vx, vy = renderer:screen_to_virtual(x, y)
    game:mousepressed(vx, vy, button)
end

function love.mousereleased(x, y, button)
    local vx, vy = renderer:screen_to_virtual(x, y)
    game:mousereleased(vx, vy, button)
end

function love.mousemoved(x, y, dx, dy)
    local vx, vy = renderer:screen_to_virtual(x, y)
    game:mousemoved(vx, vy, dx, dy)
end

function love.wheelmoved(wx, wy)
    if wy ~= 0 and game.dynamic_view and game.state == "playing" then
        renderer:adjust_zoom(wy)
        renderer:compute_layout(game)
        game:save_settings()
    end
end
