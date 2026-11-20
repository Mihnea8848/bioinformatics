local ui = require("ui")

local TABS = {
    { name = "Restriction digest", view = require("digest") },
    { name = "Transposons", view = require("transposons") },
}
local TAB_FOR_FILE = { ["Exercise2.lua"] = 2, ["transposons.lua"] = 2 }
local current = 1

local function drawTabs(w)
    local x = w - 24
    for i = #TABS, 1, -1 do
        local label = "Exercise " .. i .. "  " .. TABS[i].name
        local font = i == current and ui.fonts.bodyBold or ui.fonts.body
        local tw = font:getWidth(label)
        x = x - tw
        local hot = i == current or ui.inside(x - 8, 12, tw + 16, 30)
        ui.text(label, x, 20, font, hot and ui.INK or ui.GREY)
        if i == current then ui.rule(x, 38, tw, 2) end
        ui.target(x - 8, 12, tw + 16, 30, function() current = i end)
        x = x - 28
    end
end

function love.load(arg)
    love.graphics.setBackgroundColor(1, 1, 1)
    ui.loadFonts()
    local genome
    for _, value in ipairs(arg) do
        if value:match("%.lua$") then
            current = TAB_FOR_FILE[value:match("[^/]+$")] or 1
        else
            genome = value
        end
    end
    TABS[1].view.load(genome)
    TABS[2].view.load()
end

function love.update(dt)
    for _, tab in ipairs(TABS) do tab.view.update(dt) end
end

function love.draw()
    ui.reset()
    local w, h = love.graphics.getDimensions()
    drawTabs(w)
    TABS[current].view.draw(w, h)
    ui.tooltip()
end

function love.mousepressed(mx, my, button)
    if button == 1 then ui.click(mx, my) end
end

function love.wheelmoved(_, dy)
    local view = TABS[current].view
    if view.wheelmoved then view.wheelmoved(dy) end
end

function love.filedropped(file)
    current = 1
    TABS[1].view.filedropped(file:getFilename())
end

function love.keypressed(key)
    local view = TABS[current].view
    if key == "escape" then
        love.event.quit()
    elseif TABS[tonumber(key)] then
        current = tonumber(key)
    elseif view.keypressed then
        view.keypressed(key)
    end
end
