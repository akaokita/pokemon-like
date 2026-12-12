-- Overworld meat pickups. Walking into a piece heals the player. No inventory.

local map = require("map")
local sprites = require("sprites")
local heroes = require("heroes")
local cave = require("cave")

local meat = {}

meat.HEAL = 15              -- HP restored when picked up (capped at maxHp)
meat.POINTS = 3             -- points granted on every pickup, even at full HP
meat.MAX_ON_MAP = 3         -- how many pieces stay on the map at once
meat.RESPAWN_SECONDS = 8    -- wait this long after a pickup, then spawn in a new tile
meat.SIZE = 24

local items = {}  -- {x, y, alive, timer}

local function overlaps(ax, ay, aw, ah, bx, by, bw, bh)
    return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

-- Tiles that are hard to see, off the comfortable area, or right on the spawn.
local function tileAllowed(col, row)
    if col < 3 or col > 18 or row < 3 or row > 13 then
        return false
    end
    -- Keep clear of the top-left legend.
    if col <= 5 and row <= 3 then
        return false
    end
    -- Keep clear of the player's starting tile and its neighbors.
    if math.abs(col - 10) <= 1 and math.abs(row - 8) <= 1 then
        return false
    end
    -- Keep clear of the monster-cave mound and its mouth.
    if cave.isOverworldCaveTile(col, row) then
        return false
    end
    return true
end

local function tileTaken(col, row, ignore)
    for _, item in ipairs(items) do
        if item ~= ignore and item.alive then
            local ic = math.floor((item.x + meat.SIZE / 2) / map.tileSize) + 1
            local ir = math.floor((item.y + meat.SIZE / 2) / map.tileSize) + 1
            if math.abs(ic - col) <= 1 and math.abs(ir - row) <= 1 then
                return true
            end
        end
    end
    return false
end

local function placeInTile(item, col, row)
    local tile = map.tileSize
    item.x = (col - 1) * tile + (tile - meat.SIZE) / 2
    item.y = (row - 1) * tile + (tile - meat.SIZE) / 2
    item.alive = true
    item.timer = 0
end

function meat.respawn(item, player)
    for _ = 1, 80 do
        local col = love.math.random(3, 18)
        local row = love.math.random(3, 13)
        if tileAllowed(col, row) and not tileTaken(col, row, item) then
            local tile = map.tileSize
            local x = (col - 1) * tile + (tile - meat.SIZE) / 2
            local y = (row - 1) * tile + (tile - meat.SIZE) / 2
            -- Do not spawn directly on the player.
            if player == nil or not overlaps(x, y, meat.SIZE, meat.SIZE, player.x, player.y, player.size, player.size) then
                placeInTile(item, col, row)
                print(string.format("[meat] spawned at tile (%d, %d)  pixel (%.0f, %.0f)", col, row, item.x, item.y))
                return
            end
        end
    end
    -- Fallback: first legal tile that is free.
    for row = 3, 13 do
        for col = 3, 18 do
            if tileAllowed(col, row) and not tileTaken(col, row, item) then
                placeInTile(item, col, row)
                return
            end
        end
    end
end

function meat.load(player)
    items = {}
    for i = 1, meat.MAX_ON_MAP do
        items[i] = { x = 0, y = 0, alive = false, timer = 0 }
        meat.respawn(items[i], player)
    end
end

-- Returns a short message when a piece is picked up, or nil.
function meat.update(dt, player)
    local message = nil
    for _, item in ipairs(items) do
        if not item.alive then
            item.timer = item.timer - dt
            if item.timer <= 0 then
                meat.respawn(item, player)
            end
        elseif overlaps(player.x, player.y, player.size, player.size, item.x, item.y, meat.SIZE, meat.SIZE) then
            player.points = (player.points or 0) + meat.POINTS
            local who = heroes.controlled()
            if not who or who.hp >= who.maxHp then
                message = "HP 已满，积分 +" .. meat.POINTS
            else
                local before = who.hp
                who.hp = math.min(who.maxHp, who.hp + meat.HEAL)
                message = who.name .. " 回复了 " .. (who.hp - before) .. " 点 HP，积分 +" .. meat.POINTS
            end
            item.alive = false
            item.timer = meat.RESPAWN_SECONDS
            print("[meat] " .. message .. "  （现在 " .. player.points .. " 积分）")
            -- One pickup per frame is enough; the others wait until the player moves again.
            break
        end
    end
    return message
end

function meat.draw()
    for _, item in ipairs(items) do
        if item.alive then
            sprites.drawMeat(item.x, item.y, 1)
        end
    end
end

function meat.liveItems()
    local list = {}
    for _, item in ipairs(items) do
        if item.alive then
            table.insert(list, item)
        end
    end
    return list
end

return meat
