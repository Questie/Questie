---Sorts quests by what the player can do with them, and says why.
---@class JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:CreateModule("JourneyQuestCategories")

---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type JourneyIcon
local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
---@type JourneyPrerequisites
local JourneyPrerequisites = QuestieLoader:ImportModule("JourneyPrerequisites")
---@type JourneyThread
local JourneyThread = QuestieLoader:ImportModule("JourneyThread")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
---@type QuestXP
local QuestXP = QuestieLoader:ImportModule("QuestXP")
---@type utf8
local utf8 = QuestieLoader:ImportModule("utf8")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

-- Trying out the Journey without it: the gray "!" of a quest that misses a requirement
local SHOW_MISSING_REQUIREMENT_ICON = false

---@alias JourneyQuestCategory "log"|"available"|"repeatable"|"later"|"completed"|"unobtainable"|"hidden"|"breadcrumb"

---In display order. Made when asked for, because the UI locale isn't chosen yet when this file loads, and it can change later.
---@return {key: JourneyQuestCategory, title: string}[]
local function _GetCategories()
    return {
        {key = "breadcrumb", title = l10n("Breadcrumb Quests")},
        {key = "log", title = QUEST_LOG}, -- Blizzard's text is translated already
        {key = "available", title = l10n("Available Quests")},
        {key = "repeatable", title = l10n("Repeatable Quests")},
        {key = "later", title = l10n("Missing Requirement")},
        {key = "completed", title = l10n("Completed Quests")},
        {key = "unobtainable", title = l10n("Unobtainable Quests")},
        {key = "hidden", title = l10n("Hidden Quests")},
    }
end

---The category for each reason why a quest can be done, or can't. Others aren't listed at all.
---@type table<string, JourneyQuestCategory>
local CATEGORY_BY_STATE = {
    AVAILABLE = "available", PARENT_ACTIVE = "available", QUEST_LOG = "log", COMPLETED = "completed",
    NO_PREQUESTSINGLE = "later", NO_PREQUESTGROUP = "later", PARENT_INACTIVE = "later", ENABLING_QUEST_MISSING = "later",
    BREADCRUMB_ACTIVE = "later", MISSING_REPUTATION = "later", EXCEED_REPUTATION = "later", PROFESSION_SKILL = "later",
    PROFESSION_RANK = "later", SPELL_MISSING = "later", MISSING_ACHIEVEMENT = "later", LEVEL_TOO_LOW = "later", ARENA_RATING = "later",
    EXCLUSIVE_COMPLETED = "unobtainable", EXCLUSIVE_IN_QUEST_LOG = "unobtainable", NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED = "unobtainable",
    BREADCRUMB_FOLLOWUP = "unobtainable", DISABLING_QUEST_COMPLETED = "unobtainable", DISABLED_BY = "unobtainable",
    MISSING_DAILY = "unobtainable", INACTIVE_DAILY = "unobtainable", EVENT_INACTIVE = "unobtainable",
    PROFESSION_SPECIALIZATION = "unobtainable", PROFESSION_MISSING = "unobtainable", SPELL_KNOWN = "unobtainable",
    LEVEL_TOO_HIGH = "unobtainable",
}

---@type table<number, string>
local stateNames

---@param state number?
---@return string?
local function _GetStateName(state)
    if not stateNames then
        stateNames = {}
        for name, value in pairs(QuestieDB.DoableStates) do
            stateNames[value] = name
        end
    end
    return state and stateNames[state]
end

