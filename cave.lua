-- Overworld monster-cave entrance and a simple walkable interior.
-- Colored rectangles only; it should look like a cave, not a wooden house.

local map = require("map")
local bar = require("bar")

local music = require("music")

local cave = {}

-- Overworld tiles (1-based). The mound sits on ground just north of the
-- default spawn at (10, 8). The mouth faces south, so the player starts
-- one tile in front of the opening and is not forced into grass.
local BODY_C1, BODY_R1 = 8, 5
local BODY_C2, BODY_R2 = 12, 7
local MOUTH_COL, MOUTH_ROW = 10, 7
local MOUTH_C1, MOUTH_C2 = 9, 11  -- wide enough that a 32px sprite can walk in

-- Where the player stands after leaving (centered on this tile).
local EXIT_STAND_COL, EXIT_STAND_ROW = 10, 8

-- Interior: a compact cave room carved out of a 20x15 wall grid.
-- The exit doorway is on the south wall; the player is placed north of it.
local FLOOR_C1, FLOOR_R1 = 5, 4
local FLOOR_C2, FLOOR_R2 = 17, 11
local DOOR_COL, DOOR_ROW = 10, 12
local DOOR_C1, DOOR_C2 = 9, 11   -- a 3-tile-wide opening, easy to walk through
local ENTER_STAND_COL, ENTER_STAND_ROW = 10, 10

local area = "overworld"   -- "overworld" or "interior"

local function tileSize()
    return map.tileSize
end

local function tileCenter(col, row)
    local t = tileSize()
    -- Player is 32x32; this is the top-left that centers them on the tile.
    local size = 32
    return (col - 1) * t + (t - size) / 2, (row - 1) * t + (t - size) / 2
end

local function tileOf(px, py)
    local t = tileSize()
    if px < 0 or py < 0 then
        return nil, nil
    end
    return math.floor(px / t) + 1, math.floor(py / t) + 1
end

-- The rocky mound, not including the mouth (the mouth is walkable).
function cave.isOverworldSolidTile(col, row)
    if col < BODY_C1 or col > BODY_C2 or row < BODY_R1 or row > BODY_R2 then
        return false
    end
    if row == MOUTH_ROW and col >= MOUTH_C1 and col <= MOUTH_C2 then
        return false
    end
    return true
end

function cave.isMouthTile(col, row)
    return row == MOUTH_ROW and col >= MOUTH_C1 and col <= MOUTH_C2
end

function cave.isInteriorFloorTile(col, row)
    return col >= FLOOR_C1 and col <= FLOOR_C2
        and row >= FLOOR_R1 and row <= FLOOR_R2
end

function cave.isInteriorDoorTile(col, row)
    return row == DOOR_ROW and col >= DOOR_C1 and col <= DOOR_C2
end

-- Walls fill the whole interior map except the floor and the doorway.
function cave.isInteriorSolidTile(col, row)
    if col < 1 or row < 1 or col > map.cols or row > map.rows then
        return true
    end
    if cave.isInteriorDoorTile(col, row) then
        return false
    end
    return not cave.isInteriorFloorTile(col, row)
end

-- Does the 32x32 sprite at (x, y) overlap a solid tile?
local function overlapsSolid(x, y, size, solidFn)
    local c1, r1 = tileOf(x, y)
    local c2, r2 = tileOf(x + size - 1, y + size - 1)
    if not c1 or not c2 then
        return true
    end
    for row = r1, r2 do
        for col = c1, c2 do
            if solidFn(col, row) then
                return true
            end
        end
    end
    return false
end

function cave.blocksPlayer(player)
    if area == "interior" then
        local night_cave = require("night_cave")
        if night_cave.isInSecondArea() then
            return night_cave.blocksPlayer(player)
        end
        if overlapsSolid(player.x, player.y, player.size, cave.isInteriorSolidTile) then
            return true
        end
        return bar.blocksRect(player.x, player.y, player.size)
    end
    return overlapsSolid(player.x, player.y, player.size, cave.isOverworldSolidTile)
end

