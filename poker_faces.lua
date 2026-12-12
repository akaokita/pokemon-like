-- Card-face art only. Suit glyphs, pip layouts, and four face beasts.
-- These beasts appear on J / Q / K / A and are not catchable partners.

local eval = require("poker_eval")

local faces = {}

local function box(x, y, w, h)
    love.graphics.rectangle("fill", x, y, w, h)
end

-- 8x8 suit glyphs, drawn in the caller's color.
-- size must be a multiple of 8 (8 on the table, 16 in the close-up gallery).
-- flip turns the glyph upside down for lower pips.
function faces.drawSuit(x, y, suit, size, flip)
    size = size or 8
    local s = size / 8
    local function p(u, v, w, h)
        local yy = flip and (8 - v - h) or v
        box(x + u * s, y + yy * s, w * s, h * s)
    end
    if suit == 1 then
        -- Spade: point-up heart with a stem.
        p(3, 0, 2, 1)
        p(2, 1, 4, 1)
        p(1, 2, 6, 1)
        p(0, 3, 8, 2)
        p(1, 5, 6, 1)
        p(3, 6, 2, 1)
        p(2, 7, 4, 1)
    elseif suit == 2 then
        -- Heart: classic stepped heart.
        p(1, 0, 2, 1)
        p(5, 0, 2, 1)
        p(0, 1, 4, 2)
        p(4, 1, 4, 2)
        p(0, 3, 8, 2)
        p(1, 5, 6, 1)
        p(2, 6, 4, 1)
        p(3, 7, 2, 1)
    elseif suit == 3 then
        -- Club: three leaves plus a stem.
        p(3, 0, 2, 1)
        p(2, 1, 4, 2)
        p(3, 3, 2, 1)
        p(0, 3, 3, 1)
        p(0, 4, 4, 2)
        p(1, 6, 2, 1)
        p(5, 3, 3, 1)
        p(4, 4, 4, 2)
        p(5, 6, 2, 1)
        p(3, 3, 2, 3)
        p(3, 6, 2, 1)
        p(2, 7, 4, 1)
    else
        -- Diamond: stepped rhombus.
        p(3, 0, 2, 1)
        p(2, 1, 4, 1)
        p(1, 2, 6, 1)
        p(0, 3, 8, 2)
        p(1, 5, 6, 1)
        p(2, 6, 4, 1)
        p(3, 7, 2, 1)
    end
end

local function suitInk(suit)
    if eval.SUIT_RED[suit] then
        return 0.78, 0.12, 0.12
    end
    return 0.10, 0.10, 0.12
end

-- Traditional pip layouts for ranks 2-10, in a 52x72 card.
local function drawPips(x, y, rank, suit, s)
    local function pip(px, py, flip)
        faces.drawSuit(x + px * s, y + py * s, suit, 8 * s, flip)
    end
    local L, C, R = 8, 22, 36
    local r1, r2, r3, r4, r5 = 18, 30, 36, 42, 54
    love.graphics.setColor(suitInk(suit))
    if rank == 2 then
        pip(C, r1, false)
        pip(C, r5, true)
    elseif rank == 3 then
        pip(C, r1, false)
        pip(C, r3, false)
        pip(C, r5, true)
    elseif rank == 4 then
        pip(L, r1, false)
        pip(R, r1, false)
        pip(L, r5, true)
        pip(R, r5, true)
    elseif rank == 5 then
        pip(L, r1, false)
        pip(R, r1, false)
        pip(C, r3, false)
        pip(L, r5, true)
        pip(R, r5, true)
    elseif rank == 6 then
        pip(L, r1, false)
        pip(R, r1, false)
        pip(L, r3, false)
        pip(R, r3, false)
        pip(L, r5, true)
        pip(R, r5, true)
    elseif rank == 7 then
        pip(L, r1, false)
        pip(R, r1, false)
        pip(C, 26, false)
        pip(L, r3, false)
        pip(R, r3, false)
        pip(L, r5, true)
        pip(R, r5, true)
    elseif rank == 8 then
        pip(L, r1, false)
        pip(R, r1, false)
        pip(L, r2, false)
        pip(R, r2, false)
        pip(L, r4, true)
        pip(R, r4, true)
        pip(L, r5, true)
        pip(R, r5, true)
    elseif rank == 9 then
        pip(L, r1, false)
        pip(R, r1, false)
        pip(L, r2, false)
        pip(R, r2, false)
        pip(C, r3, false)
        pip(L, r4, true)
        pip(R, r4, true)
        pip(L, r5, true)
        pip(R, r5, true)
    else
        -- 10
        pip(L, r1, false)
        pip(R, r1, false)
        pip(C, 24, false)
        pip(L, r2, false)
        pip(R, r2, false)
        pip(L, r4, true)
        pip(R, r4, true)
        pip(C, 48, true)
        pip(L, r5, true)
        pip(R, r5, true)
    end
