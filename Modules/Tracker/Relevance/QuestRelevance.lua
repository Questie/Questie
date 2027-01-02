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
---"noLocation": the work cannot be placed or its distance cannot be judged yet.
---@alias QuestTier "current"|"neighbour"|"recent"|"far"|"noLocation"

---One part of a quest's work, such as one objective: it can be done in any of these zones.
---@alias QuestPlace AreaId[]

-- How much a quest pulls its group up, by where its work is: in the player's zone, next door, or in the zones the
-- player was in before (most recent first).
local SCORE_HERE = 1
local SCORE_NEIGHBOUR = 0.5
local SCORE_RECENT = {0.5, 0.25}

-- Widespread work still has a location and contributes to the total score. Only places with at most
-- three zones count towards the stronger priorities for work here and in the zone just left.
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
---One known source is enough to place the item. The number of distinct zones affects its score later.
---@param zoneIds table<AreaId, true>
---@param itemId ItemId?
local function _AddItemZones(zoneIds, itemId)
    local item = itemId and QuestieDB:GetItem(itemId)
    if not item then return end

    for _, source in pairs(item.Sources) do
        if source.Type == "object" then
            _AddObjectZone(zoneIds, source.Id)
        else
            _AddNpcZone(zoneIds, source.Id)
        end
    end
end

---Adds the zones of an objective's targets. Several targets are alternatives, so one known zone locates the objective.
---@param zoneIds table<AreaId, true>
---@param objective table Database data of an objective: its Type with an Id, IdList, Coordinates or ItemSourceId.
local function _AddObjectiveZones(zoneIds, objective)
    local objectiveType = objective.Type
    if objectiveType == "monster" then
        _AddNpcZone(zoneIds, objective.Id)
    elseif objectiveType == "object" then
        _AddObjectZone(zoneIds, objective.Id)
    elseif objectiveType == "item" then
        _AddItemZones(zoneIds, objective.Id)
    elseif objectiveType == "killcredit" then
        for _, npcId in pairs(objective.IdList or {}) do
            _AddNpcZone(zoneIds, npcId)
        end
    elseif objectiveType == "event" then
        for zoneId in pairs(objective.Coordinates or {}) do
            _AddZone(zoneIds, zoneId)
        end
    elseif objectiveType == "spell" then
        -- The spell is cast with an item, so the work starts where that item is.
        _AddItemZones(zoneIds, objective.ItemSourceId)
    end
    -- Reputation and other types have no target.
end

---Adds a place to the list when it holds a zone.
---@param places QuestPlace[]
---@param zoneIds table<AreaId, true>
local function _AddPlace(places, zoneIds)
    ---@type QuestPlace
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
---they can add a place, but an unknown one does not make the quest unknown.
---@param places QuestPlace[]
---@param quest TrackerQuest
local function _AddSpecialObjectivePlaces(places, quest)
    for _, specialObjective in pairs(quest.SpecialObjectives or {}) do
        if not specialObjective.Completed then
            ---@type table<AreaId, true>
            local zoneIds = {}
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
            _AddPlace(places, zoneIds)
        end
    end
end

---Adds one place per unfinished objective.
---@param places QuestPlace[]
---@param quest TrackerQuest
---@return boolean allLocated False if an unfinished objective needs a header fallback.
local function _AddUnfinishedObjectivePlaces(places, quest)
    local databaseObjectives = quest.enrichment and quest.enrichment.ObjectiveData or {}
    local allLocated = true
    for _, objective in ipairs(quest.Objectives) do
        if not objective.Completed then
            -- The database knows the real targets: a native "monster" objective can be a kill credit for several NPCs.
            -- An objective added by the tracker has no native index and carries its own type and ID.
            ---@type table<AreaId, true>
            local zoneIds = {}
            local databaseObjective = databaseObjectives[objective.NativeIndex] or objective
            _AddObjectiveZones(zoneIds, databaseObjective)
            if not next(zoneIds) then
                allLocated = false
            end
            _AddPlace(places, zoneIds)
        end
    end

    _AddSpecialObjectivePlaces(places, quest)
    return allLocated
end

---Adds the place of everyone the quest can be turned in to.
---@param places QuestPlace[]
---@param quest TrackerQuest
local function _AddFinisherPlace(places, quest)
    local finisher = quest.Finisher or {}
    ---@type table<AreaId, true>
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
---@return QuestPlace[] places Empty if the remaining work cannot be located reliably.
---@return "objectives"|"turnIn"|"fallback"|nil source For "fallback", only the final place comes from the quest log header.
function QuestRelevance.GetPlaces(quest)
    local complete = quest:IsComplete()
    -- While objectives load, the quest looks like one without objectives and would point at its finisher.
    -- A failed quest has to be abandoned, which is done from anywhere.
    if (not quest.objectivesLoaded) or complete == -1 then
        return {}
    end

    ---@type QuestPlace[]
    local places = {}
    if complete == 1 or quest.isComplete or #quest.Objectives == 0 then
        _AddFinisherPlace(places, quest)
        if #places > 0 then return places, "turnIn" end
    else
        local allLocated = _AddUnfinishedObjectivePlaces(places, quest)
        if allLocated and #places > 0 then return places, "objectives" end
    end

    -- Positive header IDs are zones, negative ones are categories like a class or a profession. With a part of the
    -- work unplaced and no header zone, the known zones alone would call the quest far while that part is nearby.
    ---@type table<AreaId, true>
    local headerZone = {}
    if not _AddZone(headerZone, quest.zoneOrSort) then
        return {}
    end
    _AddPlace(places, headerZone)
    return places, "fallback"
end

---How near a quest's work is, and how much it pulls its group up.
---The score is the quest's best place: how near it is, times how specific it is, so an item that drops in three zones
---pulls a third as much as a target in one.
---@param quest TrackerQuest
---@param playerZoneId AreaId? The zone or dungeon the player is in.
---@param recentZoneIds? AreaId[] The zones the player was in before, most recent first. Without them no quest is "recent".
---@return QuestTier tier The best tier across the quest's places.
---@return number score 0 when no place is here, next door or recent.
---@return number hereScore Specific work in the player's zone: the best place that holds it and spans at most
---MAX_SPECIFIC_ZONES zones, divided by their number. 0 for work that can be done here and almost anywhere else.
---@return number justLeftScore The same for the zone the player stayed in last, the first of `recentZoneIds`.
---0 inside a dungeon.
function QuestRelevance.Rate(quest, playerZoneId, recentZoneIds)
    local places = QuestRelevance.GetPlaces(quest)
    -- Without the player's zone nothing can be called far either.
    if #places == 0 or (not playerZoneId) then
        return "noLocation", 0, 0, 0
    end
    playerZoneId = ZoneDB:GetParentZoneId(playerZoneId) or playerZoneId
    recentZoneIds = recentZoneIds or {}

    -- A dungeon borders nothing on the map: only the zones of its entrances are next door (ZoneAdjacency). Any other
    -- zone needs its borders built before a quest outside it can be called far.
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
