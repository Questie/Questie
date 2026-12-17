local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")

---Includes logged quests even when Questie has no database entry for them.
---@return QuestId[]? @A fresh list in ascending order, or nil before Questie is ready.
function Questie.API.GetActiveQuestIds()
    if not Questie.API.isReady then return nil end

    local ids = {}
    for questId in pairs(ActiveQuests.GetAll()) do
        ids[#ids + 1] = questId
    end
    table.sort(ids)
    return ids
end
