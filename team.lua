-- Battle party. A partner joins after being busted at poker
-- (their pokerPoints hit 0 at least once). Max 5. If the party
-- is already full, show a message and let the player swap at 石引.
-- Never kick someone out automatically.

local followers = require("followers")
local sprites = require("sprites")
local gift = require("gift")

local team = {}

team.MAX = 5
-- Testing aid only. Set to a smaller number to test the "party full"
-- message, then put it back to nil so the cap is team.MAX.
team.TEST_MAX = nil

local members = {}          -- follower table references, in party order
local open = false
local focus = "party"       -- "party" or "bench"
local partyCursor = 1
local benchCursor = 1
local message = nil
local messageTimer = 0
local MESSAGE_SECONDS = 2.2

-- Banner shown on the map after a bust-and-join (or party-full) event.
local noticeLines = nil
local noticeTimer = 0
local NOTICE_SECONDS = 5.0

local fonts

function team.max()
    return team.TEST_MAX or team.MAX
end

function team.load(fontTable)
    fonts = fontTable
end

function team.reset()
    members = {}
    open = false
    focus = "party"
    partyCursor = 1
    benchCursor = 1
    message = nil
    messageTimer = 0
    noticeLines = nil
    noticeTimer = 0
end

function team.count()
    return #members
end

function team.isFull()
    return #members >= team.max()
end

function team.member(i)
    return members[i]
end

function team.contains(follower)
    for _, m in ipairs(members) do
        if m == follower then
            return true
        end
    end
    return false
end

function team.isOpen()
    return open
end

local function flash(text)
    message = text
    messageTimer = MESSAGE_SECONDS
    print(text)
end

local function setNotice(lines)
    noticeLines = lines
    noticeTimer = NOTICE_SECONDS
    for _, line in ipairs(lines) do
        print(line)
    end
end

function team.hasNotice()
    return noticeLines ~= nil
end

function team.update(dt)
    if messageTimer > 0 then
        messageTimer = math.max(0, messageTimer - dt)
        if messageTimer <= 0 then
            message = nil
        end
    end
    if noticeTimer > 0 then
        noticeTimer = math.max(0, noticeTimer - dt)
        if noticeTimer <= 0 then
            noticeLines = nil
        end
    end
end

