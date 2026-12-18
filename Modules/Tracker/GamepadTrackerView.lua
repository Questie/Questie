---@class GamepadTrackerView
local GamepadTrackerView = QuestieLoader:CreateModule("GamepadTrackerView")

---@type GamepadButtons
local GamepadButtons = QuestieLoader:ImportModule("GamepadButtons")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local highlight, tooltip

local function _CreateView()
    -- A secure quest item can protect the tracker. Keep both overlays independent so combat
    -- can always hide them, even when it cannot change the tracker or its scroll position.
    highlight = CreateFrame("Frame", nil, UIParent)
    highlight:SetFrameStrata("HIGH")
    local fill = highlight:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(1, 0.78, 0.18, 0.18)
    local marker = highlight:CreateTexture(nil, "ARTWORK")
    marker:SetPoint("TOPLEFT")
    marker:SetPoint("BOTTOMLEFT")
    marker:SetWidth(3)
    marker:SetColorTexture(1, 0.82, 0.22, 1)

    tooltip = CreateFrame("GameTooltip", "QuestieGamepadTrackerTooltip", UIParent, "GameTooltipTemplate")
    tooltip:SetClampedToScreen(true)
end

---@param scroll ScrollFrame
---@param row GamepadTrackerRow
local function _SelectRow(scroll, row)
    -- Use the same stacked line heights as QuestieTracker:UpdateHeight. Offscreen lines can
    -- have no resolved screen position until the scroll frame has rendered the next frame.
    local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    local lineHeight = math.min(height, row.line:GetHeight())
    local target = math.max(row.top + lineHeight - height, math.min(offset, row.top))
    if target ~= offset then scroll:SetVerticalScroll(target) end

    local scale = scroll:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local x = scroll:GetLeft() * scale
    local y = (scroll:GetTop() - row.top + scroll:GetVerticalScroll()) * scale
    highlight:ClearAllPoints()
    highlight:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    highlight:SetSize(scroll:GetWidth() * scale, lineHeight * scale)
    highlight:Show()

    tooltip:SetOwner(highlight, "ANCHOR_NONE")
    tooltip:ClearAllPoints()
    if x > (UIParent:GetWidth() - highlight:GetWidth()) / 2 then
        tooltip:SetPoint("TOPRIGHT", highlight, "TOPLEFT", -8, 0)
    else
        tooltip:SetPoint("TOPLEFT", highlight, "TOPRIGHT", 8, 0)
    end
end

---@param key string
---@param text string
local function _Hint(key, text)
    return GamepadButtons.Glyph(key) .. " " .. text
end

---@class GamepadTrackerDisplay
---@field row GamepadTrackerRow
---@field index integer
---@field count integer
---@field showAll boolean
---@field primary string
---@field hasObjectives boolean
---@field menu TrackerMenuAction[]?
---@field actionIndex integer?

---Scroll the selected line into view and anchor both overlays to its visible position.
---@param scroll ScrollFrame
---@param display GamepadTrackerDisplay
function GamepadTrackerView.Show(scroll, display)
    if not highlight then _CreateView() end
    _SelectRow(scroll, display.row)
    tooltip:ClearLines()
    tooltip:AddDoubleLine(display.row.quest.name, display.index .. "/" .. display.count, 1, 0.82, 0, 0.8, 0.8, 0.8)
    if display.row.objective then
        tooltip:AddLine(display.row.objective.Description, 1, 1, 1, true)
    end
    if display.menu then
        for index, item in ipairs(display.menu) do
            if index == display.actionIndex then
                tooltip:AddLine("> " .. item.text, 1, 0.82, 0)
            else
                tooltip:AddLine("   " .. item.text, 1, 1, 1)
            end
        end
        tooltip:AddDoubleLine(_Hint("PAD1", ACTION_LABEL_SELECT), _Hint("PAD2", FRAME_ACTION_BACK))
    else
        local filter = display.showAll and l10n("Tracked Quests") or l10n("All Quests")
        local objectives = display.hasObjectives and _Hint("DIRPADHORIZONTAL", l10n("Objectives")) or ""
        tooltip:AddDoubleLine(_Hint("DIRPADVERTICAL", l10n("Quests")), objectives)
        if scroll:GetVerticalScrollRange() > 0 then
            tooltip:AddLine(GamepadButtons.Glyph("PADLSHOULDER") .. GamepadButtons.Glyph("PADRSHOULDER") .. " " .. l10n("Change page"))
        end
        tooltip:AddDoubleLine(_Hint("PAD1", display.primary), _Hint("PAD3", CONTEXT_ACTION_LABEL_MORE_ACTIONS))
        tooltip:AddDoubleLine(_Hint("PAD4", filter), _Hint("PAD2", CLOSE))
    end
    tooltip:Show()
end

---Release both overlays on exit, including while the underlying tracker is protected in combat.
function GamepadTrackerView.Hide()
    if tooltip then tooltip:Hide() end
    if highlight then highlight:Hide() end
end
