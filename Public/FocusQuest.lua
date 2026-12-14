---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")

local function _UpdateTracker()
    QuestieCombatQueue:Queue(function()
        QuestieTracker:Update()
    end)
end

--- Focuses the given quest, the same way as the focus button in the tracker.
--- The quest must be in the quest log and pass the same checks as the focus button, e.g. it needs objective or finisher locations.
---@param questId QuestId
---@return boolean -- True when the quest is focused, false when it can not be focused or Questie is not ready yet.
function Questie.API.SetFocusQuest(questId)
    if (not Questie.API.isReady) then
        return false
    end

    if type(questId) ~= "number" or questId <= 0 then
        error("Questie.API.SetFocusQuest: questId must be a positive number", 2)
    end

    if Questie.db.char.TrackerFocus == questId then
        return true
    end

    if (not TrackerUtils:FocusQuest(questId)) then
        return false
    end

    MapIconVisibility.ToggleQuestNotes(false)
    _UpdateTracker()
    return true
end

--- Clears the focus quest, the same way as unfocusing it in the tracker. Does nothing when no quest is focused.
---@return boolean -- True when a focused quest was cleared, false when no quest is focused or Questie is not ready yet.
function Questie.API.ClearFocusQuest()
    if (not Questie.API.isReady) or (not Questie.db.char.TrackerFocus) then
        return false
    end

    TrackerUtils:UnFocus()
    MapIconVisibility.ToggleQuestNotes(true)
    _UpdateTracker()
    return true
end