end

-- Shared painter. ox, oy are the top-left of the beast box;
-- s is an integer scale (1 on the table, 2 in the gallery).
-- J / Q / A use a 40x52 box (same pixels as the chosen concept art).
-- K 峰冕 stays in its original 32x40 box.
local function painter(ox, oy, s)
    local function col(r, g, b)
        love.graphics.setColor(r, g, b)
    end
    local function p(px, py, pw, ph)
        box(ox + px * s, oy + py * s, pw * s, ph * s)
    end
    return col, p
end

local function rgb(r, g, b)
    return r / 255, g / 255, b / 255
end

-- J 镰峙: triangular-headed upright mantid, thin scythes at the sides.
-- Pixels match concept 方案 5. Palette is the same for all suits.
local function drawLianzhi(ox, oy, s)
    local col, p = painter(ox, oy, s)
    local ir, ig, ib = rgb(16, 16, 32)
    local br, bg, bb = rgb(56, 60, 100)
    local pr, pg, pb = rgb(200, 204, 220)
    local dr, dg, db = rgb(32, 32, 56)
    local ar, ag, ab = rgb(210, 174, 56)
    col(ir, ig, ib)
    p(16, 0, 8, 5)
    p(12, 4, 16, 6)
    p(8, 9, 24, 12)
    col(br, bg, bb)
    p(17, 1, 6, 4)
    p(13, 5, 14, 5)
    p(9, 10, 22, 10)
    col(pr, pg, pb)
    p(14, 12, 12, 6)
    p(10, 13, 5, 5)
    p(25, 13, 5, 5)
    col(ar, ag, ab)
    p(11, 14, 3, 3)
    p(26, 14, 3, 3)
    col(ir, ig, ib)
    p(12, 15, 2, 2)
    p(27, 15, 2, 2)
    col(dr, dg, db)
    p(18, 17, 4, 2)
    -- thorax
    col(ir, ig, ib)
    p(13, 20, 14, 16)
    col(br, bg, bb)
    p(14, 21, 12, 14)
    col(pr, pg, pb)
    p(16, 24, 8, 8)
    -- thin scythes folded along the sides
    col(ir, ig, ib)
    p(4, 14, 9, 8)
    p(27, 14, 9, 8)
    col(br, bg, bb)
    p(5, 15, 7, 6)
    p(28, 15, 7, 6)
    col(ir, ig, ib)
    p(0, 18, 6, 22)
    p(34, 18, 6, 22)
    col(br, bg, bb)
    p(1, 19, 4, 20)
    p(35, 19, 4, 20)
    col(pr, pg, pb)
    p(0, 20, 2, 16)
    p(38, 20, 2, 16)
    col(ar, ag, ab)
    p(0, 20, 2, 3)
    p(38, 20, 2, 3)
    col(dr, dg, db)
    p(4, 22, 2, 14)
    p(34, 22, 2, 14)
    -- two stance legs
    col(ir, ig, ib)
    p(8, 36, 10, 16)
    p(22, 36, 10, 16)
    col(br, bg, bb)
    p(9, 37, 8, 12)
    p(23, 37, 8, 12)
    col(pr, pg, pb)
    p(9, 44, 8, 4)
    p(23, 44, 8, 4)
    col(dr, dg, db)
    p(8, 48, 10, 4)
    p(22, 48, 10, 4)
