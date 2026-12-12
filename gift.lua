-- Gifting food to partners. Bonuses are in one easy-to-edit table.
-- Friendship is only for display in this step (a heart and a number).

local gift = {}

-- friendship: 饮料 +1，披萨 +2，甜点 +3
-- stats: 饮料偏攻，披萨偏防，甜点三项都加一点
-- caps stop the numbers from growing without limit
gift.CONFIG = {
    friendshipMax = 10,
    statCap = 8,   -- max bonus from gifts on each of atk / def / spd
    bonuses = {
        worm_drink    = { friendship = 1, atk = 1, def = 0, spd = 0 },
        seaweed_pizza = { friendship = 2, atk = 0, def = 1, spd = 0 },
        jelly_dessert = { friendship = 3, atk = 1, def = 1, spd = 1 },
    },
}

local fonts
local noticeLines = nil
local noticeTimer = 0
local NOTICE_SECONDS = 4.0

function gift.load(fontTable)
    fonts = fontTable
end

function gift.update(dt)
    if noticeTimer > 0 then
        noticeTimer = math.max(0, noticeTimer - dt)
        if noticeTimer <= 0 then
            noticeLines = nil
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

local function grow(current, add, cap)
    if add <= 0 then
        return 0, current
    end
    local room = cap - current
    if room <= 0 then
        return 0, current
    end
    if add > room then
        add = room
    end
    return add, current + add
end

-- Apply one gift. Returns nil and a reason if nothing can be given
-- (both friendship and stats are already at the cap). On success,
-- returns a result table describing what actually changed.
function gift.apply(follower, item)
    if not follower or not item then
        return nil, "没有可以赠送的伙伴。"
    end
    local bonus = gift.CONFIG.bonuses[item.id]
    if not bonus then
        return nil, "这种食物不能赠送。"
    end
    follower.friendship = follower.friendship or 0
    follower.giftAtk = follower.giftAtk or 0
    follower.giftDef = follower.giftDef or 0
    follower.giftSpd = follower.giftSpd or 0

    local cap = gift.CONFIG.statCap
    local fAdd, newF = grow(follower.friendship, bonus.friendship, gift.CONFIG.friendshipMax)
    local aAdd, newA = grow(follower.giftAtk, bonus.atk, cap)
    local dAdd, newD = grow(follower.giftDef, bonus.def, cap)
    local sAdd, newS = grow(follower.giftSpd, bonus.spd, cap)

    if fAdd <= 0 and aAdd <= 0 and dAdd <= 0 and sAdd <= 0 then
        return nil, follower.name .. " 的好感和属性都已达上限，没有赠送。"
    end

    follower.friendship = newF
    follower.giftAtk = newA
    follower.giftDef = newD
    follower.giftSpd = newS
    follower.atk = follower.atk + aAdd
    follower.def = follower.def + dAdd
    follower.spd = follower.spd + sAdd

    local parts = {}
    if fAdd > 0 then
        parts[#parts + 1] = "好感 +" .. fAdd .. "（现 " .. follower.friendship .. "）"
    end
    if aAdd > 0 then
        parts[#parts + 1] = "攻击 +" .. aAdd .. "（现 " .. follower.atk .. "）"
    end
    if dAdd > 0 then
        parts[#parts + 1] = "防御 +" .. dAdd .. "（现 " .. follower.def .. "）"
    end
    if sAdd > 0 then
        parts[#parts + 1] = "速度 +" .. sAdd .. "（现 " .. follower.spd .. "）"
    end
    if #parts == 0 then
        parts[1] = "没有变化"
    end

    local lines = {
        "把" .. item.name .. " 送给了 " .. follower.name .. "。",
        table.concat(parts, "，"),
    }
    setNotice(lines)
    return {
        friendship = fAdd,
        atk = aAdd,
        def = dAdd,
        spd = sAdd,
        lines = lines,
    }
end

function gift.drawHeart(x, y)
    -- A tiny red heart made of boxes, no image file.
    love.graphics.setColor(0.85, 0.18, 0.28)
    love.graphics.rectangle("fill", x, y + 2, 4, 4)
    love.graphics.rectangle("fill", x + 5, y + 2, 4, 4)
    love.graphics.rectangle("fill", x + 2, y + 5, 6, 4)
    love.graphics.rectangle("fill", x + 3, y + 8, 4, 2)
    love.graphics.setColor(1, 0.55, 0.60)
    love.graphics.rectangle("fill", x + 1, y + 3, 2, 2)
end

-- A heart and the friendship number, drawn above a 24–32px sprite.
function gift.drawTag(follower, x, y)
    local n = follower.friendship or 0
    if n <= 0 then
        return
    end
    gift.drawHeart(x + 4, y - 12)
    if fonts and fonts.small then
        love.graphics.setFont(fonts.small)
    end
    love.graphics.setColor(1, 0.85, 0.88)
    love.graphics.print(tostring(n), x + 16, y - 14)
end

function gift.drawNotice()
    if not noticeLines then
        return
    end
    local medium = fonts and fonts.medium
    local small = fonts and fonts.small
    local font = medium or small
    if font then
        love.graphics.setFont(font)
    end
    local barW, lineH = 500, 28
    local barH = 20 + #noticeLines * lineH
    local barX = 800 - barW - 16
    local barY = 16
    love.graphics.setColor(0.08, 0.07, 0.05, 1)
    love.graphics.rectangle("fill", barX, barY, barW, barH, 8, 8)
    love.graphics.setColor(0.95, 0.45, 0.50)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", barX, barY, barW, barH, 8, 8)
    love.graphics.setColor(1, 0.92, 0.90)
    for i, line in ipairs(noticeLines) do
        local tw = font and font:getWidth(line) or 200
        love.graphics.print(line, barX + (barW - tw) / 2, barY + 8 + (i - 1) * lineH)
    end
end

return gift
