---@class UnavailableQuests
local UnavailableQuests = QuestieLoader:CreateModule("UnavailableQuests")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type QuestStartItems
local QuestStartItems = QuestieLoader:ImportModule("QuestStartItems")

---Why a quest can't be accepted yet. Only reasons the player can still overcome are represented: a quest blocked for
---good (race, class, exclusive quest done, ...) has no reason and stays hidden.
---@class UnavailableReason
---@field kind "level"|"preQuest"|"startItem"|"hiddenStart"
---@field requiredLevel Level? @kind "level": the level the quest needs
---@field questIds QuestId[]? @kind "preQuest": the missing pre-quests that the player can do now
---@field items {[1]: ItemId, [2]: number}[]? @kind "startItem": the {itemId, count} the player lacks

---@param questId QuestId
---@return {[1]: ItemId, [2]: number}[]? missingItems @The start items the player carries too few of, nil if none
function UnavailableQuests.GetMissingStartItems(questId)
    local startItems = QuestStartItems.startItems[questId]
    if not startItems then
        return nil
    end

    local missing
    for i = 1, #startItems do
        local itemId, count = startItems[i][1], startItems[i][2]
        if QuestieCompat.GetItemCount(itemId) < count then
            missing = missing or {}
            missing[#missing + 1] = startItems[i]
        end
    end
    return missing
end

---Whether a quest that is doable apart from its level is close enough to the player's level to be shown greyed.
---@param questId QuestId
---@param playerLevel Level
---@param minLevel Level @The lowest quest level the "Which available quests should be displayed" setting shows
---@return UnavailableReason?
function UnavailableQuests.GetLevelReason(questId, playerLevel, minLevel)
    local level, requiredLevel, requiredMaxLevel = QuestieLib.GetEffectiveQuestLevel(questId, playerLevel)
    if requiredLevel == 0 then
        requiredLevel = level
    end

    if requiredLevel <= playerLevel or level < minLevel then
        return nil
    end
    if (requiredMaxLevel or 0) ~= 0 and playerLevel > requiredMaxLevel then
        return nil
    end
    -- Only quests within the player's green range: every higher quest of a zone would flood the map
    if requiredLevel > playerLevel + QuestieCompat.GetQuestGreenRange("player") then
        return nil
    end

    return {kind = "level", requiredLevel = requiredLevel}
end

---@param preQuestId QuestId
---@param completedQuests table<QuestId, boolean>
---@return boolean
local function _IsPreQuestGroupEntryDone(preQuestId, completedQuests)
    if preQuestId < 0 then
        -- Negative entries skip the exclusiveTo check, like QuestieDB:IsPreQuestGroupFulfilled
        return completedQuests[-preQuestId] and true or false
    end
    if completedQuests[preQuestId] then
        return true
    end
    for _, exclusiveId in ipairs(QuestieDB.QueryQuestSingle(preQuestId, "exclusiveTo") or {}) do
        if completedQuests[exclusiveId] then
            return true
        end
    end
    return false
end

---Finds a quest the player can do now that fulfils a pre-quest group entry. A positive entry is also fulfilled by a quest
---of its exclusiveTo list, like QuestieDB:IsPreQuestGroupFulfilled; a negative entry only by its own quest.
---@param preQuestId QuestId
---@param isReachable fun(questId: QuestId): boolean
---@return QuestId?
local function _GetReachableGroupEntry(preQuestId, isReachable)
    if preQuestId < 0 then
        return isReachable(-preQuestId) and -preQuestId or nil
    end
    if isReachable(preQuestId) then
        return preQuestId
    end
    for _, exclusiveId in ipairs(QuestieDB.QueryQuestSingle(preQuestId, "exclusiveTo") or {}) do
        if isReachable(exclusiveId) then
            return exclusiveId
        end
    end
    return nil
end

---Runs QuestieDB.IsDoable as if the given quests were completed, so only blocks other than those pre-quests remain.
---The completed quests are read through Questie.db.char.complete, which a proxy stands in for during the call.
---@param questId QuestId
---@param assumedCompleted QuestId[]
---@return boolean
local function _IsDoableAssumingCompleted(questId, assumedCompleted)
    local char = Questie.db.char
    local realCompleted = char.complete
    local proxy = setmetatable({}, {__index = realCompleted})
    for i = 1, #assumedCompleted do
        proxy[assumedCompleted[i]] = true
    end

    char.complete = proxy
    local success, isDoable = pcall(QuestieDB.IsDoable, questId)
    char.complete = realCompleted

    return success and isDoable
end

---Whether a quest is blocked only by pre-quests the player can do right now: the next step of a chain greys, not the
---whole chain behind it.
---@param questId QuestId
---@param isReachable fun(questId: QuestId): boolean @True for quests that are available or in the quest log
---@return UnavailableReason?
function UnavailableQuests.GetPreQuestReason(questId, isReachable)
    local completedQuests = Questie.db.char.complete
    local missing = {}

    local preQuestSingle = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
    if preQuestSingle and next(preQuestSingle) then
        if QuestieDB:IsPreQuestSingleFulfilled(preQuestSingle) then
            return nil
        end
        -- One of them is enough, so only those the player can do now matter
        for _, preQuestId in ipairs(preQuestSingle) do
            if isReachable(preQuestId) then
                missing[#missing + 1] = preQuestId
            end
        end
    else
        local preQuestGroup = QuestieDB.QueryQuestSingle(questId, "preQuestGroup")
        if (not preQuestGroup) or (not next(preQuestGroup)) then
            return nil
        end
        for _, preQuestId in ipairs(preQuestGroup) do
            if not _IsPreQuestGroupEntryDone(preQuestId, completedQuests) then
                local id = _GetReachableGroupEntry(preQuestId, isReachable)
                if not id then
                    -- All of them are needed, so one out of reach keeps the quest out of reach
                    return nil
                end
                missing[#missing + 1] = id
            end
        end
    end

    if #missing == 0 then
        return nil
    end
    if not _IsDoableAssumingCompleted(questId, missing) then
        return nil
    end

    return {kind = "preQuest", questIds = missing}
end