end

-- Q 灯葵: sturdy quadruped with a petal ruff around the neck.
-- Pixels match concept 方案 3.
local function drawDengkui(ox, oy, s)
    local col, p = painter(ox, oy, s)
    local ir, ig, ib = rgb(40, 20, 32)
    local br, bg, bb = rgb(120, 80, 112)
    local pr, pg, pb = rgb(232, 214, 220)
    local dr, dg, db = rgb(72, 40, 60)
    local ar, ag, ab = rgb(200, 96, 88)
    -- ruff petals
    col(ir, ig, ib)
    p(8, 0, 24, 8)
    p(0, 6, 12, 18)
    p(28, 6, 12, 18)
    p(4, 4, 10, 8)
    p(26, 4, 10, 8)
    col(pr, pg, pb)
    p(9, 1, 22, 6)
    p(1, 7, 10, 16)
    p(29, 7, 10, 16)
    p(5, 5, 8, 6)
    p(27, 5, 8, 6)
    col(dr, dg, db)
    p(10, 3, 6, 2)
    p(20, 3, 6, 2)
    col(ar, ag, ab)
    p(12, 2, 3, 3)
    p(22, 2, 3, 3)
    p(3, 12, 3, 3)
    p(34, 12, 3, 3)
    -- horn buds and head
    col(ir, ig, ib)
    p(12, 6, 6, 6)
    p(22, 6, 6, 6)
    col(dr, dg, db)
    p(13, 7, 4, 4)
    p(23, 7, 4, 4)
    col(ir, ig, ib)
    p(12, 10, 16, 14)
    col(br, bg, bb)
    p(13, 11, 14, 12)
    col(pr, pg, pb)
    p(15, 14, 10, 7)
    p(16, 14, 4, 4)
    p(22, 14, 4, 4)
    col(ir, ig, ib)
    p(18, 15, 2, 2)
    p(24, 15, 2, 2)
    col(ar, ag, ab)
    p(19, 19, 3, 2)
    -- body and tail
    col(ir, ig, ib)
    p(8, 24, 24, 16)
    col(br, bg, bb)
    p(9, 25, 22, 14)
    col(pr, pg, pb)
    p(14, 27, 12, 8)
    col(ir, ig, ib)
    p(32, 30, 8, 10)
    col(br, bg, bb)
    p(33, 31, 6, 8)
    col(pr, pg, pb)
    p(33, 34, 5, 3)
    -- four legs
    for _, x in ipairs({ 8, 16, 23, 30 }) do
        col(ir, ig, ib)
        p(x, 38, 7, 14)
        col(br, bg, bb)
        p(x + 1, 39, 5, 10)
        col(pr, pg, pb)
        p(x + 1, 46, 5, 3)
        col(dr, dg, db)
        p(x, 49, 7, 3)
    end
end

