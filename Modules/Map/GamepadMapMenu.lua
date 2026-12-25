---@class GamepadMapMenu
local GamepadMapMenu = QuestieLoader:CreateModule("GamepadMapMenu")

---@type GamepadButtons
local Buttons = QuestieLoader:ImportModule("GamepadButtons")
---@type GamepadMapActions
local Actions = QuestieLoader:ImportModule("GamepadMapActions")
---@type MapWaypoint
local Waypoint = QuestieLoader:ImportModule("MapWaypoint")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@class MarkerMenu
---@field icon IconFrame
---@field data IconData
---@field id QuestId
---@field quest Quest
---@field objective QuestObjective?
---@field objectiveIndex integer?
---@field kind string
---@field target GamepadMapTarget
---@field map number
---@field x number
---@field y number
---@field waypoint MapWaypointChoice?
---@field tracked boolean?
---@field entries string[]
---@field index number
---@field confirming boolean?

-- /questie tracker can disable the tracker after it has started.
---@param tracker QuestieTracker
local function _CanTrack(tracker)
    return tracker.started and Questie.db.profile.trackerEnabled
end

---Available quests always have Hide. A logged quest needs at least one of these commands.
---@param icon IconFrame
---@param tracker QuestieTracker
function GamepadMapMenu.CanManage(icon, tracker)
    return _CanTrack(tracker) or Waypoint.Offer(icon) ~= nil
end

---@param icon IconFrame
---@param tracker QuestieTracker
---@return MarkerMenu?
function GamepadMapMenu.Open(icon, tracker)
    local data = icon.data
    local target = Actions.GetTarget(data)
    if not target then return end
    local entries, tracked = {}
    local waypoint = Waypoint.Offer(icon)
    if waypoint then
        local label = waypoint.action == "clear" and l10n("Clear waypoint") or l10n("Set waypoint here")
        entries[1] = label .. (" (%.1f, %.1f)"):format(icon.x, icon.y)
    end
    if target == "available" then
        entries[#entries + 1] = l10n("Hide Quest") .. "…"
    elseif _CanTrack(tracker) then
        tracked = tracker.IsTrackedByQuestie(data.Id)
        entries[#entries + 1] = tracked and l10n("Untrack Quest") or TRACK_QUEST
    end
    if #entries == 0 then return end
    return {
        icon = icon, data = data, id = data.Id, quest = data.QuestData, objective = data.ObjectiveData,
        kind = data.Type, objectiveIndex = data.ObjectiveIndex, target = target,
        map = icon.UiMapID, x = icon.x, y = icon.y,
        entries = entries, index = 1, waypoint = waypoint, tracked = tracked,
    }
end

---The overlap cycle groups spawns by objective. A menu applies to just the original spawn.
---@param menu MarkerMenu
---@param icon IconFrame?
function GamepadMapMenu.IsCurrent(menu, icon)
    return icon == menu.icon and icon.data == menu.data and icon.data.Id == menu.id
        and icon.data.Type == menu.kind and icon.data.ObjectiveIndex == menu.objectiveIndex
        and icon.data.QuestData == menu.quest and icon.data.ObjectiveData == menu.objective
        and icon.UiMapID == menu.map and icon.x == menu.x and icon.y == menu.y
        and Actions.GetTarget(icon.data) == menu.target
end

---@param menu MarkerMenu
---@param tooltip GameTooltip
function GamepadMapMenu.Show(menu, tooltip)
    tooltip:ClearLines()
    tooltip:AddLine(QuestieLib:GetColoredQuestName(menu.id, true, false, false), 1, 0.82, 0, true)
    if menu.confirming then
        tooltip:AddLine(l10n("Replace waypoint?"), 1, 1, 1)
        tooltip:AddLine(menu.entries[1], 1, 0.82, 0)
    else
        for index, label in ipairs(menu.entries) do
            if index == menu.index then
                tooltip:AddLine("> " .. label, 1, 0.82, 0)
            else
                tooltip:AddLine("   " .. label, 1, 1, 1)
            end
        end
    end
    tooltip:AddDoubleLine(Buttons.Glyph("PAD1") .. " " .. (menu.confirming and YES or ACTION_LABEL_SELECT),
        Buttons.Glyph("PAD2") .. " " .. FRAME_ACTION_BACK)
    tooltip:Show()
end

---The caller validates the selected spawn on every press. Never substitute a different command
---if a watch or the player's existing waypoint changed while the menu was open.
---@param menu MarkerMenu
---@param button string
---@param tracker QuestieTracker
---@return "stay"|"close"|"hide"
function GamepadMapMenu.Press(menu, button, tracker)
    if button == "PAD2" then
        if not menu.confirming then return "close" end
        menu.confirming = nil
    elseif menu.confirming and button ~= "PAD1" then
        return "stay"
    elseif button == "PAD4" then
        return "close"
    elseif button == "PADDUP" then
        menu.index = math.max(1, menu.index - 1)
    elseif button == "PADDDOWN" then
        menu.index = math.min(#menu.entries, menu.index + 1)
    elseif button == "PAD1" then
        if menu.waypoint and menu.index == 1 then
            if menu.waypoint.action == "replace" and not menu.confirming then
                menu.confirming = true
                return "stay"
            end
            if not Waypoint.Apply(menu.waypoint, menu.icon) then Questie:Print(l10n("Could not update the waypoint.")) end
        elseif menu.target == "available" then
            return "hide"
        elseif _CanTrack(tracker) and tracker.IsTrackedByQuestie(menu.id) == menu.tracked then
            if menu.tracked then
                tracker:UntrackQuestId(menu.id)
            else
                tracker.TrackQuestId(menu.id)
            end
        end
        return "close"
    end
    return "stay"
end
