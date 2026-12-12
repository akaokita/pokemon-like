-- A simple bag of bought food. Open with I (or B) on the overworld or in
-- the bar, but not during battle or the follow quiz.
-- In battle, food is used from the battle menu instead. Out of battle,
-- the bag can gift food to a partner.

local shop = require("shop")
local gift = require("gift")
local followers = require("followers")
local team = require("team")

local inventory = {}

local counts = {}
local open = false
local mode = "bag"          -- "bag" or "gift"
local itemCursor = 1
local giftCursor = 1
local message = nil
local messageTimer = 0
local MESSAGE_SECONDS = 2.0
local fonts

function inventory.load(fontTable)
    fonts = fontTable
end

function inventory.isOpen()
    return open
end

local function flash(text)
    message = text
    messageTimer = MESSAGE_SECONDS
    print(text)
end

function inventory.ownedItems()
    local list = {}
    for _, item in ipairs(shop.items) do
        if (counts[item.id] or 0) > 0 then
            list[#list + 1] = item
        end
    end
    return list
end

function inventory.open()
    open = true
    mode = "bag"
    itemCursor = 1
    giftCursor = 1
    message = nil
    messageTimer = 0
    print("打开背包")
end

function inventory.close()
    if open then
        print("关闭背包")
    end
    open = false
    mode = "bag"
    message = nil
end

function inventory.toggle()
    if open then
        inventory.close()
    else
        inventory.open()
    end
end

function inventory.count(id)
    return counts[id] or 0
end

function inventory.isEmpty()
    for _, item in ipairs(shop.items) do
        if (counts[item.id] or 0) > 0 then
            return false
        end
    end
    return true
end

function inventory.add(id, amount)
    amount = amount or 1
    counts[id] = (counts[id] or 0) + amount
    local itemName = id
    for _, item in ipairs(shop.items) do
        if item.id == id then
            itemName = item.name
            break
        end
    end
    print("获得 " .. itemName .. " x" .. amount .. "（现有 " .. counts[id] .. "）")
end

function inventory.remove(id, amount)
    amount = amount or 1
    if (counts[id] or 0) < amount then
        return false
    end
    counts[id] = counts[id] - amount
    return true
end

function inventory.update(dt)
    if messageTimer > 0 then
        messageTimer = math.max(0, messageTimer - dt)
        if messageTimer <= 0 then
            message = nil
        end
    end
end

local function selectedItem()
    local owned = inventory.ownedItems()
    if itemCursor < 1 then
        itemCursor = 1
    end
    if itemCursor > #owned and #owned > 0 then
        itemCursor = #owned
    end
    return owned[itemCursor]
end

local function startGift()
    if inventory.isEmpty() then
        flash("背包里没有食物。")
        return
    end
    if followers.count() <= 0 then
        flash("现在没有可以赠送的伙伴。")
        return
    end
    local item = selectedItem()
    if not item then
        flash("请先选择一种食物。")
        return
    end
    mode = "gift"
    giftCursor = 1
    message = nil
    print("选择赠送对象：" .. item.name)
end

local function confirmGift()
    local item = selectedItem()
    local f = followers.at(giftCursor)
    if not item or not f then
        return
    end
    local result, err = gift.apply(f, item)
    if not result then
        flash(err or "不能赠送。")
        return
    end
    inventory.remove(item.id, 1)
    mode = "bag"
    if inventory.count(item.id) <= 0 then
        itemCursor = 1
    end
end

function inventory.keypressed(scancode)
    if scancode == "i" or scancode == "b" then
        inventory.close()
        return
    end
    if scancode == "x" or scancode == "e" then
        if mode == "gift" then
            mode = "bag"
            message = nil
            return
        end
        inventory.close()
        return
    end
    if mode == "gift" then
        if scancode == "w" or scancode == "up" then
            giftCursor = math.max(1, giftCursor - 1)
            return
        end
        if scancode == "s" or scancode == "down" then
            giftCursor = math.min(math.max(1, followers.count()), giftCursor + 1)
            return
        end
        local num = tonumber(scancode)
        if num and followers.at(num) then
            giftCursor = num
            confirmGift()
            return
        end
        if scancode == "space" or scancode == "return" or scancode == "kpenter" or scancode == "z" or scancode == "g" then
            confirmGift()
        end
        return
    end

    local owned = inventory.ownedItems()
    if scancode == "w" or scancode == "up" then
        itemCursor = math.max(1, itemCursor - 1)
        return
    end
    if scancode == "s" or scancode == "down" then
        itemCursor = math.min(math.max(1, #owned), itemCursor + 1)
        return
    end
    if scancode == "g" or scancode == "space" or scancode == "return" or scancode == "kpenter" or scancode == "z" then
        startGift()
    end
end

local function roleTag(f)
    if team.contains(f) then
        return "队伍"
    end
    if f.atWork then
        return "工作中"
    end
    return "跟随"
end

function inventory.draw()
    if not open then
        return
    end
    local small = fonts and fonts.small
    local medium = fonts and fonts.medium
    if small then
        love.graphics.setFont(small)
    end

    -- Solid panel on the right so it does not cover the HUD.
    local w, h = 400, 420
    local x = 800 - w - 16
    local y = 80
    love.graphics.setColor(0.10, 0.09, 0.08, 1)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(0.45, 0.36, 0.22)
    love.graphics.rectangle("line", x + 2, y + 2, w - 4, h - 4)

    if medium then
        love.graphics.setFont(medium)
    end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = (mode == "gift") and "赠送给伙伴" or "背包"
    local tw = medium and medium:getWidth(title) or 40
    love.graphics.print(title, x + (w - tw) / 2, y + 12)

    if small then
        love.graphics.setFont(small)
    end

    if mode == "gift" then
        local item = selectedItem()
        love.graphics.setColor(0.90, 0.85, 0.55)
        love.graphics.print("食物：" .. (item and item.name or "？"), x + 20, y + 48)
        for i = 1, followers.count() do
            local f = followers.at(i)
            local rowY = y + 78 + (i - 1) * 52
            if i == giftCursor then
                love.graphics.setColor(0.32, 0.24, 0.10, 1)
                love.graphics.rectangle("fill", x + 12, rowY, w - 24, 48)
                love.graphics.setColor(0.95, 0.80, 0.30)
                love.graphics.print(">", x + 16, rowY + 14)
            end
            if f and f.color then
                local sprites = require("sprites")
                sprites.drawBeastBody(x + 36, rowY + 8, 1, f.color, f.id)
            end
            love.graphics.setColor(0.95, 0.93, 0.88)
            local name = (f and f.name or "？") .. "  " .. roleTag(f)
            love.graphics.print(name, x + 78, rowY + 4)
            if f then
                gift.drawTag(f, x + 300, rowY + 6)
                love.graphics.setColor(0.80, 0.78, 0.70)
                love.graphics.print(
                    "好感 " .. (f.friendship or 0)
                        .. "  攻" .. f.atk .. " 防" .. f.def .. " 速" .. f.spd,
                    x + 78, rowY + 24
                )
            end
        end
    elseif inventory.isEmpty() then
        love.graphics.setColor(0.80, 0.78, 0.70)
        local empty = "背包是空的。"
        local ew = small and small:getWidth(empty) or 80
        love.graphics.print(empty, x + (w - ew) / 2, y + 140)
        love.graphics.setColor(0.65, 0.62, 0.55)
        local tip = "靠近岩釜按 E，可以用积分兑换食物。"
        local tipw = small and small:getWidth(tip) or 200
        love.graphics.print(tip, x + (w - tipw) / 2, y + 170)
    else
        local owned = inventory.ownedItems()
        for i, item in ipairs(owned) do
            local n = counts[item.id] or 0
            local rowY = y + 56 + (i - 1) * 64
            if i == itemCursor then
                love.graphics.setColor(0.32, 0.24, 0.10, 1)
                love.graphics.rectangle("fill", x + 12, rowY - 6, w - 24, 60)
                love.graphics.setColor(0.95, 0.80, 0.30)
                love.graphics.print(">", x + 18, rowY + 16)
            end
            shop.drawIcon(item.id, x + 40, rowY + 6)
            love.graphics.setColor(0.95, 0.93, 0.88)
            love.graphics.print(item.name, x + 88, rowY + 6)
            love.graphics.setColor(0.90, 0.80, 0.45)
            love.graphics.print("x" .. n, x + 300, rowY + 6)
            love.graphics.setColor(0.75, 0.72, 0.62)
            love.graphics.print("战斗中回复 " .. item.healPercent .. "% HP", x + 88, rowY + 28)
        end
    end

    if message then
        love.graphics.setColor(0.18, 0.14, 0.08, 1)
        love.graphics.rectangle("fill", x + 12, y + h - 90, w - 24, 28)
        love.graphics.setColor(1, 0.95, 0.55)
        local mw = small and small:getWidth(message) or 200
        love.graphics.print(message, x + (w - mw) / 2, y + h - 84)
    end

    love.graphics.setColor(0.70, 0.68, 0.60)
    if mode == "gift" then
        love.graphics.print("W/S 选择伙伴    空格/回车确认", x + 20, y + h - 50)
        love.graphics.print("X 返回背包    I 关闭", x + 20, y + h - 30)
    else
        love.graphics.print("W/S 选择    G 或回车赠送", x + 20, y + h - 50)
        love.graphics.print("I 或 X 关闭    战斗中按 5 使用", x + 20, y + h - 30)
    end
end

return inventory
