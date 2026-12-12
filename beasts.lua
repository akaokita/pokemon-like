-- Fifteen wild beasts: 5 attack, 5 defense, 5 speed.
-- Stats are plain numbers: hp (health), atk (attack), def (defense), spd (speed).
-- Each encounter copies these values, so the templates here never change in battle.

local beasts = {}

-- Testing aid only. Set to a beast id (for example "huoya") to force that
-- beast, then put it back to nil for normal play.
beasts.TEST_FORCE_ID = nil

beasts.list = {
    -- Attack types: high atk, lower def, mid HP. Special: 自我强化 (atk+def).
    {
        id = "huoya",
        name = "火牙",
        role = "attack",
        hp = 40, atk = 18, def = 6, spd = 10,
        color = {0.90, 0.18, 0.12},
    },
    {
        id = "chijiao",
        name = "赤角",
        role = "attack",
        hp = 46, atk = 16, def = 9, spd = 8,
        color = {0.80, 0.12, 0.08},
    },
    {
        id = "liezhua",
        name = "裂爪",
        role = "attack",
        hp = 32, atk = 22, def = 4, spd = 11,
        color = {0.95, 0.30, 0.10},
    },
    {
        id = "yanzong",
        name = "焰鬃",
        role = "attack",
        hp = 38, atk = 17, def = 5, spd = 15,
        color = {0.85, 0.22, 0.20},
    },
    {
        id = "renbei",
        name = "刃背",
        role = "attack",
        hp = 44, atk = 19, def = 7, spd = 9,
        color = {0.75, 0.15, 0.18},
    },

    -- Defense types: high def and/or HP, lower atk and spd. Special: 自我强化 (def + cut player atk).
    {
        id = "yanjia",
        name = "岩甲",
        role = "defense",
        hp = 55, atk = 8, def = 18, spd = 6,
        color = {0.45, 0.48, 0.58},
    },
    {
        id = "tiedun",
        name = "铁墩",
        role = "defense",
        hp = 70, atk = 7, def = 14, spd = 5,
        color = {0.40, 0.40, 0.42},
    },
    {
        id = "dungui",
        name = "盾龟",
        role = "defense",
        hp = 48, atk = 6, def = 24, spd = 5,
        color = {0.50, 0.52, 0.48},
    },
    {
        id = "shiwei",
        name = "石卫",
        role = "defense",
        hp = 52, atk = 12, def = 16, spd = 7,
        color = {0.55, 0.50, 0.45},
    },
    {
        id = "yanzhu",
        name = "岩柱",
        role = "defense",
        hp = 64, atk = 6, def = 20, spd = 4,
        color = {0.38, 0.42, 0.50},
    },

    -- Speed types: high spd, lower HP, mid atk. Special: 节奏扰乱.
    {
        id = "fengyi",
        name = "风翼",
        role = "speed",
        hp = 35, atk = 12, def = 8, spd = 20,
        color = {0.20, 0.75, 0.90},
    },
    {
        id = "jiyu",
        name = "疾羽",
        role = "speed",
        hp = 28, atk = 11, def = 6, spd = 24,
        color = {0.15, 0.65, 0.95},
    },
    {
        id = "shanwei",
        name = "闪尾",
        role = "speed",
        hp = 33, atk = 13, def = 9, spd = 19,
        color = {0.30, 0.85, 0.85},
    },
    {
        id = "jiti",
        name = "疾蹄",
        role = "speed",
        hp = 36, atk = 15, def = 7, spd = 16,
        color = {0.25, 0.70, 0.80},
    },
    {
        id = "yanlue",
        name = "燕掠",
        role = "speed",
        hp = 30, atk = 14, def = 6, spd = 22,
        color = {0.40, 0.80, 0.95},
    },
}

-- Second-area beasts (15). Stronger than the wilderness fifteen.
-- Not added to beasts.list, so grass encounters never pick them.

