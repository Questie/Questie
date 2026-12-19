---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class BreadcrumbQuests
local BreadcrumbQuests = QuestieLoader:CreateModule("BreadcrumbQuests")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestieAnnounce
local QuestieAnnounce = QuestieLoader:ImportModule("QuestieAnnounce")
---@type QuestieLink
local QuestieLink = QuestieLoader:ImportModule("QuestieLink")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")

local BREADCRUMB_LINK = "breadcrumbForQuestId"
local ACCEPTANCE_LOCK = "exclusiveTo"
local REWARD_LOCK = "availableUntilCompleted"
local linkIndexes = {}
local warmingLinks, warmupRequested

-- These optional leads are represented only as nextQuestInChain in older
-- providers. Ordinary next links also describe required steps and alternatives.
local WRATH_OPTIONAL_LEADS = {
    [11313] = {11302, 11312}, -- Spirits of the Ice
    [11999] = {11996}, -- Rifle the Bodies
    [12044] = {12469},
    [12503] = {12795},
    [13036] = {13226, 13227}, -- Judgment Day Comes!, Alliance and Horde
}
local CATA_MOP_OPTIONAL_LEADS = {[26842] = {26176}, [24684] = {24632}}
local OPTIONAL_CRUSADE_LEAD = {12542}
-- Other parent/child links can be scripted objectives, repeatables, or route choices.
local OPTIONAL_ACTIVE_CHILDREN = {[533] = 535, [11789] = 11920}

-- Finishing the selector opens the alternate record of the same quest. These
-- are verified replacements, not inferred from names or any shared follow-up.
local SELECTED_QUEST_VARIANTS = {
    [9977] = {[12932] = 12954}, -- Yggdras!
    [8745] = {[11595] = 11597, [11596] = 11597}, -- The Defense of Warsong Hold
    [10212] = {[11585] = 11586}, -- Hellscream's Vigil
    [26726] = {[28174] = 28416}, -- Burning Vengeance
    [29907] = {[31076] = 31129}, -- Fate of the Stormstouts
    [25951] = {[29611] = 29612}, -- The Art of War
    [31441] = {[31087] = 31679}, -- Extending Our Coverage
}

-- The route was chosen by completing the preceding quest, before this
-- follow-up could be accepted. Verify that both versions rejoin the same step.
local VARIANT_HANDOFFS = {
    [7784] = {[11596] = {selector = 7783, alternate = 11595, continuation = 11598}},
}

local function _RequiresPredecessor(questId, predecessor)
    local single = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
    if single then
        return #single == 1 and single[1] == predecessor
    end
    for _, id in ipairs(QuestieDB.QueryQuestSingle(questId, "preQuestGroup") or {}) do
        if math.abs(id) == predecessor then return true end
    end
    return false
end

local function _SelectsVariant(selector, blockedId)
    local variants = SELECTED_QUEST_VARIANTS[selector]
    local alternate = variants and variants[blockedId]
    if alternate and QuestieDB.QuestPointers[alternate] and _RequiresPredecessor(alternate, selector) then
        for _, id in ipairs(QuestieDB.QueryQuestSingle(alternate, "exclusiveTo") or {}) do
            if id == blockedId then return true end
        end
    end
    return false
end

local function _KeepsHandoffVariant(questId, blockedId, completed)
    local handoffs = VARIANT_HANDOFFS[questId]
    local handoff = handoffs and handoffs[blockedId]
    if not handoff or not completed[handoff.selector] then return false end
    local alternate, continuation = handoff.alternate, handoff.continuation
    if not QuestieDB.QuestPointers[alternate] or not QuestieDB.QuestPointers[continuation]
        or not _RequiresPredecessor(questId, handoff.selector) or not _RequiresPredecessor(alternate, handoff.selector)
        or QuestieDB.QueryQuestSingle(alternate, "nextQuestInChain") ~= continuation
        or QuestieDB.QueryQuestSingle(blockedId, "nextQuestInChain") ~= continuation then
        return false
    end
    local hasAlternate, hasOriginal
    for _, id in ipairs(QuestieDB.QueryQuestSingle(continuation, "preQuestSingle") or {}) do
        hasAlternate = hasAlternate or id == alternate
        hasOriginal = hasOriginal or id == blockedId
    end
    return hasAlternate and hasOriginal