-- Partners who have been busted at least once, but are not in the party now.
local function benchList()
    local list = {}
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f and f.wasBusted and not team.contains(f) then
            list[#list + 1] = f
        end
    end
    return list
end

function team.tryJoin(follower)
    if not follower then
        return "none"
    end
    follower.wasBusted = true
    if team.contains(follower) then
        return "already"
    end
    if team.isFull() then
        setNotice({
            follower.name .. " 积分被赢光，但队伍已满。",
            "靠近石引可以更换队员。（最多 " .. team.max() .. " 人）",
        })
        return "full"
    end
    table.insert(members, follower)
    setNotice({
        follower.name .. " 积分被赢光，加入了战斗队伍！",
    })
    return "ok"
end

-- Call after a poker hand has written the latest stacks onto followers.
-- A partner is offered a join the first time their chips hit 0.
function team.checkPokerBusts()
    local notes = {}
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f and f.pokerPoints == 0 and not f.wasBusted then
            local result = team.tryJoin(f)
            if result == "ok" then
                notes[#notes + 1] = f.name .. " 积分被赢光，加入了战斗队伍！"
            elseif result == "full" then
                notes[#notes + 1] = f.name .. " 积分被赢光，但队伍已满。"
                notes[#notes + 1] = "靠近石引可以更换队员。"
            end
        end
    end
    return notes
end

function team.open()
    open = true
    focus = "party"
    partyCursor = 1
    benchCursor = 1
    message = nil
    messageTimer = 0
    print("打开队伍更换菜单")
end

function team.close()
    if open then
        print("关闭队伍更换菜单")
    end
    open = false
    message = nil
end

local function clampCursors()
    local bench = benchList()
    if partyCursor < 1 then
        partyCursor = 1
    end
    if partyCursor > #members and #members > 0 then
        partyCursor = #members
    end
    if benchCursor < 1 then
        benchCursor = 1
    end
    if benchCursor > #bench and #bench > 0 then
        benchCursor = #bench
    end
end

local function confirmSwap()
    local bench = benchList()
    if #bench == 0 then
        flash("暂无可用伙伴。需要先在牌局中被赢光。")
        return
    end
    if #members == 0 then
        -- Nothing to swap out; just add the highlighted bench partner.
        focus = "bench"
    end

    if not team.isFull() then
        local f = bench[benchCursor]
        if not f then
            flash("请在右侧选择一名可用伙伴。")
            return
        end
        table.insert(members, f)
        flash(f.name .. " 加入了队伍。")
        clampCursors()
        return
    end

    -- Party is full: swap the highlighted member with the highlighted bench partner.
    local out = members[partyCursor]
    local incoming = bench[benchCursor]
    if not out then
        flash("队伍已满，请先在左侧选一名要换下的伙伴。")
        return
    end
    if not incoming then
        flash("请在右侧选择要换上的伙伴。")
        return
    end
    members[partyCursor] = incoming
    flash("换下 " .. out.name .. "，换上 " .. incoming.name .. "。")
    clampCursors()
end

function team.keypressed(scancode)
    if scancode == "e" or scancode == "x" then
        team.close()
        return
    end
    if scancode == "a" or scancode == "left" or scancode == "tab" then
        if focus == "bench" then
            focus = "party"
        else
            focus = "bench"
        end
        return
    end
    if scancode == "d" or scancode == "right" then
        if focus == "party" then
            focus = "bench"
        else
            focus = "party"
        end
        return
    end
    if scancode == "w" or scancode == "up" then
        if focus == "party" then
            partyCursor = math.max(1, partyCursor - 1)
        else
            benchCursor = math.max(1, benchCursor - 1)
        end
        return
    end
    if scancode == "s" or scancode == "down" then
        if focus == "party" then
            partyCursor = math.min(math.max(1, #members), partyCursor + 1)
        else
            local n = #benchList()
            benchCursor = math.min(math.max(1, n), benchCursor + 1)
        end
        return
    end
    if scancode == "space" or scancode == "return" or scancode == "kpenter" or scancode == "z" then
        confirmSwap()
    end
end

local function statLine(f)
    return "攻" .. f.atk .. " 防" .. f.def .. " 速" .. f.spd .. "  HP " .. f.hp
end

local function drawColumn(title, list, cursor, isFocus, x, y, w, h)
    love.graphics.setColor(0.16, 0.13, 0.09, 1)
    love.graphics.rectangle("fill", x, y, w, h)
    if isFocus then
        love.graphics.setColor(0.95, 0.80, 0.30)
    else
        love.graphics.setColor(0.45, 0.38, 0.26)
    end
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x, y, w, h)

    local small = fonts and fonts.small
    if small then
        love.graphics.setFont(small)
    end
    love.graphics.setColor(0.95, 0.90, 0.72)
    love.graphics.print(title, x + 10, y + 8)

    if #list == 0 then
        love.graphics.setColor(0.70, 0.68, 0.60)
        love.graphics.print("（空）", x + 10, y + 40)
        return
    end

    for i, f in ipairs(list) do
        local rowY = y + 32 + (i - 1) * 52
        if isFocus and i == cursor then
            love.graphics.setColor(0.32, 0.24, 0.10, 1)
            love.graphics.rectangle("fill", x + 6, rowY, w - 12, 48)
            love.graphics.setColor(0.95, 0.80, 0.30)
            love.graphics.print(">", x + 10, rowY + 14)
        end
        if f.color then
            sprites.drawBeastBody(x + 28, rowY + 8, 1, f.color, f.id)
        end
        love.graphics.setColor(0.95, 0.93, 0.88)
        local name = f.name
        if f.atWork then
            name = name .. "  工作中"
        end
        love.graphics.print(name, x + 70, rowY + 4)
        if (f.friendship or 0) > 0 then
            gift.drawTag(f, x + 200, rowY + 4)
        end
        love.graphics.setColor(0.80, 0.78, 0.70)
        love.graphics.print(statLine(f), x + 70, rowY + 24)
    end
end

function team.draw()
    if not open then
        return
    end
    local small = fonts and fonts.small
    local medium = fonts and fonts.medium

    -- Solid panel on the right so it does not cover the HUD.
    local w, h = 520, 420
    local x = 800 - w - 16
    local y = 70

    love.graphics.setColor(0.10, 0.09, 0.08, 1)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(0.45, 0.36, 0.22)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x + 2, y + 2, w - 4, h - 4)

    if medium then
        love.graphics.setFont(medium)
    end
    love.graphics.setColor(0.95, 0.90, 0.72)
    local title = "石引的队伍更替"
    local tw = medium and medium:getWidth(title) or 160
    love.graphics.print(title, x + (w - tw) / 2, y + 12)

    if small then
        love.graphics.setFont(small)
    end
    love.graphics.setColor(0.90, 0.85, 0.55)
    love.graphics.print("队伍 " .. #members .. "/" .. team.max() .. "    只有被赢光过的伙伴可以加入。", x + 16, y + 44)

    local bench = benchList()
    local colW = 236
    local colH = 280
    local colY = y + 70
    drawColumn("已在队伍", members, partyCursor, focus == "party", x + 16, colY, colW, colH)
    drawColumn("可用伙伴", bench, benchCursor, focus == "bench", x + 16 + colW + 16, colY, colW, colH)

    if message then
        love.graphics.setColor(0.18, 0.14, 0.08, 1)
        love.graphics.rectangle("fill", x + 16, y + h - 86, w - 32, 28)
        love.graphics.setColor(1, 0.95, 0.55)
        local mw = small and small:getWidth(message) or 200
        love.graphics.print(message, x + (w - mw) / 2, y + h - 80)
    end

    love.graphics.setColor(0.70, 0.68, 0.60)
    love.graphics.print("A/D 或左右键切换左右栏    W/S 选择", x + 16, y + h - 50)
    if team.isFull() then
        love.graphics.print("空格/回车换人    E 或 X 关闭", x + 16, y + h - 30)
    else
        love.graphics.print("空格/回车加入    E 或 X 关闭", x + 16, y + h - 30)
    end
end

function team.drawNotice()
    if not noticeLines then
        return
    end
    local medium = fonts and fonts.medium
    local small = fonts and fonts.small
    local font = medium or small
    if font then
        love.graphics.setFont(font)
    end
    -- Top-right, clear of the left HUD, so the message is easy to read.
    local barW, lineH = 480, 28
    local barH = 20 + #noticeLines * lineH
    local barX = 800 - barW - 16
    local barY = 16
    love.graphics.setColor(0.08, 0.07, 0.05, 1)
    love.graphics.rectangle("fill", barX, barY, barW, barH, 8, 8)
    love.graphics.setColor(0.95, 0.80, 0.30)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", barX, barY, barW, barH, 8, 8)
    love.graphics.setColor(1, 0.95, 0.45)
    for i, line in ipairs(noticeLines) do
        local tw = font and font:getWidth(line) or 200
        love.graphics.print(line, barX + (barW - tw) / 2, barY + 8 + (i - 1) * lineH)
    end
end

return team
