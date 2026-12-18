---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

--- Contains last known valid state of each quest in game's quest log, per quest.
--- I.E. All data related to a quest is valid.
--- Includes a "hack" to have correct objectives' progress while quest isComplete = 1. Otherwise it would need to be done everywhere else in code
---@class QuestLogCache
local QuestLogCache = QuestieLoader:CreateModule("QuestLogCache")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type Sounds
local Sounds = QuestieLoader:ImportModule("Sounds")
---@type QuestEventHandler
local QuestEventHandler = QuestieLoader:ImportModule("QuestEventHandler")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")

local GetQuestLogTitle, C_QuestLog_GetQuestObjectives = QuestieCompat.GetQuestLogTitle, C_QuestLog.GetQuestObjectives

-- The client's QuestObjectiveType for a criteria tree. Such objectives (e.g. Forever's duel and emote quests) progress
-- with only CRITERIA_UPDATE and QUEST_LOG_UPDATE. Blizzard's published UI source does not declare the enum: 14 is what
-- Forever's objectives report (duel, emote and some profession quests, all of type "object").
local CRITERIA_TREE_OBJECTIVE_TYPE = 14

-- 3 * (Max possible number of quests in game quest log)
-- This is a safe value, even smaller would be enough. Too large won't effect performance
local MAX_QUEST_LOG_INDEX = 75

