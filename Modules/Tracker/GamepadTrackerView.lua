---@class GamepadTrackerView
local GamepadTrackerView = QuestieLoader:CreateModule("GamepadTrackerView")

---@type GamepadButtons
local GamepadButtons = QuestieLoader:ImportModule("GamepadButtons")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local highlight, tooltip, itemOutline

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

    itemOutline = highlight:CreateTexture(nil, "OVERLAY")
    itemOutline:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    itemOutline:SetBlendMode("ADD")
    itemOutline:SetVertexColor(1, 0.83, 0.2)

    tooltip = CreateFrame("GameTooltip", "QuestieGamepadTrackerTooltip", UIParent, "GameTooltipTemplate")
    tooltip:SetClampedToScreen(true)
end

---@param scroll ScrollFrame
---@param row GamepadTrackerRow
local function _SelectRow(scroll, row)
    -- Use the same stacked line heights as QuestieTracker:UpdateHeight. Offscreen lines can
    -- have no resolved screen position until the scroll frame has rendered the next frame.
    local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    local lineHeight = math.min(height, row.item and row.item:GetHeight() or row.line:GetHeight())
    local target = math.max(row.top + lineHeight - height, math.min(offset, row.top))
    if target ~= offset then scroll:SetVerticalScroll(target) end

    local scale = scroll:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local x = scroll:GetLeft() * scale
    local y = (scroll:GetTop() - row.top + scroll:GetVerticalScroll()) * scale
    highlight:ClearAllPoints()
    highlight:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    highlight:SetSize(scroll:GetWidth() * scale, lineHeight * scale)
    -- Keep the tooltip outside the whole tracker while outlining only the selected item.
    itemOutline:SetShown(row.item ~= nil)
    if row.item then
        local _, _, _, left, top = row.item:GetPoint()
        local size = row.item:GetWidth() * scale
        itemOutline:ClearAllPoints()
        itemOutline:SetPoint("CENTER", highlight, "TOPLEFT", left * scale + size / 2, top * scale - size / 2)
        itemOutline:SetSize(size * 1.8, size * 1.8)
    end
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
---@field left GamepadTrackerRow?
---@field right GamepadTrackerRow?
---@field preview TrackerPreview?
---@field itemName string?
---@field canUse boolean?
---@field restricted boolean?
---@field canBind boolean?
---@field message string?
---@field menu TrackerMenuAction[]?
---@field actionIndex integer?

---@param key string
---@param row GamepadTrackerRow?
local function _Neighbour(key, row)
    if not row then return "" end
    local label = row.item and l10n("Items") or row.objective and l10n("Objectives") or l10n("Quest title")
    return _Hint(key, label)
end

---@param display GamepadTrackerDisplay
local function _Shortcuts(display)
    local primary, secondary = display.primary
    if display.row.item then
        primary = display.canUse and CONTEXT_ACTION_LABEL_USE or nil
        secondary = display.canBind and l10n("Bind to bar") or nil
        if not display.canUse then
            tooltip:AddLine(l10n("Use from bags"), 1, 0.82, 0)
        elseif not display.canBind then
            tooltip:AddLine(l10n("Bind from bags"), 1, 0.82, 0)
        end
    elseif display.preview == "finisher" then
        secondary = l10n("Show turn-in")
    elseif display.preview == "objective" then
        secondary = l10n("Show objective")
    elseif display.preview == "quest" then
        secondary = l10n("Show on Map")
    end
    local back = (display.row.item or display.row.objective) and FRAME_ACTION_BACK or CLOSE
    local left = primary and _Hint("PAD1", primary) or ""
    if display.restricted then left = "|cffaaaaaa" .. left .. "|r" end
    tooltip:AddDoubleLine(left, secondary and _Hint("PAD3", secondary) or "")
    tooltip:AddDoubleLine(_Hint("PAD4", CONTEXT_ACTION_LABEL_MORE_ACTIONS), _Hint("PAD2", back))
end

---Scroll the selected line into view and anchor both overlays to its visible position.
---@param scroll ScrollFrame
---@param display GamepadTrackerDisplay
function GamepadTrackerView.Show(scroll, display)
    if not highlight then _CreateView() end
    _SelectRow(scroll, display.row)
    tooltip:ClearLines()
    tooltip:AddDoubleLine(display.row.quest.name, display.index .. "/" .. display.count, 1, 0.82, 0, 0.8, 0.8, 0.8)
    if display.itemName then
        tooltip:AddLine(display.itemName, 1, 1, 1, true)
    elseif display.row.objective then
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
        local filter = display.showAll and l10n("All Quests") or l10n("Tracked Quests")
        tooltip:AddDoubleLine(_Hint("DIRPADVERTICAL", l10n("Quests")), filter)
        if display.left or display.right then
            tooltip:AddDoubleLine(_Neighbour("PADDLEFT", display.left), _Neighbour("PADDRIGHT", display.right))
        end
        if scroll:GetVerticalScrollRange() > 0 then
            tooltip:AddLine(GamepadButtons.Glyph("PADLSHOULDER") .. GamepadButtons.Glyph("PADRSHOULDER") .. " " .. l10n("Change page"))
        end
        if display.message then tooltip:AddLine(display.message, 1, 0.6, 0.25, true) end
        _Shortcuts(display)
    end
    tooltip:Show()
end

---Release both overlays on exit, including while the underlying tracker is protected in combat.
function GamepadTrackerView.Hide()
    if tooltip then tooltip:Hide() end
    if highlight then highlight:Hide() end
end
