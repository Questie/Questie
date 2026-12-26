---The controller footer shares the tracker's footprint with the quest list.
---@class GamepadTrackerPanel
local GamepadTrackerPanel = QuestieLoader:CreateModule("GamepadTrackerPanel")

---@type GamepadButtons
local GamepadButtons = QuestieLoader:ImportModule("GamepadButtons")
---@type TrackerHeaderFrame
local TrackerHeaderFrame = QuestieLoader:ImportModule("TrackerHeaderFrame")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local INSET, GAP = 7, 6
local ACTION_SIZE, DPAD_SIZE, SHOULDER_SIZE = 26, 21, 23
local MENU_ROWS, MENU_ROW_HEIGHT = 4, 21
local MIN_LIST_HEIGHT = 48
local panel, status, divider, choice
local labels = {}
local used, width, y
local reservedScroll, reservedHeight

local function _CreatePanel()
    panel = CreateFrame("Frame", "QuestieGamepadTrackerPanel", UIParent)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)

    local border = panel:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.61, 0.48, 0.28, 0.96)
    local fill = panel:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.065, 0.052, 0.04, 1)
    divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.85, 0.68, 0.38, 0.38)
    choice = panel:CreateTexture(nil, "ARTWORK")
    choice:SetColorTexture(0.95, 0.63, 0.15, 0.28)
    status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
end

---@param text string
---@param x number
---@param space number
---@param align string?
---@param small boolean?
---@return FontString
local function _Label(text, x, space, align, small)
    used = used + 1
    local label = labels[used]
    if not label then
        label = panel:CreateFontString(nil, "OVERLAY")
        labels[used] = label
    end
    label:SetFontObject(small and "GameFontHighlightSmall" or "GameFontHighlight")
    label:SetJustifyH(align or "LEFT")
    label:SetWidth(space)
    label:SetText(text)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET + x, -y)
    label:Show()
    return label
end

---@param text string
---@param small boolean?
local function _Line(text, small)
    local label = _Label(text, 0, width, nil, small)
    y = y + label:GetStringHeight() + 4
end

---@param left string?
---@param right string?
local function _Pair(left, right)
    local column = (width - GAP) / 2
    -- The face-button artwork already includes padding above and below the glyph.
    local height = ACTION_SIZE
    if left then height = math.max(height, _Label(left, 0, column):GetStringHeight()) end
    if right then height = math.max(height, _Label(right, column + GAP, column):GetStringHeight()) end
    y = y + height
end

local function _Divider()
    divider:ClearAllPoints()
    divider:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, -y)
    divider:SetSize(width, 1)
    y = y + GAP
end

---@param display GamepadTrackerDisplay
local function _Position(display)
    local filter = display.showAll and l10n("All") or l10n("Tracked")
    local text = filter .. "  ·  " .. display.index .. "/" .. display.count
    local header = TrackerHeaderFrame.headerFrame
    status:SetText(text)
    if header:IsVisible() and status:GetUnboundedStringWidth() + header:GetWidth() + 24 <= panel:GetWidth() then
        status:ClearAllPoints()
        status:SetPoint("TOPRIGHT", header, "TOPLEFT", panel:GetWidth() - 6, 0)
        status:Show()
    else
        status:Hide()
        _Line(text, true)
    end
end

---@param key string
---@param label string
local function _Hint(key, label)
    return GamepadButtons.Glyph(key, ACTION_SIZE) .. " " .. label
end

---@param key string
---@param row GamepadTrackerRow?
local function _Neighbour(key, row)
    if not row then return end
    local text = row.item and l10n("Item") or row.objective and l10n("Objective") or l10n("Quest title")
    return GamepadButtons.Glyph(key, DPAD_SIZE) .. " " .. text
end

