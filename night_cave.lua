-- Blue night-glow cave under the tavern (second area).
-- Segment 1: hatch + guards. Segment 2: guard poker + mine scene.
-- Segment 3: mine floors 1-5 with 1-3 caveList battles per floor.

local map = require("map")
local sprites = require("sprites")
local beasts = require("beasts")

local night_cave = {}

local FLOOR_C1, FLOOR_R1 = 5, 4
local FLOOR_C2, FLOOR_R2 = 17, 11

-- Tavern / night return hatch (do not move).
local HATCH_C1, HATCH_R1 = 16, 10
local HATCH_C2, HATCH_R2 = 17, 10
local ENTER_COL, ENTER_ROW = 16, 9
local RETURN_COL, RETURN_ROW = 16, 9

-- Guard poker table (solid furniture), clear of hatch and center-south exit path.
local TABLE_C1, TABLE_R1 = 8, 7
local TABLE_C2, TABLE_R2 = 10, 8

-- Mine up-shaft (back to night cave / upper floor). Locked until dialogue.
local MINE_C1, MINE_R1 = 6, 5
local MINE_C2, MINE_R2 = 7, 5
-- Mine down-shaft (deeper floors). Away from the up door so they never share a tile.
local DOWN_C1, DOWN_R1 = 15, 10
local DOWN_C2, DOWN_R2 = 16, 10
-- Spawns stay off both door tiles (no bounce).
local MINE_ENTER_COL, MINE_ENTER_ROW = 10, 8
local MINE_RETURN_COL, MINE_RETURN_ROW = 9, 7
local MINE_AFTER_UP_COL, MINE_AFTER_UP_ROW = 12, 8
local MINE_AFTER_DOWN_COL, MINE_AFTER_DOWN_ROW = 10, 8

local MAX_MINE_FLOORS = 5
local WALK_BEFORE_FIGHT = 90   -- pixels walked on a floor before next cave fight

local active = false
local mineActive = false
local mineUnlocked = false
local mineFloor = 0           -- 0 = not in mine; 1 .. MAX_MINE_FLOORS
local floorWave = {}          -- beast ids queued for this floor
local floorNext = 1           -- next fight index in floorWave
local floorCleared = false
local mineWalk = 0
local seenCave = {}           -- ids already used this dive (prefer fresh picks)
local mineNotice = nil        -- short on-screen tip

-- Poker progress toward unlocking the mine (persists while in this area).
local pokerWins = 0
local anyGuardBusted = false

-- Dialogue after the poker unlock condition.
local dialogue = nil   -- { lines = {...}, index = 1 } or nil

-- Five hard-hat guards. Personalities reuse the existing 15 names.
local guards = {
    {
        id = "guard_red", short = "赤", label = "安全员·赤",
        col = 7, row = 6,
        hat = {0.85, 0.22, 0.16}, body = {0.55, 0.28, 0.22}, accent = {0.90, 0.55, 0.20},
        personality = "勇猛", coolness = 8,
        color = {0.55, 0.28, 0.22},
        pokerPoints = nil,
    },
    {
        id = "guard_slate", short = "岩", label = "安全员·岩",
        col = 11, row = 6,
        hat = {0.90, 0.72, 0.18}, body = {0.42, 0.44, 0.48}, accent = {0.20, 0.75, 0.55},
        personality = "稳重", coolness = 5,
        color = {0.42, 0.44, 0.48},
        pokerPoints = nil,
    },
    {
        id = "guard_teal", short = "潮", label = "安全员·潮",
        col = 11, row = 9,
        hat = {0.90, 0.72, 0.18}, body = {0.18, 0.48, 0.58}, accent = {0.35, 0.85, 0.90},
        personality = "机敏", coolness = 7,
        color = {0.18, 0.48, 0.58},
        pokerPoints = nil,
    },
    {
        id = "guard_moss", short = "苔", label = "安全员·苔",
        col = 7, row = 9,
        hat = {0.90, 0.72, 0.18}, body = {0.32, 0.48, 0.30}, accent = {0.55, 0.78, 0.35},
        personality = "谨慎", coolness = 4,
        color = {0.32, 0.48, 0.30},
        pokerPoints = nil,
    },
    {
        id = "guard_violet", short = "荧", label = "安全员·荧",
        col = 9, row = 9,
        hat = {0.90, 0.72, 0.18}, body = {0.28, 0.22, 0.48}, accent = {0.75, 0.95, 0.35},
        personality = "冷酷", coolness = 9,
        color = {0.28, 0.22, 0.48},
        pokerPoints = nil,
    },
}

local DIALOGUE_LINES = {
    "安全员·岩：牌桌上你站得住。矿道也一样，别乱来。",
    "安全员·赤：往下有塌方和暗水。看见亮着的矿才准挖。",
    "安全员·荧：核灯灭的地方不要钻。被我们抓到就赶回上层。",
    "安全员·潮：地门往下的口子给你开了。原路还能上来。",
    "安全员·苔：去吧。回来的时候……最好还站得住。",
}

local function tileSize()
    return map.tileSize
end

local function tilePx(col, row)
    local t = tileSize()
    return (col - 1) * t, (row - 1) * t
