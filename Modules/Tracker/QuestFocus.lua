---@alias QuestFocusSource "questie"|"blizzard"
---@alias QuestFocusQuery fun(questId: QuestId): boolean
---@alias QuestFocusToggle fun(questId: QuestId, expectedQuest: Quest?): QuestFocusSource?

---@class QuestFocus
local QuestFocus = QuestieLoader:CreateModule("QuestFocus")

---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

-- Remember a Blizzard-only quest selected through Questie even when following external selections is off.
---@type QuestId?
local ownSuperTrackedQuestId

---Super tracked by Blizzard, but only counts when following is enabled or Questie selected it.
---@param questId QuestId
---@return boolean
local function _IsSuperTracked(questId)
    local superTrackedQuestId = QuestieCompat.GetSuperTrackedQuestID()
    if ownSuperTrackedQuestId and ownSuperTrackedQuestId ~= superTrackedQuestId then
        ownSuperTrackedQuestId = nil
    end
    if superTrackedQuestId ~= questId then
        return false
    end
    return Questie.db.profile.trackerFollowSuperTracking or ownSuperTrackedQuestId == questId
end

---Focused in Questie, or super tracked by Blizzard, which also covers quests missing from the Questie database.
---@param questId QuestId
---@return boolean
function QuestFocus.IsFocused(questId)
    return Questie.db.char.TrackerFocus == questId or _IsSuperTracked(questId)
end

---Update focus, map visibility and the tracker. Leave navigation to the caller so a controller
---press over a map marker keeps the crosshair in place.
---@param questId QuestId
---@param expectedQuest Quest? Quest data from the selected row or pin, nil for a Blizzard-only quest.
---@return QuestFocusSource? source Newly focused quest's map data, nil when clearing focus.
function QuestFocus.ToggleFocus(questId, expectedQuest)
    local source
    if Questie.db.char.TrackerFocus == questId then
        TrackerUtils:UnFocus()
        MapIconVisibility.ToggleQuestNotes(true)
    elseif _IsSuperTracked(questId) then
        ownSuperTrackedQuestId = nil
        QuestieCompat.ClearSuperTrackedQuest()
    elseif TrackerUtils:FocusQuest(questId, expectedQuest) then
        MapIconVisibility.ToggleQuestNotes(false)
        source = "questie"
    else
        -- Blizzard can still super track quests missing from the Questie database.
        ownSuperTrackedQuestId = questId
        QuestieCompat.SetSuperTrackedQuestID(questId)
        source = "blizzard"
    end
    QuestieTracker.QueueUpdate()
    return source
end
