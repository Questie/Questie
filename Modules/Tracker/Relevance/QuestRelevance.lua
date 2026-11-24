-- Tells how relevant a tracked quest is to the zone the player is in, from where the quest's remaining work is.
-- A guess may only call a quest far when the database says where the work is: a quest wrongly shown costs a few
-- lines in the tracker, a quest wrongly called far hides one the player could be working on.
---@class QuestRelevance
local QuestRelevance = QuestieLoader:CreateModule("QuestRelevance")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type ZoneAdjacency
local ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")

---How near the remaining work of a quest is.
---"current": some of it is in the player's zone. "neighbour": some of it is in a bordering zone.
---"far": all of it is further away, in a dungeon the player is not in, or on another continent.
---"noLocation": nothing says where the work is, it can be done almost anywhere, or its distance cannot be judged yet.
---@alias QuestTier "current"|"neighbour"|"far"|"noLocation"

---What the database says about where one objective is worked on.
---"located": at least one zone is known. "unknown": no zone is known. "anywhere": too many zones to point anywhere.
---@alias ObjectiveLocation "located"|"unknown"|"anywhere"

-- An item that comes from more zones than this, like cloth or vendor goods, says nothing about where to go.
-- In a sample of the Forever database, 9 in 10 quest items with a known source come from at most three zones.
local MAX_ITEM_ZONES = 3

---Adds a zone the player can be in. Database IDs that are no such zone are left out, so they cannot make a quest far.
---@param zoneIds table<AreaId, true>
---@param zoneId AreaId? The database uses 0 for an unknown zone, which about a quarter of all NPCs and objects have.
---@return boolean added
local function _AddZone(zoneIds, zoneId)
    if (not zoneId) or zoneId <= 0 then
        return false
    end

    -- Sub-areas and the second area ID of a dungeon stand for their zone.
    zoneId = ZoneDB:GetParentZoneId(zoneId) or zoneId
    -- ZoneDB lists a few areas with the map ID 0, which is no map.
    if ZoneDB.IsDungeonZone(zoneId) or (ZoneDB:GetUiMapIdByAreaId(zoneId) or 0) > 0 then
        zoneIds[zoneId] = true
        return true
    end
    return false
end

---@param zoneIds table<AreaId, true>
---@param npcId NpcId?
---@return boolean added
local function _AddNpcZone(zoneIds, npcId)
    return npcId ~= nil and _AddZone(zoneIds, QuestieDB.QueryNPCSingle(npcId, "zoneID"))
end

---@param zoneIds table<AreaId, true>
---@param objectId ObjectId?
---@return boolean added
local function _AddObjectZone(zoneIds, objectId)
    return objectId ~= nil and _AddZone(zoneIds, QuestieDB.QueryObjectSingle(objectId, "zoneID"))
end

---Adds the zones of everything the item comes from: the NPCs and objects that drop it and the vendors that sell it.
---Sources without a known zone are not counted, so an item with a few known and many unknown sources is still located.
---@param zoneIds table<AreaId, true>
---@param itemId ItemId?
---@return ObjectiveLocation
local function _AddItemZones(zoneIds, itemId)
    local item = itemId and QuestieDB:GetItem(itemId)
    if not item then
        return "unknown"
    end

    local itemZoneIds = {}
    for _, source in pairs(item.Sources) do
        if source.Type == "object" then
            _AddObjectZone(itemZoneIds, source.Id)
        else
            _AddNpcZone(itemZoneIds, source.Id)
        end
    end

    local zoneCount = 0
    for _ in pairs(itemZoneIds) do
        zoneCount = zoneCount + 1
    end
    if zoneCount == 0 then
        return "unknown"
    elseif zoneCount > MAX_ITEM_ZONES then
        return "anywhere"
    end

    for zoneId in pairs(itemZoneIds) do
        zoneIds[zoneId] = true
    end
    return "located"
end

---Adds the zones of an objective's targets. Several targets are alternatives, so one known zone locates the objective.
---@param zoneIds table<AreaId, true>
---@param objective table Database data of an objective: its Type with an Id, IdList, Coordinates or ItemSourceId.
---@return ObjectiveLocation
local function _AddObjectiveZones(zoneIds, objective)
    local objectiveType = objective.Type
    local added = false
    if objectiveType == "monster" then
        added = _AddNpcZone(zoneIds, objective.Id)
    elseif objectiveType == "object" then
        added = _AddObjectZone(zoneIds, objective.Id)
    elseif objectiveType == "item" then
        return _AddItemZones(zoneIds, objective.Id)
    elseif objectiveType == "killcredit" then
        for _, npcId in pairs(objective.IdList or {}) do
            added = _AddNpcZone(zoneIds, npcId) or added
        end
    elseif objectiveType == "event" then
        for zoneId in pairs(objective.Coordinates or {}) do
            added = _AddZone(zoneIds, zoneId) or added
        end
    elseif objectiveType == "spell" then
        -- The spell is cast with an item, so the work starts where that item is.
        return _AddItemZones(zoneIds, objective.ItemSourceId)
    end
    -- Reputation and other types have no target.
    return added and "located" or "unknown"
end