end

local function tileCenter(col, row)
    local t = tileSize()
    return (col - 0.5) * t - 16, (row - 0.5) * t - 16
end

local function tileOf(px, py)
    local t = tileSize()
    return math.floor(px / t) + 1, math.floor(py / t) + 1
end

local function box(x, y, w, h)
    love.graphics.rectangle("fill", x, y, w, h)
end

local function inRect(col, row, c1, r1, c2, r2)
    return col >= c1 and col <= c2 and row >= r1 and row <= r2
end

local function inHatch(col, row)
    return inRect(col, row, HATCH_C1, HATCH_R1, HATCH_C2, HATCH_R2)
end

local function inMineDoor(col, row)
    return inRect(col, row, MINE_C1, MINE_R1, MINE_C2, MINE_R2)
end

local function inDownDoor(col, row)
    return inRect(col, row, DOWN_C1, DOWN_R1, DOWN_C2, DOWN_R2)
end

local function inTable(col, row)
    return inRect(col, row, TABLE_C1, TABLE_R1, TABLE_C2, TABLE_R2)
end

local function dist2(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

local function dist2ToTiles(px, py, c1, r1, c2, r2)
    local t = tileSize()
    local left = (c1 - 1) * t
    local top = (r1 - 1) * t
    local right = c2 * t
    local bottom = r2 * t
    local cx = math.max(left, math.min(px, right))
    local cy = math.max(top, math.min(py, bottom))
    return dist2(px, py, cx, cy)
end

function night_cave.isActive()
    return active and (not mineActive)
end

function night_cave.isMine()
    return active and mineActive
end

function night_cave.isInSecondArea()
    return active
end

function night_cave.hatchCols()
    return HATCH_C1, HATCH_R1, HATCH_C2, HATCH_R2
end

function night_cave.guards()
    return guards
end

function night_cave.pokerWins()
    return pokerWins
end

function night_cave.notePlayerWin()
    pokerWins = pokerWins + 1
    print("安全员桌：玩家累计胜场 " .. pokerWins)
end

function night_cave.noteGuardBust(name)
    anyGuardBusted = true
    print("安全员桌：赢光了 " .. (name or "?"))
end

function night_cave.canOfferDialogue()
    return pokerWins >= 3 or anyGuardBusted
end

function night_cave.isMineUnlocked()
    return mineUnlocked
end

function night_cave.partnerFlags()
    local followers = require("followers")
    local flags = { attack = false, defense = false, speed = false }
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f and flags[f.role] ~= nil then
            flags[f.role] = true
        end
    end
    return flags
end

function night_cave.isUnlocked()
    local f = night_cave.partnerFlags()
    return f.attack and f.defense and f.speed
end

function night_cave.lockHint()
    local f = night_cave.partnerFlags()
    local need = {}
    if not f.attack then need[#need + 1] = "红色攻击伙伴" end
    if not f.defense then need[#need + 1] = "黑色防御伙伴" end
    if not f.speed then need[#need + 1] = "蓝色速度伙伴" end
    if #need == 0 then
        return "地门已开。站上去进入夜光洞窟。"
    end
    return "地门未开：还需要" .. table.concat(need, "、") .. "。"
end

function night_cave.isHatchTile(col, row)
    return inHatch(col, row)
end

function night_cave.atTavernHatch(player)
    if active then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return inHatch(col, row)
end

function night_cave.atReturnHatch(player)
    if not active or mineActive then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return inHatch(col, row)
end

function night_cave.atMineDoor(player)
    if not active or mineActive then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return inMineDoor(col, row)
end

function night_cave.atMineReturn(player)
    if not mineActive then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return inMineDoor(col, row)
end

function night_cave.isFloorTile(col, row)
    return col >= FLOOR_C1 and col <= FLOOR_C2
        and row >= FLOOR_R1 and row <= FLOOR_R2
end

function night_cave.isFurnitureTile(col, row)
    return inTable(col, row)
end

function night_cave.isSolidTile(col, row)
    if inHatch(col, row) or inMineDoor(col, row) then
        return false
    end
    if inTable(col, row) then
        return true
    end
    return not night_cave.isFloorTile(col, row)
end

local function overlapsSolid(x, y, size)
    local t = tileSize()
    local c1 = math.floor(x / t) + 1
    local r1 = math.floor(y / t) + 1
    local c2 = math.floor((x + size - 1) / t) + 1
    local r2 = math.floor((y + size - 1) / t) + 1
    for row = r1, r2 do
        for col = c1, c2 do
            if mineActive then
                -- Mine floor: walls solid; up/down shafts walkable; no poker table.
                if inMineDoor(col, row) or inDownDoor(col, row) then
                    -- walkable
                elseif not night_cave.isFloorTile(col, row) then
                    return true
                end
            else
                if night_cave.isSolidTile(col, row) then
                    return true
                end
            end
        end
    end
    return false
end

function night_cave.blocksPlayer(player)
    if not active then
        return false
    end
    return overlapsSolid(player.x, player.y, player.size)
end

function night_cave.blocksWander(x, y, size)
    if not active then
        return false
    end
    return overlapsSolid(x, y, size)
end

function night_cave.enter(player)
    active = true
    mineActive = false
    dialogue = nil
    player.x, player.y = tileCenter(ENTER_COL, ENTER_ROW)
    print("进入夜光洞窟")
end

function night_cave.leave(player)
    active = false
    mineActive = false
    dialogue = nil
    player.x, player.y = tileCenter(RETURN_COL, RETURN_ROW)
    print("返回洞穴酒馆")
end

local function resetDiveSeen()
    seenCave = {}
end

local function clearFloorFight()
    floorWave = {}
    floorNext = 1
    floorCleared = false
    mineWalk = 0
end

local function prepareFloor(n)
    mineFloor = n
    clearFloorFight()
    local count = love.math.random(1, 3)
    if night_cave.TEST_FORCE_WAVE_COUNT then
        count = night_cave.TEST_FORCE_WAVE_COUNT
    end
    -- Prefer unused cave beasts this dive; refill from full pool if needed.
    local avoid = {}
    for id, _ in pairs(seenCave) do
        avoid[id] = true
    end
    local picked = {}
    for i = 1, count do
        local b = beasts.pickCave(avoid)
        floorWave[#floorWave + 1] = b.id
        picked[#picked + 1] = b.name
        avoid[b.id] = true
        seenCave[b.id] = true
    end
    mineNotice = string.format(
        "第 %d 层：本层有 %d 只洞穴怪。走走就会遇上。",
        mineFloor, #floorWave)
    print(string.format(
        "矿区第 %d 层准备：%d 只 → %s",
        mineFloor, #floorWave, table.concat(picked, "、")))
end

function night_cave.mineFloor()
    return mineFloor
end

function night_cave.maxMineFloors()
    return MAX_MINE_FLOORS
end

function night_cave.isFloorCleared()
    return floorCleared
end

function night_cave.floorProgress()
    local total = #floorWave
    local done = math.max(0, floorNext - 1)
    if floorCleared then
        done = total
    end
    return done, total
end

function night_cave.enterMine(player)
    if not mineUnlocked then
        return false
    end
    mineActive = true
    dialogue = nil
    resetDiveSeen()
    prepareFloor(1)
    player.x, player.y = tileCenter(MINE_ENTER_COL, MINE_ENTER_ROW)
    print("进入矿区第 1 层")
    return true
end

function night_cave.leaveMine(player)
    mineActive = false
    mineFloor = 0
    clearFloorFight()
    resetDiveSeen()
    mineNotice = nil
    player.x, player.y = tileCenter(MINE_RETURN_COL, MINE_RETURN_ROW)
    print("返回夜光洞窟")
end

function night_cave.goMineUp(player)
    if not mineActive then
        return "none"
    end
    if mineFloor <= 1 then
        night_cave.leaveMine(player)
        return "night"
    end
    -- Upper floors already cleared on the way down stay clear (no re-fight).
    mineFloor = mineFloor - 1
    clearFloorFight()
    floorCleared = true
    player.x, player.y = tileCenter(MINE_AFTER_UP_COL, MINE_AFTER_UP_ROW)
    mineNotice = string.format("回到第 %d 层（已打通，可再向下或继续往上）。", mineFloor)
    print("矿区回到第 " .. mineFloor .. " 层（已打通）")
    return "floor"
end

function night_cave.goMineDown(player)
    if not mineActive or not floorCleared then
        return false
    end
    if mineFloor >= MAX_MINE_FLOORS then
        mineNotice = "已经是最深层，只能往回走。"
        return false
    end
    prepareFloor(mineFloor + 1)
    player.x, player.y = tileCenter(MINE_AFTER_DOWN_COL, MINE_AFTER_DOWN_ROW)
    print("进入矿区第 " .. mineFloor .. " 层")
    return true
end

function night_cave.atMineDown(player)
    if not mineActive then
        return false
    end
    local col, row = tileOf(player.x + player.size / 2, player.y + player.size / 2)
    return inDownDoor(col, row)
end

function night_cave.canGoDeeper()
    return mineActive and floorCleared and mineFloor < MAX_MINE_FLOORS
end

-- Walk on the mine floor; after enough steps, unlock the next queued fight.
function night_cave.addMineWalk(pixels)
    if not mineActive or floorCleared then
        return
    end
    if floorNext > #floorWave then
        return
    end
    mineWalk = mineWalk + pixels
end

function night_cave.popMineEncounter()
    if not mineActive or floorCleared then
        return nil
    end
    if floorNext > #floorWave then
        return nil
    end
    local need = WALK_BEFORE_FIGHT
    if night_cave.TEST_INSTANT_WAVE then
        need = 0
    end
    if mineWalk < need then
        return nil
    end
    local id = floorWave[floorNext]
    local b = beasts.get(id)
    mineWalk = 0
    mineNotice = string.format(
        "第 %d 层遭遇（%d/%d）：%s",
        mineFloor, floorNext, #floorWave, b and b.name or id)
    print(mineNotice)
    return b
end

-- win / run：本场打完，进入下一只；lose：同一只还可以再遇。
function night_cave.onMineBattleFinished(result)
    if not mineActive then
        return
    end
    if result == "lose" then
        mineWalk = 0
        mineNotice = "被打退了。再走走会再次遇上同一只。"
        return
    end
    -- win or run both clear this slot
    floorNext = floorNext + 1
    mineWalk = 0
    if floorNext > #floorWave then
        floorCleared = true
        if mineFloor >= MAX_MINE_FLOORS then
            mineNotice = "本层洞穴怪已清空。这里是最深层，只能往回走。"
        else
            mineNotice = "本层洞穴怪已清空。可以走东南的↓口继续向下。"
        end
        print("矿区第 " .. mineFloor .. " 层已清空")
    else
        mineNotice = string.format(
            "还剩 %d 只。再走走会遇上下一只。",
            #floorWave - floorNext + 1)
    end
end

function night_cave.mineNotice()
    return mineNotice
end

function night_cave.clearMineNotice()
    mineNotice = nil
end

function night_cave.startDialogue()
    dialogue = { lines = DIALOGUE_LINES, index = 1 }
    print("开始安全员对话")
end

function night_cave.isDialogueOpen()
    return dialogue ~= nil
end

function night_cave.advanceDialogue()
    if not dialogue then
        return
    end
    dialogue.index = dialogue.index + 1
    if dialogue.index > #dialogue.lines then
        dialogue = nil
        mineUnlocked = true
        print("对话结束：矿区入口已开放")
    end
end

function night_cave.dialogueLine()
    if not dialogue then
        return nil
    end
    return dialogue.lines[dialogue.index]
end

-- Near the poker table: open guard poker. Range matches tavern tables.
function night_cave.actionTarget(player)
    if mineActive or dialogue then
        return nil
    end
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local d = dist2ToTiles(px, py, TABLE_C1, TABLE_R1, TABLE_C2, TABLE_R2)
    if d <= 56 * 56 then
        return "guard_table", 6
    end
    return nil
end

function night_cave.drawTavernHatch(font)
    local x, y = tilePx(HATCH_C1, HATCH_R1)
    local w = (HATCH_C2 - HATCH_C1 + 1) * tileSize()
    local h = (HATCH_R2 - HATCH_R1 + 1) * tileSize()
    local open = night_cave.isUnlocked()

    love.graphics.setColor(0.08, 0.10, 0.18)
    box(x + 2, y + 2, w - 4, h - 4)
    if open then
        love.graphics.setColor(0.15, 0.45, 0.85)
        box(x + 6, y + 6, w - 12, h - 12)
        love.graphics.setColor(0.35, 0.85, 1.0)
        box(x + 10, y + 10, w - 20, 4)
        box(x + 10, y + h - 14, w - 20, 4)
        box(x + 10, y + 14, 4, h - 28)
        box(x + w - 14, y + 14, 4, h - 28)
    else
        love.graphics.setColor(0.22, 0.24, 0.30)
        box(x + 6, y + 6, w - 12, h - 12)
        love.graphics.setColor(0.40, 0.42, 0.48)
        box(x + 10, y + 12, w - 20, 6)
        box(x + 10, y + h - 18, w - 20, 6)
    end

    if font then
        love.graphics.setFont(font)
        local label = open and "地门↓" or "地门"
        local tw = font:getWidth(label)
        love.graphics.setColor(0, 0, 0, 0.55)
        box(x + (w - tw) / 2 - 4, y - 18, tw + 8, 16)
        love.graphics.setColor(0.80, 0.90, 1.0)
        love.graphics.print(label, x + (w - tw) / 2, y - 16)
    end
end

local function drawKerakOre(px, py, rich)
    love.graphics.setColor(0.10, 0.55, 0.70)
    box(px + 10, py + 8, 8, 14)
    love.graphics.setColor(0.05, 0.90, 0.55)
    box(px + 12, py + 6, 4, 8)
    love.graphics.setColor(0.55, 0.98, 0.40)
    box(px + 13, py + 4, 2, 4)
    love.graphics.setColor(0.14, 0.72, 0.85)
    box(px + 20, py + 16, 6, 10)
    love.graphics.setColor(0.00, 0.96, 0.32)
    box(px + 21, py + 14, 3, 5)
    if rich then
        love.graphics.setColor(0.09, 0.88, 0.66)
        box(px + 4, py + 18, 5, 9)
        love.graphics.setColor(0.70, 1.0, 0.35)
        box(px + 26, py + 8, 4, 7)
    end
end

-- Draw a guard at pixel top-left of its 32x32 box (poker seats reuse this).
function night_cave.drawGuardSprite(x, y, g)
    local function p(px, py, pw, ph)
        box(x + px, y + py, pw, ph)
    end
    love.graphics.setColor(0, 0, 0, 0.35)
    box(x + 4, y + 28, 24, 4)
    local br, bg, bb = g.body[1], g.body[2], g.body[3]
    love.graphics.setColor(br * 0.45, bg * 0.45, bb * 0.45)
    p(6, 10, 20, 16); p(4, 14, 6, 10); p(22, 14, 6, 10); p(8, 24, 6, 8); p(18, 24, 6, 8)
    love.graphics.setColor(br, bg, bb)
    p(7, 11, 18, 14); p(5, 15, 4, 8); p(23, 15, 4, 8); p(9, 25, 4, 6); p(19, 25, 4, 6)
    local ar, ag, ab = g.accent[1], g.accent[2], g.accent[3]
    love.graphics.setColor(ar, ag, ab)
    p(12, 16, 8, 6)
    local hr, hg, hb = g.hat[1], g.hat[2], g.hat[3]
    love.graphics.setColor(hr * 0.55, hg * 0.55, hb * 0.55)
    p(7, 2, 18, 10); p(5, 8, 22, 4)
    love.graphics.setColor(hr, hg, hb)
    p(8, 3, 16, 8); p(6, 9, 20, 2)
    love.graphics.setColor(math.min(1, hr + 0.15), math.min(1, hg + 0.15), math.min(1, hb + 0.10))
    p(14, 1, 4, 6)
    love.graphics.setColor(1, 1, 1)
    p(11, 12, 3, 3); p(18, 12, 3, 3)
    love.graphics.setColor(0.10, 0.10, 0.10)
    p(12, 13, 2, 2); p(19, 13, 2, 2)
end

local function drawGuard(g)
    local x, y = tileCenter(g.col, g.row)
    night_cave.drawGuardSprite(x, y, g)
end

local function drawPokerTable(font)
    local x, y = tilePx(TABLE_C1, TABLE_R1)
    local t = tileSize()
    local w = (TABLE_C2 - TABLE_C1 + 1) * t
    local h = (TABLE_R2 - TABLE_R1 + 1) * t
    love.graphics.setColor(0.18, 0.16, 0.15)
    box(x, y, w, h)
    love.graphics.setColor(0.32, 0.30, 0.28)
    box(x + 4, y + 4, w - 8, h - 8)
    love.graphics.setColor(0.08, 0.28, 0.18)
    box(x + 10, y + 10, w - 20, h - 20)
    love.graphics.setColor(0.12, 0.40, 0.24)
    box(x + 14, y + 14, w - 28, h - 28)
    -- Mini card marks
    love.graphics.setColor(0.96, 0.94, 0.86)
    box(x + 28, y + 28, 10, 14)
    box(x + 44, y + 28, 10, 14)
    box(x + 60, y + 28, 10, 14)
    love.graphics.setColor(0.75, 0.12, 0.12)
    box(x + 30, y + 32, 4, 4)
    love.graphics.setColor(0.12, 0.12, 0.14)
    box(x + 46, y + 32, 4, 4)
    if font then
        love.graphics.setFont(font)
        local label = "安全员桌"
        local tw = font:getWidth(label)
        love.graphics.setColor(0, 0, 0, 0.55)
        box(x + (w - tw) / 2 - 4, y + h + 2, tw + 8, 16)
        love.graphics.setColor(0.95, 0.92, 0.80)
        love.graphics.print(label, x + (w - tw) / 2, y + h + 4)
    end
end

local function drawMineDoor(font, fromMine)
    local x, y = tilePx(MINE_C1, MINE_R1)
    local t = tileSize()
    local w = (MINE_C2 - MINE_C1 + 1) * t
    local h = (MINE_R2 - MINE_R1 + 1) * t
    love.graphics.setColor(0.06, 0.08, 0.10)
    box(x + 2, y + 2, w - 4, h - 4)
    if mineUnlocked or fromMine then
        love.graphics.setColor(0.20, 0.55, 0.35)
        box(x + 6, y + 6, w - 12, h - 12)
        love.graphics.setColor(0.45, 0.95, 0.55)
        box(x + 12, y + 10, w - 24, 4)
        box(x + 12, y + h - 14, w - 24, 4)
        love.graphics.setColor(0.85, 0.95, 0.40)
        box(x + w / 2 - 3, y + 16, 6, h - 28)
    else
        love.graphics.setColor(0.16, 0.18, 0.22)
        box(x + 6, y + 6, w - 12, h - 12)
        love.graphics.setColor(0.35, 0.38, 0.42)
        box(x + 14, y + 14, w - 28, 8)
        box(x + 14, y + h - 22, w - 28, 8)
    end
    if font then
        love.graphics.setFont(font)
        local label
        if fromMine then
            if mineFloor <= 1 then
                label = "↑ 回洞窟"
            else
                label = "↑ 上一层"
            end
        else
            label = mineUnlocked and "矿区↓" or "矿区（锁）"
        end
        local tw = font:getWidth(label)
        love.graphics.setColor(0, 0, 0, 0.55)
        box(x + (w - tw) / 2 - 4, y - 18, tw + 8, 16)
        love.graphics.setColor(0.85, 1.0, 0.80)
        love.graphics.print(label, x + (w - tw) / 2, y - 16)
    end
end


local function drawDownDoor(font)
    if not mineActive then
        return
    end
    local x, y = tilePx(DOWN_C1, DOWN_R1)
    local tsz = tileSize()
    local w = (DOWN_C2 - DOWN_C1 + 1) * tsz
    local h = (DOWN_R2 - DOWN_R1 + 1) * tsz
    love.graphics.setColor(0.05, 0.06, 0.07)
    box(x + 2, y + 2, w - 4, h - 4)
    if floorCleared and mineFloor < MAX_MINE_FLOORS then
        love.graphics.setColor(0.35, 0.28, 0.12)
        box(x + 6, y + 6, w - 12, h - 12)
        love.graphics.setColor(0.95, 0.80, 0.35)
        box(x + 12, y + 10, w - 24, 4)
        box(x + 12, y + h - 14, w - 24, 4)
        love.graphics.setColor(0.95, 0.90, 0.45)
        box(x + w / 2 - 3, y + 16, 6, h - 28)
    else
        love.graphics.setColor(0.14, 0.14, 0.16)
        box(x + 6, y + 6, w - 12, h - 12)
        love.graphics.setColor(0.30, 0.30, 0.32)
        box(x + 14, y + 14, w - 28, 8)
    end
    if font then
        love.graphics.setFont(font)
        local label
        if mineFloor >= MAX_MINE_FLOORS then
            label = "最深层"
        elseif floorCleared then
            label = "↓ 下一层"
        else
            label = "↓（打完本层）"
        end
        local tw = font:getWidth(label)
        love.graphics.setColor(0, 0, 0, 0.55)
        box(x + (w - tw) / 2 - 4, y - 18, tw + 8, 16)
        love.graphics.setColor(0.95, 0.90, 0.70)
        love.graphics.print(label, x + (w - tw) / 2, y - 16)
    end
end

local function drawNightFloor(font)
    local t = tileSize()
    love.graphics.setColor(0.03, 0.04, 0.10)
    box(0, 0, map.pixelWidth(), map.pixelHeight())

    for row = 1, map.rows do
        for col = 1, map.cols do
            local px, py = tilePx(col, row)
            if night_cave.isFloorTile(col, row) then
                local shade = 0.10 + ((col * 5 + row * 3) % 4) * 0.02
                love.graphics.setColor(shade * 0.55, shade * 0.70, shade + 0.10)
                box(px, py, t, t)
                love.graphics.setColor(0.20, 0.45, 0.70)
                if ((col + row) % 3) == 0 then
                    box(px + 8, py + 12, 2, 2)
                end
                if ((col * 2 + row) % 5) == 0 then
                    box(px + 22, py + 24, 2, 2)
                end
            else
                local wall = 0.08 + ((col * 7 + row * 11) % 4) * 0.015
                love.graphics.setColor(wall, wall + 0.02, wall + 0.08)
                box(px, py, t, t)
                love.graphics.setColor(wall + 0.05, wall + 0.06, wall + 0.12)
                box(px + 6, py + 10, 18, 8)
            end
        end
    end

    local ores = { {4, 5}, {4, 8}, {18, 5}, {18, 9}, {6, 3}, {12, 3}, {15, 12}, {9, 12} }
    for _, o in ipairs(ores) do
        local ox, oy = tilePx(o[1], o[2])
        drawKerakOre(ox, oy, false)
    end

    local glows = { {6, 7}, {11, 8}, {16, 7}, {9, 10} }
    for _, g in ipairs(glows) do
        local px, py = tilePx(g[1], g[2])
        love.graphics.setColor(0.12, 0.35, 0.70, 0.55)
        box(px + 4, py + 4, t - 8, t - 8)
        love.graphics.setColor(0.25, 0.70, 0.95, 0.40)
        box(px + 12, py + 12, 10, 10)
    end

    drawPokerTable(font)
    drawMineDoor(font, false)

    -- Return hatch to tavern
    local hx, hy = tilePx(HATCH_C1, HATCH_R1)
    local hw = (HATCH_C2 - HATCH_C1 + 1) * t
    local hh = (HATCH_R2 - HATCH_R1 + 1) * t
    love.graphics.setColor(0.10, 0.12, 0.20)
    box(hx + 2, hy + 2, hw - 4, hh - 4)
    love.graphics.setColor(0.20, 0.50, 0.40)
    box(hx + 6, hy + 6, hw - 12, hh - 12)
    love.graphics.setColor(0.55, 0.95, 0.70)
    box(hx + 10, hy + 10, hw - 20, 4)
    box(hx + 10, hy + hh - 14, hw - 20, 4)

    for _, g in ipairs(guards) do
        drawGuard(g)
    end

    if font then
        love.graphics.setFont(font)
        local label = "地门↑ 回酒馆"
        local tw = font:getWidth(label)
        love.graphics.setColor(0, 0, 0, 0.55)
        box(hx + (hw - tw) / 2 - 4, hy - 18, tw + 8, 16)
        love.graphics.setColor(0.80, 1.0, 0.85)
        love.graphics.print(label, hx + (hw - tw) / 2, hy - 16)

        for _, g in ipairs(guards) do
            local gx, gy = tileCenter(g.col, g.row)
            local lw = font:getWidth(g.label)
            love.graphics.setColor(0, 0, 0, 0.55)
            box(gx + 16 - lw / 2 - 4, gy - 18, lw + 8, 16)
            love.graphics.setColor(0.92, 0.95, 0.80)
            love.graphics.print(g.label, gx + 16 - lw / 2, gy - 16)
        end

        local title = "夜光洞窟"
        local ttw = font:getWidth(title)
        love.graphics.setColor(0, 0, 0, 0.55)
        box(8, 8, ttw + 12, 18)
        love.graphics.setColor(0.55, 0.85, 1.0)
        love.graphics.print(title, 14, 10)
    end
end

local function drawMineFloor(font)
    local tsz = tileSize()
    local depth = math.max(1, mineFloor)
    local dark = 0.015 * (depth - 1)

    love.graphics.setColor(0.04 - dark * 0.5, 0.05 - dark * 0.5, 0.06 - dark * 0.3)
    box(0, 0, map.pixelWidth(), map.pixelHeight())

    for row = 1, map.rows do
        for col = 1, map.cols do
            local px, py = tilePx(col, row)
            if night_cave.isFloorTile(col, row) then
                local shade = 0.12 - dark + ((col * 2 + row * 7 + depth) % 4) * 0.025
                love.graphics.setColor(shade, shade - 0.02, shade - 0.04)
                box(px, py, tsz, tsz)
                love.graphics.setColor(0.08, 0.08, 0.08)
                if row >= 6 and row <= 9 then
                    box(px + 6, py + 18, 28, 3)
                    box(px + 6, py + 26, 28, 3)
                end
            else
                local wall = 0.10 - dark + ((col * 5 + row * 3) % 5) * 0.02
                love.graphics.setColor(wall, wall - 0.01, wall - 0.02)
                box(px, py, tsz, tsz)
                love.graphics.setColor(wall + 0.06, wall + 0.05, wall + 0.03)
                box(px + 4, py + 8, 14, 10)
                box(px + 20, py + 18, 12, 8)
            end
        end
    end

    -- Deeper floors show a few more ore clusters.
    local ores = {
        {4, 4}, {4, 6}, {4, 9}, {4, 11},
        {18, 4}, {18, 7}, {18, 10},
        {8, 3}, {11, 3}, {14, 3},
        {8, 12}, {12, 12}, {15, 12},
        {6, 8}, {13, 6}, {15, 9},
    }
    if depth >= 3 then
        ores[#ores + 1] = {9, 7}
        ores[#ores + 1] = {12, 9}
    end
    if depth >= 5 then
        ores[#ores + 1] = {10, 5}
        ores[#ores + 1] = {14, 8}
    end
    for _, o in ipairs(ores) do
        local ox, oy = tilePx(o[1], o[2])
        drawKerakOre(ox, oy, true)
    end

    for _, c in ipairs({ 9, 12, 15 }) do
        local px, py = tilePx(c, 5)
        love.graphics.setColor(0.28, 0.18, 0.10)
        box(px + 16, py, 6, 80)
        love.graphics.setColor(0.36, 0.24, 0.12)
        box(px + 4, py + 8, 30, 5)
    end

    drawMineDoor(font, true)
    drawDownDoor(font)

    if font then
        love.graphics.setFont(font)
        -- Right side so the left status HUD does not cover floor info.
        local title = string.format("矿区巷道 · 第 %d / %d 层", mineFloor, MAX_MINE_FLOORS)
        local ttw = font:getWidth(title)
        local tx = 800 - ttw - 20
        love.graphics.setColor(0, 0, 0, 0.55)
        box(tx - 6, 8, ttw + 12, 18)
        love.graphics.setColor(0.70, 0.95, 0.55)
        love.graphics.print(title, tx, 10)
        local done, total = night_cave.floorProgress()
        local prog
        if total == 0 then
            prog = "本层已打通。"
        elseif floorCleared then
            prog = string.format("本层洞穴怪 %d/%d（已清空）", total, total)
        else
            prog = string.format("本层洞穴怪进度 %d/%d（走走会遇怪）", done, total)
        end
        local pw = font:getWidth(prog)
        local px = 800 - pw - 20
        love.graphics.setColor(0, 0, 0, 0.50)
        box(px - 6, 30, pw + 12, 18)
        love.graphics.setColor(0.80, 0.85, 0.75)
        love.graphics.print(prog, px, 32)
        if mineNotice then
            local nw = font:getWidth(mineNotice)
            local nx = math.max(8, 800 - nw - 20)
            love.graphics.setColor(0, 0, 0, 0.60)
            box(nx - 6, 52, nw + 12, 18)
            love.graphics.setColor(0.95, 0.90, 0.55)
            love.graphics.print(mineNotice, nx, 54)
        end
    end
end

function night_cave.draw(font)
    if mineActive then
        drawMineFloor(font)
    else
        drawNightFloor(font)
    end
end

function night_cave.drawDialogue(font)
    if not dialogue then
        return
    end
    local line = dialogue.lines[dialogue.index] or ""
    local fs = font
    if fs then love.graphics.setFont(fs) end
    local tw = fs and fs:getWidth(line) or (#line * 8)
    local barW = math.max(420, math.min(740, tw + 40))
    local barH = 64
    local barX = (800 - barW) / 2
    local barY = 600 - 88
    love.graphics.setColor(0, 0, 0, 0.82)
    box(barX, barY, barW, barH)
    love.graphics.setColor(0.95, 0.92, 0.80)
    love.graphics.print(line, barX + 16, barY + 12)
    love.graphics.setColor(0.80, 0.75, 0.55)
    local tip = string.format("E / 空格 下一句（%d/%d）", dialogue.index, #dialogue.lines)
    love.graphics.print(tip, barX + 16, barY + 36)
end

function night_cave.inspectHint(player)
    if not active then
        return nil
    end
    if dialogue then
        return nil
    end
    if mineActive then
        if night_cave.atMineReturn(player) then
            if mineFloor <= 1 then
                return "↑口：站上去返回夜光洞窟。"
            end
            return "↑口：站上去回到上一层。"
        end
        if night_cave.atMineDown(player) then
            if mineFloor >= MAX_MINE_FLOORS then
                return "最深层了，不能再往下。"
            end
            if floorCleared then
                return "↓口已开。站上去进入下一层。"
            end
            return "↓口还锁着。先打完本层全部洞穴怪。"
        end
        return nil
    end
    if night_cave.atReturnHatch(player) then
        return "地门：站上去返回洞穴酒馆。"
    end
    local md = dist2ToTiles(player.x + player.size / 2, player.y + player.size / 2,
        MINE_C1, MINE_R1, MINE_C2, MINE_R2)
    if md <= 52 * 52 then
        if mineUnlocked then
            return "矿区入口已开。站到入口格进入矿区巷道。"
        end
        return "矿区入口锁着。先在安全员桌上证明自己（赢光一人或累计胜 3 场后对话）。"
    end
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local td = dist2ToTiles(px, py, TABLE_C1, TABLE_R1, TABLE_C2, TABLE_R2)
    if td <= 56 * 56 then
        return "安全员桌。按 E 邀请安全员打牌（可不满员）。"
    end
    for _, g in ipairs(guards) do
        local gx, gy = tileCenter(g.col, g.row)
        local dx, dy = px - (gx + 16), py - (gy + 16)
        if dx * dx + dy * dy <= 56 * 56 then
            return g.label .. "（" .. g.personality .. "）：值守中。走到牌桌按 E 开局。"
        end
    end
    return nil
end

-- Test aids (always nil after tests).
night_cave.TEST_SHOW_ROSTER = nil
night_cave.TEST_START_IN_NIGHT = nil
night_cave.TEST_MINE_UNLOCKED = nil
night_cave.TEST_POKER_WINS = nil
night_cave.TEST_FORCE_DIALOGUE = nil
night_cave.TEST_START_IN_MINE = nil
night_cave.TEST_FORCE_WAVE_COUNT = nil
night_cave.TEST_INSTANT_WAVE = nil
night_cave.TEST_MINE_FLOOR = nil

function night_cave.applyTestAids(player)
    if night_cave.TEST_MINE_UNLOCKED or night_cave.TEST_START_IN_MINE then
        mineUnlocked = true
    end
    if night_cave.TEST_POKER_WINS then
        pokerWins = night_cave.TEST_POKER_WINS
    end
    if night_cave.TEST_FORCE_DIALOGUE then
        anyGuardBusted = true
    end
    if night_cave.TEST_START_IN_NIGHT and player then
        -- Caller should already be inside cave interior.
        night_cave.enter(player)
    end
    if night_cave.TEST_START_IN_MINE and player then
        night_cave.enter(player)
        night_cave.enterMine(player)
        local n = night_cave.TEST_MINE_FLOOR
        if type(n) == "number" and n >= 1 then
            -- Jump to a cleared floor for door / deepest tests.
            mineFloor = math.min(MAX_MINE_FLOORS, math.floor(n))
            clearFloorFight()
            floorCleared = true
            mineNotice = nil
            print("TEST_MINE_FLOOR -> " .. mineFloor .. " cleared")
        end
    end
end

function night_cave.drawRoster(fonts)
    love.graphics.setColor(0.08, 0.09, 0.14)
    box(0, 0, 800, 600)
    local small = fonts and fonts.small
    local medium = fonts and fonts.medium
    if medium then love.graphics.setFont(medium) end
    love.graphics.setColor(0.85, 0.95, 1.0)
    love.graphics.print("第二区域 15 只（洞穴六 + 速度九）· 不进荒野草丛", 16, 10)
    local beasts = require("beasts")
    local list = beasts.caveList
    local scale = 2
    local gap_x, gap_y = 96, 120
    for i, b in ipairs(list) do
        local col = (i - 1) % 8
        local row = math.floor((i - 1) / 8)
        local x = 20 + col * gap_x
        local y = 50 + row * (gap_y + 40)
        love.graphics.setColor(0.12, 0.14, 0.20)
        box(x - 4, y - 4, 32 * scale + 8, 32 * scale + 8)
        sprites.drawBeast(x, y, scale, b.color, b.id)
        if small then
            love.graphics.setFont(small)
            love.graphics.setColor(0.90, 0.92, 0.85)
            love.graphics.print(b.name, x - 2, y + 32 * scale + 4)
            love.graphics.setColor(0.70, 0.75, 0.80)
            love.graphics.print(string.format("%d/%d/%d/%d", b.hp, b.atk, b.def, b.spd), x - 2, y + 32 * scale + 20)
        end
    end
end

return night_cave
