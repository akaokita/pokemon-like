-- Texas Hold'em at the cave-bar tables (2-seat or 6-seat).
-- Short-handed games are allowed. Partners use their own chip stacks.

local eval = require("poker_eval")
local faces = require("poker_faces")
local followers = require("followers")
local sprites = require("sprites")
local team = require("team")

local music = require("music")
local cave = require("cave")
local quiz = require("quiz")

local poker = {}

-- Easy-to-edit table stakes. Big blind is twice the small blind.
poker.CONFIG = {
    SMALL_BLIND = 5,
    BIG_BLIND = 10,
    MAX_RAISES = 3,      -- stops a street from going on forever
    AI_WAIT = 0.45,      -- seconds before a partner acts
}

local fonts
local screen = "closed"   -- closed / rules / none / select / play / result
local rulesVisible = true
local selectCursor = 1
local selected = {}       -- [follower index] = true
local seats = {}
local dealerIndex = 1
local community = {}
local pot = 0
local street = "preflop"  -- preflop / flop / turn / river / showdown
local currentBet = 0
local raisesThisStreet = 0
local actor = 1
local waitingForPlayer = false
local aiTimer = 0
local resultText = {}
local logLine = ""
local lastMessage = ""
local deck = {}
local tableMaxSeats = 6   -- 2 or 6, set when the player opens a table
local tableMode = "tavern"  -- "tavern" (followers) or "guards"
local offerDialogue = false -- result screen: D opens guard dialogue


function poker.load(fontTable)
    fonts = fontTable
    eval.selfCheck()
    if poker.TEST_LOG_STYLES then
        poker.logStyleTrial()
    end
end

function poker.isOpen()
    return screen ~= "closed"
end

-- True only while this partner is sitting in a live hand (not the select screen).
function poker.isSeated(follower)
    if screen ~= "play" and screen ~= "result" then
        return false
    end
    for _, s in ipairs(seats) do
        if s.follower == follower then
            return true
        end
    end
    return false
end

function poker.close()
    local wasOpen = (screen ~= "closed")
    if wasOpen then
        print("离开牌局")
    end
    screen = "closed"
    waitingForPlayer = false
    offerDialogue = false
    -- Keep tableMode until next open so messages during close are fine; reset here.
    tableMode = "tavern"
    -- Door-exit calls cave.leave first (wild), then poker.close.
    -- Only return to the tavern tune if we are still inside.
    if wasOpen and cave.isInterior() then
        music.play("tavern")
    end
end

local function cfg()
    return poker.CONFIG
end

local function maxPartners()
    return tableMaxSeats - 1
end

local function countSelected()
    local n = 0
    for i = 1, followers.count() do
        if selected[i] then
            n = n + 1
        end
    end
    return n
end

local function tableTitle()
    if tableMode == "guards" then
        return "安全员桌 · 德州扑克"
    end
    if tableMaxSeats == 2 then
        return "2 人桌 · 德州扑克"
    end
    return "6 人桌 · 德州扑克"
end

local function backLabel()
    if tableMode == "guards" then
        return "返回夜光洞窟"
    end
    return "返回酒吧"
end

-- True when every following partner can sit without a choice screen.
local function canAutoSeat()
    local n = followers.count()
    return n >= 1 and n <= maxPartners()
end

local function selectAllFollowers()
    selected = {}
    for i = 1, followers.count() do
        selected[i] = true
    end
end

local function toggleSelect(index)
    if index < 1 or index > followers.count() then
        return
    end
    if selected[index] then
        selected[index] = nil
        return
    end
    if countSelected() >= maxPartners() then
        if tableMaxSeats == 2 then
            logLine = "2 人桌只能选 1 名伙伴。"
        else
            logLine = "这张桌最多再选 " .. maxPartners() .. " 名伙伴。"
        end
        print(logLine)
        return
    end
    selected[index] = true
end

-- Partner chips = player points * (1 - a random 25% to 55% cut),
-- and never more than the player currently has.
local function rollPartnerChips(playerPoints, name)
    local cut = 0.25 + love.math.random() * 0.30
    local pts = math.floor(playerPoints * (1 - cut) + 0.0001)
    if pts > playerPoints then
        pts = playerPoints
    end
    if pts < 0 then
        pts = 0
    end
    print(string.format(
        "伙伴积分：%s = %d（玩家 %d，随机让分 %.0f%%）",
        name, pts, playerPoints, cut * 100
    ))
    return pts, cut
end

-- Coolness of the 32x32 silhouette in sprites.lua, not atk+def+spd.
-- Four 0-3 axes, then skill = 0.15 + raw * 0.05 (raw 0..12 -> 0.15..0.75).
--   A 剪影锋利: horns / claws / fangs / blades / sharp tips.
--   B 飘逸部件: wings, flame mane, long tail, crest.
--   C 色彩对比: vivid red/cyan and pale accents vs muted stone grey.
--   D 识别度:   a distinctive readable creature, not a square block.
-- 火牙 10 (A3B1C3D3)  赤角 6 (A2B0C2D2)  裂爪 9 (A3B0C3D3)
-- 焰鬃 9  (A1B3C2D3)  刃背 9 (A3B1C2D3)
-- 岩甲 2  (A0B0C1D1)  铁墩 0 (A0B0C0D0)  盾龟 3 (A0B0C1D2)
-- 石卫 4  (A1B0C1D2)  岩柱 2 (A0B0C0D2)
-- 风翼 10 (A1B3C3D3)  疾羽 11(A2B3C3D3)  闪尾 10(A1B3C3D3)
-- 疾蹄 6  (A1B1C2D2)  燕掠 11(A2B3C3D3)
-- Unknown id: mid coolness 6 -> skill 0.45.
local COOLNESS = {
    huoya = 10, chijiao = 6, liezhua = 9, yanzong = 9, renbei = 9,
    yanjia = 2, tiedun = 0, dungui = 3, shiwei = 4, yanzhu = 2,
    fengyi = 10, jiyu = 11, shanwei = 10, jiti = 6, yanlue = 11,
    -- Night-cave security guards (silhouette coolness for skill).
    guard_red = 8, guard_slate = 5, guard_teal = 7, guard_moss = 4, guard_violet = 9,
}

local function skillOf(f)
    local raw = 6
    if f and f.coolness then
        raw = f.coolness
    elseif f and f.id and COOLNESS[f.id] then
        raw = COOLNESS[f.id]
    end
    local s = 0.15 + raw * 0.05
    if s < 0.15 then s = 0.15 end
    if s > 0.75 then s = 0.75 end
    return s
end

