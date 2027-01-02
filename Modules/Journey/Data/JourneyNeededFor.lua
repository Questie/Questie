---Reverse lookups for quest chains and Journey detail pages. Build the chain index first so opening a diagram
---from the tracker does not require indexing objectives, items or drops. Both scans yield between records.
---@class JourneyNeededFor
local JourneyNeededFor = QuestieLoader:CreateModule("JourneyNeededFor")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type JourneyThread
local JourneyThread = QuestieLoader:ImportModule("JourneyThread")

---@alias JourneyNeededFor.Kind "item"|"npc"|"object"

---Empty until Build is done. A quest can be there twice for one, when it needs it in two ways.
---@type table<JourneyNeededFor.Kind, table<number, QuestId[]>>
local questIdsByKind = {item = {}, npc = {}, object = {}}
---Empty until Build is done
---@type table<"npc"|"object", table<number, ItemId[]>>
local questItemIdsByKind = {npc = {}, object = {}}
local dependentQuestIds = {}
local startFollowUps = {}
local questHierarchy = {parent = {}, child = {}}
local chainPredecessors, breadcrumbFollowUps, breadcrumbInputs = {}, {}, {}
local replacements = {}
-- The first waiter starts the scan. Once the index is published, new requests run immediately.
local waitingForChains = {}
---Whether it was started building already
---@type boolean
local isStarted = false

---@param byId table<number, number[]>
---@param id number
---@param value number
local function _Add(byId, id, value)
    byId[id] = byId[id] or {}
    table.insert(byId[id], value)
end

---@param ... number[]
---@return number[] ids Of all the lists, each once
local function _Unique(...)
    local ids, isAdded = {}, {}
    for _, list in ipairs({...}) do
        for _, id in ipairs(list) do
            if not isAdded[id] then
                isAdded[id] = true
                table.insert(ids, id)
            end
        end
    end
    return ids
end

local function _SortedUnique(ids)
    if not ids then return {} end
    local sorted = _Unique(ids)
    table.sort(sorted)
    return sorted
end

---@param questId QuestId
---@param itemId ItemId
---@return boolean
local function _IsStartedBy(questId, itemId)
    local startedBy = QuestieDB.QueryQuestSingle(questId, "startedBy")
    for _, starter in ipairs(startedBy and startedBy[3] or {}) do
        if starter == itemId then
            return true
        end
    end
    return false
end

-- Use a shared chain endpoint to narrow the search before reading objectives.
-- Never identify a replacement from its title, the ordering of IDs or a shared
-- follow-up alone. New and old quests may have different localized names.
local function _ChainEndpoint(id, redirects)
    local nextId = QuestieDB.QueryQuestSingle(id, "nextQuestInChain")
    if nextId and nextId > 0 then return redirects[nextId] or nextId end
    local previous = QuestieDB.QueryQuestSingle(id, "preQuestSingle") or QuestieDB.QueryQuestSingle(id, "preQuestGroup")
    if previous and previous[1] then return -math.abs(previous[1]) end
end

-- Identical objectives can belong to different branches with different eligibility.
local stepFields = {
    "zoneOrSort", "preQuestSingle", "preQuestGroup", "parentQuest", "breadcrumbForQuestId",
    "availableStartingWith", "availableUntilCompleted", "disabledByQuest", "specialFlags",
    "requiredClasses", "requiredRaces", "requiredLevel", "requiredMaxLevel", "requiredMinRep", "requiredMaxRep",
    "requiredSkill", "requiredRanks", "requiredSpecialization", "requiredSpell", "requiredSourceItems", "sourceItemId",
}
local function _SameStep(legacy, current)
    for _, key in ipairs(stepFields) do
        if not QuestieLib.equals(QuestieDB.QueryQuestSingle(legacy, key), QuestieDB.QueryQuestSingle(current, key)) then
            return false
        end
    end
    local objectives = QuestieDB.QueryQuestSingle(legacy, "objectives")
    for _, targets in pairs(objectives or {}) do
        if next(targets) then return QuestieLib.equals(objectives, QuestieDB.QueryQuestSingle(current, "objectives")) end
    end
    return false
