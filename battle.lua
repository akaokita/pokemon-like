-- Both living heroes stand on the player's side (2v1). No opening pick menu.
-- Each round, every living field member and the enemy act in speed order.
-- Ties: player side first, then field order. Key 4 still sends a partner
-- into an empty slot (max 2 on the field). Damage formula is unchanged.
--
-- Keyboard:
--   1  whip attack     2  defend     3  run
--   4  send a party partner into an empty field slot
--   5  use food from the bag (heals the current actor, uses their turn)
--   Space / Enter / Z  continue after a turn, or return to the map
-- Mouse: click the same buttons, or click anywhere to continue.
--
-- Button boxes (for click tests):
--   鞭打  (40, 510)-(270, 580)
--   举盾  (285, 510)-(515, 580)
--   逃跑  (530, 510)-(760, 580)
--   换人  (40, 474)-(270, 504)   only when the party has members
--   食物  (285, 474)-(515, 504)  or (40, 474)-(270, 504) if no party

local beasts = require("beasts")
local sprites = require("sprites")
local team = require("team")
local heroes = require("heroes")
local shop = require("shop")
local inventory = require("inventory")
local music = require("music")

local battle = {}

-- Formulas (kept as named constants so they are easy to read):
--   damage              = max(1, atk - floor(def / 3))
--   defend              = incoming damage is halved (floor), may be 0
--   run success         = 50%
--   Huoya 自我强化      = atk and def +20% of battle-start base, stacks to 3
--   Yanjia 自我强化     = own def +20% of base, target atk -10% of base, stacks to 3
--   Fengyi 节奏扰乱     = that target cannot use the same move twice in a row
--   win reward          = 10 exp and 5 points
local DEFEND_FACTOR = 0.5
local RUN_CHANCE = 0.50
local WIN_EXP = 10
local WIN_POINTS = 5
local BUFF_CAP = 3
local HUOYA_BONUS = 20          -- percent of base atk and def per stack
local YANJIA_DEF_BONUS = 20     -- percent of base def per stack
local YANJIA_ATK_DOWN = 10      -- percent of the target's base atk per stack
local FIELD_MAX = 2

-- Testing aids only. Keep these nil / unset for normal play.
-- TEST_FORCE_RUN:   true = always escape, false = always fail, nil = 50%.
-- TEST_FORCE_BEAST: "attack" or "special" to force the AI, nil = 50/50 random.
battle.TEST_FORCE_RUN = nil
battle.TEST_FORCE_BEAST = nil
-- Testing aid only. When true, the wild beast starts at 1 HP so a fight
-- can be finished in one whip. Keep this nil/false for normal play.
battle.TEST_WEAK_ENEMY = nil

local fonts
local state = "idle"   -- idle, choose, switch, item, wait, ended
local playerRef
local enemy
local logLines
local result           -- "win", "lose", "run"
local endedTimer

-- Up to two units on the player's side, plus the one currently choosing.
local field = {}
local fighter
local partnerHp
local hasTeam
local switchMust
local switchList
local switchCursor
local SWITCH_BUTTON = { x = 40, y = 474, w = 230, h = 30 }
local FOOD_BUTTON   = { x = 285, y = 474, w = 230, h = 30 }
local itemCursor = 1
local itemMessage = nil

local turnQueue
local turnIndex
local pendingAdvance

-- Sprite and info boxes for the two player-side slots, then the enemy.
local SLOT = {
    { sx = 36,  sy = 208, ix = 36,  iy = 48 },
    { sx = 200, sy = 208, ix = 200, iy = 48 },
}
local ENEMY_SLOT = { sx = 560, sy = 188, ix = 500, iy = 48 }

local BUTTONS = {
    { id = "attack", x = 40,  y = 510, w = 230, h = 70, key = "1", title = "1  鞭打", sub = "用触须攻击" },
    { id = "defend", x = 285, y = 510, w = 230, h = 70, key = "2", title = "2  举盾", sub = "本回合伤害减半" },
    { id = "run",    x = 530, y = 510, w = 230, h = 70, key = "3", title = "3  逃跑", sub = "50% 概率脱离" },
}

local function addLog(text)
    table.insert(logLines, text)
    print("[battle] " .. text)
end

local function calcDamage(atk, def)
    return math.max(1, atk - math.floor(def / 3))
end

local function scaleUp(base, percent, stacks)
    return math.max(1, math.floor(base * (100 + percent * stacks) / 100))
end

local function scaleDown(base, percent, stacks)
    return math.max(1, math.floor(base * (100 - percent * stacks) / 100))
end

local function unitAtk(u)
    return scaleDown(u.baseAtk, YANJIA_ATK_DOWN, u.atkDownStacks)
end

local function currentEnemyAtk()
    if enemy.role == "attack" then
        return scaleUp(enemy.baseAtk, HUOYA_BONUS, enemy.selfStacks)
    end
    return enemy.baseAtk
end

