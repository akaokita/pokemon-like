-- A small 20x15 tile map. 0 = ground, 1 = grass.
-- Grass is only placed in a few patches so most of the map stays walkable.

local map = {}

map.tileSize = 40
map.cols = 20
map.rows = 15

map.TILE_GROUND = 0
map.TILE_GRASS = 1

map.colors = {
    [0] = {0.82, 0.70, 0.42}, -- sandy ground
    [1] = {0.18, 0.62, 0.18}, -- bright grass
}

local function fillRect(tiles, x1, y1, x2, y2, tile)
    for y = y1, y2 do
        for x = x1, x2 do
            tiles[y][x] = tile
        end
    end
end

function map.load()
    map.tiles = {}
    for y = 1, map.rows do
        map.tiles[y] = {}
        for x = 1, map.cols do
            map.tiles[y][x] = map.TILE_GROUND
        end
    end

    -- Three grass patches, easy to walk into, not covering the whole map.
    fillRect(map.tiles, 2, 2, 6, 5, map.TILE_GRASS)     -- upper left
    fillRect(map.tiles, 13, 4, 18, 9, map.TILE_GRASS)   -- right middle
    fillRect(map.tiles, 7, 11, 11, 14, map.TILE_GRASS)  -- lower middle
end

function map.pixelWidth()
    return map.cols * map.tileSize
end

function map.pixelHeight()
    return map.rows * map.tileSize
end

-- Return the tile under a pixel position (1-based col/row), or nil if off the map.
function map.tileAt(px, py)
    if px < 0 or py < 0 then
        return nil
    end
    local col = math.floor(px / map.tileSize) + 1
    local row = math.floor(py / map.tileSize) + 1
    if row < 1 or row > map.rows or col < 1 or col > map.cols then
        return nil
    end
    return map.tiles[row][col], col, row
end

function map.isGrass(px, py)
    return map.tileAt(px, py) == map.TILE_GRASS
end

function map.draw()
    local size = map.tileSize
    for y = 1, map.rows do
        for x = 1, map.cols do
            local tile = map.tiles[y][x]
            local px = (x - 1) * size
            local py = (y - 1) * size
            local c = map.colors[tile]
            love.graphics.setColor(c)
            love.graphics.rectangle("fill", px, py, size, size)

            -- Small darker marks so grass patches are easy to see.
            if tile == map.TILE_GRASS then
                love.graphics.setColor(0.10, 0.42, 0.10)
                love.graphics.rectangle("fill", px + 8, py + 8, 3, 12)
                love.graphics.rectangle("fill", px + 18, py + 14, 3, 14)
                love.graphics.rectangle("fill", px + 28, py + 6, 3, 11)
            end
        end
    end
end

return map