---@param display GamepadTrackerDisplay
local function _Directions(display)
    local hints = {}
    if display.left then hints[#hints + 1] = _Neighbour("PADDLEFT", display.left) end
    if display.right then hints[#hints + 1] = _Neighbour("PADDRIGHT", display.right) end
    if #hints == 0 then hints[1] = GamepadButtons.Glyph("DIRPADVERTICAL", DPAD_SIZE) .. " " .. l10n("Quests") end
    local directions = table.concat(hints, "   ")
    local left, right = directions, nil
    local jumps = display.jumps
    if display.itemName then
        left, right = "|cffffdf91" .. display.itemName .. "|r", directions
    elseif jumps then
        local previous = jumps.previous and GamepadButtons.Glyph("PADLSHOULDER", SHOULDER_SIZE) or ""
        local following = jumps.next and GamepadButtons.Glyph("PADRSHOULDER", SHOULDER_SIZE) or ""
        right = previous .. following .. " " .. (jumps.kind == "group" and l10n("Quest group") or l10n("Change page"))
    end
    local first = _Label(left, 0, width, nil, true)
    local height = math.max(SHOULDER_SIZE, first:GetStringHeight())
    if right then
        local last = _Label(right, 0, width, "RIGHT", true)
        if first:GetUnboundedStringWidth() + last:GetUnboundedStringWidth() + GAP > width then
            last:ClearAllPoints()
            last:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, -y - height)
            height = height + math.max(SHOULDER_SIZE, last:GetStringHeight())
        end
    end
    y = y + height + 1
end

---@param display GamepadTrackerDisplay
local function _Shortcuts(display)
    local row = display.row
    local primary, secondary
    if row.item then
        if display.canUse then
            primary = _Hint("PAD1", CONTEXT_ACTION_LABEL_USE)
            if display.restricted then primary = "|cffaaaaaa" .. primary .. "|r" end
        end
        secondary = display.canUse and l10n("Bind from bags") or l10n("Use from bags")
    else
        primary = _Hint("PAD1", display.primary)
        if display.preview == "finisher" then
            secondary = _Hint("PAD3", l10n("Show turn-in"))
        elseif display.preview == "objective" then
            secondary = _Hint("PAD3", l10n("Show objective"))
        elseif display.preview == "quest" then
            secondary = _Hint("PAD3", l10n("Show on Map"))
        end
    end
    _Directions(display)
    if display.message then _Line("|cffffa144" .. display.message .. "|r", true) end
    _Divider()
    _Pair(primary, secondary)
    _Pair(_Hint("PAD4", l10n("Actions")), _Hint("PAD2", (row.item or row.objective) and FRAME_ACTION_BACK or l10n("Exit")))
end

---@param display GamepadTrackerDisplay
---@param available number Space left for the menu above the bottom of the tracker.
local function _Menu(display, available)
    local entries, index = display.menu, display.actionIndex
    -- Reserve room for the quest name and the Select / Back prompts. A very
    -- short tracker uses the full menu outside the list instead.
    local rows = math.floor((available - y - 56) / MENU_ROW_HEIGHT)
    if rows < 2 or rows > MENU_ROWS then rows = MENU_ROWS end
    local position = #entries > rows and ("  " .. index .. "/" .. #entries) or ""
    _Line("|cffffd874" .. display.row.quest.name .. position .. "|r")
    -- Keep an adjacent action in sight when a quest offers more than one page.
    local first = math.max(1, math.min(index - 1, #entries - rows + 1))
    for i = first, math.min(#entries, first + rows - 1) do
        local label = _Label(entries[i].text, 12, width - 12)
        local height = math.max(MENU_ROW_HEIGHT, label:GetStringHeight() + 7)
        if i == index then
            choice:ClearAllPoints()
            choice:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET - 3, 4 - y)
            choice:SetSize(width + 6, height)
            choice:Show()
            _Label("|cffffd874>|r", 0, 12)
        end
        y = y + height
    end
    _Divider()
    _Pair(_Hint("PAD1", ACTION_LABEL_SELECT), _Hint("PAD2", FRAME_ACTION_BACK))
end

local function _RestoreList()
    if not reservedScroll then return end
    local scroll = reservedScroll
    reservedScroll, reservedHeight = nil, nil
    scroll:ClearAllPoints()
    scroll:SetAllPoints(scroll:GetParent())
    local offset = scroll:GetVerticalScroll()
    if offset > scroll:GetVerticalScrollRange() then scroll:SetVerticalScroll(scroll:GetVerticalScrollRange()) end
end

---Only the viewport changes. The tracker keeps its saved size and its scroll child
---keeps the full height of the list, including the last selectable objective.
---@param scroll ScrollFrame
---@param height number
local function _Dock(scroll, height)
    local parent = scroll:GetParent()
    panel:SetHeight(height)
    panel:ClearAllPoints()
    if parent:GetHeight() >= height + GAP + MIN_LIST_HEIGHT then
        panel:SetPoint("BOTTOM", parent, "BOTTOM", 0, 0)
        if reservedHeight ~= height then
            scroll:ClearAllPoints()
            scroll:SetPoint("TOPLEFT", parent, "TOPLEFT")
            scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, height + GAP)
            reservedScroll, reservedHeight = scroll, height
        end
    else
        -- A tracker with one short quest can be smaller than the controls alone.
        _RestoreList()
        local base = parent:GetParent()
        if base:GetBottom() >= height + GAP then
            panel:SetPoint("TOP", base, "BOTTOM", 0, -GAP)
        else
            panel:SetPoint("BOTTOM", base, "TOP", 0, GAP)
        end
    end
end

---@param scroll ScrollFrame
---@param display GamepadTrackerDisplay
function GamepadTrackerPanel.Show(scroll, display)
    if not panel then _CreatePanel() end
    panel:SetScale(scroll:GetEffectiveScale() / UIParent:GetEffectiveScale())
    panel:SetWidth(math.max(174, scroll:GetWidth() - 12))
    used, width, y = 0, panel:GetWidth() - 2 * INSET, display.menu and 7 or 6
    choice:Hide()
    _Position(display)
    if display.menu then
        _Menu(display, scroll:GetParent():GetHeight() - GAP - MIN_LIST_HEIGHT)
    else
        _Shortcuts(display)
    end
    for i = used + 1, #labels do labels[i]:Hide() end
    _Dock(scroll, y + (display.menu and 6 or 4))
    panel:Show()
end

function GamepadTrackerPanel.Hide()
    if not panel then return end
    panel:Hide()
    -- A secure item can protect the scroll frame. The independent panel can
    -- disappear immediately, but the anchors must wait until combat ends.
    if InCombatLockdown() then
        QuestieCombatQueue:Queue(function()
            if not panel:IsShown() then _RestoreList() end
        end)
    else
        _RestoreList()
    end
end
