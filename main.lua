-- Overworld + a simple turn-based battle when a wild beast appears.

local beasts = require("beasts")
local map = require("map")
local sprites = require("sprites")
local battle = require("battle")
local meat = require("meat")
local quiz = require("quiz")
local followers = require("followers")
local cave = require("cave")
local bar = require("bar")
local shop = require("shop")
local inventory = require("inventory")
local poker = require("poker")
local team = require("team")
local work = require("work")
local gift = require("gift")
local heroes = require("heroes")
local music = require("music")
local talk = require("talk")
local night_cave = require("night_cave")

-- The game is always drawn at this size, then scaled to the window
-- (with black letterbox bars if the window is a different shape).
local GAME_WIDTH = 800
local GAME_HEIGHT = 600

-- Encounter rules (the values the real game uses):
-- While walking in grass, every ENCOUNTER_STEP_PIXELS of movement
-- rolls a random chance of ENCOUNTER_CHANCE to start an encounter.
local ENCOUNTER_STEP_PIXELS = 40  -- about one tile
local ENCOUNTER_CHANCE = 0.10     -- 10%
local AFTER_BATTLE_COOLDOWN = 2.0 -- seconds without new encounters

-- Testing aid only. Keep this false for normal play.
-- When true, every step in grass starts a battle (used temporarily in tests).
local TEST_HIGH_CHANCE = false

-- Testing aid only. Set to a number to start with that many points,
-- then put it back to nil so a new game starts at 0.
local TEST_START_POINTS = nil

-- Testing aid only. A list of beast ids to start with as followers,
-- then put it back to nil so a new game starts with none.
local TEST_START_FOLLOWERS = nil

-- Testing aid only. After followers are added, these 1-based indices
-- have pokerPoints set to 0 and are offered a team join. Put back to nil.
local TEST_BUST_FOLLOWERS = nil

-- Testing aid only. When true, start inside the cave next to 石引.
-- Put back to nil/false.
local TEST_START_AT_PARTY = nil

-- Testing aid only. When true, start already in a battle.
-- Put back to nil/false.
local TEST_START_BATTLE = nil

-- Testing aid only. After followers are added, these 1-based indices
-- are marked as busted but are not put on the battle team, so they
-- start working at the service area. Put back to nil.
local TEST_START_WORKERS = nil

-- Testing aid only. When true, start inside the cave next to the
-- service area. Put back to nil/false.
local TEST_START_AT_SERVICE = nil

-- Testing aid only. When true, start inside the cave next to 岩须.
-- Put back to nil/false.
local TEST_START_AT_HOST = nil

-- Testing aid only. A table of item id = count to put in the bag at
-- start, then put it back to nil so a new game starts with an empty bag.
local TEST_START_ITEMS = nil

-- Testing aid only. Set the player's starting HP (still capped by maxHp).
-- Put back to nil so a new game starts at full HP.
local TEST_START_HP = nil

-- Testing aid only. When true, draw the 10 player-model gallery
-- instead of the game. Put back to nil for normal play.
local TEST_PLAYER_MODELS = nil

-- Testing aid only. Set to a variant id (6 or 9) to show one model
-- large on a clean background. Put back to nil for normal play.
local TEST_HERO_CLOSEUP = nil

-- Testing aid only. When true, the current BGM name is drawn on the HUD.
-- Keep this nil/false for normal play.
local TEST_SHOW_BGM = nil

-- Testing aid only. When true, start inside the tavern standing on the
-- night-cave hatch. Put back to nil/false.
local TEST_START_AT_HATCH = nil


local CJK_FONT_PATHS = {
    "/usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
    "C:\\Windows\\Fonts\\msyh.ttc",
    "C:\\Windows\\Fonts\\msyh.ttf",
    "C:\\Windows\\Fonts\\msyhbd.ttc",
    "C:\\Windows\\Fonts\\simhei.ttf",
    "C:\\Windows\\Fonts\\simsun.ttc",
    "C:\\Windows\\Fonts\\NotoSansCJK-Regular.ttc",
}

