---Spacing shared by the idle and selected tracker on Forever's controller UI.
---@class GamepadTrackerLayout
local GamepadTrackerLayout = QuestieLoader:CreateModule("GamepadTrackerLayout")

---@type TrackerLayout
local TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")

local ITEM_PADDING = 4
local LABEL_INSET = 3
local LIST_LEFT_INSET, LIST_RIGHT_INSET = 16, 12

---@param line TrackerLineFrame
---@param sublevel number
---@param ... number RGBA
---@return Texture
local function _CreateStroke(line, sublevel, ...)
    local stroke = line:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    stroke:SetColorTexture(...)
    stroke:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0))
    -- Round the thickness once. Snapping both edges again made a one-unit rule
    -- alternate between one and two pixels on Forever (SharedXML PixelUtil and NineSlice).
    stroke:SetSnapToPixelGrid(false)
    stroke:SetTexelSnappingBias(0)
    return stroke
end

---@param line TrackerLineFrame
local function _HideRule(line)
    if line.headingRule then
        line.headingRule:Hide()
        line.headingShadow:Hide()
    end
end

---@param line TrackerLineFrame
---@param width number
local function _Heading(line, width)
    local label = line.label
    line:SetHeight(label:GetHeight() + 6)
    local ruleWidth = width - LIST_LEFT_INSET - LIST_RIGHT_INSET
    if ruleWidth <= 0 then return _HideRule(line) end

    if not line.headingRule then
        line.headingRule = _CreateStroke(line, 0, 1, 0.81, 0.47, 0.65)
        line.headingShadow = _CreateStroke(line, -1, 0, 0, 0, 0.5)
    end
    local scale = line:GetEffectiveScale()
    -- The gap below the text and the shadow offset stay one physical pixel
    -- even when the stroke rounds to several pixels.
    local pixel = PixelUtil.GetPixelToUIUnitFactor() / scale
    local thickness = PixelUtil.GetNearestPixelSize(1, scale, 1)
    local rule, shadow = line.headingRule, line.headingShadow
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -pixel)
    rule:SetSize(ruleWidth, thickness)
    rule:Show()

    shadow:ClearAllPoints()
    shadow:SetPoint("TOPLEFT", rule, "TOPLEFT", pixel, -pixel)
    shadow:SetSize(ruleWidth, thickness)
    shadow:Show()
end

---@param region Region
---@param y number
local function _MoveDown(region, y)
    local point, parent, relative, x = region:GetPoint()
    region:ClearAllPoints()
    region:SetPoint(point, parent, relative, x, -y)
end

---@param line TrackerLineFrame
---@param item Button?
---@return boolean
local function _Attached(line, item)
    return item and item:IsShown() and item:GetParent() == line
end

---@param line TrackerLineFrame
---@param firstObjective TrackerLineFrame?
---@param padding number
---@param margins TrackerMargins
local function _Title(line, firstObjective, padding, margins)
    local height = line.label:GetHeight() + 2 * LABEL_INSET
    local primary = _Attached(line, line.Button)
    local secondary = _Attached(line, line.altButton)
    if primary or secondary then
        -- Centre the item beside the title and first objective. More objectives
        -- must not move the button away from its title.
        local itemHeight = (primary and line.Button or line.altButton):GetHeight()
        local extra = firstObjective and firstObjective.label:GetHeight() + 2 or 0
        height = math.max(height, itemHeight + 2 * ITEM_PADDING - extra)
        local inset = math.floor((height + extra - itemHeight) / 2)
        if primary then _MoveDown(line.Button, inset) end
        if secondary then _MoveDown(line.altButton, inset) end
    end

    local y = math.floor((height - line.label:GetHeight()) / 2)
    local indent = secondary and margins.itemButtonSize or 0
    line.label:ClearAllPoints()
    line.label:SetPoint("TOPLEFT", line, "TOPLEFT", margins.quest + LABEL_INSET + indent, -y)
    _MoveDown(line.expandQuest, y - 1)
    _MoveDown(line.questFocus, y - 1)
    _MoveDown(line.playButton, y + math.floor(line.label:GetHeight() / 2))
    line:SetHeight(height + padding)
end

---Run after wrapping. Always measure from the label, as resizing can format
---the same pooled lines again without rebuilding them.
---@param pool TrackerLinePool
---@param width number
function GamepadTrackerLayout.Format(pool, width)
    local count = pool.GetHighestIndex()
    local margins = TrackerLayout.GetMargins()
    -- All other lines are stacked on the first. Leave room inside the gold edge.
    local first = pool.GetFirstLine()
    first:ClearAllPoints()
    first:SetPoint("TOPLEFT", first:GetParent(), "TOPLEFT", LIST_LEFT_INSET, 0)
    for i = 1, count do
        local line = pool.GetLine(i)
        if line.mode == "zone" then
            _Heading(line, width)
        else
            _HideRule(line)
            if line.onClickMode == "quest" then
                local following = i < count and pool.GetLine(i + 1)
                local objective = following and following.mode == "objective" and following.Quest == line.Quest and following
                local padding = not objective and i < count and Questie.db.profile.trackerQuestPadding or 0
                if line.mode == "quest" then
                    _Title(line, objective, padding, margins)
                elseif line.mode == "objective" then
                    line:SetHeight(line.label:GetHeight() + 2 + padding)
                end
            end
        end
    end
end
