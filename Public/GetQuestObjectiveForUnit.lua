local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieNameplate
local QuestieNameplate = QuestieLoader:ImportModule("QuestieNameplate")

---Returns the nameplate marker and progress for one unfinished objective.
---@param guid string @Creature or vehicle GUID.
---@return string? icon @Nil before Questie is ready or when no marker applies.
---@return number? collected @Nil for objectives without a counter.
---@return number? needed @Total required, or nil for objectives without a counter.
function Questie.API.GetQuestObjectiveForUnit(guid)
    if not Questie.API.isReady then return nil end
    if type(guid) ~= "string" then
        error("Questie.API.GetQuestObjectiveForUnit: guid must be a string", 2)
    end
    return QuestieNameplate.GetObjective(guid)
end
