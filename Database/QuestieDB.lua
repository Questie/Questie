---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class QuestieDB : QuestieModule
---@field questKeys QuestieDBQuestKeys
---@field npcKeys QuestieDBNpcKeys
---@field itemKeys QuestieDBItemKeys
---@field objectKeys QuestieDBObjectKeys
local QuestieDB = QuestieLoader:CreateModule("QuestieDB")

---@type SupportValidation
local SupportValidation = QuestieLoader:ImportModule("SupportValidation")
---@class QuestieDBPrivate
local _QuestieDB = QuestieDB.private

-------------------------
--Import modules.
-------------------------
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type DailyQuests
local DailyQuests = QuestieLoader:ImportModule("DailyQuests")
---@type QuestieReputation
local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type DropDB
local DropDB = QuestieLoader:ImportModule("DropDB")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type ContentPhases
local ContentPhases = QuestieLoader:ImportModule("ContentPhases")

---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")
---@type QuestieQuestPrivate
local _QuestieQuest = QuestieQuest.private

--- A list of quests that will never be available, used to quickly skip quests.
---@alias AutoBlacklistString "rep"|"skill"|"race"|"class"|"rank"
---@type table<number, AutoBlacklistString>
QuestieDB.autoBlacklist = {}

local tinsert, tremove, next = table.insert, table.remove, next
local bitband = bit.band

-- questFlags https://github.com/cmangos/issues/wiki/Quest_template#questflags
local QUEST_FLAGS_DAILY = 4096
local QUEST_FLAGS_WEEKLY = 32768
local QUEST_FLAGS_MONTHLY = 65536
-- Pre calculated 2 * QUEST_FLAGS, for testing a bit flag
local QUEST_FLAGS_DAILY_X2 = 2 * QUEST_FLAGS_DAILY
local QUEST_FLAGS_WEEKLY_X2 = 2 * QUEST_FLAGS_WEEKLY
local QUEST_FLAGS_MONTHLY_X2 = 2 * QUEST_FLAGS_MONTHLY
local playerFaction = UnitFactionGroup("Player")
local serverName = GetRealmName()

---@enum QuestTagIds
QuestieDB.questTagIds = {
    ELITE = 1,
    CLASS = 21,
    PVP = 41,
    RAID = 62,
    DUNGEON = 81,
    WORLD_EVENT = 82,
    LEGENDARY = 83,
    ESCORT = 84,
    HEROIC = 85,
    RAID_10 = 88,
    RAID_25 = 89,
    SCENARIO = 98,
    ACCOUNT = 102,
    CELESTIAL = 294,
}
---@enum DoableStates
QuestieDB.DoableStates = {
    AVAILABLE = 0,
    COMPLETED = 1,
    QUEST_LOG = 2,
    BLACKLISTED = 3,
    EXCEED_REPUTATION = 4,
    PARENT_ACTIVE = 5,
    WRONG_RACE = 6,
    NO_PREQUESTSINGLE = 7,
    WRONG_CLASS = 8,
    MISSING_REPUTATION = 9,
    PROFESSION_SKILL = 10,
    NO_PREQUESTGROUP = 11,
    PARENT_INACTIVE = 12,
    NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED = 13,
    EXCLUSIVE_COMPLETED = 14,
    EXCLUSIVE_IN_QUEST_LOG = 15,
    MISSING_DAILY = 16,
    PROFESSION_SPECIALIZATION = 17,
    SPELL_MISSING = 18,
    SPELL_KNOWN = 19,
    MISSING_ACHIEVEMENT = 20,
    BREADCRUMB_FOLLOWUP = 21,
    EVENT_INACTIVE = 22,
    BREADCRUMB_ACTIVE = 23,
    INACTIVE_DAILY = 24,
    LEVEL_TOO_HIGH = 25,
    LEVEL_TOO_LOW = 26,
    DISABLING_QUEST_COMPLETED = 27,
    ENABLING_QUEST_MISSING = 28,
    PROFESSION_MISSING = 29,
    PROFESSION_RANK = 30,
    DISABLED_BY = 31,
    ARENA_RATING = 32,
}

-- Individual race masks use 2^PlayableRaceBit from ChrRaces, not 2^(raceID-1).
-- https://wago.tools/db2/ChrRaces?build=5.5.0.60802&filter[PlayableRaceBit]=>-1
-- The provider selects faction membership for its active content flavor. Missing capability
-- stays unset here so VersionCheckDB can report it during startup, rather than guessing Classic masks.
local factionRaceMasks = LibQuestieDB.Enum.factionRaceMasks
if type(factionRaceMasks) ~= "table" then
    factionRaceMasks = nil
end

---@class RaceKeys
QuestieDB.raceKeys = {
    ALL_ALLIANCE = factionRaceMasks and factionRaceMasks.Alliance,
    ALL_HORDE = factionRaceMasks and factionRaceMasks.Horde,
    -- Allow all races (No limit on allowed races)
    NONE = 0,

    --[[PlayableRaceBit]]
    --[[ 0]] HUMAN = 1,
    --[[ 1]] ORC  = 2,
    --[[ 2]] DWARF = 4,
    --[[ 3]] NIGHT_ELF = 8,
    --[[ 4]] UNDEAD = 16,
    --[[ 5]] TAUREN = 32,
    --[[ 6]] GNOME = 64,
    --[[ 7]] TROLL = 128,
    --[[ 8]] GOBLIN = 256,                   -- Cata
    --[[ 9]] BLOOD_ELF = 512,                -- TBC
    --[[10]] DRAENEI = 1024,                 -- TBC
    --[[21]] WORGEN = 2097152,               -- Cata
    --[[23]] PANDAREN = 8388608,             -- MoP
    --[[24]] PANDAREN_ALLIANCE = 16777216,   -- MoP
    --[[25]] PANDAREN_HORDE = 33554432,      -- MoP
    --[[32]] SKYBORNE_ALLIANCE = 4294967296, -- Forever -- High Order Skyborne
    --[[33]] SKYBORNE_HORDE = 8589934592,    -- Forever -- Windshaper Skyborne
}

QuestieDB.classKeys = LibQuestieDB.Enum.classKeys
QuestieDB.factionIDs = LibQuestieDB.Enum.factionIDs

---@alias NpcFlags integer
QuestieDB.npcFlags = LibQuestieDB.Enum.npcFlags

QuestieDB.itemClasses = {
    QUEST = 12,
}


_QuestieDB.questCache = {}; -- stores quest objects so they dont need to be regenerated
_QuestieDB.itemCache = {};
_QuestieDB.npcCache = {};
_QuestieDB.zoneCache = {};

---A Memoized table for function Quest:CheckRace
---
---Usage: checkRace[requiredRaces]
---@type table<number, boolean>
local checkRace
---A Memoized table for function Quest:CheckClass
---
---Usage: checkRace[requiredClasses]
---@type table<number, boolean>
local checkClass

---QuestieCorrections.hiddenQuests
local QuestieCorrectionshiddenQuests
---Questie.db.char.hidden
local Questiedbcharhidden
local onQuestPointersChanged

QuestieDB.activeChildQuests = {}

---@type table<QuestId, table<string, table>> Creature levels per Quest, rebuilt from composed NPC reads.
QuestieDB._CreatureLevelCache = {}

-------------------------------------------------------------------------------------------------
-- Provider binding, at file load. QuestieDB is a required dependency, so `LibQuestieDB` exists
-- before this file runs; only the ID maps and caches wait for `Initialize`, because they follow
-- the composed view Questie's own Policy Corrections change during Login Initialization.
-------------------------------------------------------------------------------------------------