local function currentEnemyDef()
    if enemy.role == "attack" then
        return scaleUp(enemy.baseDef, HUOYA_BONUS, enemy.selfStacks)
    end
    if enemy.role == "defense" then
        return scaleUp(enemy.baseDef, YANJIA_DEF_BONUS, enemy.selfStacks)
    end
    return enemy.baseDef
end

local function livingField()
    local list = {}
    for _, u in ipairs(field) do
        if u.hp > 0 then
            list[#list + 1] = u
        end
    end
    return list
end

local function fieldVacancy()
    return #livingField() < FIELD_MAX
end

local function partnerRemaining(follower)
    if partnerHp[follower] ~= nil then
        return partnerHp[follower]
    end
    return follower.hp
end

local function isOnField(kind, ref)
    for _, u in ipairs(field) do
        if kind == "hero" and u.kind == "hero" and u.hero == ref then
            return true
        end
        if kind == "partner" and u.kind == "partner" and u.follower == ref then
            return true
        end
    end
    return false
end

local function sideHasLiving()
    for _, h in ipairs(heroes.list()) do
        if h.hp > 0 then
            return true
        end
    end
    for i = 1, team.count() do
        if partnerRemaining(team.member(i)) > 0 then
            return true
        end
    end
    return false
end

local function reservePartnersAlive()
    for i = 1, team.count() do
        local f = team.member(i)
        if partnerRemaining(f) > 0 and not isOnField("partner", f) then
            return true
        end
    end
    return false
end

local function syncHp(u)
    if u.kind == "hero" then
        u.hero.hp = u.hp
    else
        partnerHp[u.follower] = u.hp
    end
end

local function makeHeroFighter(h)
    return {
        kind = "hero",
        hero = h,
        name = h.name,
        model = h.model,
        hp = h.hp,
        maxHp = h.maxHp,
        atk = h.atk,
        def = h.def,
        spd = h.spd,
        baseAtk = h.atk,
        atkDownStacks = 0,
        lastAction = nil,
        repeatLock = false,
        defending = false,
    }
end

local function makePartnerFighter(f)
    return {
        kind = "partner",
        follower = f,
        name = f.name,
        id = f.id,
        color = f.color,
        hp = partnerRemaining(f),
        maxHp = f.hp,
        atk = f.atk,
        def = f.def,
        spd = f.spd,
        baseAtk = f.atk,
        atkDownStacks = 0,
        lastAction = nil,
        repeatLock = false,
        defending = false,
    }
end

local function placeOnField(u)
    -- Prefer an empty slot, otherwise replace the first fainted unit.
    for i = 1, #field do
        if field[i].hp <= 0 then
            field[i] = u
            return
        end
    end
    if #field < FIELD_MAX then
        field[#field + 1] = u
    end
end

local function specialAvailable()
    if enemy.role == "speed" then
        for _, u in ipairs(livingField()) do
            if not u.repeatLock then
                return true
            end
        end
        return false
    end
    return enemy.selfStacks < BUFF_CAP
end

local function pickBeastAction()
    if battle.TEST_FORCE_BEAST == "attack" then
        return "attack"
    end
    if battle.TEST_FORCE_BEAST == "special" then
        if specialAvailable() then
            return "special"
        end
        return "attack"
    end
    if not specialAvailable() then
        return "attack"
    end
    if love.math.random() < 0.5 then
        return "special"
    end
    return "attack"
end

local function rollRunSuccess()
    if battle.TEST_FORCE_RUN == true then
        return true
    end
    if battle.TEST_FORCE_RUN == false then
        return false
    end
    return love.math.random() < RUN_CHANCE
end

local function actionLocked(action)
    return fighter and fighter.repeatLock and fighter.lastAction == action
end

local function pickLivingTarget()
    local list = livingField()
    if #list == 0 then
        return nil
    end
    return list[love.math.random(#list)]
end

local function showSwitchButton()
    return hasTeam
end

local function buildSwitchList()
    switchList = {}
    for i = 1, team.count() do
        local f = team.member(i)
        local hp = partnerRemaining(f)
        if hp > 0 and not isOnField("partner", f) then
            switchList[#switchList + 1] = {
                kind = "partner",
                follower = f,
                name = f.name,
                hp = hp,
                maxHp = f.hp,
                atk = f.atk,
                def = f.def,
                spd = f.spd,
            }
        end
    end
    if switchCursor < 1 then
        switchCursor = 1
    end
    if switchCursor > #switchList and #switchList > 0 then
        switchCursor = #switchList
    end
end

local beginCurrentTurn
local startRound
local afterUnitFaint

local function finish(kind)
    result = kind
    state = "ended"
    endedTimer = 0
    if kind == "win" then
        playerRef.exp = playerRef.exp + WIN_EXP
        playerRef.points = (playerRef.points or 0) + WIN_POINTS
        addLog(enemy.name .. " 倒下了！")
        addLog("战斗胜利！获得了 " .. WIN_EXP .. " 经验和 " .. WIN_POINTS .. " 积分。")
        addLog("按 Enter 继续。")
    elseif kind == "lose" then
        addLog("所有出战者都倒下了……战斗失败。")
        addLog("生命已恢复。按 Enter 返回地图。")
    elseif kind == "run" then
        addLog("按 Enter 返回地图。")
    end
end

local function waitToAdvance()
    pendingAdvance = true
    state = "wait"
    addLog("按 Enter 继续。")
end

function afterUnitFaint(u)
    addLog(u.name .. " 倒下了！")
    if #livingField() > 0 then
        return
    end
    if not sideHasLiving() then
        finish("lose")
        return
    end
    -- No one left on the field, but a bench partner can still come in.
    switchMust = true
    switchCursor = 1
    state = "switch"
    buildSwitchList()
    addLog("请选择进入空位的伙伴。")
end

local function hurtUnit(u, dmg)
    u.hp = math.max(0, u.hp - dmg)
    syncHp(u)
end

local function applyBeastSpecial()
    if enemy.role == "attack" then
        enemy.selfStacks = enemy.selfStacks + 1
        addLog(enemy.name .. " 使出了自我强化！")
        addLog("攻击和防御各提升 20%。（" .. enemy.selfStacks .. "/" .. BUFF_CAP .. " 层）")
        return
    end
    local target = pickLivingTarget()
    if not target then
        return
    end
    if enemy.role == "defense" then
        enemy.selfStacks = enemy.selfStacks + 1
        target.atkDownStacks = target.atkDownStacks + 1
        addLog(enemy.name .. " 使出了自我强化！")
        addLog("防御提升 20%，" .. target.name .. "的攻击下降 10%。（"
            .. enemy.selfStacks .. "/" .. BUFF_CAP .. " 层）")
    elseif enemy.role == "speed" then
        local choices = {}
        for _, u in ipairs(livingField()) do
            if not u.repeatLock then
                choices[#choices + 1] = u
            end
        end
        if #choices > 0 then
            target = choices[love.math.random(#choices)]
        end
        target.repeatLock = true
        addLog(enemy.name .. " 使出了节奏扰乱！")
        addLog("本场战斗中，" .. target.name .. "不能连续使用同一招式。")
    end
end

local function applyBeastAttack()
    local target = pickLivingTarget()
    if not target then
        return
    end
    local dmg = calcDamage(currentEnemyAtk(), target.def)
    if target.defending then
        local reduced = math.floor(dmg * DEFEND_FACTOR)
        addLog(enemy.name .. " 发起攻击，对 " .. target.name
            .. " 造成了 " .. dmg .. " 点伤害。")
        addLog("举盾生效，实际只受到了 " .. reduced .. " 点伤害。")
        dmg = reduced
    else
        addLog(enemy.name .. " 发起攻击，对 " .. target.name
            .. " 造成了 " .. dmg .. " 点伤害。")
    end
    hurtUnit(target, dmg)
    if target.hp <= 0 then
        afterUnitFaint(target)
    end
end

local function resolveEnemyAction()
    local beastAction = pickBeastAction()
    if beastAction == "special" and specialAvailable() then
        applyBeastSpecial()
    else
        applyBeastAttack()
    end
end

local function healAmount(percent, maxHp)
    return math.max(1, math.floor(maxHp * percent / 100))
end

local function healFighter(amount)
    local after = math.min(fighter.maxHp, fighter.hp + amount)
    local gained = after - fighter.hp
    fighter.hp = after
    syncHp(fighter)
    return gained
end

function startRound()
    for _, u in ipairs(field) do
        u.defending = false
    end
    turnQueue = {}
    for i, u in ipairs(field) do
        if u.hp > 0 then
            turnQueue[#turnQueue + 1] = {
                side = "player",
                unit = u,
                spd = u.spd,
                order = i,
            }
        end
    end
    if enemy.hp > 0 then
        turnQueue[#turnQueue + 1] = {
            side = "enemy",
            unit = enemy,
            spd = enemy.spd,
            order = 100,
        }
    end
    table.sort(turnQueue, function(a, b)
        if a.spd ~= b.spd then
            return a.spd > b.spd
        end
        if a.side ~= b.side then
            return a.side == "player"
        end
        return a.order < b.order
    end)
    turnIndex = 1
    beginCurrentTurn()
end

function beginCurrentTurn()
    if state == "ended" then
        return
    end
    while turnIndex <= #turnQueue do
        local entry = turnQueue[turnIndex]
        if entry.side == "enemy" then
            if enemy.hp <= 0 then
                finish("win")
                return
            end
            resolveEnemyAction()
            if state == "ended" or state == "switch" then
                return
            end
            waitToAdvance()
            return
        end
        if entry.unit.hp > 0 then
            fighter = entry.unit
            state = "choose"
            addLog(fighter.name .. " 的回合。请选择招式：鞭打、举盾 或 逃跑。")
            return
        end
        turnIndex = turnIndex + 1
    end
    if enemy.hp <= 0 then
        finish("win")
        return
    end
    if #livingField() == 0 then
        if reservePartnersAlive() then
            switchMust = true
            switchCursor = 1
            state = "switch"
            buildSwitchList()
            addLog("请选择进入空位的伙伴。")
        else
            finish("lose")
        end
        return
    end
    startRound()
end

function battle.load(fontTable)
    fonts = fontTable
end

function battle.isActive()
    return state ~= "idle"
end

function battle.getState()
    return state, result
end

function battle.isEnded()
    return state == "ended"
end

function battle.getResult()
    return result
end

-- A small copy used after the battle ends (for the follow quiz).
function battle.getEnemyInfo()
    if not enemy then
        return nil
    end
    return {
        id = enemy.id,
        name = enemy.name,
        role = enemy.role,
        color = { enemy.color[1], enemy.color[2], enemy.color[3] },
    }
end

-- Leave the battle screen. Lose still restores the heroes' HP.
-- After a win, main.lua starts the follow quiz (or the "followers full" message).
function battle.leave()
    if state ~= "ended" then
        return
    end
    if result == "lose" then
        heroes.restoreAll()
    end
    music.endBattle()
    state = "idle"
    enemy = nil
    playerRef = nil
    fighter = nil
    field = {}
    partnerHp = nil
    result = nil
    turnQueue = nil
    pendingAdvance = false
    switchMust = false
    switchList = nil
    itemMessage = nil
    itemCursor = 1
end

function battle.start(player, beastTemplate)
    music.startBattle()
    playerRef = player
    enemy = beasts.spawn(beastTemplate)
    enemy.baseAtk = enemy.atk
    enemy.baseDef = enemy.def
    enemy.selfStacks = 0

    partnerHp = {}
    hasTeam = team.count() > 0
    for i = 1, team.count() do
        local f = team.member(i)
        partnerHp[f] = f.hp
    end
    switchMust = false
    switchCursor = 1
    fighter = nil
    field = {}
    pendingAdvance = false

    logLines = {}
    result = nil
    endedTimer = 0
    if battle.TEST_WEAK_ENEMY then
        enemy.hp = 1
    end

    addLog("遭遇了 " .. enemy.name .. "！")
    for _, h in ipairs(heroes.list()) do
        if h.hp > 0 and #field < FIELD_MAX then
            field[#field + 1] = makeHeroFighter(h)
        end
    end
    if #field == 2 then
        addLog(field[1].name .. " 和 " .. field[2].name .. " 一起出战！")
    elseif #field == 1 then
        addLog(field[1].name .. " 出战！")
    end

    if #field == 0 then
        if reservePartnersAlive() then
            switchMust = true
            state = "switch"
            buildSwitchList()
            addLog("请选择出战的伙伴。")
            return
        end
        finish("lose")
        return
    end

    startRound()
end

local function openFoodMenu()
    itemCursor = 1
    itemMessage = nil
    state = "item"
    if inventory.isEmpty() then
        itemMessage = "背包里没有食物。"
        addLog("背包里没有食物。")
    else
        addLog("选择要使用的食物。按 X 取消。")
    end
end

local function confirmFood()
    local item = shop.items[itemCursor]
    if not item then
        return
    end
    if inventory.count(item.id) <= 0 then
        itemMessage = "没有" .. item.name .. "了。"
        addLog(itemMessage)
        return
    end
    if fighter.hp >= fighter.maxHp then
        itemMessage = "已经满血，没有使用。"
        addLog(itemMessage)
        return
    end
    inventory.remove(item.id, 1)
    local amount = healAmount(item.healPercent, fighter.maxHp)
    local gained = healFighter(amount)
    addLog(fighter.name .. " 使用了" .. item.name .. "，回复了 " .. gained
        .. " 点（" .. fighter.hp .. "/" .. fighter.maxHp .. "）。")
    itemMessage = nil
    fighter.lastAction = "item"
    fighter.defending = false
    if enemy.hp <= 0 then
        finish("win")
        return
    end
    waitToAdvance()
end

local function resolveTurn(action)
    fighter.defending = (action == "defend")
    if action == "run" then
        if rollRunSuccess() then
            addLog("逃跑成功！脱离了战斗。")
            finish("run")
            return
        end
        addLog("逃跑失败！野兽仍会行动。")
    elseif action == "defend" then
        addLog(fighter.name .. " 举起了盾！本回合受到的伤害减半。")
    elseif action == "attack" then
        local dmg = calcDamage(unitAtk(fighter), currentEnemyDef())
        enemy.hp = math.max(0, enemy.hp - dmg)
        addLog(fighter.name .. " 用触须鞭打，造成了 " .. dmg .. " 点伤害。")
    end

    fighter.lastAction = action

    if enemy.hp <= 0 then
        finish("win")
        return
    end

    waitToAdvance()
end

local function tryPlayerAction(action)
    if actionLocked(action) then
        addLog("不能连续使用同一招式，请换一个！")
        return
    end
    resolveTurn(action)
end

local function openSwitchMenu(mustPick)
    if not mustPick and not fieldVacancy() then
        addLog("场上没有空位。")
        return
    end
    buildSwitchList()
    if #switchList == 0 then
        addLog("没有可以更换的出战者。")
        return
    end
    switchMust = mustPick
    switchCursor = 1
    state = "switch"
    if mustPick then
        addLog("请选择进入空位的伙伴。")
    else
        addLog("请选择进入空位的伙伴。按 X 取消。")
    end
end

local function confirmSwitch()
    local entry = switchList and switchList[switchCursor]
    if not entry then
        return
    end
    local forced = switchMust
    local u = makePartnerFighter(entry.follower)
    placeOnField(u)
    addLog(u.name .. " 进入战斗！")
    switchMust = false
    if forced then
        startRound()
        return
    end
    -- A voluntary mid-turn send-in uses this actor's turn.
    -- The new partner acts from the next round.
    if fighter then
        fighter.lastAction = "switch"
        fighter.defending = false
    end
    waitToAdvance()
end

local function continueOrLeave()
    if state == "wait" then
        if pendingAdvance then
            pendingAdvance = false
            turnIndex = turnIndex + 1
            beginCurrentTurn()
        end
    elseif state == "ended" then
        -- Win / lose / run confirm is handled in main.lua so a win can
        -- open the follow quiz instead of jumping straight to the map.
        battle.leave()
    end
end

function battle.update(dt)
    if state == "ended" then
        endedTimer = endedTimer + dt
    end
end

local function handleSwitchKey(scancode)
    if scancode == "w" or scancode == "up" then
        switchCursor = math.max(1, switchCursor - 1)
        return
    end
    if scancode == "s" or scancode == "down" then
        switchCursor = math.min(math.max(1, #switchList), switchCursor + 1)
        return
    end
    local num = tonumber(scancode)
    if num and switchList[num] then
        switchCursor = num
        confirmSwitch()
        return
    end
    if scancode == "space" or scancode == "return" or scancode == "kpenter" or scancode == "z" then
        confirmSwitch()
        return
    end
    if scancode == "x" or scancode == "4" or scancode == "e" then
        if not switchMust then
            state = "choose"
            addLog("取消换人。")
        end
    end
end

-- key and scancode both arrive from love.keypressed.
-- We use the scancode (physical key) so a Chinese IME cannot swallow 1/2/3, Enter, or Z.
function battle.keypressed(key, scancode, isrepeat)
    scancode = scancode or key
    if state == "switch" then
        handleSwitchKey(scancode)
        return
    end
    if state == "item" then
        if scancode == "w" or scancode == "up" then
            itemCursor = math.max(1, itemCursor - 1)
            return
        end
        if scancode == "s" or scancode == "down" then
            itemCursor = math.min(#shop.items, itemCursor + 1)
            return
        end
        local num = tonumber(scancode)
        if num and shop.items[num] then
            itemCursor = num
            confirmFood()
            return
        end
        if scancode == "space" or scancode == "return" or scancode == "kpenter" or scancode == "z" then
            if inventory.isEmpty() then
                state = "choose"
                itemMessage = nil
                addLog("取消使用食物。")
                return
            end
            confirmFood()
            return
        end
        if scancode == "x" or scancode == "5" or scancode == "e" then
            state = "choose"
            itemMessage = nil
            addLog("取消使用食物。")
        end
        return
    end
    if state == "choose" then
        if scancode == "1" then
            tryPlayerAction("attack")
        elseif scancode == "2" then
            tryPlayerAction("defend")
        elseif scancode == "3" then
            tryPlayerAction("run")
        elseif scancode == "4" then
            if showSwitchButton() then
                openSwitchMenu(false)
            end
        elseif scancode == "5" then
            openFoodMenu()
        end
    elseif state == "wait" or state == "ended" then
        if scancode == "return" or scancode == "kpenter" or scancode == "space" or scancode == "z" then
            continueOrLeave()
        end
    end
end

local function switchRowHit(x, y)
    -- Rows start at 392 inside the switch panel. See drawSwitchMenu.
    local panelX, panelY, panelW = 200, 300, 400
    if x < panelX or x > panelX + panelW then
        return nil
    end
    for i = 1, #switchList do
        local rowY = 392 + (i - 1) * 36
        if y >= rowY and y < rowY + 36 then
            return i
        end
    end
    return nil
end

function battle.mousepressed(x, y, button)
    if button ~= 1 then
        return
    end
    if state == "switch" then
        local i = switchRowHit(x, y)
        if i then
            switchCursor = i
            confirmSwitch()
        end
        return
    end
    if state == "item" then
        local panelX, panelW = 200, 400
        if x >= panelX and x <= panelX + panelW then
            for i = 1, #shop.items do
                local rowY = 392 + (i - 1) * 44
                if y >= rowY and y < rowY + 44 then
                    itemCursor = i
                    confirmFood()
                    return
                end
            end
        end
        return
    end
    if state == "choose" then
        if showSwitchButton() then
            local b = SWITCH_BUTTON
            if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
                openSwitchMenu(false)
                return
            end
        end
        local fb = FOOD_BUTTON
        if not showSwitchButton() then
            fb = { x = 40, y = 474, w = 230, h = 30 }
        end
        if x >= fb.x and x <= fb.x + fb.w and y >= fb.y and y <= fb.y + fb.h then
            openFoodMenu()
            return
        end
        for _, b in ipairs(BUTTONS) do
            if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
                tryPlayerAction(b.id)
                return
            end
        end
    elseif state == "wait" or state == "ended" then
        continueOrLeave()
    end
end

local function drawHpBar(x, y, w, h, hp, maxHp, fillColor)
    love.graphics.setColor(0.15, 0.15, 0.15)
    love.graphics.rectangle("fill", x, y, w, h)
    local ratio = 0
    if maxHp > 0 then
        ratio = math.max(0, math.min(1, hp / maxHp))
    end
    love.graphics.setColor(fillColor)
    love.graphics.rectangle("fill", x + 2, y + 2, (w - 4) * ratio, h - 4)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x, y, w, h)
end

local function drawButton(b)
    local locked = state == "choose" and actionLocked(b.id)
    if locked then
        love.graphics.setColor(0.18, 0.18, 0.18)
        love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8, 8)
        love.graphics.setColor(0.45, 0.45, 0.45)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 8, 8)
        love.graphics.setFont(fonts.medium)
        love.graphics.setColor(0.55, 0.55, 0.55)
        love.graphics.print(b.title, b.x + 16, b.y + 10)
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.6, 0.6, 0.6)
        love.graphics.print("不能连续使用", b.x + 16, b.y + 40)
    else
        love.graphics.setColor(0.16, 0.22, 0.16)
        love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8, 8)
        love.graphics.setColor(0.85, 0.95, 0.55)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 8, 8)
        love.graphics.setFont(fonts.medium)
        love.graphics.setColor(1, 0.95, 0.4)
        love.graphics.print(b.title, b.x + 16, b.y + 10)
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.9, 0.9, 0.9)
        love.graphics.print(b.sub, b.x + 16, b.y + 40)
    end
end

local function drawSwitchButton()
    local b = SWITCH_BUTTON
    love.graphics.setColor(0.16, 0.20, 0.24)
    love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 6, 6)
    love.graphics.setColor(0.70, 0.88, 1.00)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 6, 6)
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(0.95, 0.98, 1)
    love.graphics.print("4  换人/出战", b.x + 16, b.y + 6)
end

local function foodButtonRect()
    if showSwitchButton() then
        return FOOD_BUTTON
    end
    return { x = 40, y = 474, w = 230, h = 30 }
end

local function drawFoodButton()
    local b = foodButtonRect()
    love.graphics.setColor(0.24, 0.18, 0.12)
    love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 6, 6)
    love.graphics.setColor(1.00, 0.82, 0.45)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 6, 6)
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 0.95, 0.85)
    love.graphics.print("5  使用食物", b.x + 16, b.y + 6)
