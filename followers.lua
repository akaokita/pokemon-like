-- In-session list of beasts that chose to follow the player.
-- On the overworld they walk behind the player. Inside the cave bar
-- they wander slowly on the floor. They are not drawn in battle.
-- Same species can be added more than once. Maximum is 5.

local sprites = require("sprites")
local gift = require("gift")
local cave = require("cave")
local map = require("map")

local followers = {}

followers.MAX = 5

local list = {}

-- A short history of where the player stood, so followers can line up
-- behind the path instead of sitting on the player sprite.
local trail = {}
local SAMPLE_PIXELS = 4
local SLOTS_EACH = 10         -- 10 * 4 = 40 pixels, enough for the largest (40px) body
local TRAIL_LEN = 80
local lastX, lastY
local lastDx, lastDy = 0, 1   -- default: treat the player as facing down

local function copyColor(c)
    return { c[1], c[2], c[3] }
end

local function fillTrail(px, py, dx, dy)
    trail = {}
    -- Seed positions behind the player so new followers are visible
    -- immediately, not stacked on the player sprite.
    for i = 1, TRAIL_LEN do
        trail[i] = {
            x = px - dx * SAMPLE_PIXELS * i,
            y = py - dy * SAMPLE_PIXELS * i,
        }
    end
end

function followers.count()
    return #list
end

function followers.at(i)
    return list[i]
end

function followers.isFull()
    return #list >= followers.MAX
end