--[[
Example of data in cache table.
text contains Blizzard's accepted wording unchanged, including any progress counters.
Only progress and completion have raw_* counterparts alongside normalized values.

local cache = {
    [questId] = {
        title = "Quest name",
        questTag = "Dungeon", -- nil, "Dungeon", "Raid", etc.
        isComplete = nil,
        objectives = {
            {
                type = "monster",
                finished = false,
                numFulfilled = 2,
                numRequired = 3,
                text = "Objective Text slain: 2/3",
                raw_finished = false
                raw_numFulfilled = 2,
            },
            {
                type = "item",
                finished = false,
                numFulfilled = 0,
                numRequired = 5,
                text = "Objective2 : 0/5",
                raw_finished = false,
                raw_numFulfilled = 0,
            },
            ....
        },
    [questId2] = ....,
}
]]--


---@class QuestLogCacheObjectiveData
---@field type "monster"|"object"|"item"|"reputation"|"killcredit"|"event"|"spell"|string Includes client objective types unknown to Questie.
---@field objectiveType number? The client's QuestObjectiveType, e.g. CRITERIA_TREE_OBJECTIVE_TYPE.
---@field finished boolean
---@field numFulfilled number
---@field numRequired number
---@field text string Accepted native wording, unchanged; e.g. "Objective Text slain: 2/3".
---@field raw_finished boolean
---@field raw_numFulfilled number

---@class QuestLogCacheData
---@field title string
---@field questTag QuestTag
---@field isComplete -1|0|1 @ -1 = failed, 0 = not complete, 1 = complete
---@field objectives QuestLogCacheObjectiveData[]
---@field numRows number @The client's objective rows, including the empty ones objectives leaves out


---@type table<QuestId, QuestLogCacheData>
local cache = {}
local questCount = 0

-- Loading screens can temporarily lower objective counts. Protect each cached quest until its own
-- valid, non-regressing snapshot arrives, so an unavailable quest cannot freeze another quest's item decreases.
---@type table<QuestId, boolean>
local questsAwaitingRecovery = {}

--- NEVER EVER EDIT this table outside of the QuestLogCache module!  !!!
---@type table<QuestId, QuestLogCacheData>
QuestLogCache.questLog_DO_NOT_MODIFY = cache


---@param questId QuestId
---@param oldObjectives QuestLogCacheObjectiveData[]
---@param oldNumRows number @The client's rows when the quest was cached, empty ones included; 0 when not cached
---@param isCompleteAccordingToBlizzard number @ -1 = failed, nil = not complete, 1 = complete
---@param suppressRegressions boolean @ when true, retry stale counts and missing objective data during loading
---@return table? newObjectives, ObjectiveIndex[] changedObjIds, isComplete, boolean needsRetry, number numRows @Nil objectives or retained placeholder rows need another scan.
local function GetNewObjectives(questId, oldObjectives, oldNumRows, isCompleteAccordingToBlizzard, suppressRegressions)
    local newObjectives = {} -- creating a fresh one to be able revert to old easily in case of missing data
    local changedObjIds -- not assigning {} for easier nil when nothing changed
    local allObjectivesFinished = true -- default to true for easier handling
    local needsRetry = false
    -- Sounds wait until the whole snapshot is accepted. A later row can still reject it, and the
    -- retry would then play the same progress sound again.
    local playObjectiveComplete, playObjectiveProgress = false, false
    local objectives = C_QuestLog_GetQuestObjectives(questId)
    if not objectives then
        return nil, nil, isCompleteAccordingToBlizzard, false
    end

    -- Between PLAYER_LEAVING_WORLD and PLAYER_ENTERING_WORLD the client answers no rows and "not complete" for every
    -- logged quest. A quest that had rows has not lost them: read as all finished, it would be cached complete. That
    -- includes rows that are all empty, which the cache leaves out (Test of Faith, 1149).
    -- Unlike the loading-screen recovery this needs no event to start it. A failed quest loses its rows too and is accepted.
    if #objectives == 0 and oldNumRows > 0 and not isCompleteAccordingToBlizzard then
        return nil, nil, isCompleteAccordingToBlizzard, false
    end

    -- Forever's QuestMapFrame uses C_QuestLog.IsComplete for turn-in readiness. All visible rows can finish
    -- early (79242) or stay finished after banking a required item (3520). Keep the workaround for deliveries
    -- and empty rows, and the existing behavior on Era through MoP (QuestLogFrame uses GetQuestLogTitle).
    local canInferCompletion = not Questie.IsForever or #objectives == 0
    for _, objective in ipairs(objectives) do
        if objective.text == "" then
            canInferCompletion = true
        elseif not objective.type then
            -- HaveQuestData can be true before individual rows have their type.
            return nil, nil, isCompleteAccordingToBlizzard, false
        end
    end

    for objIndex=1, #objectives do -- iterate manually to be sure getting those in order
        local oldObj = oldObjectives[objIndex]
        local newObj = objectives[objIndex]

        if QuestieLib.IsObjectiveDataLoaded(newObj) then
            if (newObj.text ~= "") then -- Some quests have empty objectives, which shouldn't exist in the first place - We skip those
                -- Check if objective has changed
                if oldObj and oldObj.raw_numFulfilled == newObj.numFulfilled and oldObj.text == newObj.text and oldObj.raw_finished == newObj.finished and oldObj.numRequired == newObj.numRequired and oldObj.type == newObj.type then
                    -- Not changed
                    newObjectives[objIndex] = oldObj
                    allObjectivesFinished = allObjectivesFinished and oldObj.raw_finished
                else
                    -- Detect a regression: numFulfilled went down from what we had cached.
                    -- During zone transitions Blizzard temporarily returns stale (lower) objective counts
                    -- while it rebuilds its cache. We suppress these as cache misses so no sounds or
                    -- announces fire. Outside of zone transitions, all decreases are legitimate
                    -- (e.g. banking items, deleting items, using consumable quest items) and accepted.
                    if oldObj and newObj.numFulfilled < oldObj.raw_numFulfilled then
                        if suppressRegressions then
                            return nil, nil, isCompleteAccordingToBlizzard, true
                        end
                        -- not a zone transition — fall through and accept the decrease
                    end

                    -- objective has changed, add it to list of change ones
                    if (not changedObjIds) then
                        changedObjIds = { objIndex }
                    else
                        changedObjIds[#changedObjIds+1] = objIndex
                    end

                    -- Sounds are only for a cached objective that was still short of its required count.
                    -- New rows and already-done rows stay silent.
                    if oldObj and oldObj.numRequired ~= oldObj.numFulfilled then
                        if newObj.numRequired == newObj.numFulfilled then
                            -- Reached the required count.
                            playObjectiveComplete = true
                        elseif newObj.numFulfilled > oldObj.raw_numFulfilled then
                            -- Counted up but still short. Decreases and text-only changes stay silent.
                            playObjectiveProgress = true
                        end
                    end

                    allObjectivesFinished = allObjectivesFinished and newObj.finished -- if any objective is not finished, whole quest is not complete

                    newObjectives[objIndex] = {
                        text = newObj.text,
                        raw_finished = newObj.finished,
                        raw_numFulfilled = newObj.numFulfilled,
                        type = newObj.type,
                        objectiveType = newObj.objectiveType,
                        numRequired = newObj.numRequired,
                        finished = newObj.finished, -- gets overwritten with correct value later if quest isComplete
                        numFulfilled = newObj.numFulfilled, -- gets overwritten with correct value later if quest isComplete
                    }
                end
            end
        else -- objective text not in game's cache
            if oldObj then
                needsRetry = true
                Questie.Debug(Questie.DEBUG_INFO, "[GetNewObjectives] objective not in game's cache. Using addon's cache. questID, objIndex:", questId, objIndex)
                -- Extremely unlikely that the objective has changed from cached version as a change SHOULD trigger fetching data into game cache.
                -- Possible bug point if there comes desync issues.
                newObjectives[objIndex] = oldObj
                allObjectivesFinished = allObjectivesFinished and oldObj.raw_finished
            else
                Questie.Debug(Questie.DEBUG_INFO, "[GetNewObjectives] \"WARNING\" objective not in game's cache nor addon's cache. questID, objIndex:", questId,
                    objIndex)
                -- Objective has been never cached
                -- Tell to function caller that we couldn't get all required data from game's cache
                -- Don't loop rest of objectives as we won't anyway save those into cache[] and C_QuestLog.GetQuestObjectives() call already triggered game to initiate caching those into game's cache.
                return nil, nil, isCompleteAccordingToBlizzard, false
            end
        end
    end

    local isComplete = isCompleteAccordingToBlizzard
    if (not isCompleteAccordingToBlizzard) then
        -- A finished visible stage is not a finished sequenced quest. Premature completion would also
        -- make the recovery guard reject the next stage. Keep the legacy empty-row workaround otherwise.
        local allFinished = canInferCompletion and allObjectivesFinished and not QuestieCompat.IsQuestSequenced(questId)
        -- A missing unfinished row can hide progress during loading. On Forever even a finished row going
        -- blank can enable the empty-row workaround and announce a false completion. New empty rows are fine.
        -- Sequenced quests can legitimately lose rows as their stage changes.
        if suppressRegressions and not QuestieCompat.IsQuestSequenced(questId) then
            for index, oldObj in pairs(oldObjectives) do
                local wentBlank = Questie.IsForever and objectives[index] and objectives[index].text == ""
                if not newObjectives[index] and (not oldObj.raw_finished or wentBlank) then
                    return nil, nil, isCompleteAccordingToBlizzard, true
                end
            end
        end
        -- Rows that are all empty are not invalid rows beside real objectives but the quest's only goal, still to do
        -- (Test of Faith, 1149: leap from the planks). The client's flag decides. A quest without rows still infers
        -- completion, as deliveries need.
        local onlyEmptyRows = #objectives > 0 and next(newObjectives) == nil
        isComplete = (allFinished and not onlyEmptyRows) and 1 or 0
    end

    -- Every row was read without rejection. Recorded sounds imply changedObjIds, so the caller saves this snapshot.
    if playObjectiveComplete then
        Sounds.PlayObjectiveComplete()
    end
    if playObjectiveProgress then
        Sounds.PlayObjectiveProgress()
    end

    return newObjectives, changedObjIds, isComplete, needsRetry, #objectives
end

-- For profiling
QuestLogCache._GetNewObjectives = GetNewObjectives

---An event row can remain unfinished when its quest completes. Reopening must undo that display
---override even when the native row is unchanged. Unchanged rows still belong to the previous snapshot.
---@param objective QuestLogCacheObjectiveData
---@param isComplete -1|0|1
---@return QuestLogCacheObjectiveData
local function _WithQuestCompletion(objective, isComplete)
    local finished = isComplete == 1 or objective.raw_finished
    local count = isComplete == 1 and objective.numRequired or objective.raw_numFulfilled
    if objective.finished == finished and objective.numFulfilled == count then
        return objective
    end

    local updated = CopyTable(objective, true)
    updated.finished = finished
    updated.numFulfilled = count
    return updated
end

--- Updates questlogcache.
--- Remember to handle returned changes table even when cacheMiss == true. Returned changes are still valid. There may just be more changes that we couldn't get yet.
--- Called only from QuestEventHandler.
---@param questIdsToCheck table? @keys are the questIds
---@return boolean cacheMiss, table changes, table questIdsChecked, table questIdsUnlisted @cacheMiss = couldn't get all required data  ; changes[questId] = list of changed objectiveIndexes (may be an empty list if quest has no objectives) ; questIdsUnlisted = quests in the game's log that questIdsToCheck left out
function QuestLogCache.CheckForChanges(questIdsToCheck)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestLogCache.CheckForChanges]")

    local cacheMiss = false
    local changes = {} -- table key = questid of the changed quest, table value = list of changed objective ids
    local questIdsChecked = {} -- quests of the game's log this scan checked
    local questIdsUnlisted = {}

    for questLogIndex = 1, MAX_QUEST_LOG_INDEX do
        ----- title, level, questTag, isHeader, isCollapsed, isComplete, frequency, questID, startEvent, displayQuestID, isOnMap, hasLocalPOI, isTask, isBounty, isStory, isHidden, isScaling = GetQuestLogTitle(questLogIndex)

        local title, _, questTag, isHeader, _, isCompleteAccordingToBlizzard, _, questId = GetQuestLogTitle(questLogIndex)
        if (not title) then
            break -- We exceeded the valid quest log entries
        end
        if (not isHeader) and questIdsToCheck and (not questIdsToCheck[questId]) then
            questIdsUnlisted[questId] = true
        end
        if (not isHeader) and ((not questIdsToCheck) or questIdsToCheck[questId]) then -- check all quests if no list what to check, otherwise just ones in the list
            ---@cast questId number
            questIdsChecked[questId] = true

            if HaveQuestData(questId) then
                local cachedQuest = cache[questId]
                local cachedObjectives = cachedQuest and cachedQuest.objectives or {}

                -- During zone transitions (e.g. entering/leaving a dungeon) GetQuestLogTitle temporarily
                -- returns incorrect values (e.g. isCompleteAccordingToBlizzard being nil for quests that are actually complete and objective
                -- numFulfilled being 0 instead of what the player actually has).
                -- To avoid caching incorrect values, we skip the update entirely and set cacheMiss so we retry next QUEST_LOG_UPDATE.
                -- Outside them Blizzard is right, e.g. a completed quest whose items were used, sold, banked or deleted is incomplete again.
                local suppressRegressions = questsAwaitingRecovery[questId] == true
                local blizzardCacheIncorrect = suppressRegressions and (not isCompleteAccordingToBlizzard) and cachedQuest and cachedQuest.isComplete == 1
                if blizzardCacheIncorrect then
                    cacheMiss = true
                else
                    local cachedNumRows = cachedQuest and cachedQuest.numRows or 0
                    local newObjectives, changedObjIds, isComplete, needsRetry, numRows = GetNewObjectives(questId, cachedObjectives,
                        cachedNumRows, isCompleteAccordingToBlizzard, suppressRegressions)
                    cacheMiss = cacheMiss or needsRetry

                    if newObjectives then
                        -- Unchanged valid data confirms recovery too; retained placeholder rows do not.
                        if not needsRetry then
                            questsAwaitingRecovery[questId] = nil
                        end
                        if (not cachedQuest) or cachedQuest.isComplete ~= isComplete then
                            -- Publish completion changes even when the final stage removes objective rows.
                            -- An empty change list still notifies consumers of the new quest-wide status.
                            changedObjIds = {}
                            -- Empty native rows are omitted. Preserve sparse indices in ordered notifications.
                            for index, objective in pairs(newObjectives) do
                                changedObjIds[#changedObjIds + 1] = index
                                newObjectives[index] = _WithQuestCompletion(objective, isComplete)
                            end
                            table.sort(changedObjIds)
                        end

                        if cachedQuest and cachedQuest.isComplete == 0 and isComplete == 1 then
                            Sounds.PlayQuestComplete()
                        end

                        if changedObjIds then
                            if (not cache[questId]) then
                                -- Quest is new to cache
                                questCount = questCount + 1
                            end
                            -- Save to cache
                            cache[questId] = {
                                title = title,
                                questTag = questTag,
                                isComplete = isComplete,
                                objectives = newObjectives,
                                numRows = numRows,
                            }
                            changes[questId] = changedObjIds
                        end
                    else
                        cacheMiss = true
                    end
                end
            else
                Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestLogCache.CheckForChanges] HaveQuestData() == false. questId, index:", questId, questLogIndex)

                -- In theory this shouldn't happen, but it does. This is not error but an edge case.

                -- Game's quest log has the questId, but game doesn't have data of the quest right now.
                -- Use earlier cached version of the quest. This may very well be nonexisting version, which is okey.
                -- Query with HaveQuestData() triggers game to get the data and fire QUEST_LOG_UPDATE once game has the data.
                --   Does NOT trigger getting objectives data! (read: item data related to objectives)
                -- It is also possible that the objective data is somewhat corrupted and we can't get it - Thanks Blizzard.

                -- Speed up caching of objective items as HaveQuestData() won't trigger game to cache those.
                C_QuestLog_GetQuestObjectives(questId)

                cacheMiss = true
            end
        end
    end

    return cacheMiss, changes, questIdsChecked, questIdsUnlisted
end

---Protects cached quests from stale objective decreases until each quest's data recovers. Called at
---PLAYER_LEAVING_WORLD and at LOADING_SCREEN_ENABLED: either can come first, and the stale answers come after the first.
---@return nil
function QuestLogCache.OnLoadingScreenEnabled()
    questsAwaitingRecovery = {}
    for questId in pairs(cache) do
        questsAwaitingRecovery[questId] = true
    end
end


---@param questId QuestId
---@return nil
function QuestLogCache.RemoveQuest(questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestLogCache.RemoveQuest] remove questId:", questId)
    questsAwaitingRecovery[questId] = nil
    if cache[questId] then
        cache[questId] = nil
        questCount = questCount - 1
    end
end


--- Tests if game client's cache has all quest log quests and objectives cached.
--- Avoid using this function if possible.
---@return boolean gameCacheOK
function QuestLogCache.TestGameCache()
    local gameCacheOK = true
    for questLogIndex = 1, MAX_QUEST_LOG_INDEX do
        local title, _, _, isHeader, _, _, _, questId = GetQuestLogTitle(questLogIndex)
        if (not title) then
            break -- We exceeded the valid quest log entries
        end
        if (not isHeader) then
            -- Use the loader's client-wording checks, including Forever's counter-first placeholders.
            if not QuestieLib.GetLoadedQuestObjectives(questId) then
                gameCacheOK = false
            end
        end
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestLogCache.TestGameCache]", (gameCacheOK and "Cache ok." or "Cache missing data."))
    return gameCacheOK
