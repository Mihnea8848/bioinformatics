local ui = require("ui")
local nw = require("Exercise1")
local text, fit, rule, inside, heading, checkbox = ui.text, ui.fit, ui.rule, ui.inside, ui.heading, ui.checkbox
local fonts = ui.fonts
local INK, GREY, RULE, SHADE, ERROR = ui.INK, ui.GREY, ui.RULE, ui.SHADE, ui.ERROR
local SELECTION, HIGHLIGHT = ui.SELECTION, ui.HIGHLIGHT

local NEGATIVE, ZERO, POSITIVE = { 0.13, 0.40, 0.67 }, { 0.97, 0.97, 0.97 }, { 0.70, 0.09, 0.17 }
local POINTER = { 0.55, 0.55, 0.55 }
local MAX_LENGTH, BASES = 400, "ACGT"
local atan2 = math.atan2 or math.atan

local fields = { { label = "S1", value = nw.S1 }, { label = "S2", value = nw.S2 } }
local params = {
    { label = "Match", value = nw.MATCH }, { label = "Mismatch", value = nw.MISMATCH }, { label = "Gap", value = nw.GAP },
}
local show = { values = true, pointers = true, path = true }
local OPTIONS = { { "values", "Cell values" }, { "pointers", "Traceback pointers" }, { "path", "Optimal path" } }
local result, heatmap, focused = nil, nil, nil
local activeColumn, nextColumn, activeCell, nextCell = nil, nil, nil, nil

local function randomDNA(length)
    local bases = {}
    for i = 1, length do
        local k = math.random(4)
        bases[i] = BASES:sub(k, k)
    end
    return table.concat(bases)
end

local function mutate(s, rate)
    return (s:gsub(".", function(base)
        if math.random() >= rate then return base end
        local k = (BASES:find(base, 1, true) + math.random(3) - 1) % 4 + 1
        return BASES:sub(k, k)
    end))
end

local PRESETS = {
    { "Lab example", function() return nw.S1, nw.S2 end },
    { "Textbook", function() return "GAATTCAGTTA", "GGATCGA" end },
    { "Insertion", function()
        local s, p = randomDNA(30), math.random(8, 22)
        return s, s:sub(1, p) .. randomDNA(5) .. s:sub(p + 1)
    end },
    { "Point mutations", function()
        local s = randomDNA(36)
        return s, mutate(s, 0.2)
    end },
    { "Unrelated", function() return randomDNA(30), randomDNA(30) end },
}

local function fmt(v)
    return string.format("%g", v == 0 and 0 or v)
end

local function mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local function shade(v)
    local t = v / math.max(result.hi, -result.lo, 1)
    if t < 0 then return mix(ZERO, NEGATIVE, -t), -t end
    return mix(ZERO, POSITIVE, t), t
end

local function recompute()
    result = nw.align(fields[1].value, fields[2].value, params[1].value, params[2].value, params[3].value)
    local n, m = #result.a, #result.b
    result.lo, result.hi = 0, 0
    for i = 0, n do
        for j = 0, m do
            result.lo, result.hi = math.min(result.lo, result.F[i][j]), math.max(result.hi, result.F[i][j])
        end
    end
    local data = love.image.newImageData(m + 1, n + 1)
    for i = 0, n do
        for j = 0, m do
            local c = shade(result.F[i][j])
            data:setPixel(j, i, c[1], c[2], c[3], 1)
        end
    end
    heatmap = love.graphics.newImage(data)
    heatmap:setFilter("nearest", "nearest")
    activeColumn, activeCell = nil, nil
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

    local value, room = field.value, w - 70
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
        love.graphics.setLineWidth(1)
        love.graphics.line(cx, y + 5, cx, y + h - 5)
    end
    ui.target(x, y, w, h, function() focused = field end)
end

local function drawStepper(param, x, y)
    text(param.label, x, y, fonts.small, GREY)
    local function change(delta)
        return function()
            param.value = math.max(-10, math.min(10, param.value + delta))
            recompute()
        end
    end
    box(x, y + 15, 24, 24, "-", fonts.body, change(-1))
    box(x + 23, y + 15, 42, 24, string.format("%+g", param.value), fonts.mono)
    box(x + 64, y + 15, 24, 24, "+", fonts.body, change(1))
end