---Adds zones from the objectives only Questie lists. They are hints on top of the quest's own objectives:
---they can add a zone, but an unknown or widely available one does not make the quest unknown.
---@param zoneIds table<AreaId, true>
---@param quest TrackerQuest
local function _AddSpecialObjectiveZones(zoneIds, quest)
    for _, specialObjective in pairs(quest.SpecialObjectives or {}) do
        if not specialObjective.Completed then
            if specialObjective.Type == "item" then
                -- A required item gets a spawn list once its map icons are drawn. Its sources do not depend on that.
                _AddItemZones(zoneIds, specialObjective.Id)
            elseif specialObjective.spawnList then
                -- Extra objectives from corrections bring their own spawns, sometimes without an NPC or object.
                for _, spawnData in pairs(specialObjective.spawnList) do
                    for zoneId in pairs(spawnData.Spawns or {}) do
                        _AddZone(zoneIds, zoneId)
                    end
                end
            else
                _AddObjectiveZones(zoneIds, specialObjective)
            end
        end
    end
end

---Adds the zones of the unfinished objectives.
---@param zoneIds table<AreaId, true>
---@param quest TrackerQuest
---@return ObjectiveLocation location "unknown" when at least one unfinished objective has no known zone,
---"anywhere" when one of them can be worked on almost anywhere.
local function _AddUnfinishedObjectiveZones(zoneIds, quest)
    local databaseObjectives = quest.enrichment and quest.enrichment.ObjectiveData or {}
    local location = "located"
    for _, objective in ipairs(quest.Objectives) do
        if not objective.Completed then
            -- The database knows the real targets: a native "monster" objective can be a kill credit for several NPCs.
            -- An objective added by the tracker has no native index and carries its own type and ID.
            local objectiveLocation = _AddObjectiveZones(zoneIds, databaseObjectives[objective.NativeIndex] or objective)
            if objectiveLocation == "anywhere" then
                return "anywhere"
            elseif objectiveLocation == "unknown" then
                location = "unknown"
            end
        end
    end

    _AddSpecialObjectiveZones(zoneIds, quest)
    return location
end

---Adds the zones of everyone the quest can be turned in to.
---@param zoneIds table<AreaId, true>
---@param quest TrackerQuest
local function _AddFinisherZones(zoneIds, quest)
    local finisher = quest.Finisher or {}
    for _, npcId in pairs(finisher.NPC or {}) do
        _AddNpcZone(zoneIds, npcId)
    end
    for _, objectId in pairs(finisher.GameObject or {}) do
        _AddObjectZone(zoneIds, objectId)
    end
end

---The zones in which the quest's remaining work is.
---An unfinished quest is where the targets of its unfinished objectives are, a finished one where it is turned in.
---The zone of the quest log header stands in for whatever the database cannot place. The quest starter is never
---used: it says where the quest was picked up, not where the work is.
---@param quest TrackerQuest
---@return AreaId[] zoneIds Lowest ID first. Empty when nothing says where the work is or it can be done almost anywhere.
function QuestRelevance.GetZoneIds(quest)
    local complete = quest:IsComplete()
    -- While objectives load, the quest looks like one without objectives and would point at its finisher.
    -- A failed quest has to be abandoned, which is done from anywhere.
    if (not quest.objectivesLoaded) or complete == -1 then
        return {}
    end

    ---@type table<AreaId, true>
    local zoneIds = {}
    local isPlaced
    if complete == 1 or quest.isComplete or #quest.Objectives == 0 then
        _AddFinisherZones(zoneIds, quest)
        isPlaced = next(zoneIds) ~= nil
    else
        local location = _AddUnfinishedObjectiveZones(zoneIds, quest)
        if location == "anywhere" then
            return {}
        end
        isPlaced = location == "located" and next(zoneIds) ~= nil
    end

    -- Positive header IDs are zones, negative ones are categories like a class or a profession. With a part of the
    -- work unplaced and no header zone, the known zones alone would call the quest far while that part is nearby.
    if (not isPlaced) and (not _AddZone(zoneIds, quest.zoneOrSort)) then
        return {}
    end

    local sortedZoneIds = {}
    for zoneId in pairs(zoneIds) do
        sortedZoneIds[#sortedZoneIds + 1] = zoneId
    end
    table.sort(sortedZoneIds)
    return sortedZoneIds
end

---The best tier across the zones in which the quest's remaining work is.
---@param quest TrackerQuest
---@param playerZoneId AreaId? The zone or dungeon the player is in.
---@return QuestTier
function QuestRelevance.GetTier(quest, playerZoneId)
    local zoneIds = QuestRelevance.GetZoneIds(quest)
    -- Without the player's zone nothing can be called far either.
    if #zoneIds == 0 or (not playerZoneId) then
        return "noLocation"
    end

    playerZoneId = ZoneDB:GetParentZoneId(playerZoneId) or playerZoneId
    for _, zoneId in ipairs(zoneIds) do
        if zoneId == playerZoneId then
            return "current"
        end
    end

    -- A dungeon borders nothing. Any other zone needs its borders built before a quest outside it can be called far.
    if ZoneDB.IsDungeonZone(playerZoneId) then
        return "far"
    elseif not ZoneAdjacency.KnowsNeighboursOf(playerZoneId) then
        return "noLocation"
    end

    for _, zoneId in ipairs(zoneIds) do
        if ZoneAdjacency.AreNeighbours(zoneId, playerZoneId) then
            return "neighbour"
        end
    end
    return "far"
end
