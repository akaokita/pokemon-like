-- Service-area work for partners who have been busted at poker
-- and are not currently in the battle party.
-- They stand near the service block (tiles 15-17, 7-8), earn points
-- for themselves and the player, and can still be picked for a card game.

local followers = require("followers")
local team = require("team")
local cave = require("cave")
local map = require("map")
local sprites = require("sprites")

local work = {}

-- Easy-to-edit payout table. Times are in seconds of game time.
-- Work continues even when the player is not inside the bar.
work.CONFIG = {
    INTERVAL = 12,         -- seconds between payouts
    PLAYER_POINTS = 1,     -- given to the player, per worker
    PARTNER_POINTS = 1,    -- added to that partner's pokerPoints
}

-- Floor tiles just beside the solid service block. Col 14 (the aisle
-- to 岩釜) is kept clear so workers do not block the passage.
local WORK_SPOTS = {
    {16, 9}, {17, 9}, {15, 9},
    {16, 10}, {17, 10}, {15, 10},
    {17, 6}, {16, 6},
}

-- Logical 32-box, same as a hero standing on a tile. Real body size
-- comes from sprites.bodySize so a large worker is not treated as 24px.
local LOGICAL = 32
local SPEED = 22           -- slower than regular bar wandering

local fonts
local playerRef
local payoutTimer = 0
local noticeLines = nil
local noticeTimer = 0
local NOTICE_SECONDS = 3.2
local lastPayout = nil     -- { names = {...}, playerGain = n, partnerGain = n }

function work.load(fontTable)
    fonts = fontTable
end

function work.count()
    local n = 0
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f and f.atWork then
            n = n + 1
        end
    end
    return n
end