-- Database Key Enums per datatype (declared in `.types/QuestieDB/Meta.t.lua`, a copy of the
-- provider's declarations), and the field names in enum order. Rich projections request every
-- field through `QueryNPC(id, QuestieDB._npcAdapterQueryOrder)` and friends, so the packed result
-- lines up with the matching key enum.
for datatype, prefix in pairs({Quest = "quest", Npc = "npc", Item = "item", Object = "object"}) do
    local keys = LibQuestieDB.Meta[datatype .. "Meta"][prefix .. "Keys"]
    local queryOrder = {}
    for key, index in pairs(keys) do
        queryOrder[index] = key
    end
    QuestieDB[prefix .. "Keys"] = keys
    QuestieDB["_" .. prefix .. "AdapterQueryOrder"] = queryOrder
end

-- Query bindings keep the provider's plain-function (dot-call) shape.
QuestieDB.QueryQuestSingle = LibQuestieDB.Quest.Get
QuestieDB.QueryNPCSingle = LibQuestieDB.Npc.Get
QuestieDB.QueryItemSingle = LibQuestieDB.Item.Get
QuestieDB.QueryObjectSingle = LibQuestieDB.Object.Get
QuestieDB.QueryQuest = LibQuestieDB.Quest.GetAll
QuestieDB.QueryNPC = LibQuestieDB.Npc.GetAll
QuestieDB.QueryItem = LibQuestieDB.Item.GetAll
QuestieDB.QueryObject = LibQuestieDB.Object.GetAll

-- Shared support data is read-only; faction filtering remains in Questie.
QuestieDB.factionTemplate = LibQuestieDB.Support.Get("QuestieDB").factionTemplate

-- QuestieDB owns Objective Order. These are provider tables that consumers must not mutate.
QuestieDB.killCreditObjectiveFirst = LibQuestieDB.ObjectiveFirst.killCreditObjectiveFirst
QuestieDB.objectObjectiveFirst = LibQuestieDB.ObjectiveFirst.objectObjectiveFirst
QuestieDB.itemObjectiveFirst = LibQuestieDB.ObjectiveFirst.itemObjectiveFirst
QuestieDB.eventObjectiveFirst = LibQuestieDB.ObjectiveFirst.eventObjectiveFirst
QuestieDB.spellObjectiveFirst = LibQuestieDB.ObjectiveFirst.spellObjectiveFirst

---Gives each entity type's first load its own frame, ahead of anything in Login Initialization
---that reads entity IDs. In Source mode that first read compiles and corrects a whole payload:
---it cannot yield part-way and counts against the client's script time limit, so one resume must
---only pay for one type. In Baked mode the reads are lookups and the yields cost a few frames.
---
---Npc goes first because Quest's requiredRaces pass reads it, which would otherwise load both
---types in Quest's resume.
---@async
function QuestieDB.PreloadEntityData()
    for _, entity in ipairs({LibQuestieDB.Npc, LibQuestieDB.Quest, LibQuestieDB.Item, LibQuestieDB.Object}) do
        entity.GetAllIds()
        coroutine.yield()
    end
end

---Rebinds the composed ID maps. QuestieDB replaces a shared read-only map when a Correction
---write touches its datatype, so a retained reference can hide an added entity or keep a
---withdrawn one. `PreloadEntityData` has already paid for the expensive first reads.
---@return nil
local function _BindEntityIdMaps()
    QuestieDB.QuestPointers = LibQuestieDB.Quest.GetAllIds(true)
    QuestieDB.NPCPointers = LibQuestieDB.Npc.GetAllIds(true)
    QuestieDB.ItemPointers = LibQuestieDB.Item.GetAllIds(true)
    QuestieDB.ObjectPointers = LibQuestieDB.Object.GetAllIds(true)
end

---Drops every Questie-owned projection cache fed by composed NPC and Item rows.
---Full-reset form for `Initialize` only; a Correction write evicts through the targeted
---`RefreshAfterCorrectionApply` instead.
---@return nil
local function _ClearEntityCaches()
    _QuestieDB.itemCache = {}
    _QuestieDB.npcCache = {}
    _QuestieDB.zoneCache = {}
    QuestieDB._CreatureLevelCache = {}
end

---Binds the composed ID maps and resets the caches during Login Initialization. It runs after the
---provider locale is forwarded and after Questie's initial Policy Correction writes, so the first
---bound view is already composed.
---@param onQuestCorrection fun(previousPointers: table, changedIds: table<number, true>)?
---@return false|nil valid @Nil on success; false stops initialization.
---@return string? report
function QuestieDB.Initialize(onQuestCorrection)
    local valid, report = SupportValidation.ValidateFactionTemplates(QuestieDB.factionTemplate, Expansions.Current)
    if not valid then return false, report end

    _QuestieDB.InitializeQuestTagInfoCorrections()

    _BindEntityIdMaps()
    -- Anything that reached the API before Login Initialization saw an uncorrected view. No quest
    -- lifecycle state exists yet, so quest objects are dropped along with the entity caches.
    _QuestieDB.questCache = {}
    _ClearEntityCaches()

    checkRace = QuestieLib:TableMemoizeFunction(QuestiePlayer.HasRequiredRace)
    checkClass = QuestieLib:TableMemoizeFunction(QuestiePlayer.HasRequiredClass)
    QuestieCorrectionshiddenQuests = QuestieCorrections.hiddenQuests
    Questiedbcharhidden = Questie.db.char.hidden
    onQuestPointersChanged = onQuestCorrection
end

---Refreshes Questie's view after one Policy Correction write. Targeted on purpose: only the
---written datatype's ID map is rebound (the provider replaces it when a Correction adds or
---withdraws an entity), and only the changed entities leave the projection caches.
---`QuestieCorrections.SetCorrection` is the only caller and passes the union of the slot's old
---and new row IDs.
---
---Quest evictions carry a caveat: the quest lifecycle (tracker, `ActiveQuests`,
---map icons) holds the object `GetQuest` returned and updates it in place, so evicting a quest
---that lifecycle state already references splits identity — the holders keep the stale object
---while new reads build a fresh one. Every Quest slot today is written before
---`QuestieDB.Initialize` (Content Phase and external locale, both in Stage 1), where no
---lifecycle state exists yet; a future post-initialization Quest writer must additionally
---invalidate the affected quests through the quest lifecycle.
---@param datatype "Quest"|"Npc"|"Item"|"Object"
---@param changedIds table<number, true> Entity IDs whose composed rows can have changed.
---@return nil
function QuestieDB.RefreshAfterCorrectionApply(datatype, changedIds)
    if datatype == "Quest" then
        local previousPointers = QuestieDB.QuestPointers
        QuestieDB.QuestPointers = LibQuestieDB.Quest.GetAllIds(true)
        for questId in pairs(changedIds) do
            _QuestieDB.questCache[questId] = nil
            QuestieDB._CreatureLevelCache[questId] = nil
        end
        if onQuestPointersChanged then onQuestPointersChanged(previousPointers, changedIds) end
    elseif datatype == "Npc" then
        QuestieDB.NPCPointers = LibQuestieDB.Npc.GetAllIds(true)
        for npcId in pairs(changedIds) do
            _QuestieDB.npcCache[npcId] = nil
        end
        -- Creature levels derive from NPC rows per quest, and which quests reference a changed
        -- NPC is unknown here, so the whole derived cache goes.
        QuestieDB._CreatureLevelCache = {}
    elseif datatype == "Item" then
        QuestieDB.ItemPointers = LibQuestieDB.Item.GetAllIds(true)
        for itemId in pairs(changedIds) do
            _QuestieDB.itemCache[itemId] = nil
        end
        -- Creature levels also derive from Item npcDrops reads (GetCreatureLevels), and which
        -- quests reference a changed Item is unknown here — same rule as NPC writes.
        QuestieDB._CreatureLevelCache = {}
    elseif datatype == "Object" then
        -- Objects are projected fresh on every GetObject, so only the ID map is rebound.
        QuestieDB.ObjectPointers = LibQuestieDB.Object.GetAllIds(true)
    else
        error("RefreshAfterCorrectionApply: unknown datatype " .. tostring(datatype), 2)
    end
end

---@param objectId ObjectId
---@return Object|nil
function QuestieDB:GetObject(objectId)
    if not objectId then
        return nil
    end

    local rawdata = QuestieDB.QueryObject(objectId, QuestieDB._objectAdapterQueryOrder)

    if not rawdata then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieDB:GetObject] rawdata is nil for objectID:", objectId)
        return nil
    end

    local obj = {
        id = objectId,
        type = "object"
    }

    for stringKey, intKey in pairs(QuestieDB.objectKeys) do
        obj[stringKey] = rawdata[intKey]
    end
    return obj;
end

---@param itemId ItemId
---@return Item|nil
function QuestieDB:GetItem(itemId)
    if (not itemId) or (itemId == 0) then
        return nil
    end
    if _QuestieDB.itemCache[itemId] then
        return _QuestieDB.itemCache[itemId];
    end

    local rawdata = QuestieDB.QueryItem(itemId, QuestieDB._itemAdapterQueryOrder)

    if not rawdata then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieDB:GetItem] rawdata is nil for itemID:", itemId)
        return nil
    end

    local item = {
        Id = itemId,
        Sources = {},
        Hidden = QuestieCorrections.questItemBlacklist[itemId]
    }

    for stringKey, intKey in pairs(QuestieDB.itemKeys) do
        item[stringKey] = rawdata[intKey]
    end

    local sources = item.Sources

    if rawdata[QuestieDB.itemKeys.npcDrops] then
        for _, npcId in pairs(rawdata[QuestieDB.itemKeys.npcDrops]) do
            sources[#sources + 1] = {
                Id = npcId,
                Type = "monster",
            }
        end
    end

    if rawdata[QuestieDB.itemKeys.vendors] then
        for _, npcId in pairs(rawdata[QuestieDB.itemKeys.vendors]) do
            local friendlyToFaction = QuestieDB.QueryNPCSingle(npcId, "friendlyToFaction")
            local isFriendlyToPlayer = QuestieDB.IsFriendlyToPlayer(friendlyToFaction)
            if isFriendlyToPlayer then
                -- We don't want to show vendors from the opposite faction
                sources[#sources + 1] = {
                    Id = npcId,
                    Type = "monster",
                    Vendor = true,
                }
            end
        end
    end

    if rawdata[QuestieDB.itemKeys.objectDrops] then
        for _, v in pairs(rawdata[QuestieDB.itemKeys.objectDrops]) do
            sources[#sources + 1] = {
                Id = v,
                Type = "object",
            }
        end
    end

    return item
end

---@param itemId ItemId
---@param npcId NpcId
---@return table<number, string>?
function QuestieDB.GetItemDroprate(itemId, npcId)
     if not DropDB or not DropDB.GetItemDroprate then
         Questie.Debug(Questie.DEBUG_CRITICAL, "ItemDrops: DropDB not available")
         return nil
     end
     return DropDB.GetItemDroprate(itemId, npcId)
end

---@param questId number
---@return boolean
function QuestieDB.IsRepeatable(questId)
    local flags = QuestieDB.QueryQuestSingle(questId, "specialFlags")
    return flags and bitband(flags, 1) ~= 0
end

---@param questId number
---@return boolean
function QuestieDB.IsDailyQuest(questId)
    local flags = QuestieDB.QueryQuestSingle(questId, "questFlags")
    -- test a bit flag: (value % (2*flag) >= flag)
    return flags and (flags % QUEST_FLAGS_DAILY_X2) >= QUEST_FLAGS_DAILY
end

---@param questId number
---@return boolean
function QuestieDB.IsWeeklyQuest(questId)
    local flags = QuestieDB.QueryQuestSingle(questId, "questFlags")
    -- test a bit flag: (value % (2*flag) >= flag)
    return flags and (flags % QUEST_FLAGS_WEEKLY_X2) >= QUEST_FLAGS_WEEKLY
end

---@param questId number
---@return boolean
function QuestieDB.IsMonthlyQuest(questId)
    local flags = QuestieDB.QueryQuestSingle(questId, "questFlags")
    -- test a bit flag: (value % (2*flag) >= flag)
    return flags and (flags % QUEST_FLAGS_MONTHLY_X2) >= QUEST_FLAGS_MONTHLY
end

---@param questId number
---@return boolean
function QuestieDB.IsCelestialQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.CELESTIAL
end

---@param questId number
---@return boolean
function QuestieDB.IsAccountQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.ACCOUNT
end

---@param questId number
---@return boolean
function QuestieDB.IsScenarioQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.SCENARIO
end

---@param questId number
---@return boolean
function QuestieDB.IsHeroicQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.HEROIC
end

---@param questId number
---@return boolean
function QuestieDB.IsLegendaryQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.LEGENDARY
end

---@param questId number
---@return boolean
function QuestieDB.IsDungeonQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.DUNGEON
end

---@param questId number
---@return boolean
function QuestieDB.IsRaidQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.RAID or questTagId == QuestieDB.questTagIds.RAID_10 or questTagId == QuestieDB.questTagIds.RAID_25
end

---@param questId number
---@return boolean
function QuestieDB.IsPvPQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.PVP
end

---@param questId number
---@return boolean
function QuestieDB.IsGroupQuest(questId)
    local questTagId, _ = QuestieDB.GetQuestTagInfo(questId)
    return questTagId == QuestieDB.questTagIds.ELITE
end

--[[ Commented out because not used anywhere
---@param questId number
---@return boolean
function QuestieDB:IsAQWarEffortQuest(questId)
    return QuestieQuestBlacklist.AQWarEffortQuests[questId]
end
]]--

---@param class string
---@return number
function QuestieDB:GetZoneOrSortForClass(class)
    return QuestieDB.sortKeys[class]
end

local questTagInfoCache = {}
local questTagRetryQueue = {}
local questTagRetryTimer = false

-- A nil tag only means "untagged" once the quest data is loaded, otherwise it must be fetched again later.
---@param questId QuestId
---@param questTagId number|nil
---@param questTagName string|nil
local function CacheQuestTag(questId, questTagId, questTagName)
    if questTagId == nil and questTagName == nil and (not HaveQuestData(questId)) then
        questTagInfoCache[questId] = nil
        return
    end

    questTagInfoCache[questId] = {
        questTagId,
        questTagName,
    }
end

local function ProcessQuestTagRetry()
    questTagRetryTimer = false

    local queue = questTagRetryQueue
    questTagRetryQueue = {}

    for questId in pairs(queue) do
        local questTagId, questTagName = QuestieCompat.GetQuestTagInfo(questId)
        CacheQuestTag(questId, questTagId, questTagName)
    end
end

local function ScheduleQuestTagRetry(questId)
    questTagRetryQueue[questId] = true

    if questTagRetryTimer then
        return
    end

    questTagRetryTimer = true
    C_Timer.After(1, ProcessQuestTagRetry)
end

--- Wrapper function for the GetQuestTagInfo API to correct
--- quests that are falsely marked by Blizzard and cache the results.
---@param questId number
---@return number|nil questTagId
---@return string|nil questTagName
function QuestieDB.GetQuestTagInfo(questId)
    local cached = questTagInfoCache[questId]

    if cached then
        return cached[1], cached[2]
    end

    local correction = _QuestieDB.questTagCorrections[questId]

    if correction then
        questTagInfoCache[questId] = correction
        return correction[1], correction[2]
    end

    local questTagId, questTagName = QuestieCompat.GetQuestTagInfo(questId)
    CacheQuestTag(questId, questTagId, questTagName)

    if questTagId == nil and questTagName == nil then
        ScheduleQuestTagRetry(questId)
    end

    return questTagId, questTagName
