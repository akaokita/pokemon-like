-- Short tavern chatter from following or working partners.
-- Lines come from each beast's personality (quiz.personalityOf).

local followers = require("followers")
local quiz = require("quiz")
local sprites = require("sprites")

local talk = {}

local RANGE = 80
local LEAVE_RANGE = 100
local fonts
local openFollower = nil
local openLine = nil
local lastLine = {}   -- [follower] = last spoken line

-- 15 personalities, each with several short in-world lines.
-- The little beasts are chatting in the cave tavern, not explaining the game.
local LINES = {
    ["勇猛"] = {
        "再来一局！我还没打够。",
        "谁敢坐对面，我都奉陪。",
        "这点风浪，算不了什么。",
        "赢了就该再冲一回。",
        "别劝我歇着，我正热着呢。",
        "今晚我想赢到洞口那盏灯暗下来。",
    },
    ["固执"] = {
        "这张桌子的位子，我先看好了。",
        "我说不换座位，就不换。",
        "你们爱怎么打怎么打，我有我的想法。",
        "同样的牌，我还是会这么出。",
        "劝我改主意？下次再说吧。",
        "这条路我走过，回头不适合我。",
    },
    ["急躁"] = {
        "发牌怎么这么慢……",
        "还要等多久？我手脚都发痒了。",
        "一局结束就赶紧下一局！",
        "汤还没好？那我先在这儿转两圈。",
        "别解释那么长，直接说结果。",
        "坐不住了，真想现在就掀开牌。",
    },
    ["高傲"] = {
        "这点筹码，也配让我认真打吗？",
        "先把位子擦干净再请我坐。",
        "刚才那手，换我会打得漂亮得多。",
        "真正会打牌的人，气场就不一样。",
        "我只是来看看，还没决定要不要出手。",
        "今晚要是赢了，也只是刚好而已。",
    },
    ["冷酷"] = {
        "赢了就走，不必寒暄。",
        "牌桌不是叙旧的地方。",
        "弱的会自己离开，不用我赶。",
        "我会记住谁在关键时刻弃过牌。",
        "说话无用，看筹码就够了。",
        "别靠太近，我在看下一手。",
    },
    ["谨慎"] = {
        "先看清每个人的筹码，再决定坐哪。",
        "这桌的路太挤了，我再观察一下。",
        "别急着下重注，先听听周围的动静。",
        "门口那边风有点大，还是这里稳妥。",
        "我习惯先想三步，再伸手。",
        "看起来热闹，未必适合现在坐下。",
    },
    ["憨厚"] = {
        "这汤闻起来好香，能分我一口吗？",
        "你能坐这儿，我就很高兴了。",
        "刚才是不是不小心碰到你了？对不起呀。",
        "赢了也想请大家喝一杯。",
        "我不太懂牌，但跟着你们很开心。",
        "石头椅子有点凉，不过我也坐得住。",
    },
    ["稳重"] = {
        "不急，慢慢打，牌总会来的。",
        "先喝一口，再想下一手。",
        "赢一两把不必高兴太早。",
        "坐稳了，才看得清桌上的人。",
        "今晚还长，没必要一上来就拼光。",
        "有人着急，我就更要沉住气。",
    },
    ["正直"] = {
        "加注就要加得明白，别偷偷摸摸。",
        "牌要打得干净，赢了才踏实。",
        "我不会靠吓唬人把筹码捧走。",
        "说好的规则，就该一直算数。",
        "谁要是使小动作，我会说出来。",
        "公平的一局，比大赢更让我舒服。",
    },
    ["坚忍"] = {
        "输几手没关系，我坐得住。",
        "再难的牌，我也想看到底。",
        "你们先打，我在这儿守着就好。",
        "风再大，这堵石墙也不会倒。",
        "一口气输光？我还没那么容易走。",
        "等到该出手的时候，我不会眨眼。",
    },
    ["活泼"] = {
        "外面的风真响，这里暖和多了。",
        "嘿，你也来啦，这边热闹得很！",
        "那盏灯一跳一跳的，真有意思。",
        "我想挨个把桌子都坐一遍。",
        "要不要一起去柜台闻闻汤？",
        "坐太久了，我想蹦两下再回来。",
    },
    ["机敏"] = {
        "那边那桌，好像已经有人想弃牌了。",
        "你看岩釜的手，汤快好了。",
        "门口有脚步声，也许是新客人。",
        "筹码这么摆，下一手恐怕会加注。",
        "我听见西边那桌压低了说话。",
        "先别急着坐下，风向好像变了。",
    },
    ["调皮"] = {
        "要不要猜猜我口袋里藏了什么？",
        "我刚才……可没有偷看你的牌哦。",
        "你要是走神，我就把椅子藏起来。",
        "这石头桌子，敲起来还挺响。",
        "嘘，我想到一个小玩笑，先不说。",
        "别板着脸嘛，来酒馆不是为了皱眉的。",
    },
    ["好胜"] = {
        "下一局我不会再让你的。",
        "刚才那把不算，再来一盘！",
        "谁赢了最后一轮，谁才算今晚的赢家。",
        "不要小看我，我是来赢的。",
        "你要是坐下，可别指望我会收手。",
        "输了就记着，下次我要连本带利拿回来。",
    },
    ["自由"] = {
        "打完这一轮，我想去洞口吹吹风。",
        "不想坐太死，走一走也挺好。",
        "牌想打就打，不想打就四处转转。",
        "这酒馆不错，但外面的路还长着呢。",
        "别拴着我，我闻见外头的潮气了。",
        "赢输都随它去，我更在乎能不能到处看看。",
    },
}

