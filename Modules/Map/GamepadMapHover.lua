---@class GamepadMapHover
local GamepadMapHover = QuestieLoader:CreateModule("GamepadMapHover")
local _GamepadMapHover = GamepadMapHover.private

---@type GamepadMapActions
local Actions = QuestieLoader:ImportModule("GamepadMapActions")
---@type MapIconTooltip
local MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
---@type QuestieFrame
local QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

-- Blizzard's gamepad cursor can't see Questie pins (see HBDHooks), so we find the hovered icon ourselves.
local UPDATE_INTERVAL = 0.05
local MAX_DISTANCE_SQUARED = 12 * 12 -- same range as Blizzard's gamepad cursor

local elapsedSinceUpdate = 0
local isFocused, toggleFocus
local inputFrame
---@type IconFrame?
local hoveredIcon
---@type IconData? Icons are pooled and can get other data while hovered
local hoveredData
local mapID
local selectedKey
local choices, icons, distances = {}, {}, {}

---Stop polling and release the tooltip immediately when either the map or gamepad mode goes away.
---The next OnUpdate cannot do that cleanup once its script is detached.
---@param frame Frame @Child of WorldMapFrame, so its visibility follows the map.
local function _UpdatePolling(frame)
    elapsedSinceUpdate = 0
    if frame:IsVisible() and InputUtil.IsGamepadUIEnabled() then
        frame:SetScript("OnUpdate", _GamepadMapHover.OnUpdate)
    else
        frame:SetScript("OnUpdate", nil)
        _GamepadMapHover.Stop()
    end
end

---Install the visibility and input hooks once on clients with gamepad UI support.
---Check the current state too, since the map may already be visible when Questie loads.
---@param getFocus fun(questId: QuestId): boolean
---@param toggle fun(questId: QuestId, quest: Quest)
function GamepadMapHover.Initialize(getFocus, toggle)
    -- Checked Gethe's InputUtil on all six clients: Forever changes modes through
    -- INPUT_DEVICE_INTERFACE_TRANSITION; the other clients lack IsGamepadUIEnabled.
    if not InputUtil or not InputUtil.IsGamepadUIEnabled then return end

    isFocused, toggleFocus = getFocus, toggle
    local frame = CreateFrame("Frame", nil, WorldMapFrame)
    _GamepadMapHover.updateFrame = frame
    frame:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    frame:SetScript("OnEvent", _UpdatePolling)
    frame:SetScript("OnShow", _UpdatePolling)
    frame:SetScript("OnHide", _UpdatePolling)
    _UpdatePolling(frame)
end

---@return IconFrame?
function GamepadMapHover.GetHoveredIcon()
    return hoveredIcon
end

---@param icon IconFrame
---@return number? distanceSquared Only for visible icons inside the crosshair.
local function _HitDistance(icon, cursorX, cursorY, cursorScale)
    if not icon.data or icon.hidden or not icon:IsVisible() or select(4, icon.texture:GetVertexColor()) <= 0 then return end
    local x, y = icon:GetCenter()
    if not x then return end

    -- Forever's scroll controller reads SoftCursor:GetRect(). GetCenter uses the icon's own scaled units.
    local scale = icon:GetEffectiveScale() / cursorScale
    local dx, dy = x * scale - cursorX, y * scale - cursorY
    local distance = dx * dx + dy * dy
    if distance <= MAX_DISTANCE_SQUARED then return distance end
end

-- A quest objective can have many spawn icons. Keep one representative under the cursor,
-- and keep the logical selection when the map replaces that frame.
---@param data IconData
---@return string
local function _ChoiceKey(data)
    local objective = data.ObjectiveData
    local index = data.ObjectiveIndex
    if objective and (not index or index == 0) then index = objective.RealObjectiveIndex or objective.Index end
    return tostring(data.Id) .. ":" .. tostring(data.Type) .. ":" .. (index or 0)
end

local function _ClearChoices()
    for i = #choices, 1, -1 do
        local key = choices[i]
        icons[key], distances[key], choices[i] = nil, nil, nil
    end
end

