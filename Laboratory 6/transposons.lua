local ui = require("ui")
local te = require("Exercise2")
local text, fit, rule, inside, heading = ui.text, ui.fit, ui.rule, ui.inside, ui.heading
local commas, plural = ui.commas, ui.plural
local fonts = ui.fonts
local INK, GREY, RULE, SHADE, ERROR, HIGHLIGHT = ui.INK, ui.GREY, ui.RULE, ui.SHADE, ui.ERROR, ui.HIGHLIGHT

local PALETTE = {
    { 0.84, 0.37, 0.00 }, { 0.00, 0.45, 0.70 }, { 0.00, 0.62, 0.45 },
    { 0.90, 0.62, 0.00 }, { 0.80, 0.47, 0.65 }, { 0.34, 0.71, 0.91 },
}
local ROW, LINE = 20, 18

local sequence, planted, found, irOwner = "", {}, {}, {}
local gc, maxLevel, selected, hoveredBase, progress = 0, 0, nil, nil, 0

local function colorOf(i)
    return found[i].case and PALETTE[(i - 1) % #PALETTE + 1] or GREY
end

local function fade(color, alpha)
    return { color[1], color[2], color[3], alpha }
end

local function generate()
    sequence, planted = te.generate()
    found = te.detect(sequence)
    te.arrange(found)
    te.compare(planted, found)
    gc = select(2, sequence:gsub("[GC]", "")) / #sequence * 100

    irOwner = {}
    for i, e in ipairs(found) do
        for p = e.start, e.start + e.irLength - 1 do irOwner[p] = i end
        for p = e.stop - e.irLength + 1, e.stop do irOwner[p] = i end
    end

    local ends = {}
    maxLevel = 0
    for _, e in ipairs(found) do
        local level = 0
        while ends[level] and ends[level] >= e.start do level = level + 1 end
        ends[level], e.level = e.stop, level
        maxLevel = math.max(maxLevel, level)
    end
    selected, progress = nil, 0
end

local function innermost(p)
    local best
    for i, e in ipairs(found) do
        if e.start <= p and p <= e.stop and (not best or e.length < found[best].length) then best = i end
    end
    return best
end

local function drawHeader(w)
    text("Transposable Element Detection", 24, 16, fonts.title, INK)
    local info = string.format("Synthetic sequence: %s bp     GC content: %.1f%%     Inverted repeats: %d-%d bp, at least %d bp apart",
        commas(#sequence), gc, te.IR_MIN, te.IR_MAX, te.MIN_GAP)
    text(fit(info, fonts.body, w - 260), 24, 50, fonts.body, GREY)
    ui.button("New random sequence", w - 24, 46, generate)
    rule(24, 76, w - 48, 1.5)
end

local function arrow(a, b, y, direction)
    local head = math.min(6, (b - a) / 2)
    if direction > 0 then
        love.graphics.polygon("fill", a, y - 5, b - head, y - 5, b, y, b - head, y + 5, a, y + 5)
    else
        love.graphics.polygon("fill", b, y - 5, a + head, y - 5, a, y, a + head, y + 5, b, y + 5)
    end
end

local function dashedV(x, y1, y2)
    for y = y1, y2, 6 do love.graphics.line(x, y, x, math.min(y + 3, y2)) end
end

local function drawMap(x, y, w, h)
    heading("A", "Element map", x, y, w, "arrows mark the inverted repeats; click an element to select it")
    local left, right, length = x + 8, x + w - 30, #sequence
    local function edge(p) return left + (p - 1) / length * (right - left) end
    local baseY = y + h - 26

    love.graphics.setColor(INK)
    love.graphics.setLineWidth(1)
    love.graphics.line(left, baseY, right, baseY)
    local step = ui.niceStep(length, 10)
    for value = 0, length, step / 5 do
        local tx = edge(value + 1)
        local major = value % step == 0
        love.graphics.setColor(INK)
        love.graphics.line(tx, baseY, tx, baseY + (major and 6 or 3))
        if major then text(commas(value), tx - 40, baseY + 8, fonts.monoSmall, INK, "center", 80) end
    end
    text("bp", right + 8, baseY - 7, fonts.small, GREY)

    local eased, mx, my = 1 - (1 - progress) ^ 3, love.mouse.getPosition()
    local levelH = math.min(34, (baseY - y - 60) / (maxLevel + 1))
    for i, e in ipairs(found) do
        local color = colorOf(i)
        local x1, x2 = edge(e.start), edge(e.stop + 1)
        local ia, ib = edge(e.start + e.irLength), edge(e.stop - e.irLength + 1)
        local ey = baseY - (24 + e.level * levelH) * eased

        if selected == i then
            love.graphics.setColor(HIGHLIGHT)
            love.graphics.rectangle("fill", x1 - 4, ey - 20, x2 - x1 + 8, 30)
        end
        love.graphics.setColor(RULE)
        love.graphics.setLineWidth(1)
        dashedV(x1, ey + 6, baseY)
        dashedV(x2, ey + 6, baseY)
        love.graphics.setColor(color)
        love.graphics.setLineWidth(1.5)
        love.graphics.line(ia, ey, ib, ey)
        arrow(x1, ia, ey, 1)
        arrow(ib, x2, ey, -1)
        text("#" .. i, x1, ey - 19, fonts.small, INK)

        if progress == 1 and inside(x1 - 2, ey - 10, x2 - x1 + 4, 20) then
            ui.hover = { string.format("#%d  %s-%s  %s bp, IR %d bp", i, commas(e.start), commas(e.stop), commas(e.length), e.irLength), mx, my }
        end
        ui.target(x1 - 2, ey - 10, x2 - x1 + 4, 20, function() selected = i end)
    end
end

local function drawTable(x, y, w, h)
    heading("B", "Detected transposable elements", x, y, w, plural(#found, "element"))
    local top = y + 30
    local columns = {
        { "No.", 0, 40, "right" }, { "Start", 40, 96, "right" }, { "End", 96, 152, "right" },
        { "Length (bp)", 152, 232, "right" }, { "IR (bp)", 232, 286, "right" },
        { "Left inverted repeat", 298, 430, "left" }, { "Arrangement", 430, w - 104, "left" }, { "Planted as", w - 104, w, "left" },
    }
    local function cell(value, column, cy, font, color)
        local width = column[3] - column[2] - 8
        text(fit(value, font, width), x + column[2], cy, font, color, column[4], width)
    end
    rule(x, top, w, 1.2)
    for _, column in ipairs(columns) do cell(column[1], column, top + 5, fonts.smallBold, INK) end
    rule(x, top + 24, w, 0.8)

    for i, e in ipairs(found) do
        local ry = top + 26 + (i - 1) * ROW
        if selected == i or inside(x, ry, w, ROW) then
            love.graphics.setColor(selected == i and HIGHLIGHT or SHADE)
            love.graphics.rectangle("fill", x, ry, w, ROW)
        end
        love.graphics.setColor(colorOf(i))
        love.graphics.rectangle("fill", x + 4, ry + 6, 8, 8)
        local values = { tostring(i), commas(e.start), commas(e.stop), commas(e.length), tostring(e.irLength), e.ir }
        for c = 1, 6 do cell(values[c], columns[c], ry + 3, fonts.monoSmall, INK) end
        cell(e.arrangement, columns[7], ry + 3, fonts.body, INK)
        cell(e.case or "not planted", columns[8], ry + 3, fonts.body, e.case and INK or ERROR)
        ui.target(x, ry, w, ROW, function() selected = i end)
    end
    local bottom = top + 26 + #found * ROW + 2
    rule(x, bottom, w, 1.2)

    local exact = 0
    for _, e in ipairs(found) do
        if e.case then exact = exact + 1 end
    end
    local perfect = exact == #planted and exact == #found
    local summary = string.format("Planted: %d elements (two sequential, a nested pair, an overlapping pair). Recovered exactly: %d of %d.%s",
        #planted, exact, #planted, #found > exact and "  Not planted: " .. (#found - exact) .. "." or "")
    text(summary, x, bottom + 10, fonts.body, perfect and INK or ERROR, "left", w)
    text("Detection: every " .. te.IR_MIN .. "-mer is paired with a downstream copy of its reverse complement that starts at least "
        .. te.MIN_GAP .. " bp after it ends; each pair is extended outwards and inwards to the maximal inverted repeat. "
        .. "An element runs from the first base of its left repeat to the last base of its right repeat (length = End - Start + 1). "
        .. "Elements that share bases are reported as nested (contains / inside) or overlapping.",
        x, bottom + 34, fonts.caption, GREY, "left", w)
end

local function drawSequence(x, y, w, h)
    heading("C", "Sequence", x, y, w, "5' to 3'; inverted repeats shaded")
    local font = fonts.monoSmall
    local cw = font:getWidth("A")
    local numberW = cw * 5
    local per = math.max(10, math.floor((w - numberW) / (cw * 1.1) / 10) * 10)
    local top, rows = y + 32, math.ceil(#sequence / per)
    local sel, mx, my = selected and found[selected], love.mouse.getPosition()

    hoveredBase = nil
    love.graphics.setScissor(x, top - 2, w, h - 30)
    for row = 0, rows - 1 do
        local first, ry = row * per + 1, top + row * LINE
        local last = math.min(first + per - 1, #sequence)
        text(tostring(first), x, ry + 1, font, GREY, "right", numberW - cw)
        for p = first, last do
            local k = p - first
            local bx = x + numberW + (k + math.floor(k / 10)) * cw
            local owner = irOwner[p]
            if sel and p >= sel.start and p <= sel.stop then
                love.graphics.setColor(HIGHLIGHT)
                love.graphics.rectangle("fill", bx, ry, cw + ((k % 10 == 9 and p < sel.stop) and cw or 0), LINE)
            end
            if owner then
                love.graphics.setColor(fade(colorOf(owner), owner == selected and 0.55 or 0.28))
                love.graphics.rectangle("fill", bx, ry + 1, cw, LINE - 2)
            end
            if inside(bx, ry, cw, LINE) then hoveredBase = p end
        end
        local groups = {}
        for g = first, last, 10 do groups[#groups + 1] = sequence:sub(g, math.min(g + 9, last)) end
        text(table.concat(groups, " "), x + numberW, ry + 1, font, INK)
    end
    love.graphics.setScissor()

    if hoveredBase then
        local owner, around = irOwner[hoveredBase], innermost(hoveredBase)
        local label = "Position " .. hoveredBase
        if owner then
            label = label .. "  " .. (hoveredBase <= found[owner].start + found[owner].irLength - 1 and "left" or "right") .. " IR of #" .. owner
        elseif around then
            label = label .. "  inside #" .. around
        end
        ui.hover = { label, mx, my }
    end
    ui.target(x + numberW, top, w - numberW, rows * LINE, function()
        if hoveredBase then selected = innermost(hoveredBase) end
    end)
end

local M = {}

function M.load()
    generate()
end

function M.update(dt)
    progress = math.min(1, progress + dt / 0.9)
end

function M.draw(w, h)
    drawHeader(w)
    local top, mapH = 92, math.min(220, 104 + (maxLevel + 1) * 34)
    drawMap(24, top, w - 48, mapH)
    love.graphics.setColor(RULE)
    love.graphics.setLineWidth(1)
    love.graphics.line(24, top + mapH + 10, w - 24, top + mapH + 10)

    local lower = top + mapH + 24
    local tableW = math.floor((w - 80) * 0.56)
    drawTable(24, lower, tableW, h - lower - 20)
    love.graphics.setColor(RULE)
    love.graphics.line(24 + tableW + 16, lower, 24 + tableW + 16, h - 20)
    drawSequence(24 + tableW + 32, lower, w - 80 - tableW, h - lower - 20)
end

function M.keypressed(key)
    if key == "r" then generate() end
end

return M
