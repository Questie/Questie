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
---"recent": some of it is in a zone the player was in a short while ago (only when the caller passes those zones).
---"far": all of it is further away, in a dungeon the player is not in, or on another continent.
---"noLocation": nothing says where the work is, it can be done almost anywhere (unless the caller places such work),
---or its distance cannot be judged yet.
---@alias QuestTier "current"|"neighbour"|"recent"|"far"|"noLocation"

---One part of a quest's work, such as one objective: it can be done in any of these zones.
---@alias QuestPlace AreaId[]

-- How much a quest pulls its group up, by where its work is: in the player's zone, next door, or in the zones the
-- player was in before (most recent first). Measured with the tracker lab on recorded play (LAZY_TRACKER.md).
local SCORE_HERE = 1
local SCORE_NEIGHBOUR = 0.5
local SCORE_RECENT = {0.5, 0.25}

---What the database says about where one objective is worked on.
---"located": at least one zone is known. "unknown": no zone is known. "anywhere": too many zones to point anywhere.
---@alias ObjectiveLocation "located"|"unknown"|"anywhere"

-- Work that can be done in more zones than this, like an item from cloth or vendor goods, says little about where to
-- go. Unless the caller places such items, they leave the quest without a location; when placed, they never count as
-- specific work in the player's zone. In a sample of the Forever database, 9 in 10 quest items with a known source come
-- from at most three zones.
local MAX_SPECIFIC_ZONES = 3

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
---@param placesWidespreadItems boolean An item from more than MAX_SPECIFIC_ZONES zones adds them all, instead of
---counting as "anywhere".
---@return ObjectiveLocation
local function _AddItemZones(zoneIds, itemId, placesWidespreadItems)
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
    elseif zoneCount > MAX_SPECIFIC_ZONES and (not placesWidespreadItems) then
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
---@param placesWidespreadItems boolean
---@return ObjectiveLocation
local function _AddObjectiveZones(zoneIds, objective, placesWidespreadItems)
    local objectiveType = objective.Type
    local added = false
    if objectiveType == "monster" then
        added = _AddNpcZone(zoneIds, objective.Id)
    elseif objectiveType == "object" then
        added = _AddObjectZone(zoneIds, objective.Id)
    elseif objectiveType == "item" then
        return _AddItemZones(zoneIds, objective.Id, placesWidespreadItems)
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
        return _AddItemZones(zoneIds, objective.ItemSourceId, placesWidespreadItems)
    end
    -- Reputation and other types have no target.
    return added and "located" or "unknown"
end