local function loadFont(size)
    -- Default LÖVE font covers Latin letters. A system CJK font is
    -- loaded as a fallback so mixed text like "遭遇了 Huoya！" can render.
    -- LÖVE's filesystem cannot see system paths, so we read the bytes
    -- ourselves and pass them to newFont.
    local latin = love.graphics.newFont(size)
    local lastErr
    for _, path in ipairs(CJK_FONT_PATHS) do
        local f, err = io.open(path, "rb")
        if f then
            local bytes = f:read("*a")
            f:close()
            local ext = path:match("%.[^./]+$") or ".ttf"
            local data = love.filesystem.newFileData(bytes, "cjk" .. ext)
            local ok, cjk = pcall(love.graphics.newFont, data, size)
            if ok then
                latin:setFallbacks(cjk)
                return latin
            end
            lastErr = cjk
        else
            lastErr = err
        end
    end
    error("Could not load a Chinese font: " .. tostring(lastErr))
end

-- Shared party state: the position of the hero you are walking,
-- plus one pool of points and exp for both heroes.
-- Per-hero HP and battle stats live in heroes.CONFIG.
--   damage = max(1, atk - floor(def / 3))
local player = {
    x = 0,
    y = 0,
    size = 32,
    speed = 200,
    exp = 0,
    points = 0,
}

local grassDistance = 0
local encounterCooldown = 0
local pickupMessage = nil
local pickupMessageTimer = 0
local PICKUP_MESSAGE_SECONDS = 2.0
local inspectHint = nil

local fontLarge
local fontMedium
local fontSmall

-- 800x600 canvas and the letterbox used to fit it in the real window.
local gameCanvas
local viewScale = 1
local viewOffsetX = 0
local viewOffsetY = 0

local function recreateCanvas()
    gameCanvas = love.graphics.newCanvas(GAME_WIDTH, GAME_HEIGHT)
    gameCanvas:setFilter("nearest", "nearest")
end

-- Use love.window.getMode so this is correct even if a canvas is active
-- (love.graphics.getWidth would then return 800, not the window size).
local function updateLetterbox()
    local winW, winH = love.window.getMode()
    viewScale = math.min(winW / GAME_WIDTH, winH / GAME_HEIGHT)
    local drawW = GAME_WIDTH * viewScale
    local drawH = GAME_HEIGHT * viewScale
    viewOffsetX = math.floor((winW - drawW) / 2)
    viewOffsetY = math.floor((winH - drawH) / 2)
end

local function toGameCoords(x, y)
    return (x - viewOffsetX) / viewScale, (y - viewOffsetY) / viewScale
end

local function leaveFullscreen()
    if not love.window.getFullscreen() then
        return
    end
    love.window.setFullscreen(false)
    love.window.setMode(GAME_WIDTH, GAME_HEIGHT, {
        fullscreen = false,
        fullscreentype = "desktop",
        resizable = false,
        usedpiscale = false,
        vsync = 1,
    })
    recreateCanvas()
    updateLetterbox()
end

local function enterFullscreen()
    love.window.setFullscreen(true, "desktop")
    recreateCanvas()
    updateLetterbox()
end

local function toggleFullscreen()
    if love.window.getFullscreen() then
        leaveFullscreen()
    else
        enterFullscreen()
    end
end

-- Physical keys, so a Chinese IME cannot block WASD or the arrow keys.
local function held(scancode)
    return love.keyboard.isScancodeDown(scancode)
end

local function altIsDown()
    return held("lalt") or held("ralt")
end

local function encounterChance()
    if TEST_HIGH_CHANCE then
        return 1.0
    end
    return ENCOUNTER_CHANCE
end

local function startEncounter(beast)
    print("遭遇了 " .. beast.name .. "！")
    grassDistance = 0
    battle.start(player, beast)
end

local function tryEncounter()
    if encounterCooldown > 0 then
        return
    end
    if love.math.random() < encounterChance() then
        startEncounter(beasts.random())
    end
end

