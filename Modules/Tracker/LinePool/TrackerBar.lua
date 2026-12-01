---@class TrackerBar
local TrackerBar = QuestieLoader:CreateModule("TrackerBar")

-- What the bar of a group draws (Icons/originals/tracker/README.md): a header background made from Blizzard's, which only
-- Forever has, upside down so its line runs above the dots, between the quests of the group and the bar; and a dot in the
-- color of each quest behind the bar, made from Blizzard's party dot.
local LINE_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-line.png"
local SHADOW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-shadow.png"
local DOT_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-dot.png"
-- The rows of the line image, each drawn as a whole number of screen pixels.
local LINE_ROWS = 4
-- The header background reaches this far above and below what the bar shows.
local HEADER_MARGIN = 2
-- A dot and the gap between two, in UI units like the rest of the tracker.
local DOT_SIZE = 7
local DOT_GAP = 3
-- More quests than this are this many dots and a number after them for the rest, e.g. "+4".
local MAX_DOTS = 8
local NUMBER_GAP = 4
-- How far the dots go towards white while the mouse is over the bar.
local DOT_HOVER_LIGHTEN = 0.4
-- The number, or "-" on an open bar: light grey, and gold while the mouse is over the bar.
local TEXT_COLOR = "|cFFD9D9D9"
local TEXT_HOVER_COLOR = "|cFFFFD100"

---@class TrackerBarParts
---@field headerLine Texture
---@field headerShadow Texture
---@field dots Texture[] Created as they are needed; the first dotCount are shown.
---@field dotCount number
---@field questColors {r: number, g: number, b: number}[]
---@field text string? The number after the dots, or "-" on an open bar.

---Screen pixels per UI unit where a region is drawn: at a scale of 1 the screen is 768 units high. The same maths as
---PixelUtil.GetPixelToUIUnitFactor in Blizzard_SharedXML/PixelUtil.lua, copied rather than called, since Forever 1.60.1
---deprecates the rest of PixelUtil. That file calls GetPhysicalScreenSize on every client Questie supports: classic_era
---1.15.9, classic_anniversary 2.5.6, classic_titan 3.80.2, classic 5.5.4 and forever 1.60.1.
---@param region Region
---@return number
local function _GetPixelsPerUnit(region)
    local _, physicalHeight = GetPhysicalScreenSize()
    local unitsPerPixel = 768 / physicalHeight
    return region:GetEffectiveScale() / unitsPerPixel
end

---A size in UI units made a whole number of screen pixels, at least one. Snapping to the pixel grid draws a texture that
---isn't a pixel bigger or smaller depending on where it lands, or a row of its image twice.
---@param units number
---@param pixelsPerUnit number
---@return number units
local function _OnWholePixels(units, pixelsPerUnit)
    return math.max(1, math.floor(units * pixelsPerUnit + 0.5)) / pixelsPerUnit
end

---A texture that snaps fully to the pixel grid. The tracker's lines are in a scroll frame, where the default texel
---snapping bias of 0.3 leaves a thin line or a small dot smeared over two rows of pixels whenever its line frame sits
---between two (measured in game).
---SetSnapToPixelGrid and SetTexelSnappingBias are on every client Questie supports: NineSlice.lua in Blizzard_SharedXML
---calls them on classic_era 1.15.9, classic_anniversary 2.5.6, classic_titan 3.80.2, classic 5.5.4 and forever 1.60.1.
---@param line TrackerLineFrame
---@param layer string
---@param file string
---@return Texture
local function _CreateTexture(line, layer, file)
    local texture = line:CreateTexture(nil, layer)
    texture:SetTexture(file)
    texture:SetSnapToPixelGrid(true)
    texture:SetTexelSnappingBias(1)
    return texture
end

---Tints the dots in the colors of their quests, lighter while the mouse is over the bar, and colors the text.
---@param line TrackerLineFrame
---@param isHovered boolean
local function _ShowColors(line, isHovered)
    local bar = line.bar
    local lighten = isHovered and DOT_HOVER_LIGHTEN or 0
    for i = 1, bar.dotCount do
        local color = bar.questColors[i]
        bar.dots[i]:SetVertexColor(color.r + (1 - color.r) * lighten, color.g + (1 - color.g) * lighten, color.b + (1 - color.b) * lighten)
    end
    line.label:SetText(bar.text and ((isHovered and TEXT_HOVER_COLOR or TEXT_COLOR) .. bar.text .. "|r") or "")
end

