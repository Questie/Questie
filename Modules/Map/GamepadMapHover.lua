---@class GamepadMapHover
local GamepadMapHover = QuestieLoader:CreateModule("GamepadMapHover")
local _GamepadMapHover = GamepadMapHover.private

---@type GamepadMapActions
local Actions = QuestieLoader:ImportModule("GamepadMapActions")
---@type MapIconTooltip
local MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
---@type GamepadMapMenu
local Menu = QuestieLoader:ImportModule("GamepadMapMenu")
---@type QuestieFrame
local QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
---@type GamepadMapSelection
local Selection = QuestieLoader:ImportModule("GamepadMapSelection")

local UPDATE_INTERVAL = 0.05

local elapsedSinceUpdate = 0
---@type QuestFocusQuery
local isFocused
---@type QuestFocusToggle
local toggleFocus
---@type QuestieTracker
local tracker
---@type MarkerMenu?
local menu
local inputFrame
---@type IconFrame?
local hoveredIcon
---@type IconData? Icons are pooled and can get other data while hovered
local hoveredData
local mapID

---Return the frame from the last hover tick. Its data may already have been recycled.
---@return IconFrame?
function GamepadMapHover.GetHoveredIcon()
    return hoveredIcon
end

-- Forever's WaypointLocationPinMixin anchors GameTooltip above and to the right.
-- A waypoint can appear under a stationary crosshair after Questie has drawn its
-- tooltip. Move only our tooltip, including while its actions menu is open.
local function _AnchorTooltip()
    local tooltip = _GamepadMapHover.tooltip
    if not tooltip:IsShown() then return end
    local anchor = "ANCHOR_RIGHT"
    if not GameTooltip:IsForbidden() and GameTooltip:IsVisible() and GameTooltip:GetAnchorType() == anchor then
        local owner = GameTooltip:GetOwner()
        if owner and not owner:IsForbidden() and owner:GetParent() == WorldMapFrame:GetCanvas() then
            local below = hoveredIcon:GetBottom() * hoveredIcon:GetEffectiveScale()
            local height = tooltip:GetHeight() * tooltip:GetEffectiveScale()
            anchor = below >= height and "ANCHOR_BOTTOMRIGHT" or "ANCHOR_LEFT"
        end
    end
    if tooltip:GetAnchorType() ~= anchor then tooltip:SetAnchorType(anchor) end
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
end

-- On Forever 1.60.1 (71542) even returning true from OnGamePadButtonDown blocked Blizzard's
-- Back over a quest. Hide the listener as soon as the last shortcut goes away.
---@param show boolean
local function _ShowInput(show)
    if show and not inputFrame then
        -- EnableGamePadButton is protected in combat. Actions and confirmation are out of combat only.
        inputFrame = CreateFrame("Frame")
        inputFrame:SetScript("OnGamePadButtonDown", _GamepadMapHover.OnButton)
        inputFrame:EnableGamePadButton(true)
    end
    if inputFrame and inputFrame:IsShown() ~= show then inputFrame:SetShown(show) end
end

local function _Leave()
    if not hoveredIcon then return end
    _ShowInput(false)
    -- The frame may now belong to a different quest. Release the original hover's highlights.
    QuestieFrame.ResetHoverHighlights({data = hoveredData})
    _GamepadMapHover.tooltip:Hide()
    hoveredIcon, hoveredData = nil, nil
end

---@param icon IconFrame
---@param count integer
local function _Controls(icon, count)
    return Actions.GetControls(icon.data, count, isFocused, Menu.CanManage(icon, tracker))
end

---@param icon IconFrame
---@param position integer
---@param count integer
local function _Display(icon, position, count)
    local previous = _GamepadMapHover.tooltip and _GamepadMapHover.tooltip.questieGamepad
    local controls = _Controls(icon, count)
    local hints = Actions.GetHints(previous, controls, position, count)
    if icon ~= hoveredIcon or icon.data ~= hoveredData or previous ~= hints then
        _Leave()
        _Enter(icon, hints)
    end
    _AnchorTooltip()
    _ShowInput((controls.action ~= nil or controls.canCycle or controls.canOpen) and _GamepadMapHover.tooltip:IsShown())
end

local function _Stop()
    if not mapID then return end
    mapID, menu = nil, nil
    Actions.UpdateDismissal(true)
    Selection.Reset()
    _Leave()
    -- A pending hide dialog owns the listener after the hover has already ended.
    Actions.CheckDialog(false)
    _ShowInput(false)
end

local function _Dismiss()
    Actions.Dismiss()
    menu = nil
    _Leave()
    _ShowInput(false)
end

function _GamepadMapHover.Update()
    if not Actions.IsMapActive() then return _Stop() end
    local dialog, canConfirm = Actions.CheckDialog(true)
    local currentMap = WorldMapFrame:GetMapID()
    if currentMap ~= mapID then
        Selection.Reset()
        mapID, menu = currentMap, nil
        _Leave()
    end
    if dialog then
        if not canConfirm then menu = nil end
        _Leave()
        _ShowInput(canConfirm)
        return
    end

    local icon, position, count = Selection.Find()
    if menu then
        if InCombatLockdown() or not Menu.IsCurrent(menu, icon) or (hoveredIcon and not _GamepadMapHover.tooltip:IsShown()) then
            _Dismiss()
        else
            -- A cancelled hide dialog leaves the selection on the same command.
            if not hoveredIcon then
                _Display(icon, position, count)
                Menu.Show(menu, _GamepadMapHover.tooltip)
                _ShowInput(true)
            end
            _AnchorTooltip()
            return
        end
    end
    if icon then
        _Display(icon, position, count)
    else
        Actions.UpdateDismissal(false)
        _Leave()
        _ShowInput(false)
    end