-- K 峰冕: three separate peaks, broad torso, hanging arms and thick legs.
-- Shape and placement are unchanged.
local function drawFengmian(ox, oy, s, red)
    local col, p = painter(ox, oy, s)
    local ink  = red and {0.12, 0.08, 0.08} or {0.12, 0.11, 0.10}
    local body = red and {0.40, 0.28, 0.26} or {0.32, 0.30, 0.28}
    local pale = red and {0.72, 0.58, 0.50} or {0.52, 0.50, 0.46}
    local dark = red and {0.20, 0.12, 0.12} or {0.16, 0.15, 0.14}
    local acc  = red and {0.78, 0.12, 0.12} or {0.85, 0.58, 0.18}

    col(ink[1], ink[2], ink[3])
    p(3, 2, 8, 11)
    p(12, 0, 8, 13)
    p(21, 2, 8, 11)
    col(dark[1], dark[2], dark[3])
    p(5, 3, 5, 8)
    p(14, 1, 5, 10)
    p(23, 3, 5, 8)
    col(body[1], body[2], body[3])
    p(6, 5, 4, 7)
    p(15, 3, 4, 9)
    p(24, 5, 4, 7)
    col(acc[1], acc[2], acc[3])
    p(7, 0, 2, 4)
    p(16, 0, 2, 3)
    p(25, 0, 2, 4)

    col(ink[1], ink[2], ink[3])
    p(5, 11, 22, 11)
    col(body[1], body[2], body[3])
    p(6, 12, 20, 9)
    col(dark[1], dark[2], dark[3])
    p(7, 13, 18, 3)
    col(acc[1], acc[2], acc[3])
    p(8, 17, 4, 3)
    p(20, 17, 4, 3)
    col(ink[1], ink[2], ink[3])
    p(10, 18, 2, 2)
    p(22, 18, 2, 2)
    col(pale[1], pale[2], pale[3])
    p(12, 19, 8, 3)
    col(dark[1], dark[2], dark[3])
    p(10, 21, 4, 3)
    p(18, 21, 4, 3)

    col(ink[1], ink[2], ink[3])
    p(7, 22, 18, 11)
    col(body[1], body[2], body[3])
    p(8, 23, 16, 9)
    col(acc[1], acc[2], acc[3])
    p(10, 23, 12, 3)
    col(pale[1], pale[2], pale[3])
    p(11, 27, 10, 4)

    col(ink[1], ink[2], ink[3])
    p(0, 21, 7, 16)
    p(25, 21, 7, 16)
    col(body[1], body[2], body[3])
    p(1, 22, 5, 11)
    p(26, 22, 5, 11)
    col(dark[1], dark[2], dark[3])
    p(0, 33, 7, 4)
    p(25, 33, 7, 4)

    col(ink[1], ink[2], ink[3])
    p(7, 31, 7, 9)
    p(18, 31, 7, 9)
    col(body[1], body[2], body[3])
    p(8, 32, 5, 6)
    p(19, 32, 5, 6)
    col(dark[1], dark[2], dark[3])
    p(7, 37, 7, 3)
    p(18, 37, 7, 3)
end

-- A 岳猊: front-facing cave lion, layered mane, four legs, tail raised.
-- Pixels match concept 方案 4.
local function drawYueni(ox, oy, s)
    local col, p = painter(ox, oy, s)
    local ir, ig, ib = rgb(32, 20, 14)
    local br, bg, bb = rgb(120, 84, 56)
    local pr, pg, pb = rgb(220, 200, 160)
    local dr, dg, db = rgb(64, 40, 28)
    local ar, ag, ab = rgb(200, 160, 64)
    -- mane
    col(ir, ig, ib)
    p(8, 0, 24, 8)
    p(0, 4, 12, 18)
    p(28, 4, 12, 18)
    p(2, 20, 8, 8)
    p(30, 20, 8, 8)
    col(br, bg, bb)
    p(9, 1, 22, 6)
    p(1, 5, 10, 16)
    p(29, 5, 10, 16)
    p(3, 21, 6, 6)
    p(31, 21, 6, 6)
    col(pr, pg, pb)
    p(10, 0, 6, 3)
    p(20, 0, 6, 3)
    p(1, 5, 6, 3)
    p(33, 5, 6, 3)
    p(2, 14, 5, 3)
    p(33, 14, 5, 3)
    -- face
    col(ir, ig, ib)
    p(12, 8, 16, 16)
    col(br, bg, bb)
    p(13, 9, 14, 14)
    col(ar, ag, ab)
    p(14, 10, 12, 3)
    col(pr, pg, pb)
    p(16, 16, 10, 7)
    p(14, 13, 4, 4)
    p(22, 13, 4, 4)
    col(ir, ig, ib)
    p(16, 14, 2, 2)
    p(24, 14, 2, 2)
    col(dr, dg, db)
    p(19, 17, 3, 3)
    col(ir, ig, ib)
    p(18, 20, 6, 2)
    -- body
    col(ir, ig, ib)
    p(10, 24, 20, 14)
    col(br, bg, bb)
    p(11, 25, 18, 12)
    col(pr, pg, pb)
    p(14, 26, 12, 8)
    -- four legs
    col(ir, ig, ib)
    p(4, 36, 10, 16)
    p(26, 36, 10, 16)
    col(br, bg, bb)
    p(5, 37, 8, 12)
    p(27, 37, 8, 12)
    col(pr, pg, pb)
    p(5, 45, 8, 4)
    p(27, 45, 8, 4)
    col(dr, dg, db)
    p(4, 49, 10, 3)
    p(26, 49, 10, 3)
    col(ir, ig, ib)
    p(14, 38, 6, 14)
    p(20, 38, 6, 14)
    col(br, bg, bb)
    p(15, 39, 4, 10)
    p(21, 39, 4, 10)
    col(dr, dg, db)
    p(14, 49, 6, 3)
    p(20, 49, 6, 3)
    -- tail
    col(ir, ig, ib)
    p(32, 26, 8, 16)
    col(br, bg, bb)
    p(33, 27, 6, 14)
    col(ir, ig, ib)
    p(32, 20, 8, 8)
    col(pr, pg, pb)
    p(33, 21, 6, 6)
    col(ar, ag, ab)
    p(34, 22, 3, 3)