end

---@param questId number
---@return boolean
function QuestieDB.IsActiveEventQuest(questId)
    --! If you edit the logic here, also edit in AvailableQuests.IsLevelRequirementsFulfilled
    return QuestieEvent.activeQuests[questId] == true
end

---@param exclusiveTo table<number, number>
---@return boolean
function QuestieDB:IsExclusiveQuestInQuestLogOrComplete(exclusiveTo)
    if (not exclusiveTo) then
        return false
    end

    for _, exId in pairs(exclusiveTo) do
        if Questie.db.char.complete[exId] or ActiveQuests.Get(exId) then
            return true
        end
    end
    return false
end

---@param preQuestGroup table<number, number>
---@param completedQuests table<QuestId, boolean>?
---@return boolean
function QuestieDB:IsPreQuestGroupFulfilled(preQuestGroup, completedQuests)
    if (not preQuestGroup) or (not next(preQuestGroup)) then
        return true
    end
    completedQuests = completedQuests or Questie.db.char.complete
    for preQuestIndex=1, #preQuestGroup do
        local preQuestId = preQuestGroup[preQuestIndex]
        if preQuestId < 0 then
            -- Negative entries in preQuestGroup skip the exclusiveTo check
            if (not completedQuests[-preQuestId]) then
                return false
            end
        -- If a quest is not complete and no exclusive quest is complete, the requirement is not fulfilled
        elseif not completedQuests[preQuestId] then
            local preQuest = QuestieDB.QueryQuestSingle(preQuestId, "exclusiveTo")
            if (not preQuest) then
                return false
            end

            local anyExclusiveFinished = false
            for i=1, #preQuest do
                if completedQuests[preQuest[i]] then
                    anyExclusiveFinished = true
                end
            end
            if not anyExclusiveFinished then
                return false
            end
        end
    end
    -- All preQuests are complete
    return true
end

---@param preQuestSingle number[]
---@param completedQuests table<QuestId, boolean>?
---@return boolean
function QuestieDB:IsPreQuestSingleFulfilled(preQuestSingle, completedQuests)
    if (not preQuestSingle) or (not next(preQuestSingle)) then
        return true
    end
    completedQuests = completedQuests or Questie.db.char.complete
    for preQuestIndex=1, #preQuestSingle do
        -- If a quest is complete the requirement is fulfilled
        if completedQuests[preQuestSingle[preQuestIndex]] then
            return true
        end
    end
    -- No preQuest is complete
    return false
end

---@param questId QuestId
---@return boolean
local function _IsForPlayersRaceAndClass(questId)
    local requiredRaces = QuestieDB.QueryQuestSingle(questId, "requiredRaces")
    local requiredClasses = QuestieDB.QueryQuestSingle(questId, "requiredClasses")
    return ((not requiredRaces) or checkRace[requiredRaces]) and ((not requiredClasses) or checkClass[requiredClasses])
end

---Returns the quest that follows a quest in its chain for the player. A chain step can be split into versions for
---different classes or races, each exclusiveTo the others, while nextQuestInChain names only one of them. When that one
---is for another class or race, the first quest in its exclusiveTo that exists, that Questie shows and that is for the
---player stands in for it. A missing quest has no class or race to rule it out. Hidden quests are skipped, as a group can list versions another client replaced, like the Era hand-ins
---that Forever hides. A quest that is itself for another class or race, which the Journey can show, keeps its own
---chain. QuestieDB's data validation checks that these groups have the shape this relies on.
---Checks race and class directly rather than through IsDoable, which calls this for every quest.
---@param questId QuestId
---@return QuestId? nextQuestId The player's alternative, else nextQuestInChain as is: 0 or nil when there is none
function QuestieDB.GetNextQuestInChain(questId)
    local nextQuestId = QuestieDB.QueryQuestSingle(questId, "nextQuestInChain")
    if (not nextQuestId) or nextQuestId == 0 or _IsForPlayersRaceAndClass(nextQuestId) then
        return nextQuestId
    end
    -- A quest for another class or race, as the Journey shows any quest, leads on to its own chain
    if not _IsForPlayersRaceAndClass(questId) then
        return nextQuestId
    end

    for _, alternativeId in ipairs(QuestieDB.QueryQuestSingle(nextQuestId, "exclusiveTo") or {}) do
        if QuestieDB.QuestPointers[alternativeId] and (not QuestieCorrectionshiddenQuests[alternativeId])
            and _IsForPlayersRaceAndClass(alternativeId) then
            return alternativeId
        end
    end
    return nextQuestId
end

---@param questId number
---@param debugPrint boolean? -- if true, IsDoable will print conclusions to debug channel
---@param ignoreManuallyHidden boolean? -- check eligibility even when the player has hidden the quest in Questie
---@return boolean
function QuestieDB.IsDoable(questId, debugPrint, ignoreManuallyHidden, ignoredActiveBlocker, protectionState)

    --!  Before changing any logic in QuestieDB.IsDoable, make sure
    --!  to mirror the same logic to QuestieDB.IsDoableVerbose!

    -- IsDoable determines if the player is currently eligible for
    -- a quest, and returns that result as true/false in order to
    -- programmatically show/hide quests and determine further logic.

    -- IsDoableVerbose does the same logic, but returns human-readable
    -- explanations as a string for display in the UI.

    -- These functions are maintained separately for performance,
    -- because IsDoable is often called in a loop through every
    -- quest in the DB in order to update icons, while
    -- IsDoableVerbose is only called manually by the user.

    local completedQuests = protectionState and protectionState.completed or Questie.db.char.complete
    local activeQuests = ActiveQuests.GetAll()
    local activeBlockers = protectionState and protectionState.active or activeQuests

    -- These are localized in the init function
    if completedQuests[questId] then
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Quest " .. questId .. " is already finished!") end
        return false
    end

    -- Blacklisted quests
    if QuestieCorrectionshiddenQuests[questId] then
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Quest " .. questId .. " is hidden automatically!") end
        return false
    end

    -- Only present in IsDoable, not IsDoableVerbose
    if not ignoreManuallyHidden and Questiedbcharhidden[questId] then
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Quest " .. questId .. " is hidden manually!") end
        return false
    end

    local requiredRaces = QuestieDB.QueryQuestSingle(questId, "requiredRaces")
    if (requiredRaces and not checkRace[requiredRaces]) then
        QuestieDB.autoBlacklist[questId] = "race"
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Race requirement not fulfilled for quest " .. questId) end
        return false
    end

    -- Check the preQuestSingle field where just one of the required quests has to be complete for a quest to show up
    local preQuestSingle = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
    if preQuestSingle then
        local isPreQuestSingleFulfilled = QuestieDB:IsPreQuestSingleFulfilled(preQuestSingle, completedQuests)
        if not isPreQuestSingleFulfilled and protectionState and protectionState.canFinishPrerequisites then
            isPreQuestSingleFulfilled = protectionState.canFinishPrerequisites(preQuestSingle, false)
        end
        if not isPreQuestSingleFulfilled then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Pre-quest requirement not fulfilled for quest " .. questId) end
            return false
        end
    end

    local requiredClasses = QuestieDB.QueryQuestSingle(questId, "requiredClasses")
    if (requiredClasses and not checkClass[requiredClasses]) then
        QuestieDB.autoBlacklist[questId] = "class"
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Class requirement not fulfilled for quest " .. questId) end
        return false
    end

    local requiredMinRep = QuestieDB.QueryQuestSingle(questId, "requiredMinRep")
    local requiredMaxRep = QuestieDB.QueryQuestSingle(questId, "requiredMaxRep")
    if (requiredMinRep or requiredMaxRep) then
        local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, requiredMaxRep)
        if (not ((aboveMinRep and hasMinFaction) and (belowMaxRep and hasMaxFaction))) then
            --- If we haven't got the faction for min or max we blacklist it
            if not (aboveMinRep and belowMaxRep) then
                QuestieDB.autoBlacklist[questId] = "rep"
            end

            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet reputation requirements for quest " .. questId) end
            return false
        end
    end

    local requiredSkill = QuestieDB.QueryQuestSingle(questId, "requiredSkill")
    if (requiredSkill) then
        local hasProfession, hasSkillLevel = QuestieProfessions:HasProfessionAndSkillLevel(requiredSkill)
        if (not (hasProfession and hasSkillLevel)) then
            --? We haven't got the profession so we blacklist it.
            if(not hasProfession) then
                QuestieDB.autoBlacklist[questId] = "skill"
            end

            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet profession requirements for quest " .. questId) end
            return false
        end
    end

    local requiredRanks = QuestieDB.QueryQuestSingle(questId, "requiredRanks")
    if (requiredRanks) then
        local hasProfession, hasRankLevel, hasNegativeRanks = QuestieProfessions:HasProfessionAndRankLevel(requiredRanks)
        if (not hasNegativeRanks) then
            if (not (hasProfession and hasRankLevel)) then
                --? We haven't got the profession so we blacklist it.
                if (not hasProfession) then
                    QuestieDB.autoBlacklist[questId] = "rank"
                end

                if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not have profession rank for quest " .. questId) end
                return false
            end
        else
            if hasProfession and not hasRankLevel then
                -- We have the exact profession and rank so we blacklist it.
                QuestieDB.autoBlacklist[questId] = "rank"

                if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player has the wrong profession rank for quest " .. questId) end
                return false
            end
        end
    end

    --? preQuestGroup and preQuestSingle are mutualy exclusive to eachother and preQuestSingle is more prevalent
    --? Only try group if single does not exist.
    if not preQuestSingle then
        -- Check the preQuestGroup field where every required quest has to be complete for a quest to show up
        local preQuestGroup = QuestieDB.QueryQuestSingle(questId, "preQuestGroup")
        if preQuestGroup then
            local isPreQuestGroupFulfilled = QuestieDB:IsPreQuestGroupFulfilled(preQuestGroup, completedQuests)
            if not isPreQuestGroupFulfilled and protectionState and protectionState.canFinishPrerequisites then
                isPreQuestGroupFulfilled = protectionState.canFinishPrerequisites(preQuestGroup, true)
            end
            if not isPreQuestGroupFulfilled then
                if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Group pre-quest requirement not fulfilled for quest " .. questId) end
                return false
            end
        end
    end

    local parentQuest = QuestieDB.QueryQuestSingle(questId, "parentQuest")
    if parentQuest and parentQuest ~= 0 then
        local verifiedNativeParent = protectionState and protectionState.optionalActiveChild == questId
            and protectionState.active[parentQuest]
        if parentQuest == ignoredActiveBlocker or (not activeQuests[parentQuest] and not verifiedNativeParent) then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Quest " .. questId .. " has an inactive parent quest") end
            return false
        end
    end

    local nextQuestInChain = QuestieDB.GetNextQuestInChain(questId)
    if nextQuestInChain and nextQuestInChain ~= 0 then
        if completedQuests[nextQuestInChain] or (nextQuestInChain ~= ignoredActiveBlocker and activeBlockers[nextQuestInChain]) then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Follow up quests already completed or in the quest log for quest " .. questId) end
            return false
        end
    end

    -- Check if a quest which is exclusive to the current has already been completed or accepted
    -- If yes the current quest can't be accepted
    local ExclusiveQuestGroup = QuestieDB.QueryQuestSingle(questId, "exclusiveTo")
    if ExclusiveQuestGroup then -- fix (DO NOT REVERT, tested thoroughly)
        for _, v in pairs(ExclusiveQuestGroup) do
            if completedQuests[v] or (v ~= ignoredActiveBlocker and activeBlockers[v]) then
                if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player has completed a quest exclusive with quest " .. questId) end
                return false
            end
        end
    end

    local requiredSpecialization = QuestieDB.QueryQuestSingle(questId, "requiredSpecialization")
    if (requiredSpecialization) and (requiredSpecialization > 0) then
        local hasSpecialization = QuestieProfessions.HasSpecialization(requiredSpecialization)
        if (not hasSpecialization) then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet profession specialization requirements for quest " .. questId) end
            return false
        end
    end

    local requiredSpell = QuestieDB.QueryQuestSingle(questId, "requiredSpell")
    if (requiredSpell) and (requiredSpell ~= 0) then
        local hasSpellorProfSpell = QuestieCompat.IsSpellKnown(math.abs(requiredSpell))
        if (requiredSpell > 0) and (not hasSpellorProfSpell) then -- if requiredSpell is positive, we make the quest unavailable if the player does NOT have the spell
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet learned spell requirements for quest " .. questId) end
            return false
        elseif (requiredSpell < 0) and (hasSpellorProfSpell) then -- if requiredSpell is negative, we make the quest unavailable if the player DOES have the spell
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet not learned spell requirements for quest " .. questId) end
            return false
        end
    end

    -- Check and see if the Quest requires an achievement before showing as available
    if _QuestieDB:CheckAchievementRequirements(questId) == false then
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet achievement requirements for quest " .. questId) end
        return false
    end

    -- Check if this quest is a breadcrumb
    local breadcrumbForQuestId = QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId")
    if breadcrumbForQuestId and breadcrumbForQuestId ~= 0 then
        -- Check the target quest of this breadcrumb
        if completedQuests[breadcrumbForQuestId] or (breadcrumbForQuestId ~= ignoredActiveBlocker and activeBlockers[breadcrumbForQuestId]) then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Target of breadcrumb quest already completed or in the quest log for quest " .. questId) end
            return false
        end
        -- The next case is commented out since it's not a valid check to have. Breadcrumbs to the same quest are not always exclusive to eachother
        --[[ Check if the other breadcrumbs are active
        local otherBreadcrumbs = QuestieDB.QueryQuestSingle(breadcrumbForQuestId, "breadcrumbs")
        for _, breadcrumbId in ipairs(otherBreadcrumbs or {}) do -- TODO: Remove `or {}` when we have a validation for the breadcrumb data
            if breadcrumbId ~= questId and activeQuests[breadcrumbId] then
                if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Alternative breadcrumb quest in the quest log for quest " .. questId) end
                return false
            end
        end]]
    end

    -- Check if this quest has active breadcrumbs
    local breadcrumbs = QuestieDB.QueryQuestSingle(questId, "breadcrumbs")
    if breadcrumbs then
        for _, breadcrumbId in ipairs(breadcrumbs) do
            if activeBlockers[breadcrumbId] and not (protectionState and protectionState.canFinishActiveBreadcrumb
                and protectionState.canFinishActiveBreadcrumb(breadcrumbId)) then
                if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Breadcrumb quest " .. breadcrumbId .. " in the quest log for quest " .. questId) end
                return false
            end
        end
    end

    -- Check if this quest has a quest that disables it while in quest log
    local disabledByQuest = QuestieDB.QueryQuestSingle(questId, "disabledByQuest")
    if disabledByQuest and disabledByQuest ~= 0 then
        -- Check the disabling quest is active
        if disabledByQuest ~= ignoredActiveBlocker and activeBlockers[disabledByQuest] then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Disabling quest " .. disabledByQuest .. " in the quest log for quest " .. questId) end
            return false
        end
    end

    -- Check if this quest is not detected as active from the NPC/object itself
    if DailyQuests.ShouldBeHidden(questId, completedQuests, activeQuests) then
        if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Daily quest " .. questId .. " is not active") end
        return false
    end

    -- Check if this quest is visible until you turn in a certain quest
    local availableUntilCompleted = QuestieDB.QueryQuestSingle(questId, "availableUntilCompleted")
    if availableUntilCompleted and availableUntilCompleted ~= 0 then
        if completedQuests[availableUntilCompleted] then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Quest " .. questId .. " is not available because " .. availableUntilCompleted .. " has been turned in!") end
            return false
        end
    end

    -- Check if this quest is visible if you have a certain quest in log or turned in (slightly different to preQuestSingle)
    -- In order to not mess with the existing logic for preQuestSingle, this field must be accompanied by preQuestSingle
    local availableStartingWith = QuestieDB.QueryQuestSingle(questId, "availableStartingWith")
    if availableStartingWith and availableStartingWith ~= 0 then
        if not completedQuests[availableStartingWith] and (availableStartingWith == ignoredActiveBlocker or not activeBlockers[availableStartingWith]) then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Quest " .. questId .. " is not available because " .. availableStartingWith .. " is not active/turned in!") end
            return false
        end
    end

    -- Check if this is one of those arena rating quests
    -- Quests only present in TBC and only these IDs
    if Expansions.Current == Expansions.Tbc and (questId == 95158 or questId == 95251 or questId == 95252) then
        if not QuestiePlayer.HasArenaRating(questId) then
            if debugPrint then Questie.Debug(Questie.DEBUG_SPAM, "[QuestieDB.IsDoable] Player does not meet arena rating requirements for quest " .. questId) end
            return false
        end
    end

    return true