function followers.add(beast)
    if followers.isFull() then
        return false
    end
    local slot = 1 + (#list + 1) * SLOTS_EACH
    local pos = trail[slot] or trail[#trail] or { x = beast.x or 0, y = beast.y or 0 }
    table.insert(list, {
        id = beast.id,
        name = beast.name,
        color = copyColor(beast.color),
        atk = beast.atk,
        def = beast.def,
        spd = beast.spd,
        hp = beast.hp,
        role = beast.role,
        pokerPoints = nil,  -- set the first time they sit at 岩须's table
        wasBusted = false,  -- true after chips have been won off at least once
        atWork = false,     -- true while working at the service area
        friendship = 0,     -- raised by gifting food
        giftAtk = 0,
        giftDef = 0,
        giftSpd = 0,
        x = pos.x,
        y = pos.y,
    })
    print("加入跟随：" .. beast.name .. "（" .. #list .. "/" .. followers.MAX .. "）")
    return true
end

-- Call once after the player is placed on the map.
function followers.resetTrail(px, py)
    lastX, lastY = px, py
    lastDx, lastDy = 0, 1
    fillTrail(px, py, lastDx, lastDy)
end

-- Remember the player's path and slide each follower to a point along it.
function followers.update(player)
    local px, py = player.x, player.y
    if not lastX then
        followers.resetTrail(px, py)
    end

    local movedX = px - lastX
    local movedY = py - lastY
    local dist = math.sqrt(movedX * movedX + movedY * movedY)
    if dist >= SAMPLE_PIXELS then
        lastDx, lastDy = movedX / dist, movedY / dist
        -- Insert enough samples if the player jumped a long way in one frame.
        local steps = math.floor(dist / SAMPLE_PIXELS)
        for s = steps, 1, -1 do
            local t = s / steps
            table.insert(trail, 1, {
                x = lastX + movedX * t,
                y = lastY + movedY * t,
            })
        end
        while #trail > TRAIL_LEN do
            table.remove(trail)
        end
        lastX, lastY = px, py
    end

    for i, f in ipairs(list) do
        if not f.atWork then
            local pos = trail[1 + i * SLOTS_EACH] or trail[#trail]
            f.x, f.y = pos.x, pos.y
        end
    end
end

-- Drawn behind the player sprite (call this first). Same silhouettes
-- on the overworld trail and inside the bar, each at its own body size.
-- f.x, f.y is the top-left of a standard 32-box; drawing foot-aligns to it.
function followers.draw()
    local interior = cave.isInterior()
    for i = #list, 1, -1 do
        local f = list[i]
        -- Workers stay in the bar; do not draw them on the overworld trail.
        if interior or not f.atWork then
            local dx, dy = sprites.drawBeastBody(f.x, f.y, 1, f.color, f.id)
            gift.drawTag(f, dx, dy)
        end
    end
end

-- ---- Cave-bar wandering ------------------------------------------------

local mode = "trail"          -- "trail" on the overworld, "wander" in the bar
-- Logical standing box matches the hero (32px). Real body size comes
-- from sprites.bodySize, so a 40px beast does not sink into a wall.
local LOGICAL = sprites.STANDARD
local WANDER_SPEED = 36       -- slower than the player (200)

-- Open floor tiles used as starting spots when the player enters.
-- None of these are the door, the enter tile (10, 10), a table, or an NPC.
local ENTER_SPOTS = {
    {8, 10}, {12, 10}, {8, 8}, {12, 8}, {11, 9},
    {7, 11}, {13, 10}, {10, 8}, {13, 8}, {7, 8},
}

local function tileTopLeft(col, row, size)
    local t = map.tileSize
    return (col - 1) * t + (t - size) / 2, (row - 1) * t + (t - size) / 2
end

local function tooClose(ax, ay, bx, by, minDist)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy < minDist * minDist
end

local function bodyBox(id, refX, refY)
    return sprites.bodyDrawPos(id, refX, refY, 1)
end

local function wanderBlocked(x, y, f, player)
    local bx, by, bs = bodyBox(f.id, x, y)
    if cave.blocksWander(bx, by, bs) then
        return true
    end
    local cx = bx + bs / 2
    local cy = by + bs / 2
    local pcx = player.x + player.size / 2
    local pcy = player.y + player.size / 2
    -- Keep a small gap so a 40px body does not sit on the hero.
    local minPlayer = player.size / 2 + bs / 2 + 8
    if tooClose(cx, cy, pcx, pcy, minPlayer) then
        return true
    end
    for _, other in ipairs(list) do
        if other ~= f then
            local ox, oy, os = bodyBox(other.id, other.x, other.y)
            local minOther = bs / 2 + os / 2 + 6
            if tooClose(cx, cy, ox + os / 2, oy + os / 2, minOther) then
                return true
            end
        end
    end
    return false
end

local function pickDir(f)
    -- 0,0 is a short pause so they do not pace without stopping.
    local choices = {
        {1, 0}, {-1, 0}, {0, 1}, {0, -1},
        {0, 0}, {0, 0},
    }
    local d = choices[love.math.random(#choices)]
    f.dx, f.dy = d[1], d[2]
    f.timer = 0.8 + love.math.random() * 1.6
end

-- Place current followers around the room when the player walks in.
function followers.enterInterior(player)
    mode = "wander"
    -- Park everyone off the map first so overworld positions do not
    -- count as "someone is already standing here".
    for _, f in ipairs(list) do
        f.x, f.y = -100, -100
    end
    for i, f in ipairs(list) do
        if not f.atWork then
            local spot = ENTER_SPOTS[((i - 1) % #ENTER_SPOTS) + 1]
            local x, y = tileTopLeft(spot[1], spot[2], LOGICAL)
            -- If that tile is somehow blocked, try the next spots.
            if wanderBlocked(x, y, f, player) then
                for _, other in ipairs(ENTER_SPOTS) do
                    local ox, oy = tileTopLeft(other[1], other[2], LOGICAL)
                    if not wanderBlocked(ox, oy, f, player) then
                        x, y = ox, oy
                        break
                    end
                end
            end
            f.x, f.y = x, y
            pickDir(f)
        end
    end
end

-- Back to trailing the player on the overworld.
function followers.leaveInterior(player)
    mode = "trail"
    followers.resetTrail(player.x, player.y)
    -- Snap each follower onto the new trail right away.
    followers.update(player)
end

function followers.updateWander(dt, player)
    if mode ~= "wander" then
        return
    end
    for _, f in ipairs(list) do
        if f.atWork then
            -- Movement near the service area is handled by work.lua.
        else
            if not f.timer then
                pickDir(f)
            end
            f.timer = f.timer - dt
            if f.timer <= 0 then
                pickDir(f)
            end
            if f.dx ~= 0 or f.dy ~= 0 then
                local nx = f.x + f.dx * WANDER_SPEED * dt
                local ny = f.y + f.dy * WANDER_SPEED * dt
                if wanderBlocked(nx, ny, f, player) then
                    -- Turn around instead of walking into a wall or the player.
                    pickDir(f)
                else
                    f.x, f.y = nx, ny
                end
            end
        end
    end
end

-- Place a partner back on the open floor after they leave the service area.
function followers.placeOnFloor(f, player)
    if not f then
        return
    end
    for _, spot in ipairs(ENTER_SPOTS) do
        local x, y = tileTopLeft(spot[1], spot[2], LOGICAL)
        if not wanderBlocked(x, y, f, player) then
            f.x, f.y = x, y
            pickDir(f)
            return
        end
    end
    local x, y = tileTopLeft(ENTER_SPOTS[1][1], ENTER_SPOTS[1][2], LOGICAL)
    f.x, f.y = x, y
    pickDir(f)
end

return followers