---Get without the reason. The reason of a quest can name a quest before it, whose category is needed to choose it, so
---choosing with Get would go through the whole chain for every quest, and on forever where a chain goes in circles.
---@param questId QuestId
---@return JourneyQuestCategory? category Nil for a quest that isn't listed at all
---@return string? text What QuestieDB says about it
---@return string? stateName
local function _GetCategory(questId)
    local text, _, state = QuestieDB.IsDoableVerbose(questId, true, true)
    local name = _GetStateName(state)
    local category = CATEGORY_BY_STATE[name]

    if name == "PARENT_ACTIVE" then
        for _, id in pairs(QuestieDB.QueryQuestSingle(questId, "exclusiveTo") or {}) do
            if ActiveQuests.Get(id) or Questie.db.char.complete[id] then
                return "unobtainable", nil, name
            end
        end
        -- QuestieDB doesn't check the pre-quests of a child quest whose parent is active. The map does (AvailableQuests).
        local single = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
        local group = QuestieDB.QueryQuestSingle(questId, "preQuestGroup")
        if single and not QuestieDB:IsPreQuestSingleFulfilled(single) then
            name, category = "NO_PREQUESTSINGLE", "later"
        elseif not single and group and not QuestieDB:IsPreQuestGroupFulfilled(group) then
            name, category = "NO_PREQUESTGROUP", "later"
        end
    elseif name == "EXCEED_REPUTATION" and QuestieDB.questsOnlyAvailableUntilReputationValue[questId] then
        category = "unobtainable"
    elseif name == "PARENT_INACTIVE" and Questie.db.char.complete[QuestieDB.QueryQuestSingle(questId, "parentQuest")] then
        category = "unobtainable"
    end
    if category == "available" and QuestieDB.IsRepeatable(questId) then
        category = "repeatable"
    end
    return category, text, name
end

---Of the quests of which one has to be finished, the one that leads to the quest: the one the player completed, or else one
---the player can still do, or else the first one. The list and the chain of the details go by it, so they name the same.
---@param questIds QuestId[] Like those of JourneyPrerequisites.GetOneOf
---@return QuestId?
function JourneyQuestCategories.ChoosePrerequisite(questIds)
    local doable
    for _, id in ipairs(questIds) do
        if Questie.db.char.complete[id] then
            return id
        end
        if not doable then
            local category = _GetCategory(id)
            doable = category and category ~= "unobtainable" and id or nil
        end
    end
    return doable or questIds[1]
end

---The quest that has to be finished before this one.
---@param questId QuestId
---@return QuestId?
function JourneyQuestCategories.GetMissingQuest(questId)
    local group = QuestieDB.QueryQuestSingle(questId, "preQuestGroup")
    for _, id in pairs(group or {}) do
        -- QuestieDB counts a quest as done too when one of its exclusive quests was done instead
        if not QuestieDB:IsPreQuestGroupFulfilled({id}) then
            return math.abs(id)
        end
    end
    return JourneyQuestCategories.ChoosePrerequisite(JourneyPrerequisites.GetOneOf(questId))
end