end

---A requirement of a quest, like a level, and whether the player meets it.
---@class QuestieDB.Requirement
---@field field string The quest field it comes from, like "requiredLevel". "achievement" and "arenaRating" have no field.
---@field value any What the field says, like the level. Nil for "achievement" and "arenaRating".
---@field isMet boolean

---@param questId number
---@param returnText boolean? -- if true, IsDoable will return plaintext explanation instead of true/false
---@param returnBrief boolean? -- if true and returnText is true, IsDoable will return a very brief explanation instead of a verbose one
---@return string text The eligibility text
---@return boolean isUnavailable Used to decide if we want to show the "Doable:" label
---@return number state The reason, which we use in QBZ/QBF
---@param withRequirements boolean? -- if true, every requirement is checked, to be returned too
---@return QuestieDB.Requirement[]? requirements Every requirement the quest has, in the order they are checked. Only with withRequirements.
function QuestieDB.IsDoableVerbose(questId, returnText, returnBrief, withRequirements, ignoredActiveBlocker)

    --!  Before changing any logic in QuestieDB.IsDoable, make sure
    --!  to mirror the same logic to QuestieDB.IsDoableVerbose!

    -- IsDoable determines if the player is currently eligible for
    -- a quest, and returns that result as true/false in order to
    -- programmatically show/hide quests and determine further logic.

    -- IsDoableVerbose does the same logic, but returns human-readable
    -- explanations as a string for display in the UI.

    -- These functions are maintained separately for performance,
    -- because IsDoable is often called in a loop through every
    -- quest in the DB in order to update icons, while
    -- IsDoableVerbose is only called for what is shown, like the details and tooltips of a few quests.

    local completedQuests = Questie.db.char.complete
    local activeQuests = ActiveQuests.GetAll()
    local DoableStates = QuestieDB.DoableStates
    local HIDE_ON_MAP = QuestieQuestBlacklist.HIDE_ON_MAP

    -- The first check that decides, like the first requirement that isn't met, gives the text and the reason. With
    -- withRequirements, every check runs anyway, to list each requirement with whether the player meets it.
    ---@type QuestieDB.Requirement[]?
    local requirements = withRequirements and {} or nil
    local decidedText, decidedIsUnavailable, decidedState
    ---@return boolean isDone Whether to return right away, as nothing else is to be checked
    local function Decide(briefText, verboseText, isUnavailable, state)
        if decidedState or (not returnText) then
            return false
        end
        decidedText = returnBrief and briefText or verboseText
        decidedIsUnavailable, decidedState = isUnavailable, state
        return not withRequirements
    end
    local function Decided()
        return decidedText, decidedIsUnavailable, decidedState, requirements
    end
    local function Require(field, value, isMet)
        if requirements then
            requirements[#requirements + 1] = {field = field, value = value, isMet = isMet and true or false}
        end
    end

    -- Completed quests
    if completedQuests[questId] then
        -- Not unavailable, as we don't want to show it as label when completed in QBZ/QBF
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Already complete"), "Player has already completed quest " .. questId .. "!", false, DoableStates.COMPLETED) then
            return Decided()
        end
    end

    -- The player has this quest in the quest log
    if C_QuestLog.IsOnQuest(questId) == true then
        local msg = "Quest " .. questId .. " is active"
        if Decide(l10n("Available")..l10n(": ")..l10n("Player is on quest"), msg, false, DoableStates.QUEST_LOG) then
            return Decided()
        end
    end

    -- Automatically blacklisted quests by Questie. These are localized in the init function
    if QuestieCorrectionshiddenQuests[questId] and QuestieCorrectionshiddenQuests[questId] ~= HIDE_ON_MAP then
        local msg = "Quest " .. questId .. " is hidden automatically"
        local msgevent = "Quest " .. questId .. " is unavailable because the world event is inactive"
        if QuestieEvent.IsEventQuest(questId) and not QuestieEvent.IsEventActiveForQuest(questId) then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Event inactive"), msgevent, true, DoableStates.EVENT_INACTIVE) then
                return Decided()
            end
        end
        if (QuestieQuestBlacklist.InvasionQuests[questId] or QuestieQuestBlacklist.WotlkInvasionQuests[questId]) and (not ContentPhases.IsInvasionActiveForCurrentFlavor()) then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Event inactive"), "Invasion event quest " .. questId .. " is not active", true, DoableStates.EVENT_INACTIVE) then
                return Decided()
            end
        end
        if Decide(l10n("Unknown")..l10n(": ")..l10n("Automatically blacklisted"), msg, true, DoableStates.BLACKLISTED) then
            return Decided()
        end
    end

    -- AQ War Effort quests (one-time world event that has ended for all realms)
    if (not Questie.IsSoD) and QuestieQuestBlacklist.AQWarEffortQuests[questId] then
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Event inactive"), "AQ event quest " .. questId .. " is not active", true, DoableStates.EVENT_INACTIVE) then
            return Decided()
        end
    end

    -- Check character race
    local requiredRaces = QuestieDB.QueryQuestSingle(questId, "requiredRaces")
    if requiredRaces and requiredRaces ~= 0 then
        Require("requiredRaces", requiredRaces, checkRace[requiredRaces])
    end
    if (requiredRaces and not checkRace[requiredRaces]) then
        local requirementLabel = "Race requirement"
        if requiredRaces == QuestieDB.raceKeys.ALL_ALLIANCE or requiredRaces == QuestieDB.raceKeys.ALL_HORDE then
            requirementLabel = "Faction requirement"
        end
        local msg = requirementLabel .. " not fulfilled for quest " .. questId
        if Decide(l10n("Unavailable")..l10n(": ")..l10n(requirementLabel), msg, true, DoableStates.WRONG_RACE) then
            return Decided()
        end
    end

    -- Check character class
    local requiredClasses = QuestieDB.QueryQuestSingle(questId, "requiredClasses")
    if requiredClasses and requiredClasses ~= 0 then
        Require("requiredClasses", requiredClasses, checkClass[requiredClasses])
    end
    if (requiredClasses and not checkClass[requiredClasses]) then
        QuestieDB.autoBlacklist[questId] = "class"
        local msg = "Class requirement not fulfilled for quest " .. questId
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Class requirement"), msg, true, DoableStates.WRONG_CLASS) then
            return Decided()
        end
    end

    -- We keep this here, even though it is removed from QuestieDB.IsDoable because AvailableQuests.CalculateAndDrawAll
    -- checks child quests differently and before IsDoable
    if QuestieDB.activeChildQuests[questId] then -- The parent quest is active, so this quest is doable
        local msg = "Quest " .. questId .. " is available because it's a child quest, the parent is active and conditions are met"
        if Decide(l10n("Available")..l10n(": ")..l10n("Parent active"), msg, false, DoableStates.PARENT_ACTIVE) then
            return Decided()
        end
    end

    -- Check if this quest has a quest that disables it while in quest log
    local disabledByQuest = QuestieDB.QueryQuestSingle(questId, "disabledByQuest")
    if disabledByQuest and disabledByQuest ~= 0 then
        -- Check the disabling quest is active
        if activeQuests[disabledByQuest] then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Disabling quest is active"), "Disabling quest " .. disabledByQuest .. " is in the quest log for quest " .. questId, true, DoableStates.DISABLED_BY) then
                return Decided()
            end
        end
    end

    -- Check if this quest is visible until you turn in a certain quest
    local availableUntilCompleted = QuestieDB.QueryQuestSingle(questId, "availableUntilCompleted")
    if availableUntilCompleted and availableUntilCompleted ~= 0 then
        if completedQuests[availableUntilCompleted] then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Disabling quest already turned in"), "Quest " .. questId .. " is not available because " .. availableUntilCompleted .. " has been turned in", true, DoableStates.DISABLING_QUEST_COMPLETED) then
                return Decided()
            end
        end
    end

    -- Check if a quest which is exclusive to the current has already been completed or accepted
    -- If yes the current quest can't be accepted
    local ExclusiveQuestGroup = QuestieDB.QueryQuestSingle(questId, "exclusiveTo")
    if ExclusiveQuestGroup then -- fix (DO NOT REVERT, tested thoroughly)
        for _, v in pairs(ExclusiveQuestGroup) do
            if completedQuests[v] then
                local msg = "Quest " .. questId .. " is unavailable because exclusive quest " .. v .. " is completed"
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("Exclusive quest completed"), msg, true, DoableStates.EXCLUSIVE_COMPLETED) then
                    return Decided()
                end
            elseif v ~= ignoredActiveBlocker and activeQuests[v] then
                local msg = "Quest " .. questId .. " is unavailable because exclusive quest " .. v .. " is in the quest log"
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("Exclusive quest in quest log"), msg, true, DoableStates.EXCLUSIVE_IN_QUEST_LOG) then
                    return Decided()
                end
            end
        end
    end

    -- Check profession requirements
    local requiredSkill = QuestieDB.QueryQuestSingle(questId, "requiredSkill")
    local requiredRanks = QuestieDB.QueryQuestSingle(questId, "requiredRanks")
    -- Until then these two should be mutually exclusive
    -- TODO: if we find a quest that has both requiredSkill and requiredRanks we need to be able to return correct message
    if (requiredSkill) then
        local hasProfession, hasSkillLevel = QuestieProfessions:HasProfessionAndSkillLevel(requiredSkill)
        Require("requiredSkill", requiredSkill, hasProfession and hasSkillLevel)
        if not hasProfession then
            local msg = "Profession missing for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Profession missing"), msg, true, DoableStates.PROFESSION_MISSING) then
                return Decided()
            end
        elseif not hasSkillLevel then
            local msg = "Player does not have required profession skill for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Profession skill"), msg, true, DoableStates.PROFESSION_SKILL) then
                return Decided()
            end
        end
    end
    if (requiredRanks) then
        local hasProfession, hasRankLevel, hasNegativeRanks = QuestieProfessions:HasProfessionAndRankLevel(requiredRanks)
        if hasNegativeRanks then
            Require("requiredRanks", requiredRanks, not (hasProfession and not hasRankLevel))
        else
            Require("requiredRanks", requiredRanks, hasProfession and hasRankLevel)
        end
        if not hasNegativeRanks then
            if not hasProfession then
                local msg = "Profession missing for quest " .. questId
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("Profession missing"), msg, true, DoableStates.PROFESSION_MISSING) then
                    return Decided()
                end
            elseif not hasRankLevel then
                local msg = "Player does not have required profession rank for quest " .. questId
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("Profession rank"), msg, true, DoableStates.PROFESSION_RANK) then
                    return Decided()
                end
            end
        else
            if hasProfession and not hasRankLevel then
                local msg = "Player has the wrong profession rank for quest " .. questId
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("Profession rank"), msg, true, DoableStates.PROFESSION_RANK) then
                    return Decided()
                end
            end
        end
    end

    -- Check profession specialization requirements
    local requiredSpecialization = QuestieDB.QueryQuestSingle(questId, "requiredSpecialization")
    if (requiredSpecialization) and (requiredSpecialization > 0) then
        local hasSpecialization = QuestieProfessions.HasSpecialization(requiredSpecialization)
        Require("requiredSpecialization", requiredSpecialization, hasSpecialization)
        if (not hasSpecialization) then
            local msg = "Player does not meet profession specialization requirements for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Profession specialization requirement"), msg, true, DoableStates.PROFESSION_SPECIALIZATION) then
                return Decided()
            end
        end
    end

    -- Check if the character is higher than the quest allows
    local requiredMaxLevel = QuestieDB.QueryQuestSingle(questId, "requiredMaxLevel")
    if requiredMaxLevel and requiredMaxLevel ~= 0 then
        Require("requiredMaxLevel", requiredMaxLevel, UnitLevel("player") <= requiredMaxLevel)
    end
    if (requiredMaxLevel and requiredMaxLevel ~= 0 and (UnitLevel("player") > requiredMaxLevel)) then
        local msg = "Player level is too high for quest " .. questId
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Level too high"), msg, true, DoableStates.LEVEL_TOO_HIGH) then
            return Decided()
        end
    end

    -- only present in verbose.
    -- IsDoable has its own logic that varies based on player settings for quest visibility
    local requiredLevel = QuestieDB.QueryQuestSingle(questId, "requiredLevel")
    if requiredLevel and requiredLevel ~= 0 then
        Require("requiredLevel", requiredLevel, UnitLevel("player") >= requiredLevel)
    end
    if (requiredLevel and (UnitLevel("player") < requiredLevel)) then
        local msg = "Player level is too low for quest " .. questId
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Level too low"), msg, true, DoableStates.LEVEL_TOO_LOW) then
            return Decided()
        end
    end

    -- Check if this quest is a breadcrumb
    local breadcrumbForQuestId = QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId")
    if breadcrumbForQuestId and breadcrumbForQuestId ~= 0 then
        -- Check the follow up quest of this breadcrumb
        if completedQuests[breadcrumbForQuestId] or (breadcrumbForQuestId ~= ignoredActiveBlocker and activeQuests[breadcrumbForQuestId]) then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Follow up quest active or completed"), "Follow up of breadcrumb quest " .. breadcrumbForQuestId .. " already completed or in the quest log for quest " .. questId, true, DoableStates.BREADCRUMB_FOLLOWUP) then
                return Decided()
            end
        end
        -- The next case is commented out since it's not a valid check to have. Breadcrumbs to the same quest are not always exclusive to eachother
        --[[ Check if the other breadcrumbs are active
        local otherBreadcrumbs = QuestieDB.QueryQuestSingle(breadcrumbForQuestId, "breadcrumbs")
        for _, breadcrumbId in ipairs(otherBreadcrumbs or {}) do
            if breadcrumbId ~= questId and activeQuests[breadcrumbId] then
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("Another breadcrumb is active"), "Alternative breadcrumb quest " .. breadcrumbId .." in the quest log for quest " .. questId, true, DoableStates.EXCLUSIVE_BREADCRUMB) then
                    return Decided()
                end
            end
        end]]
    end

    -- Check reputation requirements
    local requiredMinRep = QuestieDB.QueryQuestSingle(questId, "requiredMinRep")
    local requiredMaxRep = QuestieDB.QueryQuestSingle(questId, "requiredMaxRep")
    if (requiredMinRep or requiredMaxRep) then
        local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, requiredMaxRep)
        if requiredMinRep then
            Require("requiredMinRep", requiredMinRep, aboveMinRep and hasMinFaction)
        end
        if requiredMaxRep then
            Require("requiredMaxRep", requiredMaxRep, belowMaxRep and hasMaxFaction)
        end
        -- Below reputation requirement
        if not (aboveMinRep and hasMinFaction) then

            local msg = "Reputation too low for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Reputation too low"), msg, true, DoableStates.MISSING_REPUTATION) then
                return Decided()
            end
        end
        -- Above reputation requirement
        if not (belowMaxRep and hasMaxFaction) then

            local msg = "Reputation too high for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Reputation too high"), msg, true, DoableStates.EXCEED_REPUTATION) then
                return Decided()
            end
        end
    end

    -- Check the preQuestSingle field where just one of the required quests has to be complete for a quest to show up
    local preQuestSingle = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
    if preQuestSingle then
        -- Edge case where the one prequest is not doable (locked out by an exclusive quest), so this quest is completely unavailable
        if #preQuestSingle == 1 and not completedQuests[preQuestSingle[1]] then
            ---@type QuestId[]?
            local preQuestSingleExclusives = QuestieDB.QueryQuestSingle(preQuestSingle[1], "exclusiveTo")
            if preQuestSingleExclusives then
                for preQuestSingleExclusivesIndex=1, #preQuestSingleExclusives do
                    if completedQuests[preQuestSingleExclusives[preQuestSingleExclusivesIndex]] then
                        local msg = "Quest " .. questId .. " is unavailable because exclusive quest " .. preQuestSingleExclusives[preQuestSingleExclusivesIndex] .. " is completed"
                        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Exclusive quest completed"), msg, true, DoableStates.EXCLUSIVE_COMPLETED) then
                            return Decided()
                        end
                    elseif activeQuests[preQuestSingleExclusives[preQuestSingleExclusivesIndex]] then
                        local msg = "Quest " .. questId .. " is unavailable because exclusive quest " .. preQuestSingleExclusives[preQuestSingleExclusivesIndex] .. " is in the quest log"
                        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Exclusive quest in quest log"), msg, true, DoableStates.EXCLUSIVE_IN_QUEST_LOG) then
                            return Decided()
                        end
                    end
                end
            end
        end

        local isPreQuestSingleFulfilled = QuestieDB:IsPreQuestSingleFulfilled(preQuestSingle)
        Require("preQuestSingle", preQuestSingle, isPreQuestSingleFulfilled)
        if not isPreQuestSingleFulfilled then
            local msg = "Pre-quest requirement not fulfilled for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Incomplete pre-quest"), msg, true, DoableStates.NO_PREQUESTSINGLE) then
                return Decided()
            end
        end
    end

    -- Check the preQuestGroup field where every required quest has to be complete for a quest to show up
    local preQuestGroup = QuestieDB.QueryQuestSingle(questId, "preQuestGroup")
    if preQuestGroup then
        local isPreQuestGroupFulfilled = QuestieDB:IsPreQuestGroupFulfilled(preQuestGroup)
        Require("preQuestGroup", preQuestGroup, isPreQuestGroupFulfilled)
        if not isPreQuestGroupFulfilled then
            local msg = "Group pre-quest requirement not fulfilled for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Incomplete pre-quest group"), msg, true, DoableStates.NO_PREQUESTGROUP) then
                return Decided()
            end
        end
    end

    -- Check parent quests
    local parentQuest = QuestieDB.QueryQuestSingle(questId, "parentQuest")
    if parentQuest and parentQuest ~= 0 then
        Require("parentQuest", parentQuest, activeQuests[parentQuest])
        if not activeQuests[parentQuest] then
            local msg = "Quest " .. questId .. " has an inactive parent quest: " .. parentQuest
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Inactive parent"), msg, true, DoableStates.PARENT_INACTIVE) then
                return Decided()
            end
        end
    end

    -- Check if it has nextQuestInChain completed or in quest log
    local nextQuestInChain = QuestieDB.GetNextQuestInChain(questId)
    if nextQuestInChain and nextQuestInChain ~= 0 then
        if completedQuests[nextQuestInChain] or (nextQuestInChain ~= ignoredActiveBlocker and activeQuests[nextQuestInChain]) then
            local msg = "Follow up quest " .. nextQuestInChain .. " already completed or in the quest log for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Later quest completed or active"), msg, true, DoableStates.NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED) then
                return Decided()
            end
        end
    end

    -- Check spell requirements
    local requiredSpell = QuestieDB.QueryQuestSingle(questId, "requiredSpell")
    if (requiredSpell) and (requiredSpell ~= 0) then
        local hasSpellorProfSpell = QuestieCompat.IsSpellKnown(math.abs(requiredSpell))
        Require("requiredSpell", requiredSpell, (requiredSpell > 0) == (hasSpellorProfSpell and true or false))
        if (requiredSpell > 0) and (not hasSpellorProfSpell) then -- if requiredSpell is positive, we make the quest unavailable if the player does NOT have the spell
            local msg = "Player does not know spell ID: " .. math.abs(requiredSpell) .. " for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Spell not yet learned"), msg, true, DoableStates.SPELL_MISSING) then
                return Decided()
            end
        elseif (requiredSpell < 0) and (hasSpellorProfSpell) then -- if requiredSpell is negative, we make the quest unavailable if the player DOES have the spell
            local msg = "Player knows spell ID: " .. math.abs(requiredSpell) .. " for quest " .. questId
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Already learned spell"), msg, true, DoableStates.SPELL_KNOWN) then
                return Decided()
            end
        end
    end

    -- Check and see if the Quest requires an achievement before showing as available
    local hasAchievement = _QuestieDB:CheckAchievementRequirements(questId)
    if hasAchievement ~= nil then -- Nil for a quest without an achievement to earn
        Require("achievement", nil, hasAchievement)
    end
    if hasAchievement == false then
        local msg = "Player does not meet achievement requirements for quest " .. questId
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Achievement requirement"), msg, true, DoableStates.MISSING_ACHIEVEMENT) then
            return Decided()
        end
    end

    -- Check if this quest has active breadcrumbs
    local breadcrumbs = QuestieDB.QueryQuestSingle(questId, "breadcrumbs")
    if breadcrumbs then
        for _, breadcrumbId in ipairs(breadcrumbs) do
            if activeQuests[breadcrumbId] then
                if Decide(l10n("Unavailable")..l10n(": ")..l10n("A breadcrumb is active"), "A breadcrumb quest " .. breadcrumbId .." is in the quest log for quest " .. questId, true, DoableStates.BREADCRUMB_ACTIVE) then
                    return Decided()
                end
            end
        end
    end

    -- Daily quest not active (based on ShouldBeHidden)
    if DailyQuests.ShouldBeHidden(questId, completedQuests, activeQuests) then
        if Decide(l10n("Unavailable")..l10n(": ")..l10n("Daily quest not active"), "Daily quest " .. questId .. " is not active", true, DoableStates.INACTIVE_DAILY) then
            return Decided()
        end
    end

    -- Check if this quest is visible if you have a certain quest in log or turned in (slightly different to preQuestSingle)
    local availableStartingWith = QuestieDB.QueryQuestSingle(questId, "availableStartingWith")
    if availableStartingWith and availableStartingWith ~= 0 then
        Require("availableStartingWith", availableStartingWith, completedQuests[availableStartingWith] or activeQuests[availableStartingWith])
        if not completedQuests[availableStartingWith] and not activeQuests[availableStartingWith] then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Enabling quest not active nor turned in"), "Quest " .. questId .. " is not available because " .. availableStartingWith .. " is not active/turned in", true, DoableStates.ENABLING_QUEST_MISSING) then
                return Decided()
            end
        end
    end

    local unavailableQuestsDeterminedByTalking = Questie.db.global.unavailableQuestsDeterminedByTalking[serverName]
    for i, _ in pairs(unavailableQuestsDeterminedByTalking) do
        if i == questId then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Daily quest not active"), "Daily quest " .. questId .. " is not active", true, DoableStates.MISSING_DAILY) then
                return Decided()
            end
        end
    end

    -- Check if this is one of those arena rating quests
    if Expansions.Current == Expansions.Tbc and (questId == 95158 or questId == 95251 or questId == 95252) then
        local hasArenaRating = QuestiePlayer.HasArenaRating(questId)
        Require("arenaRating", nil, hasArenaRating)
        if not hasArenaRating then
            if Decide(l10n("Unavailable")..l10n(": ")..l10n("Missing Arena Rating"), "Missing Arena Rating for quest " .. questId, true, DoableStates.ARENA_RATING) then
                return Decided()
            end
        end
    end

    if decidedState then
        return Decided()
    end
    -- Available quests
    if returnText and returnBrief then
        return l10n("Available"), false, DoableStates.AVAILABLE, requirements
    elseif returnText and not returnBrief then
        return "Quest " .. questId .. " is available", false, DoableStates.AVAILABLE, requirements
    else
        return "", false, DoableStates.AVAILABLE, requirements
    end
