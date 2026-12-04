local ui = {
    fonts = {}, targets = {}, hover = nil,
    INK = { 0.1, 0.1, 0.1 }, GREY = { 0.42, 0.42, 0.42 }, RULE = { 0.8, 0.8, 0.8 }, SHADE = { 0.94, 0.94, 0.94 },
    ERROR = { 0.75, 0.15, 0.1 }, SELECTION = { 1, 0.78, 0.2 }, HIGHLIGHT = { 1, 0.93, 0.62 },
}
local FONT_DIR = "/usr/share/fonts/liberation/"

function ui.commas(n)
    return (tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

function ui.plural(n, word)
    return ui.commas(n) .. " " .. word .. (n == 1 and "" or "s")
end

function ui.text(str, x, y, font, color, align, width)
    love.graphics.setFont(font)
    love.graphics.setColor(color)
    love.graphics.printf(str, x, y, width or 10000, align or "left")
end

function ui.fit(str, font, width)
    if font:getWidth(str) <= width then return str end
    while #str > 0 and font:getWidth(str .. "...") > width do str = str:sub(1, -2) end
    return str .. "..."
end

function ui.rule(x, y, w, weight, color)
    love.graphics.setColor(color or ui.INK)
    love.graphics.setLineWidth(weight)
    love.graphics.line(x, y, x + w, y)
end

function ui.inside(x, y, w, h)
    local mx, my = love.mouse.getPosition()
    return mx >= x and mx <= x + w and my >= y and my <= y + h
end

function ui.niceStep(length, count)
    local raw = length / count
    local power = 10 ^ math.floor(math.log10(raw))
    for _, m in ipairs({ 1, 2, 5, 10 }) do
        if m * power >= raw then return m * power end
    end
end

function ui.heading(letter, title, x, y, w, note)
    ui.text(letter, x, y, ui.fonts.heading, ui.INK)
    ui.text(title, x + 22, y, ui.fonts.heading, ui.INK)
    if note then ui.text(note, x, y + 3, ui.fonts.small, ui.GREY, "right", w) end
end

function ui.checkbox(x, y, checked)
    love.graphics.setColor(ui.INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, 12, 12)
    if checked then
        love.graphics.setLineWidth(2)
        love.graphics.line(x + 3, y + 6.5, x + 5.5, y + 9.5, x + 10, y + 3)
    end
end

function ui.target(x, y, w, h, action)
    ui.targets[#ui.targets + 1] = { x = x, y = y, w = w, h = h, action = action }
end

function ui.button(label, right, y, action)
    local w, h = ui.fonts.body:getWidth(label) + 24, 24
    local x = right - w
    if ui.inside(x, y, w, h) then
        love.graphics.setColor(ui.SHADE)
        love.graphics.rectangle("fill", x, y, w, h)
    end
    love.graphics.setColor(ui.INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1)
    ui.text(label, x, y + 5, ui.fonts.body, ui.INK, "center", w)
    ui.target(x, y, w, h, action)
end

function ui.reset()
    for i = #ui.targets, 1, -1 do ui.targets[i] = nil end
    ui.hover = nil
end

function ui.click(mx, my)
    for _, target in ipairs(ui.targets) do
        if mx >= target.x and mx <= target.x + target.w and my >= target.y and my <= target.y + target.h then
            return target.action()
        end
    end
end

function ui.tooltip()
    if not ui.hover then return end
    local label, mx, my = ui.hover[1], ui.hover[2], ui.hover[3]
    local tw = ui.fonts.monoSmall:getWidth(label) + 14
    local tx = math.min(mx + 12, love.graphics.getWidth() - tw - 8)
    love.graphics.setColor(1, 1, 1)
    love.graphics.rectangle("fill", tx, my + 14, tw, 22)
    love.graphics.setColor(ui.INK)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", tx + 0.5, my + 14.5, tw, 22)
    ui.text(label, tx + 7, my + 18, ui.fonts.monoSmall, ui.INK)
end

local function loadFont(name, size)
    local file = io.open(FONT_DIR .. name, "rb")
    if not file then
        local bundled = "fonts/" .. name
        return love.filesystem.getInfo(bundled) and love.graphics.newFont(bundled, size) or love.graphics.newFont(size)
    end
    local data = love.filesystem.newFileData(file:read("*a"), name)
    file:close()
    return love.graphics.newFont(love.font.newTrueTypeRasterizer(data, size))
end

function ui.loadFonts()
    ui.fonts.title = loadFont("LiberationSerif-Bold.ttf", 24)
    ui.fonts.heading = loadFont("LiberationSerif-Bold.ttf", 16)
    ui.fonts.caption = loadFont("LiberationSerif-Italic.ttf", 13)
    ui.fonts.body = loadFont("LiberationSans-Regular.ttf", 13)
    ui.fonts.bodyBold = loadFont("LiberationSans-Bold.ttf", 13)
    ui.fonts.small = loadFont("LiberationSans-Regular.ttf", 11)
    ui.fonts.smallBold = loadFont("LiberationSans-Bold.ttf", 11)
    ui.fonts.mono = loadFont("LiberationMono-Regular.ttf", 13)
    ui.fonts.monoSmall = loadFont("LiberationMono-Regular.ttf", 12)
end

return ui