---@param questId QuestId
---@return JourneyQuestCategory? category Nil for a quest that isn't listed at all
---@return string? reason
---@return string? stateName
function JourneyQuestCategories.Get(questId)
    local category, text, name = _GetCategory(questId)
    local reason
    if category == "later" or category == "unobtainable" then
        local prefix = l10n("Unavailable") .. l10n(": ")
        reason = text and text:sub(1, #prefix) == prefix and text:sub(#prefix + 1) or text
        if name == "NO_PREQUESTSINGLE" or name == "NO_PREQUESTGROUP" then
            local missing = JourneyQuestCategories.GetMissingQuest(questId)
            reason = missing and l10n("after %s", QuestieDB.QueryQuestSingle(missing, "name") or missing) or reason
        elseif name == "LEVEL_TOO_LOW" then
            reason = l10n("Level %s", QuestieDB.QueryQuestSingle(questId, "requiredLevel"))
        end
    end
    return category, reason, name
end

---@alias JourneyQuestLogState "ready"|"failed"|"active"

---How far a quest in the log is: ready to be turned in, failed, or still to be done.
---@param questId QuestId
---@return JourneyQuestLogState
function JourneyQuestCategories.GetLogState(questId)
    local isComplete = QuestieDB.IsComplete(questId)
    if isComplete == 1 then
        return "ready"
    elseif isComplete == -1 then
        return "failed"
    end
    return "active"
end

---How far a quest in the log is, added up over all its objectives.
---@param questId QuestId
---@return string? text
function JourneyQuestCategories.GetProgress(questId)
    local quest = QuestieDB.GetQuest(questId)
    local objectives = quest and quest.Objectives or {}
    local state = JourneyQuestCategories.GetLogState(questId)
    if state == "ready" then
        return Questie:Colorize(l10n("Complete"):lower(), "green") -- Like Ready to turn-in in the details
    elseif state == "failed" then
        return Questie:Colorize(l10n("Failed"):lower(), "red")
    end
    local collected, needed = 0, 0
    for _, objective in pairs(objectives) do
        collected = collected + (objective.Collected or 0)
        needed = needed + (objective.Needed or 0)
    end
    return needed > 0 and collected .. "/" .. needed or nil
end

---@param timestamp number
---@return string
function JourneyQuestCategories.GetShortDate(timestamp)
    local month = CALENDAR_FULLDATE_MONTH_NAMES[tonumber(date("%m", timestamp))]
    -- Three characters, not bytes: those of Russian, Korean and Chinese take several bytes each
    return utf8.sub(month or "", 1, 3) .. " " .. tonumber(date("%d", timestamp))
end

---@return table<QuestId, number> timestamps When the quests were completed last, as far as the journey knows
local function _GetCompletionTimes()
    local timestamps = {}
    for _, entry in ipairs(Questie.db.char.journey) do
        if entry.SubType == "Complete" then
            timestamps[entry.Quest] = entry.Timestamp
        end
    end
    return timestamps
end

---@param questId QuestId
---@param category JourneyQuestCategory
---@param reason string?
---@param completionTimes table<QuestId, number>
---@return string? note
local function _GetNote(questId, category, reason, completionTimes)
    if category == "log" then
        return JourneyQuestCategories.GetProgress(questId)
    elseif category == "completed" then
        return completionTimes[questId] and JourneyQuestCategories.GetShortDate(completionTimes[questId])
    elseif category == "available" or category == "repeatable" then
        local xp = QuestXP:GetQuestLogRewardXP(questId, Questie.db.profile.showQuestXpAtMaxLevel)
        return xp and xp > 0 and l10n("%s xp", BreakUpLargeNumbers(xp)) or nil
    end
    return reason
end

---Some quests are handed in without being accepted, so they are never in the quest log.
---@param questId QuestId
---@return boolean
local function _IsTurnInOnly(questId)
    local objectivesText = QuestieDB.QueryQuestSingle(questId, "objectivesText")
    return not objectivesText or #objectivesText == 0 -- QuestieDB has none for those
end

---The kind of a quest, in the order the map uses too (QuestieLib.GetQuestIcon).
---@param questId QuestId
---@return string name Of its icon in Questie.icons
local function _GetKind(questId)
    if Questie.IsSoD and QuestieDB.IsSoDRuneQuest(questId) then
        return "sod_rune"
    elseif QuestieDB.IsActiveEventQuest(questId) then
        return "eventquest"
    elseif QuestieDB.IsPvPQuest(questId) then
        return "pvpquest"
    elseif QuestieDB.IsDungeonQuest(questId) then
        return "dungeonquest"
    elseif QuestieDB.IsRepeatable(questId) then
        return _IsTurnInOnly(questId) and "repeatable_complete" or "repeatable"
    end
    return "available"
end

---@param questId QuestId
---@return string|JourneyIcon.DarkIcon icon Darker for a low-level quest
function JourneyQuestCategories.GetKindIcon(questId)
    local kind = _GetKind(questId)
    local isLowLevel = QuestieDB.IsTrivial(QuestieLib.GetEffectiveQuestLevel(questId))
    return isLowLevel and JourneyIcon.GetLowLevel(kind) or Questie.icons[kind]
end

---@param questId QuestId
---@return string icon For where it starts, also bright for a low-level quest
function JourneyQuestCategories.GetStartIcon(questId)
    return Questie.icons[_GetKind(questId)]
end

---The same as for its turn-in on the map (QuestFinisher).
---@param questId QuestId One that is complete
---@return string icon
function JourneyQuestCategories.GetCompleteIcon(questId)
    if QuestieEvent.IsEventQuest(questId) then
        return Questie.icons["eventquest_complete"]
    elseif QuestieDB.IsPvPQuest(questId) then
        return Questie.icons["pvpquest_complete"]
    elseif QuestieDB.IsDungeonQuest(questId) then
        return Questie.icons["dungeonquest_complete"]
    elseif QuestieDB.IsRepeatable(questId) then
        return Questie.icons["repeatable_complete"]
    end
    return Questie.icons["complete"]
end

---@param questId QuestId
---@param category JourneyQuestCategory
---@return JourneyIcon.Icon?
function JourneyQuestCategories.GetIcon(questId, category)
    if Questie.db.char.hidden[questId] then
        return JourneyIcon.HIDDEN
    elseif category == "available" or category == "repeatable" then
        return JourneyQuestCategories.GetKindIcon(questId)
    elseif category == "later" then
        if _GetKind(questId) ~= "available" then
            return JourneyQuestCategories.GetKindIcon(questId)
        end
        return SHOW_MISSING_REQUIREMENT_ICON and Questie.icons["available_gray"] or nil
    elseif category == "log" then
        local state = JourneyQuestCategories.GetLogState(questId)
        if state == "ready" then
            return JourneyQuestCategories.GetCompleteIcon(questId)
        elseif state == "failed" then
            return Questie.icons["cross"]
        end
        return Questie.icons["incomplete"]
    elseif category == "completed" then
        return Questie.icons["checkmark"]
    elseif category == "unobtainable" then
        return Questie.icons["cross"]
    end
end

---What can be done with a quest, as the top of its details and its tooltip say it.
---@param questId QuestId
---@return string text With an icon in front
function JourneyQuestCategories.GetStatus(questId)
    local category, reason, stateName = JourneyQuestCategories.Get(questId)
    if category == "log" then
        local state = JourneyQuestCategories.GetLogState(questId)
        if state == "ready" then
            return JourneyIcon.GetMarkup(JourneyQuestCategories.GetCompleteIcon(questId)) .. Questie:Colorize(QUEST_WATCH_QUEST_READY, "green")
        elseif state == "failed" then
            return JourneyIcon.GetMarkup(Questie.icons["cross"]) .. Questie:Colorize(l10n("Failed"), "red")
        end
        return Questie:Colorize(QUEST_TOOLTIP_ACTIVE, "lightBlue") -- Like the timers of quests in the tracker
    elseif category == "available" or category == "repeatable" then
        return JourneyIcon.GetMarkup(JourneyQuestCategories.GetKindIcon(questId)) .. Questie:Colorize(l10n("Available"), "gold") -- Like the headings
    elseif category == "completed" then
        return JourneyIcon.GetMarkup(Questie.icons["checkmark"]) .. l10n("Completed")
    elseif category == "later" then
        if stateName == "NO_PREQUESTSINGLE" then
            reason = l10n("Incomplete pre-quest")
        elseif stateName == "NO_PREQUESTGROUP" then
            reason = l10n("Incomplete pre-quest group")
        elseif stateName == "LEVEL_TOO_LOW" then
            reason = ITEM_MIN_LEVEL:format(QuestieDB.QueryQuestSingle(questId, "requiredLevel"))
        end
        return JourneyIcon.GetMarkup(Questie.icons["cross"]) .. Questie:Colorize(l10n("Unavailable") .. l10n(": "), "red") .. (reason or "")
    elseif category == "unobtainable" then
        return JourneyIcon.GetMarkup(Questie.icons["cross"]) .. Questie:Colorize(l10n("Unavailable") .. l10n(": "), "red")
            .. (reason or l10n("Exclusive quest completed"))
    end
    return JourneyIcon.GetMarkup(Questie.icons["cross"]) .. (QuestieDB.IsDoableVerbose(questId, true, true) or "")
end

---@param questId QuestId
---@return boolean
function JourneyQuestCategories.IsListed(questId)
    local hidden = QuestieCorrections.hiddenQuests[questId]
    return QuestieDB.QuestPointers[questId] ~= nil
        and (not hidden or hidden == QuestieQuestBlacklist.HIDE_ON_MAP or QuestieEvent.IsEventQuest(questId))
end

---What the player can do with a quest, and what its entry in the list says at the right edge.
---@param questId QuestId
---@param completionTimes table<QuestId, number>
---@return JourneyQuestCategory? category Nil for a quest that isn't listed at all
---@return string? note
local function _Categorize(questId, completionTimes)
    if not JourneyQuestCategories.IsListed(questId) then
        return nil
    end
    local category, reason = JourneyQuestCategories.Get(questId)
    return category, category and _GetNote(questId, category, reason, completionTimes) or nil
end

---@class JourneyQuestCategories.Entry
---@field questId QuestId
---@field category JourneyQuestCategory
---@field note string? What the list says at the right edge

---A few quests, like those of an NPC, in the order of the list: by category, and by level in each. Those the list leaves out are
---left out. It doesn't yield, so it isn't for many.
---@param questIds QuestId[]
---@return JourneyQuestCategories.Entry[]
function JourneyQuestCategories.Arrange(questIds)
    local completionTimes = _GetCompletionTimes()
    local questIdSet = {}
    for _, questId in ipairs(questIds) do questIdSet[questId] = true end

    local entriesByCategory = {}
    for _, levelAndQuest in ipairs(QuestieLib:SortQuestIDsByLevel(questIdSet, false)) do
        local questId = levelAndQuest[2]
        local category, note = _Categorize(questId, completionTimes)
        if category then
            entriesByCategory[category] = entriesByCategory[category] or {}
            table.insert(entriesByCategory[category], {questId = questId, category = category, note = note})
        end
    end

    local entries = {}
    for _, category in ipairs(_GetCategories()) do
        for _, entry in ipairs(entriesByCategory[category.key] or {}) do table.insert(entries, entry) end
    end
    return entries
end

-- The quests that can be done once, done or not yet: what "of how many" counts
local COUNTED = {log = true, available = true, later = true, completed = true}

---Whether a quest counts towards how many quests there are, and how many of them are completed. A repeatable quest never does,
---whatever its category: it can't be done for good, and a daily one would move between completed and available every day.
---@param questId QuestId
---@param category JourneyQuestCategory
---@return boolean
function JourneyQuestCategories.IsCounted(questId, category)
    return COUNTED[category] == true and not QuestieDB.IsRepeatable(questId)
end

---@param questId QuestId
---@return boolean
local function _IsBreadcrumbForPlayer(questId)
    local breadcrumbFor = QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId")
    return breadcrumbFor ~= nil and breadcrumbFor ~= 0
        and QuestiePlayer.HasRequiredRace(QuestieDB.QueryQuestSingle(questId, "requiredRaces"))
        and QuestiePlayer.HasRequiredClass(QuestieDB.QueryQuestSingle(questId, "requiredClasses"))
end

---Yields, so it runs in a thread.
---@async
---@param questIds table<QuestId, any>
---@return JourneyTreeNode[] nodes The categories with their quests
---@return number completed Of those that are counted, so never more than the total
---@return number total Of those that can be done once
function JourneyQuestCategories.Collect(questIds)
    local completionTimes = _GetCompletionTimes()
    local nodes, nodesByKey = {}, {}
    for index, category in ipairs(_GetCategories()) do
        nodes[index] = {value = category.key, text = category.title, children = {}}
        nodesByKey[category.key] = nodes[index]
    end

    local completed, total = 0, 0
    for _, levelAndQuest in ipairs(QuestieLib:SortQuestIDsByLevel(questIds, false, JourneyThread.YieldIfNeeded)) do
        JourneyThread.YieldIfNeeded()
        local questId = levelAndQuest[2]
        local category, note = _Categorize(questId, completionTimes)
        if category then
            local node = {
                value = questId,
                text = QuestieLib:GetColoredQuestName(questId, Questie.db.profile.enableTooltipsQuestLevel, false, Questie.db.profile.showQuestIDs.journey),
                note = note,
                icon = JourneyQuestCategories.GetIcon(questId, category),
            }
            table.insert(nodesByKey[category].children, node)
            if Questie.db.char.hidden[questId] then
                table.insert(nodesByKey.hidden.children, node)
            end
            if _IsBreadcrumbForPlayer(questId) then
                table.insert(nodesByKey.breadcrumb.children, node)
            end
            if JourneyQuestCategories.IsCounted(questId, category) then
                total = total + 1
                completed = completed + (category == "completed" and 1 or 0)
            end
        end
    end

    for _, node in ipairs(nodes) do
        node.note = tostring(#node.children)
    end
    return nodes, completed, total
end

return JourneyQuestCategories