---Draws the header background: its line on top, each row of its image a whole number of pixels, and its shadow
---squeezed into the rest of the bar.
---@param line TrackerLineFrame
---@param pixelsPerUnit number
---@param marginLeft number Where the quest titles start.
local function _DrawHeaderBackground(line, pixelsPerUnit, marginLeft)
    local headerLine, headerShadow = line.bar.headerLine, line.bar.headerShadow
    local lineHeight = LINE_ROWS * _OnWholePixels(1, pixelsPerUnit)
    headerLine:ClearAllPoints()
    headerLine:SetPoint("TOPLEFT", line, "TOPLEFT", marginLeft, HEADER_MARGIN)
    headerLine:SetPoint("RIGHT", line, "RIGHT")
    headerLine:SetHeight(lineHeight)
    headerLine:Show()
    headerShadow:SetHeight(line.label:GetHeight() + 2 * HEADER_MARGIN - lineHeight)
    headerShadow:Show()
end

---Draws the bar of a group on a line: the header background and a dot in the color of each quest behind the bar, at most
---MAX_DOTS with the number of the rest after them, or "-" while the quests are shown. They sit in the middle of the room
---the quest titles take, where the player aims to open the bar, anchored to the line so they follow its width.
---@param line TrackerLineFrame
---@param questColors {r: number, g: number, b: number}[] The colors of the quests behind the bar, in their order.
---@param isOpen boolean The quests behind the bar are shown.
---@param marginLeft number Where the quest titles start.
---@return number contentWidth How wide the dots and the text after them are, in units.
function TrackerBar.Draw(line, questColors, isOpen, marginLeft)
    local bar = line.bar
    if not bar then
        bar = {
            headerLine = _CreateTexture(line, "BACKGROUND", LINE_TEXTURE),
            headerShadow = _CreateTexture(line, "BACKGROUND", SHADOW_TEXTURE),
            dots = {},
        }
        bar.headerShadow:SetPoint("TOPLEFT", bar.headerLine, "BOTTOMLEFT")
        bar.headerShadow:SetPoint("TOPRIGHT", bar.headerLine, "BOTTOMRIGHT")
        line.bar = bar
    end
    bar.questColors = questColors
    bar.dotCount = isOpen and 0 or math.min(#questColors, MAX_DOTS)
    if isOpen then
        bar.text = "-"
    elseif #questColors > MAX_DOTS then
        bar.text = "+" .. (#questColors - MAX_DOTS)
    else
        bar.text = nil
    end

    for i = 1, bar.dotCount do
        bar.dots[i] = bar.dots[i] or _CreateTexture(line, "ARTWORK", DOT_TEXTURE)
        bar.dots[i]:Show()
    end
    -- A line of the pool that was a bar with more dots before
    for i = bar.dotCount + 1, #bar.dots do
        bar.dots[i]:Hide()
    end
    _ShowColors(line, false)

    local pixelsPerUnit = _GetPixelsPerUnit(line)
    _DrawHeaderBackground(line, pixelsPerUnit, marginLeft)

    local dotSize, dotGap = _OnWholePixels(DOT_SIZE, pixelsPerUnit), _OnWholePixels(DOT_GAP, pixelsPerUnit)
    local dotsWidth = bar.dotCount > 0 and (bar.dotCount * (dotSize + dotGap) - dotGap) or 0
    local textWidth = bar.text and line.label:GetUnboundedStringWidth() or 0
    local contentWidth = bar.text and bar.dotCount > 0 and (dotsWidth + NUMBER_GAP + textWidth) or math.max(dotsWidth, textWidth)
    local contentLeft = marginLeft / 2 - contentWidth / 2

    -- The dots in the middle of the label's height, and the text after them
    local dotsTop = -(line.label:GetHeight() - dotSize) / 2
    for i = 1, bar.dotCount do
        local dot = bar.dots[i]
        dot:ClearAllPoints()
        dot:SetPoint("TOPLEFT", line, "TOP", contentLeft + (i - 1) * (dotSize + dotGap), dotsTop)
        dot:SetSize(dotSize, dotSize)
    end
    line.label:SetWidth(textWidth + 2)
    line.label:ClearAllPoints()
    line.label:SetPoint("TOPLEFT", line, "TOP", contentLeft + (bar.dotCount > 0 and (dotsWidth + NUMBER_GAP) or 0), 0)

    return contentWidth
end

---Lights the bar up while the mouse is over it: the dots lighter and the text gold.
---@param line TrackerLineFrame A line TrackerBar.Draw drew a bar on
---@param isHovered boolean
function TrackerBar.SetHovered(line, isHovered)
    _ShowColors(line, isHovered)
end

---Hides what a bar drew on a line of the pool, which shows something else now.
---@param line TrackerLineFrame
function TrackerBar.Hide(line)
    local bar = line.bar
    if not bar then
        return
    end
    bar.headerLine:Hide()
    bar.headerShadow:Hide()
    for _, dot in ipairs(bar.dots) do
        dot:Hide()
    end
end
