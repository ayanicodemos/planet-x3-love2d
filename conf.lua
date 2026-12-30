-- Planet X3 LÖVE2D Port
-- "In the beginning the Universe was created. This has made a lot of people very angry
--  and been widely regarded as a bad move." -- also applies to 16-bit real-mode segmentation.
function love.conf(t)
    t.identity = "planet_x3_love"
    t.version = "11.4"
    t.console = false

    t.window.title = "Planet X3 (LÖVE2D Port)"
    t.window.width = 960
    t.window.height = 600
    t.window.minwidth = 320
    t.window.minheight = 200
    t.window.resizable = true
    t.window.fullscreen = true
    t.window.fullscreentype = "desktop"
    t.window.vsync = 1

    t.modules.joystick = false
    t.modules.physics = false
    t.modules.touch = false
    t.modules.video = false
end
