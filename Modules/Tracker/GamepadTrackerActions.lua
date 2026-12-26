---@class GamepadTrackerActions
local GamepadTrackerActions = QuestieLoader:CreateModule("GamepadTrackerActions")

---@type TrackerMenu
local TrackerMenu = QuestieLoader:ImportModule("TrackerMenu")
---@type TrackerMapEligibility
local TrackerMapEligibility = QuestieLoader:ImportModule("TrackerMapEligibility")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")

---@type MapIconFlash
local MapIconFlash = QuestieLoader:ImportModule("MapIconFlash")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@class GamepadTrackerMenu
---@field quest TrackerQuest
---@field nativeIndex integer? Only present on an objective.
---@field itemId ItemId? Only present on an item.
---@field originalQuest Quest? Captured when the menu opened, before enrichment can change.
---@field originalObjective QuestObjective?
---@field entries TrackerMenuAction[]
---@field index integer

---@alias TrackerPreview "quest"|"objective"|"finisher"

---@param row GamepadTrackerRow
---@param capabilities TrackerMapCapabilities
---@return TrackerPreview?
local function _Destination(row, capabilities)
    if row.objective then
        if capabilities.objectives[row.objective.enrichment] then return "objective" end
    elseif capabilities.canShowFinisher then
        return "finisher"
    elseif next(capabilities.objectives) then
        return "quest"
    end
end

---@param row GamepadTrackerRow
---@return TrackerPreview?
function GamepadTrackerActions.Destination(row)
    if row.item then return end
    return _Destination(row, TrackerMapEligibility.GetCapabilities(row.quest))
end

-- Respect other visibility filters too. A map that hasn't populated its pins yet
-- can still open at the objective's location.
---@param objective QuestObjective
local function _CanPreviewObjective(objective)
    if objective.HideIcons then return false end
    local hasWorldIcon = false
    for _, spawn in pairs(objective.AlreadySpawned or {}) do
        for _, frame in pairs(spawn.mapRefs or {}) do
            if MapIconFlash.IsFlashable(frame) then return true end
            if not frame.miniMapIcon then hasWorldIcon = true end
        end
    end
    return not hasWorldIcon
end

---Reuse the mouse menu's location checks and flash, leaving focus and saved visibility alone.
---A new turn-in must not replace the objective the player saw when pressing X.
---@param row GamepadTrackerRow
---@param expected TrackerPreview?
---@return boolean opened
---@return string? reason
function GamepadTrackerActions.Preview(row, expected)
    local quest = row.quest
    if not expected or not quest.enrichment then return false end
    local selected = row.objective and row.objective.enrichment
    local current, capabilities = TrackerMapEligibility.RefreshAndGetCapabilities(quest.Id, quest.enrichment)
    if current ~= quest or not capabilities or _Destination(row, capabilities) ~= expected then return false end
    if expected == "finisher" then return TrackerUtils:ShowFinisherOnMap(capabilities.quest) end
    if capabilities.quest.HideIcons then return false, l10n("Quest icons are hidden") end
    if expected == "objective" then
        -- RefreshQuest can reuse the same display slot for a different native objective.
        local objective = row.objective.enrichment
        if row.nativeIndex ~= row.objective.NativeIndex or selected ~= objective or row.objective.Completed then return false end
        if not _CanPreviewObjective(objective) then return false, l10n("Objective icons are hidden") end
        return TrackerUtils:ShowObjectiveOnMap(objective)
    end
    local visible = {}
    for objective in pairs(capabilities.objectives) do
        if _CanPreviewObjective(objective) then visible[#visible + 1] = objective end
    end
    if #visible == 0 then return false, l10n("Objective icons are hidden") end
    return TrackerUtils:ShowQuestObjectivesOnMap(visible)
end

---@param row GamepadTrackerRow
---@param showAll boolean
---@return TrackerMenuAction[]
local function _Entries(row, showAll)
    local quest = row.quest
    local capabilities = TrackerMapEligibility.GetCapabilities(quest)
    -- Y, A switches views from any row. The filter belongs to the navigation session.
    local entries = {{
        actionId = showAll and "showTracked" or "showAll",
        text = showAll and l10n("Tracked Quests") or l10n("All Quests"),
    }}
    if QuestieTracker.IsTrackedByQuestie(quest.Id) then
        TrackerMenu.addUntrackOption(entries, quest)
    else
        entries[#entries + 1] = {
            actionId = "track", text = TRACK_QUEST,
            func = function() QuestieTracker.TrackQuestId(quest.Id) end,
        }
    end

    local mapActions = {}
    if row.objective then
        TrackerMenu.AddObjectiveMapActions(mapActions, capabilities, row.objective.enrichment)
    else
        TrackerMenu.AddQuestMapActions(mapActions, quest, capabilities)
    end
    for _, entry in ipairs(mapActions) do
        local id = entry.actionId
        if id == "showIcons" or id == "hideIcons" then
            if row.objective then
                entry.text = id == "showIcons" and l10n("Show objective icons") or l10n("Hide objective icons")
            end
            entries[#entries + 1] = entry
        elseif id == "questWaypoint" or id == "objectiveWaypoint" then
            entries[#entries + 1] = entry
        end
    end
    TrackerMenu.minMaxQuestOption(entries, quest)
    if TrackerUtils.CanShareQuest(quest.Id) then TrackerMenu.addShareQuestOption(entries, quest) end

    local play = row.line and row.line.playButton
    if play and play.mode == quest.Id and play:IsShown() then
        entries[#entries + 1] = {
            actionId = play.isQueued and "stop" or "play",
            text = play.isQueued and l10n("Stop narration") or l10n("Play narration"),
            func = function() play:Click() end,
        }
    end
    return entries
end

---Rebuild on redraw and again before confirmation. Only carry the same command across
---a change in order. Never run an old callback or the new occupant of the old menu slot.
---@param row GamepadTrackerRow
---@param previous? GamepadTrackerMenu The open menu, omitted for a new selection.
---@param showAll boolean?
---@return GamepadTrackerMenu? menu Nil if the selected target or command disappeared.
function GamepadTrackerActions.Build(row, previous, showAll)
    local quest = row.quest
    local objective = row.objective and row.objective.enrichment
    if previous and (previous.quest ~= quest or previous.nativeIndex ~= row.nativeIndex or previous.itemId ~= row.itemId
        or previous.originalQuest ~= quest.enrichment or previous.originalObjective ~= objective) then
        return
    end

    local entries = _Entries(row, showAll == true)
    local actionId = previous and previous.entries[previous.index].actionId
    for i, entry in ipairs(entries) do
        if not actionId or entry.actionId == actionId then
            return {
                quest = quest, nativeIndex = row.nativeIndex, itemId = row.itemId, originalQuest = quest.enrichment, originalObjective = objective,
                entries = entries, index = i,
            }
        end
    end
end