end


---Reads the last accepted snapshot when a cache miss is expected, without reporting an error.
---Tracker and tooltip rendering can run before the initial snapshot loads or for party-only quests
---absent from the local cache. Those callers need nil to choose a fallback, not GetQuest's stack trace.
---This only reads the cache: it never queries Blizzard, starts a retry, or changes cached data.
---@param questId QuestId
---@return QuestLogCacheData? @Borrowed snapshot; NEVER modify the returned table or its objectives.
function QuestLogCache.TryGetQuest(questId)
    return cache[questId]
end

---Reads a quest that the caller expects to be cached; reports an error when that invariant is broken.
---Use TryGetQuest instead when absence is normal and the caller can render a fallback.
---@param questId QuestId
---@return QuestLogCacheData? @NEVER EVER MODIFY THE RETURNED TABLE
function QuestLogCache.GetQuest(questId)
    -- Fix the issue at function caller side if this error pops up.
    if (not cache[questId]) then
        Questie:Print(debugstack(1, 20, 4))
        Questie.Error("Please report this error. GetQuest: The quest doesn't exist in QuestLogCache.", questId)
        return
    end
    return cache[questId]
end

--- This is for debugging of #6734
function QuestLogCache.PrintQuestLogStates()
    -- Concat the questLogStates to the debug output to help debugging of #6734
    local cacheStr = "QuestLogCache: "
    for qId, _ in pairs(cache) do
        cacheStr = cacheStr .. qId .. ", "
    end

    local questLogStates = QuestEventHandler.GetQuestLogStates()
    local questLogStatesStr = "QuestEventHandler: "
    for qId, entry in pairs(questLogStates) do
        questLogStatesStr = questLogStatesStr .. qId .. "=" .. tostring(entry.state) .. " / "
    end

    local activeQuestsStr = "ActiveQuests: "
    for qId in ActiveQuests.Iterate() do
        activeQuestsStr = activeQuestsStr .. qId .. ", "
    end

    Questie.Error(cacheStr)
    Questie.Error(questLogStatesStr)
    Questie.Error(activeQuestsStr)