function talk.load(fontTable)
    fonts = fontTable
end

function talk.isOpen()
    return openFollower ~= nil
end

function talk.current()
    return openFollower
end

function talk.close()
    openFollower = nil
    openLine = nil
end

local function personalityOf(f)
    if not f or not f.id then
        return "稳重"
    end
    return quiz.personalityOf(f.id) or "稳重"
end

local function pickLine(f)
    local personality = personalityOf(f)
    local list = LINES[personality] or LINES["稳重"]
    local last = lastLine[f]
    if #list <= 1 then
        return list[1] or "……"
    end
    local choice = list[love.math.random(#list)]
    local tries = 0
    while choice == last and tries < 8 do
        choice = list[love.math.random(#list)]
        tries = tries + 1
    end
    lastLine[f] = choice
    return choice
end

local function distTo(player, f)
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local bx, by, bs = sprites.bodyDrawPos(f.id, f.x or 0, f.y or 0, 1)
    local cx = bx + bs / 2
    local cy = by + bs / 2
    local dx, dy = px - cx, py - cy
    return math.sqrt(dx * dx + dy * dy)
end

-- Closest following or working partner in range, or nil.
function talk.nearest(player)
    if not player then
        return nil
    end
    local best, bestD
    for i = 1, followers.count() do
        local f = followers.at(i)
        if f and f.x and f.y and f.x > -50 then
            local d = distTo(player, f)
            if d <= RANGE and (not bestD or d < bestD) then
                best, bestD = f, d
            end
        end
    end
    if best then
        return best, bestD
    end
    return nil
end

function talk.hint(player)
    local f = talk.nearest(player)
    if not f then
        return nil
    end
    return (f.name or "伙伴") .. "：按 E 交谈"
end

function talk.speak(f)
    if not f then
        return
    end
    openFollower = f
    openLine = pickLine(f)
    print("交谈：" .. (f.name or "?") .. "（" .. personalityOf(f) .. "）「" .. openLine .. "」")
end

function talk.update(player)
    if not openFollower then
        return
    end
    if not player then
        talk.close()
        return
    end
    local d = distTo(player, openFollower)
    if d > LEAVE_RANGE then
        talk.close()
    end
end

function talk.draw()
    if not openFollower or not openLine then
        return
    end
    local fs = fonts and fonts.small
    local fm = fonts and fonts.medium
    local name = openFollower.name or "伙伴"
    local title = name .. " 说"
    local font = fm or fs
    if fs then
        love.graphics.setFont(fs)
    end
    local lineW = 0
    if fs then
        lineW = math.max(fs:getWidth(title), fs:getWidth(openLine))
    else
        lineW = math.max(#title, #openLine) * 8
    end
    local barW = math.max(420, math.min(680, lineW + 40))
    local barH = 64
    local barX = (800 - barW) / 2
    local barY = 600 - 88
    love.graphics.setColor(0, 0, 0, 0.82)
    love.graphics.rectangle("fill", barX, barY, barW, barH, 6, 6)
    love.graphics.setColor(0.95, 0.90, 0.72)
    love.graphics.print(title, barX + 16, barY + 8)
    love.graphics.setColor(0.95, 0.93, 0.86)
    love.graphics.print(openLine, barX + 16, barY + 30)
end

return talk