end

function BreadcrumbQuests.GetOptionalActiveChild(questId)
    local child = OPTIONAL_ACTIVE_CHILDREN[questId]
    if child and QuestieDB.QuestPointers[child] and QuestieDB.QueryQuestSingle(child, "parentQuest") == questId then
        return child
    end
end

local function _GetLegacyOptionalLeads(questId)
    if Expansions.Current == Expansions.Wotlk then
        return WRATH_OPTIONAL_LEADS[questId] or (questId == 12545 and OPTIONAL_CRUSADE_LEAD)
    elseif Expansions.Current == Expansions.Cata or Expansions.Current == Expansions.MoP then
        return CATA_MOP_OPTIONAL_LEADS[questId] or (questId == 12545 and OPTIONAL_CRUSADE_LEAD)
    end
end

local function _AbandonQuest(questId)
    local questLogIndex = QuestieCompat.GetQuestLogIndexByID(questId)
    if questLogIndex and questLogIndex > 0 then
        QuestieCompat.SelectQuestLogEntry(questLogIndex)
        QuestieCompat.SetAbandonQuest()
        QuestieCompat.AbandonQuest()
        return true
    end
    return false
end

--- Abandons the given quest and prints a message explaining what accepting it would make unavailable.
---@param questId number
---@param breadcrumbQuestId number
---@return boolean @Whether the quest was abandoned
function BreadcrumbQuests.AbandonQuest(questId, breadcrumbQuestId)
    if not _AbandonQuest(questId) then
        return false
    end
    local questLink = QuestieLink:GetQuestHyperLink(questId)
    local breadcrumbLink = QuestieLink:GetQuestHyperLink(breadcrumbQuestId)
    Questie:Print(l10n("Automatically abandoned quest %s because accepting it would make %s unavailable.", questLink or "no quest name", breadcrumbLink or "no quest name"))
    return true
end