---Adds a place to the list when it holds a zone.
---@param places QuestPlace[]
---@param zoneIds table<AreaId, true>
local function _AddPlace(places, zoneIds)
    local place = {}
    for zoneId in pairs(zoneIds) do
        place[#place + 1] = zoneId
    end
    if #place > 0 then
        table.sort(place)
        places[#places + 1] = place
    end
end

---Adds places from the objectives only Questie lists. They are hints on top of the quest's own objectives:
---they can add a place, but an unknown or widely available one does not make the quest unknown.
---@param places QuestPlace[]
---@param quest TrackerQuest
---@param placesWidespreadItems boolean
local function _AddSpecialObjectivePlaces(places, quest, placesWidespreadItems)
    for _, specialObjective in pairs(quest.SpecialObjectives or {}) do
        if not specialObjective.Completed then
            local zoneIds = {}
            if specialObjective.Type == "item" then
                -- A required item gets a spawn list once its map icons are drawn. Its sources do not depend on that.
                _AddItemZones(zoneIds, specialObjective.Id, placesWidespreadItems)
            elseif specialObjective.spawnList then
                -- Extra objectives from corrections bring their own spawns, sometimes without an NPC or object.
                for _, spawnData in pairs(specialObjective.spawnList) do
                    for zoneId in pairs(spawnData.Spawns or {}) do
                        _AddZone(zoneIds, zoneId)
                    end
                end
            else
                _AddObjectiveZones(zoneIds, specialObjective, placesWidespreadItems)
            end
            _AddPlace(places, zoneIds)
        end
    end
end

---Adds one place per unfinished objective.
---@param places QuestPlace[]
---@param quest TrackerQuest
---@return ObjectiveLocation location "unknown" when at least one unfinished objective has no known zone,
---"anywhere" when one of them can be worked on almost anywhere and such work is not placed.
local function _AddUnfinishedObjectivePlaces(places, quest, placesWidespreadItems)
    local databaseObjectives = quest.enrichment and quest.enrichment.ObjectiveData or {}
    local location = "located"
    for _, objective in ipairs(quest.Objectives) do
        if not objective.Completed then
            -- The database knows the real targets: a native "monster" objective can be a kill credit for several NPCs.
            -- An objective added by the tracker has no native index and carries its own type and ID.
            local zoneIds = {}
            local databaseObjective = databaseObjectives[objective.NativeIndex] or objective
            local objectiveLocation = _AddObjectiveZones(zoneIds, databaseObjective, placesWidespreadItems)
            if objectiveLocation == "anywhere" then
                return "anywhere"
            elseif objectiveLocation == "unknown" then
                location = "unknown"
            end
            _AddPlace(places, zoneIds)
        end
    end

    _AddSpecialObjectivePlaces(places, quest, placesWidespreadItems)
    return location
end

---Adds the place of everyone the quest can be turned in to.
---@param places QuestPlace[]
---@param quest TrackerQuest
local function _AddFinisherPlace(places, quest)
    local finisher = quest.Finisher or {}
    local zoneIds = {}
    for _, npcId in pairs(finisher.NPC or {}) do
        _AddNpcZone(zoneIds, npcId)
    end
    for _, objectId in pairs(finisher.GameObject or {}) do
        _AddObjectZone(zoneIds, objectId)
    end
    _AddPlace(places, zoneIds)
end

---Where the quest's remaining work is, one place per part of it.
---An unfinished quest is where the targets of its unfinished objectives are, a finished one where it is turned in.
---The zone of the quest log header stands in for whatever the database cannot place. The quest starter is never
---used: it says where the quest was picked up, not where the work is.
---@param quest TrackerQuest
---@param placesWidespreadItems boolean? An item from many zones places the work in all of them. Otherwise such work
---leaves the quest without a location.
---@return QuestPlace[] places Empty when nothing says where the work is, or it can be done almost anywhere and is not
---placed.
function QuestRelevance.GetPlaces(quest, placesWidespreadItems)
    local complete = quest:IsComplete()
    -- While objectives load, the quest looks like one without objectives and would point at its finisher.
    -- A failed quest has to be abandoned, which is done from anywhere.
    if (not quest.objectivesLoaded) or complete == -1 then
        return {}
    end

    ---@type QuestPlace[]
    local places = {}
    local isPlaced
    if complete == 1 or quest.isComplete or #quest.Objectives == 0 then
        _AddFinisherPlace(places, quest)
        isPlaced = #places > 0
    else
        local location = _AddUnfinishedObjectivePlaces(places, quest, placesWidespreadItems == true)
        if location == "anywhere" then
            return {}
        end
        isPlaced = location == "located" and #places > 0
    end

    -- Positive header IDs are zones, negative ones are categories like a class or a profession. With a part of the
    -- work unplaced and no header zone, the known zones alone would call the quest far while that part is nearby.
    if not isPlaced then
        local headerZone = {}
        if not _AddZone(headerZone, quest.zoneOrSort) then
            return {}
        end
        _AddPlace(places, headerZone)
    end
    return places
end

---The zones in which the quest's remaining work is.
---@param quest TrackerQuest
---@return AreaId[] zoneIds Lowest ID first. Empty when nothing says where the work is or it can be done almost anywhere.
function QuestRelevance.GetZoneIds(quest)
    local zoneIds = {}
    for _, place in ipairs(QuestRelevance.GetPlaces(quest)) do
        for _, zoneId in ipairs(place) do
            zoneIds[zoneId] = true
        end
    end

    local sortedZoneIds = {}
    for zoneId in pairs(zoneIds) do
        sortedZoneIds[#sortedZoneIds + 1] = zoneId
    end
    table.sort(sortedZoneIds)
    return sortedZoneIds
end

---How near a quest's work is, and how much it pulls its group up.
---The score is the quest's best place: how near it is, times how specific it is, so an item that drops in three zones
---pulls a third as much as a target in one.
---@param quest TrackerQuest
---@param playerZoneId AreaId? The zone or dungeon the player is in.
---@param recentZoneIds AreaId[]? The zones the player was in before, most recent first. Without them no quest is "recent".
---@param placesWidespreadItems boolean? See GetPlaces.
---@return QuestTier tier The best tier across the quest's places.
---@return number score 0 when no place is here, next door or recent.
---@return number hereScore Specific work in the player's zone: the best place that holds it and spans at most
---MAX_SPECIFIC_ZONES zones, divided by their number. 0 for work that can be done here and almost anywhere else.
---@return number justLeftScore The same for the zone the player stayed in last, the first of `recentZoneIds`.
---0 inside a dungeon.
function QuestRelevance.Rate(quest, playerZoneId, recentZoneIds, placesWidespreadItems)
    local places = QuestRelevance.GetPlaces(quest, placesWidespreadItems)
    -- Without the player's zone nothing can be called far either.
    if #places == 0 or (not playerZoneId) then
        return "noLocation", 0, 0, 0
    end
    playerZoneId = ZoneDB:GetParentZoneId(playerZoneId) or playerZoneId
    recentZoneIds = recentZoneIds or {}

    -- A dungeon borders nothing on the map, so only a link of ZoneBorderCorrections leads out of it, as the Deeprun
    -- Tram's to Stormwind City and Ironforge. Any other zone needs its borders built before a quest outside it can be
    -- called far.
    local inDungeon = ZoneDB.IsDungeonZone(playerZoneId)
    local knowsBorders = inDungeon or ZoneAdjacency.KnowsNeighboursOf(playerZoneId)

    local justLeftZoneId = (not inDungeon) and recentZoneIds[1] or nil

    local isCurrent, isNeighbour, isRecent = false, false, false
    local score, hereScore, justLeftScore = 0, 0, 0
    for _, place in ipairs(places) do
        local isSpecific = #place <= MAX_SPECIFIC_ZONES
        local nearness = 0
        for _, zoneId in ipairs(place) do
            -- The zone just left can also border the player's, so it is not one of the cases below.
            if isSpecific and zoneId == justLeftZoneId then
                justLeftScore = math.max(justLeftScore, 1 / #place)
            end

            if zoneId == playerZoneId then
                isCurrent = true
                nearness = math.max(nearness, SCORE_HERE)
                if isSpecific then
                    hereScore = math.max(hereScore, 1 / #place)
                end
            elseif ZoneAdjacency.AreNeighbours(playerZoneId, zoneId) then
                isNeighbour = true
                nearness = math.max(nearness, SCORE_NEIGHBOUR)
            elseif not inDungeon then
                for index, recentZoneId in ipairs(recentZoneIds) do
                    if recentZoneId == zoneId and SCORE_RECENT[index] then
                        isRecent = true
                        nearness = math.max(nearness, SCORE_RECENT[index])
                        break
                    end
                end
            end
        end
        score = math.max(score, nearness / #place)
    end

    if isCurrent then
        return "current", score, hereScore, justLeftScore
    elseif not knowsBorders then
        return "noLocation", score, hereScore, justLeftScore
    elseif isNeighbour then
        return "neighbour", score, hereScore, justLeftScore
    elseif isRecent then
        return "recent", score, hereScore, justLeftScore
    end
    return "far", score, hereScore, justLeftScore
end

---The best tier across the zones in which the quest's remaining work is.
---@param quest TrackerQuest
---@param playerZoneId AreaId? The zone or dungeon the player is in.
---@param recentZoneIds AreaId[]? The zones the player was in before, most recent first.
---@return QuestTier
function QuestRelevance.GetTier(quest, playerZoneId, recentZoneIds)
    return (QuestRelevance.Rate(quest, playerZoneId, recentZoneIds))
end