function love.load()
    io.stdout:setvbuf("line")
    love.graphics.setDefaultFilter("nearest", "nearest")
    -- Do not open an IME / text-input field in the game window.
    -- On Chinese Windows, Microsoft Pinyin would otherwise swallow letter keys.
    love.keyboard.setTextInput(false)
    map.load()
    recreateCanvas()
    updateLetterbox()

    -- Stand in the center of a ground tile, not in grass.
    local tile = map.tileSize
    player.x = (10 - 1) * tile + (tile - player.size) / 2
    player.y = (8 - 1) * tile + (tile - player.size) / 2

    fontLarge = loadFont(32)
    fontMedium = loadFont(22)
    fontSmall = loadFont(16)
    local uiFonts = { large = fontLarge, medium = fontMedium, small = fontSmall }
    battle.load(uiFonts)
    quiz.load(uiFonts)
    shop.load(uiFonts)
    inventory.load(uiFonts)
    poker.load(uiFonts)
    team.load(uiFonts)
    work.load(uiFonts)
    gift.load(uiFonts)
    meat.load(player)
    heroes.load()
    heroes.bindToPlayer(player)
    followers.resetTrail(player.x, player.y)
    music.load()
    talk.load(uiFonts)
    music.play("wild")
    if TEST_START_POINTS then
        player.points = TEST_START_POINTS
        print("TEST_START_POINTS = " .. TEST_START_POINTS)
    end
    if TEST_START_FOLLOWERS then
        for _, id in ipairs(TEST_START_FOLLOWERS) do
            local b = beasts.get(id)
            if b then
                followers.add(b)
            end
        end
        print("TEST_START_FOLLOWERS = " .. #TEST_START_FOLLOWERS)
    end
    if TEST_BUST_FOLLOWERS then
        for _, index in ipairs(TEST_BUST_FOLLOWERS) do
            local f = followers.at(index)
            if f then
                f.pokerPoints = 0
            end
        end
        team.checkPokerBusts()
        print("TEST_BUST_FOLLOWERS applied")
    end
    if TEST_START_WORKERS then
        for _, index in ipairs(TEST_START_WORKERS) do
            local f = followers.at(index)
            if f then
                f.wasBusted = true
                f.pokerPoints = f.pokerPoints or 0
            end
        end
        print("TEST_START_WORKERS applied")
    end

    local function standOnTile(col, row)
        local tile = map.tileSize
        player.x = (col - 1) * tile + (tile - player.size) / 2
        player.y = (row - 1) * tile + (tile - player.size) / 2
    end

    local function enterBarForTest(label, col, row)
        cave.enter(player)
        followers.enterInterior(player)
        standOnTile(col, row)
        heroes.bindToPlayer(player)
        work.sync(player)
        print(label)
    end

    if TEST_START_AT_PARTY then
        -- Stand on the tile just east of 石引 (5, 11).
        enterBarForTest("TEST_START_AT_PARTY: standing next to 石引", 6, 11)
    end
    if TEST_START_AT_SERVICE then
        -- Flush against the west side of the service block, in range of the hint.
        cave.enter(player)
        followers.enterInterior(player)
        local tile = map.tileSize
        player.x = (15 - 1) * tile - player.size
        player.y = (8 - 1) * tile + (tile - player.size) / 2
        heroes.bindToPlayer(player)
        work.sync(player)
        print("TEST_START_AT_SERVICE: standing next to the service area")
    end
    if TEST_START_AT_HOST then
        -- Stand on the tile just south of 岩须 (10, 4).
        enterBarForTest("TEST_START_AT_HOST: standing next to 岩须", 10, 5)
    end
    if TEST_START_AT_HATCH then
        -- Stand on the east hatch tiles (16-17, 10).
        enterBarForTest("TEST_START_AT_HATCH: standing on the night-cave hatch", 16, 10)
    end
    if night_cave.TEST_START_IN_NIGHT or night_cave.TEST_START_IN_MINE then
        enterBarForTest("TEST_START_IN_NIGHT/MINE: enter cave", 16, 9)
    end
    night_cave.applyTestAids(player)
    poker.applyTestAids(player)
    if night_cave.TEST_START_IN_NIGHT and not night_cave.TEST_START_IN_MINE then
        night_cave.enter(player)
        followers.enterInterior(player)
        heroes.bindToPlayer(player)
    end
    if night_cave.TEST_START_IN_MINE then
        -- applyTestAids already entered the mine (and optional cleared floor).
        followers.enterInterior(player)
        heroes.bindToPlayer(player)
    end
    if TEST_START_ITEMS then
        for id, n in pairs(TEST_START_ITEMS) do
            inventory.add(id, n)
        end
        print("TEST_START_ITEMS applied")
    end
    if TEST_START_HP then
        heroes.setAllHp(TEST_START_HP)
        print("TEST_START_HP = " .. TEST_START_HP)
    end
    if TEST_START_BATTLE then
        local b = beasts.get("fengyi") or beasts.random()
        print("TEST_START_BATTLE: " .. b.name)
        battle.start(player, b)
    end
end

function love.resize(w, h)
    updateLetterbox()
end

function love.update(dt)
    -- Work ticks in game time even during battles, quizzes, or menus,
    -- and even when the player is not inside the bar.
    work.update(dt, player)
    gift.update(dt)
    inventory.update(dt)

    if battle.isActive() then
        battle.update(dt)
        return
    end

    if quiz.isActive() then
        quiz.update(dt)
        if encounterCooldown > 0 then
            encounterCooldown = math.max(0, encounterCooldown - dt)
        end
        return
    end

    if encounterCooldown > 0 then
        encounterCooldown = math.max(0, encounterCooldown - dt)
    end

    if pickupMessageTimer > 0 then
        pickupMessageTimer = math.max(0, pickupMessageTimer - dt)
        if pickupMessageTimer <= 0 then
            pickupMessage = nil
        end
    end

    -- While a menu is open, the player stands still.
    team.update(dt)
    if shop.isOpen() or inventory.isOpen() or poker.isOpen() or team.isOpen() then
        if shop.isOpen() then
            shop.update(dt)
        end
        if poker.isOpen() then
            poker.update(dt, player)
        end
        if cave.isInterior() then
            followers.updateWander(dt, player)
            if night_cave.isInSecondArea() then
                inspectHint = night_cave.inspectHint(player)
            else
                inspectHint = bar.inspectHint(player)
                talk.update(player)
            end
        end
        return
    end

    local dx, dy = 0, 0
    if held("w") or held("up") then dy = dy - 1 end
    if held("s") or held("down") then dy = dy + 1 end
    if held("a") or held("left") then dx = dx - 1 end
    if held("d") or held("right") then dx = dx + 1 end

    if dx ~= 0 or dy ~= 0 then
        local len = math.sqrt(dx * dx + dy * dy)
        dx, dy = dx / len, dy / len
    end

    local moveX = dx * player.speed * dt
    local moveY = dy * player.speed * dt

    -- Move on each axis separately so the player can slide along cave walls.
    local oldX, oldY = player.x, player.y
    player.x = player.x + moveX
    local maxX = map.pixelWidth() - player.size
    local maxY = map.pixelHeight() - player.size
    if player.x < 0 then player.x = 0 end
    if player.x > maxX then player.x = maxX end
    if cave.blocksPlayer(player) then
        player.x = oldX
    end
    player.y = player.y + moveY
    if player.y < 0 then player.y = 0 end
    if player.y > maxY then player.y = maxY end
    if cave.blocksPlayer(player) then
        player.y = oldY
    end

    local centerX = player.x + player.size / 2
    local centerY = player.y + player.size / 2
    local dist = math.sqrt(moveX * moveX + moveY * moveY)

    heroes.updateFollow(player)

    -- Inside the cave: no meat, no grass encounters.
    -- Followers wander the bar; walking onto the exit returns outside.
    if cave.isInterior() then
        if night_cave.isInSecondArea() then
            if night_cave.isDialogueOpen() then
                inspectHint = nil
                return
            end
            if night_cave.isMine() then
                if night_cave.atMineDown(player) then
                    if night_cave.canGoDeeper() then
                        night_cave.goMineDown(player)
                        followers.enterInterior(player)
                        heroes.bindToPlayer(player)
                        inspectHint = nil
                    else
                        followers.updateWander(dt, player)
                        inspectHint = night_cave.inspectHint(player)
                    end
                    return
                end
                if night_cave.atMineReturn(player) then
                    local where = night_cave.goMineUp(player)
                    followers.enterInterior(player)
                    heroes.bindToPlayer(player)
                    inspectHint = nil
                    return
                end
                -- Walk to trigger the next queued cave fight (not grass 10%).
                local walked = math.sqrt(
                    (player.x - oldX) * (player.x - oldX)
                    + (player.y - oldY) * (player.y - oldY))
                if walked > 0 then
                    night_cave.addMineWalk(walked)
                end
                local caveBeast = night_cave.popMineEncounter()
                if caveBeast then
                    startEncounter(caveBeast)
                    inspectHint = nil
                    return
                end
                followers.updateWander(dt, player)
                inspectHint = night_cave.inspectHint(player)
                return
            end
            -- Night cave floor
            if night_cave.atMineDoor(player) then
                if night_cave.isMineUnlocked() then
                    night_cave.enterMine(player)
                    followers.enterInterior(player)
                    heroes.bindToPlayer(player)
                    shop.close()
                    poker.close()
                    talk.close()
                    inspectHint = nil
                else
                    followers.updateWander(dt, player)
                    inspectHint = night_cave.inspectHint(player)
                end
                return
            end
            if night_cave.atReturnHatch(player) then
                night_cave.leave(player)
                followers.enterInterior(player)
                heroes.bindToPlayer(player)
                shop.close()
                poker.close()
                talk.close()
                inspectHint = nil
            else
                followers.updateWander(dt, player)
                inspectHint = night_cave.inspectHint(player)
            end
            return
        end
        if night_cave.atTavernHatch(player) then
            if night_cave.isUnlocked() then
                night_cave.enter(player)
                followers.enterInterior(player)
                heroes.bindToPlayer(player)
                shop.close()
                poker.close()
                talk.close()
                inspectHint = nil
            else
                followers.updateWander(dt, player)
                inspectHint = night_cave.lockHint()
                talk.update(player)
            end
            return
        end
        if cave.atDoor(player) then
            cave.leave(player)
            followers.leaveInterior(player)
            heroes.bindToPlayer(player)
            shop.close()
            poker.close()
            talk.close()
            inspectHint = nil
            grassDistance = 0
        else
            followers.updateWander(dt, player)
            inspectHint = bar.inspectHint(player)
            talk.update(player)
        end
        return
    end

    followers.update(player)

    -- Walking into the cave mouth enters the interior (no encounter roll).
    if cave.atMouth(player) then
        cave.enter(player)
        followers.enterInterior(player)
        heroes.bindToPlayer(player)
        work.sync(player)
        grassDistance = 0
        return
    end

    -- Pick up meat first. If something was collected this frame,
    -- skip the encounter roll so grabbing meat in grass does not start a fight.
    local collected = meat.update(dt, player)
    if collected then
        pickupMessage = collected
        pickupMessageTimer = PICKUP_MESSAGE_SECONDS
        grassDistance = 0
        return
    end

    if map.isGrass(centerX, centerY) then
        -- Do not roll every frame, and skip rolls during the post-battle cooldown.
        if dist > 0 then
            grassDistance = grassDistance + dist
            while grassDistance >= ENCOUNTER_STEP_PIXELS do
                grassDistance = grassDistance - ENCOUNTER_STEP_PIXELS
                tryEncounter()
                if battle.isActive() then
                    grassDistance = 0
                    break
                end
            end
        end
    else
        grassDistance = 0
    end
end

-- After the player confirms the end of a battle: lose/run go back to the
-- map, a win opens the two-question follow quiz (or a "followers full" note).
local function leaveBattleAndMaybeQuiz()
    local result = battle.getResult()
    local info = battle.getEnemyInfo()
    battle.leave()
    encounterCooldown = AFTER_BATTLE_COOLDOWN
    if night_cave.isMine() then
        night_cave.onMineBattleFinished(result)
    end
    if result == "win" and info then
        quiz.start(info, player)
    end
end

function love.keypressed(key, scancode, isrepeat)
    -- Fullscreen keys are handled first so Alt+Enter toggles the window
    -- instead of confirming a battle message.
    if scancode == "f11" or key == "f11" then
        toggleFullscreen()
        return
    end
    if (scancode == "return" or scancode == "kpenter" or key == "return" or key == "kpenter") and altIsDown() then
        toggleFullscreen()
        return
    end
    if scancode == "escape" or key == "escape" then
        leaveFullscreen()
        return
    end

    if battle.isEnded() then
        if scancode == "return" or scancode == "kpenter" or scancode == "space" or scancode == "z" then
            leaveBattleAndMaybeQuiz()
        end
        return
    end

    if battle.isActive() then
        battle.keypressed(key, scancode, isrepeat)
        return
    end

    if quiz.isActive() then
        quiz.keypressed(key, scancode, isrepeat)
        if not quiz.isActive() then
            encounterCooldown = AFTER_BATTLE_COOLDOWN
        end
        return
    end

    -- Shop and bag are only used on the map, never in battle or the quiz.
    if poker.isOpen() then
        poker.keypressed(scancode, player)
        return
    end
    if team.isOpen() then
        team.keypressed(scancode)
        return
    end
    if shop.isOpen() then
        shop.keypressed(scancode, player, inventory)
        return
    end
    if inventory.isOpen() then
        inventory.keypressed(scancode)
        return
    end
    if scancode == "tab" or scancode == "q" then
        heroes.switchControl(player)
        followers.resetTrail(player.x, player.y)
        return
    end
    if scancode == "i" or scancode == "b" then
        inventory.toggle()
        return
    end
    if talk.isOpen() and scancode ~= "e" and scancode ~= "space" then
        talk.close()
        return
    end
    if (scancode == "e" or scancode == "space") and cave.isInterior() then
        if night_cave.isDialogueOpen() then
            night_cave.advanceDialogue()
            return
        end
        if night_cave.isInSecondArea() then
            local kind, payload = night_cave.actionTarget(player)
            if kind == "guard_table" then
                talk.close()
                poker.openGuardTable(player)
                return
            end
            return
        end
        local kind, payload = bar.actionTarget(player)
        if kind == "partner" then
            talk.speak(payload)
            return
        end
        if kind == "table" then
            talk.close()
            poker.open(player, payload)
            return
        end
        if kind == "food" then
            talk.close()
            shop.open()
            return
        end
        if kind == "party" then
            talk.close()
            team.open()
            return
        end
        -- 岩须 is closer than any table / shop / partner: not a start key.
        talk.close()
    end
end

function love.mousepressed(x, y, button)
    -- Mouse events arrive in window pixels. Convert to the 800x600 game
    -- so battle button hitboxes still line up after letterboxing.
    local gx, gy = toGameCoords(x, y)

    if battle.isEnded() then
        if button == 1 then
            leaveBattleAndMaybeQuiz()
        end
        return
    end

    if battle.isActive() then
        battle.mousepressed(gx, gy, button)
        return
    end

    if quiz.isActive() then
        quiz.mousepressed(gx, gy, button)
        if not quiz.isActive() then
            encounterCooldown = AFTER_BATTLE_COOLDOWN
        end
    end
end


local function drawBgmOverlay()
    if not TEST_SHOW_BGM then
        return
    end
    local bgm = music.current() or "?"
    local labels = {
        wild = "荒野", tavern = "洞穴酒馆", poker = "德州扑克",
        poker1 = "poker1.ogg", poker2 = "poker2.ogg", poker3 = "poker3.ogg",
        battle1 = "battle1.ogg", battle2 = "battle2.ogg",
        battle3 = "battle3.ogg", battle4 = "battle4.ogg",
        battle5 = "battle5.ogg",
    }
    local text = "背景乐：" .. (labels[bgm] or bgm)
    if music.isPaused() then
        text = text .. "（暂停）"
    end
    love.graphics.setFont(fontSmall)
    local w = fontSmall:getWidth(text) + 16
    love.graphics.setColor(0, 0, 0, 0.75)
    love.graphics.rectangle("fill", GAME_WIDTH - w - 12, 8, w, 24)
    love.graphics.setColor(1, 0.95, 0.45)
    love.graphics.print(text, GAME_WIDTH - w - 4, 10)
    love.graphics.setColor(1, 1, 1)
end

local function drawWorld()
    if TEST_PLAYER_MODELS then
        sprites.drawPlayerModelGallery(fontLarge, fontMedium)
        return
    end
    if poker.TEST_SHOW_FACES then
        poker.drawFaceGallery()
        return
    end
    if night_cave.TEST_SHOW_ROSTER then
        night_cave.drawRoster({ small = fontSmall, medium = fontMedium })
        return
    end
    if TEST_HERO_CLOSEUP then
        love.graphics.setColor(0.12, 0.16, 0.14)
        love.graphics.rectangle("fill", 0, 0, GAME_WIDTH, GAME_HEIGHT)
        local s = 8
        local x = (GAME_WIDTH - 32 * s) / 2
        local y = (GAME_HEIGHT - 32 * s) / 2
        sprites.drawPlayerVariant(TEST_HERO_CLOSEUP, x, y, s)
        love.graphics.setFont(fontMedium)
        love.graphics.setColor(1, 1, 1)
        local title = "建模 " .. tostring(TEST_HERO_CLOSEUP)
        love.graphics.print(title, 36, 24)
        return
    end

    if battle.isActive() then
        battle.draw()
        drawBgmOverlay()
        return
    end

    if quiz.isActive() then
        quiz.draw()
        drawBgmOverlay()
        return
    end

    if cave.isInterior() then
        if night_cave.isInSecondArea() then
            night_cave.draw(fontSmall)
            followers.draw()
            night_cave.drawDialogue(fontSmall)
        else
            cave.drawInterior(fontSmall)
            bar.draw(fontSmall)
            followers.draw()
            work.draw()
        end
    else
        map.draw()
        cave.drawEntrance(fontSmall)
        meat.draw()
        followers.draw()
    end
    heroes.draw(player)

    if pickupMessage and not cave.isInterior() then
        local barW, barH = 360, 48
        local barX = (GAME_WIDTH - barW) / 2
        local barY = 80
        love.graphics.setColor(0, 0, 0, 0.78)
        love.graphics.rectangle("fill", barX, barY, barW, barH, 8, 8)
        love.graphics.setFont(fontMedium)
        love.graphics.setColor(1, 0.95, 0.4)
        local tw = fontMedium:getWidth(pickupMessage)
        love.graphics.print(pickupMessage, barX + (barW - tw) / 2, barY + 10)
    end

    if night_cave.isDialogueOpen() then
        -- Drawn inside night_cave.drawDialogue during world draw.
    elseif talk.isOpen() and cave.isInterior() then
        talk.draw()
    elseif inspectHint and cave.isInterior() then
        love.graphics.setFont(fontSmall)
        local tw = fontSmall:getWidth(inspectHint)
        local barW = math.max(420, math.min(680, tw + 32))
        local barH = 36
        local barX = (GAME_WIDTH - barW) / 2
        local barY = GAME_HEIGHT - 52
        love.graphics.setColor(0, 0, 0, 0.78)
        love.graphics.rectangle("fill", barX, barY, barW, barH, 6, 6)
        love.graphics.setColor(0.95, 0.92, 0.78)
        love.graphics.print(inspectHint, barX + (barW - tw) / 2, barY + 8)
    end

    -- Tiny legend so ground and grass are easy to tell apart,
    -- plus a short reminder of movement and fullscreen keys.
    love.graphics.setFont(fontSmall)
    love.graphics.setColor(0, 0, 0, 0.82)
    love.graphics.rectangle("fill", 8, 8, 300, 216)
    love.graphics.setColor(map.colors[map.TILE_GROUND])
    love.graphics.rectangle("fill", 16, 16, 16, 12)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print("地面", 38, 14)
    love.graphics.setColor(map.colors[map.TILE_GRASS])
    love.graphics.rectangle("fill", 16, 34, 16, 12)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print("草丛", 38, 32)
    local hpLine = ""
    for _, h in ipairs(heroes.list()) do
        if hpLine ~= "" then
            hpLine = hpLine .. "    "
        end
        hpLine = hpLine .. h.name .. " " .. h.hp .. "/" .. h.maxHp
    end
    love.graphics.print(hpLine, 16, 52)
    love.graphics.print("积分 " .. player.points .. "   EXP " .. player.exp, 16, 70)
    local workLine = "跟随 " .. followers.count() .. "/" .. followers.MAX
        .. "   队伍 " .. team.count() .. "/" .. team.max()
    if work.count() > 0 then
        workLine = workLine .. "   工作 " .. work.count()
    end
    love.graphics.print(workLine, 16, 88)
    local who = heroes.controlled()
    local controlName = who and who.name or ""
    love.graphics.print("当前控制：" .. controlName .. "    Tab 切换", 16, 106)
    love.graphics.print("WASD / 方向键 移动", 16, 124)
    love.graphics.print("I 打开背包", 16, 142)
    if cave.isInterior() then
        love.graphics.print("E 走近牌桌开打 / 石引换队", 16, 160)
        love.graphics.print("岩釜兑换 / 走向门口离开", 16, 178)
    else
        love.graphics.print("F11 / Alt+Enter 全屏", 16, 160)
    end

    -- Menus sit on top of the map and the legend.
    team.drawNotice()
    work.drawNotice()
    gift.drawNotice()
    shop.draw(player, inventory)
    inventory.draw()
    poker.draw()
    team.draw()
    drawBgmOverlay()
end

function love.draw()
    love.graphics.setCanvas(gameCanvas)
    love.graphics.clear(0, 0, 0, 1)
    drawWorld()

    -- Canvases in LÖVE 11 use premultiplied alpha. Switch the blend
    -- mode when drawing the canvas so the translucent legend looks right.
    love.graphics.setCanvas()
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.draw(gameCanvas, viewOffsetX, viewOffsetY, 0, viewScale, viewScale)
    love.graphics.setBlendMode("alpha")
end