-- Personality -> table style. Values are thresholds and tendencies,
-- so the 15 names actually play differently (not just flavour text).
-- foldBase  higher = folds more     loose    wider starting range
-- sticky    stay in after putting chips in
-- raiseNeed strength needed to value-raise (lower = raises thinner)
-- bluff     P(raise with a weak hand)
-- callPref  when strong, prefer calling over raising
-- potSens   how much toCall/pot pushes toward a fold (机敏 is high)
-- early     extra preflop/flop raise appetite
-- wild      extra randomness (活泼 / 调皮 / 自由)
-- Unknown personality uses the 稳重 row.
local STYLES = {
    ["谨慎"] = { foldBase=0.42, loose=0.00, sticky=0.02, raiseNeed=0.86, bluff=0.04, callPref=0.55, potSens=0.22, early=0.00, wild=0.00 },
    ["憨厚"] = { foldBase=0.16, loose=0.08, sticky=0.06, raiseNeed=0.92, bluff=0.03, callPref=0.85, potSens=0.10, early=0.00, wild=0.00 },
    ["高傲"] = { foldBase=0.28, loose=0.04, sticky=0.04, raiseNeed=0.74, bluff=0.28, callPref=0.25, potSens=0.16, early=0.08, wild=0.04 },
    ["调皮"] = { foldBase=0.26, loose=0.06, sticky=0.02, raiseNeed=0.76, bluff=0.32, callPref=0.30, potSens=0.14, early=0.06, wild=0.16 },
    ["正直"] = { foldBase=0.34, loose=0.00, sticky=0.03, raiseNeed=0.84, bluff=0.01, callPref=0.40, potSens=0.18, early=0.00, wild=0.00 },
    ["急躁"] = { foldBase=0.30, loose=0.04, sticky=0.00, raiseNeed=0.72, bluff=0.12, callPref=0.25, potSens=0.14, early=0.20, wild=0.04 },
    ["固执"] = { foldBase=0.32, loose=0.00, sticky=0.18, raiseNeed=0.80, bluff=0.06, callPref=0.45, potSens=0.12, early=0.02, wild=0.00 },
    ["坚忍"] = { foldBase=0.30, loose=0.00, sticky=0.16, raiseNeed=0.82, bluff=0.05, callPref=0.50, potSens=0.14, early=0.00, wild=0.00 },
    ["勇猛"] = { foldBase=0.24, loose=0.08, sticky=0.06, raiseNeed=0.70, bluff=0.14, callPref=0.28, potSens=0.12, early=0.12, wild=0.02 },
    ["好胜"] = { foldBase=0.26, loose=0.06, sticky=0.08, raiseNeed=0.70, bluff=0.12, callPref=0.18, potSens=0.14, early=0.10, wild=0.02 },
    ["稳重"] = { foldBase=0.30, loose=0.02, sticky=0.06, raiseNeed=0.80, bluff=0.08, callPref=0.40, potSens=0.20, early=0.04, wild=0.00 },
    ["冷酷"] = { foldBase=0.38, loose=0.00, sticky=0.04, raiseNeed=0.74, bluff=0.06, callPref=0.22, potSens=0.20, early=0.06, wild=0.00 },
    ["机敏"] = { foldBase=0.30, loose=0.02, sticky=0.04, raiseNeed=0.80, bluff=0.08, callPref=0.38, potSens=0.36, early=0.04, wild=0.00 },
    ["活泼"] = { foldBase=0.22, loose=0.12, sticky=0.02, raiseNeed=0.76, bluff=0.16, callPref=0.35, potSens=0.12, early=0.08, wild=0.12 },
    ["自由"] = { foldBase=0.20, loose=0.14, sticky=0.02, raiseNeed=0.74, bluff=0.18, callPref=0.32, potSens=0.10, early=0.08, wild=0.14 },
}

local function styleOf(personality)
    return STYLES[personality] or STYLES["稳重"]
end

local function personalityOfFollower(f)
    if not f or not f.id then
        return nil
    end
    return quiz.personalityOf(f.id)
end

-- maxSeats is 2 or 6, taken from the table the player walked up to.
function poker.open(player, maxSeats)
    tableMode = "tavern"
    offerDialogue = false
    tableMaxSeats = maxSeats or 6
    if tableMaxSeats ~= 2 and tableMaxSeats ~= 6 then
        tableMaxSeats = 6
    end
    selected = {}
    selectCursor = 1
    rulesVisible = true
    resultText = {}
    logLine = ""
    if followers.count() <= 0 then
        screen = "none"
        print("没有伙伴，不能开局")
        return
    end
    if (player.points or 0) < cfg().SMALL_BLIND then
        screen = "none"
        lastMessage = "nopoints"
        print("积分不足，不能开局（至少需要小盲注 " .. cfg().SMALL_BLIND .. "）")
        return
    end
    lastMessage = ""
    screen = "rules"
    music.startPoker()
    print("打开" .. tableMaxSeats .. "人桌规则")
end