---@return IconFrame? icon
---@return integer position
local function _FindSelection()
    _ClearChoices()
    local cursorX, cursorY = WorldMapFrame.ScrollContainer:GetGamepadCursorPosition()
    local cursorScale = SoftCursor:GetEffectiveScale()
    local manual, manualDistance
    for icon in HBDPins.EnumerateWorldMapIcons() do
        local distance = _HitDistance(icon, cursorX, cursorY, cursorScale)
        if distance and icon.data.Type == "manual" then
            if not manualDistance or distance < manualDistance then manual, manualDistance = icon, distance end
        elseif distance then
            local key = _ChoiceKey(icon.data)
            if not icons[key] then choices[#choices + 1] = key end
            if not distances[key] or distance < distances[key] then
                icons[key], distances[key] = icon, distance
            end
        end
    end

    -- Stable order breaks distance ties. Once cycling, distance jitter must not reorder the loop.
    if #choices > 1 then table.sort(choices) end
    local nearest, position
    for index, key in ipairs(choices) do
        if key == selectedKey then return icons[key], index end
        if not nearest or distances[key] < distances[nearest] then
            nearest, position = key, index
        end
    end
    selectedKey = nil
    if not nearest or (manualDistance and manualDistance < distances[nearest]) then
        _ClearChoices()
        return manual, 1
    end
    return icons[nearest], position
end

---@param icon IconFrame
---@param hints GamepadMapHints
local function _Enter(icon, hints)
    hoveredIcon, hoveredData = icon, icon.data
    local tooltip = _GamepadMapHover.tooltip
    if not tooltip then
        -- Showing the tooltip on GameTooltip from here taints the gamepad UI.
        tooltip = CreateFrame("GameTooltip", "QuestieGamepadMapTooltip", UIParent, "GameTooltipTemplate")
        _GamepadMapHover.tooltip = tooltip
    end
    tooltip.questieGamepad = hints
    MapIconTooltip.ShowOnTooltip(icon, tooltip)
    if tooltip:IsShown() then
        tooltip:SetAnchorType("ANCHOR_RIGHT")
        tooltip:Show()
    end
end

function _GamepadMapHover.Leave()
    if not hoveredIcon then return end
    QuestieFrame.ResetHoverHighlights({data = hoveredData})
    _GamepadMapHover.tooltip:Hide()
    hoveredIcon, hoveredData = nil, nil
end

local function _ShowInput(show)
    if show and not inputFrame then
        -- EnableGamePadButton is protected in combat. Actions and confirmation are out of combat only.
        inputFrame = CreateFrame("Frame")
        inputFrame:SetScript("OnGamePadButtonDown", _GamepadMapHover.OnButton)
        inputFrame:EnableGamePadButton(true)
    end
    if inputFrame and inputFrame:IsShown() ~= show then inputFrame:SetShown(show) end
end

local function _Display(icon, position)
    local previous = _GamepadMapHover.tooltip and _GamepadMapHover.tooltip.questieGamepad
    local hints = Actions.GetHints(previous, icon.data, position, #choices, isFocused)
    if icon ~= hoveredIcon or icon.data ~= hoveredData or previous ~= hints then
        _GamepadMapHover.Leave()
        _Enter(icon, hints)
    end
    -- On Forever 1.60.1 (71542) even returning true from OnGamePadButtonDown blocked Blizzard's
    -- Back over a quest. Keep the listener hidden until a shortcut is actually offered.
    _ShowInput((hints.action ~= nil or hints.canCycle) and _GamepadMapHover.tooltip:IsShown())
end

function _GamepadMapHover.Stop()
    if not mapID then return end
    mapID, selectedKey = nil, nil
    _ClearChoices()
    _GamepadMapHover.Leave()
    -- A pending hide dialog owns the listener after the hover has already ended.
    Actions.CheckDialog(false)
    _ShowInput(false)
end

function _GamepadMapHover.Update()
    if not Actions.IsMapActive() then return _GamepadMapHover.Stop() end
    local dialog, canConfirm = Actions.CheckDialog(true)
    local currentMap = WorldMapFrame:GetMapID()
    if currentMap ~= mapID or dialog then
        selectedKey, mapID = nil, currentMap
        _GamepadMapHover.Leave()
    end
    if not dialog then
        local icon, position = _FindSelection()
        if icon then
            _Display(icon, position)
            return
        end
    end
    _ClearChoices()
    _GamepadMapHover.Leave()
    _ShowInput(canConfirm)
end

---Only consume the exact chord for a current, visible target. A cursor move or a recycled frame
---between the last hover tick and the press must never act on the replacement.
---@param button string
---@return boolean propagate
function _GamepadMapHover.OnButton(_, button)
    if button ~= "PAD1" and button ~= "PAD2" and button ~= "PAD3" then return true end
    local active = Actions.IsMapActive()
    local dialog, canConfirm = Actions.CheckDialog(active)
    if dialog then
        if canConfirm and button == "PAD1" then
            dialog:Choose(1)
            return false
        end
        return true
    end
    if not active or InCombatLockdown() or not hoveredIcon or mapID ~= WorldMapFrame:GetMapID()
        or not _GamepadMapHover.tooltip:IsShown() or hoveredIcon.data ~= hoveredData then return true end

    local icon, position = _FindSelection()
    if icon ~= hoveredIcon then return true end
    local hints = Actions.GetHints(_GamepadMapHover.tooltip.questieGamepad, hoveredData, position, #choices, isFocused)
    if button == "PAD3" and hints.canCycle then
        position = position % #choices + 1
        selectedKey = choices[position]
        _Display(icons[selectedKey], position)
    elseif button == hints.actionButton then
        if hints.action == "hide" then
            Actions.BeginHide(QuestieFrame.ConfirmHideQuest(hoveredData.Id))
        else
            toggleFocus(hoveredData.Id, hoveredData.QuestData)
        end
        _GamepadMapHover.Update()
    else
        return true
    end
    return false
end

---A still cursor also needs new objective progress when a party member updates.
---@param questId QuestId
function GamepadMapHover.RefreshQuest(questId)
    local questOrder = _GamepadMapHover.tooltip and _GamepadMapHover.tooltip.questOrder
    if hoveredData and (hoveredData.Id == questId or (questOrder and questOrder[questId])) then
        local icon, data = hoveredIcon, hoveredData
        _GamepadMapHover.Leave()
        if icon.data == data and Actions.IsMapActive() and mapID == WorldMapFrame:GetMapID() and not Actions.CheckDialog(true) then
            local current, position = _FindSelection()
            if current == icon then _Display(icon, position) end
        end
    end
end

function _GamepadMapHover.OnUpdate(_, elapsed)
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    if elapsedSinceUpdate < UPDATE_INTERVAL then return end
    elapsedSinceUpdate = 0
    _GamepadMapHover.Update()
end