end

function faces.drawBeast(x, y, rank, suit, scale)
    local s = scale or 1
    if rank == 11 then
        drawLianzhi(x, y, s)
    elseif rank == 12 then
        drawDengkui(x, y, s)
    elseif rank == 13 then
        drawFengmian(x, y, s, eval.SUIT_RED[suit])
    else
        drawYueni(x, y, s)
    end
end

-- Pale suit-tinted decoration colors. Hearts / diamonds are dusty red;
-- spades / clubs are dusty grey-cyan. Kept light so they do not fight
-- the rank, suit glyph, or the beast.
local function decoInk(suit)
    if eval.SUIT_RED[suit] then
        return 0.82, 0.52, 0.50
    end
    return 0.58, 0.64, 0.68
end

local function decoPale(suit)
    if eval.SUIT_RED[suit] then
        return 0.93, 0.86, 0.82
    end
    return 0.88, 0.90, 0.90
end

-- 1px filled bars, not a stroke line.
local function frameBars(x, y, w, h, t)
    box(x, y, w, t)
    box(x, y + h - t, w, t)
    box(x, y, t, h)
    box(x + w - t, y, t, h)
end

-- Small stepped diamond, used on the back and as a quiet court motif.
local function diamondAt(x, y, s)
    box(x + 3 * s, y, 2 * s, 1 * s)
    box(x + 2 * s, y + 1 * s, 4 * s, 1 * s)
    box(x + 1 * s, y + 2 * s, 6 * s, 1 * s)
    box(x, y + 3 * s, 8 * s, 2 * s)
    box(x + 1 * s, y + 5 * s, 6 * s, 1 * s)
    box(x + 2 * s, y + 6 * s, 4 * s, 1 * s)
    box(x + 3 * s, y + 7 * s, 2 * s, 1 * s)
end

-- Corner flourish: a short L-bracket and a tiny 4px diamond, pointing inward.
-- sx, sy are +1 or -1 (from the outer corner toward the card center).
local function cornerFlourish(cx, cy, s, sx, sy, r, g, b)
    love.graphics.setColor(r, g, b)
    local arm = 7
    -- L arms
    if sx > 0 then
        box(cx, cy, arm * s, s)
    else
        box(cx - (arm - 1) * s, cy, arm * s, s)
    end
    if sy > 0 then
        box(cx, cy, s, arm * s)
    else
        box(cx, cy - (arm - 1) * s, s, arm * s)
    end
    -- tiny diamond just inside the corner
    local dx = cx + sx * 3 * s
    local dy = cy + sy * 3 * s
    box(dx, dy - s, s, 3 * s)
    box(dx - s, dy, 3 * s, s)