-- Followers use this when wandering the bar: walls, the exit doorway
-- (and the tiles just north of it), and solid furniture / NPCs are all
-- off limits, so they never leave alone or sit on the threshold.
function cave.blocksWander(x, y, size)
    local night_cave = require("night_cave")
    if night_cave.isInSecondArea() then
        return night_cave.blocksWander(x, y, size)
    end
    if overlapsSolid(x, y, size, cave.isInteriorSolidTile) then
        return true
    end
    if overlapsSolid(x, y, size, cave.isInteriorDoorTile) then
        return true
    end
    -- Keep a one-tile gap above the door so they do not cover 出口.
    local t = tileSize()
    local c1 = math.floor(x / t) + 1
    local r1 = math.floor(y / t) + 1
    local c2 = math.floor((x + size - 1) / t) + 1
    local r2 = math.floor((y + size - 1) / t) + 1
    for row = r1, r2 do
        for col = c1, c2 do
            if row == DOOR_ROW - 1 and col >= DOOR_C1 and col <= DOOR_C2 then
                return true
            end
        end
    end
    return bar.blocksRect(x, y, size)
end

function cave.isInterior()
    return area == "interior"
end

function cave.atMouth(player)
    if area ~= "overworld" then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return cave.isMouthTile(col, row)
end

function cave.atDoor(player)
    if area ~= "interior" then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return cave.isInteriorDoorTile(col, row)
end

function cave.enter(player)
    area = "interior"
    player.x, player.y = tileCenter(ENTER_STAND_COL, ENTER_STAND_ROW)
    music.play("tavern")
    print("进入怪兽洞穴")
end

function cave.leave(player)
    area = "overworld"
    player.x, player.y = tileCenter(EXIT_STAND_COL, EXIT_STAND_ROW)
    music.play("wild")
    print("离开怪兽洞穴")
end

-- Used by meat.lua so pickups do not appear inside the rock or the mouth.
function cave.isOverworldCaveTile(col, row)
    return col >= BODY_C1 and col <= BODY_C2
        and row >= BODY_R1 and row <= BODY_R2
end

local function box(x, y, w, h)
    love.graphics.rectangle("fill", x, y, w, h)
end

-- Draw the overworld mound: dark stone, a black mouth, jagged rocks, teeth.
function cave.drawEntrance(font)
    local t = tileSize()
    local ox = (BODY_C1 - 1) * t   -- 280
    local oy = (BODY_R1 - 1) * t   -- 160

    -- Deep rock body (tiles 8-12, 5-7).
    love.graphics.setColor(0.22, 0.20, 0.21)
    box(ox, oy + 16, 200, 104)
    love.graphics.setColor(0.30, 0.27, 0.26)
    box(ox + 16, oy + 8, 168, 40)
    love.graphics.setColor(0.18, 0.16, 0.16)
    box(ox + 8, oy + 48, 184, 72)

    -- Jagged top so it reads as a rock pile, not a straight roof.
    love.graphics.setColor(0.26, 0.24, 0.24)
    box(ox + 20, oy + 0, 28, 24)
    box(ox + 52, oy - 8, 36, 28)
    box(ox + 92, oy - 4, 24, 24)
    box(ox + 122, oy - 10, 32, 30)
    box(ox + 158, oy + 2, 26, 22)
    love.graphics.setColor(0.16, 0.14, 0.14)
    box(ox + 58, oy - 8, 8, 16)
    box(ox + 128, oy - 10, 8, 14)

    -- Side boulders.
    love.graphics.setColor(0.28, 0.25, 0.24)
    box(ox - 8, oy + 64, 28, 40)
    box(ox + 180, oy + 60, 28, 44)
    love.graphics.setColor(0.15, 0.13, 0.13)
    box(ox - 4, oy + 92, 24, 16)
    box(ox + 184, oy + 90, 24, 18)

    -- Skull-like face: two sockets above the mouth.
    love.graphics.setColor(0.08, 0.06, 0.06)
    box(ox + 56, oy + 44, 28, 22)
    box(ox + 116, oy + 44, 28, 22)
    love.graphics.setColor(0.20, 0.05, 0.05)
    box(ox + 64, oy + 50, 12, 10)
    box(ox + 124, oy + 50, 12, 10)
    -- Small nose notch.
    love.graphics.setColor(0.10, 0.08, 0.08)
    box(ox + 92, oy + 64, 16, 12)

    -- Dark mouth opening (the walkable doorway on tile 10,7).
    local mx = (MOUTH_COL - 1) * t
    local my = (MOUTH_ROW - 1) * t
    love.graphics.setColor(0.04, 0.03, 0.03)
    box(mx - 8, my + 4, 56, 36)
    love.graphics.setColor(0.02, 0.01, 0.01)
    box(mx, my + 10, 40, 30)

    -- Pale teeth along the top of the mouth.
    love.graphics.setColor(0.78, 0.74, 0.66)
    box(mx + 4, my + 6, 7, 12)
    box(mx + 16, my + 4, 8, 14)
    box(mx + 28, my + 6, 7, 12)

    if font then
        love.graphics.setFont(font)
        love.graphics.setColor(0, 0, 0, 0.55)
        local label = "怪兽洞穴"
        local tw = font:getWidth(label)
        local lx = mx + 20 - tw / 2
        local ly = oy - 28
        box(lx - 6, ly - 2, tw + 12, 20)
        love.graphics.setColor(0.95, 0.92, 0.80)
        love.graphics.print(label, lx, ly)
    end
