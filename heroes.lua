-- Dual player heroes. Both are available from the start.
-- They are not followers and are not added to the battle-party list.
-- Shared points and exp stay on the overworld `player` table.

local sprites = require("sprites")

local heroes = {}

-- Easy-to-edit starter stats and short display names.
-- model is the id passed to sprites.drawPlayerVariant.
heroes.CONFIG = {
    { model = 6, name = "kamu", hp = 50, atk = 14, def = 10, spd = 12 },
    { model = 9, name = "tini", hp = 50, atk = 18, def = 6,  spd = 16 },
}

local list = {}
local controlled = 1

-- A short path history so the other hero can walk behind the leader.
local trail = {}
local SAMPLE_PIXELS = 4
local SLOTS = 8              -- 8 * 4 = 32 pixels behind the leader
local TRAIL_LEN = 40
local lastX, lastY
local lastDx, lastDy = 0, 1

local function fillTrail(px, py, dx, dy)
    trail = {}
    for i = 1, TRAIL_LEN do
        trail[i] = {
            x = px - dx * SAMPLE_PIXELS * i,
            y = py - dy * SAMPLE_PIXELS * i,
        }
    end
end

function heroes.load()
    list = {}
    for _, cfg in ipairs(heroes.CONFIG) do
        list[#list + 1] = {
            model = cfg.model,
            name = cfg.name,
            maxHp = cfg.hp,
            hp = cfg.hp,
            atk = cfg.atk,
            def = cfg.def,
            spd = cfg.spd,
            x = 0,
            y = 0,
        }
    end
    controlled = 1
end

function heroes.list()
    return list
end

function heroes.count()
    return #list
end

function heroes.at(i)
    return list[i]
end

function heroes.controlled()
    return list[controlled]
end

function heroes.controlledIndex()
    return controlled
end

function heroes.aliveCount()
    local n = 0
    for _, h in ipairs(list) do
        if h.hp > 0 then
            n = n + 1
        end
    end
    return n
end

function heroes.firstAlive()
    for _, h in ipairs(list) do
        if h.hp > 0 then
            return h
        end
    end
    return list[1]
end

-- The hero to send out if the player confirms the opening menu with X.
function heroes.defaultFighter()
    local h = heroes.controlled()
    if h and h.hp > 0 then
        return h
    end
    return heroes.firstAlive()
end

function heroes.restoreAll()
    for _, h in ipairs(list) do
        h.hp = h.maxHp
    end
end

function heroes.setAllHp(hp)
    for _, h in ipairs(list) do
        h.hp = math.max(0, math.min(h.maxHp, hp))
    end
end

function heroes.resetTrail(px, py)
    lastX, lastY = px, py
    lastDx, lastDy = 0, 1
    fillTrail(px, py, lastDx, lastDy)
end

-- Put the leader on the player position and the partner on the trail.
function heroes.bindToPlayer(player)
    local leader = list[controlled]
    if not leader then
        return
    end
    leader.x, leader.y = player.x, player.y
    heroes.resetTrail(player.x, player.y)
    heroes.updateFollow(player)
end

function heroes.updateFollow(player)
    local px, py = player.x, player.y
    local leader = list[controlled]
    if leader then
        leader.x, leader.y = px, py
    end
    if not lastX then
        heroes.resetTrail(px, py)
    end

    local movedX = px - lastX
    local movedY = py - lastY
    local dist = math.sqrt(movedX * movedX + movedY * movedY)
    if dist >= SAMPLE_PIXELS then
        lastDx, lastDy = movedX / dist, movedY / dist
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

    local pos = trail[SLOTS] or trail[#trail]
    for i, h in ipairs(list) do
        if i ~= controlled and pos then
            h.x, h.y = pos.x, pos.y
        end
    end
end

-- Swap who you are walking. The new leader stays where they were standing.
function heroes.switchControl(player)
    if #list < 2 then
        return
    end
    local cur = list[controlled]
    cur.x, cur.y = player.x, player.y
    controlled = (controlled % #list) + 1
    local nxt = list[controlled]
    player.x, player.y = nxt.x, nxt.y
    heroes.resetTrail(player.x, player.y)
end

-- Partner first, then the leader, so the controlled hero is on top.
function heroes.draw(player)
    for i, h in ipairs(list) do
        if i ~= controlled then
            sprites.drawPlayerVariant(h.model, h.x, h.y, 1)
        end
    end
    local leader = list[controlled]
    if leader then
        sprites.drawPlayerVariant(leader.model, player.x, player.y, 1)
    end
end

return heroes
