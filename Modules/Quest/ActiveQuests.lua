---@class ActiveQuests
local ActiveQuests = QuestieLoader:CreateModule("ActiveQuests")

local pairs = pairs

---One acceptance of a quest in the player's quest log. Deferred work captures it and runs only while it is current, so
---work started for a quest that was turned in, abandoned or accepted again in the meantime is dropped.
---@class Acceptance
---@field redrawPending boolean? @The lifecycle will redraw and broadcast after the previous frames unload.
---@field removingObjectives boolean? @True while completion is unloading local frames. A log rebuild keeps this flag with the acceptance.
---@field leftLog boolean? @The native log reported removal while lifecycle cleanup is pending.
---@field questId QuestId
---@field quest Quest? @nil when Questie's database lacks the quest

---@type table<QuestId, Acceptance>
local acceptances = {}
---Acceptances from before the last Reset. Restore hands them back to quests still logged, so work pending from before
---the rebuild stays current: an unload pending from before can remove the icons the rebuild drew, and only the pending
---work draws them again.
---@type table<QuestId, Acceptance>
local previous = {}

---@param questId QuestId
---@param quest Quest?
---@return Acceptance
local function _Create(questId, quest)
    return {questId = questId, quest = quest}
end

---@param acceptance Acceptance
local function _Store(acceptance)
    acceptances[acceptance.questId] = acceptance
end

---Whether the acceptance is still the quest's acceptance: the quest was neither turned in, abandoned nor accepted
---again since.
---@param acceptance Acceptance?
---@return boolean
function ActiveQuests.IsCurrent(acceptance)
    return acceptance ~= nil and acceptances[acceptance.questId] == acceptance
end

---Cleanup still owns the old buttons while a yielding log rebuild has the acceptance set aside.
---An in-flight draw may finish too. Starting a new draw requires IsCurrent. Remove and Add retire the old acceptance.
---@param acceptance Acceptance
---@return boolean
function ActiveQuests.IsRetained(acceptance)
    local questId = acceptance.questId
    return acceptances[questId] == acceptance or previous[questId] == acceptance
end

---A cancelled draw can leave a spawn record without a frame for the map to unload.
---@param objectives table<ObjectiveIndex, QuestObjective>?
local function _ClearSpawnReservations(objectives)
    for _, objective in pairs(objectives or {}) do
        objective.AlreadySpawned = {}
    end
end

---Clears the progress Questie derived for a quest, so the next population starts from the quest log.
---@param quest Quest
function ActiveQuests.ResetProgress(quest)
    quest.Objectives = {}
    -- Specials survive the reset.
    _ClearSpawnReservations(quest.SpecialObjectives)
    quest.WasComplete = nil
    quest.isComplete = nil
end

---Logs a new acceptance of the quest. Any earlier acceptance of it is no longer current.
---@param questId QuestId
---@param quest Quest?
---@return Acceptance
function ActiveQuests.Add(questId, quest)
    -- Adoption during a yielding log rebuild replaces the draw that reserved these targets.
    -- Restore keeps that draw alive, so only a new acceptance should release its reservations.
    local old = previous[questId]
    if quest and old and old.quest == quest then
        _ClearSpawnReservations(quest.Objectives)
        _ClearSpawnReservations(quest.SpecialObjectives)
    end
    previous[questId] = nil
    local acceptance = _Create(questId, quest)
    _Store(acceptance)
    return acceptance
end

---Logs a quest that is still in the quest log, keeping its acceptance from before a Reset if it had one.
---@param questId QuestId
---@param quest Quest?
---@return Acceptance
function ActiveQuests.Restore(questId, quest)
    local acceptance = acceptances[questId] or previous[questId] or _Create(questId, quest)
    previous[questId] = nil
    acceptance.quest = quest
    _Store(acceptance)
    return acceptance
end

---Record native removal without retiring the acceptance needed for cleanup.
---@param questId QuestId
function ActiveQuests.MarkLeftLog(questId)
    local acceptance = acceptances[questId] or previous[questId]
    if acceptance then acceptance.leftLog = true end
end

---Retire the acceptance even if Reset temporarily moved it aside. A later Restore must not revive its pending work.
---@param questId QuestId
---@return Acceptance? @The removed acceptance, nil when the quest was not logged
function ActiveQuests.Remove(questId)
    -- A removal during a yielding log rebuild still needs the old acceptance for cleanup.
    local acceptance = acceptances[questId] or previous[questId]
    acceptances[questId] = nil
    previous[questId] = nil
    return acceptance
end

---Set aside quests for Restore. An in-flight redraw must stay current across every rebuild until its
---unload callback runs. Remove and Add can still retire it if the quest leaves or is accepted again.
function ActiveQuests.Reset()
    local pending = {}
    for questId, acceptance in pairs(acceptances) do
        if acceptance.redrawPending then
            pending[questId] = acceptance
        else
            previous[questId] = acceptance
        end
    end
    acceptances = pending
end

---@param questId QuestId
---@return Acceptance? @nil when the quest is not logged
function ActiveQuests.Get(questId)
    return acceptances[questId]
end

---Iterates the logged quests as they were when the iteration started, so the loop may yield or change the log.
---@return fun(table: table<QuestId, Acceptance>, index?: QuestId):QuestId, Acceptance
---@return table<QuestId, Acceptance>
function ActiveQuests.Iterate()
    local snapshot = {}
    for questId, acceptance in pairs(acceptances) do
        snapshot[questId] = acceptance
    end
    return pairs(snapshot)
end

---The logged quests for lookups in hot loops, where a call per quest costs too much. Fetch it again for every pass:
---Reset replaces the table.
---@return table<QuestId, Acceptance> @NEVER MODIFY THE RETURNED TABLE
function ActiveQuests.GetAll()
    return acceptances
end
