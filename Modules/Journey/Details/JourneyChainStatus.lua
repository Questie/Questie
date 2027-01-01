---What the player can do with a quest of a chain, in the words of the Journey. Prototype, see docs/journey-chain-design.md.
---@class JourneyChainStatus
local JourneyChainStatus = QuestieLoader:CreateModule("JourneyChainStatus")

---@type JourneyDetails
local JourneyDetails = QuestieLoader:ImportModule("JourneyDetails")
---@type JourneyFactions
local JourneyFactions = QuestieLoader:ImportModule("JourneyFactions")
---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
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
local FIXED_FIELDS = {requiredRaces = true, requiredClasses = true, requiredMaxLevel = true}
-- Quests the player can act on come first
local RANKS = {ready = 1, active = 2, completed = 3, available = 4, missing = 5, locked = 6, unobtainable = 7}

local statuses, turnedInQuestId = {}, nil

local function _GetProfessionText(professionId, detail)
    return l10n(QuestieProfessions:GetProfessionName(professionId)) .. " " .. l10n("(") .. detail .. l10n(")")
end

---@param requirement QuestieDB.Requirement
---@return string? text Like "Level: 40". Nil for the rare ones that the Journey only describes in its reason, like a known spell.
---@return string? value Without the label, for when the text doesn't fit. Nil if the value says too little without it.
local function _GetRequirementText(requirement)
    local field, value = requirement.field, requirement.value
    if field == "requiredSpecialization" then
        return l10n(QuestieProfessions:GetSpecializationName(value))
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
        local standing = JourneyFactions.GetStandingAt(value[2]).name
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

local function _FindStatus(questId)
    local category, reason, stateName = JourneyQuestCategories.Get(questId)
    if category == "completed" or questId == turnedInQuestId then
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
        if stateName == "EVENT_INACTIVE" then return "unobtainable", reason end
        if stateName == "EXCEED_REPUTATION" and other then return "unobtainable", _GetRequirementText(other) end
        return "unobtainable" -- The tooltip says why
    end
    if needsQuest then return "locked" end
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
        entry = {_FindStatus(questId)}
        statuses[questId] = entry
    end
    return entry[1], entry[2], entry[3]
end

---Has to be called when a quest changed, since Get remembers what it found.
---@param questId QuestId? A turn-in can arrive before the game removes the quest from the log.
function JourneyChainStatus.Reset(questId)
    turnedInQuestId = questId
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

---@param questId QuestId
---@return {text: string, isMet: boolean}[]
function JourneyChainStatus.GetRequirements(questId)
    local _, _, _, requirements = QuestieDB.IsDoableVerbose(questId, true, true, true)
    local list = {}
    for _, requirement in ipairs(requirements or {}) do
        local text
        if QUEST_FIELDS[requirement.field] then
            local missing = not requirement.isMet and JourneyQuestCategories.GetMissingQuest(questId)
            text = "Earlier quest"
            if requirement.field == "parentQuest" or requirement.field == "availableStartingWith" then
                text = requirement.field == "parentQuest" and "In quest log" or "Accepted"
                missing = math.abs(requirement.value)
            end
            if missing then text = JourneyDetails.GetFactText(text, QuestieDB.QueryQuestSingle(missing, "name") or missing) end
        else
            text = _GetRequirementText(requirement)
        end
        if text then list[#list + 1] = {text = text, isMet = requirement.isMet} end
    end
    return list
end

return JourneyChainStatus
