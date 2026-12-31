---Draws one line of a quest chain, with its shadow, pattern, color fade and arrow. Prototype, see docs/journey-chain-design.md.
---@class JourneyChainLine
local JourneyChainLine = QuestieLoader:CreateModule("JourneyChainLine")

local tremove = table.remove
local floor, max, min = math.floor, math.max, math.min

---@class JourneyChainLine.Line
---@field x1 number
---@field y1 number
---@field x2 number
---@field y2 number
---@field kind JourneyChainLayout.Kind Solid, dashed or dotted
---@field color number[]
---@field topColor number[]? The color it fades from
---@field hasArrow boolean?
---@field continuesStart boolean? Another line goes on in the same direction
---@field continuesEnd boolean?
---@field textures Texture[]

local ART = "Interface\\AddOns\\Questie\\Icons\\Journey\\chain-"

-- Done, can be done now, not yet
JourneyChainLine.GREEN, JourneyChainLine.GOLD, JourneyChainLine.GRAY = {0.37, 0.60, 0.28}, {1, 0.82, 0}, {0.46, 0.44, 0.42}
local WHITE = {1, 1, 1}
-- Where lines overlap, what can be done now is on top
local SUBLEVELS = {[JourneyChainLine.GRAY] = 1, [JourneyChainLine.GREEN] = 2, [JourneyChainLine.GOLD] = 3}
-- Rows in chain-lines.png, of its 128 pixels. The shadows are in the lower half.
local PATTERN_ROWS = {required = 0, choice = 21, optional = 42}
local PATTERN_HEIGHT, SHADOW_ROW = 20, 64
local FADE_START, FADE_LENGTH = 10, 40

local parent
local freeTextures = {}
-- The size of a screen pixel, and how many of them a line is wide
local pixel, linePixels = 1, 2
local topGradient, bottomGradient

---@param frame Frame Holds all lines
function JourneyChainLine.Initialize(frame)
    parent = frame
    topGradient, bottomGradient = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1)
end

---Has to be called before drawing, since the UI scale can change.
---@return number pixel
function JourneyChainLine.UpdatePixelSize()
    pixel = PixelUtil.GetNearestPixelSize(1, parent:GetEffectiveScale(), 1)
    -- An even number of pixels, so a line is equally wide on both sides of its center
    linePixels = max(2, floor(2 / pixel + 0.5))
    return pixel
end

---@param value number
---@return number value On a whole pixel, so lines are equally sharp everywhere
function JourneyChainLine.Round(value)
    return floor(value / pixel + 0.5) * pixel
end
local _Round = JourneyChainLine.Round

local function _AddTexture(line, layer, sublevel, top, bottom)
    line.textureCount = line.textureCount + 1
    local texture = line.textures[line.textureCount]
    if not texture then
        texture = tremove(freeTextures) or parent:CreateTexture()
        line.textures[line.textureCount] = texture
    end
    texture:SetDrawLayer(layer, sublevel)
    texture:ClearAllPoints()
    texture:SetTexCoord(0, 1, 0, 1)
    texture.top, texture.bottom = top, bottom
    texture:Show()
    return texture
end

local function _DrawPattern(line, y1, y2, row, layer, sublevel, top, bottom, startReach, endReach)
    local texture = _AddTexture(line, layer, sublevel, top, bottom)
    texture:SetTexture(ART .. "lines.png", "REPEAT", "CLAMP")
    local thickness, patternLength = 5 * linePixels * pixel, 16 * linePixels * pixel
    local rowTop, rowBottom = row / 128, (row + PATTERN_HEIGHT) / 128
    local x1, x2 = _Round(line.x1), _Round(line.x2)
    if y1 == y2 then
        local left, right = min(x1, x2) - startReach, max(x1, x2) + endReach
        texture:SetTexCoord(0, (right - left) / patternLength, rowTop, rowBottom)
        texture:SetPoint("TOPLEFT", left, -(y1 - thickness / 2))
        texture:SetSize(right - left, thickness)
    else
        local upper, lower = min(y1, y2) - startReach, max(y1, y2) + endReach
        local length = (lower - upper) / patternLength
        texture:SetTexCoord(0, rowTop, length, rowTop, 0, rowBottom, length, rowBottom)
        texture:SetPoint("TOPLEFT", x1 - thickness / 2, -upper)
        texture:SetSize(thickness, lower - upper)
    end