end

local function _FindReplacements(yieldIfNeeded)
    local redirects = {}
    if not Questie.IsForever then return redirects end
    local pointers = QuestieDB.QuestPointers
    local declared = QuestieCorrections.questReplacements or {}
    for id, destination in pairs(declared) do
        if pointers[destination] then redirects[id] = destination end
    end
    local candidates = {}
    for id, hidden in pairs(QuestieCorrections.hiddenQuests) do
        if hidden == true and pointers[id] and not declared[id] and not QuestieCorrections.phaseHiddenQuests[id] then
            local endpoint = _ChainEndpoint(id, redirects)
            if endpoint then _Add(candidates, endpoint, id) end
        end
        yieldIfNeeded()
    end
    if not next(candidates) then return redirects end

    local matches = {}
    for id in pairs(pointers) do
        if not QuestieCorrections.hiddenQuests[id] or QuestieCorrections.phaseHiddenQuests[id] then
            local endpoint = _ChainEndpoint(id, redirects)
            local bucket = candidates[endpoint]
            if bucket then
                for _, legacy in ipairs(bucket) do
                    if _SameStep(legacy, id) then
                        -- Multiple matching rows are ambiguous, regardless of scan order.
                        if matches[legacy] == nil then matches[legacy] = id else matches[legacy] = false end
                    end
                end
            end
        end
        yieldIfNeeded()
    end
    for legacy, id in pairs(matches) do
        if id then redirects[legacy] = id end
    end
    return redirects
end

---Resolve legacy quest references for Journey's chain graph.
---@param questId QuestId?
---@return QuestId?
function JourneyNeededFor.ResolveQuestId(questId)
    return replacements[questId] or questId
end

