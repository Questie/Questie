---What the player can do with a quest of a chain, in the words of the Journey. Prototype, see docs/journey-chain-design.md.
---@class JourneyChainStatus
local JourneyChainStatus = QuestieLoader:CreateModule("JourneyChainStatus")

---@type JourneyDetails
local JourneyDetails = QuestieLoader:ImportModule("JourneyDetails")
---@type JourneyFactions
local JourneyFactions = QuestieLoader:ImportModule("JourneyFactions")
---@type JourneyPrerequisites
local JourneyPrerequisites = QuestieLoader:ImportModule("JourneyPrerequisites")
---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type QuestieReputation
local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---"locked" needs an earlier quest, "missing" something else, like a level. "unobtainable" can't be done, or not anymore.
---@alias JourneyChainStatus.Name "ready"|"active"|"completed"|"available"|"missing"|"locked"|"unobtainable"

-- The Journey lists these as unobtainable too, but the chain says which profession the player could learn
local PROFESSION_STATES = {PROFESSION_MISSING = true, PROFESSION_SPECIALIZATION = true}
local QUEST_FIELDS = {preQuestSingle = true, preQuestGroup = true, parentQuest = true, availableStartingWith = true}
-- These come back by themselves, so quests after such a quest are only locked
local TEMPORARY_STATES = {EVENT_INACTIVE = true, MISSING_DAILY = true, INACTIVE_DAILY = true}
local FIXED_FIELDS = {requiredRaces = true, requiredClasses = true, requiredMaxLevel = true}
-- Quests the player can act on come first
local RANKS = {ready = 1, active = 2, completed = 3, available = 4, missing = 5, locked = 6, unobtainable = 7}

local statuses, turnedInQuestId = {}, nil
---@type table<QuestId, boolean>? The quests the player turned in, as far as the Journey knows. Nil until they are needed.
local turnedInQuests

local function _GetProfessionText(professionId, detail)
    return l10n(QuestieProfessions:GetProfessionName(professionId)) .. " " .. l10n("(") .. detail .. l10n(")")
end

---@param requirement QuestieDB.Requirement
---@return string? text Like "Level: 40". Nil for the rare ones that the Journey only describes in its reason, like a known spell.
---@return string? value Without the label, for when the text doesn't fit. Nil if the value says too little without it.
local function _GetRequirementText(requirement)
    local field, value = requirement.field, requirement.value
    if field == "requiredSpecialization" then
        local name = QuestieProfessions:GetSpecializationName(value)
        -- A profession here means that the player must not have specialized in it yet
        return name and l10n(name) or "No " .. l10n(QuestieProfessions:GetProfessionName(value)) .. " specialization"
    elseif field == "requiredSkill" then
        return _GetProfessionText(value[1], value[2])
    elseif field == "requiredRanks" then
        -- Every quest with ranks has several of them: a choice of professions, or ranks the player must not have
        local texts = {}
        for index, rank in ipairs(value) do
            local text = _GetProfessionText(rank[1], l10n(QuestieProfessions:GetRankName(math.abs(rank[2]))))
            texts[index] = rank[2] < 0 and l10n("Not") .. " " .. text or text
        end
        return table.concat(texts, ", ")
    elseif field == "requiredMinRep" or field == "requiredMaxRep" then
        local standing = JourneyFactions.GetReputationText(value[1], value[2])
        if field == "requiredMaxRep" then standing = l10n("below %s", standing) end
        return JourneyDetails.GetFactText(QuestieReputation.GetFactionName(value[1]) or value[1], standing)
    end

    local label
    if field == "requiredLevel" then
        label = l10n("Level")
    elseif field == "requiredMaxLevel" then
        label = l10n("Maximum Level")
    elseif field == "requiredRaces" then
        local isFaction = value == QuestieDB.raceKeys.ALL_ALLIANCE or value == QuestieDB.raceKeys.ALL_HORDE
        label, value = isFaction and l10n("Faction") or l10n("Race"), QuestieLib:GetRaceString(value)
    elseif field == "requiredClasses" then
        label, value = l10n("Class"), QuestieLib:GetClassString(value)
    else
        return
    end
    return JourneyDetails.GetFactText(label, value), tostring(value)
end

---@param questIds QuestId[] Of which one is needed
---@return boolean
local function _AreAllOutOfReach(questIds)
    for _, id in ipairs(questIds) do
        if JourneyChainStatus.Get(id) ~= "unobtainable" or statuses[id].isTemporary then return false end
    end
    return #questIds > 0
end

