-- Deck, card labels, and 5-card hand ranking for Texas Hold'em.
-- Best hand of 5 from 5, 6 or 7 cards is found by trying every group of 5.

local eval = {}

local RANK_NAME = {
    [2] = "2", [3] = "3", [4] = "4", [5] = "5", [6] = "6",
    [7] = "7", [8] = "8", [9] = "9", [10] = "10",
    [11] = "J", [12] = "Q", [13] = "K", [14] = "A",
}

eval.SUIT_NAME = { "黑桃", "红桃", "梅花", "方块" }
eval.SUIT_RED = { false, true, false, true }

eval.HAND_NAME = {
    [10] = "皇家同花顺",
    [9]  = "同花顺",
    [8]  = "四条",
    [7]  = "葫芦",
    [6]  = "同花",
    [5]  = "顺子",
    [4]  = "三条",
    [3]  = "两对",
    [2]  = "一对",
    [1]  = "高牌",
}

function eval.rankName(rank)
    return RANK_NAME[rank] or "?"
end

function eval.cardName(card)
    return eval.SUIT_NAME[card.suit] .. eval.rankName(card.rank)
end

function eval.makeDeck()
    local deck = {}
    for suit = 1, 4 do
        for rank = 2, 14 do
            deck[#deck + 1] = { rank = rank, suit = suit }
        end
    end
    return deck
end

function eval.shuffle(deck)
    for i = #deck, 2, -1 do
        local j = love.math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
end

-- Pack a category (1-10) and up to 5 kickers into one number, high first.
local function pack(category, kickers)
    local n = category
    for i = 1, 5 do
        n = n * 16 + (kickers[i] or 0)
    end
    return n
end

function eval.category(score)
    return math.floor(score / (16 * 16 * 16 * 16 * 16))
end

function eval.handName(score)
    return eval.HAND_NAME[eval.category(score)] or "高牌"
end

-- Score a 5-card hand. Higher is better.
function eval.score5(cards)
    local rc = {}
    local sc = {}
    local ranks = {}
    for i = 1, 5 do
        local r = cards[i].rank
        local s = cards[i].suit
        rc[r] = (rc[r] or 0) + 1
        sc[s] = (sc[s] or 0) + 1
        ranks[i] = r
    end
    table.sort(ranks, function(a, b) return a > b end)

    local isFlush = false
    for _, n in pairs(sc) do
        if n == 5 then
            isFlush = true
        end
    end

    -- Unique ranks, high to low.
    local unique = {}
    for r = 14, 2, -1 do
        if rc[r] then
            unique[#unique + 1] = r
        end
    end

    local isStraight = false
    local straightHigh = 0
    if #unique == 5 and unique[1] - unique[5] == 4 then
        isStraight = true
        straightHigh = unique[1]
    elseif #unique == 5 and unique[1] == 14
        and unique[2] == 5 and unique[3] == 4
        and unique[4] == 3 and unique[5] == 2 then
        -- A-2-3-4-5, the wheel. Five is the high card.
        isStraight = true
        straightHigh = 5
    end

    -- Groups of the same rank: most cards first, then higher rank.
    local groups = {}
    for r, n in pairs(rc) do
        groups[#groups + 1] = { rank = r, count = n }
    end
    table.sort(groups, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.rank > b.rank
    end)

    if isStraight and isFlush then
        if straightHigh == 14 then
            return pack(10, { 14, 13, 12, 11, 10 })
        end
        return pack(9, { straightHigh })
    end
    if groups[1].count == 4 then
        return pack(8, { groups[1].rank, groups[2].rank })
    end
    if groups[1].count == 3 and groups[2] and groups[2].count == 2 then
        return pack(7, { groups[1].rank, groups[2].rank })
    end
    if isFlush then
        return pack(6, ranks)
    end
    if isStraight then
        return pack(5, { straightHigh })
    end
    if groups[1].count == 3 then
        local kick = {}
        for i = 2, #groups do
            kick[#kick + 1] = groups[i].rank
        end
        return pack(4, { groups[1].rank, kick[1], kick[2] })
    end
    if groups[1].count == 2 and groups[2] and groups[2].count == 2 then
        return pack(3, { groups[1].rank, groups[2].rank, groups[3].rank })
    end
    if groups[1].count == 2 then
        local kick = {}
        for i = 2, #groups do
            kick[#kick + 1] = groups[i].rank
        end
        return pack(2, { groups[1].rank, kick[1], kick[2], kick[3] })
    end
    return pack(1, ranks)
end

local function each5(cards, fn)
    local n = #cards
    if n == 5 then
        fn(cards)
        return
    end
    for a = 1, n - 4 do
        for b = a + 1, n - 3 do
            for c = b + 1, n - 2 do
                for d = c + 1, n - 1 do
                    for e = d + 1, n do
                        fn({ cards[a], cards[b], cards[c], cards[d], cards[e] })
                    end
                end
            end
        end
    end
end

-- Best 5-card score from 5, 6 or 7 cards. Also returns one best group.
function eval.best(cards)
    local bestScore, bestFive = -1, cards
    each5(cards, function(five)
        local s = eval.score5(five)
        if s > bestScore then
            bestScore = s
            bestFive = five
        end
    end)
    return bestScore, bestFive
end

-- A 0-1 estimate used by the AI (cards matter more than this being exact).
function eval.strength01(cards)
    if #cards < 5 then
        -- Just the two hole cards.
        local a, b = cards[1], cards[2]
        local r1, r2 = a.rank, b.rank
        if r1 < r2 then
            r1, r2 = r2, r1
        end
        if r1 == r2 then
            return math.min(0.96, 0.46 + r1 / 14 * 0.50)
        end
        local s = r1 / 14 * 0.34 + r2 / 14 * 0.20
        if a.suit == b.suit then
            s = s + 0.08
        end
        local gap = r1 - r2
        if gap == 1 then
            s = s + 0.08
        elseif gap == 2 then
            s = s + 0.04
        end
        if r1 == 14 then
            s = s + 0.05
        end
        return math.min(0.80, s)
    end
    local score = eval.best(cards)
    local cat = eval.category(score)
    local map = {
        [1] = 0.18, [2] = 0.40, [3] = 0.55, [4] = 0.66, [5] = 0.75,
        [6] = 0.82, [7] = 0.88, [8] = 0.94, [9] = 0.98, [10] = 0.99,
    }
    return map[cat] or 0.18
end

function eval.selfCheck()
    local function c(r, s)
        return { rank = r, suit = s }
    end
    local royal = { c(14, 2), c(13, 2), c(12, 2), c(11, 2), c(10, 2) }
    local wheel = { c(14, 1), c(5, 2), c(4, 3), c(3, 4), c(2, 1) }
    local boat  = { c(9, 1), c(9, 2), c(9, 3), c(4, 1), c(4, 2) }
    local flush = { c(14, 1), c(12, 1), c(8, 1), c(6, 1), c(3, 1) }
    local aces  = { c(14, 1), c(14, 2), c(8, 3), c(5, 4), c(2, 1) }
    local kings = { c(13, 1), c(13, 2), c(8, 3), c(5, 4), c(2, 2) }
    local ok = eval.handName(eval.score5(royal)) == "皇家同花顺"
        and eval.handName(eval.score5(wheel)) == "顺子"
        and eval.score5(boat) > eval.score5(flush)
        and eval.score5(aces) > eval.score5(kings)
    if not ok then
        print("牌型计算自检失败")
        return false
    end
    print("牌型计算自检通过")
    return true
end

return eval
