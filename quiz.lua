-- After a win, the player answers two personality questions.
-- Each correct answer adds 50% follow chance (0 / 50 / 100%).
-- This module also shows a "followers are full" message when needed.

local followers = require("followers")
local sprites = require("sprites")

local quiz = {}

-- Testing aid only. When the follow chance is 50%, true forces a follow
-- and false forces no follow. Keep this nil for normal play.
-- 0% and 100% outcomes ignore this flag.
quiz.TEST_FORCE_FOLLOW = nil

local FEEDBACK_SECONDS = 0.85

local fonts
local state = "idle"   -- idle, ask, feedback, result, full
local beast           -- { id, name, color }
local personality
local questions       -- two question tables
local questionIndex
local selected        -- 1 or 2, for left/right highlight
local correctCount
local lastWasCorrect
local feedbackTimer
local followed
local followChance
local playerRef

-- Two unique questions per beast. correct is 1 or 2 (which button is right).
-- Q1 puts the right answer on the first button; Q2 puts it on the second,
-- so the player cannot always press 1.
local DATA = {
    huoya = {
        personality = "勇猛",
        questions = {
            { text = "火牙遇到强敌时会？", choices = { "冲上去", "先逃走" }, correct = 1 },
            { text = "同伴被欺负了，火牙会？", choices = { "先躲到一边", "立刻冲去帮忙" }, correct = 2 },
        },
    },
    chijiao = {
        personality = "固执",
        questions = {
            { text = "别人说赤角走错路了，它会？", choices = { "仍然按自己的想法走", "马上改主意" }, correct = 1 },
            { text = "计划已经定好，中途出现新办法，赤角会？", choices = { "立刻换新办法", "坚持原来的计划" }, correct = 2 },
        },
    },
    liezhua = {
        personality = "急躁",
        questions = {
            { text = "还没听完说明，裂爪会？", choices = { "等不及先动手", "耐心听完再行动" }, correct = 1 },
            { text = "排队要等很久，裂爪会？", choices = { "安安静静一直等着", "坐不住、想来回走动" }, correct = 2 },
        },
    },
    yanzong = {
        personality = "高傲",
        questions = {
            { text = "有人夸奖别的野兽，焰鬃会觉得？", choices = { "自己才更出色", "对方确实更好" }, correct = 1 },
            { text = "焰鬃愿意跟在谁后面？", choices = { "谁带路都无所谓", "只愿当最显眼的那个" }, correct = 2 },
        },
    },
    renbei = {
        personality = "冷酷",
        questions = {
            { text = "战斗结束后，刃背会？", choices = { "冷静地转身离开", "上前安慰对手" }, correct = 1 },
            { text = "见到弱小的对手，刃背会？", choices = { "故意放水", "毫不留情地出手" }, correct = 2 },
        },
    },
    yanjia = {
        personality = "谨慎",
        questions = {
            { text = "前面的路看不清楚，岩甲会？", choices = { "先观察再走", "立刻冲进去" }, correct = 1 },
            { text = "听到草里有动静，岩甲会？", choices = { "马上跳进去看", "停下来仔细听听" }, correct = 2 },
        },
    },
    tiedun = {
        personality = "憨厚",
        questions = {
            { text = "有人捉弄铁墩，它通常会？", choices = { "不太在意，仍笑呵呵", "立刻生气反击" }, correct = 1 },
            { text = "同伴分食物时少给了铁墩一点，它会？", choices = { "马上争回来", "没关系，先让给别人" }, correct = 2 },
        },
    },
    dungui = {
        personality = "稳重",
        questions = {
            { text = "大家吵起来了，盾龟会？", choices = { "慢慢把话说清楚", "跟着一起喊" }, correct = 1 },
            { text = "遇到突发情况，盾龟会？", choices = { "慌慌张张乱跑", "先稳住再想办法" }, correct = 2 },
        },
    },
    shiwei = {
        personality = "正直",
        questions = {
            { text = "有人想让石卫撒谎，它会？", choices = { "拒绝，说真话", "为了方便先顺着说" }, correct = 1 },
            { text = "捡到别人掉的肉，石卫会？", choices = { "自己先吃掉", "设法还给主人" }, correct = 2 },
        },
    },
    yanzhu = {
        personality = "坚忍",
        questions = {
            { text = "走了很远又累又渴，岩柱会？", choices = { "咬牙继续走", "立刻坐下来不走了" }, correct = 1 },
            { text = "连续失败好几次，岩柱会？", choices = { "从此放弃", "还是再试一次" }, correct = 2 },
        },
    },
    fengyi = {
        personality = "活泼",
        questions = {
            { text = "空闲的时候，风翼最想？", choices = { "到处飞着玩", "安安静静待着" }, correct = 1 },
            { text = "见到新朋友，风翼会？", choices = { "先远远看着不说话", "马上跑去打招呼" }, correct = 2 },
        },
    },
    jiyu = {
        personality = "机敏",
        questions = {
            { text = "风吹草动，疾羽会？", choices = { "马上发现不对劲", "要很久才察觉" }, correct = 1 },
            { text = "有东西从旁边飞过来，疾羽会？", choices = { "常常被碰到", "一下子躲开" }, correct = 2 },
        },
    },
    shanwei = {
        personality = "调皮",
        questions = {
            { text = "大家正在认真做事，闪尾会？", choices = { "忍不住去逗一逗", "安安静静不打扰" }, correct = 1 },
            { text = "闪尾藏东西时喜欢？", choices = { "放在最显眼的地方", "故意藏在出人意料的地方" }, correct = 2 },
        },
    },
    jiti = {
        personality = "好胜",
        questions = {
            { text = "有人提议比谁跑得快，疾蹄会？", choices = { "马上答应要比赢", "说自己不行" }, correct = 1 },
            { text = "只差一点点就输了，疾蹄会？", choices = { "输了就算了", "下次一定要赢回来" }, correct = 2 },
        },
    },
    yanlue = {
        personality = "自由",
        questions = {
            { text = "有人要给燕掠定很多规矩，它会？", choices = { "更想自己决定去哪", "愿意被管着" }, correct = 1 },
            { text = "一条路又直又近，另一条可以随便逛，燕掠更想？", choices = { "只走最近的路", "走可以随便逛的路" }, correct = 2 },
        },
    },
}