end

local function drawFoodMenu()
    local panelX, panelY, panelW, panelH = 200, 300, 400, 260
    love.graphics.setColor(0.08, 0.07, 0.05, 1)
    love.graphics.rectangle("fill", panelX, panelY, panelW, panelH, 8, 8)
    love.graphics.setColor(1.00, 0.82, 0.45)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", panelX, panelY, panelW, panelH, 8, 8)

    love.graphics.setFont(fonts.medium)
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = "使用食物"
    local tw = fonts.medium:getWidth(title)
    love.graphics.print(title, panelX + (panelW - tw) / 2, panelY + 10)

    love.graphics.setFont(fonts.small)
    if inventory.isEmpty() then
        love.graphics.setColor(0.90, 0.85, 0.70)
        love.graphics.print("背包里没有食物。", panelX + 24, panelY + 80)
        love.graphics.setColor(0.70, 0.68, 0.60)
        love.graphics.print("按 X 返回", panelX + 24, panelY + panelH - 28)
        return
    end
    local maxHp = fighter and fighter.maxHp or 50
    for i, item in ipairs(shop.items) do
        local rowY = 392 + (i - 1) * 44
        local n = inventory.count(item.id)
        if i == itemCursor then
            love.graphics.setColor(0.32, 0.24, 0.10, 1)
            love.graphics.rectangle("fill", panelX + 10, rowY, panelW - 20, 42)
            love.graphics.setColor(0.95, 0.80, 0.30)
            love.graphics.print(">", panelX + 16, rowY + 10)
        end
        shop.drawIcon(item.id, panelX + 36, rowY + 4)
        if n > 0 then
            love.graphics.setColor(0.95, 0.93, 0.88)
        else
            love.graphics.setColor(0.55, 0.52, 0.48)
        end
        local heal = healAmount(item.healPercent, maxHp)
        love.graphics.print(
            i .. "  " .. item.name .. "  x" .. n
                .. "  回复 " .. heal .. " HP（" .. item.healPercent .. "%）",
            panelX + 80, rowY + 10
        )
    end
    love.graphics.setColor(0.70, 0.68, 0.60)
    local hint = "W/S 选择    空格/回车或数字确认    X 取消"
    if itemMessage then
        love.graphics.setColor(1, 0.95, 0.55)
        hint = itemMessage
    end
    love.graphics.print(hint, panelX + 16, panelY + panelH - 28)