end

---@param questId number
---@return number @Complete = 1, Failed = -1, Incomplete = 0
function QuestieDB.IsComplete(questId)
    local questLogEntry = QuestLogCache.questLog_DO_NOT_MODIFY[questId] -- DO NOT MODIFY THE RETURNED TABLE

    if (not questLogEntry) then
        return 0
    end
    if questLogEntry.isComplete then
        return questLogEntry.isComplete
    end
    if questLogEntry.objectives[1] then
        return 0
    end
    -- Only checked last, because it looks up the quest and the player's items
    if (not QuestieQuest:CheckQuestSourceItem(questId, false)) then
        return 0
    end
    return 1
end

---@param self Quest
---@return number @Complete = 1, Failed = -1, Incomplete = 0
local function _IsComplete(self)
    return QuestieDB.IsComplete(self.Id)
end

---@param questLevel number? the level of the quest
---@return boolean @Returns true if the quest should be grey, false otherwise
function QuestieDB.IsTrivial(questLevel)
    if questLevel == nil then
        -- We assume unknown quests are not trivial
        return false
    end

    if questLevel == -1 then
        return false -- Scaling quests are never trivial
    end

    local levelDiff = questLevel - QuestiePlayer.GetPlayerLevel();
    if (levelDiff >= 5) then
        return false -- Red
    elseif (levelDiff >= 3) then
        return false -- Orange
    elseif (levelDiff >= -2) then
        return false -- Yellow
    elseif (-levelDiff <= QuestieCompat.GetQuestGreenRange("player")) then
        return false -- Green
    else
        return true -- Grey
    end
