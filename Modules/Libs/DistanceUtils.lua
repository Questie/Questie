---@class DistanceUtils
local DistanceUtils = QuestieLoader:CreateModule("DistanceUtils")

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")

---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")

local _GetDistance
local alreadyErroredZoneIds = {}

---A point in world coordinates, as HBD:GetPlayerWorldPosition returns it.
---@class WorldPosition
---@field x number
---@field y number
---@field instance number The continent.

---@param spawns table<AreaId, CoordPair[]>>
---@param from WorldPosition? Where to measure from; where the player stands when nil.
---@return CoordPair, AreaId, number
function DistanceUtils.GetNearestSpawn(spawns, from)
    local bestDistance = 999999999
    local bestSpawn, bestSpawnZone

    local playerX, playerY, playerI
    if from then
        playerX, playerY, playerI = from.x, from.y, from.instance
    else
        playerX, playerY, playerI = HBD:GetPlayerWorldPosition()
    end
    if (not playerX) or (not playerY) then
        playerX, playerY = 0, 0
    end

    for zoneId, spawnEntries in pairs(spawns) do
        for _, spawn in pairs(spawnEntries) do
            if spawn[1] == -1 or spawn[2] == -1 then
                local dungeonLocation = ZoneDB:GetDungeonLocation(zoneId)
                if (not dungeonLocation) and (not alreadyErroredZoneIds[zoneId]) then
                    alreadyErroredZoneIds[zoneId] = true
                    Questie.Error("No dungeon location found for zoneId:", zoneId, "Please report this on Github or Discord!")
                end
                for _, location in pairs(dungeonLocation or {}) do
                    local dist = _GetDistance(location[1], location[2], location[3], playerX, playerY, playerI)
                    if dist < bestDistance then
                        bestDistance = dist
                        bestSpawn = {location[2], location[3]}
                        bestSpawnZone = location[1]
                    end
                end
            else
                local dist = _GetDistance(zoneId, spawn[1], spawn[2], playerX, playerY, playerI)
                if dist < bestDistance then
                    bestDistance = dist
                    bestSpawn = spawn
                    bestSpawnZone = zoneId
                end
            end
        end
    end

    return bestSpawn, bestSpawnZone, bestDistance
end

---@param objectiveSpawnList SpawnListBase[]
---@param from WorldPosition? Where to measure from; where the player stands when nil.
---@return CoordPair, AreaId, string, number
function DistanceUtils.GetNearestObjective(objectiveSpawnList, from)
    local bestDistance = 999999999
    local bestSpawn, bestSpawnZone, bestSpawnName

    for _, spawnData in pairs(objectiveSpawnList or {}) do
        local spawn, zone, distance = DistanceUtils.GetNearestSpawn(spawnData.Spawns, from)
        if distance < bestDistance then
            bestDistance = distance
            bestSpawn = spawn
            bestSpawnZone = zone
            bestSpawnName = spawnData.Name
        end
    end

    return bestSpawn, bestSpawnZone, bestSpawnName, bestDistance
end

---@param finisherOrStarter Finisher|Starters
---@param from WorldPosition? Where to measure from; where the player stands when nil.
---@return CoordPair, AreaId, string, number
function DistanceUtils.GetNearestFinisherOrStarter(finisherOrStarter, from)
    local bestDistance = 999999999
    local bestSpawn, bestSpawnZone, bestSpawnName

    for _, npcId in pairs(finisherOrStarter.NPC or {}) do
        local npc = QuestieDB:GetNPC(npcId)
        if npc and npc.spawns and npc.friendly then
            local spawn, zone, distance = DistanceUtils.GetNearestSpawn(npc.spawns, from)
            if distance < bestDistance then
                bestDistance = distance
                bestSpawn = spawn
                bestSpawnZone = zone
                bestSpawnName = npc.name
            end
        end
    end

    for _, objectId in pairs(finisherOrStarter.GameObject or {}) do
        local object = QuestieDB:GetObject(objectId)
        if object and object.spawns then
            local spawn, zone, distance = DistanceUtils.GetNearestSpawn(object.spawns, from)
            if distance < bestDistance then
                bestDistance = distance
                bestSpawn = spawn
                bestSpawnZone = zone
                bestSpawnName = object.name
            end
        end
    end

    return bestSpawn, bestSpawnZone, bestSpawnName, bestDistance
end

---@param quest Quest
---@param from WorldPosition? Where to measure from; where the player stands when nil.
---@return CoordPair, AreaId, string, number
function DistanceUtils.GetNearestSpawnForQuest(quest, from)
    local complete = quest:IsComplete()
    if complete == 1 or (complete ~= -1 and quest.isComplete) then
        return DistanceUtils.GetNearestFinisherOrStarter(quest.Finisher, from)
    end

    local bestDistance = 999999999
    local bestSpawn, bestSpawnZone, bestSpawnName

    for _, objective in pairs(quest.Objectives) do
        if  ((not objective.Needed) or objective.Needed ~= objective.Collected) then
            local spawn, zone, Name, dist = DistanceUtils.GetNearestObjective(objective.spawnList, from)
            if spawn and dist < bestDistance then
                bestDistance = dist
                bestSpawn = spawn
                bestSpawnZone = zone
                bestSpawnName = Name
            end
        end
    end

    for _, objective in pairs(quest.SpecialObjectives) do
        if objective.spawnList and ((not objective.Needed) or objective.Needed ~= objective.Collected) then
            local spawn, zone, Name, dist = DistanceUtils.GetNearestObjective(objective.spawnList, from)
            if spawn and dist < bestDistance then
                bestDistance = dist
                bestSpawn = spawn
                bestSpawnZone = zone
                bestSpawnName = Name
            end
        end
    end

    return bestSpawn, bestSpawnZone, bestSpawnName, bestDistance
end

---@param zoneId AreaId
---@param spawnX X
---@param spawnY Y
---@param playerX X
---@param playerY Y
---@param playerZone AreaId
---@return number
_GetDistance = function(zoneId, spawnX, spawnY, playerX, playerY, playerZone)
    local uiMapId = ZoneDB:GetUiMapIdByAreaId(zoneId)
    local dX, dY, dInstance = HBD:GetWorldCoordinatesFromZone(spawnX / 100.0, spawnY / 100.0, uiMapId)
    if (not dX) or (not dY) then
        dX, dY = 0, 0 -- Fallback to 0,0 if no coordinates are found
    end

    local dist = QuestieLib.Euclid(playerX, playerY, dX, dY)
    if dInstance ~= playerZone then
        dist = 500000 + dist * 100 -- hack
    end
    return dist
end