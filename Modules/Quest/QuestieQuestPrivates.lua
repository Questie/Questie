---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type QuestieQuestPrivate
QuestieQuest.private = QuestieQuest.private or {}
---@class QuestieQuestPrivate
local _QuestieQuest = QuestieQuest.private

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieReputation
local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
---@type NpcReputationFactions
local NpcReputationFactions = QuestieLoader:ImportModule("NpcReputationFactions")

local function _GetIconScaleForMonster()
    return Questie.db.profile.monsterScale or 1
end

local function _GetIconScaleForObject()
    return Questie.db.profile.objectScale or 1
end

local function _GetIconScaleForEvent()
    return Questie.db.profile.eventScale or 1.35
end

local function _GetIconScaleForLoot()
    return Questie.db.profile.lootScale or 1
end


---@class SpawnListBase
---@field Name string
---@field Spawns table<AreaId, CoordPair[]>>
---@field Icon string @Icon path
---@field GetIconScale function Function to get the iconScale
---@field IconScale number Initial value returned by the GetIconScale function


---@class SpawnListTooltip
---@field TooltipKey string

---@class SpawnListObject : SpawnListBase, SpawnListTooltip
---@field Id ObjectId The ID of the Object

---@class SpawnListNPC : SpawnListBase, SpawnListTooltip
---@field Id NpcId The ID of the NPC
---@field Waypoints table<AreaId, CoordPair[]>
---@field Hostile true|boolean
---@field IsRare true? A rare or rare elite, which might not be there: map drawing shows its patrol only when no other target marks where to go.

---@class SpawnListItem : SpawnListBase, SpawnListTooltip, SpawnListNPC, SpawnListObject
---@field Id ObjectId|NpcId The ID of the Object or Npc
---@field ItemId ItemId The ID of the item that the spawn drops

---@class SpawnListEvent : SpawnListBase
---@field Id number The ID of the Event (Is this even used?)

local killcredit, monster, object, event, item, spell

---@type table<"killcredit"|"monster"|"object"|"event"|"item", function>
_QuestieQuest.objectiveSpawnListCallTable = {}
---comment
---@param npcId NpcId
---@param objective any
---@param objectiveData KillObjective
---@return table<NpcId, SpawnListNPC>[]
killcredit = function(npcId, objective, objectiveData)
    ---@type SpawnListNPC[]
    local ret = {}
    for npcIdIndex = 1, #objectiveData.IdList do
        local killCreditNpcId = objectiveData.IdList[npcIdIndex]
        local npc = monster(killCreditNpcId, objective)
        if npc then
            ret[killCreditNpcId] = npc[killCreditNpcId]
        end
    end
    return ret
end

---@param npcId any
---@param objective any
---@return table<NpcId, SpawnListNPC>?
monster = function(npcId, objective)
    if (not npcId) then
        Questie.Error(
            "Corrupted objective data handed to objectiveSpawnListCallTable['monster']:",
            "'" .. objective.Description .. "' -",
            "Please report this error on Discord or GitHub."
        )
        return nil
    end

    local name = QuestieDB.QueryNPCSingle(npcId, "name")
    if (not name) then
        Questie.Warning("Name missing for NPC:", npcId, "- Please report this error on Discord or GitHub.")
        return nil
    end

    local spawns = QuestieDB.QueryNPCSingle(npcId, "spawns")
    if (not spawns) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "Spawn data missing for NPC:", npcId)
        spawns = {}
    end

    local rank = QuestieDB.QueryNPCSingle(npcId, "rank")

    local enableSpawns = not QuestieCorrections.questNPCBlacklist[npcId]

    ---@type SpawnListNPC
    local monster = {
        Id = npcId,
        Name = name,
        Spawns = enableSpawns and spawns or {},
        Waypoints = enableSpawns and QuestieDB.QueryNPCSingle(npcId, "waypoints") or {},
        Hostile = true,
        IsRare = (rank == 2 or rank == 4) or nil, -- cmangos ranks: 2 rare elite, 4 rare

        Icon = objective.Icon or Questie.ICON_TYPE_SLAY,
        GetIconScale = _GetIconScaleForMonster,
        IconScale = _GetIconScaleForMonster(),
        TooltipKey = "m_" .. npcId, -- todo: use ID based keys
    }

    return {
        [npcId] = monster
    }
end

