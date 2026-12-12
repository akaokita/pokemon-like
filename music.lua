-- Background music for the scenes and for battle.
-- All loops in music/ were composed for this game with a small Python
-- synthesizer (square, triangle, sine, and noise). They are original
-- pieces, not copied from a commercial or CC0 library track.
--
-- Edit VOLUME / BATTLE_VOLUME if the music is too quiet or too loud (0 to 1).

local music = {}

music.VOLUME = 0.42
-- Battle tracks can be a little louder so they cut through the fight.
music.BATTLE_VOLUME = 0.46

-- Scene tracks. Names are the keys used by music.play.
music.TRACKS = {
    wild   = "music/wild.ogg",    -- overworld / wilderness
    tavern = "music/tavern.ogg",  -- cave bar interior
}

-- Three non-looping table tracks. music/poker.ogg is kept on disk
-- but is no longer referenced. Each piece is about one short-to-typical hand.
music.POKER = { "poker1", "poker2", "poker3" }
music.POKER_FILES = {
    poker1 = "music/poker1.ogg",
    poker2 = "music/poker2.ogg",
    poker3 = "music/poker3.ogg",
}

-- Testing aid only. When true, startPoker seeks near the end so the
-- next-track handoff can be checked quickly. Put back to false/nil.
music.TEST_SEEK_NEAR_END = false

-- Five battle loops. One is picked at random when a fight starts.
music.BATTLE = { "battle1", "battle2", "battle3", "battle4", "battle5" }
music.BATTLE_FILES = {
    battle1 = "music/battle1.ogg",
    battle2 = "music/battle2.ogg",
    battle3 = "music/battle3.ogg",
    battle4 = "music/battle4.ogg",
    battle5 = "music/battle5.ogg",
}

local sources = {}
local currentName = nil
local paused = false
local battleName = nil
local lastBattle = nil
local pokerName = nil
local lastPoker = nil

function music.load()
    for name, path in pairs(music.TRACKS) do
        local src = love.audio.newSource(path, "stream")
        src:setLooping(true)
        src:setVolume(music.VOLUME)
        sources[name] = src
    end
    for _, name in ipairs(music.BATTLE) do
        local src = love.audio.newSource(music.BATTLE_FILES[name], "stream")
        src:setLooping(true)
        src:setVolume(music.BATTLE_VOLUME)
        sources[name] = src
    end
    for _, name in ipairs(music.POKER) do
        local src = love.audio.newSource(music.POKER_FILES[name], "stream")
        src:setLooping(false)
        src:setVolume(music.VOLUME)
        sources[name] = src
    end
end

-- Stop a table track if one is playing. Keeps lastPoker so the next
-- session can skip the song that just finished.
local function stopPoker()
    if pokerName and sources[pokerName] then
        sources[pokerName]:stop()
        print("[music] stop " .. pokerName)
    end
    pokerName = nil
end

local function pickPoker(exclude)
    local choices = {}
    for _, name in ipairs(music.POKER) do
        if name ~= exclude then
            choices[#choices + 1] = name
        end
    end
    return choices[love.math.random(#choices)]
end

local function playPokerTrack(name, seekNearEnd)
    local src = sources[name]
    src:stop()
    src:seek(0)
    if seekNearEnd then
        local dur = src:getDuration()
        if dur and dur > 2 then
            src:seek(dur - 1.5)
            print("[music] TEST seek near end of " .. name)
        end
    end
    src:play()
    pokerName = name
    lastPoker = name
    print("[music] play " .. name)
end

-- Start a random table track, skipping the last song heard at the table.
-- Stops the scene track first so nothing overlaps.
function music.startPoker()
    stopPoker()
    if currentName and sources[currentName] then
        sources[currentName]:stop()
    end
    currentName = nil
    paused = false
    if battleName and sources[battleName] then
        sources[battleName]:stop()
        battleName = nil
    end
    playPokerTrack(pickPoker(lastPoker), music.TEST_SEEK_NEAR_END)
end

-- If the current table track has ended and we are still at the table,
-- stop it and start a different one. Never overlaps two songs.
function music.updatePoker()
    if not pokerName then
        return
    end
    local src = sources[pokerName]
    if src and not src:isPlaying() then
        local justEnded = pokerName
        src:stop()
        print("[music] ended " .. justEnded)
        playPokerTrack(pickPoker(justEnded), false)
    end
end

-- Start this scene track from the beginning. Stops any other *scene*
-- track first so two songs never play at the same time. Does not touch
-- a paused scene track when used only for scene changes (battle music
-- uses startBattle / endBattle instead).
function music.play(name)
    stopPoker()
    local src = sources[name]
    if not src then
        return
    end
    if currentName == name then
        if paused then
            src:play()
            paused = false
        end
        return
    end
    if currentName and sources[currentName] then
        sources[currentName]:stop()
    end
    currentName = name
    paused = false
    src:play()
    print("[music] play " .. name)
end

-- Keep the current scene track and its position.
function music.pause()
    if currentName and sources[currentName] and not paused then
        sources[currentName]:pause()
        paused = true
        print("[music] pause " .. currentName)
    end
end

-- Continue the scene track where it left off.
function music.resume()
    if currentName and sources[currentName] and paused then
        sources[currentName]:play()
        paused = false
        print("[music] resume " .. currentName)
    end
end

-- Pause the scene track, then pick a battle loop at random.
-- The last battle track is skipped so two fights in a row
-- do not play the same song.
function music.startBattle()
    stopPoker()
    music.pause()
    if battleName and sources[battleName] then
        sources[battleName]:stop()
        battleName = nil
    end
    local choices = {}
    for _, name in ipairs(music.BATTLE) do
        if name ~= lastBattle then
            choices[#choices + 1] = name
        end
    end
    local name = choices[love.math.random(#choices)]
    lastBattle = name
    battleName = name
    sources[name]:play()
    print("[music] play " .. name)
end

-- Stop the battle loop and resume the paused scene track.
function music.endBattle()
    if battleName and sources[battleName] then
        sources[battleName]:stop()
        print("[music] stop " .. battleName)
    end
    battleName = nil
    music.resume()
end

function music.current()
    if battleName then
        return battleName
    end
    if pokerName then
        return pokerName
    end
    return currentName
end

function music.isPaused()
    if battleName then
        return false
    end
    return paused
end

return music
