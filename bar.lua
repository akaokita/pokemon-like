-- Monster-cave bar furnishings: 3 NPCs, two stone poker tables, and a service area.
-- Walking up to someone shows a short hint. Press E near 岩釜 to open the food shop.
-- Press E near a table to start that table's game. 岩须 is the host, not the trigger.

local map = require("map")

local bar = {}

-- Tile sizes come from the same 20x15, 40-pixel grid as the cave room.
-- Floor is (5-17, 4-11). The center path (cols 9-11) stays clear to the exit.
-- East furniture is shifted one tile so both tables fit.
--
--   6-seat table : tiles (5-7, 7-8), west and below the HUD, larger, six chairs
--   2-seat table : tiles (12-13, 5-6), east of the path, smaller, two chairs
--   NPC1 岩须    : tile (10, 4), north wall, away from both table ranges
--   NPC3 岩釜    : tile (15, 5), in front of the north-east serving slab
--   Serving slab : tiles (15-17, 4), against the north wall (stone, not wood)
--   Service area : tiles (15-17, 7-8), east wall, separate from the tables
--   NPC2 石引    : tile (5, 11), south-west corner, away from the door and 6-seat table

local TABLES = {
    {
        id = "six",
        maxSeats = 6,
        c1 = 5, r1 = 7, c2 = 7, r2 = 8,
        label = "6人桌",
        hint = "6 人桌。最多 6 座（你 + 最多 5 名伙伴）。不满员也能开。按 E 开始。",
    },
    {
        id = "two",
        maxSeats = 2,
        c1 = 12, r1 = 5, c2 = 13, r2 = 6,
        label = "2人桌",
        hint = "2 人桌。最多 2 座（你 + 1 名伙伴）。不满员也能开。按 E 开始。",
    },
}

local SLAB_C1, SLAB_R1 = 15, 4
local SLAB_C2, SLAB_R2 = 17, 4

local SERVICE_C1, SERVICE_R1 = 15, 7
local SERVICE_C2, SERVICE_R2 = 17, 8

-- NPC body is a bit smaller than a tile, centered on that tile.
local NPC_SIZE = 26

local npcs = {
    {
        id = "host",
        col = 10,
        row = 4,
        label = "岩须（主持）",
        hint = "岩须：牌局主持。走到 2 人桌或 6 人桌，按 E 开局。",
    },
    {
        id = "party",
        col = 5,
        row = 11,
        label = "石引（更替）",
        hint = "石引：队伍更替。按 E 打开更换菜单。",
    },
    {
        id = "food",
        col = 15,
        row = 5,
        label = "岩釜（兑换）",
        hint = "岩釜：食物兑换。按 E 打开兑换菜单。",
    },
}

local function tileSize()
    return map.tileSize
end

local function tilePx(col, row)
    local t = tileSize()
    return (col - 1) * t, (row - 1) * t
end

-- Top-left of a body centered on a tile.
local function bodyOnTile(col, row, size)
    local t = tileSize()
    local x = (col - 1) * t + (t - size) / 2
    local y = (row - 1) * t + (t - size) / 2
    return x, y
end

local function rectsOverlap(ax, ay, aw, ah, bx, by, bw, bh)
    return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by
end

local function inTileRect(col, row, c1, r1, c2, r2)
    return col >= c1 and col <= c2 and row >= r1 and row <= r2
end

function bar.isFurnitureTile(col, row)
    for _, tbl in ipairs(TABLES) do
        if inTileRect(col, row, tbl.c1, tbl.r1, tbl.c2, tbl.r2) then
            return true
        end
    end
    return inTileRect(col, row, SLAB_C1, SLAB_R1, SLAB_C2, SLAB_R2)
        or inTileRect(col, row, SERVICE_C1, SERVICE_R1, SERVICE_C2, SERVICE_R2)
end