---comment
---@param objectId any
---@param objective any
---@return table<ObjectId, SpawnListObject>?
object = function(objectId, objective)
    if (not objectId) then
        Questie.Error(
            "Corrupted objective data handed to objectiveSpawnListCallTable['object']:",
            "'" .. objective.Description .. "' -",
            "Please report this error on Discord or GitHub."
        )
        return nil
    end

    local name = QuestieDB.QueryObjectSingle(objectId, "name")
    if (not name) then
        Questie.Warning("Name missing for object:", objectId, "- Please report this error on Discord or GitHub.")
        return nil
    end

    local spawns = QuestieDB.QueryObjectSingle(objectId, "spawns")
    if (not spawns) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "Spawn data missing for object:", objectId)
        spawns = {}
    end


    ---@type SpawnListObject
    local retObject = {
        Id = objectId,
        Name = name,
        Spawns = spawns,
        Waypoints = QuestieDB.QueryObjectSingle(objectId, "waypoints") or {},
        Icon = objective.Icon or Questie.ICON_TYPE_OBJECT,
        GetIconScale = _GetIconScaleForObject,
        IconScale = _GetIconScaleForObject(),
        TooltipKey = "o_" .. objectId,
    }

    return {
        [objectId] = retObject
    }
end

---comment
---@param eventId any
---@param objective any
---@return { [1]: SpawnListEvent }?
event = function(eventId, objective)
    local spawns = objective.Coordinates
    if (not spawns) then
        Questie.Warning("Missing event data for Objective:", objective.Description, "id:", eventId)
        spawns = {}
    end

    ---@type SpawnListEvent
    local retEvent = {
        Id = eventId or 0,
        Name = objective.Description or "Event Trigger",
        Spawns = spawns,
        Icon = Questie.ICON_TYPE_EVENT,
        GetIconScale = _GetIconScaleForEvent,
        IconScale = _GetIconScaleForEvent(),
    }

    return {
        [1] = retEvent
    }
end

---@param source table @An entry of Item.Sources
---@return FactionId? @The reputation faction of an NPC dropping the item; nil for a vendor, an object and any other NPC
local function _GetDropperFactionId(source)
    if source.Type == "monster" and (not source.Vendor) then
        return NpcReputationFactions.GetFactionId(source.Id)
    end
    return nil
end

---@param source table @An entry of Item.Sources
---@return boolean @Whether the source is an NPC dropping the item which the player cannot attack
local function _IsUnattackableDropper(source)
    local factionId = _GetDropperFactionId(source)
    return factionId ~= nil and (not QuestieReputation.CanAttackFaction(factionId))
end