end

local function drawEnemyStatus()
    local ix, iy = ENEMY_SLOT.ix, ENEMY_SLOT.iy
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(0.9, 0.95, 0.85)
    local atk = currentEnemyAtk()
    local def = currentEnemyDef()
    local line = "攻击 " .. atk .. "   防御 " .. def
    if enemy.selfStacks > 0 then
        if enemy.role == "attack" then
            line = line .. "  （+" .. (HUOYA_BONUS * enemy.selfStacks) .. "%）"
        elseif enemy.role == "defense" then
            line = line .. "  （防御 +" .. (YANJIA_DEF_BONUS * enemy.selfStacks) .. "%）"
        end
    end
    love.graphics.print(line, ix, iy + 86)
    if enemy.selfStacks > 0 then
        love.graphics.setColor(1, 0.85, 0.4)
        love.graphics.print("自我强化 " .. enemy.selfStacks .. "/" .. BUFF_CAP .. " 层", ix, iy + 104)
    elseif enemy.role == "speed" then
        -- Show only when at least one hero is locked, as a reminder.
        local locked = false
        for _, u in ipairs(field) do
            if u.repeatLock then
                locked = true
            end
        end
        if locked then
            love.graphics.setColor(1, 0.85, 0.4)
            love.graphics.print("节奏扰乱已生效", ix, iy + 104)
        end
    end