end

-- Quiet court-card pattern, drawn before the beast so it sits behind.
local function drawCourtPattern(x, y, s, suit)
    local pr, pg, pb = decoPale(suit)
    local ir, ig, ib = decoInk(suit)
    -- Soft portrait panel with 1px inset corners.
    love.graphics.setColor(pr, pg, pb)
    box(x + 6 * s, y + 16 * s, 40 * s, 52 * s)
    love.graphics.setColor(0.96, 0.94, 0.88)
    box(x + 6 * s, y + 16 * s, s, s)
    box(x + 45 * s, y + 16 * s, s, s)
    box(x + 6 * s, y + 67 * s, s, s)
    box(x + 45 * s, y + 67 * s, s, s)
    -- Symmetric sprigs left and right, mid-height, mostly in the side margins.
    love.graphics.setColor(ir, ig, ib)
    local function sprig(px, flip)
        local function b(u, v, w, h)
            local xx = flip and (px - (u + w - 1) * s) or (px + u * s)
            box(xx, y + v * s, w * s, h * s)
        end
        -- stem
        b(0, 28, 2, 16)
        -- two small leaves
        b(1, 30, 3, 2)
        b(1, 38, 3, 2)
        b(0, 26, 2, 2)
        b(0, 44, 2, 2)
    end
    sprig(x + 5 * s, false)
    sprig(x + 46 * s, true)
    -- Small diamonds at top-center and bottom-center, away from the index.
    diamondAt(x + 22 * s, y + 13 * s, s)
    diamondAt(x + 22 * s, y + 62 * s, s)
end

function faces.drawBack(x, y, w, h, scale)
    local s = scale or 1
    love.graphics.setColor(0.28, 0.12, 0.16)
    box(x, y, w, h)
    love.graphics.setColor(0.50, 0.18, 0.24)
    box(x + 3 * s, y + 3 * s, w - 6 * s, h - 6 * s)
    -- Double inner frame, filled bars.
    love.graphics.setColor(0.38, 0.12, 0.16)
    frameBars(x + 3 * s, y + 3 * s, w - 6 * s, h - 6 * s, 2 * s)
    love.graphics.setColor(0.62, 0.24, 0.28)
    frameBars(x + 6 * s, y + 6 * s, w - 12 * s, h - 12 * s, s)
    -- Quiet lattice: center diamond and four smaller ones.
    local cx, cy = x + 22 * s, y + 30 * s
    love.graphics.setColor(0.62, 0.24, 0.28)
    diamondAt(x + 10 * s, y + 18 * s, s)
    diamondAt(x + 34 * s, y + 18 * s, s)
    diamondAt(x + 10 * s, y + 46 * s, s)
    diamondAt(x + 34 * s, y + 46 * s, s)
    love.graphics.setColor(0.70, 0.30, 0.32)
    diamondAt(cx, cy, s)
    love.graphics.setColor(0.78, 0.40, 0.35)
    box(cx + 3 * s, cy + 2 * s, 2 * s, 4 * s)
    box(cx + 2 * s, cy + 3 * s, 4 * s, 2 * s)
end

