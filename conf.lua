function love.conf(t)
    t.identity = "pokemon-like"
    t.version = "11.5"

    t.window.title = "Pokemon-like Prototype"
    t.window.width = 800
    t.window.height = 600
    t.window.resizable = false
    t.window.fullscreen = false
    -- Keep mouse and window coordinates in real pixels, even on high-DPI displays.
    t.window.usedpiscale = false
end
