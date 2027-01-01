---Who to go to for a quest of a chain, and where. Also what to call the versions of a quest, which all have the same name.
---Prototype, see docs/journey-chain-design.md.
---@class JourneyChainPlaces
local JourneyChainPlaces = QuestieLoader:CreateModule("JourneyChainPlaces")

---@type JourneyChainStatus
local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
---@type JourneyEntityDetails
local JourneyEntityDetails = QuestieLoader:ImportModule("JourneyEntityDetails")
---@type JourneyNameColors
local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")

---An NPC, object or item that starts or ends a quest.
---@class JourneyChainPlaces.Source
---@field kind "npc"|"object"|"item"
---@field id number
---@field name string
---@field entity NPC|Object? Nil for an item

---@param questId QuestId
---@param field "startedBy"|"finishedBy"
---@return JourneyChainPlaces.Source? source An NPC that is friendly to the player if there are several
local function _GetSource(questId, field)
    local npcIds, objectIds, itemIds = unpack(QuestieDB.QueryQuestSingle(questId, field) or {}, 1, 3)
    local hostile
    for _, id in ipairs(npcIds or {}) do
        local npc = QuestieDB:GetNPC(id)
        if npc then
            local source = {kind = "npc", id = id, name = npc.name, entity = npc}
            if QuestieDB.IsFriendlyToPlayer(npc.friendlyToFaction) then return source end
            hostile = hostile or source
        end
    end
    if hostile then return hostile end
    for _, id in ipairs(objectIds or {}) do
        local object = QuestieDB:GetObject(id)
        if object then return {kind = "object", id = id, name = object.name, entity = object} end
    end
    for _, id in ipairs(itemIds or {}) do
        local name = QuestieDB.QueryItemSingle(id, "name")
        if name then return {kind = "item", id = id, name = name} end
    end
end

---@class JourneyChainPlaces.Target
---@field name string In the color the Journey shows it in
---@field isEnd boolean Whether the quest is turned in there, instead of picked up
---@field place string? The zone, with the coordinates if it is only at one place
---@field showOnMap fun()? Opens the map there

---Who the player has to go to next: who ends a quest in the quest log, or else who starts it.
---@param questId QuestId
---@return JourneyChainPlaces.Target? target Nil for a completed quest, or if nobody is known
function JourneyChainPlaces.GetTarget(questId)
    local status = JourneyChainStatus.Get(questId)
    if status == "completed" then return end
    local isEnd = status == "active" or status == "ready"
    local source = _GetSource(questId, isEnd and "finishedBy" or "startedBy")
    if not source then return end
    if source.kind == "item" then return {name = JourneyNameColors.Item(source.id, source.name), isEnd = isEnd} end
    local place, showOnMap = JourneyEntityDetails.GetPlace(source.kind, source.entity)
    local name = source.kind == "npc" and JourneyNameColors.Npc(source.id, source.name) or JourneyNameColors.Object(source.name)
    return {name = name, isEnd = isEnd, place = place, showOnMap = showOnMap}
end

---What can tell versions of a quest apart, the most helpful one first.
---@type (fun(questId: QuestId): string?)[]
local DIFFERENCES = {
    function(questId)
        local source = _GetSource(questId, "startedBy")
        local zoneId = source and source.entity and JourneyEntityDetails.GetZoneId(source.entity.spawns)
        return zoneId and ZoneDB.GetZoneName(zoneId)
    end,
    function(questId)
        local source = _GetSource(questId, "startedBy")
        return source and source.name
    end,
    function(questId)
        local classes = QuestieDB.QueryQuestSingle(questId, "requiredClasses") or 0
        return classes > 0 and QuestieLib:GetClassString(classes) or nil
    end,
    function(questId)
        local races = QuestieDB.QueryQuestSingle(questId, "requiredRaces") or 0
        return races > 0 and QuestieLib:GetRaceString(races) or nil
    end,
}

---@param questIds QuestId[]
---@param GetText fun(questId: QuestId): string?
---@return table<QuestId, string>? texts Nil unless every quest has a different one
local function _GetDifferentTexts(questIds, GetText)
    local texts, seen = {}, {}
    for _, questId in ipairs(questIds) do
        local text = GetText(questId)
        if not text or seen[text] then return end
        texts[questId], seen[text] = text, true
    end
    return texts
end

---Names for versions of a quest that look the same otherwise: the zone they start in, or else who starts them, or for whom they are.
---@param questIds QuestId[]
---@return table<QuestId, string>? names Nil if the names of the quests differ already, by their level, or if nothing tells all of them apart
function JourneyChainPlaces.GetVersionNames(questIds)
    if _GetDifferentTexts(questIds, function(questId) return QuestieLib:GetColoredQuestName(questId, true, false, false) end) then return end
    for _, GetText in ipairs(DIFFERENCES) do
        local names = _GetDifferentTexts(questIds, GetText)
        if names then return names end
    end
end

return JourneyChainPlaces
