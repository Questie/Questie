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

---@class GamepadTrackerMenu
---@field quest TrackerQuest
---@field nativeIndex integer? Nil for the quest title.
---@field originalQuest Quest? Captured when the menu opened, before enrichment can change.
---@field originalObjective QuestObjective?
---@field entries TrackerMenuAction[]
---@field index integer

-- Put Show on Map first on the controller. Focus has its own button and Blizzard owns
-- the controller's quest log and chat, so those mouse commands are omitted.
---@param row GamepadTrackerRow
---@return TrackerMenuAction[]
local function _Entries(row)
    local quest = row.quest
    local capabilities = TrackerMapEligibility.GetCapabilities(quest)
    ---@type TrackerMenuAction[]
    local entries = {}
    if row.objective then
        TrackerMenu.AddObjectiveMapActions(entries, capabilities, row.objective.enrichment)
    else
        TrackerMenu.AddQuestMapActions(entries, quest, capabilities)
    end
    for i, entry in ipairs(entries) do
        local id = entry.actionId
        if id == "showObjective" or id == "showQuestObjectives" or id == "showFinisher" then
            table.insert(entries, 1, table.remove(entries, i))
            break
        end
    end

    TrackerMenu.minMaxQuestOption(entries, quest)
    if QuestieTracker.IsTrackedByQuestie(quest.Id) then
        TrackerMenu.addUntrackOption(entries, quest)
    else
        entries[#entries + 1] = {
            actionId = "track", text = TRACK_QUEST,
            func = function() QuestieTracker.TrackQuestId(quest.Id) end,
        }
    end
    if TrackerUtils.CanShareQuest(quest.Id) then TrackerMenu.addShareQuestOption(entries, quest) end
    return entries
end

---Rebuild on redraw and again before confirmation. Only carry the same command across
---a change in order. Never run an old callback or the new occupant of the old menu slot.
---@param row GamepadTrackerRow
---@param previous? GamepadTrackerMenu The open menu, omitted for a new selection.
---@return GamepadTrackerMenu? menu Nil if the selected target or command disappeared.
function GamepadTrackerActions.Build(row, previous)
    local quest = row.quest
    local objective = row.objective and row.objective.enrichment
    if previous and (previous.quest ~= quest or previous.nativeIndex ~= row.nativeIndex
        or previous.originalQuest ~= quest.enrichment or previous.originalObjective ~= objective) then
        return
    end

    local entries = _Entries(row)
    local actionId = previous and previous.entries[previous.index].actionId
    for i, entry in ipairs(entries) do
        if not actionId or entry.actionId == actionId then
            return {
                quest = quest, nativeIndex = row.nativeIndex, originalQuest = quest.enrichment, originalObjective = objective,
                entries = entries, index = i,
            }
        end
    end
end