function faces.drawCard(x, y, card, faceDown, font, scale)
    local s = scale or 1
    local w, h = 52 * s, 72 * s
    if faceDown or not card then
        faces.drawBack(x, y, w, h, s)
        return
    end

    love.graphics.setColor(0.22, 0.18, 0.14)
    box(x - s, y - s, w + 2 * s, h + 2 * s)
    love.graphics.setColor(0.96, 0.94, 0.88)
    box(x, y, w, h)
    love.graphics.setColor(0.22, 0.18, 0.14)
    box(x, y, s, s)
    box(x + w - s, y, s, s)
    box(x, y + h - s, s, s)
    box(x + w - s, y + h - s, s, s)

    -- Pale double inner frame (poker-style), then quiet corner flourishes.
    local ir, ig, ib = decoInk(card.suit)
    love.graphics.setColor(ir, ig, ib)
    frameBars(x + 2 * s, y + 2 * s, w - 4 * s, h - 4 * s, s)
    frameBars(x + 4 * s, y + 4 * s, w - 8 * s, h - 8 * s, s)
    -- Skip the top-left corner so the rank and suit stay clear.
    cornerFlourish(x + (w - 5 * s), y + 4 * s, s, -1, 1, ir, ig, ib)
    cornerFlourish(x + 4 * s, y + (h - 5 * s), s, 1, -1, ir, ig, ib)
    cornerFlourish(x + (w - 5 * s), y + (h - 5 * s), s, -1, -1, ir, ig, ib)

    if card.rank >= 11 then
        drawCourtPattern(x, y, s, card.suit)
        -- J / Q / A sit in the 40x52 concept box; K stays in its 32x40 slot.
        if card.rank == 13 then
            faces.drawBeast(x + 10 * s, y + 20 * s, card.rank, card.suit, s)
        else
            faces.drawBeast(x + 6 * s, y + 16 * s, card.rank, card.suit, s)
        end
    else
        drawPips(x, y, card.rank, card.suit, s)
    end

    -- Rank and suit last, so the index always sits on top of any frame.
    local r, g, b = suitInk(card.suit)
    if font then
        love.graphics.setFont(font)
    end
    love.graphics.setColor(r, g, b)
    local label = eval.rankName(card.rank)
    love.graphics.print(label, x + 3 * s, y + 1 * s)
    local lw = font and font:getWidth(label) or (8 * s)
    faces.drawSuit(x + 3 * s + lw + s, y + 4 * s, card.suit, 8 * s, false)
end

-- Test-only close-up sheet. Not shown in normal play.
function faces.drawGallery(fonts)
    love.graphics.setColor(0.10, 0.09, 0.08)
    box(0, 0, 800, 600)

    local small = fonts and fonts.small
    local medium = fonts and fonts.medium
    local function card(x, y, rank, suit, sc, font)
        faces.drawCard(x, y, { rank = rank, suit = suit }, false, font, sc)
    end

    local font2 = medium or small
    local y1 = 28
    local gap = 20
    local w2 = 104
    local x0 = (800 - 4 * w2 - 3 * gap) / 2
    card(x0, y1, 2, 1, 2, font2)
    card(x0 + w2 + gap, y1, 5, 2, 2, font2)
    card(x0 + 2 * (w2 + gap), y1, 8, 3, 2, font2)
    card(x0 + 3 * (w2 + gap), y1, 10, 4, 2, font2)

    local y2 = 220
    card(x0, y2, 11, 1, 2, font2)
    card(x0 + w2 + gap, y2, 12, 2, 2, font2)
    card(x0 + 2 * (w2 + gap), y2, 13, 3, 2, font2)
    card(x0 + 3 * (w2 + gap), y2, 14, 4, 2, font2)

    if small then
        love.graphics.setFont(small)
    end
    love.graphics.setColor(0.80, 0.78, 0.70)
    love.graphics.print("2 黑桃    5 红心    8 梅花    10 方片", x0, y1 + 148)
    love.graphics.print("J 镰峙    Q 灯葵    K 峰冕    A 岳猊", x0, y2 + 148)

    local y3 = 500
    love.graphics.print("桌面尺寸", 40, y3 - 20)
    local row = {
        { 3, 3 }, { 12, 2 }, { 9, 4 }, { 11, 1 }, { 7, 2 }, { 13, 3 }, { 14, 4 },
    }
    for i, c in ipairs(row) do
        card(40 + (i - 1) * 62, y3, c[1], c[2], 1, small)
    end
    faces.drawCard(40 + 7 * 62, y3, nil, true, small, 1)
end

return faces