-- Clickable answer buttons (game pixels, 800x600).
local BUTTONS = {
    { i = 1, x = 80, y = 360, w = 640, h = 70 },
    { i = 2, x = 80, y = 450, w = 640, h = 70 },
}

local function currentQuestion()
    return questions[questionIndex]
end

local function rollFollow()
    followChance = correctCount * 0.5
    if followChance <= 0 then
        followed = false
    elseif followChance >= 1 then
        followed = true
    elseif quiz.TEST_FORCE_FOLLOW == true then
        followed = true
    elseif quiz.TEST_FORCE_FOLLOW == false then
        followed = false
    else
        followed = love.math.random() < followChance
    end
    if followed then
        followers.add(beast)
        print(beast.name .. " 愿意跟随！")
    else
        print(beast.name .. " 没有跟随。")
    end
end

local function showResult()
    rollFollow()
    state = "result"
end

local function goToNextQuestion()
    questionIndex = questionIndex + 1
    if questionIndex > #questions then
        showResult()
        return
    end
    selected = 1
    state = "ask"
end

local function answer(choice)
    if state ~= "ask" then
        return
    end
    local q = currentQuestion()
    lastWasCorrect = (choice == q.correct)
    if lastWasCorrect then
        correctCount = correctCount + 1
    end
    state = "feedback"
    feedbackTimer = FEEDBACK_SECONDS
    print(lastWasCorrect and "答对了" or "答错了")
end

function quiz.load(fontTable)
    fonts = fontTable
end

function quiz.isActive()
    return state ~= "idle"
end

local function pointsText()
    local n = 0
    if playerRef and playerRef.points then
        n = playerRef.points
    end
    return "积分 " .. n
end

-- Start the after-win flow. If the party is already full, skip the questions
-- and show a clear "followers are full" message instead.
function quiz.start(info, player)
    playerRef = player
    beast = {
        id = info.id,
        name = info.name,
        color = { info.color[1], info.color[2], info.color[3] },
    }
    correctCount = 0
    followed = false
    followChance = 0
    selected = 1
    feedbackTimer = 0
    lastWasCorrect = false

    if followers.isFull() then
        state = "full"
        personality = (DATA[beast.id] and DATA[beast.id].personality) or ""
        questions = nil
        print("跟随已满（最多 " .. followers.MAX .. " 只），不能再加入。")
        return
    end

    local data = DATA[beast.id]
    -- Cave beasts have no follow-quiz entries; keep the win rewards, skip questions.
    if not data then
        state = "idle"
        beast = nil
        print("洞穴怪没有跟随提问，直接返回地图。")
        return
    end
    personality = data.personality
    questions = data.questions
    questionIndex = 1
    state = "ask"
    print("开始提问：" .. beast.name .. "（" .. personality .. "）")
end

function quiz.update(dt)
    if state == "feedback" then
        feedbackTimer = feedbackTimer - dt
        if feedbackTimer <= 0 then
            goToNextQuestion()
        end
    end
end

function quiz.keypressed(key, scancode, isrepeat)
    scancode = scancode or key

    if state == "ask" then
        if scancode == "1" then
            selected = 1
            answer(1)
        elseif scancode == "2" then
            selected = 2
            answer(2)
        elseif scancode == "left" or scancode == "up" then
            selected = 1
        elseif scancode == "right" or scancode == "down" then
            selected = 2
        elseif scancode == "return" or scancode == "kpenter" or scancode == "space" or scancode == "z" then
            answer(selected)
        end
        return
    end

    if state == "feedback" then
        if scancode == "return" or scancode == "kpenter" or scancode == "space" or scancode == "z" then
            goToNextQuestion()
        end
        return
    end

    if state == "result" or state == "full" then
        if scancode == "return" or scancode == "kpenter" or scancode == "space" or scancode == "z" then
            state = "idle"
        end
    end
end

