---@class GamepadTrackerView
local GamepadTrackerView = QuestieLoader:CreateModule("GamepadTrackerView")

---@type GamepadTrackerPanel
local Panel = QuestieLoader:ImportModule("GamepadTrackerPanel")
---@type TrackerLayout
local TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")

local backdrop, highlight, band, outline

local function _CreateBackdrop()
    -- Leave the player's backdrop and fade settings alone. The header is at
    -- the base frame's level, above BackdropTemplate's background and border.
    local base = TrackerLayout.GetBaseFrame()
    backdrop = CreateFrame("Frame", "QuestieGamepadTrackerBackdrop", base, "BackdropTemplate")
    backdrop:SetFrameLevel(base:GetFrameLevel())
    backdrop:SetAllPoints(base)
    backdrop:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    backdrop:SetBackdropColor(0.063, 0.055, 0.047, 0.70)
    backdrop:SetBackdropBorderColor(0.85, 0.69, 0.43, 0.85)
end

---@param parent Frame
---@param layer string
---@param opacity number
local function _Gold(parent, layer, opacity)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(1, 0.74, 0.24, opacity)
    return texture
end

---@param child Frame
local function _CreateSelection(child)
    -- The cursor belongs to the scroll child, below the text and item buttons.
    -- Nothing secure is parented or anchored to it, so it can hide in combat.
    highlight = CreateFrame("Frame", "QuestieGamepadTrackerSelection", child)
    highlight:SetFrameLevel(child:GetFrameLevel())
    band = CreateFrame("Frame", nil, highlight)
    band:SetAllPoints()
    band:SetFrameLevel(child:GetFrameLevel())
    local fill = _Gold(band, "BACKGROUND", 0.29)
    fill:SetAllPoints()
    fill:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0))
    for _, edge in ipairs({"TOP", "BOTTOM"}) do
        local rule = _Gold(band, "BORDER", 0.65)
        rule:SetPoint(edge .. "LEFT")
        rule:SetPoint(edge .. "RIGHT")
        rule:SetHeight(1)
        rule:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0))
    end
    local stripe = _Gold(band, "ARTWORK", 0.88)
    stripe:SetPoint("TOPLEFT")
    stripe:SetPoint("BOTTOMLEFT")
    stripe:SetWidth(2)

    -- A small solid diamond, with enough contrast on a transparent tracker.
    for i = -3, 3 do
        local pixel = _Gold(highlight, "OVERLAY", 1)
        pixel:SetPoint("CENTER", highlight, "LEFT", -5, i)
        pixel:SetSize(8 - math.abs(i) * 2, 1)
    end
    -- The button sits above the cursor. Only the two-unit rim remains visible.
    outline = _Gold(highlight, "OVERLAY", 1)
    outline:SetAllPoints()
end

---@param scroll ScrollFrame
---@param row GamepadTrackerRow
---@param jumpGroup GamepadTrackerGroup?
local function _ScrollIntoView(scroll, row, jumpGroup)
    local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    local top, bottom = row.top, row.bottom
    if row.item then
        local itemTop = row.top - select(5, row.item:GetPoint())
        top = math.max(0, itemTop - 3)
        bottom = itemTop + row.item:GetHeight() + 3
    elseif jumpGroup then
        -- Prefer the whole group. If it is taller than the viewport, start
        -- at its heading unless that would cut off the selected title.
        top = jumpGroup.top
        local firstScreenBottom = math.min(jumpGroup.bottom, top + height)
        bottom = math.max(row.top + math.min(height, row.line:GetHeight()), firstScreenBottom)
    else
        bottom = math.min(bottom, top + height)
    end
    local target = math.max(bottom - height, math.min(offset, top))
    -- Back from Actions can expand the viewport beyond the old scroll limit.
    target = math.min(target, scroll:GetVerticalScrollRange())
    if target ~= offset then scroll:SetVerticalScroll(target) end
end

---@param child Frame
---@param row GamepadTrackerRow
local function _Select(child, row)
    highlight:ClearAllPoints()
    band:SetShown(not row.item)
    outline:SetShown(row.item ~= nil)
    if row.item then
        -- Anchor to the actual button, including the second item and the line inset.
        highlight:SetPoint("TOPLEFT", row.item, "TOPLEFT", -2, 2)
        highlight:SetPoint("BOTTOMRIGHT", row.item, "BOTTOMRIGHT", 2, -2)
    else
        local bottom = row.bottom
        if row.objective then
            -- The last objective's row also includes the gap before the next quest.
            bottom = row.top + row.line.label:GetHeight() + 1
            highlight:SetPoint("TOPLEFT", row.line.label, "TOPLEFT", -4, 1)
        else
            highlight:SetPoint("TOPLEFT", child, "TOPLEFT", 9, -row.top)
        end
        highlight:SetPoint("BOTTOMRIGHT", child, "TOPRIGHT", -8, -bottom)
    end
    highlight:Show()
end

---@class GamepadTrackerDisplay
---@field row GamepadTrackerRow
---@field index integer
---@field count integer
---@field showAll boolean
---@field primary string
---@field left GamepadTrackerRow?
---@field right GamepadTrackerRow?
---@field jumps GamepadTrackerJumps?
---@field jumpGroup GamepadTrackerGroup?
---@field preview TrackerPreview?
---@field itemName string?
---@field canUse boolean?
---@field restricted boolean?
---@field message string?
---@field menu TrackerMenuAction[]?
---@field actionIndex integer?

---@param scroll ScrollFrame
---@param display GamepadTrackerDisplay
function GamepadTrackerView.Show(scroll, display)
    local child = scroll:GetScrollChild()
    if not highlight then
        _CreateBackdrop()
        _CreateSelection(child)
    end
    backdrop:Show()
    Panel.Show(scroll, display)
    _ScrollIntoView(scroll, display.row, display.jumpGroup)
    _Select(child, display.row)
end

function GamepadTrackerView.Hide()
    if backdrop then backdrop:Hide() end
    if highlight then highlight:Hide() end
    Panel.Hide()
end
