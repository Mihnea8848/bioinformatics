local ui = require("ui")
local markov = require("Exercise1")
local text, fit, rule, inside, heading = ui.text, ui.fit, ui.rule, ui.inside, ui.heading
local commas, plural = ui.commas, ui.plural
local fonts = ui.fonts
local INK, GREY, RULE, SHADE, ERROR = ui.INK, ui.GREY, ui.RULE, ui.SHADE, ui.ERROR
local SELECTION, HIGHLIGHT = ui.SELECTION, ui.HIGHLIGHT

local BASES = markov.BASES
local BASE_COLORS = {
    { 0.00, 0.62, 0.45 }, { 0.00, 0.45, 0.70 }, { 0.90, 0.62, 0.00 }, { 0.84, 0.37, 0.00 },
}
local PLUS, MINUS = { 0.00, 0.45, 0.70 }, { 0.84, 0.25, 0.15 }
local NEGATIVE, ZERO, POSITIVE = { 0.84, 0.25, 0.15 }, { 0.97, 0.97, 0.97 }, { 0.00, 0.45, 0.70 }
local DEFAULT_TARGET = "/../Laboratory 3/GCF_002194405.1_ViralProj390412_genomic.fna"
local MAX_MODEL, MIN_SPAN = 400, 20

local fields = { { label = "M1 (+)", value = markov.S1 }, { label = "M2 (-)", value = markov.S2 } }
local window, threshold = markov.WINDOW, 6
local target = { name = "No sequence", dna = "" }
local plus, minus, L, scores, counts, hits = nil, nil, nil, {}, { 0, 0, 0, 0 }, {}
local lo, hi = -1, 1
local view = { 1, 2 }
local focused, message, selected, drag = nil, nil, nil, nil
local letters = {}
local showCounts = false

local function f3(v)
    return string.format("%.3f", v == 0 and 0 or v)
end

local function mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function randomDNA(length, gc)
    local bases = {}
    for i = 1, length do
        local strong = math.random() < gc
        bases[i] = strong and (math.random() < 0.5 and "C" or "G") or (math.random() < 0.5 and "A" or "T")
    end
    return table.concat(bases)
end