function quiz.mousepressed(x, y, button)
    if button ~= 1 then
        return
    end
    if state == "ask" then
        for _, b in ipairs(BUTTONS) do
            if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
                selected = b.i
                answer(b.i)
                return
            end
        end
    elseif state == "feedback" then
        goToNextQuestion()
    elseif state == "result" or state == "full" then
        state = "idle"
    end
end

local function drawButton(b, text, isSelected)
    if isSelected then
        love.graphics.setColor(0.28, 0.45, 0.28)
    else
        love.graphics.setColor(0.16, 0.22, 0.18)
    end
    love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8, 8)
    if isSelected then
        love.graphics.setColor(0.95, 0.88, 0.35)
        love.graphics.setLineWidth(3)
    else
        love.graphics.setColor(0.45, 0.60, 0.48)
        love.graphics.setLineWidth(2)
    end
    love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 8, 8)
    love.graphics.setFont(fonts.medium)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(b.i .. "  " .. text, b.x + 24, b.y + 22)
end

function quiz.draw()
    love.graphics.setColor(0.12, 0.28, 0.18)
    love.graphics.rectangle("fill", 0, 0, 800, 600)
    love.graphics.setColor(0.18, 0.38, 0.22)
    love.graphics.rectangle("fill", 0, 330, 800, 270)

    if beast then
        sprites.drawBeastBody(580, 80, 3, beast.color, beast.id)
        love.graphics.setFont(fonts.large)
        love.graphics.setColor(beast.color)
        love.graphics.print(beast.name, 60, 40)
        if personality and personality ~= "" then
            love.graphics.setFont(fonts.medium)
            love.graphics.setColor(0.90, 0.95, 0.80)
            love.graphics.print("性格：" .. personality, 60, 88)
        end
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.90, 0.95, 0.80)
        love.graphics.print(pointsText(), 60, 118)
    end

    if state == "ask" or state == "feedback" then
        local q = currentQuestion()
        love.graphics.setFont(fonts.medium)
        love.graphics.setColor(1, 1, 1)
        love.graphics.print("问题 " .. questionIndex .. " / 2", 60, 140)
        love.graphics.setFont(fonts.medium)
        love.graphics.printf(q.text, 60, 180, 500, "left")

        if state == "ask" then
            drawButton(BUTTONS[1], q.choices[1], selected == 1)
            drawButton(BUTTONS[2], q.choices[2], selected == 2)
            love.graphics.setFont(fonts.small)
            love.graphics.setColor(0.80, 0.88, 0.80)
            love.graphics.print("按 1 / 2，或用方向键选择后按 Enter", 80, 540)
        else
            love.graphics.setFont(fonts.large)
            if lastWasCorrect then
                love.graphics.setColor(1, 0.95, 0.35)
                love.graphics.print("答对了！", 80, 400)
            else
                love.graphics.setColor(1, 0.55, 0.40)
                love.graphics.print("答错了。", 80, 400)
            end
            love.graphics.setFont(fonts.small)
            love.graphics.setColor(0.80, 0.88, 0.80)
            love.graphics.print("按 Enter 继续", 80, 460)
        end
    elseif state == "result" then
        love.graphics.setFont(fonts.large)
        if followed then
            love.graphics.setColor(1, 0.95, 0.35)
            love.graphics.print(beast.name .. " 愿意跟随！", 60, 180)
        else
            love.graphics.setColor(1, 0.85, 0.70)
            love.graphics.print(beast.name .. " 没有跟随。", 60, 180)
        end
        love.graphics.setFont(fonts.medium)
        love.graphics.setColor(0.90, 0.95, 0.80)
        local percent = math.floor(followChance * 100 + 0.5)
        love.graphics.print("答对 " .. correctCount .. " / 2 题，跟随概率 " .. percent .. "%", 60, 240)
        love.graphics.print("跟随 " .. followers.count() .. "/" .. followers.MAX .. "    " .. pointsText(), 60, 280)
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.80, 0.88, 0.80)
        love.graphics.print("按 Enter 返回地图", 60, 360)
    elseif state == "full" then
        love.graphics.setFont(fonts.large)
        love.graphics.setColor(1, 0.95, 0.35)
        love.graphics.print("跟随的野兽已经满了", 60, 180)
        love.graphics.setFont(fonts.medium)
        love.graphics.setColor(0.90, 0.95, 0.80)
        love.graphics.print("最多只能有 " .. followers.MAX .. " 只跟随的野兽。", 60, 240)
        love.graphics.print("这次没有新的同伴加入。", 60, 280)
        love.graphics.print("跟随 " .. followers.count() .. "/" .. followers.MAX .. "    " .. pointsText(), 60, 320)
        love.graphics.setFont(fonts.small)
        love.graphics.setColor(0.80, 0.88, 0.80)
        love.graphics.print("按 Enter 返回地图", 60, 400)
    end
end

-- Read-only: the fixed personality of a beast id. Used by poker styles.
-- Does not copy the table; unknown ids return nil.
function quiz.personalityOf(id)
    local data = id and DATA[id]
    if data then
        return data.personality
    end
    return nil
end

return quiz
