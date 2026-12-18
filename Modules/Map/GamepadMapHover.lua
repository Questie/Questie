local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class GamepadMapHover
local GamepadMapHover = QuestieLoader:CreateModule("GamepadMapHover")
local _GamepadMapHover = GamepadMapHover.private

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
---@type IconFrame?
local hoveredIcon
---@type IconData? Icons are pooled and can get other data while hovered
local hoveredData

function GamepadMapHover.Initialize()
    _GamepadMapHover.updateFrame = CreateFrame("Frame")
    _GamepadMapHover.updateFrame:SetScript("OnUpdate", _GamepadMapHover.OnUpdate)
end

---@return IconFrame?
function GamepadMapHover.GetHoveredIcon()
    return hoveredIcon
end

---Rebuilds the tooltip of the hovered icon if the quest is the icon's or listed on the tooltip. A tooltip is only
---built when an icon is entered, so it would not show changed progress of the quest while the icon stays.
---@param questId QuestId
function GamepadMapHover.RefreshQuest(questId)
    local questOrder = MapIconTooltip.gamepadTooltip and MapIconTooltip.gamepadTooltip.questOrder
    if hoveredIcon and hoveredData and (hoveredData.Id == questId or (questOrder and questOrder[questId])) then
        local icon, data = hoveredIcon, hoveredData
        _GamepadMapHover.Leave()
        -- Only enter the icon if the next Update would find it again: icons are pooled, and the cursor, the map and
        -- the tooltip setting can change between two updates
        if icon.data == data and _GamepadMapHover.IsActive() and _GamepadMapHover.FindIconUnderCursor() == icon then
            _GamepadMapHover.Enter(icon)
        end
    end
end

function _GamepadMapHover.OnUpdate(_, elapsed)
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    if elapsedSinceUpdate < UPDATE_INTERVAL then
        return
    end
    elapsedSinceUpdate = 0
    _GamepadMapHover.Update()
end

function _GamepadMapHover.Update()
    local icon
    if _GamepadMapHover.IsActive() then
        icon = _GamepadMapHover.FindIconUnderCursor()
    end

    if icon ~= hoveredIcon or (icon and icon.data ~= hoveredData) then
        _GamepadMapHover.Leave()
        if icon then
            _GamepadMapHover.Enter(icon)
        end
    end
end

---@return boolean
function _GamepadMapHover.IsActive()
    -- GamepadDisableTooltips is toggled with the right stick
    return WorldMapFrame:IsShown() and InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and not GetCVarBool("GamepadDisableTooltips")
end

---@param icon IconFrame?
---@return boolean
local function _IsIconVisible(icon)
    return icon ~= nil and icon.data ~= nil and icon:IsVisible() and (not icon.hidden)
        and select(4, icon.texture:GetVertexColor()) > 0
end

---@return IconFrame?
function _GamepadMapHover.FindIconUnderCursor()
    -- The cursor position is 0, 0 while the soft cursor is hidden
    if not SoftCursor:IsShown() then
        return nil
    end
    local cursorX, cursorY = WorldMapFrame.ScrollContainer:GetGamepadCursorPosition()
    -- Forever's scroll controller reads SoftCursor:GetRect(). GetCenter uses the icon's own scaled units.
    local cursorScale = SoftCursor:GetEffectiveScale()

    local closestIcon, closestDistance
    for icon in HBDPins.EnumerateWorldMapIcons() do
        if _IsIconVisible(icon) then
            local x, y = icon:GetCenter()
            if x then
                local scale = icon:GetEffectiveScale() / cursorScale
                local dx, dy = x * scale - cursorX, y * scale - cursorY
                local distance = dx * dx + dy * dy
                if distance <= MAX_DISTANCE_SQUARED and ((not closestDistance) or distance < closestDistance) then
                    closestIcon, closestDistance = icon, distance
                end
            end
        end
    end
    return closestIcon
end

---@param icon IconFrame
function _GamepadMapHover.Enter(icon)
    hoveredIcon = icon
    hoveredData = icon.data
    local tooltip = MapIconTooltip.gamepadTooltip
    if not tooltip then
        -- Showing the tooltip on GameTooltip from here taints the gamepad UI
        tooltip = CreateFrame("GameTooltip", "QuestieGamepadMapTooltip", UIParent, "GameTooltipTemplate")
        MapIconTooltip.gamepadTooltip = tooltip
    end
    MapIconTooltip.ShowOnTooltip(icon, tooltip)
    if tooltip:IsShown() then
        -- There is no mouse cursor to anchor to in gamepad mode
        tooltip:SetAnchorType("ANCHOR_RIGHT")
        tooltip:Show()
    end
end

function _GamepadMapHover.Leave()
    if not hoveredIcon then
        return
    end
    if hoveredData then
        QuestieFrame.ResetHoverHighlights({data = hoveredData})
    end
    MapIconTooltip.gamepadTooltip:Hide()
    hoveredIcon = nil
    hoveredData = nil
end