end

---Only consume the exact chord for a current, visible target. A cursor move or a recycled frame
---between the last hover tick and the press must never act on the replacement.
---@param _ Frame
---@param button string
---@return boolean propagate
function _GamepadMapHover.OnButton(_, button)
    local active = Actions.IsMapActive()
    local dialog, canConfirm = Actions.CheckDialog(active)
    if dialog then
        if canConfirm and button == "PAD1" then
            menu = nil
            Actions.Dismiss()
            dialog:Choose(1)
            _GamepadMapHover.Update()
            return false
        end
        return true
    end
    if not active or InCombatLockdown() or mapID ~= WorldMapFrame:GetMapID() then
        _Stop()
        return true
    end
    if not hoveredIcon or not _GamepadMapHover.tooltip:IsShown() then return true end

    local icon, position, count = Selection.Find()
    if menu then
        if not Menu.IsCurrent(menu, icon) then
            _Dismiss()
            return false
        end
        local result = Menu.Press(menu, button, tracker)
        if result == "hide" then
            Actions.BeginHide(QuestieFrame.ConfirmHideQuest(menu.id))
        elseif result == "close" then
            _Dismiss()
        else
            Menu.Show(menu, _GamepadMapHover.tooltip)
        end
        _GamepadMapHover.Update()
        return false
    end

    -- Back cancels the gesture the player saw, even when the previous pin was just recycled.
    if button == "PAD2" and _GamepadMapHover.tooltip.questieGamepad.canBack then
        _Dismiss()
        _GamepadMapHover.Update()
        return false
    end
    if icon ~= hoveredIcon or icon.data ~= hoveredData then return true end
    local controls = _Controls(icon, count)
    if button == "PAD4" and controls.canOpen then
        menu = Menu.Open(icon, tracker)
        if menu then Menu.Show(menu, _GamepadMapHover.tooltip) end
    elseif button == "PAD3" and controls.canCycle then
        _Display(Selection.Cycle(position))
        return false
    elseif button == "PAD1" and controls.action then
        toggleFocus(hoveredData.Id, hoveredData.QuestData)
    else
        return true
    end
    _GamepadMapHover.Update()
    return false
end

---A still cursor also needs new objective progress when a party member updates.
---@param questId QuestId
function GamepadMapHover.RefreshQuest(questId)
    if menu then return end
    local questOrder = _GamepadMapHover.tooltip and _GamepadMapHover.tooltip.questOrder
    if hoveredData and (hoveredData.Id == questId or (questOrder and questOrder[questId])) then
        local icon, data = hoveredIcon, hoveredData
        _Leave()
        if icon.data == data and Actions.IsMapActive() and mapID == WorldMapFrame:GetMapID() and not Actions.CheckDialog(true) then
            local current, position, count = Selection.Find()
            if current == icon then _Display(icon, position, count) end
        end
    end
end

---@param _ Frame
---@param elapsed number Seconds since the previous frame.
function _GamepadMapHover.OnUpdate(_, elapsed)
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    if elapsedSinceUpdate < UPDATE_INTERVAL then return end
    elapsedSinceUpdate = 0
    _GamepadMapHover.Update()
end

---Stop polling and release the tooltip immediately when either the map or gamepad mode goes away.
---The next OnUpdate cannot do that cleanup once its script is detached.
---@param frame Frame @Child of WorldMapFrame, so its visibility follows the map.
local function _UpdatePolling(frame)
    elapsedSinceUpdate = 0
    if frame:IsVisible() and InputUtil.IsGamepadUIEnabled() then
        frame:SetScript("OnUpdate", _GamepadMapHover.OnUpdate)
    else
        frame:SetScript("OnUpdate", nil)
        _Stop()
    end
end

---Keep the focus callbacks for the session. Check visibility now as the map may already
---be open when Questie loads. Only a revalidated controller press may toggle focus.
---@param getFocus QuestFocusQuery
---@param toggle QuestFocusToggle
---@param questTracker QuestieTracker
function GamepadMapHover.Initialize(getFocus, toggle, questTracker)
    -- Only Forever exposes IsGamepadUIEnabled in Gethe's InputUtil across the six clients.
    -- Listen for the same interface notification as Blizzard and handle startup separately.
    if not InputUtil or not InputUtil.IsGamepadUIEnabled then return end

    isFocused, toggleFocus, tracker = getFocus, toggle, questTracker
    local frame = CreateFrame("Frame", nil, WorldMapFrame)
    _GamepadMapHover.updateFrame = frame
    frame:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    frame:RegisterEvent("GAME_PAD_DISCONNECTED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "GAME_PAD_DISCONNECTED" then _Stop() end
        _UpdatePolling(frame)
    end)
    frame:SetScript("OnShow", _UpdatePolling)
    frame:SetScript("OnHide", _UpdatePolling)
    _UpdatePolling(frame)
end