local function findHits()
    hits = {}
    local current
    for i, score in ipairs(scores) do
        if score >= threshold then
            if current and i == current.last + 1 then
                current.last = i
                if score > scores[current.best] then current.best = i end
            else
                current = { first = i, last = i, best = i }
                hits[#hits + 1] = current
            end
        end
    end
end

local function rescan()
    scores = #target.dna >= window and markov.scan(target.dna, L, window) or {}
    lo, hi = 0, 0
    for _, s in ipairs(scores) do lo, hi = math.min(lo, s), math.max(hi, s) end
    local m = math.max(-lo, hi, threshold, 1)
    lo, hi = -m, m
    if selected and selected > #scores then selected = nil end
    findHits()
end

local function rebuild()
    plus, minus = markov.model(fields[1].value), markov.model(fields[2].value)
    L = markov.llm(plus, minus)
    rescan()
end

local function setTarget(name, dna)
    target = { name = name, dna = dna }
    counts = markov.frequencies(dna)
    view = { 1, math.max(#dna + 1, 2) }
    selected = nil
    rescan()
end

local function loadTarget(path)
    local ok, name, dna = pcall(markov.readFasta, path)
    local bundled = path:match("[^/\\]+$")
    if not ok and love.filesystem.getInfo(bundled) then
        ok, name, dna = pcall(markov.readFasta, bundled, love.filesystem.lines)
    end
    if not ok or not dna or #dna == 0 then
        message = "No DNA sequence in " .. path:match("[^/\\]+$")
        return
    end
    message = nil
    setTarget(name, dna)
end

local function makeLetters()
    local font = love.graphics.newFont(160)
    for k, base in ipairs(BASES) do
        local canvas = love.graphics.newCanvas(200, 220)
        love.graphics.setCanvas(canvas)
        love.graphics.clear(0, 0, 0, 0)
        love.graphics.setColor(1, 1, 1)
        love.graphics.setFont(font)
        love.graphics.print(base, 10, 0)
        love.graphics.setCanvas()
        local data = canvas:newImageData()
        local x0, y0, x1, y1 = 200, 220, 0, 0
        for y = 0, 219 do
            for x = 0, 199 do
                local _, _, _, a = data:getPixel(x, y)
                if a > 0.3 then
                    x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
                end
            end
        end
        letters[k] = { image = canvas, quad = love.graphics.newQuad(x0, y0, x1 - x0 + 1, y1 - y0 + 1, 200, 220), w = x1 - x0 + 1, h = y1 - y0 + 1 }
    end
end

local function box(x, y, w, h, label, font, action)
    if action and inside(x, y, w, h) then
        love.graphics.setColor(SHADE)
        love.graphics.rectangle("fill", x, y, w, h)
    end
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1)
    text(label, x, y + (h - font:getHeight()) / 2, font, INK, "center", w)
    if action then ui.target(x, y, w, h, action) end
end

local function drawField(field, x, y, w)
    local h, font, active = 26, fonts.mono, focused == field
    love.graphics.setColor(1, 1, 1)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(active and INK or (inside(x, y, w, h) and GREY or RULE))
    love.graphics.setLineWidth(active and 1.5 or 1)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1)
    local value, room = field.value, w - 64
    if font:getWidth(value) > room then
        if active then
            while #value > 0 and font:getWidth("..." .. value) > room do value = value:sub(2) end
            value = "..." .. value
        else
            value = fit(value, font, room)
        end
    end
    text(value, x + 8, y + 5, font, INK)
    text(#field.value .. " nt", x, y + 7, fonts.small, GREY, "right", w - 8)
    if active and love.timer.getTime() % 1 < 0.5 then
        local cx = x + 9 + font:getWidth(value)
        love.graphics.setColor(INK)
        love.graphics.line(cx, y + 5, cx, y + h - 5)
    end
    ui.target(x, y, w, h, function() focused = field end)
end

local function drawStepper(label, value, x, y, change)
    text(label, x, y, fonts.small, GREY)
    box(x, y + 15, 24, 24, "-", fonts.body, function() change(-1) end)
    box(x + 23, y + 15, 58, 24, value, fonts.mono)
    box(x + 80, y + 15, 24, 24, "+", fonts.body, function() change(1) end)
end

local function drawHeader(w)
    text("Markov Chain Scanner", 24, 16, fonts.title, INK)
    local info = string.format("Target: %s     Length: %s nt     Window: %d     Threshold: %s",
        target.name, commas(#target.dna), window, string.format("%g", threshold))
    text(fit(info, fonts.body, w - 48), 24, 50, fonts.body, GREY)
    if message then text(message, w * 0.5, 22, fonts.small, ERROR, "right", w * 0.5 - 24) end
    rule(24, 76, w - 48, 1.5)
end

local function drawModels(x, y, w)
    heading("A", "Models", x, y, w)
    local cy = y + 30
    for _, field in ipairs(fields) do
        text(field.label, x, cy + 5, fonts.bodyBold, INK)
        drawField(field, x + 58, cy, w - 58)
        cy = cy + 34
    end
    drawStepper("Window", tostring(window), x, cy + 2, function(d)
        window = math.max(2, math.min(100, window + d))
        rescan()
    end)
    drawStepper("Threshold", string.format("%g", threshold), x + 124, cy + 2, function(d)
        threshold = math.max(-50, math.min(50, threshold + d * 0.5))
        rescan()
    end)
    local bx, by = x, cy + 64
    for _, preset in ipairs({
        { "Course example", function() return markov.S1, markov.S2 end },
        { "Random", function() return randomDNA(30, 0.65), randomDNA(30, 0.35) end },
    }) do
        local bw = fonts.body:getWidth(preset[1]) + 18
        box(bx, by, bw, 24, preset[1], fonts.body, function()
            fields[1].value, fields[2].value = preset[2]()
            focused = nil
            rebuild()
        end)
        bx = bx + bw + 8
    end
end

local function drawMatrix(title, rows, x, y, w, kind, model)
    text(title, x, y, fonts.bodyBold, INK)
    local labelW, cellH = 22, 24
    local cellW = (w - labelW) / 4
    local top = y + 22
    text("from\\to", x - 6, top + 5, fonts.small, GREY)
    for j, base in ipairs(BASES) do
        text(base, x + labelW + (j - 1) * cellW, top + 4, fonts.bodyBold, INK, "center", cellW)
    end
    local m = 0
    if kind == "llm" or showCounts then
        for i = 1, 4 do for j = 1, 4 do m = math.max(m, math.abs(rows[i][j])) end end
    end
    local mx, my = love.mouse.getPosition()
    for i, base in ipairs(BASES) do
        local ry = top + 22 + (i - 1) * cellH
        text(base, x, ry + 5, fonts.bodyBold, INK, "center", labelW - 4)
        for j = 1, 4 do
            local v, cx = rows[i][j], x + labelW + (j - 1) * cellW
            local fill, strong
            if kind == "llm" then
                local t = m > 0 and v / m or 0
                fill = t < 0 and mix(ZERO, NEGATIVE, -t) or mix(ZERO, POSITIVE, t)
                strong = math.abs(t) > 0.6
            elseif showCounts then
                local t = m > 0 and v / m or 0
                fill = mix(ZERO, kind == "plus" and PLUS or MINUS, t)
                strong = t > 0.6
            else
                fill = mix(ZERO, kind == "plus" and PLUS or MINUS, v)
                strong = v > 0.6
            end
            love.graphics.setColor(fill)
            love.graphics.rectangle("fill", cx, ry, cellW, cellH)
            love.graphics.setColor(1, 1, 1)
            love.graphics.setLineWidth(1)
            love.graphics.rectangle("line", cx, ry, cellW, cellH)
            local label = (showCounts and kind ~= "llm") and tostring(v) or f3(v)
            text(label, cx, ry + 5, fonts.monoSmall, strong and { 1, 1, 1 } or INK, "center", cellW)
            if mx >= cx and mx < cx + cellW and my >= ry and my < ry + cellH then
                local pair = base .. BASES[j]
                if kind == "llm" then
                    ui.hover = { string.format("LLM(%s) = log2(%s / %s) = %s", pair,
                        f3(plus.transitions[i][j]), f3(minus.transitions[i][j]), f3(v)), mx, my }
                else
                    ui.hover = { string.format("Tr(%s) = count(%s) / count(%s) = %d / %d = %s", pair, pair, base,
                        model.pairs[i][j], model.nucleotides[i], f3(model.transitions[i][j])), mx, my }
                end
            end
        end
    end
end

local function drawMatrices(x, y, w)
    heading("B", showCounts and "Dinucleotide counts" or "Transition matrices", x, y, w)
    local bx = x + w
    for _, option in ipairs({ { "Probabilities", false }, { "Counts", true } }) do
        local bw = fonts.body:getWidth(option[1]) + 18
        bx = bx - bw
        if showCounts == option[2] then
            love.graphics.setColor(SHADE)
            love.graphics.rectangle("fill", bx, y - 2, bw, 24)
        end
        box(bx, y - 2, bw, 24, option[1], fonts.body, function() showCounts = option[2] end)
        bx = bx + 1
    end
    local gap = 28
    local mw = math.floor((w - 2 * gap) / 3)
    local key = showCounts and "pairs" or "transitions"
    drawMatrix("M1 (+)", plus[key], x, y + 30, mw, "plus", plus)
    drawMatrix("M2 (-)", minus[key], x + mw + gap, y + 30, mw, "minus", minus)
    drawMatrix("LLM = log2(M1 / M2)", L, x + 2 * (mw + gap), y + 30, mw, "llm")
end

local function dashed(x1, x2, y)
    for dx = x1, x2, 8 do love.graphics.line(dx, y, math.min(dx + 4, x2), y) end
end

local function zoomTo(center, span)
    local n = #target.dna + 1
    span = math.max(MIN_SPAN, math.min(n - 1, span))
    local a = math.max(1, math.min(n - span, center - span / 2))
    view = { a, a + span }
end

local function jump(direction)
    if #hits == 0 then return end
    local here = selected or (direction > 0 and 0 or #scores + 1)
    local pick
    if direction > 0 then
        for _, hit in ipairs(hits) do
            if hit.best > here then pick = hit break end
        end
        pick = pick or hits[1]
    else
        for k = #hits, 1, -1 do
            if hits[k].best < here then pick = hits[k] break end
        end
        pick = pick or hits[#hits]
    end
    selected = pick.best
    zoomTo(pick.best + window / 2, math.max(120, (pick.last - pick.first + window) * 3))
end

local function drawSignal(x, y, w, h)
    heading("C", "Signal", x, y, w)
    local bx = x + w
    for _, button in ipairs({
        { "Full view", function() view = { 1, math.max(#target.dna + 1, 2) } end },
        { "Next hit", function() jump(1) end },
        { "Previous hit", function() jump(-1) end },
    }) do
        local bw = fonts.body:getWidth(button[1]) + 18
        bx = bx - bw
        box(bx, y - 4, bw, 24, button[1], fonts.body, button[2])
        bx = bx - 8
    end
    local hitWindows = 0
    for _, hit in ipairs(hits) do hitWindows = hitWindows + hit.last - hit.first + 1 end
    text(string.format("%s, %s above %g", plural(#hits, "hit"), plural(hitWindows, "window"), threshold),
        x + 90, y + 2, fonts.small, GREY)

    local px0, px1 = x + 58, x + w
    local top, trackH = y + 30, 46
    local chartH = h - 30 - trackH - 34
    local trackY = top + chartH + 8
    local pw = px1 - px0
    local u0, u1 = view[1], view[2]
    local perPixel = (u1 - u0) / pw
    local function xOf(u) return px0 + (u - u0) / (u1 - u0) * pw end
    local function uOf(px) return u0 + (px - px0) / pw * (u1 - u0) end
    local function yOf(v) return top + (hi - v) / (hi - lo) * chartH end
    local zeroY = yOf(0)

    love.graphics.setColor(1, 1, 1)
    love.graphics.rectangle("fill", px0, top, pw, chartH)
    love.graphics.setColor(0.9, 0.9, 0.9)
    love.graphics.setLineWidth(1)
    local step = ui.niceStep(hi - lo, 6)
    for v = math.ceil(lo / step) * step, hi, step do
        local ty = yOf(v)
        love.graphics.setColor(0.9, 0.9, 0.9)
        love.graphics.line(px0, ty, px1, ty)
        love.graphics.setColor(INK)
        love.graphics.line(px0 - 4, ty, px0, ty)
        text(string.format("%g", v), x, ty - 7, fonts.monoSmall, INK, "right", 50)
    end
    love.graphics.push()
    love.graphics.translate(x + 2, top + chartH / 2)
    love.graphics.rotate(-math.pi / 2)
    text("Score (bits)", -chartH / 2, -8, fonts.small, GREY, "center", chartH)
    love.graphics.pop()

    love.graphics.setScissor(px0, top, pw, trackY + trackH - top)
    love.graphics.setColor(HIGHLIGHT)
    for _, hit in ipairs(hits) do
        local a, b = xOf(hit.first), xOf(hit.last + window)
        if b >= px0 and a <= px1 then
            love.graphics.rectangle("fill", a, top, math.max(b - a, 1), trackY + trackH - top)
        end
    end

    local n = #scores
    if n > 0 then
        if perPixel <= 1 then
            local first = math.max(1, math.floor(u0 - window / 2) - 1)
            local last = math.min(n, math.ceil(u1 - window / 2) + 1)
            for i = first, last do
                local cx = xOf(i + window / 2)
                local half = math.max(0.5, 0.42 / perPixel)
                local s = scores[i]
                love.graphics.setColor(s >= 0 and PLUS or MINUS)
                local sy = yOf(s)
                love.graphics.rectangle("fill", cx - half, math.min(sy, zeroY), half * 2, math.abs(sy - zeroY))
            end
        else
            for px = math.floor(px0), math.ceil(px1) - 1 do
                local i0 = math.max(1, math.floor(uOf(px) - window / 2 + 0.5))
                local i1 = math.min(n, math.floor(uOf(px + 1) - window / 2 + 0.5))
                if i0 <= i1 then
                    local mn, mxv = math.huge, -math.huge
                    for i = i0, i1 do
                        local s = scores[i]
                        if s < mn then mn = s end
                        if s > mxv then mxv = s end
                    end
                    if mxv > 0 then
                        love.graphics.setColor(PLUS)
                        love.graphics.rectangle("fill", px, yOf(mxv), 1, zeroY - yOf(mxv))
                    end
                    if mn < 0 then
                        love.graphics.setColor(MINUS)
                        love.graphics.rectangle("fill", px, zeroY, 1, yOf(mn) - zeroY)
                    end
                end
            end
        end
    end
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.line(px0, zeroY, px1, zeroY)
    love.graphics.setColor(SELECTION)
    love.graphics.setLineWidth(1.5)
    dashed(px0, px1, yOf(threshold))

    local dna = target.dna
    local b0, b1 = math.max(1, math.floor(u0)), math.min(#dna, math.ceil(u1))
    local cell = 1 / perPixel
    if cell >= 9 then
        local font = cell >= 12 and fonts.mono or fonts.monoSmall
        for b = b0, b1 do
            local k = markov.INDEX[dna:sub(b, b)]
            text(dna:sub(b, b), xOf(b), trackY + (trackH - font:getHeight()) / 2, font, BASE_COLORS[k] or GREY, "center", cell)
        end
    elseif cell >= 1 then
        for b = b0, b1 do
            local k = markov.INDEX[dna:sub(b, b)]
            love.graphics.setColor(BASE_COLORS[k] or GREY)
            love.graphics.rectangle("fill", xOf(b), trackY + 8, math.max(cell - 0.5, 0.5), trackH - 16)
        end
    else
        for px = math.floor(px0), math.ceil(px1) - 1 do
            local b = math.floor(uOf(px + 0.5))
            local k = markov.INDEX[dna:sub(b, b)]
            if k then
                love.graphics.setColor(BASE_COLORS[k])
                love.graphics.rectangle("fill", px, trackY + 8, 1, trackH - 16)
            end
        end
    end

    if selected and scores[selected] then
        local a, b = xOf(selected), xOf(selected + window)
        love.graphics.setColor(SELECTION)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", a, trackY + 2, math.max(b - a, 2), trackH - 4)
        local cx, sy = xOf(selected + window / 2), yOf(scores[selected])
        love.graphics.circle("fill", cx, sy, 4)
        love.graphics.setColor(INK)
        love.graphics.setLineWidth(1)
        love.graphics.circle("line", cx, sy, 4)
    end
    love.graphics.setScissor()

    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", px0 + 0.5, top + 0.5, pw, chartH)
    love.graphics.rectangle("line", px0 + 0.5, trackY + 0.5, pw, trackH)
    text("DNA", x, trackY + trackH / 2 - 8, fonts.small, GREY, "right", 50)
    local tick = ui.niceStep(math.max(u1 - u0, 1), 10)
    for v = math.ceil(u0 / tick) * tick, u1, tick do
        local tx = xOf(v)
        love.graphics.setColor(INK)
        love.graphics.line(tx, trackY + trackH, tx, trackY + trackH + 4)
        text(commas(v), tx - 40, trackY + trackH + 6, fonts.monoSmall, INK, "center", 80)
    end

    local mx, my = love.mouse.getPosition()
    local area = { px0, top, pw, trackY + trackH - top }
    if n > 0 and inside(area[1], area[2], area[3], area[4]) then
        local i = math.max(1, math.min(n, math.floor(uOf(mx) - window / 2 + 0.5)))
        if not drag or not drag.moved then
            ui.hover = { string.format("Window %s (%s-%s)  %s  %s", commas(i), commas(i), commas(i + window - 1),
                dna:sub(i, i + window - 1), f3(scores[i])), mx, my }
        end
    end
    return { x = px0, y = top, w = pw, h = trackY + trackH - top, uOf = uOf }
end

local signal

local function drawFrequencies(x, y, w)
    heading("D", "Target letter frequencies", x, y, w)
    local total = math.max(#target.dna, 1)
    local top = y + 30
    rule(x, top, w, 1.2)
    text("Base", x + 4, top + 5, fonts.smallBold, INK)
    text("Count", x, top + 5, fonts.smallBold, INK, "right", 120)
    text("%", x, top + 5, fonts.smallBold, INK, "right", 190)
    rule(x, top + 24, w, 0.8)
    for k, base in ipairs(BASES) do
        local ry = top + 26 + (k - 1) * 22
        love.graphics.setColor(BASE_COLORS[k])
        love.graphics.rectangle("fill", x + 4, ry + 6, 9, 9)
        text(base, x + 20, ry + 3, fonts.bodyBold, INK)
        text(commas(counts[k]), x, ry + 4, fonts.monoSmall, INK, "right", 120)
        text(string.format("%.2f", counts[k] / total * 100), x, ry + 4, fonts.monoSmall, INK, "right", 190)
        love.graphics.setColor(BASE_COLORS[k])
        love.graphics.rectangle("fill", x + 204, ry + 5, (w - 208) * counts[k] / total, 11)
    end
    rule(x, top + 28 + 4 * 22, w, 1.2)
end

local function stack(column, x, bottom, w, h)
    local order = { 1, 2, 3, 4 }
    table.sort(order, function(a, b) return column[a] < column[b] end)
    local y = bottom
    for _, k in ipairs(order) do
        local lh = column[k] * h
        if lh >= 0.5 then
            local letter = letters[k]
            love.graphics.setColor(BASE_COLORS[k])
            love.graphics.draw(letter.image, letter.quad, x, y - lh, 0, w / letter.w, lh / letter.h)
        end
        y = y - lh
    end
end

local function drawLogos(x, y, w, h)
    heading("E", "Logos", x, y, w)
    local top, bottom = y + 34, y + h - 22
    local lh = bottom - top
    local groups = {
        { "M1 (+)", plus.transitions },
        { "M2 (-)", minus.transitions },
    }
    local colW = math.min(44, (w - 120) / 10)
    local gx = x + 40
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.line(x + 32, top, x + 32, bottom)
    for _, v in ipairs({ 0, 0.5, 1 }) do
        local ty = bottom - v * lh
        love.graphics.line(x + 28, ty, x + 32, ty)
        text(string.format("%g", v), x - 10, ty - 7, fonts.monoSmall, INK, "right", 36)
    end
    for _, group in ipairs(groups) do
        for i = 1, 4 do
            local cx = gx + (i - 1) * colW
            stack(group[2][i], cx + 2, bottom, colW - 4, lh)
            text(BASES[i], cx, bottom + 3, fonts.bodyBold, INK, "center", colW)
        end
        text(group[1], gx, top - 18, fonts.small, GREY, "center", colW * 4)
        rule(gx, bottom, colW * 4, 1)
        gx = gx + colW * 4 + 24
    end
    local total = math.max(#target.dna, 1)
    local background = { counts[1] / total, counts[2] / total, counts[3] / total, counts[4] / total }
    stack(background, gx + 2, bottom, colW - 4, lh)
    text("Target", gx - 10, top - 18, fonts.small, GREY, "center", colW + 20)
    rule(gx, bottom, colW, 1)
end

function love.load(arg)
    love.graphics.setBackgroundColor(1, 1, 1)
    love.keyboard.setKeyRepeat(true)
    math.randomseed(os.time())
    ui.loadFonts()
    makeLetters()
    rebuild()
    local path
    for _, value in ipairs(arg) do
        if not value:match("%.lua$") then path = value end
    end
    loadTarget(path or love.filesystem.getSource() .. DEFAULT_TARGET)
end

function love.draw()
    ui.reset()
    local w, h = love.graphics.getDimensions()
    drawHeader(w)
    local top, leftW = 92, 400
    drawModels(24, top, leftW)
    local rx = 24 + leftW + 32
    drawMatrices(rx, top, w - rx - 24)
    local bandBottom = top + 210
    love.graphics.setColor(RULE)
    love.graphics.setLineWidth(1)
    love.graphics.line(24, bandBottom, w - 24, bandBottom)

    local lowerH = 176
    local signalTop = bandBottom + 14
    signal = drawSignal(24, signalTop, w - 48, h - signalTop - lowerH - 34)
    local lowerTop = h - lowerH - 20
    love.graphics.setColor(RULE)
    love.graphics.line(24, lowerTop - 12, w - 24, lowerTop - 12)
    drawFrequencies(24, lowerTop, leftW)
    love.graphics.setColor(RULE)
    love.graphics.line(24 + leftW + 16, lowerTop, 24 + leftW + 16, h - 20)
    drawLogos(rx, lowerTop, w - rx - 24, lowerH)
    ui.tooltip()
end

local function inSignal(mx, my)
    return signal and mx >= signal.x and mx <= signal.x + signal.w and my >= signal.y and my <= signal.y + signal.h
end

function love.mousepressed(mx, my, button)
    if button ~= 1 then return end
    focused = nil
    if inSignal(mx, my) then
        drag = { x = mx, view = { view[1], view[2] }, moved = false }
        return
    end
    ui.click(mx, my)
end

function love.mousemoved(mx)
    if drag then
        local dx = mx - drag.x
        if math.abs(dx) > 3 then drag.moved = true end
        if drag.moved then
            local span = drag.view[2] - drag.view[1]
            local shift = -dx / signal.w * span
            local n = #target.dna + 1
            local a = math.max(1, math.min(n - span, drag.view[1] + shift))
            view = { a, a + span }
        end
    end
end

function love.mousereleased(mx, my, button)
    if button ~= 1 or not drag then return end
    if not drag.moved and #scores > 0 then
        local i = math.floor(signal.uOf(mx) - window / 2 + 0.5)
        selected = math.max(1, math.min(#scores, i))
    end
    drag = nil
end

function love.wheelmoved(_, dy)
    local mx, my = love.mouse.getPosition()
    if not inSignal(mx, my) or #target.dna == 0 then return end
    local u = signal.uOf(mx)
    local span = view[2] - view[1]
    local newSpan = math.max(MIN_SPAN, math.min(#target.dna, span * (dy > 0 and 0.8 or 1.25)))
    local t = (u - view[1]) / span
    local n = #target.dna + 1
    local a = math.max(1, math.min(n - newSpan, u - t * newSpan))
    view = { a, a + newSpan }
end

function love.filedropped(file)
    loadTarget(file:getFilename())
end

function love.textinput(t)
    if not focused then return end
    local added = t:upper():gsub("[^ACGT]", "")
    if #added > 0 then
        focused.value = (focused.value .. added):sub(1, MAX_MODEL)
        rebuild()
    end
end

function love.keypressed(key)
    local ctrl = love.keyboard.isDown("lctrl", "rctrl")
    if focused then
        if key == "backspace" then
            focused.value = focused.value:sub(1, -2)
            rebuild()
        elseif key == "v" and ctrl then
            love.textinput(love.system.getClipboardText() or "")
        elseif key == "tab" then
            focused = focused == fields[1] and fields[2] or fields[1]
        elseif key == "return" or key == "escape" then
            focused = nil
        end
    elseif key == "v" and ctrl then
        local pasted = markov.clean(love.system.getClipboardText() or "")
        if #pasted > 0 then
            message = nil
            setTarget("Pasted sequence", pasted)
        end
    elseif key == "escape" then
        love.event.quit()
    end
end