---Leaves out the NPCs dropping an item which the player cannot attack, because of the reputation with their faction.
---Item.Sources itself stays complete: the item is cached, the reputation changes.
---@param sources table[] @Item.Sources
---@return table[]
local function _GetLootableSources(sources)
    local hasUnattackableDropper = false
    for _, source in pairs(sources) do
        if _IsUnattackableDropper(source) then
            hasUnattackableDropper = true
            break
        end
    end
    -- Nearly every item: no copy of its sources is needed
    if (not hasUnattackableDropper) then
        return sources
    end

    local lootableSources = {}
    for _, source in pairs(sources) do
        if (not _IsUnattackableDropper(source)) then
            lootableSources[#lootableSources + 1] = source
        end
    end

    -- An item only those NPCs drop keeps them: better than showing no source at all
    if (not next(lootableSources)) then
        return sources
    end
    return lootableSources
end

---Whether NPCs of one of the reputation factions drop the item the objective asks for: then its spawn list depends on
---QuestieReputation.CanAttackFaction and has to be built again when that changes.
---@param objective QuestObjective
---@param objectiveData table @The quest's ObjectiveData entry, or the objective itself when it has none
---@param factionIds table<FactionId, true>
---@return boolean
function _QuestieQuest.IsLootedFromFactions(objective, objectiveData, factionIds)
    local itemId
    if objectiveData.Type == "item" then
        itemId = objective.Id
    elseif objectiveData.Type == "spell" then
        itemId = objectiveData.ItemSourceId
    end

    local item = itemId and QuestieDB:GetItem(itemId)
    if item and item.Sources then
        for _, source in pairs(item.Sources) do
            local factionId = _GetDropperFactionId(source)
            if factionId and factionIds[factionId] then
                return true
            end
        end
    end
    return false
end

---Empties the spawn list of each objective of the quest IsLootedFromFactions holds for, so that it is built again.
---An icon the objective took over from its first spawn goes as well: item() would give it to every source otherwise.
---The special objectives are left alone: item() keeps all sources for them, so their spawn lists do not depend on the reputation.
---@param quest Quest
---@param factionIds table<FactionId, true>
---@return boolean @Whether a spawn list was emptied
function _QuestieQuest.ResetSpawnListsLootedFromFactions(quest, factionIds)
    local hasReset = false
    for _, objective in pairs(quest.Objectives) do
        -- As in QuestieQuest:PopulateObjective: an objective without objective data is its own
        local objectiveData = quest.ObjectiveData[objective.Index] or objective
        if _QuestieQuest.IsLootedFromFactions(objective, objectiveData, factionIds) then
            objective.spawnList = {}
            -- Not objectiveData.Icon: an objective without objective data is its own, so that is the icon taken over
            if objective.hasIconOfSpawn then
                objective.Icon = nil
                objective.hasIconOfSpawn = nil
            end
            hasReset = true
        end
    end
    return hasReset
end

---comment
---@param itemId any
---@param objective any
---@return table<ItemId, SpawnListItem>?
item = function(itemId, objective)
    if (not itemId) then
        Questie.Error(
            "Corrupted objective data handed to objectiveSpawnListCallTable['item']:",
            "'" .. objective.Description .. "' -",
            "Please report this error on Discord or GitHub."
        )
        return nil
    end

    local ret = {}
    local item = QuestieDB:GetItem(itemId)
    if item and item.Sources and (not item.Hidden) then
        local sources = item.Sources
        -- A party member's objective keeps all sources: their reputation is unknown, and QuestiePartyObjectives caches its spawn list.
        -- So does a special objective: its spawn list stays on the cached quest, and QuestiePartyObjectives draws it for party members.
        if (not objective.IsPartyObjective) and (not objective.isSpecial) then
            sources = _GetLootableSources(sources)
        end
        for _, source in pairs(sources) do
            if _QuestieQuest.objectiveSpawnListCallTable[source.Type] and source.Type ~= "item" then -- anti-recursive-loop check, should never be possible but would be bad if it was
                local sourceList = _QuestieQuest.objectiveSpawnListCallTable[source.Type](source.Id, objective)
                if not sourceList then
                    -- Log objectives are just empty.
                    if source.Type ~= "log" then
                        Questie.Warning("Missing objective data for", source.Type, "'", objective, "'", source.Id)
                    end
                else
                    for id, sourceData in pairs(sourceList) do
                        -- Creature and object IDs are separate ID spaces; a clashing source gets its TooltipKey as key
                        local key = id
                        if ret[key] and ret[key].TooltipKey ~= sourceData.TooltipKey then
                            key = sourceData.TooltipKey
                        end
                        if (not ret[key]) then
                            local icon, GetIconScale
                            if source.Type == "object" then
                                icon = objective.Icon or Questie.ICON_TYPE_OBJECT
                                GetIconScale = _GetIconScaleForObject
                            else
                                icon = objective.Icon or Questie.ICON_TYPE_LOOT
                                GetIconScale = _GetIconScaleForLoot
                            end

                            ret[key] = {
                                Id = id,
                                Name = sourceData.Name,
                                -- Monsters dropping the item are fought; objects holding it are not.
                                Hostile = sourceData.Hostile,
                                IsRare = sourceData.IsRare,
                                ItemId = item.Id,
                                TooltipKey = sourceData.TooltipKey,
                                Spawns = {},
                                Waypoints = {},
                                Icon = icon,
                                GetIconScale = GetIconScale,
                                IconScale = GetIconScale(),
                            }
                        end
                        -- Vendors selling the item aren't fought, also when corrections list them as dropping it.
                        if source.Vendor then
                            ret[key].Hostile = nil
                        end
                        if sourceData.Spawns then
                            local itemSpawns = ret[key].Spawns
                            for zone, spawns in pairs(sourceData.Spawns) do
                                if (not itemSpawns[zone]) then
                                    itemSpawns[zone] = {}
                                end

                                local itemSpawnsInZone = itemSpawns[zone]
                                for _, spawn in pairs(spawns) do
                                    itemSpawnsInZone[#itemSpawnsInZone+1] = spawn
                                end
                            end
                        end
                        if sourceData.Waypoints then
                            local itemWaypoints = ret[key].Waypoints
                            for zone, spawns in pairs(sourceData.Waypoints) do
                                if (not itemWaypoints[zone]) then
                                    itemWaypoints[zone] = {}
                                end

                                local itemWaypointsInZone = itemWaypoints[zone]
                                for _, spawn in pairs(spawns) do
                                    itemWaypointsInZone[#itemWaypointsInZone+1] = spawn
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return ret
end

---comment
---@param spellId number
---@param objective any
---@return table<ItemId, SpawnListItem>?
spell = function(spellId, objective, objectiveData)
    if (not spellId) then
        Questie.Error(
            "Corrupted objective data handed to objectiveSpawnListCallTable['spell']:",
            "'" .. objective.Description .. "' -",
            "Please report this error on Discord or GitHub."
        )
        return nil
    end

    local itemSource = objectiveData.ItemSourceId

    return item(itemSource, objective)
end

_QuestieQuest.objectiveSpawnListCallTable["killcredit"] = killcredit
_QuestieQuest.objectiveSpawnListCallTable["monster"] = monster
_QuestieQuest.objectiveSpawnListCallTable["object"] = object
_QuestieQuest.objectiveSpawnListCallTable["event"] = event
_QuestieQuest.objectiveSpawnListCallTable["item"] = item
_QuestieQuest.objectiveSpawnListCallTable["spell"] = spell