end

--- A wrapper function to add error check instead using exposed table directly.
---@param questId QuestId
---@return table<ObjectiveIndex, QuestLogCacheObjectiveData>? @NEVER EVER MODIFY THE RETURNED TABLE
function QuestLogCache.GetQuestObjectives(questId)
    -- Fix the issue at function caller side if this error pops up.
    if (not cache[questId]) then
        Questie:Print(debugstack(1, 20, 4))
        Questie.Error("Please report this error. GetQuestObjectives: The quest doesn't exist in QuestLogCache.", questId)
        QuestLogCache.PrintQuestLogStates()
        return
    end
    return cache[questId].objectives
end

---@return number @The amount of quests in the quest cache
function QuestLogCache.GetQuestCount()
    return questCount
end

---Whether a cached quest still has an unfinished criteria-tree objective, whose progress no quest event marks.
---@return boolean
function QuestLogCache.HasUnfinishedCriteriaObjective()
    for _, quest in pairs(cache) do
        for _, objective in pairs(quest.objectives) do
            if objective.objectiveType == CRITERIA_TREE_OBJECTIVE_TYPE and not objective.finished then
                return true
            end
        end
    end
    return false
end


---@param q table @quest
---@param i number @index of the objective
---@param o table @objective
local function DebugPrintObjective(q, i, o)
    if (o.raw_numFulfilled == o.numFulfilled) and (o.raw_finished == o.finished) then
        print(" ", i.."/"..#q.objectives..":",
            o.numFulfilled.."/"..o.numRequired.."="..tostring(o.finished),
            o.type,
            "\""..o.text.."\"")
    else
        print(" ", i.."/"..#q.objectives..":",
            o.raw_numFulfilled.."/"..o.numRequired.."="..tostring(o.raw_finished),
            "FIX:", o.numFulfilled.."/"..o.numRequired.."="..tostring(o.finished),
            o.type,
            "\""..o.text.."\"")
    end