end

function cave.drawInterior(font)
    local t = tileSize()

    -- Dark cave void behind everything.
    love.graphics.setColor(0.05, 0.04, 0.05)
    love.graphics.rectangle("fill", 0, 0, map.pixelWidth(), map.pixelHeight())

    for row = 1, map.rows do
        for col = 1, map.cols do
            local px = (col - 1) * t
            local py = (row - 1) * t
            if cave.isInteriorDoorTile(col, row) then
                -- Filled in after the loop as one wide doorway.
                love.graphics.setColor(0.10, 0.08, 0.08)
                box(px, py, t, t)
            elseif cave.isInteriorFloorTile(col, row) then
                love.graphics.setColor(0.30, 0.22, 0.17)
                box(px, py, t, t)
                love.graphics.setColor(0.22, 0.16, 0.12)
                box(px + 8, py + 10, 5, 4)
                box(px + 24, py + 22, 6, 4)
                box(px + 14, py + 28, 4, 3)
            else
                -- Rock walls, slightly varied so they do not look like boards.
                local shade = 0.16 + ((col * 3 + row * 5) % 4) * 0.03
                love.graphics.setColor(shade, shade - 0.02, shade - 0.02)
                box(px, py, t, t)
                love.graphics.setColor(shade + 0.07, shade + 0.05, shade + 0.04)
                box(px + 6, py + 8, 10, 6)
                if (col + row) % 2 == 0 then
                    love.graphics.setColor(shade - 0.05, shade - 0.05, shade - 0.04)
                    box(px + 22, py + 18, 12, 8)
                end
            end
        end
    end

    -- A few corner rocks for atmosphere (visual only, not solid).
    local function rock(col, row)
        local px = (col - 1) * t + 8
        local py = (row - 1) * t + 10
        love.graphics.setColor(0.22, 0.19, 0.18)
        box(px, py, 18, 16)
        love.graphics.setColor(0.30, 0.26, 0.24)
        box(px + 3, py + 2, 8, 6)
    end
    rock(5, 4)
    rock(5, 11)
    rock(17, 11)

    -- One wide exit opening in the south wall (covers door tiles 9-11).
    local doorX = (DOOR_C1 - 1) * t
    local doorY = (DOOR_ROW - 1) * t
    local doorW = (DOOR_C2 - DOOR_C1 + 1) * t
    love.graphics.setColor(0.48, 0.38, 0.28)
    box(doorX, doorY, doorW, t)
    love.graphics.setColor(0.06, 0.04, 0.04)
    box(doorX + 8, doorY + 4, doorW - 16, t - 6)

    if font then
        love.graphics.setFont(font)
        local label = "出口"
        local tw = font:getWidth(label)
        local dx = doorX + (doorW - tw) / 2
        local dy = doorY + 10
        love.graphics.setColor(0, 0, 0, 0.55)
        box(dx - 5, dy - 2, tw + 10, 18)
        love.graphics.setColor(0.95, 0.90, 0.70)
        love.graphics.print(label, dx, dy)
    end
end

return cave