---@param questId QuestId
---@return QuestId?
function JourneyNeededFor.GetNextQuest(questId)
    local nextId = JourneyNeededFor.ResolveQuestId(QuestieDB.GetNextQuestInChain(questId))
    local breadcrumbId = JourneyNeededFor.ResolveQuestId(QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId"))
    -- A shared destination is optional. Distinct targets need both links.
    return nextId and nextId > 0 and nextId ~= questId and nextId ~= breadcrumbId and nextId or nil
end

---@async
---@param yieldIfNeeded async fun()
function JourneyNeededFor.BuildChains(yieldIfNeeded)
    replacements = _FindReplacements(yieldIfNeeded)
    local dependents = {}
    local startLinks = {}
    local hierarchy = {parent = {}, child = {}}
    local predecessors, breadcrumbs, inputs = {}, {}, {}
    for questId in pairs(QuestieDB.QuestPointers) do
        -- The replacement's own row describes the current chain. Other current rows can still reference legacy IDs.
        if JourneyNeededFor.ResolveQuestId(questId) == questId then
            -- Some relationships are recorded at only one end in QuestieDB.
            local nextId = JourneyNeededFor.GetNextQuest(questId)
            local breadcrumbTarget = JourneyNeededFor.ResolveQuestId(QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId"))
            if nextId then _Add(predecessors, nextId, questId) end
            if breadcrumbTarget and breadcrumbTarget > 0 then
                _Add(inputs, breadcrumbTarget, questId)
                _Add(breadcrumbs, questId, breadcrumbTarget)
            end
            for _, breadcrumbId in ipairs(QuestieDB.QueryQuestSingle(questId, "breadcrumbs") or {}) do
                _Add(breadcrumbs, JourneyNeededFor.ResolveQuestId(breadcrumbId), questId)
            end
            local parent = JourneyNeededFor.ResolveQuestId(QuestieDB.QueryQuestSingle(questId, "parentQuest"))
            local start = JourneyNeededFor.GetAvailableStartingWith(questId)
            if start then _Add(startLinks, start, questId) end
            if parent and parent > 0 then
                _Add(hierarchy.parent, questId, parent)
                _Add(hierarchy.child, parent, questId)
            end
            for _, child in ipairs(QuestieDB.QueryQuestSingle(questId, "childQuests") or {}) do
                child = JourneyNeededFor.ResolveQuestId(child)
                _Add(hierarchy.child, questId, child)
                _Add(hierarchy.parent, child, questId)
            end
            for _, prerequisite in ipairs(QuestieDB.QueryQuestSingle(questId, "preQuestSingle") or {}) do
                _Add(dependents, JourneyNeededFor.ResolveQuestId(prerequisite), questId)
            end
            for _, prerequisite in ipairs(QuestieDB.QueryQuestSingle(questId, "preQuestGroup") or {}) do
                local requiredId = JourneyNeededFor.ResolveQuestId(math.abs(prerequisite))
                _Add(dependents, requiredId, questId)
                if prerequisite > 0 and QuestieDB.QuestPointers[requiredId] then
                    for _, alternative in ipairs(QuestieDB.QueryQuestSingle(requiredId, "exclusiveTo") or {}) do
                        _Add(dependents, JourneyNeededFor.ResolveQuestId(alternative), questId)
                    end
                end
            end
        end
        yieldIfNeeded()
    end
    dependentQuestIds = dependents
    startFollowUps = startLinks
    questHierarchy = hierarchy
    chainPredecessors, breadcrumbFollowUps, breadcrumbInputs = predecessors, breadcrumbs, inputs
    local callbacks = waitingForChains
    waitingForChains = nil
    for _, callback in ipairs(callbacks or {}) do xpcall(callback, CallErrorHandler) end
end

---Share a single scan across Journey and any pending diagram requests.
---@param callback fun()
function JourneyNeededFor.WhenChainsBuilt(callback)
    if not waitingForChains then
        callback()
        return
    end
    table.insert(waitingForChains, callback)
    if #waitingForChains == 1 then
        JourneyThread.StartInBackground("JourneyQuestChains", JourneyNeededFor.BuildChains)
    end
end

---Goes through the objectives of every quest, {creatures, objects, items, reputation, kill credits, spells}, and the items it
---needs otherwise (requiredSourceItems), or gives to be used or delivered (sourceItemId). Yields, so it runs in a thread.
---@async
---@param yieldIfNeeded async fun() Of the budget it runs in, see JourneyThread
function JourneyNeededFor.Build(yieldIfNeeded)
    local byKind = {item = {}, npc = {}, object = {}}
    for questId in pairs(QuestieDB.QuestPointers) do
        local objectives = QuestieDB.QueryQuestSingle(questId, "objectives") or {}
        for _, creature in ipairs(objectives[1] or {}) do _Add(byKind.npc, creature[1], questId) end
        for _, object in ipairs(objectives[2] or {}) do _Add(byKind.object, object[1], questId) end
        for _, item in ipairs(objectives[3] or {}) do _Add(byKind.item, item[1], questId) end
        -- {{creatures}, base creature, text}
        for _, killCredit in ipairs(objectives[5] or {}) do
            for _, npcId in ipairs(killCredit[1] or {}) do _Add(byKind.npc, npcId, questId) end
            if killCredit[2] then _Add(byKind.npc, killCredit[2], questId) end
        end
        -- {spell, text, the item it is cast with}
        for _, spell in ipairs(objectives[6] or {}) do
            if spell[3] then _Add(byKind.item, spell[3], questId) end
        end
        for _, itemId in ipairs(QuestieDB.QueryQuestSingle(questId, "requiredSourceItems") or {}) do
            _Add(byKind.item, itemId, questId)
        end
        -- 0 for most quests, which give nothing. For a quest that an item starts it is that item, which the quest doesn't
        -- need: the page of the item lists it as the quest it starts.
        local sourceItemId = QuestieDB.QueryQuestSingle(questId, "sourceItemId")
        if sourceItemId and sourceItemId > 0 and not _IsStartedBy(questId, sourceItemId) then
            _Add(byKind.item, sourceItemId, questId)
        end
        yieldIfNeeded()
    end

    local itemIdsByKind = {npc = {}, object = {}}
    for itemId in pairs(byKind.item) do
        -- Those with too many sources, like cloth that every humanoid drops, would be on the page of each
        if not QuestieCorrections.questItemBlacklist[itemId] then
            for _, npcId in ipairs(QuestieDB.QueryItemSingle(itemId, "npcDrops") or {}) do _Add(itemIdsByKind.npc, npcId, itemId) end
            for _, objectId in ipairs(QuestieDB.QueryItemSingle(itemId, "objectDrops") or {}) do _Add(itemIdsByKind.object, objectId, itemId) end
        end
        yieldIfNeeded()
    end
    questIdsByKind, questItemIdsByKind = byKind, itemIdsByKind
end

---Start the remaining indexes only when Journey itself opens. Refresh its details once both scans are done.
---@param onBuilt fun()
function JourneyNeededFor.Start(onBuilt)
    if isStarted then return end
    isStarted = true
    JourneyNeededFor.WhenChainsBuilt(function()
        JourneyThread.StartInBackground("JourneyNeededFor", function(yieldIfNeeded)
            JourneyNeededFor.Build(yieldIfNeeded)
            xpcall(onBuilt, CallErrorHandler)
        end)
    end)
end

---Candidate follow-ups. Journey resolves faction and prerequisite alternatives when it renders them.
---@param questId QuestId
---@return QuestId[]
function JourneyNeededFor.GetDependentQuestIds(questId)
    return _SortedUnique(dependentQuestIds[questId])
end

---@param questId QuestId
---@return QuestId[]
function JourneyNeededFor.GetChainPredecessorIds(questId)
    return _SortedUnique(chainPredecessors[questId])
end

---@param questId QuestId
---@return QuestId[]
function JourneyNeededFor.GetBreadcrumbFollowUpIds(questId)
    return _SortedUnique(breadcrumbFollowUps[questId])
end

---@param questId QuestId
---@return QuestId[]
function JourneyNeededFor.GetBreadcrumbInputs(questId)
    local ids = {}
    for _, id in ipairs(QuestieDB.QueryQuestSingle(questId, "breadcrumbs") or {}) do
        ids[#ids + 1] = JourneyNeededFor.ResolveQuestId(id)
    end
    return _Unique(ids, _SortedUnique(breadcrumbInputs[questId]))
end

---@param questId QuestId
---@return QuestId?
function JourneyNeededFor.GetAvailableStartingWith(questId)
    local start = QuestieDB.QueryQuestSingle(questId, "availableStartingWith")
    return start and start > 0 and JourneyNeededFor.ResolveQuestId(start) or nil
end

---@param questId QuestId
---@return QuestId[]
function JourneyNeededFor.GetAvailableStartingWithFollowUps(questId)
    return _SortedUnique(startFollowUps[questId])
end

---@param questId QuestId
---@param relation "parent"|"child"
---@return QuestId[]
function JourneyNeededFor.GetQuestHierarchyIds(questId, relation)
    return _SortedUnique(questHierarchy[relation][questId])
end

---The quests that need an item, NPC or object. For an item also those QuestieDB relates to it (relatedQuests, which only a
---few have).
---@param kind JourneyNeededFor.Kind
---@param id number
---@return QuestId[] questIds In no order, each once
function JourneyNeededFor.GetQuestIds(kind, id)
    local related = kind == "item" and QuestieDB.QueryItemSingle(id, "relatedQuests") or {}
    return _Unique(questIdsByKind[kind][id] or {}, related)
end

---The items quests need that an NPC drops or an object contains, without those that have too many sources
---(questItemBlacklist).
---@param kind "npc"|"object"
---@param id number
---@return ItemId[] itemIds In no order
function JourneyNeededFor.GetQuestItemIds(kind, id)
    return _Unique(questItemIdsByKind[kind][id] or {})
end

return JourneyNeededFor
