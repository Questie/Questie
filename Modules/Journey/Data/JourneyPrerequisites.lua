---@class JourneyPrerequisites
local JourneyPrerequisites = QuestieLoader:CreateModule("JourneyPrerequisites")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")

local OTHER_FACTION = {Alliance = "Horde", Horde = "Alliance"}

---@param requiredRaces number @Race mask
---@param factionRaces number @Race mask
---@return boolean
local function _HasAnyRaceOf(requiredRaces, factionRaces)
    for _, raceMask in pairs(LibQuestieDB.Enum.raceMaskById) do
        -- Arithmetic preserves Skyborne bits above the range of 32-bit bitwise operations.
        if (requiredRaces % (2 * raceMask)) >= raceMask and (factionRaces % (2 * raceMask)) >= raceMask then
            return true
        end
    end
    return false
end

---@param requiredRaces number? @Race mask, nil or 0 for all races
---@return string? faction @"Alliance" or "Horde", nil when both or neither of the factions' races are required
function JourneyPrerequisites.GetOnlyFaction(requiredRaces)
    if not requiredRaces then
        return nil
    end

    local isForAlliance = _HasAnyRaceOf(requiredRaces, QuestieDB.raceKeys.ALL_ALLIANCE)
    local isForHorde = _HasAnyRaceOf(requiredRaces, QuestieDB.raceKeys.ALL_HORDE)
    if isForAlliance == isForHorde then
        return nil
    end
    return isForAlliance and "Alliance" or "Horde"
end

---Leaves out the quests only the other faction has access to, of those related to a quest, like its breadcrumbs. A quest for
---both factions goes by the player's faction. Only meant for display.
---@param requiredRaces number? @Race mask of the quest they are related to, nil or 0 for all races
---@param questIds QuestId[]
---@return QuestId[]
function JourneyPrerequisites.GetForFaction(requiredRaces, questIds)
    local otherFaction = OTHER_FACTION[JourneyPrerequisites.GetOnlyFaction(requiredRaces) or QuestiePlayer.faction]
    if not otherFaction then
        -- Neutral Pandaren can still become either
        return questIds
    end

    local shown = {}
    for _, questId in ipairs(questIds) do
        if JourneyPrerequisites.GetOnlyFaction(QuestieDB.QueryQuestSingle(questId, "requiredRaces")) ~= otherFaction then
            shown[#shown + 1] = questId
        end
    end
    return shown
end

---Returns which of the quests to show, of which a quest requires only one. QuestieDB lists every version of a prerequisite,
---so this leaves out those only the other faction has access to, see GetForFaction.
---
---Race masks are wrong for some quests, and a quest needs one of them. So all are returned when the masks would hide every one.
---@param requiredRaces number? @Race mask of the quest that requires them, nil or 0 for all races
---@param preQuestSingle QuestId[]
---@return QuestId[]
function JourneyPrerequisites.GetShown(requiredRaces, preQuestSingle)
    local shown = JourneyPrerequisites.GetForFaction(requiredRaces, preQuestSingle)
    return next(shown) and shown or preQuestSingle
end

---The quests of which a quest requires one to be finished, without those only the other faction has access to, and without
---those that aren't in the database, which couldn't be shown or opened. Those are left out first, so that GetShown still
---shows the others when it would leave out every one of them.
---The diagram can request both faction routes for a shared quest, with faction labels for those inputs.
---@param questId QuestId
---@param showBothFactions boolean?
---@param resolveId (fun(id: QuestId): QuestId)?
---@return QuestId[]
---@return table<QuestId, string>? factions
---@return boolean hasRequirement Whether the provider declares an input before filtering.
function JourneyPrerequisites.GetOneOf(questId, showBothFactions, resolveId)
    local required = QuestieDB.QueryQuestSingle(questId, "preQuestSingle") or {}
    local inDatabase, seen = {}, {}
    for _, id in ipairs(required) do
        if resolveId then id = resolveId(id) end
        if QuestieDB.QuestPointers[id] and not seen[id] then
            table.insert(inDatabase, id)
            seen[id] = true
        end
    end
    local races = QuestieDB.QueryQuestSingle(questId, "requiredRaces")
    if showBothFactions and #inDatabase > 1 and not JourneyPrerequisites.GetOnlyFaction(races) then
        local factions = {}
        local hasAlliance, hasHorde = false, false
        for _, id in ipairs(inDatabase) do
            local faction = JourneyPrerequisites.GetOnlyFaction(QuestieDB.QueryQuestSingle(id, "requiredRaces"))
            factions[id] = faction
            hasAlliance = hasAlliance or faction == "Alliance"
            hasHorde = hasHorde or faction == "Horde"
        end
        if hasAlliance and hasHorde then return inDatabase, factions, true end
    end
    return JourneyPrerequisites.GetShown(races, inDatabase), nil, #required > 0
end

---The quests of which a quest requires all to be finished, without those that aren't in the database. QuestieDB accepts one
---of the exclusive quests of a quest instead (IsPreQuestGroupFulfilled), so the one the player finished takes its place. A
---negative ID requires exactly that quest.
---@param questId QuestId
---@return QuestId[]
function JourneyPrerequisites.GetAllOf(questId)
    local complete = Questie.db.char.complete
    local questIds = {}
    for _, id in ipairs(QuestieDB.QueryQuestSingle(questId, "preQuestGroup") or {}) do
        local requiredId = math.abs(id)
        if id > 0 and not complete[id] then
            for _, exclusiveId in ipairs(QuestieDB.QueryQuestSingle(id, "exclusiveTo") or {}) do
                if complete[exclusiveId] then
                    requiredId = exclusiveId
                    break
                end
            end
        end
        if QuestieDB.QuestPointers[requiredId] then
            table.insert(questIds, requiredId)
        end
    end
    return questIds
end

return JourneyPrerequisites