end

local function drawUnitInfo(u, slot, isActor)
    local ix, iy = slot.ix, slot.iy
    love.graphics.setFont(fonts.medium)
    if u.hp <= 0 then
        love.graphics.setColor(0.55, 0.55, 0.55)
    elseif isActor and state == "choose" then
        love.graphics.setColor(1, 0.95, 0.35)
    else
        love.graphics.setColor(0.85, 1, 0.75)
    end
    local label = u.name
    if isActor and state == "choose" then
        label = u.name .. " 的回合"
    end
    if u.hp <= 0 then
        label = u.name .. " 倒下"
    end
    love.graphics.print(label, ix, iy)
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 1, 1)
    if u.hp <= 0 then
        love.graphics.setColor(0.7, 0.7, 0.7)
    end
    love.graphics.print("HP  " .. u.hp .. "/" .. u.maxHp, ix, iy + 32)
    drawHpBar(ix, iy + 54, 150, 14, u.hp, u.maxHp, {0.30, 0.85, 0.35})
    love.graphics.setColor(0.9, 0.95, 0.85)
    local atkText = "攻击 " .. unitAtk(u)
    if u.atkDownStacks > 0 then
        atkText = atkText .. "（-" .. (YANJIA_ATK_DOWN * u.atkDownStacks) .. "%）"
    end
    love.graphics.print(atkText .. "  防御 " .. u.def, ix, iy + 74)
    if u.repeatLock then
        love.graphics.setColor(1, 0.85, 0.4)
        love.graphics.print("不能连续同一招", ix, iy + 92)
    end