beasts.caveList = {
    -- Cave six: earthy / kerak accents. Roles for unlock coloring elsewhere;
    -- red=attack, black=defense, blue=speed still refer to wilderness partners.
    {
        id = "taishu", name = "苔鼠", role = "defense", area = "night_cave",
        hp = 58, atk = 16, def = 15, spd = 12,
        color = {90/255, 97/255, 86/255},
    },
    {
        id = "ningjiaochong", name = "凝胶虫", role = "attack", area = "night_cave",
        hp = 62, atk = 24, def = 11, spd = 14,
        color = {143/255, 191/255, 106/255},
    },
    {
        id = "yankexie", name = "岩壳蟹", role = "defense", area = "night_cave",
        hp = 78, atk = 15, def = 28, spd = 8,
        color = {106/255, 110/255, 104/255},
    },
    {
        id = "dongjiaoshou", name = "洞角兽", role = "attack", area = "night_cave",
        hp = 82, atk = 26, def = 18, spd = 10,
        color = {107/255, 74/255, 50/255},
    },
    {
        id = "kuangtongfu", name = "矿瞳蝠", role = "speed", area = "night_cave",
        hp = 56, atk = 24, def = 12, spd = 26,
        color = {90/255, 62/255, 46/255},
    },
    {
        id = "yingheshouwei", name = "荧核守卫", role = "defense", area = "night_cave",
        hp = 98, atk = 20, def = 30, spd = 9,
        color = {90/255, 88/255, 84/255},
    },

    -- Northern speed nine: blue family, stronger and faster than wild speed five.
    -- 草尖鼬 was removed from the cave pool (style mismatch); sprite is kept.
    {
        id = "yanwentiaoshu", name = "盐纹跳鼠", role = "speed", area = "night_cave",
        hp = 48, atk = 18, def = 10, spd = 28,
        color = {142/255, 200/255, 232/255},
    },
    {
        id = "chaobenling", name = "潮奔羚", role = "speed", area = "night_cave",
        hp = 58, atk = 21, def = 12, spd = 30,
        color = {47/255, 111/255, 224/255},
    },
    {
        id = "zimaiqing", name = "紫脉蜻", role = "speed", area = "night_cave",
        hp = 42, atk = 23, def = 8, spd = 34,
        color = {12/255, 28/255, 41/255},
    },
    {
        id = "jianlangou", name = "剪浪鸥", role = "speed", area = "night_cave",
        hp = 52, atk = 20, def = 11, spd = 32,
        color = {28/255, 126/255, 214/255},
    },
    {
        id = "shengfengsun", name = "升风隼", role = "speed", area = "night_cave",
        hp = 60, atk = 25, def = 12, spd = 33,
        color = {36/255, 80/255, 200/255},
    },
    {
        id = "yuanjiaoling", name = "渊角羚", role = "speed", area = "night_cave",
        hp = 72, atk = 23, def = 16, spd = 27,
        color = {14/255, 58/255, 120/255},
    },
    {
        id = "zhehaiou", name = "折海鸥", role = "speed", area = "night_cave",
        hp = 62, atk = 24, def = 13, spd = 30,
        color = {26/255, 62/255, 110/255},
    },
    {
        id = "fengjilong", name = "风脊龙", role = "speed", area = "night_cave",
        hp = 74, atk = 27, def = 15, spd = 32,
        color = {18/255, 64/255, 208/255},
    },
    {
        id = "jifenglingzhu", name = "极风领主", role = "speed", area = "night_cave",
        hp = 90, atk = 30, def = 18, spd = 35,
        color = {46/255, 123/255, 255/255},
    },
}

local function findIn(list, id)
    for _, beast in ipairs(list) do
        if beast.id == id then
            return beast
        end
    end
    return nil
end

function beasts.get(id)
    return findIn(beasts.list, id) or findIn(beasts.caveList, id)
end

-- Wilderness grass still uses only beasts.list.
function beasts.pick()
    if beasts.TEST_FORCE_ID then
        return beasts.get(beasts.TEST_FORCE_ID) or beasts.list[1]
    end
    return beasts.list[love.math.random(#beasts.list)]
end


function beasts.random()
    return beasts.pick()
end

-- Cave / mine encounters only. avoidIds is an optional set { id = true, ... }.
-- Prefers beasts not in avoidIds; if every cave beast was avoided, pick any.
function beasts.pickCave(avoidIds)
    local pool = {}
    for _, b in ipairs(beasts.caveList) do
        if not avoidIds or not avoidIds[b.id] then
            pool[#pool + 1] = b
        end
    end
    if #pool == 0 then
        return beasts.caveList[love.math.random(#beasts.caveList)]
    end
    return pool[love.math.random(#pool)]
end



-- Make a mutable battle copy from a template (list or caveList entry).
function beasts.spawn(template)
    local t = template or beasts.list[1]
    return {
        id = t.id,
        name = t.name,
        role = t.role,
        area = t.area,
        hp = t.hp,
        maxHp = t.hp,
        atk = t.atk,
        def = t.def,
        spd = t.spd,
        color = t.color,
    }
end

return beasts