end

---@return number
local _GetIconScale = function()
    return Questie.db.profile.objectScale or 1
end

---@param questId QuestId
---@return Quest|nil @The quest object or nil if the quest is missing
function QuestieDB.GetQuest(questId) -- /dump QuestieDB.GetQuest(867)
    if not questId then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieDB.GetQuest] No questId.")
        return nil
    end
    if _QuestieDB.questCache[questId] then
        return _QuestieDB.questCache[questId];
    end

    local rawdata = QuestieDB.QueryQuest(questId, QuestieDB._questAdapterQueryOrder)

    if (not rawdata) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieDB.GetQuest] rawdata is nil for questID:", questId)
        return nil
    end

    ---@class Quest
    ---@field public Id QuestId
    ---@field public name Name
    ---@field public startedBy StartedBy
    ---@field public finishedBy FinishedBy
    ---@field public requiredLevel Level
    ---@field public questLevel Level
    ---@field public requiredRaces number @bitmask
    ---@field public requiredClasses number @bitmask
    ---@field public objectivesText string[]
    ---@field public triggerEnd { [1]: string, [2]: table<AreaId, CoordPair[]>}
    ---@field public objectives RawObjectives
    ---@field public sourceItemId ItemId
    ---@field public preQuestGroup QuestId[]
    ---@field public preQuestSingle QuestId[]
    ---@field public childQuests QuestId[]
    ---@field public inGroupWith QuestId[]
    ---@field public exclusiveTo QuestId[]
    ---@field public zoneOrSort ZoneOrSort
    ---@field public requiredSkill SkillPair
    ---@field public requiredMinRep ReputationPair
    ---@field public requiredMaxRep ReputationPair
    ---@field public requiredSourceItems ItemId[]
    ---@field public nextQuestInChain number
    ---@field public questFlags number @bitmask: see https://github.com/cmangos/issues/wiki/Quest_template#questflags
    ---@field public specialFlags number @bitmask: 1 = Repeatable, 2 = Needs event, 4 = Monthly reset (req. 1). See https://github.com/cmangos/issues/wiki/Quest_template#specialflags
    ---@field public parentQuest QuestId
    ---@field public reputationReward ReputationPair[]
    ---@field public extraObjectives ExtraObjective[]
    ---@field public requiredMaxLevel Level
    ---@field public isComplete boolean
    ---@field public WasComplete boolean?
    ---@field public Color Color
    ---@field public breacrumbForQuestId number
    ---@field public breacrumbs QuestId[]
    ---@field public availableUntilCompleted QuestId
    ---@field public availableStartingWith QuestId
    ---@field public requiredRanks SkillPair[]
    ---@field public disabledByQuest QuestId
    local QO = {
        Id = questId
    }

    -- General filling of the QuestObjective with all database values
    local questKeys = QuestieDB.questKeys
    for stringKey, intKey in pairs(questKeys) do
        QO[stringKey] = rawdata[intKey]
    end

    local questLevel, requiredLevel = QuestieLib.GetEffectiveQuestLevel(questId)
    QO.level = questLevel
    QO.requiredLevel = requiredLevel

    ---@type StartedBy
    local startedBy = QO.startedBy
    ---@type Starters
    QO.Starts = { -- TODO: Rename to Starters
        NPC = startedBy[1],
        GameObject = startedBy[2],
        Item = startedBy[3],
    }
    QO.isHidden = rawdata.hidden or QuestieCorrections.hiddenQuests[questId]
    QO.Description = QO.objectivesText
    if QO.specialFlags then
        QO.IsRepeatable = bitband(QO.specialFlags, 1) ~= 0
    end

    QO.IsComplete = _IsComplete

    ---@type FinishedBy
    local finishedBy = QO.finishedBy
    ---@type Finisher
    QO.Finisher = {
        NPC = finishedBy[1],
        GameObject = finishedBy[2],
    }

    --- to differentiate from the current quest log info.
    --- Quest objectives generated from DB+Corrections.
    --- Data itself is for example for monster type { Type = "monster", Id = 16518, Text = "Nestlewood Owlkin inoculated" }
    ---@type Objective[]
    QO.ObjectiveData = {}

    ---@type RawObjectives
    local objectives = QO.objectives
    if objectives then
        if objectives[1] then
            for _, creatureObjective in pairs(objectives[1]) do
                if creatureObjective then
                    if creatureObjective[3] == 0 then
                        creatureObjective[3] = nil
                    end
                    ---@type NpcObjective
                    QO.ObjectiveData[#QO.ObjectiveData+1] = {
                        Type = "monster",
                        Id = creatureObjective[1],
                        Text = creatureObjective[2],
                        Icon = creatureObjective[3]
                    }
                end
            end
        end
        if objectives[2] then
            for _, objectObjective in pairs(objectives[2]) do
                if objectObjective then
                    if objectObjective[3] == 0 then
                        objectObjective[3] = nil
                    end
                    ---@type ObjectObjective
                    local objectObjectiveData = {
                        Type = "object",
                        Id = objectObjective[1],
                        Text = objectObjective[2],
                        Icon = objectObjective[3]
                    }
                    if QuestieDB.objectObjectiveFirst[questId] then
                        tinsert(QO.ObjectiveData, 1, objectObjectiveData)
                    else
                        QO.ObjectiveData[#QO.ObjectiveData+1] = objectObjectiveData
                    end
                end
            end
        end
        if objectives[3] then
            for _, itemObjective in pairs(objectives[3]) do
                if itemObjective then
                    if itemObjective[3] == 0 then
                        itemObjective[3] = nil
                    end
                    ---@type ItemObjective
                    local itemObjectiveData = {
                        Type = "item",
                        Id = itemObjective[1],
                        Text = itemObjective[2],
                        Icon = itemObjective[3]
                    }
                    if QuestieDB.itemObjectiveFirst[questId] then
                        tinsert(QO.ObjectiveData, 1, itemObjectiveData)
                    else
                        QO.ObjectiveData[#QO.ObjectiveData+1] = itemObjectiveData
                    end
                end
            end
        end
        if objectives[4] then
            ---@type ReputationObjective
            QO.ObjectiveData[#QO.ObjectiveData+1] = {
                Type = "reputation",
                Id = objectives[4][1],
                RequiredRepValue = objectives[4][2]
            }
        end
        if objectives[5] and type(objectives[5]) == "table" and #objectives[5] > 0 then
            for _, creditObjective in pairs(objectives[5]) do
                if creditObjective[4] == 0 then
                    creditObjective[4] = nil
                end
                ---@type KillObjective
                local killCreditObjective = {
                    Type = "killcredit",
                    IdList = creditObjective[1],
                    RootId = creditObjective[2],
                    Text = creditObjective[3],
                    Icon = creditObjective[4]
                }

                --? There are quest(s) which have the killCredit first so we need to switch them
                -- Place the kill credit objective first
                if QuestieDB.killCreditObjectiveFirst[questId] then
                    tinsert(QO.ObjectiveData, 1, killCreditObjective)
                else
                    QO.ObjectiveData[#QO.ObjectiveData+1] = killCreditObjective
                end
            end
        end
        if objectives[6] then
            for _, spellObjective in pairs(objectives[6]) do
                if spellObjective then
                    ---@type SpellObjective
                    local spellObjectiveData = {
                        Type = "spell",
                        Id = spellObjective[1],
                        Text = spellObjective[2],
                        ItemSourceId = spellObjective[3],
                    }
                    QO.SpellItemId = spellObjective[3]

                    --? There are quest(s) which have the spellObjective first so we need to switch them
                    -- Place the spell objective first
                    if QuestieDB.spellObjectiveFirst[questId] then
                        tinsert(QO.ObjectiveData, 1, spellObjectiveData)
                    else
                        QO.ObjectiveData[#QO.ObjectiveData+1] = spellObjectiveData
                    end
                end
            end
        end
    end

    -- Events are usually added at the end of ObjectiveData, unless corrected below.
    local triggerEnd = QO.triggerEnd
    if triggerEnd then
        ---@type TriggerEndObjective
        local triggerEndObjective = {
            Type = "event",
            Text = triggerEnd[1],
            Coordinates = triggerEnd[2]
        }
        if QuestieDB.eventObjectiveFirst[questId] then
            tinsert(QO.ObjectiveData, 1, triggerEndObjective)
        else
            QO.ObjectiveData[#QO.ObjectiveData+1] = triggerEndObjective
        end
    end

    --- Quest objectives generated from quest log in QuestieQuest.lua -> QuestieQuest:PopulateQuestLogInfo(quest)
    --- Includes also icons drawn to maps, and other stuff.
    ---@type table<ObjectiveIndex, QuestObjective>
    QO.Objectives = {}

    QO.SpecialObjectives = {}

    ---@type ItemId[]
    local requiredSourceItems = QO.requiredSourceItems
    if requiredSourceItems then
        for _, itemId in pairs(requiredSourceItems) do
            if itemId then
                -- TODO: This is not required anymore since we validate the database for this case
                -- Make sure requiredSourceItems aren't already an objective
                local itemObjPresent = false
                if objectives and objectives[3] then
                    for _, itemObjective in pairs(objectives[3]) do
                        if itemObjective then
                            if itemId == itemObjective[1] then
                                itemObjPresent = true
                                break
                            end
                        end
                    end
                end

                -- Make an objective for requiredSourceItem
                if not itemObjPresent then
                    QO.SpecialObjectives[itemId] = {
                        Type = "item",
                        Id = itemId,
                        isSpecial = true,
                        ---@type string @We have to hard-type it here because of the function
                        Description = QuestieDB.QueryItemSingle(itemId, "name")
                    }
                end
            end
        end
    end

    ---@type ExtraObjective[]
    local extraObjectives = QO.extraObjectives
    if extraObjectives then
        -- In list order: each extra objective that describes a row must directly follow the rows described so far
        for index, o in ipairs(extraObjectives) do
            local specialObjective = {
                Icon = o[2],
                Description = o[3],
                RealObjectiveIndex = o[4],
                isSpecial = true,
            }
            if o[1] then -- custom spawn
                specialObjective.spawnList = {{
                    Name = o[3],
                    Spawns = o[1],
                    Icon = o[2],
                    GetIconScale = _GetIconScale,
                    IconScale = _GetIconScale(),
                }}
            end
            if o[5] then -- db ref
                specialObjective.Type = o[5][1][1]
                specialObjective.Id = o[5][1][2]
                local spawnList = {}

                for _, ref in pairs(o[5]) do
                    for k, v in pairs(_QuestieQuest.objectiveSpawnListCallTable[ref[1]](ref[2], specialObjective)) do
                        -- we want to be able to override the icon in the corrections (e.g. Questie.ICON_TYPE_OBJECT on objects instead of Questie.ICON_TYPE_LOOT)
                        v.Icon = o[2]
                        spawnList[k] = v
                    end
                end

                specialObjective.spawnList = spawnList
            end

            local objectiveIndex = o[4]
            if objectiveIndex == #QO.ObjectiveData + 1 then
                -- The database has no data for this quest log row, so the extra objective describes it.
                -- The row then behaves like any other objective: drawn once the quest log shows it,
                -- with Blizzard's wording, and hidden when it is done.
                QO.ObjectiveData[objectiveIndex] = {
                    Type = specialObjective.Type or "event",
                    Id = specialObjective.Id,
                    Text = o[3],
                    Icon = o[2],
                    spawnList = specialObjective.spawnList,
                }
            else
                if objectiveIndex and objectiveIndex > #QO.ObjectiveData then
                    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieDB.GetQuest] Extra objective", index, "of quest", questId,
                        "skips quest log rows: index", objectiveIndex, "after", #QO.ObjectiveData, "described rows")
                end
                QO.SpecialObjectives[index] = specialObjective
            end
        end
    end

    _QuestieDB.questCache[questId] = QO
    return QO
end

---@param quest Quest
---@return table<string, table> @List of creature names with their min-max level and rank
function QuestieDB:GetCreatureLevels(quest)
    if quest and QuestieDB._CreatureLevelCache[quest.Id] then
        return QuestieDB._CreatureLevelCache[quest.Id]
    end
    local creatureLevels = {}

    local function _CollectCreatureLevels(npcIds)
        for _, npcId in pairs(npcIds) do
            local npc = QuestieDB:GetNPC(npcId)
            if npc and not creatureLevels[npc.name] then
                creatureLevels[npc.name] = {npc.minLevel, npc.maxLevel, npc.rank}
            end
        end
    end

    if quest.objectives then
        if quest.objectives[1] then -- Killing creatures
            for _, creatureObjective in pairs(quest.objectives[1]) do
                local npcId = creatureObjective[1]
                _CollectCreatureLevels({npcId})
            end
        end
        if quest.objectives[3] then -- Looting items from creatures
            for _, itemObjective in pairs(quest.objectives[3]) do
                local itemId = itemObjective[1]
                local npcIds = QuestieDB.QueryItemSingle(itemId, "npcDrops")
                if npcIds then
                    _CollectCreatureLevels(npcIds)
                end
            end
        end
        if quest.objectives[5] then -- Killcredit creatures
            for _, killCreditId in pairs(quest.objectives[5]) do
                for i = 1,#killCreditId[1] do
                    local npcId = killCreditId[1][i]
                    _CollectCreatureLevels({npcId})
                end
            end
        end
    end
    if quest.requiredSourceItems then
        for _, itemId in pairs(quest.requiredSourceItems) do
            local npcIds = QuestieDB.QueryItemSingle(itemId, "npcDrops")
            if npcIds then
                _CollectCreatureLevels(npcIds)
            end
        end
    end
    if quest.extraObjectives then
        for _, extraObjectiveId in pairs(quest.extraObjectives) do
            if extraObjectiveId[5] then
                for _, extraObjectiveTarget in pairs(extraObjectiveId[5]) do
                    if extraObjectiveTarget[1] == "monster" then
                        local npcId = extraObjectiveTarget[2]
                        _CollectCreatureLevels({npcId})
                    end
                end
            end
        end
    end
    if quest.Id then
        QuestieDB._CreatureLevelCache[quest.Id] = creatureLevels
    end
    return creatureLevels
end

---@param npcId NpcId
---@return NPC|nil
function QuestieDB:GetNPC(npcId)
    if not npcId then
        return nil
    end
    if _QuestieDB.npcCache[npcId] then
        return _QuestieDB.npcCache[npcId]
    end

    local rawdata = QuestieDB.QueryNPC(npcId, QuestieDB._npcAdapterQueryOrder)
    if (not rawdata) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieDB:GetNPC] rawdata is nil for npcID:", npcId)
        return nil
    end

    local npcKeys = QuestieDB.npcKeys
    local npc = {
        id = npcId,
        type = "monster",
    }
    for stringKey, intKey in pairs(npcKeys) do
        npc[stringKey] = rawdata[intKey]
    end

    local friendlyToFaction = rawdata[npcKeys.friendlyToFaction]
    npc.friendly = QuestieDB.IsFriendlyToPlayer(friendlyToFaction)

    _QuestieDB.npcCache[npcId] = npc
    return npc
end

---@param friendlyToFaction string --The NPC database field friendlyToFaction - so either nil, "A", "H" or "AH"
---@return boolean
function QuestieDB.IsFriendlyToPlayer(friendlyToFaction)
    if (not friendlyToFaction) or friendlyToFaction == "AH" then
        return true
    end

    if friendlyToFaction == "H" then
        return QuestiePlayer.faction == "Horde"
    elseif friendlyToFaction == "A" then
        return QuestiePlayer.faction == "Alliance"
    end

    return false
end

---------------------------------------------------------------------------------------------------
-- Modifications to questDB

local questsRequiringNewbieAchievement = {
    [31316] = true, -- Julia, The Pet Tamer -- Alliance
    [31812] = true, -- Zunta, The Pet Tamer -- Horde
    [32008] = true, -- Audrey Burnhep -- Alliance
    [32009] = true, -- Varzok -- Horde
}

local questsRequiringTamingKalimdorAchievement = {
    [31818] = true, -- Zunta
    [31819] = true, -- Dagra the Fierce
    [31854] = true, -- Analynn
    [31862] = true, -- Zonya the Sadist
    [31871] = true, -- Traitor Gluk
    [31872] = true, -- Merda Stronghoof
    [31904] = true, -- Cassandra Kaboom
    [31905] = true, -- Grazzle the Great
    [31906] = true, -- Kela Grimtotem
    [31907] = true, -- Zoltan
    [31908] = true, -- Elena Flutterfly
}

local questsRequiringTamingEasternKingdomsAchievement = {
    [31693] = true, -- Julia Stevens
    [31780] = true, -- Old MacDonald
    [31781] = true, -- Lindsay
    [31850] = true, -- Eric Davidson
    [31851] = true, -- Bill Buckler
    [31852] = true, -- Steven Lisbane
    [31910] = true, -- David Kosse
    [31911] = true, -- Deiza Plaguehorn
    [31912] = true, -- Kortas Darkhammer
    [31913] = true, -- Everessa
    [31914] = true, -- Durin Darkhammer
}

local questsRequiringTamingOutlandAchievement = {
    [31922] = true, -- Nicki Tinytech
    [31923] = true, -- Ras'an
    [31924] = true, -- Narrok
    [31925] = true, -- Morulu The Elder
    [31926] = true, -- Grand Master Antari
}

local questsRequiringTamingNorthrendAchievement = {
    [31931] = true, -- Beegle Blastfuse
    [31932] = true, -- Nearly Headless Jacob
    [31933] = true, -- Okrut Dragonwaste
    [31934] = true, -- Gutretch
    [31935] = true, -- Grand Master Payne
}

local questsRequiringTamingCataclysmAchievement = {
    [31971] = true, -- Grand Master Obalis
    [31972] = true, -- Brok
    [31973] = true, -- Bordin Steadyfist
    [31974] = true, -- Goz Banefury
}

local questsRequiringTamingPandariaAchievement = {
    [31953] = true, -- Grand Master Hyuna
    [31954] = true, -- Grand Master Mo'ruk
    [31955] = true, -- Grand Master Nishi
    [31956] = true, -- Grand Master Yon
    [31957] = true, -- Grand Master Shu
    [31958] = true, -- Grand Master Aki
    [31991] = true, -- Grand Master Zusshi
    [33222] = true, -- Little Tommy Newcomer
}

local questsRequiringPandarenSpiritTamerAchievement = {
    [32434] = true, -- Burning Pandaren Spirit
    [32439] = true, -- Flowing Pandaren Spirit
    [32440] = true, -- Whispering Pandaren Spirit
    [32441] = true, -- Thundering Pandaren Spirit
}

local questsRequiringFabledPandarenTamerAchievement = {
    [32604] = true, -- Beasts of Fable Book I
    [32868] = true, -- Beasts of Fable Book II
    [32869] = true, -- Beasts of Fable Book III
}

local questsRequiringFriendsOnTheFarmAchievement = {
    [31312] = true, -- The Old Map
}

local questsRequiringAllGrownsUpAchievement = {
    [32863] = true, -- What We've Been Training For
}

-- Quests where the reputation only goes in one direction (ex. Thorium Brotherhood)
QuestieDB.questsOnlyAvailableUntilReputationValue = {
    -- Thorium Brotherhood
    [7736] = true, -- Restoring Fiery Flux Supplies via Kingsblood
    [7737] = true, -- Gaining Acceptance
    [8241] = true, -- Restoring Fiery Flux Supplies via Iron
    [8242] = true, -- Restoring Fiery Flux Supplies via Heavy Leather

    -- Brood of Nozdormu
    [8302] = true, -- The Hand of the Righteous

    -- Argent Dawn
    [9221] = true, -- Superior Armaments of Battle - Friend of the Dawn
    [9222] = true, -- Epic Armaments of Battle - Friend of the Dawn
    [9223] = true, -- Superior Armaments of Battle - Honored Amongst the Dawn
    [9224] = true, -- Epic Armaments of Battle - Honored Amongst the Dawn
    [9225] = true, -- Epic Armaments of Battle - Revered Amongst the Dawn
    [9226] = true, -- Superior Armaments of Battle - Revered Amongst the Dawn
    [28755] = true, -- Annals of the Silver Hand
    [28756] = true, -- Aberrations of Bone

    -- Consortium
    [9882] = true, -- Stealing from Thieves
    [9883] = true, -- More Crystal Fragments
    [9884] = true, -- Membership Benefits
    [9885] = true, -- Membership Benefits
    [9886] = true, -- Membership Benefits
    [9914] = true, -- A Head Full of Ivory
    [9915] = true, -- More Heads Full of Ivory

    -- Cenarion Expedition
    [9784] = true, -- Identify Plant Parts
    --[9802] = true, -- Plants of Zangarmarsh -- TO DO CHECK THIS
    [9875] = true, -- Uncatalogued Species

    -- Sporregar
    --[9739] = true, -- The Sporelings' Plight -- TO DO CHECK THIS
    [9742] = true, -- More Spore Sacs
    --[9743] = true, -- Natural Enemies -- TO DO CHECK THIS
    [9744] = true, -- More Tendrils!
    --[9808] = true, -- Glowcap Mushrooms -- TO DO CHECK THIS
    [9809] = true, -- More Glowcaps

    -- Lower City
    --[10917] = true, -- The Outcast's Plight -- TO DO CHECK THIS
    [10918] = true, -- More Feathers

    -- Order of the Cloud Serpent
    [31784] = true, -- Onyx To Goodness
}

function _QuestieDB:CheckAchievementRequirements(questId)
    -- So far the only Quests that we know of that requires an earned Achievement are the ones offered by:
    -- https://www.wowhead.com/wotlk/npc=35094/crusader-silverdawn
    -- Get Kraken (14108)
    -- The Fate Of The Fallen (14107)
    -- This NPC requires these earned Achievements baseed on a Players home faction:
    -- https://www.wowhead.com/wotlk/achievement=2817/exalted-argent-champion-of-the-alliance
    -- https://www.wowhead.com/wotlk/achievement=2816/exalted-argent-champion-of-the-horde
    if questId == 14101 or questId == 14102 or questId == 14104 or questId == 14105 or questId == 14107 or questId == 14108 then
        if select(13, GetAchievementInfo(2817)) or select(13, GetAchievementInfo(2816)) then
            return true
        end

        return false
    end

    if questsRequiringNewbieAchievement[questId] then
        return select(13, GetAchievementInfo(7433)) -- Newbie
    end

    if questsRequiringTamingKalimdorAchievement[questId] then
        return select(13, GetAchievementInfo(6602)) -- Taming Kalimdor
    end

    if questsRequiringTamingEasternKingdomsAchievement[questId] then
        return select(13, GetAchievementInfo(6603)) -- Taming Eastern Kingdoms
    end

    if questsRequiringTamingOutlandAchievement[questId] then
        return select(13, GetAchievementInfo(6604)) -- Taming Outland
    end

    if questsRequiringTamingNorthrendAchievement[questId] then
        return select(13, GetAchievementInfo(6605)) -- Taming Northrend
    end

    if questsRequiringTamingCataclysmAchievement[questId] then
        return select(13, GetAchievementInfo(7525)) -- Taming Cataclysm
    end

    if questsRequiringTamingPandariaAchievement[questId] then
        return select(13, GetAchievementInfo(6606)) -- Taming Pandaria
    end

    if questsRequiringPandarenSpiritTamerAchievement[questId] then
        return select(13, GetAchievementInfo(7936)) -- Pandaren Spirit Tamer
    end

    if questsRequiringFabledPandarenTamerAchievement[questId] then
        return select(13, GetAchievementInfo(8080)) -- Beasts of Fable
    end

    if questsRequiringFriendsOnTheFarmAchievement[questId] then
        return select(13, GetAchievementInfo(6552)) -- Friends On The Farm
    end

    if questsRequiringAllGrownsUpAchievement[questId] then
        return select(13, GetAchievementInfo(6570)) -- All Growns Up!
    end
end

-- This function is intended for usage with Gossip and Greeting frames, where there's a list of quests but no QuestIDs are
-- obtainable until entering the specific quest dialog.
-- This is a bruteforce method for obtaining a QuestID with no input other than a quest name, and the ID of the questgiver.
-- It compares the name of the quest entry with the names of every quest that questgiver can either start or end.
---@param name string? @The name of the quest entry
---@param questgiverGUID string? @Should be UnitGUID("questnpc")
---@param questStarter boolean @Should be True if this is an available quest, False if this is an "active" quest (quest ender)
---@return number
function QuestieDB.GetQuestIDFromName(name, questgiverGUID, questStarter)
    local questID = 0 -- worst case, we end up returning an ID of 0 if we can't find a match; any function relying on this one should handle 0 cleanly
    if questgiverGUID then
        local questgiverID = tonumber(questgiverGUID:match("-(%d+)-%x+$"), 10)
        local unit_type = strsplit("-", questgiverGUID)
        local questsStarted
        local questsEnded
        if unit_type == "Creature" then -- if questgiver is an NPC
            questsStarted = QuestieDB.QueryNPCSingle(questgiverID, "questStarts")
            questsEnded = QuestieDB.QueryNPCSingle(questgiverID, "questEnds")
        elseif unit_type == "GameObject" then -- if questgiver is an object (it's rare for an object to have a gossip/greeting frame, but Wanted Boards exist; see object 2713)
            questsStarted = QuestieDB.QueryObjectSingle(questgiverID, "questStarts")
            questsEnded = QuestieDB.QueryObjectSingle(questgiverID, "questEnds")
        else
            return questID; -- If the questgiver is not an NPC or object, bail!
        end
        -- iterate through every questEnds entry in our questgiver's DB, and check if each quest name matches this greeting frame entry
        if questStarter == true then
            if questsStarted then
                for _, id in pairs(questsStarted) do
                    if (name == QuestieDB.QueryQuestSingle(id, "name")) and (QuestieDB.IsDoable(id)) then
                        -- the QuestieDB.IsDoable check is important to filter out identically named quests
                        questID = id
                    end
                end
            else
                Questie.Debug(Questie.DEBUG_ELEVATED, "Database mismatch! No entries found that match quest name. Queststarter is: " .. unit_type .. " " .. questgiverID .. ", quest name is: " .. name)
            end
        else
            if questsEnded then
                for _, id in pairs(questsEnded) do
                    if (name == QuestieDB.QueryQuestSingle(id, "name")) and (QuestieDB.IsDoable(id)) and ActiveQuests.Get(id) then
                        questID = id
                    end
                end
            else
                Questie.Debug(Questie.DEBUG_ELEVATED, "Database mismatch! No entries found that match quest name. Questender is: " .. unit_type .. " " .. questgiverID .. ", quest name is: " .. name)
            end
        end
    end
    return questID;
end