end

local function drawUnitSprite(u, slot, isActor)
    local sx, sy = slot.sx, slot.sy
    local bx, by, bs = sx, sy, 128
    if u.kind == "partner" then
        bx, by, bs = sprites.drawBeastBody(sx, sy, 4, u.color, u.id)
    else
        sprites.drawPlayerVariant(u.model, sx, sy, 4)
    end
    if u.hp <= 0 then
        love.graphics.setColor(0, 0, 0, 0.55)
        love.graphics.rectangle("fill", bx, by, bs, bs)
    end
    if u.defending and (state == "wait" or state == "ended" or state == "choose") then
        love.graphics.setColor(0.95, 0.85, 0.20, 0.85)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", bx - 8, by - 8, bs + 16, bs + 16, 12, 12)
    elseif isActor and state == "choose" then
        love.graphics.setColor(1, 0.95, 0.40, 0.90)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", bx - 8, by - 8, bs + 16, bs + 16, 12, 12)
    end
end

local function drawSwitchMenu()
    local panelX, panelY, panelW, panelH = 200, 300, 400, 250
    love.graphics.setColor(0.08, 0.07, 0.05, 1)
    love.graphics.rectangle("fill", panelX, panelY, panelW, panelH, 8, 8)
    love.graphics.setColor(0.95, 0.80, 0.30)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", panelX, panelY, panelW, panelH, 8, 8)

    love.graphics.setFont(fonts.medium)
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = switchMust and "选择进入空位的伙伴" or "选择出战者"
    local tw = fonts.medium:getWidth(title)
    love.graphics.print(title, panelX + (panelW - tw) / 2, panelY + 10)

    love.graphics.setFont(fonts.small)
    if not switchList or #switchList == 0 then
        love.graphics.setColor(0.80, 0.78, 0.70)
        love.graphics.print("没有可以出战的伙伴。", panelX + 20, panelY + 60)
        return
    end
    for i, entry in ipairs(switchList) do
        local rowY = 392 + (i - 1) * 36
        if i == switchCursor then
            love.graphics.setColor(0.32, 0.24, 0.10, 1)
            love.graphics.rectangle("fill", panelX + 10, rowY, panelW - 20, 34)
            love.graphics.setColor(0.95, 0.80, 0.30)
            love.graphics.print(">", panelX + 16, rowY + 8)
        end
        love.graphics.setColor(0.95, 0.93, 0.88)
        love.graphics.print(
            i .. "  " .. entry.name
                .. "  HP " .. entry.hp .. "/" .. entry.maxHp
                .. "  攻" .. entry.atk .. " 防" .. entry.def,
            panelX + 36, rowY + 8
        )
    end
    love.graphics.setColor(0.70, 0.68, 0.60)
    local hintY = panelY + panelH - 28
    if switchMust then
        love.graphics.print("W/S 选择    空格/回车或数字确认", panelX + 16, hintY)
    else
        love.graphics.print("W/S 选择    空格/回车确认    X 取消", panelX + 16, hintY)
    end