-- Night-cave security table. Opponents are the five guards, not followers.
function poker.openGuardTable(player)
    local night_cave = require("night_cave")
    tableMode = "guards"
    offerDialogue = false
    tableMaxSeats = 6
    selected = {}
    selectCursor = 1
    rulesVisible = true
    resultText = {}
    logLine = ""
    if (player.points or 0) < cfg().SMALL_BLIND then
        screen = "none"
        lastMessage = "nopoints"
        print("积分不足，不能开局（至少需要小盲注 " .. cfg().SMALL_BLIND .. "）")
        return
    end
    lastMessage = ""
    -- Build seats now so rules -> E can start without a select screen.
    seats = {}
    seats[1] = {
        kind = "player",
        name = "你",
        points = player.points or 0,
        skill = 0,
        follower = nil,
        guard = nil,
    }
    for _, g in ipairs(night_cave.guards()) do
        if g.pokerPoints == nil then
            g.pokerPoints = rollPartnerChips(player.points or 0, g.label)
        end
        if g.pokerPoints > 0 then
            seats[#seats + 1] = {
                kind = "guard",
                name = g.label,
                points = g.pokerPoints,
                skill = skillOf(g),
                personality = g.personality or "稳重",
                style = styleOf(g.personality or "稳重"),
                follower = nil,
                guard = g,
                color = g.color,
                id = g.id,
                hat = g.hat,
                body = g.body,
                accent = g.accent,
            }
            print(string.format("上桌：%s  性格%s  酷炫%d  牌技%.2f  积分 %d",
                g.label, g.personality or "稳重", g.coolness or 6, skillOf(g), g.pokerPoints))
        end
    end
    dealerIndex = 1
    if #seats < 2 then
        screen = "none"
        print("没有带筹码的安全员，不能开局")
        return
    end
    screen = "rules"
    music.startPoker()
    print("打开安全员桌规则（" .. (#seats - 1) .. " 名安全员）")
end

-- ---------- hand setup and betting ---------------------------------------

local function livingSeats()
    local t = {}
    for i, s in ipairs(seats) do
        if s.inHand then
            t[#t + 1] = i
        end
    end
    return t
end

local function canAct(s)
    return s.inHand and (not s.allIn) and s.points > 0
end

local function nextActor(from)
    local n = #seats
    for k = 1, n do
        local i = (from + k - 1) % n + 1
        if canAct(seats[i]) then
            return i
        end
    end
    return nil
end

local function syncPoints(player)
    for _, s in ipairs(seats) do
        if s.kind == "player" then
            player.points = s.points
        elseif s.follower then
            s.follower.pokerPoints = s.points
        elseif s.guard then
            s.guard.pokerPoints = s.points
        end
    end
end

local function takeChips(s, amount)
    if amount > s.points then
        amount = s.points
    end
    s.points = s.points - amount
    s.betThisStreet = s.betThisStreet + amount
    s.contributed = s.contributed + amount
    pot = pot + amount
    if s.points <= 0 then
        s.points = 0
        s.allIn = true
    end
    return amount
end

local function streetDone()
    local live = livingSeats()
    if #live <= 1 then
        return true
    end
    -- Everyone still in has matched the current bet, or is all-in,
    -- and every player who can still act has had a chance.
    for _, i in ipairs(live) do
        local s = seats[i]
        if canAct(s) then
            if not s.hasActed then
                return false
            end
            if s.betThisStreet < currentBet then
                return false
            end
        end
    end
    return true
end

local function beginStreet(name, newCards)
    street = name
    currentBet = 0
    raisesThisStreet = 0
    for _, s in ipairs(seats) do
        s.betThisStreet = 0
        s.hasActed = false
        s.lastAction = s.inHand and (s.allIn and "全下" or "") or "弃牌"
    end
    for _, c in ipairs(newCards) do
        community[#community + 1] = c
    end
    logLine = ({
        flop = "发出翻牌",
        turn = "发出转牌",
        river = "发出河牌",
    })[name] or ""
    if logLine ~= "" then
        print(logLine)
    end
    -- First to act after the flop is the first live player left of the dealer.
    actor = nextActor(dealerIndex)
    waitingForPlayer = false
    aiTimer = 0
end

local finishHand
local progressHand

local function goNextStreet()
    local live = livingSeats()
    if #live <= 1 then
        finishHand()
        return
    end
    if street == "preflop" then
        table.remove(deck, 1)  -- burn
        beginStreet("flop", { table.remove(deck, 1), table.remove(deck, 1), table.remove(deck, 1) })
    elseif street == "flop" then
        table.remove(deck, 1)
        beginStreet("turn", { table.remove(deck, 1) })
    elseif street == "turn" then
        table.remove(deck, 1)
        beginStreet("river", { table.remove(deck, 1) })
    else
        finishHand()
        return
    end
    -- Left of the dealer acts first; if nobody can bet, run the board.
    progressHand(dealerIndex)
end

local function startHand(player)
    deck = eval.makeDeck()
    eval.shuffle(deck)
    community = {}
    pot = 0
    street = "preflop"
    resultText = {}
    for _, s in ipairs(seats) do
        s.cards = { table.remove(deck, 1), table.remove(deck, 1) }
        s.inHand = s.points > 0
        s.allIn = false
        s.betThisStreet = 0
        s.contributed = 0
        s.hasActed = false
        s.lastAction = s.inHand and "" or "没有筹码"
    end
    -- Need at least two people with chips.
    local withChips = 0
    for _, s in ipairs(seats) do
        if s.inHand then withChips = withChips + 1 end
    end
    if withChips < 2 then
        screen = "result"
        resultText = { "桌上有筹码的人不足两人，无法发牌。", "按 E 或 X " .. backLabel() .. "。" }
        print("无法发牌：有筹码的人不足两人")
        return
    end

    local sb = nextActor(dealerIndex)
    local bb = nextActor(sb)
    local blindS, blindB = cfg().SMALL_BLIND, cfg().BIG_BLIND
    takeChips(seats[sb], blindS)
    seats[sb].lastAction = "小盲注 " .. seats[sb].betThisStreet
    takeChips(seats[bb], blindB)
    seats[bb].lastAction = "大盲注 " .. seats[bb].betThisStreet
    currentBet = math.max(seats[sb].betThisStreet, seats[bb].betThisStreet)
    raisesThisStreet = 0
    print("下盲注：小盲 " .. seats[sb].name .. "，大盲 " .. seats[bb].name .. "，底池 " .. pot)

    -- Preflop action starts left of the big blind. Heads-up: dealer/SB first.
    -- If that seat already went all-in posting a blind, skip them (or
    -- run out the board when nobody is left to act).
    if withChips == 2 then
        if canAct(seats[sb]) then
            actor = sb
        else
            actor = nextActor(sb)
        end
    else
        actor = nextActor(bb)
    end
    logLine = "底牌已发出"
    screen = "play"
    print("开始一局德州扑克")
    if (not actor) or (not canAct(seats[actor])) or streetDone() then
        progressHand(actor or dealerIndex)
    else
        waitingForPlayer = seats[actor].kind == "player"
        aiTimer = waitingForPlayer and 0 or cfg().AI_WAIT
    end
end


local function applyAction(index, action)
    local s = seats[index]
    if not s or not canAct(s) then
        progressHand(index)
        return
    end
    local toCall = currentBet - s.betThisStreet
    if toCall < 0 then toCall = 0 end

    if action == "fold" then
        s.inHand = false
        s.lastAction = "弃牌"
        s.hasActed = true
        logLine = s.name .. " 弃牌"
    elseif action == "check" or (action == "call" and toCall == 0) then
        s.lastAction = "过牌"
        s.hasActed = true
        logLine = s.name .. " 过牌"
    elseif action == "call" or action == "allin_call" then
        local paid = takeChips(s, toCall)
        if s.allIn or paid < toCall then
            s.lastAction = "全下"
            logLine = s.name .. " 全下（" .. paid .. "）"
        else
            s.lastAction = "跟注 " .. paid
            logLine = s.name .. " 跟注 " .. paid
        end
        s.hasActed = true
    elseif action == "raise" then
        local raiseBy = cfg().BIG_BLIND
        local target = currentBet + raiseBy
        local need = target - s.betThisStreet
        if need >= s.points then
            local paid = takeChips(s, s.points)
            if s.betThisStreet > currentBet then
                currentBet = s.betThisStreet
                raisesThisStreet = raisesThisStreet + 1
                for _, o in ipairs(seats) do
                    if o ~= s and canAct(o) then
                        o.hasActed = false
                    end
                end
            end
            s.lastAction = "全下"
            logLine = s.name .. " 全下（" .. paid .. "）"
        else
            takeChips(s, need)
            currentBet = s.betThisStreet
            raisesThisStreet = raisesThisStreet + 1
            for _, o in ipairs(seats) do
                if o ~= s and canAct(o) then
                    o.hasActed = false
                end
            end
            s.lastAction = "加注至 " .. currentBet
            logLine = s.name .. " 加注至 " .. currentBet
        end
        s.hasActed = true
    end
    print(logLine)
    progressHand(index)
end

-- After betting or blinds: finish the hand, deal the next street, or
-- hand the turn to the next seat that can still act. Never leave the
-- actor on someone who is already all-in or out of chips.
progressHand = function(afterIndex)
    if #livingSeats() <= 1 then
        finishHand()
        return
    end
    if streetDone() then
        if street == "river" then
            finishHand()
        else
            goNextStreet()
        end
        return
    end
    actor = nextActor(afterIndex or dealerIndex)
    if not actor then
        if street == "river" then
            finishHand()
        else
            goNextStreet()
        end
        return
    end
    waitingForPlayer = seats[actor].kind == "player"
    aiTimer = waitingForPlayer and 0 or cfg().AI_WAIT
end

-- Map a decided action onto something applyAction can legally perform.
local function sanitizeAction(s, action)
    local toCall = currentBet - (s.betThisStreet or 0)
    if toCall < 0 then toCall = 0 end
    if action == "raise" then
        if raisesThisStreet >= cfg().MAX_RAISES or s.points <= toCall then
            return toCall > 0 and "call" or "check"
        end
        return "raise"
    end
    if action == "check" then
        return toCall > 0 and "call" or "check"
    end
    if action == "call" then
        return toCall == 0 and "check" or "call"
    end
    if action == "fold" then
        if toCall == 0 then
            return "check"
        end
        return "fold"
    end
    return toCall > 0 and "call" or "check"
end

-- Core decision. hand is 0-1 card strength; roll is 0-1. Used by chooseAI
-- and by the style trial so tests use the same rules as a live hand.
local function decideAction(s, hand, roll)
    local skill = s.skill or 0.45
    local st = s.style or STYLES["稳重"]
    local strength = hand * 0.55 + skill * 0.20 + roll * 0.25
    if st.wild and st.wild > 0 then
        strength = strength + (love.math.random() - 0.5) * st.wild
    end

    local toCall = currentBet - (s.betThisStreet or 0)
    if toCall < 0 then toCall = 0 end
    local cheap = toCall <= cfg().BIG_BLIND
    local invested = (s.betThisStreet or 0) > 0 or street ~= "preflop"
    local potOdds = toCall / math.max(pot, 1)
    local canRaise = raisesThisStreet < cfg().MAX_RAISES
        and s.points > toCall + cfg().BIG_BLIND
    local raiseNeed = st.raiseNeed
    if (street == "preflop" or street == "flop") and st.early > 0 then
        raiseNeed = raiseNeed - st.early
    end

    if toCall == 0 then
        if canRaise and s.points > cfg().BIG_BLIND then
            -- 正直 only value-raises a real made hand, not a lucky roll.
            local honestOk = (s.personality ~= "正直") or (hand >= 0.62)
            if honestOk and strength >= raiseNeed and (roll + skill * 0.15) > st.callPref * 0.5 then
                return "raise"
            end
            if hand < 0.38 and roll < st.bluff then
                return "raise"
            end
        end
        return "check"
    end

    local foldLine = st.foldBase + potOdds * st.potSens - skill * 0.10 - st.loose
    if invested then
        foldLine = foldLine - st.sticky
    end
    if cheap then
        foldLine = foldLine - 0.06
    end
    if strength < foldLine then
        return "fold"
    end
    if canRaise then
        local honestOk = (s.personality ~= "正直") or (hand >= 0.62)
        if honestOk and strength >= raiseNeed and roll > st.callPref then
            return "raise"
        end
        if hand < 0.40 and roll < st.bluff * 0.5 then
            return "raise"
        end
    end
    return "call"
end

local function chooseAI(s)
    local cards = { s.cards[1], s.cards[2] }
    for _, c in ipairs(community) do
        cards[#cards + 1] = c
    end
    local hand = eval.strength01(cards)
    local action = sanitizeAction(s, decideAction(s, hand, love.math.random()))
    local who = s.personality and (s.name .. "（" .. s.personality .. "）") or s.name
    print(string.format("AI %s %s  手牌%.2f 牌技%.2f", who, action, hand, s.skill or 0))
    return action
end

finishHand = function()
    waitingForPlayer = false
    aiTimer = 0
    local live = livingSeats()
    local winners = {}
    local best = -1
    local lines = {}

    if #live == 1 then
        winners = { live[1] }
        lines[#lines + 1] = "其他人已弃牌。"
        lines[#lines + 1] = seats[live[1]].name .. " 赢得底池 " .. pot .. " 积分。"
    else
        street = "showdown"
        for _, i in ipairs(live) do
            local s = seats[i]
            local cards = { s.cards[1], s.cards[2] }
            for _, c in ipairs(community) do
                cards[#cards + 1] = c
            end
            local score = eval.best(cards)
            s.showScore = score
            s.showName = eval.handName(score)
            lines[#lines + 1] = s.name .. "：" .. eval.cardName(s.cards[1])
                .. " " .. eval.cardName(s.cards[2]) .. " ， " .. s.showName
            if score > best then
                best = score
                winners = { i }
            elseif score == best then
                winners[#winners + 1] = i
            end
        end
        local share = math.floor(pot / #winners)
        local names = {}
        for _, i in ipairs(winners) do
            names[#names + 1] = seats[i].name
        end
        if #winners == 1 then
            lines[#lines + 1] = names[1] .. " 赢得底池 " .. pot .. " 积分。"
        else
            lines[#lines + 1] = table.concat(names, "、") .. " 平分底池，每人 " .. share .. " 积分。"
        end
    end

    local share = math.floor(pot / #winners)
    local rest = pot - share * #winners
    for k, i in ipairs(winners) do
        local extra = (k == 1) and rest or 0
        seats[i].points = seats[i].points + share + extra
        seats[i].lastAction = "赢 " .. (share + extra)
    end
    pot = 0
    -- Write stacks first so a partner who just hit 0 can join the party.
    for _, s in ipairs(seats) do
        if s.follower then
            s.follower.pokerPoints = s.points
        elseif s.guard then
            s.guard.pokerPoints = s.points
        end
    end
    offerDialogue = false
    if tableMode == "guards" then
        local night_cave = require("night_cave")
        local playerWon = false
        for _, i in ipairs(winners) do
            if seats[i].kind == "player" then
                playerWon = true
            end
        end
        if playerWon then
            night_cave.notePlayerWin()
        end
        for _, s in ipairs(seats) do
            if s.guard and s.points <= 0 then
                night_cave.noteGuardBust(s.name)
            end
        end
        if night_cave.canOfferDialogue() then
            offerDialogue = true
            lines[#lines + 1] = "你已达到对话条件（累计胜 " .. night_cave.pokerWins()
                .. " 场，或已赢光一名安全员）。"
            lines[#lines + 1] = "按 D 进行对话，按 E 继续玩牌，按 X " .. backLabel() .. "。"
        else
            lines[#lines + 1] = "按 E 再来一局，按 X " .. backLabel() .. "。"
            lines[#lines + 1] = "（对话条件：累计胜 3 场或赢光任意一人。当前胜场 "
                .. night_cave.pokerWins() .. "）"
        end
    else
        for _, note in ipairs(team.checkPokerBusts()) do
            lines[#lines + 1] = note
        end
        lines[#lines + 1] = "按 E 再来一局，按 X 返回酒吧。"
    end
    resultText = lines
    screen = "result"
    print("本局结束")
    for _, line in ipairs(resultText) do
        print("  " .. line)
    end
end

local function buildSeats(player)
    seats = {}
    seats[1] = {
        kind = "player",
        name = "你",
        points = player.points or 0,
        skill = 0,
        follower = nil,
    }
    for i = 1, followers.count() do
        if selected[i] then
            local f = followers.at(i)
            if f then
                if f.pokerPoints == nil then
                    f.pokerPoints = rollPartnerChips(player.points or 0, f.name)
                end
                local personality = personalityOfFollower(f) or "稳重"
                seats[#seats + 1] = {
                    kind = "partner",
                    name = f.name,
                    points = f.pokerPoints,
                    skill = skillOf(f),
                    personality = personality,
                    style = styleOf(personality),
                    follower = f,
                    color = f.color,
                    id = f.id,
                }
                print(string.format("上桌：%s  性格%s  酷炫%d  牌技%.2f  积分 %d",
                    f.name, personality, COOLNESS[f.id] or 6, skillOf(f), f.pokerPoints))
            end
        end
    end
    dealerIndex = 1
end

-- ---------- update / input -----------------------------------------------

function poker.update(dt, player)
    music.updatePoker()
    if screen == "play" then
        if (not actor) or (not seats[actor]) or (not canAct(seats[actor])) then
            progressHand(actor or dealerIndex)
        elseif seats[actor].kind == "player" then
            waitingForPlayer = true
            aiTimer = 0
        elseif not waitingForPlayer then
            aiTimer = aiTimer - dt
            if aiTimer <= 0 then
                applyAction(actor, chooseAI(seats[actor]))
            end
        end
    end
    if screen == "play" or screen == "result" then
        syncPoints(player)
    end
end

function poker.keypressed(scancode, player)
    if screen == "none" then
        if scancode == "e" or scancode == "x" or scancode == "space" or scancode == "return" then
            poker.close()
        end
        return
    end

    if screen == "rules" then
        if scancode == "r" then
            rulesVisible = not rulesVisible
            print(rulesVisible and "显示规则" or "隐藏规则")
            return
        end
        if scancode == "x" then
            poker.close()
            return
        end
        if scancode == "e" or scancode == "space" or scancode == "return" then
            if tableMode == "guards" then
                if #seats < 2 then
                    logLine = "没有带筹码的安全员。"
                    print(logLine)
                    return
                end
                print("安全员桌：跳过选人，直接开局")
                startHand(player)
                return
            end
            if canAutoSeat() then
                selectAllFollowers()
                buildSeats(player)
                if #seats < 2 then
                    logLine = "没有有效的上桌伙伴。"
                    print(logLine)
                    return
                end
                print("伙伴数未超过座位，直接开局")
                startHand(player)
                return
            end
            screen = "select"
            rulesVisible = false
            print("打开选伙伴界面（最多 " .. maxPartners() .. " 名）")
            return
        end
        return
    end

    if screen == "select" then
        if scancode == "r" then
            rulesVisible = not rulesVisible
            print(rulesVisible and "显示规则" or "隐藏规则")
            return
        end
        if scancode == "x" then
            poker.close()
            return
        end
        if scancode == "w" or scancode == "up" then
            selectCursor = selectCursor - 1
            if selectCursor < 1 then selectCursor = followers.count() end
            return
        end
        if scancode == "s" or scancode == "down" then
            selectCursor = selectCursor + 1
            if selectCursor > followers.count() then selectCursor = 1 end
            return
        end
        local num = tonumber(scancode)
        if num and num >= 1 and num <= followers.count() then
            toggleSelect(num)
            return
        end
        if scancode == "space" then
            toggleSelect(selectCursor)
            return
        end
        if scancode == "e" or scancode == "return" or scancode == "kpenter" then
            local n = countSelected()
            if n < 1 then
                logLine = "请至少选择 1 名伙伴上桌。"
                print(logLine)
                return
            end
            if n > maxPartners() then
                logLine = "这张桌最多 " .. maxPartners() .. " 名伙伴。"
                print(logLine)
                return
            end
            buildSeats(player)
            if #seats < 2 then
                logLine = "没有有效的上桌伙伴。"
                return
            end
            startHand(player)
            return
        end
        return
    end

    if screen == "play" then
        if not waitingForPlayer then
            return
        end
        local s = seats[actor]
        local toCall = currentBet - s.betThisStreet
        if scancode == "1" or scancode == "f" then
            applyAction(actor, "fold")
        elseif scancode == "2" or scancode == "c" or scancode == "space" then
            applyAction(actor, toCall > 0 and "call" or "check")
        elseif scancode == "3" or scancode == "g" then
            if raisesThisStreet >= cfg().MAX_RAISES then
                applyAction(actor, toCall > 0 and "call" or "check")
            else
                applyAction(actor, "raise")
            end
        end
        return
    end

    if screen == "result" then
        if scancode == "x" then
            poker.close()
            return
        end
        if tableMode == "guards" and offerDialogue and scancode == "d" then
            poker.close()
            require("night_cave").startDialogue()
            return
        end
        if scancode == "e" or scancode == "space" or scancode == "return" then
            -- Same lineup, same chip stacks, next dealer.
            local ready = 0
            for _, s in ipairs(seats) do
                if s.points >= cfg().SMALL_BLIND then ready = ready + 1 end
            end
            if ready < 2 then
                resultText[#resultText + 1] = "有筹码的人不足两人，无法再来一局。"
                print("无法再来一局")
                return
            end
            -- Rebuild guard seats so busted guards with 0 stay out next hand,
            -- and chip accounts stay in sync.
            if tableMode == "guards" then
                local night_cave = require("night_cave")
                local oldDealer = dealerIndex
                local kept = { seats[1] }
                seats[1].points = player.points or seats[1].points
                for _, g in ipairs(night_cave.guards()) do
                    if (g.pokerPoints or 0) > 0 then
                        kept[#kept + 1] = {
                            kind = "guard",
                            name = g.label,
                            points = g.pokerPoints,
                            skill = skillOf(g),
                            personality = g.personality or "稳重",
                            style = styleOf(g.personality or "稳重"),
                            follower = nil,
                            guard = g,
                            color = g.color,
                            id = g.id,
                            hat = g.hat,
                            body = g.body,
                            accent = g.accent,
                        }
                    end
                end
                seats = kept
                if #seats < 2 then
                    resultText[#resultText + 1] = "有筹码的人不足两人，无法再来一局。"
                    print("无法再来一局")
                    return
                end
                dealerIndex = ((oldDealer - 1) % #seats) + 1
                dealerIndex = dealerIndex % #seats + 1
            else
                dealerIndex = dealerIndex % #seats + 1
            end
            startHand(player)
            return
        end
    end
end

-- ---------- drawing ------------------------------------------------------

local function fontSmall()
    return fonts and fonts.small
end
local function fontMedium()
    return fonts and fonts.medium
end
local function fontLarge()
    return fonts and fonts.large
end

local function box(x, y, w, h)
    love.graphics.rectangle("fill", x, y, w, h)
end

function poker.drawCard(x, y, card, faceDown)
    faces.drawCard(x, y, card, faceDown, fontSmall())
end

local function panel(x, y, w, h)
    love.graphics.setColor(0.10, 0.09, 0.08, 1)
    box(x, y, w, h)
    love.graphics.setColor(0.45, 0.36, 0.22)
    love.graphics.rectangle("line", x + 2, y + 2, w - 4, h - 4)
end

local function drawRulesBody(x, y)
    local fs = fontSmall()
    if fs then love.graphics.setFont(fs) end
    love.graphics.setColor(0.93, 0.90, 0.82)
    local lines = {
        "每人先发 2 张底牌，只有自己能看见。",
        "中间再发出 5 张公共牌，所有人共用。",
        "发牌顺序：翻牌 Flop（3 张）， 转牌 Turn（1 张）， 河牌 River（1 张）。",
        "每轮发牌前后都可以行动：",
        "  弃牌：放弃这副牌，不再争夺底池。",
        "  过牌：这轮还没有人下注时，选择先不给钱。",
        "  跟注：把筹码补到和当前最高下注一样。",
        "  加注：在跟注之外再提高下注额。",
        "用 2 张底牌加公共牌，组成最好的 5 张牌比大小。",
        "牌型从大到小：皇家同花顺＞同花顺＞四条＞葫芦＞同花",
        "            ＞顺子＞三条＞两对＞一对＞高牌。",
        "本桌小盲注 " .. cfg().SMALL_BLIND .. "，大盲注 " .. cfg().BIG_BLIND .. "（固定）。",
        "伙伴用自己的积分账户，用完不会拿你的分。",
        tableMaxSeats == 2
            and "这是 2 人桌，最多 2 座（你 + 1 名伙伴）。不用坐满也能开局。"
            or "这是 6 人桌，最多 6 座（你 + 最多 5 名伙伴）。不用坐满也能开局。",
        "伙伴的性格会影响打法，外形更酷的牌技更好。",
    }
    for i, line in ipairs(lines) do
        love.graphics.print(line, x, y + (i - 1) * 22)
    end
end

local function dimAll()
    love.graphics.setColor(0.07, 0.06, 0.06, 1)
    box(0, 0, 800, 600)
end

local function drawNone()
    dimAll()
    panel(200, 160, 400, 220)
    local fm = fontMedium()
    if fm then love.graphics.setFont(fm) end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = (lastMessage == "nopoints") and "积分不足" or "还没有伙伴"
    local tw = fm and fm:getWidth(title) or 120
    love.graphics.print(title, 200 + (400 - tw) / 2, 180)
    local fs = fontSmall()
    if fs then love.graphics.setFont(fs) end
    love.graphics.setColor(0.93, 0.90, 0.82)
    local msg
    if lastMessage == "nopoints" then
        msg = "至少需要小盲注 " .. cfg().SMALL_BLIND .. " 积分才能上桌。\n去草丛战斗或兑换之前先攒一点积分吧。\n\n按 E 或 X 返回酒吧。"
    else
        msg = "没有跟随的伙伴，不能开局。\n先在草丛战斗后邀请伙伴跟随，再走到桌子按 E。\n\n按 E 或 X 返回酒吧。"
    end
    love.graphics.print(msg, 230, 230)
end

local function drawRulesScreen()
    dimAll()
    panel(80, 40, 640, 520)
    local fm = fontMedium()
    if fm then love.graphics.setFont(fm) end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = tableTitle()
    local tw = fm and fm:getWidth(title) or 160
    love.graphics.print(title, 80 + (640 - tw) / 2, 56)
    if rulesVisible then
        drawRulesBody(110, 100)
    else
        local fs = fontSmall()
        if fs then love.graphics.setFont(fs) end
        love.graphics.setColor(0.80, 0.78, 0.70)
        love.graphics.print("规则说明已隐藏。按 R 再显示。", 110, 200)
    end
    local fs = fontSmall()
    if fs then love.graphics.setFont(fs) end
    love.graphics.setColor(0.90, 0.80, 0.45)
    local nextTip = canAutoSeat()
        and "R 显示/隐藏规则    E / 空格 / 回车 开始（不满员也可开）    X 返回"
        or "R 显示/隐藏规则    E / 空格 / 回车 去选伙伴    X 返回"
    love.graphics.print(nextTip, 110, 520)
end

local function drawSelect()
    if rulesVisible then
        dimAll()
        panel(40, 20, 720, 560)
        local fm = fontMedium()
        if fm then love.graphics.setFont(fm) end
        love.graphics.setColor(0.95, 0.90, 0.72)
        love.graphics.print("规则说明", 60, 36)
        drawRulesBody(60, 80)
        local fs = fontSmall()
        if fs then love.graphics.setFont(fs) end
        love.graphics.setColor(0.90, 0.80, 0.45)
        love.graphics.print("R 隐藏规则，回到选人    X " .. backLabel(), 60, 540)
        return
    end
    dimAll()
    panel(80, 40, 640, 520)
    local fm = fontMedium()
    if fm then love.graphics.setFont(fm) end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = (tableMaxSeats == 2)
        and "选择 1 名伙伴上桌（2 人桌）"
        or "选择 1–" .. maxPartners() .. " 名伙伴上桌（6 人桌，不满员也可开）"
    local tw = fm and fm:getWidth(title) or 200
    love.graphics.print(title, 80 + (640 - tw) / 2, 56)
    local fs = fontSmall()
    if fs then love.graphics.setFont(fs) end
    for i = 1, followers.count() do
        local f = followers.at(i)
        local rowY = 100 + (i - 1) * 56
        if i == selectCursor then
            love.graphics.setColor(0.32, 0.24, 0.10)
            box(110, rowY - 6, 580, 52)
        end
        if selected[i] then
            love.graphics.setColor(0.85, 0.70, 0.25)
            box(120, rowY + 8, 22, 22)
            love.graphics.setColor(0.15, 0.12, 0.08)
            love.graphics.print("√", 124, rowY + 10)
        else
            love.graphics.setColor(0.35, 0.32, 0.28)
            love.graphics.rectangle("line", 120, rowY + 8, 22, 22)
        end
        if f and f.color then
            sprites.drawBeastBody(150, rowY + 4, 1, f.color, f.id)
        end
        love.graphics.setColor(0.95, 0.93, 0.88)
        local extra = ""
        if f then
            extra = string.format("  攻%d 防%d 速%d", f.atk or 0, f.def or 0, f.spd or 0)
            if f.pokerPoints then
                extra = extra .. "  账户 " .. f.pokerPoints
            end
            if f.atWork then
                extra = extra .. "  工作中"
            end
        end
        love.graphics.print((f and f.name or "?") .. extra, 200, rowY + 12)
        love.graphics.setColor(0.70, 0.68, 0.60)
        love.graphics.print(tostring(i), 100, rowY + 12)
    end
    love.graphics.setColor(0.78, 0.74, 0.62)
    love.graphics.print("性格会影响打法，外形更酷的牌技更好。", 110, 496)
    love.graphics.setColor(0.90, 0.80, 0.45)
    love.graphics.print(logLine ~= "" and logLine or "空格或数字键勾选，E / 回车开始，R 查看规则，X 返回", 110, 520)
end

local STREET_LABEL = {
    preflop = "底牌圈",
    flop = "翻牌圈",
    turn = "转牌圈",
    river = "河牌圈",
    showdown = "摊牌",
}

local function drawPlay()
    -- Full stone table background.
    love.graphics.setColor(0.07, 0.06, 0.06, 1)
    box(0, 0, 800, 600)
    love.graphics.setColor(0.14, 0.22, 0.16, 1)
    box(80, 70, 640, 360)
    love.graphics.setColor(0.10, 0.16, 0.12, 1)
    box(110, 95, 580, 310)

    local fs = fontSmall()
    local fm = fontMedium()
    if fm then love.graphics.setFont(fm) end
    love.graphics.setColor(0.95, 0.90, 0.72)
    love.graphics.print("底池  " .. pot, 340, 80)
    if fs then love.graphics.setFont(fs) end
    love.graphics.setColor(0.80, 0.78, 0.65)
    love.graphics.print(STREET_LABEL[street] or "", 80, 16)
    love.graphics.print("小盲 " .. cfg().SMALL_BLIND .. " / 大盲 " .. cfg().BIG_BLIND, 560, 16)

    -- Community cards in the middle.
    local cx = 220
    for i = 1, 5 do
        local x = cx + (i - 1) * 70
        if community[i] then
            poker.drawCard(x, 160, community[i], false)
        else
            love.graphics.setColor(0.12, 0.18, 0.14)
            box(x, 160, 52, 72)
        end
    end

    -- Partners around the table (skip seat 1, the player, drawn at the bottom).
    local partnerSeats = {}
    for i = 2, #seats do
        partnerSeats[#partnerSeats + 1] = i
    end
    local slots = {
        { x = 130, y = 90 },
        { x = 560, y = 90 },
        { x = 80,  y = 250 },
        { x = 620, y = 250 },
        { x = 400, y = 70 },
    }
    for n, i in ipairs(partnerSeats) do
        local pos = slots[n] or slots[1]
        local s = seats[i]
        love.graphics.setColor(0.08, 0.07, 0.06, 1)
        box(pos.x - 8, pos.y - 6, 150, 86)
        if s.kind == "guard" then
            require("night_cave").drawGuardSprite(pos.x, pos.y, s.guard or s)
        elseif s.color and s.id then
            sprites.drawBeastBody(pos.x, pos.y, 1, s.color, s.id)
        end
        if fs then love.graphics.setFont(fs) end
        love.graphics.setColor(0.95, 0.93, 0.88)
        love.graphics.print(s.name, pos.x + 40, pos.y)
        love.graphics.setColor(0.90, 0.80, 0.45)
        love.graphics.print("积分 " .. s.points, pos.x + 40, pos.y + 18)
        love.graphics.setColor(0.75, 0.75, 0.70)
        love.graphics.print(s.lastAction or "", pos.x + 40, pos.y + 36)
        if i == actor and screen == "play" and (not waitingForPlayer) and canAct(s) then
            love.graphics.setColor(0.95, 0.80, 0.30)
            love.graphics.print("思考中", pos.x + 40, pos.y + 54)
        end
        if street == "showdown" and s.inHand and s.cards then
            poker.drawCard(pos.x, pos.y + 86, s.cards[1], false)
            poker.drawCard(pos.x + 40, pos.y + 86, s.cards[2], false)
        end
    end

    -- Player at the bottom: hole cards, chips, actions.
    local p = seats[1]
    if fm then love.graphics.setFont(fm) end
    love.graphics.setColor(0.95, 0.90, 0.72)
    love.graphics.print("你的底牌", 80, 450)
    if p and p.cards then
        poker.drawCard(80, 480, p.cards[1], false)
        poker.drawCard(140, 480, p.cards[2], false)
    end
    if fs then love.graphics.setFont(fs) end
    love.graphics.setColor(0.90, 0.80, 0.45)
    love.graphics.print("你的积分  " .. (p and p.points or 0), 220, 490)
    love.graphics.setColor(0.80, 0.78, 0.70)
    love.graphics.print(p and (p.lastAction or "") or "", 220, 512)
    love.graphics.setColor(0.85, 0.82, 0.70)
    love.graphics.print(logLine, 220, 534)

    if waitingForPlayer and p then
        local toCall = currentBet - p.betThisStreet
        if toCall < 0 then toCall = 0 end
        local b1, b2, b3 = "1  弃牌", "2  过牌", "3  加注"
        if toCall > 0 then
            if toCall >= p.points then
                b2 = "2  全下 " .. p.points
            else
                b2 = "2  跟注 " .. toCall
            end
        end
        if raisesThisStreet >= cfg().MAX_RAISES then
            b3 = "3  （本轮不能再加注）"
        end
        love.graphics.setColor(0.32, 0.24, 0.10)
        box(500, 470, 270, 36)
        box(500, 512, 270, 36)
        box(500, 554, 270, 36)
        love.graphics.setColor(0.95, 0.92, 0.80)
        love.graphics.print(b1, 516, 478)
        love.graphics.print(b2, 516, 520)
        love.graphics.print(b3, 516, 562)
    end
end

local function drawResult()
    drawPlay()
    panel(140, 80, 520, 360)
    local fm = fontMedium()
    if fm then love.graphics.setFont(fm) end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = "本局结算"
    local tw = fm and fm:getWidth(title) or 80
    love.graphics.print(title, 140 + (520 - tw) / 2, 96)
    local fs = fontSmall()
    if fs then love.graphics.setFont(fs) end
    love.graphics.setColor(0.93, 0.90, 0.82)
    for i, line in ipairs(resultText) do
        love.graphics.print(line, 170, 140 + (i - 1) * 24)
    end
    love.graphics.setColor(0.90, 0.80, 0.45)
    if tableMode == "guards" and offerDialogue then
        love.graphics.print("D 对话     E / 空格 再来一局     X " .. backLabel(), 170, 400)
    else
        love.graphics.print("E / 空格 / 回车 再来一局     X " .. backLabel(), 170, 400)
    end
end

function poker.draw()
    if screen == "closed" then
        return
    end
    if screen == "none" then
        drawNone()
    elseif screen == "rules" then
        drawRulesScreen()
    elseif screen == "select" then
        drawSelect()
    elseif screen == "play" then
        drawPlay()
    elseif screen == "result" then
        drawResult()
    end
end

-- Testing aid only. When true, poker.load prints a 200-roll style
-- comparison (fold / call / raise rates). Put back to nil.

-- Testing aids for the night-cave guard table. Always nil after tests.
poker.TEST_OPEN_GUARDS = nil
-- When "plain" or "choice", jump to a fake result screen after open+start.
poker.TEST_SKIP_TO_RESULT = nil

function poker.applyTestAids(player)
    if not player then return end
    if poker.TEST_OPEN_GUARDS then
        poker.openGuardTable(player)
        if screen == "rules" and #seats >= 2 then
            startHand(player)
        end
        if poker.TEST_SKIP_TO_RESULT and screen == "play" then
            -- End the hand immediately with the player as sole winner.
            for _, s in ipairs(seats) do
                if s.kind == "player" then
                    s.inHand = true
                else
                    s.inHand = false
                    s.lastAction = "弃牌"
                end
            end
            pot = math.max(pot, 30)
            finishHand()
            if poker.TEST_SKIP_TO_RESULT == "choice" then
                local night_cave = require("night_cave")
                -- Ensure condition is met for the D option.
                while night_cave.pokerWins() < 3 do
                    night_cave.notePlayerWin()
                end
                offerDialogue = true
                resultText[#resultText + 1] = "（测试）已强制满足对话条件。"
                resultText[#resultText + 1] = "按 D 进行对话，按 E 继续玩牌，按 X " .. backLabel() .. "。"
            end
        end
    end
end

poker.TEST_LOG_STYLES = nil

-- Testing aid only. When true, a close-up sheet of the new faces is drawn
-- instead of the world. Put back to nil after screenshots.
poker.TEST_SHOW_FACES = nil

function poker.drawFaceGallery()
    faces.drawGallery(fonts)
end

-- Run several fixed spots through decideAction so personality
-- differences show up as counts, not one noisy live hand.
function poker.logStyleTrial()
    local saved = {
        street = street,
        pot = pot,
        currentBet = currentBet,
        raisesThisStreet = raisesThisStreet,
    }
    local function count(label, personality, skill, hand, toCall, potSize, whichStreet, invested, n)
        street = whichStreet
        pot = potSize
        raisesThisStreet = 0
        local fold, call, raise, check = 0, 0, 0, 0
        local s = {
            name = personality,
            personality = personality,
            style = styleOf(personality),
            skill = skill,
            points = 80,
            betThisStreet = invested and 10 or 0,
        }
        if invested then
            currentBet = 10 + toCall
        else
            currentBet = toCall
        end
        n = n or 200
        for _ = 1, n do
            local a = decideAction(s, hand, love.math.random())
            if a == "fold" then
                fold = fold + 1
            elseif a == "call" then
                call = call + 1
            elseif a == "raise" then
                raise = raise + 1
            else
                check = check + 1
            end
        end
        print(string.format(
            "风格试验 %s  %s  手牌%.2f 牌技%.2f  弃%d 跟/过%d 加%d  (n=%d)",
            label, personality, hand, skill, fold, call + check, raise, n))
    end
    local mid = 0.45
    count("弱牌面对下注", "谨慎", mid, 0.15, 10, 30, "preflop", false, 200)
    count("弱牌面对下注", "憨厚", mid, 0.15, 10, 30, "preflop", false, 200)
    count("弱牌可自由加注", "高傲", mid, 0.20, 0, 20, "flop", false, 200)
    count("弱牌可自由加注", "调皮", mid, 0.20, 0, 20, "flop", false, 200)
    count("弱牌可自由加注", "正直", mid, 0.20, 0, 20, "flop", false, 200)
    count("中牌面对大注", "机敏", mid, 0.45, 20, 30, "flop", false, 200)
    count("中牌面对大注", "憨厚", mid, 0.45, 20, 30, "flop", false, 200)
    count("已入池中弱牌", "固执", mid, 0.35, 10, 40, "flop", true, 200)
    count("已入池中弱牌", "坚忍", mid, 0.35, 10, 40, "flop", true, 200)
    count("已入池中弱牌", "谨慎", mid, 0.35, 10, 40, "flop", true, 200)
    count("强牌可自由加注", "冷酷", mid, 0.85, 0, 20, "turn", false, 200)
    count("强牌可自由加注", "勇猛", mid, 0.85, 0, 20, "turn", false, 200)
    count("强牌可自由加注", "憨厚", mid, 0.85, 0, 20, "turn", false, 200)
    count("酷炫牌技-高", "稳重", skillOf({ id = "yanlue" }), 0.40, 10, 30, "flop", false, 200)
    count("酷炫牌技-低", "稳重", skillOf({ id = "tiedun" }), 0.40, 10, 30, "flop", false, 200)
    street = saved.street
    pot = saved.pot
    currentBet = saved.currentBet
    raisesThisStreet = saved.raisesThisStreet
end

return poker