end

local function _DrawPart(line, y1, y2, topColor, color, continuesStart, continuesEnd)
    local isSolid, half = line.kind == "required", linePixels * pixel / 2
    -- A solid line reaches into its corners. Dashes and dots would look longer there.
    local startReach = isSolid and not continuesStart and half or 0
    local endReach = isSolid and not continuesEnd and half or 0
    -- All shadows are below all lines, so a joint never darkens another line
    _DrawPattern(line, y1, y2, SHADOW_ROW + PATTERN_ROWS[line.kind], "BACKGROUND", 0, WHITE, WHITE, startReach * 2, endReach * 2)
    _DrawPattern(line, y1, y2, PATTERN_ROWS[line.kind], "BORDER", SUBLEVELS[color], topColor, color, startReach, endReach)
end

local function _DrawArrow(line, y)
    local size, x = _Round(10 * linePixels * pixel), _Round(line.x2)
    for index, layer in ipairs({"BORDER", "BACKGROUND"}) do
        local color = index == 1 and line.color or WHITE
        local texture = _AddTexture(line, layer, index == 1 and 4 or 1, color, color)
        texture:SetTexture(ART .. "head.png")
        texture:SetTexCoord(0, 1, (index - 1) / 2, index / 2)
        texture:SetPoint("TOPLEFT", x - size / 2, -(y - size * 0.86))
        texture:SetSize(size, size)
    end
end

---Draws a new line, or an existing one again after it changed.
---@param line JourneyChainLine.Line
function JourneyChainLine.Draw(line)
    line.textures = line.textures or {}
    line.textureCount = 0
    local color, y1, y2 = line.color, _Round(line.y1), _Round(line.y2)
    local endY = line.hasArrow and y2 - 6 * linePixels * pixel or y2 -- Ends inside the arrow
    local continuesStart = line.continuesStart
    if line.topColor and line.topColor ~= color and endY - y1 > 12 then
        -- A short stretch in the color of the line it leaves, the fade, and then its own color into the arrow
        local fadeStart = _Round(y1 + min(FADE_START, (endY - y1) * 0.25))
        local fadeEnd = min(fadeStart + _Round(FADE_LENGTH), _Round(y1 + (endY - y1) * 0.85))
        _DrawPart(line, y1, fadeStart, line.topColor, line.topColor, continuesStart, true)
        _DrawPart(line, fadeStart, fadeEnd, line.topColor, color, true, true)
        y1, continuesStart = fadeEnd, true
    end
    _DrawPart(line, y1, endY, color, color, continuesStart, line.continuesEnd)
    if line.hasArrow then _DrawArrow(line, y2) end

    for index = #line.textures, line.textureCount + 1, -1 do
        local texture = tremove(line.textures)
        texture:Hide()
        freeTextures[#freeTextures + 1] = texture
    end
end

---The gradient carries the alpha, since SetAlpha has no effect on a texture with a gradient.
---@param line JourneyChainLine.Line
---@param alpha number
function JourneyChainLine.SetAlpha(line, alpha)
    for _, texture in ipairs(line.textures) do
        local top, bottom = texture.top, texture.bottom
        topGradient:SetRGBA(top[1], top[2], top[3], alpha)
        bottomGradient:SetRGBA(bottom[1], bottom[2], bottom[3], alpha)
        texture:SetGradient("VERTICAL", bottomGradient, topGradient)
    end
end

---@param line JourneyChainLine.Line
function JourneyChainLine.Release(line)
    for _, texture in ipairs(line.textures) do
        texture:Hide()
        freeTextures[#freeTextures + 1] = texture
    end
    line.textures = {}
end

return JourneyChainLine
