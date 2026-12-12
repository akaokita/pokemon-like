-- Food shop at 岩釜. Walking up and pressing E (or Space) opens this menu.
-- Buying spends points and adds items to the bag. Food is used in battle or gifted from the bag.

local shop = {}

-- Easy-to-edit catalog. healPercent is the battle heal, as a percent of the fighter's max HP.
shop.items = {
    { id = "worm_drink",     name = "蚯蚓饮料", price = 5,  healPercent = 25 },
    { id = "seaweed_pizza",  name = "海藻披萨", price = 10, healPercent = 50 },
    { id = "jelly_dessert",  name = "凝胶甜点", price = 15, healPercent = 75 },
}

local open = false
local selected = 1
local message = nil
local messageTimer = 0
local MESSAGE_SECONDS = 1.6

local fonts

function shop.load(fontTable)
    fonts = fontTable
end

function shop.isOpen()
    return open
end

function shop.open()
    open = true
    selected = 1
    message = nil
    messageTimer = 0
    print("打开兑换菜单")
end

function shop.close()
    if open then
        print("关闭兑换菜单")
    end
    open = false
    message = nil
end

function shop.update(dt)
    if messageTimer > 0 then
        messageTimer = math.max(0, messageTimer - dt)
        if messageTimer <= 0 then
            message = nil
        end
    end
end

local function flash(text)
    message = text
    messageTimer = MESSAGE_SECONDS
    print(text)
end

function shop.buy(index, player, inventory)
    local item = shop.items[index]
    if not item then
        return
    end
    if (player.points or 0) < item.price then
        flash("积分不足（需要 " .. item.price .. "，现有 " .. (player.points or 0) .. "）")
        return false
    end
    player.points = player.points - item.price
    inventory.add(item.id, 1)
    flash("购买成功：" .. item.name .. "  （积分 " .. player.points .. "）")
    return true
end

function shop.keypressed(scancode, player, inventory)
    if scancode == "e" or scancode == "x" then
        shop.close()
        return
    end
    if scancode == "w" or scancode == "up" then
        selected = selected - 1
        if selected < 1 then
            selected = #shop.items
        end
        return
    end
    if scancode == "s" or scancode == "down" then
        selected = selected + 1
        if selected > #shop.items then
            selected = 1
        end
        return
    end
    if scancode == "1" or scancode == "2" or scancode == "3" then
        shop.buy(tonumber(scancode), player, inventory)
        return
    end
    if scancode == "space" or scancode == "return" or scancode == "kpenter" or scancode == "z" then
        shop.buy(selected, player, inventory)
    end
end

local function box(x, y, w, h)
    love.graphics.rectangle("fill", x, y, w, h)
end

-- Small shape-only food icons, reused by the bag screen.
function shop.drawIcon(id, x, y)
    if id == "worm_drink" then
        -- A cup of brown-pink drink with a wiggly worm on top.
        love.graphics.setColor(0.75, 0.75, 0.80)
        box(x + 8, y + 6, 16, 22)
        love.graphics.setColor(0.55, 0.28, 0.22)
        box(x + 10, y + 10, 12, 16)
        love.graphics.setColor(0.85, 0.45, 0.35)
        box(x + 10, y + 10, 12, 5)
        love.graphics.setColor(0.90, 0.55, 0.40)
        box(x + 12, y + 2, 10, 4)
        box(x + 20, y + 3, 6, 3)
    elseif id == "seaweed_pizza" then
        -- A triangle slice with green seaweed spots.
        love.graphics.setColor(0.85, 0.70, 0.35)
        box(x + 6, y + 8, 22, 18)
        love.graphics.setColor(0.80, 0.22, 0.16)
        box(x + 8, y + 10, 18, 14)
        love.graphics.setColor(0.25, 0.62, 0.28)
        box(x + 11, y + 13, 5, 4)
        box(x + 18, y + 16, 5, 4)
        box(x + 14, y + 20, 4, 3)
    else
        -- A wobbling jelly dome in a little bowl.
        love.graphics.setColor(0.70, 0.70, 0.74)
        box(x + 6, y + 20, 22, 8)
        love.graphics.setColor(0.45, 0.30, 0.70)
        box(x + 8, y + 8, 18, 16)
        love.graphics.setColor(0.65, 0.48, 0.85)
        box(x + 11, y + 4, 12, 8)
        love.graphics.setColor(0.90, 0.80, 1.00)
        box(x + 14, y + 6, 5, 4)
    end
end

function shop.draw(player, inventory)
    if not open then
        return
    end
    local small = fonts and fonts.small
    local medium = fonts and fonts.medium
    if small then
        love.graphics.setFont(small)
    end

    -- Solid panel on the right so it does not cover the HUD.
    local w, h = 420, 360
    local x = 800 - w - 20
    local y = (600 - h) / 2 - 10
    love.graphics.setColor(0.10, 0.09, 0.08, 1)
    box(x, y, w, h)
    love.graphics.setColor(0.45, 0.36, 0.22)
    love.graphics.rectangle("line", x + 2, y + 2, w - 4, h - 4)

    if medium then
        love.graphics.setFont(medium)
    end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = "岩釜的食物兑换"
    local tw = medium and medium:getWidth(title) or 160
    love.graphics.print(title, x + (w - tw) / 2, y + 12)

    if small then
        love.graphics.setFont(small)
    end
    love.graphics.setColor(0.90, 0.85, 0.55)
    love.graphics.print("当前积分  " .. (player.points or 0), x + 24, y + 46)

    for i, item in ipairs(shop.items) do
        local rowY = y + 78 + (i - 1) * 64
        if i == selected then
            love.graphics.setColor(0.32, 0.24, 0.10, 0.95)
            box(x + 16, rowY - 6, w - 32, 56)
            love.graphics.setColor(0.95, 0.80, 0.30)
            love.graphics.print(">", x + 22, rowY + 14)
        end
        shop.drawIcon(item.id, x + 42, rowY + 6)
        love.graphics.setColor(0.95, 0.93, 0.88)
        love.graphics.print(item.name, x + 84, rowY + 4)
        love.graphics.setColor(0.90, 0.80, 0.45)
        love.graphics.print(item.price .. " 积分", x + 84, rowY + 24)
        local owned = inventory.count(item.id)
        love.graphics.setColor(0.70, 0.70, 0.68)
        love.graphics.print("已有 " .. owned, x + 300, rowY + 14)
    end

    if message then
        love.graphics.setColor(0.18, 0.14, 0.08, 1)
        box(x + 16, y + h - 96, w - 32, 28)
        love.graphics.setColor(1, 0.95, 0.55)
        local mw = small and small:getWidth(message) or 200
        love.graphics.print(message, x + (w - mw) / 2, y + h - 90)
    end

    love.graphics.setColor(0.70, 0.68, 0.60)
    love.graphics.print("W/S 或方向键选择    空格/回车/1-3 购买", x + 24, y + h - 52)
    love.graphics.print("E 或 X 关闭", x + 24, y + h - 32)
end

return shop