function work.workers()
    local list = {}
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f and f.atWork then
            list[#list + 1] = f
        end
    end
    return list
end

local function pokerSeated(f)
    local ok, poker = pcall(require, "poker")
    if ok and poker.isSeated then
        return poker.isSeated(f)
    end
    return false
end

function work.shouldWork(f)
    return f and f.wasBusted and not team.contains(f) and not pokerSeated(f)
end

local function tileTopLeft(col, row)
    local t = map.tileSize
    return (col - 1) * t + (t - LOGICAL) / 2, (row - 1) * t + (t - LOGICAL) / 2
end

local function tooClose(ax, ay, bx, by, minDist)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy < minDist * minDist
end

local function inWorkZone(x, y)
    local t = map.tileSize
    local cx = x + LOGICAL / 2
    local cy = y + LOGICAL / 2
    local col = math.floor(cx / t) + 1
    local row = math.floor(cy / t) + 1
    if col < 14 or col > 16 then
        return false
    end
    if row == 9 or row == 10 then
        return true
    end
    -- The gap north of the counter, but not the tile under 岩釜.
    if row == 6 and col >= 15 then
        return true
    end
    return false
end

local function bodyBox(id, refX, refY)
    return sprites.bodyDrawPos(id, refX, refY, 1)
end

local function workBlocked(x, y, f, player)
    if not inWorkZone(x, y) then
        return true
    end
    local bx, by, bs = bodyBox(f.id, x, y)
    if cave.blocksWander(bx, by, bs) then
        return true
    end
    if player then
        local pcx = player.x + player.size / 2
        local pcy = player.y + player.size / 2
        if tooClose(bx + bs / 2, by + bs / 2, pcx, pcy, player.size / 2 + bs / 2 + 8) then
            return true
        end
    end
    for i = 1, followers.count() do
        local other = followers.at(i)
        if other and other ~= f then
            local ox, oy, os = bodyBox(other.id, other.x, other.y)
            if tooClose(bx + bs / 2, by + bs / 2, ox + os / 2, oy + os / 2, bs / 2 + os / 2 + 6) then
                return true
            end
        end
    end
    return false
end

local function pickDir(f)
    local choices = {
        {1, 0}, {-1, 0}, {0, 1}, {0, -1},
        {0, 0}, {0, 0},
    }
    local d = choices[love.math.random(#choices)]
    f.workDx, f.workDy = d[1], d[2]
    f.workTimer = 0.7 + love.math.random() * 1.4
end

local function placeWorker(f, player)
    for _, spot in ipairs(WORK_SPOTS) do
        local x, y = tileTopLeft(spot[1], spot[2])
        if not workBlocked(x, y, f, player) then
            f.x, f.y = x, y
            pickDir(f)
            return
        end
    end
    -- Every marked tile is busy; sit on the first spot anyway.
    local x, y = tileTopLeft(WORK_SPOTS[1][1], WORK_SPOTS[1][2])
    f.x, f.y = x, y
    pickDir(f)
end

local function startWork(f, player)
    f.atWork = true
    if cave.isInterior() then
        placeWorker(f, player)
    end
end

local function stopWork(f, player)
    f.atWork = false
    f.workDx, f.workDy, f.workTimer = nil, nil, nil
    if cave.isInterior() and player then
        followers.placeOnFloor(f, player)
    end
end

-- Keep atWork flags in sync with the party and the poker table.
function work.sync(player)
    playerRef = player or playerRef
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f then
            local want = work.shouldWork(f)
            if want and not f.atWork then
                startWork(f, playerRef)
            elseif want and f.atWork then
                -- Re-place after entering the bar (positions were parked off-map).
                if cave.isInterior() and not inWorkZone(f.x, f.y) then
                    placeWorker(f, playerRef)
                end
            elseif (not want) and f.atWork then
                stopWork(f, playerRef)
            end
        end
    end
end

local function setNotice(lines)
    noticeLines = lines
    noticeTimer = NOTICE_SECONDS
    for _, line in ipairs(lines) do
        print(line)
    end
end

local function payWorkers(player)
    local list = work.workers()
    if #list == 0 or not player then
        return
    end
    local cfg = work.CONFIG
    local playerGain = cfg.PLAYER_POINTS * #list
    local partnerGain = cfg.PARTNER_POINTS
    player.points = (player.points or 0) + playerGain
    local names = {}
    for _, f in ipairs(list) do
        f.pokerPoints = (f.pokerPoints or 0) + partnerGain
        names[#names + 1] = f.name
    end
    lastPayout = {
        names = names,
        playerGain = playerGain,
        partnerGain = partnerGain,
    }
    local who = table.concat(names, "、")
    setNotice({
        who .. " 工作赚到了积分。",
        "你 +" .. playerGain .. "，伙伴各 +" .. partnerGain,
    })
end

function work.update(dt, player)
    playerRef = player or playerRef
    work.sync(playerRef)

    if noticeTimer > 0 then
        noticeTimer = math.max(0, noticeTimer - dt)
        if noticeTimer <= 0 then
            noticeLines = nil
        end
    end

    local n = work.count()
    if n <= 0 then
        payoutTimer = 0
    else
        payoutTimer = payoutTimer + dt
        if payoutTimer >= work.CONFIG.INTERVAL then
            -- One payout at a time; drop leftover so a long frame does not burst.
            payoutTimer = 0
            payWorkers(playerRef)
        end
    end

    if not cave.isInterior() then
        return
    end
    for _, f in ipairs(work.workers()) do
        if not f.workTimer then
            pickDir(f)
        end
        f.workTimer = f.workTimer - dt
        if f.workTimer <= 0 then
            pickDir(f)
        end
        local dx, dy = f.workDx or 0, f.workDy or 0
        if dx ~= 0 or dy ~= 0 then
            local nx = f.x + dx * SPEED * dt
            local ny = f.y + dy * SPEED * dt
            if workBlocked(nx, ny, f, playerRef) then
                pickDir(f)
            else
                f.x, f.y = nx, ny
            end
        end
    end
end

function work.serviceHint()
    local list = work.workers()
    local cfg = work.CONFIG
    if #list == 0 then
        return "这里是服务区。被赢光且未入队的伙伴会在这里工作。"
    end
    local names = {}
    for _, f in ipairs(list) do
        names[#names + 1] = f.name
    end
    local line = table.concat(names, "、") .. " 正在工作。"
    line = line .. "每隔 " .. cfg.INTERVAL .. " 秒，你和他们各得 " .. cfg.PLAYER_POINTS .. " 积分。"
    if lastPayout and noticeLines then
        line = line .. " 刚刚你 +" .. lastPayout.playerGain .. "。"
    end
    return line
end

local function drawBadge(x, y, size)
    -- A small gold coin above the sprite, so workers are easy to spot.
    local ox = x + math.floor(size / 2) - 5
    local oy = y - 10
    love.graphics.setColor(0.45, 0.32, 0.08)
    love.graphics.rectangle("fill", ox, oy, 10, 10)
    love.graphics.setColor(0.95, 0.82, 0.25)
    love.graphics.rectangle("fill", ox + 1, oy + 1, 8, 8)
    love.graphics.setColor(0.75, 0.58, 0.12)
    love.graphics.rectangle("fill", ox + 3, oy + 3, 4, 4)
end

function work.draw()
    if not cave.isInterior() then
        return
    end
    for _, f in ipairs(work.workers()) do
        local dx, dy, ds = sprites.bodyDrawPos(f.id, f.x, f.y, 1)
        drawBadge(dx, dy, ds)
    end
end

function work.drawNotice()
    if not noticeLines then
        return
    end
    local medium = fonts and fonts.medium
    local small = fonts and fonts.small
    local font = medium or small
    if font then
        love.graphics.setFont(font)
    end
    local barW, lineH = 480, 28
    local barH = 20 + #noticeLines * lineH
    local barX = 800 - barW - 16
    local barY = 16
    love.graphics.setColor(0.08, 0.07, 0.05, 1)
    love.graphics.rectangle("fill", barX, barY, barW, barH, 8, 8)
    love.graphics.setColor(0.95, 0.82, 0.25)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", barX, barY, barW, barH, 8, 8)
    love.graphics.setColor(1, 0.95, 0.45)
    for i, line in ipairs(noticeLines) do
        local tw = font and font:getWidth(line) or 200
        love.graphics.print(line, barX + (barW - tw) / 2, barY + 8 + (i - 1) * lineH)
    end
end

return work
