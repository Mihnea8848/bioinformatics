local ui = require("ui")
local core = require("Exercise1")
local text, fit, rule, inside, heading = ui.text, ui.fit, ui.rule, ui.inside, ui.heading
local commas, plural = ui.commas, ui.plural
local fonts = ui.fonts
local INK, GREY, RULE, SHADE, ERROR = ui.INK, ui.GREY, ui.RULE, ui.SHADE, ui.ERROR
local SELECTION, HIGHLIGHT = ui.SELECTION, ui.HIGHLIGHT

local BASES = core.BASES
local BASE_COLORS = {
    { 0.00, 0.62, 0.45 }, { 0.00, 0.45, 0.70 }, { 0.90, 0.62, 0.00 }, { 0.84, 0.37, 0.00 },
}
local PLUS, MINUS = { 0.00, 0.45, 0.70 }, { 0.84, 0.25, 0.15 }
local NEGATIVE, ZERO, POSITIVE = { 0.84, 0.25, 0.15 }, { 0.97, 0.97, 0.97 }, { 0.00, 0.45, 0.70 }
local DEFAULT_TARGET = "/../Laboratory 3/GCF_002194405.1_ViralProj390412_genomic.fna"
local MAX_MOTIF, MAX_MOTIFS, MIN_SPAN = 30, 40, 20
local VIEWS = {
    { label = "Counts", title = "Count matrix", key = "counts" },
    { label = "Frequencies", title = "Relative frequency matrix", key = "freq",
        formula = "Freq(b, j) = Count(b, j) / N" },
    { label = "Log-likelihood", title = "Log-likelihood matrix", key = "score",
        formula = "Score(b, j) = ln(Freq(b, j) / 0.25)" },
}

local motifs = {}
for i, m in ipairs(core.MOTIFS) do motifs[i] = m end
local threshold, matrixView = 4, 3
local target = { name = "No sequence", dna = "" }
local pwm, W, valid, scores, counts, hits = nil, 0, {}, {}, { 0, 0, 0, 0 }, {}
local lo, hi = -1, 1
local view = { 1, 2 }
local editing, message, selected, drag = nil, nil, nil, nil
local letters = {}

local function f3(v)
    return string.format("%.3f", v == 0 and 0 or v)
end

local function countLabel(v)
    return v == core.PSEUDOCOUNT and "1e-6" or tostring(v)
end

local function freqLabel(v)
    return v < 0.001 and string.format("%.0e", v):gsub("e%-0", "e-") or string.format("%.2f", v)
end