end

--- Debug function, prints whole cache
function QuestLogCache.DebugPrintCache()
    print("DebugPrintCache", GetTime())
    local count = 0
    for questId, q in pairs(cache) do
        count = count + 1
        print("Quest: ("..questId..") \""..q.title.."\" questTag="..tostring(q.questTag) ,"isComplete="..tostring(q.isComplete))
        if not next(q.objectives) then
            print("  no objectives")
        else
            for i, o in ipairs(q.objectives) do
                DebugPrintObjective(q, i, o)
            end
        end
    end
    print("Total Quests ", count)
end

--- Debug function, prints changes
function QuestLogCache.DebugPrintCacheChanges(cacheMiss, changes)
    local highlight = ((not cacheMiss) and (not next(changes))) or (cacheMiss and next(changes)) -- highlight untypical cases. they are okey, but sometimes interesting.
    print("DebugPrintCacheChanges", GetTime(), (highlight and "\124cffFF4444CacheMiss:\124r" or "CacheMiss"), cacheMiss)

    for questId, objIndexes in pairs(changes) do
        local q = cache[questId]
        print("Quest: ("..questId..") \""..q.title.."\" questTag="..tostring(q.questTag) ,"isComplete="..tostring(q.isComplete))
        if not next(objIndexes) then
            print("  no objectives changed (or quest doesn't have objectives)")
        else
            for _, i in ipairs(objIndexes) do
                DebugPrintObjective(q, i, q.objectives[i])
            end
        end
    end
end