local function drawHeader(w)
    text("Global Sequence Alignment", 24, 16, fonts.title, INK)
    local info = string.format("Needleman-Wunsch     S1: %d nt     S2: %d nt     Scoring: match %+g, mismatch %+g, gap %+g (linear)     Score: %s",
        #result.a, #result.b, result.match, result.mismatch, result.gap, fmt(result.score))
    text(fit(info, fonts.body, w - 48), 24, 50, fonts.body, GREY)
    rule(24, 76, w - 48, 1.5)
end

local function drawInput(x, y, w)
    heading("A", "Input", x, y, w, "click a sequence to edit it")
    local cy = y + 32
    for _, field in ipairs(fields) do
        text(field.label, x, cy + 5, fonts.bodyBold, INK)
        drawField(field, x + 30, cy, w - 30)
        cy = cy + 34
    end

    for k, param in ipairs(params) do drawStepper(param, x + (k - 1) * 112, cy + 4) end
    cy = cy + 58

    text("Presets", x, cy, fonts.small, GREY)
    local bx, by = x, cy + 15
    for _, preset in ipairs(PRESETS) do
        local bw = fonts.body:getWidth(preset[1]) + 18
        if bx + bw > x + w then bx, by = x, by + 30 end
        box(bx, by, bw, 24, preset[1], fonts.body, function()
            fields[1].value, fields[2].value = preset[2]()
            recompute()
        end)
        bx = bx + bw + 8
    end
    cy = by + 38

    local dx = x
    for _, option in ipairs(OPTIONS) do
        local ow = 18 + fonts.body:getWidth(option[2])
        checkbox(dx, cy + 1, show[option[1]])
        text(option[2], dx + 19, cy, fonts.body, INK)
        ui.target(dx, cy - 3, ow, 20, function() show[option[1]] = not show[option[1]] end)
        dx = dx + ow + 22
    end
    return cy + 20
end

local function drawAlignment(x, y, w, h)
    heading("B", "Optimal global alignment", x, y, w, "| identity   . mismatch   - gap")
    local r, font = result, fonts.mono
    local cw, lh = font:getWidth("A"), 18
    local labelW = cw * 8
    local per = math.max(10, math.floor((w - labelW - cw * 5) / cw / 10) * 10)
    local cy, ia, ib = y + 32, 0, 0

    love.graphics.setScissor(x, y + 28, w, h - 28)
    for start = 1, math.max(r.length, 1), per do
        local stop = math.min(start + per - 1, r.length)
        text("S1", x, cy, fonts.bodyBold, INK)
        text("S2", x, cy + 2 * lh, fonts.bodyBold, INK)
        text(tostring(math.min(ia + 1, #r.a)), x, cy, font, GREY, "right", labelW - cw)
        text(tostring(math.min(ib + 1, #r.b)), x, cy + 2 * lh, font, GREY, "right", labelW - cw)
        for k = start, stop do
            local cx = x + labelW + (k - start) * cw
            local ta, mark, tb = r.top:sub(k, k), r.middle:sub(k, k), r.bottom:sub(k, k)
            if ta ~= "-" then ia = ia + 1 end
            if tb ~= "-" then ib = ib + 1 end
            if k == activeColumn then
                love.graphics.setColor(HIGHLIGHT)
                love.graphics.rectangle("fill", cx, cy - 1, cw, lh * 3)
            end
            if inside(cx, cy - 1, cw, lh * 3) then nextColumn = k end
            local colour = mark == "|" and INK or mark == "." and ERROR or GREY
            text(ta, cx, cy, font, ta == "-" and GREY or colour)
            text(mark, cx, cy + lh, font, colour)
            text(tb, cx, cy + 2 * lh, font, tb == "-" and GREY or colour)
        end
        local ex = x + labelW + (stop - start + 1) * cw + cw
        text(tostring(ia), ex, cy, font, GREY)
        text(tostring(ib), ex, cy + 2 * lh, font, GREY)
        cy = cy + 3 * lh + 14
    end

    local function share(count)
        return string.format("%d/%d (%.1f%%)", count, r.length, r.length > 0 and count / r.length * 100 or 0)
    end
    local rows = {
        { "Length", tostring(r.length) }, { "Identity", share(r.matches) }, { "Mismatches", share(r.mismatches) },
        { "Gaps", share(r.gaps) }, { "Score", fmt(r.score) },
    }
    cy = cy + 4
    rule(x, cy, w, 1.2)
    for k, row in ipairs(rows) do
        local ry = cy + 2 + (k - 1) * 20
        if k % 2 == 0 then
            love.graphics.setColor(SHADE)
            love.graphics.rectangle("fill", x, ry, w, 20)
        end
        text(row[1], x + 4, ry + 3, fonts.body, INK)
        text(row[2], x + 120, ry + 3, fonts.monoSmall, INK)
    end
    rule(x, cy + 4 + #rows * 20, w, 1.2)
    text("Traceback starts at F(n,m) and prefers the diagonal, then up (gap in S2), then left (gap in S1).",
        x, cy + 14 + #rows * 20, fonts.caption, GREY, "left", w)
    love.graphics.setScissor()
end

local function pointer(x1, y1, x2, y2, colour, width)
    love.graphics.setColor(colour)
    love.graphics.setLineWidth(width)
    love.graphics.line(x1, y1, x2, y2)
    local angle, size = atan2(y2 - y1, x2 - x1), 4
    love.graphics.polygon("fill", x2, y2,
        x2 - size * math.cos(angle - 0.5), y2 - size * math.sin(angle - 0.5),
        x2 - size * math.cos(angle + 0.5), y2 - size * math.sin(angle + 0.5))
end

local function drawLegend(x, y, w)
    local r, barW = result, math.min(220, w * 0.4)
    text("F(i,j)", x, y + 2, fonts.small, GREY)
    local bx = x + 40
    for k = 0, 59 do
        local c = shade(r.lo + (r.hi - r.lo) * (k + 0.5) / 60)
        love.graphics.setColor(c)
        love.graphics.rectangle("fill", bx + k * barW / 60, y, barW / 60 + 0.5, 12)
    end
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", bx + 0.5, y + 0.5, barW, 12)
    text(fmt(r.lo), bx - 20, y + 15, fonts.monoSmall, INK, "center", 40)
    text(fmt(r.hi), bx + barW - 20, y + 15, fonts.monoSmall, INK, "center", 40)
    if r.lo < 0 and r.hi > 0 then
        local zx = bx + barW * -r.lo / (r.hi - r.lo)
        love.graphics.line(zx, y + 12, zx, y + 16)
        text("0", zx - 20, y + 15, fonts.monoSmall, INK, "center", 40)
    end

    local lx = bx + barW + 40
    love.graphics.setColor(INK)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", lx + 1, y, 12, 12)
    text("optimal path", lx + 18, y - 1, fonts.small, INK)
    pointer(lx + 110, y + 6, lx + 94, y + 6, POINTER, 1)
    text("traceback pointer", lx + 116, y - 1, fonts.small, INK)
end

local function drawMatrix(x, y, w, h)
    heading("C", "Score matrix F", x, y, w, "hover a cell to see how its value was computed")
    local r = result
    local n, m = #r.a, #r.b
    local top, legendH = y + 36, 50
    local cell = math.min(44, (w - 10) / (m + 2), (h - 36 - legendH) / (n + 2))
    if cell >= 12 then cell = math.floor(cell) end
    local gridW, gridH = (m + 1) * cell, (n + 1) * cell
    local ox, oy = x + math.floor((w - gridW - cell) / 2) + cell, top + cell
    local mx, my = love.mouse.getPosition()

    if cell >= 9 then
        local font = cell >= 20 and fonts.mono or fonts.small
        local fh = font:getHeight()
        text("S1 \\ S2", ox - cell - 30, oy - cell + (cell - 12) / 2, fonts.small, GREY, "center", cell + 30)
        for j = 0, m do
            if activeCell and activeCell[2] == j then
                love.graphics.setColor(HIGHLIGHT)
                love.graphics.rectangle("fill", ox + j * cell, oy - cell, cell, cell)
            end
            text(j == 0 and "-" or r.b:sub(j, j), ox + j * cell, oy - cell + (cell - fh) / 2, font, INK, "center", cell)
        end
        for i = 0, n do
            if activeCell and activeCell[1] == i then
                love.graphics.setColor(HIGHLIGHT)
                love.graphics.rectangle("fill", ox - cell, oy + i * cell, cell, cell)
            end
            text(i == 0 and "-" or r.a:sub(i, i), ox - cell, oy + i * cell + (cell - fh) / 2, font, INK, "center", cell)
        end
    end

    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(heatmap, ox, oy, 0, cell, cell)
    if cell >= 8 then
        love.graphics.setColor(1, 1, 1, 0.9)
        love.graphics.setLineWidth(1)
        for j = 0, m + 1 do love.graphics.line(ox + j * cell, oy, ox + j * cell, oy + gridH) end
        for i = 0, n + 1 do love.graphics.line(ox, oy + i * cell, ox + gridW, oy + i * cell) end
    end

    if show.values and cell >= 22 then
        local font = cell >= 30 and fonts.monoSmall or fonts.small
        for i = 0, n do
            for j = 0, m do
                local _, strength = shade(r.F[i][j])
                text(fmt(r.F[i][j]), ox + j * cell, oy + i * cell + (cell - font:getHeight()) / 2, font,
                    strength > 0.6 and { 1, 1, 1 } or INK, "center", cell)
            end
        end
    end

    if show.pointers and cell >= 26 then
        for i = 0, n do
            for j = 0, m do
                local d, k = r.dirs[i][j], r.onPath[i * (m + 1) + j]
                local previous = k and k > 0 and r.path[k - 1]
                local L, T = ox + j * cell, oy + i * cell
                local function draw(flag, di, dj, x1, y1, x2, y2)
                    if not flag then return end
                    local used = previous and previous[1] == i - di and previous[2] == j - dj
                    pointer(x1, y1, x2, y2, used and INK or POINTER, used and 1.6 or 1)
                end
                draw(d.diag, 1, 1, L + 5, T + 5, L - 4, T - 4)
                draw(d.up, 1, 0, L + cell / 2, T + 5, L + cell / 2, T - 5)
                draw(d.left, 0, 1, L + 5, T + cell / 2, L - 5, T + cell / 2)
            end
        end
    end

    if show.path then
        love.graphics.setColor(INK)
        love.graphics.setLineWidth(2)
        if cell >= 14 then
            for k = 0, r.length do
                local p = r.path[k]
                love.graphics.rectangle("line", ox + p[2] * cell + 1, oy + p[1] * cell + 1, cell - 2, cell - 2)
            end
        else
            local points = {}
            for k = 0, r.length do
                points[#points + 1] = ox + (r.path[k][2] + 0.5) * cell
                points[#points + 1] = oy + (r.path[k][1] + 0.5) * cell
            end
            if #points >= 4 then love.graphics.line(points) end
        end
    end

    if activeCell then
        love.graphics.setColor(SELECTION)
        love.graphics.setLineWidth(2.5)
        love.graphics.rectangle("line", ox + activeCell[2] * cell - 1, oy + activeCell[1] * cell - 1, cell + 2, cell + 2)
    end

    if inside(ox, oy, gridW - 0.01, gridH - 0.01) then
        local i, j = math.floor((my - oy) / cell), math.floor((mx - ox) / cell)
        nextCell = { i, j }
        nextColumn = r.onPath[i * (m + 1) + j] or nextColumn
        local F, label = r.F, nil
        if i == 0 or j == 0 then
            label = string.format("F(%d,%d) = %d x gap = %s", i, j, i + j, fmt(F[i][j]))
        else
            local ai, bj = r.a:sub(i, i), r.b:sub(j, j)
            label = string.format("F(%d,%d) = max(diag %s%+g, up %s%+g, left %s%+g) = %s   %s/%s %s", i, j,
                fmt(F[i - 1][j - 1]), r.dirs[i][j].s, fmt(F[i - 1][j]), r.gap, fmt(F[i][j - 1]), r.gap, fmt(F[i][j]),
                ai, bj, ai == bj and "match" or "mismatch")
        end
        ui.hover = { label, mx, my }
    end

    drawLegend(math.max(x, ox - cell - 40), oy + gridH + 20, w)
end

function love.load()
    love.graphics.setBackgroundColor(1, 1, 1)
    love.keyboard.setKeyRepeat(true)
    math.randomseed(os.time())
    ui.loadFonts()
    recompute()
end

function love.draw()
    ui.reset()
    activeColumn, activeCell = nextColumn, nextCell
    nextColumn, nextCell = nil, nil
    if activeColumn and not activeCell then activeCell = result.path[activeColumn] end

    local w, h = love.graphics.getDimensions()
    local top, leftW = 92, 440
    drawHeader(w)
    local inputBottom = drawInput(24, top, leftW)
    love.graphics.setColor(RULE)
    love.graphics.setLineWidth(1)
    love.graphics.line(24, inputBottom + 12, 24 + leftW, inputBottom + 12)
    drawAlignment(24, inputBottom + 26, leftW, h - inputBottom - 46)
    love.graphics.setColor(RULE)
    love.graphics.setLineWidth(1)
    love.graphics.line(24 + leftW + 16, top, 24 + leftW + 16, h - 20)
    drawMatrix(24 + leftW + 32, top, w - leftW - 80, h - top - 20)
    ui.tooltip()
end

function love.mousepressed(mx, my, button)
    if button ~= 1 then return end
    focused = nil
    ui.click(mx, my)
end

function love.textinput(t)
    if not focused then return end
    local added = t:upper():gsub("[^A-Z]", "")
    if #added > 0 then
        focused.value = (focused.value .. added):sub(1, MAX_LENGTH)
        recompute()
    end
end

function love.keypressed(key)
    if focused then
        if key == "backspace" then
            focused.value = focused.value:sub(1, -2)
            recompute()
        elseif key == "v" and love.keyboard.isDown("lctrl", "rctrl") then
            love.textinput(love.system.getClipboardText() or "")
        elseif key == "tab" then
            focused = focused == fields[1] and fields[2] or fields[1]
        elseif key == "return" or key == "escape" then
            focused = nil
        end
    elseif key == "escape" then
        love.event.quit()
    end
end