end

function battle.draw()
    if state == "idle" then
        return
    end

    love.graphics.setColor(0.12, 0.28, 0.18)
    love.graphics.rectangle("fill", 0, 0, 800, 600)
    love.graphics.setColor(0.18, 0.38, 0.22)
    love.graphics.rectangle("fill", 0, 360, 800, 240)

    -- Shared exp and points, once, above both heroes.
    if playerRef then
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(1, 1, 1)
        love.graphics.print(
            "EXP " .. playerRef.exp .. "   积分 " .. (playerRef.points or 0),
            36, 16
        )
    end

    for i, u in ipairs(field) do
        local slot = SLOT[i]
        if slot then
            local isActor = (fighter == u)
            drawUnitInfo(u, slot, isActor)
            drawUnitSprite(u, slot, isActor)
        end
    end

    sprites.drawBeastBody(ENEMY_SLOT.sx, ENEMY_SLOT.sy, 4, enemy.color, enemy.id)
    love.graphics.setFont(fonts.medium)
    love.graphics.setColor(enemy.color)
    love.graphics.print(enemy.name, ENEMY_SLOT.ix, ENEMY_SLOT.iy)
    love.graphics.setFont(fonts.small)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print("HP  " .. enemy.hp .. "/" .. enemy.maxHp, ENEMY_SLOT.ix, ENEMY_SLOT.iy + 32)
    drawHpBar(ENEMY_SLOT.ix, ENEMY_SLOT.iy + 54, 220, 14, enemy.hp, enemy.maxHp, {0.90, 0.30, 0.25})
    drawEnemyStatus()

    local boxH = 98
    love.graphics.setColor(0, 0, 0, 0.78)
    love.graphics.rectangle("fill", 40, 370, 720, boxH, 8, 8)
    love.graphics.setColor(1, 1, 1, 0.35)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", 40, 370, 720, boxH, 8, 8)

    love.graphics.setFont(fonts.small)
    local start = math.max(1, #logLines - 4)
    local yy = 380
    for i = start, #logLines do
        local line = logLines[i]
        if result == "win" and line:find("胜利", 1, true) then
            love.graphics.setColor(1, 0.95, 0.35)
        elseif result == "lose" and line:find("失败", 1, true) then
            love.graphics.setColor(1, 0.45, 0.35)
        elseif result == "run" and line:find("逃跑成功", 1, true) then
            love.graphics.setColor(0.6, 0.95, 1)
        elseif line:find("自我强化", 1, true) or line:find("节奏扰乱", 1, true) then
            love.graphics.setColor(1, 0.9, 0.45)
        elseif line:find("不能连续", 1, true) then
            love.graphics.setColor(1, 0.7, 0.4)
        elseif line:find("回复了", 1, true) or line:find("使用了", 1, true) then
            love.graphics.setColor(0.55, 1, 0.65)
        elseif line:find("没有食物", 1, true) or line:find("已经满血", 1, true) then
            love.graphics.setColor(1, 0.85, 0.5)
        elseif line:find("的回合", 1, true) then
            love.graphics.setColor(1, 0.95, 0.45)
        else
            love.graphics.setColor(1, 1, 1)
        end
        love.graphics.print(line, 56, yy)
        yy = yy + 20
    end

    if state == "choose" then
        if showSwitchButton() then
            drawSwitchButton()
        end
        drawFoodButton()
        for _, b in ipairs(BUTTONS) do
            drawButton(b)
        end
    end

    if state == "switch" then
        drawSwitchMenu()
    end
    if state == "item" then
        drawFoodMenu()
    end
end

return battle