---Whether a quest needs an earlier one that the player can't do anymore, like those after the choice the player didn't make. Checks the
---same fields as QuestieDB.IsDoable.
---@param questId QuestId
---@return boolean
local function _IsOutOfReach(questId)
    local Get = QuestieDB.QueryQuestSingle
    if Get(questId, "preQuestSingle") then
        if _AreAllOutOfReach(JourneyPrerequisites.GetOneOf(questId)) then return true end
    else
        for _, id in ipairs(Get(questId, "preQuestGroup") or {}) do
            local choices = {math.abs(id)}
            for _, exclusiveId in ipairs(id > 0 and Get(id, "exclusiveTo") or {}) do choices[#choices + 1] = exclusiveId end
            if _AreAllOutOfReach(choices) then return true end
        end
    end
    for _, field in ipairs({"parentQuest", "availableStartingWith"}) do
        local id = Get(questId, field)
        if id and id ~= 0 and _AreAllOutOfReach({id}) then return true end
    end
    return false
end

local function _WasTurnedIn(questId)
    if not turnedInQuests then
        turnedInQuests = {}
        for _, entry in ipairs(Questie.db.char.journey or {}) do
            if entry.Event == "Quest" and entry.SubType == "Complete" then turnedInQuests[entry.Quest] = true end
        end
    end
    return turnedInQuests[questId] == true
end

---The game completes all versions of a quest when one of them is turned in. Only the history of the Journey tells which one that was.
---@param questId QuestId A completed one
---@return boolean wasOther Whether the player did another version. False if that isn't known.
local function _WasOtherVersionDone(questId)
    if _WasTurnedIn(questId) then return false end
    local name = QuestieDB.QueryQuestSingle(questId, "name")
    for _, otherId in ipairs(QuestieDB.QueryQuestSingle(questId, "exclusiveTo") or {}) do
        if _WasTurnedIn(otherId) and QuestieDB.QueryQuestSingle(otherId, "name") == name then return true end
    end
    return false
end

---@return JourneyChainStatus.Name status
---@return string? reason
---@return string? shortReason
---@return boolean? isTemporary
local function _FindStatus(questId)
    local category, reason, stateName = JourneyQuestCategories.Get(questId)
    if questId ~= turnedInQuestId and category == "completed" and _WasOtherVersionDone(questId) then
        return "unobtainable", "Another version is completed"
    elseif category == "completed" or questId == turnedInQuestId then
        return "completed"
    elseif category == "log" then
        local logState = JourneyQuestCategories.GetLogState(questId)
        if logState == "failed" then return "active", l10n("Failed") end
        return logState == "ready" and "ready" or "active"
    elseif category == "available" or category == "repeatable" then
        return "available"
    end

    local _, _, _, requirements = QuestieDB.IsDoableVerbose(questId, true, true, true)
    local needsQuest, fixed, other
    for _, requirement in ipairs(requirements or {}) do
        if not requirement.isMet then
            if QUEST_FIELDS[requirement.field] then
                needsQuest = true
            elseif FIXED_FIELDS[requirement.field] then
                fixed = fixed or requirement
            else
                other = other or requirement
            end
        end
    end
    if fixed then return "unobtainable", _GetRequirementText(fixed) end
    if category == "unobtainable" and not PROFESSION_STATES[stateName] then
        if stateName == "EVENT_INACTIVE" then return "unobtainable", reason, nil, true end
        if stateName == "EXCEED_REPUTATION" and other then return "unobtainable", _GetRequirementText(other) end
        return "unobtainable", nil, nil, TEMPORARY_STATES[stateName] -- The tooltip says why
    end
    if stateName == "BLACKLISTED" then
        return "unobtainable", QuestieCorrections.phaseHiddenQuests[questId] and "Not available yet" or nil
    end
    if needsQuest then return _IsOutOfReach(questId) and "unobtainable" or "locked" end
    if other and _GetRequirementText(other) then return "missing", _GetRequirementText(other) end
    return "missing", reason
end

---@param questId QuestId
---@return JourneyChainStatus.Name status
---@return string? reason What is missing
---@return string? shortReason
function JourneyChainStatus.Get(questId)
    local entry = statuses[questId]
    if not entry then
        statuses[questId] = {"locked"} -- For a chain that goes in circles, since a quest can depend on those before it
        entry = {_FindStatus(questId)}
        entry.isTemporary = entry[4]
        statuses[questId] = entry
    end
    return entry[1], entry[2], entry[3]
end

---Has to be called when a quest changed, since Get remembers what it found.
---@param questId QuestId? A turn-in can arrive before the game removes the quest from the log.
function JourneyChainStatus.Reset(questId)
    turnedInQuestId, turnedInQuests = questId, nil
    wipe(statuses)
end

---@param questId QuestId
---@return boolean canDoNow Pick it up, work on it or turn it in
function JourneyChainStatus.CanDoNow(questId)
    local status = JourneyChainStatus.Get(questId)
    return status == "available" or status == "active" or status == "ready"
end

---@param status JourneyChainStatus.Name
---@return number
function JourneyChainStatus.GetRank(status)
    return RANKS[status]
end

---@param status JourneyChainStatus.Name
---@return string
function JourneyChainStatus.GetName(status)
    if status == "completed" then return l10n("Completed") end
    if status == "active" then return l10n("Active") end
    if status == "ready" then return QUEST_WATCH_QUEST_READY end
    if status == "available" then return l10n("Available") end
    if status == "missing" then return l10n("Missing Requirement") end
    return status == "unobtainable" and "Unobtainable" or "Locked"
end

---@param questId QuestId
---@return string[] texts What the player doesn't meet yet, without other quests
function JourneyChainStatus.GetMissing(questId)
    local _, _, _, requirements = QuestieDB.IsDoableVerbose(questId, true, true, true)
    local texts = {}
    for _, requirement in ipairs(requirements or {}) do
        local text = not requirement.isMet and not QUEST_FIELDS[requirement.field] and _GetRequirementText(requirement)
        if text then texts[#texts + 1] = text end
    end
    return texts
end

---@param questId QuestId
---@return string? reason Like that another quest was done instead. Nil if only an earlier quest can't be done.
function JourneyChainStatus.GetUnobtainableReason(questId)
    local category, reason = JourneyQuestCategories.Get(questId)
    return category == "unobtainable" and reason or nil
end

return JourneyChainStatus