local function mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function randomDNA(length)
    local bases = {}
    for i = 1, length do bases[i] = BASES[math.random(4)] end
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
    scores = (pwm and #target.dna >= W) and core.scan(target.dna, pwm.score, W) or {}
    lo, hi = 0, 0
    for _, s in ipairs(scores) do lo, hi = math.min(lo, s), math.max(hi, s) end
    hi = math.max(hi, threshold, 1)
    lo = math.min(-1, math.max(lo, -hi))
    if selected and selected > #scores then selected = nil end
    findHits()
end

local function rebuild()
    valid = {}
    local width
    for _, m in ipairs(motifs) do
        if #m > 0 then
            width = width or #m
            if #m == width then valid[#valid + 1] = m end
        end
    end
    pwm = #valid > 0 and core.matrices(valid) or nil
    W = pwm and pwm.width or 0
    rescan()
end

local function setTarget(name, dna)
    target = { name = name, dna = dna }
    counts = core.frequencies(dna)
    view = { 1, math.max(#dna + 1, 2) }
    selected = nil
    rescan()
end

local function loadTarget(path)
    local ok, name, dna = pcall(core.readFasta, path)
    local bundled = path:match("[^/\\]+$")
    if not ok and love.filesystem.getInfo(bundled) then
        ok, name, dna = pcall(core.readFasta, bundled, love.filesystem.lines)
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

local function box(x, y, w, h, label, font, action, active)
    if active or (action and inside(x, y, w, h)) then
        love.graphics.setColor(SHADE)
        love.graphics.rectangle("fill", x, y, w, h)
    end
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1)
    text(label, x, y + (h - font:getHeight()) / 2, font, INK, "center", w)
    if action then ui.target(x, y, w, h, action) end
end

local function buttonRow(buttons, right, y)
    local bx = right
    for _, button in ipairs(buttons) do
        local bw = fonts.body:getWidth(button[1]) + 18
        bx = bx - bw
        box(bx, y, bw, 24, button[1], fonts.body, button[2], button[3])
        bx = bx - (button[3] ~= nil and -1 or 8)
    end
    return bx
end

local function drawHeader(w)
    text("PWM Genome Scanner", 24, 16, fonts.title, INK)
    local info = string.format("Target: %s     Length: %s nt     N: %d     W: %d     Threshold: %s",
        target.name, commas(#target.dna), #valid, W, string.format("%g", threshold))
    text(fit(info, fonts.body, w - 48), 24, 50, fonts.body, GREY)
    if message then text(message, w * 0.5, 22, fonts.small, ERROR, "right", w * 0.5 - 24) end
    rule(24, 76, w - 48, 1.5)
end

local function drawMotifs(x, y, w, h)
    heading("A", "Motifs", x, y, w)
    buttonRow({
        { "Random", function()
            motifs = {}
            for i = 1, 10 do motifs[i] = randomDNA(10) end
            editing = nil
            rebuild()
        end },
        { "Example", function()
            motifs = {}
            for i, m in ipairs(core.MOTIFS) do motifs[i] = m end
            editing = nil
            rebuild()
        end },
    }, x + w, y - 4)
    local excluded = 0
    for _, m in ipairs(motifs) do
        if #m > 0 and #m ~= W then excluded = excluded + 1 end
    end
    local status = string.format("N = %d     W = %d", #valid, W)
    text(status, x, y + 26, fonts.small, GREY)
    if excluded > 0 then
        text(plural(excluded, "excluded sequence"), x + fonts.small:getWidth(status) + 16, y + 26, fonts.small, ERROR)
    end

    local font, rowH, numW = fonts.mono, 18, 28
    local top = y + 46
    local rows = math.max(1, math.floor((h - 46) / rowH))
    local longest = 10
    for _, m in ipairs(motifs) do longest = math.max(longest, #m) end
    local lineW = numW + font:getWidth(string.rep("A", longest)) + 22
    local t = love.timer.getTime()
    for k, m in ipairs(motifs) do
        local col, row = math.floor((k - 1) / rows), (k - 1) % rows
        local lx, ly = x + col * lineW, top + row * rowH
        if lx + lineW > x + w + 8 then break end
        local fx, fw = lx + numW, lineW - numW - 8
        if editing == k then
            love.graphics.setColor(INK)
            love.graphics.setLineWidth(1)
            love.graphics.rectangle("line", fx - 4.5, ly + 0.5, fw, rowH - 1)
        elseif inside(fx - 5, ly, fw, rowH) then
            love.graphics.setColor(SHADE)
            love.graphics.rectangle("fill", fx - 5, ly, fw, rowH)
        end
        text(tostring(k), lx, ly + 2, fonts.monoSmall, GREY, "right", numW - 8)
        text(m, fx, ly + 1, font, (#m > 0 and #m ~= W) and ERROR or INK)
        if editing == k and t % 1 < 0.5 then
            local cx = fx + font:getWidth(m) + 1
            love.graphics.setColor(INK)
            love.graphics.line(cx, ly + 3, cx, ly + rowH - 3)
        end
        ui.target(fx - 5, ly, fw, rowH, function() editing = k end)
    end
    ui.target(x, top, w, h - 46, function()
        if #motifs < MAX_MOTIFS then
            motifs[#motifs + 1] = ""
            editing = #motifs
        end
    end)
end

local function drawMatrix(x, y, w, h)
    local spec = VIEWS[matrixView]
    heading("B", spec.title, x, y, w)
    local buttons = {}
    for k = #VIEWS, 1, -1 do
        buttons[#buttons + 1] = { VIEWS[k].label, function() matrixView = k end, matrixView == k }
    end
    buttonRow(buttons, x + w, y - 4)
    if not pwm then return end
    local rows = pwm[spec.key]
    if spec.formula then text(spec.formula, x, y + 26, fonts.small, GREY) end

    local labelW = 26
    local cellW = math.min(84, (w - labelW) / W)
    local cellH = math.min(28, math.floor((h - 70) / 4))
    local top = y + 46
    text("b\\j", x, top + 4, fonts.small, GREY)
    for j = 1, W do
        text(tostring(j), x + labelW + (j - 1) * cellW, top + 3, fonts.bodyBold, INK, "center", cellW)
    end
    local m = 0
    for b = 1, 4 do
        for j = 1, W do m = math.max(m, rows[b][j]) end
    end
    m = math.max(m, spec.key == "score" and 1 or 0)
    local font = cellW >= 52 and fonts.monoSmall or fonts.small
    local mx, my = love.mouse.getPosition()
    for b, base in ipairs(BASES) do
        local ry = top + 22 + (b - 1) * cellH
        text(base, x, ry + (cellH - 16) / 2, fonts.bodyBold, BASE_COLORS[b], "center", labelW - 8)
        for j = 1, W do
            local v, cx = rows[b][j], x + labelW + (j - 1) * cellW
            local fill, strong, label
            if spec.key == "score" then
                local t = math.max(-1, math.min(1, v / m))
                fill = t < 0 and mix(ZERO, NEGATIVE, -t) or mix(ZERO, POSITIVE, t)
                strong = math.abs(t) > 0.6
                label = cellW >= 52 and f3(v) or string.format("%.1f", v)
            else
                local t = m > 0 and v / m or 0
                fill = mix(ZERO, PLUS, t)
                strong = t > 0.6
                label = spec.key == "counts" and countLabel(v) or freqLabel(v)
            end
            love.graphics.setColor(fill)
            love.graphics.rectangle("fill", cx, ry, cellW, cellH)
            love.graphics.setColor(1, 1, 1)
            love.graphics.setLineWidth(1)
            love.graphics.rectangle("line", cx, ry, cellW, cellH)
            text(label, cx, ry + (cellH - font:getHeight()) / 2, font, strong and { 1, 1, 1 } or INK, "center", cellW)
            if mx >= cx and mx < cx + cellW and my >= ry and my < ry + cellH then
                local c, f = pwm.counts[b][j], pwm.freq[b][j]
                local cell = string.format("(%s, %d)", base, j)
                local tip
                if spec.key == "counts" then
                    tip = string.format("Count%s = %s", cell, countLabel(c))
                elseif spec.key == "freq" then
                    tip = string.format("Freq%s = %s / %d = %s", cell, countLabel(c), pwm.n, freqLabel(f))
                else
                    tip = string.format("Score%s = ln(%s / 0.25) = %s", cell, freqLabel(f), f3(v))
                end
                ui.hover = { tip, mx, my }
            end
        end
    end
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
    zoomTo(pick.best + W / 2, math.max(120, (pick.last - pick.first + W) * 3))
end

local function drawSignal(x, y, w, h)
    heading("C", "Signal", x, y, w)
    local bx = buttonRow({
        { "Full view", function() view = { 1, math.max(#target.dna + 1, 2) } end },
        { "Next hit", function() jump(1) end },
        { "Previous hit", function() jump(-1) end },
    }, x + w, y - 4)
    local sx = bx - 16 - 104
    text("Threshold", sx - fonts.small:getWidth("Threshold") - 8, y + 2, fonts.small, GREY)
    local function change(d)
        threshold = math.max(-50, math.min(50, threshold + d * 0.5))
        rescan()
    end
    box(sx, y - 4, 24, 24, "-", fonts.body, function() change(-1) end)
    box(sx + 23, y - 4, 58, 24, string.format("%g", threshold), fonts.mono)
    box(sx + 80, y - 4, 24, 24, "+", fonts.body, function() change(1) end)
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
    love.graphics.setLineWidth(1)
    local step = ui.niceStep(hi - lo, 6)
    for v = math.ceil(lo / step) * step, hi, step do
        local ty = yOf(v)
        love.graphics.setColor(0.9, 0.9, 0.9)
        love.graphics.line(px0, ty, px1, ty)
        love.graphics.setColor(INK)
        love.graphics.line(px0 - 4, ty, px0, ty)
        text(string.format("%g", math.abs(v) < 1e-9 and 0 or v), x, ty - 7, fonts.monoSmall, INK, "right", 50)
    end
    love.graphics.push()
    love.graphics.translate(x + 2, top + chartH / 2)
    love.graphics.rotate(-math.pi / 2)
    text("Score (ln)", -chartH / 2, -8, fonts.small, GREY, "center", chartH)
    love.graphics.pop()

    love.graphics.setScissor(px0, top, pw, trackY + trackH - top)
    love.graphics.setColor(HIGHLIGHT)
    for _, hit in ipairs(hits) do
        local a, b = xOf(hit.first), xOf(hit.last + W)
        if b >= px0 and a <= px1 then
            love.graphics.rectangle("fill", a, top, math.max(b - a, 1), trackY + trackH - top)
        end
    end

    local bottom = top + chartH
    local function bar(bx, bw, v)
        if v <= lo then return end
        local vy = yOf(math.min(v, hi))
        if v > 0 then
            love.graphics.setColor(MINUS)
            love.graphics.rectangle("fill", bx, zeroY, bw, bottom - zeroY)
            love.graphics.setColor(PLUS)
            love.graphics.rectangle("fill", bx, vy, bw, zeroY - vy)
        else
            love.graphics.setColor(MINUS)
            love.graphics.rectangle("fill", bx, vy, bw, bottom - vy)
        end
    end
    local n = #scores
    if n > 0 then
        if perPixel <= 1 then
            local first = math.max(1, math.floor(u0 - W / 2) - 1)
            local last = math.min(n, math.ceil(u1 - W / 2) + 1)
            local half = math.max(0.5, 0.42 / perPixel)
            for i = first, last do bar(xOf(i + W / 2) - half, half * 2, scores[i]) end
        else
            for px = math.floor(px0), math.ceil(px1) - 1 do
                local i0 = math.max(1, math.floor(uOf(px) - W / 2 + 0.5))
                local i1 = math.min(n, math.floor(uOf(px + 1) - W / 2 + 0.5))
                local best = -math.huge
                for i = i0, i1 do
                    if scores[i] > best then best = scores[i] end
                end
                bar(px, 1, best)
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
            local k = core.INDEX[dna:sub(b, b)]
            text(dna:sub(b, b), xOf(b), trackY + (trackH - font:getHeight()) / 2, font, BASE_COLORS[k] or GREY, "center", cell)
        end
    elseif cell >= 1 then
        for b = b0, b1 do
            local k = core.INDEX[dna:sub(b, b)]
            love.graphics.setColor(BASE_COLORS[k] or GREY)
            love.graphics.rectangle("fill", xOf(b), trackY + 8, math.max(cell - 0.5, 0.5), trackH - 16)
        end
    else
        for px = math.floor(px0), math.ceil(px1) - 1 do
            local b = math.floor(uOf(px + 0.5))
            local k = core.INDEX[dna:sub(b, b)]
            if k then
                love.graphics.setColor(BASE_COLORS[k])
                love.graphics.rectangle("fill", px, trackY + 8, 1, trackH - 16)
            end
        end
    end

    if selected and scores[selected] then
        local a, b = xOf(selected), xOf(selected + W)
        love.graphics.setColor(SELECTION)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", a, trackY + 2, math.max(b - a, 2), trackH - 4)
        local cx, sy = xOf(selected + W / 2), yOf(scores[selected])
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
    if n > 0 and inside(px0, top, pw, trackY + trackH - top) then
        local i = math.max(1, math.min(n, math.floor(uOf(mx) - W / 2 + 0.5)))
        if not drag or not drag.moved then
            ui.hover = { string.format("Window %s (%s-%s)  %s  %s", commas(i), commas(i), commas(i + W - 1),
                dna:sub(i, i + W - 1), f3(scores[i])), mx, my }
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
    heading("E", "Motif vs background", x, y, w)
    local top, bottom = y + 34, y + h - 22
    local lh = bottom - top
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.line(x + 32, top, x + 32, bottom)
    for _, v in ipairs({ 0, 0.5, 1 }) do
        local ty = bottom - v * lh
        love.graphics.line(x + 28, ty, x + 32, ty)
        text(string.format("%g", v), x - 10, ty - 7, fonts.monoSmall, INK, "right", 36)
    end
    local colW = math.min(44, (w - 100) / math.max(W + 1, 1))
    local gx = x + 40
    if pwm then
        for j = 1, W do
            local cx = gx + (j - 1) * colW
            stack({ pwm.freq[1][j], pwm.freq[2][j], pwm.freq[3][j], pwm.freq[4][j] }, cx + 2, bottom, colW - 4, lh)
            text(tostring(j), cx, bottom + 3, fonts.small, INK, "center", colW)
        end
        text("Motif set", gx, top - 18, fonts.small, GREY, "center", colW * W)
        rule(gx, bottom, colW * W, 1)
        gx = gx + colW * W + 28
    end
    local total = math.max(#target.dna, 1)
    stack({ counts[1] / total, counts[2] / total, counts[3] / total, counts[4] / total }, gx + 2, bottom, colW - 4, lh)
    text("Background", gx - 20, top - 18, fonts.small, GREY, "center", colW + 40)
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
    local top, leftW, bandH = 92, 400, 230
    drawMotifs(24, top, leftW, bandH - 12)
    local rx = 24 + leftW + 32
    drawMatrix(rx, top, w - rx - 24, bandH)
    local bandBottom = top + bandH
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
    editing = nil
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
        local i = math.floor(signal.uOf(mx) - W / 2 + 0.5)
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
    if not editing then return end
    local added = t:upper():gsub("[^ACGT]", "")
    if #added > 0 then
        motifs[editing] = (motifs[editing] .. added):sub(1, MAX_MOTIF)
        rebuild()
    end
end

local function pasteMotifs(raw)
    local lines = {}
    for line in raw:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= ">" then
            for word in line:gmatch("%S+") do
                local m = core.clean(word):sub(1, MAX_MOTIF)
                if #m > 0 then lines[#lines + 1] = m end
            end
        end
    end
    if #lines == 0 then return end
    if #lines == 1 then
        love.textinput(lines[1])
        return
    end
    local at = editing
    if motifs[at] == "" then table.remove(motifs, at) else at = at + 1 end
    for k, m in ipairs(lines) do
        if #motifs >= MAX_MOTIFS then break end
        table.insert(motifs, at + k - 1, m)
        editing = at + k - 1
    end
    rebuild()
end

function love.keypressed(key)
    local ctrl = love.keyboard.isDown("lctrl", "rctrl")
    if editing then
        if key == "backspace" then
            if motifs[editing] == "" and #motifs > 1 then
                table.remove(motifs, editing)
                editing = math.max(1, editing - 1)
            else
                motifs[editing] = motifs[editing]:sub(1, -2)
            end
            rebuild()
        elseif key == "v" and ctrl then
            pasteMotifs(love.system.getClipboardText() or "")
        elseif key == "return" then
            if #motifs < MAX_MOTIFS then
                table.insert(motifs, editing + 1, "")
                editing = editing + 1
            end
        elseif key == "up" then
            editing = math.max(1, editing - 1)
        elseif key == "down" or key == "tab" then
            editing = math.min(#motifs, editing + 1)
        elseif key == "escape" then
            editing = nil
        end
    elseif key == "v" and ctrl then
        local pasted = core.clean(love.system.getClipboardText() or "")
        if #pasted > 0 then
            message = nil
            setTarget("Pasted sequence", pasted)
        end
    elseif key == "escape" then
        love.event.quit()
    end
end