local function _ReplaceLinks(index, field, id, exists)
    local oldTargets = index.bySource[id]
    if oldTargets then
        for _, target in ipairs(oldTargets) do
            local entries = index.byTarget[target]
            entries[id] = nil
            if not next(entries) then index.byTarget[target] = nil end
        end
    end
    index.bySource[id] = nil
    if not exists then return end
    local value = QuestieDB.QueryQuestSingle(id, field)
    if not value or value == 0 then return end
    local targets = type(value) == "table" and value or {value}
    local recorded
    for _, target in ipairs(targets) do
        if target > 0 and target ~= id then
            local entries = index.byTarget[target]
            if not entries then
                entries = {}
                index.byTarget[target] = entries
            end
            if not entries[id] then
                entries[id] = true
                recorded = recorded or {}
                recorded[#recorded + 1] = target
            end
        end
    end
    index.bySource[id] = recorded
end

local function _IndexLinkFields(fields, yieldIfNeeded)
    local pointers
    repeat
        pointers = QuestieDB.QuestPointers
        local building = {}
        for _, field in ipairs(fields) do
            local index = linkIndexes[field]
            if not index or index.pointers ~= pointers then
                building[field] = {pointers = pointers, bySource = {}, byTarget = {}}
            end
        end
        if not next(building) then return end
        for id in pairs(pointers or {}) do
            for field, index in pairs(building) do _ReplaceLinks(index, field, id, true) end
            if yieldIfNeeded then yieldIfNeeded() end
            if QuestieDB.QuestPointers ~= pointers then break end
        end
        -- Publish a complete snapshot. A correction may replace the pointer
        -- table during a yield, so retry against the new composed rows.
        if QuestieDB.QuestPointers == pointers then
            for field, index in pairs(building) do linkIndexes[field] = index end
        end
    until QuestieDB.QuestPointers == pointers
end

---Refresh only rows affected by a policy correction once an index is warm.
function BreadcrumbQuests.RefreshLinkIndexes(previousPointers, changedIds)
    local pointers = QuestieDB.QuestPointers
    for field, index in pairs(linkIndexes) do
        if index.pointers == previousPointers then
            for id in pairs(changedIds) do _ReplaceLinks(index, field, id, pointers[id]) end
            index.pointers = pointers
        end
    end
end

---@async
function BreadcrumbQuests.WarmLinkIndexes(yieldIfNeeded)
    local profile = Questie.db.profile
    local protect = profile.autoAccept and profile.autoAccept.abandonBreadcrumbFollowup
    if not protect and not profile.questAnnounceIncompleteBreadcrumb then return end
    local fields = protect and {BREADCRUMB_LINK, ACCEPTANCE_LOCK, REWARD_LOCK} or {BREADCRUMB_LINK}
    _IndexLinkFields(fields, yieldIfNeeded or ThreadLib.CreateFrameBudget(0.003).YieldIfSpent)
end

function BreadcrumbQuests.ScheduleLinkIndexWarmup()
    if not Questie.started then return end
    warmupRequested = true
    if warmingLinks then return end
    warmingLinks = true
    local function Finished()
        warmingLinks = nil
        if warmupRequested then BreadcrumbQuests.ScheduleLinkIndexWarmup() end
    end
    ThreadLib.Thread(function()
        repeat
            warmupRequested = false
            BreadcrumbQuests.WarmLinkIndexes()
        until not warmupRequested
    end, 0, "Quest protection index failed", Finished, Finished, "QuestProtectionLinks")
end

local function _GetReverseLinks(field, id, requireComplete)
    local index = linkIndexes[field]
    if not index or index.pointers ~= QuestieDB.QuestPointers then
        -- An announcement can fall back to explicit links during a rebuild.
        -- Protection needs the full index if the player interacts immediately
        -- after enabling it and beats the yielded warmup.
        if not requireComplete then
            BreadcrumbQuests.ScheduleLinkIndexWarmup()
            return
        end
        _IndexLinkFields({field})
        index = linkIndexes[field]
    end
    return index.byTarget[id]
end

function BreadcrumbQuests.GetRewardLocks(id)
    return _GetReverseLinks(REWARD_LOCK, id, true)
end

function BreadcrumbQuests.GetChoiceShape(questIds)
    if #questIds < 2 then return "independent" end
    local exclusions, pairsWithChoice = {}, 0
    for _, id in ipairs(questIds) do
        local blockedBy = {}
        for _, other in ipairs(QuestieDB.QueryQuestSingle(id, "exclusiveTo") or {}) do blockedBy[other] = true end
        exclusions[id] = blockedBy
    end
    for index, id in ipairs(questIds) do
        for otherIndex = index + 1, #questIds do
            local other = questIds[otherIndex]
            if exclusions[id][other] and exclusions[other][id] then pairsWithChoice = pairsWithChoice + 1 end
        end
    end
    if pairsWithChoice == 0 then return "independent" end
    if pairsWithChoice == #questIds * (#questIds - 1) / 2 then return "choice" end
    return "mixed"
end

--- Collect both declarations of a breadcrumb relationship and ignore self-links.
function BreadcrumbQuests.GetBreadcrumbIds(questId, requireComplete)
    local ids, seen = {}, {[questId] = true}
    for _, id in ipairs(QuestieDB.QueryQuestSingle(questId, "breadcrumbs") or {}) do
        if not seen[id] then
            ids[#ids + 1], seen[id] = id, true
        end
    end
    local reverse = {}
    for id in pairs(_GetReverseLinks(BREADCRUMB_LINK, questId, requireComplete) or {}) do
        if not seen[id] then reverse[#reverse + 1] = id end
    end
    table.sort(reverse)
    for _, id in ipairs(reverse) do ids[#ids + 1], seen[id] = id, true end
    for _, lead in ipairs(_GetLegacyOptionalLeads(questId) or {}) do
        if not seen[lead] and QuestieDB.QuestPointers[lead] and QuestieDB.QueryQuestSingle(lead, "nextQuestInChain") == questId then
            ids[#ids + 1] = lead
        end
    end
    return ids
end

---A short-lived view for destructive guards. Query the native log only on
---a cache miss for a quest or one of its requirements and remember that answer
---for this interaction. A cached false completion intentionally allows a repeat.
function BreadcrumbQuests.GetProtectionState()
    local function Reconcile(cache, read)
        return setmetatable({}, {__index = function(state, id)
            local cached = cache and cache[id]
            if cached == nil then cached = read(id) end
            state[id] = not not cached
            return state[id]
        end})
    end
    return {
        completed = Reconcile(Questie.db.char.complete, QuestieCompat.IsQuestFlaggedCompleted),
        active = Reconcile(ActiveQuests.GetAll(), function(id) return (QuestieCompat.GetQuestLogIndexByID(id) or 0) > 0 end),
    }
end

local function _CanStillCompleteQuest(questId, state, ignoredExclusiveId, impliedCompletion)
    if not QuestieDB.QuestPointers[questId] then return false end
    local hidden = QuestieCorrections.hiddenQuests[questId]
    if hidden and hidden ~= QuestieQuestBlacklist.HIDE_ON_MAP then return false end
    local maxLevel = QuestieDB.QueryQuestSingle(questId, "requiredMaxLevel")
    if maxLevel and maxLevel > 0 and QuestiePlayer.GetPlayerLevel() > maxLevel then return false end

    if state.completed[questId] or state.active[questId]
        or not QuestiePlayer.HasRequiredRace(QuestieDB.QueryQuestSingle(questId, "requiredRaces"))
        or not QuestiePlayer.HasRequiredClass(QuestieDB.QueryQuestSingle(questId, "requiredClasses")) then
        return false
    end

    for _, exclusiveId in ipairs(QuestieDB.QueryQuestSingle(questId, "exclusiveTo") or {}) do
        if exclusiveId ~= ignoredExclusiveId and (exclusiveId == impliedCompletion or state.completed[exclusiveId] or state.active[exclusiveId]) then
            return false
        end
    end
    local availableUntilCompleted = QuestieDB.QueryQuestSingle(questId, "availableUntilCompleted")
    return not (availableUntilCompleted and state.completed[availableUntilCompleted])
end

local function _GetQuestLabel(questId)
    return QuestieLink:GetQuestHyperLink(questId) or QuestieDB.QueryQuestSingle(questId, "name") or tostring(questId)
end

--- Only one-time quests can be permanently missed.
function BreadcrumbQuests.IsOneTimeQuest(questId)
    return not (QuestieDB.IsRepeatable(questId) or QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId))
end

-- Pending prerequisites can still be done first unless every route to them needs an opposing starter.
local function _RequiresOpposingChoice(questId, opposingChoices, completed, visiting)
    if completed[questId] then
        return false
    end
    if opposingChoices[questId] then
        return true
    end
    if visiting[questId] then
        return false
    end

    visiting[questId] = true
    local requiresChoice = false
    local preQuestSingle = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
    if preQuestSingle then
        requiresChoice = #preQuestSingle > 0
        for _, prerequisiteId in ipairs(preQuestSingle) do
            if not _RequiresOpposingChoice(prerequisiteId, opposingChoices, completed, visiting) then
                requiresChoice = false
                break
            end
        end
    else
        for _, prerequisiteId in ipairs(QuestieDB.QueryQuestSingle(questId, "preQuestGroup") or {}) do
            local requiresPrerequisite = _RequiresOpposingChoice(math.abs(prerequisiteId), opposingChoices, completed, visiting)
            if requiresPrerequisite and prerequisiteId > 0 then
                -- Positive group entries can also be fulfilled by completing an exclusive alternative.
                for _, alternativeId in ipairs(QuestieDB.QueryQuestSingle(prerequisiteId, "exclusiveTo") or {}) do
                    if not _RequiresOpposingChoice(alternativeId, opposingChoices, completed, visiting) then
                        requiresPrerequisite = false
                        break
                    end
                end
            end
            if requiresPrerequisite then
                requiresChoice = true
                break
            end
        end
    end
    visiting[questId] = nil
    return requiresChoice
end

--- Find outstanding locks after removing legitimate choices and temporary rotations.
function BreadcrumbQuests.GetOneWayLockedQuestIds(questId, impliedCompletion, state)
    -- Repeatable rotations can close a route until reset without permanently locking it out.
    if QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId) then
        return {}
    end
    local blockedQuests = _GetReverseLinks(ACCEPTANCE_LOCK, questId, true)
    if not blockedQuests then
        return {}
    end
    state = state or BreadcrumbQuests.GetProtectionState()

    local opposingChoices = {}
    for blockedId in pairs(blockedQuests) do
        local reciprocal = _GetReverseLinks(ACCEPTANCE_LOCK, blockedId, true)
        if reciprocal and reciprocal[questId] then
            opposingChoices[blockedId] = true
        end
    end

    -- Completing an exclusive prerequisite can prevent the chosen quest even if the
    -- prerequisite itself does not declare the exclusion in the other direction.
    local opposingPrerequisites = {}
    for id in pairs(opposingChoices) do opposingPrerequisites[id] = true end
    for _, id in ipairs(QuestieDB.QueryQuestSingle(questId, "exclusiveTo") or {}) do
        opposingPrerequisites[id] = true
    end

    local protectedIds = {}
    for blockedId in pairs(blockedQuests) do
        if not opposingChoices[blockedId] and not _SelectsVariant(questId, blockedId)
            and not _KeepsHandoffVariant(questId, blockedId, state.completed) and BreadcrumbQuests.IsOneTimeQuest(blockedId)
            and _CanStillCompleteQuest(blockedId, state, questId, impliedCompletion)
            and (not next(opposingPrerequisites) or not _RequiresOpposingChoice(blockedId, opposingPrerequisites, state.completed, {})) then
            protectedIds[#protectedIds + 1] = blockedId
        end
    end
    table.sort(protectedIds)
    return protectedIds
end

local function _ProtectOneWayExclusiveQuests(questId, impliedCompletion)
    local protectedIds = BreadcrumbQuests.GetOneWayLockedQuestIds(questId, impliedCompletion)
    if #protectedIds == 0 or not _AbandonQuest(questId) then
        return false
    end

    local protectedLabels = {}
    for _, protectedId in ipairs(protectedIds) do
        protectedLabels[#protectedLabels + 1] = _GetQuestLabel(protectedId)
    end
    Questie:Print(l10n("Automatically abandoned quest %s because accepting it would make %s unavailable.",
        _GetQuestLabel(questId), table.concat(protectedLabels, ", ")))
    return true
end

--- Checks if a quest has incomplete breadcrumbs and announces/abandons accordingly.
---@param questId number
function BreadcrumbQuests.CheckQuestBreadcrumbs(questId)
    if not (Questie.db.profile.questAnnounceIncompleteBreadcrumb or Questie.db.profile.autoAccept.abandonBreadcrumbFollowup) then
        return
    end

    local breadcrumbs = BreadcrumbQuests.GetBreadcrumbIds(questId, Questie.db.profile.autoAccept.abandonBreadcrumbFollowup)
    if #breadcrumbs > 0 then
        local state = BreadcrumbQuests.GetProtectionState()
        local lastIncompleteBreadcrumbId = nil
        for _, breadcrumbQuestId in ipairs(breadcrumbs) do
            -- We want to let users know when they picked up a quest without finishing its breadcrumb
            if _CanStillCompleteQuest(breadcrumbQuestId, state) then
                if Questie.db.profile.questAnnounceIncompleteBreadcrumb then
                    QuestieAnnounce.IncompleteBreadcrumbQuest(questId, breadcrumbQuestId)
                end
                if Questie.db.profile.autoAccept.abandonBreadcrumbFollowup and BreadcrumbQuests.IsOneTimeQuest(breadcrumbQuestId) then
                    lastIncompleteBreadcrumbId = breadcrumbQuestId
                end
            end
        end

        if lastIncompleteBreadcrumbId then
            BreadcrumbQuests.AbandonQuest(questId, lastIncompleteBreadcrumbId)
        end
    end
end

--- Applies the configured protection to a newly accepted quest.
---@param questId number
---@param impliedCompletion QuestId? Marker set by this acceptance.
function BreadcrumbQuests.CheckQuestAcceptance(questId, impliedCompletion)
    if Questie.db.profile.autoAccept.abandonBreadcrumbFollowup then
        if _ProtectOneWayExclusiveQuests(questId, impliedCompletion) then return end
        -- Valik supplies the missive. Warn before the player picks up a copy from a mob.
        local child = questId == 533 and BreadcrumbQuests.GetOptionalActiveChild(questId)
        if child and BreadcrumbQuests.IsOneTimeQuest(child) and _CanStillCompleteQuest(child, BreadcrumbQuests.GetProtectionState()) then
            Questie:Print(l10n("Complete %s before turning in %s.", _GetQuestLabel(child), _GetQuestLabel(questId)))
        end
    end
    BreadcrumbQuests.CheckQuestBreadcrumbs(questId)
end