-- True if a square at (x, y) overlaps a solid table, slab, service block, or NPC.
function bar.blocksRect(x, y, size)
    local t = tileSize()
    local c1 = math.floor(x / t) + 1
    local r1 = math.floor(y / t) + 1
    local c2 = math.floor((x + size - 1) / t) + 1
    local r2 = math.floor((y + size - 1) / t) + 1
    for row = r1, r2 do
        for col = c1, c2 do
            if bar.isFurnitureTile(col, row) then
                return true
            end
        end
    end
    for _, npc in ipairs(npcs) do
        local nx, ny = bodyOnTile(npc.col, npc.row, NPC_SIZE)
        if rectsOverlap(x, y, size, size, nx, ny, NPC_SIZE, NPC_SIZE) then
            return true
        end
    end
    return false
end

local function centerOfTiles(c1, r1, c2, r2)
    local t = tileSize()
    local x = (c1 - 1) * t + (c2 - c1 + 1) * t / 2
    local y = (r1 - 1) * t + (r2 - r1 + 1) * t / 2
    return x, y
end

local function dist2(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

-- Distance from a point to a tile rectangle. Used for the large 6-seat
-- table, because the old center-to-center range missed people standing
-- at a far corner.
local function dist2ToTiles(px, py, c1, r1, c2, r2)
    local t = tileSize()
    local rx1, ry1 = (c1 - 1) * t, (r1 - 1) * t
    local rx2, ry2 = c2 * t, r2 * t
    local qx = math.min(math.max(px, rx1), rx2)
    local qy = math.min(math.max(py, ry1), ry2)
    return dist2(px, py, qx, qy)
end

-- A one-line hint when the player stands next to an NPC or a named area.
-- Range is about one and a half tiles, so walking up to a solid is enough.
function bar.inspectHint(player)
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local range = 80
    local best, bestD

    local function consider(cx, cy, text)
        local d = dist2(px, py, cx, cy)
        if d <= range * range and (not bestD or d < bestD) then
            best, bestD = text, d
        end
    end

    for _, npc in ipairs(npcs) do
        local x, y = bodyOnTile(npc.col, npc.row, NPC_SIZE)
        consider(x + NPC_SIZE / 2, y + NPC_SIZE / 2, npc.hint)
    end
    local tableRange = 56
    for _, tbl in ipairs(TABLES) do
        local d = dist2ToTiles(px, py, tbl.c1, tbl.r1, tbl.c2, tbl.r2)
        if d <= tableRange * tableRange and (not bestD or d < bestD) then
            best, bestD = tbl.hint, d
        end
    end
    local sx, sy = centerOfTiles(SERVICE_C1, SERVICE_R1, SERVICE_C2, SERVICE_R2)
    local work = require("work")
    consider(sx, sy, work.serviceHint())

    local talk = require("talk")
    local pf, pd = talk.nearest(player)
    if pf and pd and pd <= range then
        -- pd is already a straight-line distance; bestD is squared.
        if (not bestD) or (pd * pd < bestD) then
            best, bestD = talk.hint(player), pd * pd
        end
    end

    -- Floor hatch to the night cave (east of the center path).
    local night_cave = require("night_cave")
    local hc1, hr1, hc2, hr2 = night_cave.hatchCols()
    local hd = dist2ToTiles(px, py, hc1, hr1, hc2, hr2)
    if hd <= 56 * 56 and (not bestD or hd < bestD) then
        best, bestD = night_cave.lockHint(), hd
    end

    return best
end

function bar.nearNpc(player, id)
    local npc
    for _, n in ipairs(npcs) do
        if n.id == id then
            npc = n
            break
        end
    end
    if not npc then
        return false
    end
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local x, y = bodyOnTile(npc.col, npc.row, NPC_SIZE)
    return dist2(px, py, x + NPC_SIZE / 2, y + NPC_SIZE / 2) <= 80 * 80
end

-- True when the player is close enough to 岩釜 to open the food shop.
function bar.nearFoodVendor(player)
    return bar.nearNpc(player, "food")
end

function bar.nearHost(player)
    return bar.nearNpc(player, "host")
end

-- Returns the table's maxSeats (2 or 6) when the player is close enough,
-- or nil. If two tables are in range, the closer one wins.
function bar.nearPokerTable(player)
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local range = 56
    local best, bestD
    for _, tbl in ipairs(TABLES) do
        local d = dist2ToTiles(px, py, tbl.c1, tbl.r1, tbl.c2, tbl.r2)
        if d <= range * range and (not bestD or d < bestD) then
            best, bestD = tbl.maxSeats, d
        end
    end
    return best
end

function bar.nearParty(player)
    return bar.nearNpc(player, "party")
end

-- Closest thing that actually answers E: a table, 岩釜, 石引, or a partner.
-- Host and the service block only have hints, so they are left out and
-- will not steal a partner conversation. Returns kind, payload, dist.
-- kind is "table" (payload = maxSeats), "food", "party", or "partner"
-- (payload = the follower).
function bar.actionTarget(player)
    local px = player.x + player.size / 2
    local py = player.y + player.size / 2
    local bestKind, bestPayload, bestD

    local function consider(kind, payload, d2)
        if not bestD or d2 < bestD then
            bestKind, bestPayload, bestD = kind, payload, d2
        end
    end

    local tableRange = 56
    for _, tbl in ipairs(TABLES) do
        local d = dist2ToTiles(px, py, tbl.c1, tbl.r1, tbl.c2, tbl.r2)
        if d <= tableRange * tableRange then
            consider("table", tbl.maxSeats, d)
        end
    end

    for _, id in ipairs({ "food", "party", "host" }) do
        local npc
        for _, n in ipairs(npcs) do
            if n.id == id then
                npc = n
                break
            end
        end
        if npc then
            local x, y = bodyOnTile(npc.col, npc.row, NPC_SIZE)
            local d = dist2(px, py, x + NPC_SIZE / 2, y + NPC_SIZE / 2)
            if d <= 80 * 80 then
                consider(id, nil, d)
            end
        end
    end

    local talk = require("talk")
    local pf, pd = talk.nearest(player)
    if pf and pd and pd <= 80 then
        consider("partner", pf, pd * pd)
    end

    return bestKind, bestPayload, bestD
end

local function box(x, y, w, h)
    love.graphics.rectangle("fill", x, y, w, h)
end

local function labelAt(font, text, x, y)
    if not font then
        return
    end
    love.graphics.setFont(font)
    local tw = font:getWidth(text)
    local th = font:getHeight()
    love.graphics.setColor(0, 0, 0, 0.62)
    box(x - 4, y - 1, tw + 8, th + 2)
    love.graphics.setColor(0.95, 0.92, 0.78)
    love.graphics.print(text, x, y)
end

-- A dark drop-shadow so the NPC pops off the dirt floor.
local function shadow(x, y)
    love.graphics.setColor(0, 0, 0, 0.35)
    box(x + 4, y + 26, 24, 6)
end

-- 岩须: 扇须岩壳 — wide brown shell, ochre beard fan, green felt on the chest.
-- Drawn at 1x in a centered 32x32 box, matching the chosen concept pixel-for-pixel.
local function drawHost(x, y)
    shadow(x, y)
    local function p(px, py, pw, ph)
        box(x + px, y + py, pw, ph)
    end
    -- Body outline, then fill.
    love.graphics.setColor(37 / 255, 31 / 255, 25 / 255)
    p(7, 2, 18, 11)
    p(1, 9, 30, 15)
    p(3, 21, 8, 10)
    p(11, 22, 8, 9)
    p(17, 22, 8, 9)
    p(23, 21, 8, 10)
    love.graphics.setColor(74 / 255, 62 / 255, 50 / 255)
    p(8, 3, 16, 9)
    p(2, 10, 28, 13)
    p(4, 22, 6, 8)
    p(12, 23, 6, 7)
    p(18, 23, 6, 7)
    p(24, 22, 6, 8)
    -- Beard fan: short center and two downward side lobes.
    love.graphics.setColor(108 / 255, 91 / 255, 58 / 255)
    p(9, 10, 14, 7)
    p(1, 11, 10, 7)
    p(0, 15, 9, 9)
    p(21, 11, 10, 7)
    p(23, 15, 9, 9)
    love.graphics.setColor(196 / 255, 166 / 255, 106 / 255)
    p(10, 11, 12, 5)
    p(2, 12, 8, 5)
    p(1, 16, 7, 7)
    p(22, 12, 8, 5)
    p(24, 16, 7, 7)
    -- Boots, green felt, eyes, mouth.
    love.graphics.setColor(31 / 255, 26 / 255, 21 / 255)
    p(4, 28, 6, 3)
    p(12, 28, 6, 3)
    p(18, 28, 6, 3)
    p(24, 28, 6, 3)
    love.graphics.setColor(42 / 255, 106 / 255, 58 / 255)
    p(13, 20, 6, 4)
    love.graphics.setColor(1, 1, 1)
    p(11, 5, 3, 3)
    p(18, 5, 3, 3)
    love.graphics.setColor(26 / 255, 26 / 255, 26 / 255)
    p(12, 6, 2, 2)
    p(19, 6, 2, 2)
    love.graphics.setColor(30 / 255, 25 / 255, 20 / 255)
    p(14, 9, 4, 2)
end

-- 石引: 张开双臂招集 — pale limestone body, arms out and down, five gold roster ticks.
-- Drawn at 1x in a centered 32x32 box, matching the chosen concept pixel-for-pixel.
local function drawParty(x, y)
    shadow(x, y)
    local function p(px, py, pw, ph)
        box(x + px, y + py, pw, ph)
    end
    -- Body outline, then fill. Arm outlines are clipped to the 32x32 box.
    love.graphics.setColor(104 / 255, 96 / 255, 78 / 255)
    p(9, 0, 14, 12)
    p(7, 9, 18, 15)
    p(0, 13, 10, 7)
    p(0, 17, 8, 7)
    p(22, 13, 10, 7)
    p(24, 17, 8, 7)
    p(6, 21, 9, 11)
    p(17, 21, 9, 11)
    love.graphics.setColor(200 / 255, 184 / 255, 150 / 255)
    p(10, 1, 12, 10)
    p(8, 10, 16, 13)
    p(0, 14, 9, 5)
    p(0, 18, 7, 5)
    p(23, 14, 9, 5)
    p(25, 18, 7, 5)
    p(7, 22, 7, 9)
    p(18, 22, 7, 9)
    -- Boots, chest plate, five gold roster ticks, eyes, mouth.
    love.graphics.setColor(110 / 255, 101 / 255, 82 / 255)
    p(8, 29, 7, 3)
    p(17, 29, 7, 3)
    love.graphics.setColor(164 / 255, 151 / 255, 123 / 255)
    p(12, 14, 8, 5)
    love.graphics.setColor(212 / 255, 168 / 255, 42 / 255)
    p(10, 20, 2, 3)
    p(13, 20, 2, 3)
    p(16, 20, 2, 3)
    p(19, 20, 2, 3)
    p(22, 20, 2, 3)
    love.graphics.setColor(1, 1, 1)
    p(12, 4, 3, 3)
    p(18, 4, 3, 3)
    love.graphics.setColor(26 / 255, 26 / 255, 26 / 255)
    p(13, 5, 2, 2)
    p(19, 5, 2, 2)
    love.graphics.setColor(100 / 255, 92 / 255, 75 / 255)
    p(14, 8, 4, 2)
end

-- 岩釜: round amber body and a clear cooking pot (food exchange).
local function drawFood(x, y)
    shadow(x, y)
    love.graphics.setColor(0.70, 0.42, 0.16)
    box(x + 4, y + 12, 24, 16)
    love.graphics.setColor(0.82, 0.54, 0.24)
    box(x + 6, y + 6, 20, 12)
    love.graphics.setColor(0.18, 0.08, 0.04)
    box(x + 10, y + 10, 4, 4)
    box(x + 18, y + 10, 4, 4)
    -- Cooking pot on the head, with a warm glow inside.
    love.graphics.setColor(0.22, 0.20, 0.18)
    box(x + 8, y - 2, 16, 10)
    love.graphics.setColor(0.16, 0.14, 0.12)
    box(x + 6, y - 4, 20, 4)
    box(x + 5, y + 2, 3, 6)
    box(x + 24, y + 2, 3, 6)
    love.graphics.setColor(0.95, 0.45, 0.10)
    box(x + 12, y + 0, 8, 5)
    love.graphics.setColor(0.18, 0.10, 0.06)
    box(x + 6, y + 26, 8, 5)
    box(x + 18, y + 26, 8, 5)
end

local function drawNpc(npc)
    local x, y = bodyOnTile(npc.col, npc.row, 32)
    -- The 32x32 box is only used for drawing; collision uses NPC_SIZE.
    if npc.id == "host" then
        drawHost(x, y)
    elseif npc.id == "party" then
        drawParty(x, y)
    else
        drawFood(x, y)
    end
end

-- A small stone chair drawn on the table's own tiles (not extra solids).
local function chair(cx, cy)
    love.graphics.setColor(0.22, 0.20, 0.18)
    box(cx, cy, 14, 12)
    love.graphics.setColor(0.38, 0.34, 0.30)
    box(cx + 2, cy + 2, 10, 6)
end

-- Smaller 2x2 table, two chairs facing each other.
local function drawTwoSeatTable()
    local tbl = TABLES[2]
    local x, y = tilePx(tbl.c1, tbl.r1)
    love.graphics.setColor(0.18, 0.16, 0.15)
    box(x, y + 6, 80, 68)
    love.graphics.setColor(0.32, 0.30, 0.28)
    box(x + 6, y + 12, 68, 56)
    love.graphics.setColor(0.08, 0.22, 0.12)
    box(x + 18, y + 16, 44, 48)
    box(x + 12, y + 22, 56, 36)
    love.graphics.setColor(0.12, 0.36, 0.18)
    box(x + 20, y + 20, 40, 40)
    -- Two chairs, north and south.
    chair(x + 33, y + 4)
    chair(x + 33, y + 64)
    -- Two cards in the middle.
    love.graphics.setColor(0.96, 0.94, 0.86)
    box(x + 24, y + 30, 12, 16)
    box(x + 44, y + 30, 12, 16)
    love.graphics.setColor(0.75, 0.12, 0.12)
    box(x + 27, y + 34, 6, 6)
    love.graphics.setColor(0.12, 0.12, 0.14)
    box(x + 47, y + 34, 6, 6)
end

-- Larger 3x2 table, six chairs around the rim.
local function drawSixSeatTable()
    local tbl = TABLES[1]
    local x, y = tilePx(tbl.c1, tbl.r1)
    love.graphics.setColor(0.18, 0.16, 0.15)
    box(x, y + 2, 120, 76)
    love.graphics.setColor(0.32, 0.30, 0.28)
    box(x + 4, y + 6, 112, 68)
    love.graphics.setColor(0.08, 0.22, 0.12)
    box(x + 20, y + 10, 80, 60)
    box(x + 10, y + 18, 100, 44)
    love.graphics.setColor(0.12, 0.36, 0.18)
    box(x + 24, y + 16, 72, 48)
    box(x + 16, y + 22, 88, 36)
    -- Six chairs: two north, two south, one west, one east.
    chair(x + 28, y + 2)
    chair(x + 78, y + 2)
    chair(x + 28, y + 66)
    chair(x + 78, y + 66)
    chair(x + 2, y + 34)
    chair(x + 104, y + 34)
    -- Three cards and a couple of tokens.
    love.graphics.setColor(0.96, 0.94, 0.86)
    box(x + 30, y + 28, 14, 18)
    box(x + 52, y + 24, 14, 18)
    box(x + 74, y + 28, 14, 18)
    love.graphics.setColor(0.75, 0.12, 0.12)
    box(x + 33, y + 32, 8, 8)
    love.graphics.setColor(0.12, 0.12, 0.14)
    box(x + 55, y + 28, 8, 8)
    love.graphics.setColor(0.75, 0.12, 0.12)
    box(x + 77, y + 32, 8, 8)
    love.graphics.setColor(0.70, 0.55, 0.22)
    box(x + 40, y + 50, 10, 10)
    box(x + 70, y + 52, 10, 10)
end

local function drawServingSlab()
    local x, y = tilePx(SLAB_C1, SLAB_R1)
    local w = (SLAB_C2 - SLAB_C1 + 1) * tileSize()
    -- A raised stone serving counter against the north wall.
    love.graphics.setColor(0.20, 0.17, 0.15)
    box(x, y + 4, w, 36)
    love.graphics.setColor(0.40, 0.34, 0.28)
    box(x + 4, y + 6, w - 8, 16)
    love.graphics.setColor(0.32, 0.26, 0.22)
    box(x + 4, y + 22, w - 8, 16)
    -- Stone bowls with a little stew glow.
    love.graphics.setColor(0.22, 0.18, 0.14)
    box(x + 14, y + 16, 18, 14)
    box(x + 50, y + 14, 20, 16)
    box(x + 90, y + 16, 18, 14)
    love.graphics.setColor(0.85, 0.40, 0.10)
    box(x + 18, y + 20, 10, 6)
    box(x + 56, y + 18, 10, 6)
    box(x + 94, y + 20, 10, 6)
end

local function drawServiceArea()
    local x, y = tilePx(SERVICE_C1, SERVICE_R1)
    local t = tileSize()
    local w = (SERVICE_C2 - SERVICE_C1 + 1) * t
    local h = (SERVICE_R2 - SERVICE_R1 + 1) * t
    -- Recessed stone work benches along the east wall.
    love.graphics.setColor(0.18, 0.16, 0.16)
    box(x, y, w, h)
    love.graphics.setColor(0.30, 0.26, 0.22)
    box(x + 6, y + 10, w - 12, 28)
    box(x + 6, y + 46, w - 12, 26)
    love.graphics.setColor(0.38, 0.32, 0.26)
    box(x + 10, y + 12, w - 20, 10)
    -- A dim ember and a couple of blocky tools.
    love.graphics.setColor(0.70, 0.28, 0.08)
    box(x + 18, y + 52, 12, 10)
    love.graphics.setColor(0.90, 0.55, 0.15)
    box(x + 21, y + 54, 6, 5)
    love.graphics.setColor(0.45, 0.44, 0.42)
    box(x + 48, y + 54, 16, 5)
    box(x + 80, y + 50, 6, 16)
end

-- Warm cave-wall embers (visual only, not solid).
local function drawEmbers()
    local function ember(col, row)
        local x, y = tilePx(col, row)
        love.graphics.setColor(0.55, 0.22, 0.08, 0.55)
        box(x + 12, y + 8, 16, 10)
        love.graphics.setColor(0.90, 0.55, 0.15, 0.70)
        box(x + 16, y + 10, 8, 6)
    end
    ember(10, 3)
    ember(4, 7)
    ember(18, 6)
end

function bar.draw(font)
    drawEmbers()
    drawSixSeatTable()
    drawTwoSeatTable()
    drawServingSlab()
    drawServiceArea()
    require("night_cave").drawTavernHatch(font)

    for _, npc in ipairs(npcs) do
        drawNpc(npc)
    end

    -- Labels last so they stay readable on top of the furniture.
    local t = tileSize()
    for _, tbl in ipairs(TABLES) do
        local px, py = tilePx(tbl.c1, tbl.r1)
        local tw = (tbl.c2 - tbl.c1 + 1) * t
        if font then
            local lw = font:getWidth(tbl.label)
            labelAt(font, tbl.label, px + (tw - lw) / 2, py + (tbl.r2 - tbl.r1 + 1) * t + 2)
        end
    end

    local sx, sy = tilePx(SERVICE_C1, SERVICE_R1)
    local sw = (SERVICE_C2 - SERVICE_C1 + 1) * t
    if font then
        local tw = font:getWidth("服务区")
        labelAt(font, "服务区", sx + (sw - tw) / 2, sy + 24)
    end

    for _, npc in ipairs(npcs) do
        local x, y = bodyOnTile(npc.col, npc.row, 32)
        if font then
            local tw = font:getWidth(npc.label)
            labelAt(font, npc.label, x + 16 - tw / 2, y - 24)
        end
    end
end

return bar
