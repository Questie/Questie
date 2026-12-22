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
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")

local BREADCRUMB_LINK = "breadcrumbForQuestId"
local ACCEPTANCE_LOCK = "exclusiveTo"
local REWARD_LOCK = "availableUntilCompleted"
local TRAINING_LOCK = "requiredSpell"
local linkIndexes = {}
local correctionRevision = 0
local warmingLinks, warmupRequested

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
    -- Only negative requirements expire on learning. Spell IDs and quest IDs
    -- are independent, so equal numbers here are not self-references.
    if field == TRAINING_LOCK then
        if value > 0 then return end
        value = -value
    end
    local targets = type(value) == "table" and value or {value}
    local recorded
    for _, target in ipairs(targets) do
        if target > 0 and (field == TRAINING_LOCK or target ~= id) then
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
    local pointers, revision
    repeat
        pointers = QuestieDB.QuestPointers
        revision = correctionRevision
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
            if QuestieDB.QuestPointers ~= pointers or correctionRevision ~= revision then break end
        end
        -- Corrections can change links during a yield even when the IDs are unchanged.
        if QuestieDB.QuestPointers == pointers and correctionRevision == revision then
            for field, index in pairs(building) do linkIndexes[field] = index end
            return
        end
    until false
end

---Refresh only rows affected by a policy correction once an index is warm.
function BreadcrumbQuests.RefreshLinkIndexes(previousPointers, changedIds)
    correctionRevision = correctionRevision + 1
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
    if protect and Questie.IsForever then fields[#fields + 1] = TRAINING_LOCK end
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

local function _GetLinkIndex(field, requireComplete)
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
    return index.byTarget
end

local function _GetReverseLinks(field, id, requireComplete)
    local links = _GetLinkIndex(field, requireComplete)
    return links and links[id]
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
    for _, id in ipairs(reverse) do ids[#ids + 1] = id end
    return ids
end

---A short-lived view for destructive guards. Query the native log only on
---a cache miss or an acceptance already marked removed, and remember the answer
---for this interaction. A cached false completion intentionally allows a repeat.
function BreadcrumbQuests.GetProtectionState()
    local function Reconcile(cache, read, isStale)
        return setmetatable({}, {__index = function(state, id)
            local cached = cache and cache[id]
            if cached == nil or (isStale and isStale(cached)) then cached = read(id) end
            state[id] = not not cached
            return state[id]
        end})
    end
    return {
        completed = Reconcile(Questie.db.char.complete, QuestieCompat.IsQuestFlaggedCompleted),
        active = Reconcile(ActiveQuests.GetAll(),
            function(id) return (QuestieCompat.GetQuestLogIndexByID(id) or 0) > 0 end,
            function(acceptance) return acceptance.leftLog end),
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

function BreadcrumbQuests.GetQuestLabel(questId)
    return QuestieLink:GetQuestHyperLink(questId) or QuestieDB.QueryQuestSingle(questId, "name") or tostring(questId)
end

--- Only one-time quests can be permanently missed.
function BreadcrumbQuests.IsOneTimeQuest(questId)
    return not (QuestieDB.IsRepeatable(questId) or QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId))
end

-- An early warning and a turn-in guard must agree on which quests can be
-- accepted now. A future variant, in contrast, can still require a higher level.
function BreadcrumbQuests.CanProtectNow(questId, state, ignoredActiveBlocker)
    if not QuestieDB.QuestPointers[questId] or not BreadcrumbQuests.IsOneTimeQuest(questId)
        or state.active[questId] or state.completed[questId] then
        return false
    end
    local playerLevel = QuestiePlayer.GetPlayerLevel()
    local _, minLevel, maxLevel = QuestieLib.GetEffectiveQuestLevel(questId, playerLevel)
    if (minLevel and playerLevel < minLevel) or (maxLevel and maxLevel > 0 and playerLevel > maxLevel) then
        return false
    end
    return QuestieDB.IsDoable(questId, false, true, ignoredActiveBlocker, state)
end

-- A child that supplies the only source of a required item cannot be skipped.
-- When the item can also be looted or bought, warn before the player obtains it.
local function _ChildItemSources(parentId)
    local required, optional = {}, {}
    local objectives = QuestieDB.QueryQuestSingle(parentId, "objectives")
    for _, objective in ipairs(objectives and objectives[3] or {}) do
        local item = objective[1]
        local rewards = QuestieDB.QueryItemSingle(item, "questRewards")
        if rewards then
            local otherSource
            for _, field in ipairs({"npcDrops", "objectDrops", "itemDrops", "vendors"}) do
                local sources = QuestieDB.QueryItemSingle(item, field)
                if sources and next(sources) then
                    otherSource = true
                    break
                end
            end
            if otherSource then
                for _, child in ipairs(rewards) do optional[child] = true end
            elseif #rewards == 1 then
                required[rewards[1]] = true
            end
        end
    end
    return required, optional
end

-- The provider lists children on the parent. Only the reverse parentQuest
-- requirement makes their availability depend on keeping this quest logged.
local function _GetMissableChildren(parentId, earlyWarning)
    local children = QuestieDB.QueryQuestSingle(parentId, "childQuests")
    if not children or not BreadcrumbQuests.IsOneTimeQuest(parentId) then return end
    local required, optional = _ChildItemSources(parentId)
    local result = {}
    for _, child in ipairs(children) do
        if child ~= parentId and QuestieDB.QuestPointers[child] and not required[child] and (not earlyWarning or optional[child])
            and QuestieDB.QueryQuestSingle(child, "parentQuest") == parentId and BreadcrumbQuests.IsOneTimeQuest(child) then
            result[child] = true
        end
    end
    return result
end

-- Recipe tooltips can describe the crafted item instead of the learned spell.
-- Compare client-localized names only across spells with a lock, never item IDs.
function BreadcrumbQuests.GetTrainingLocks(spellId, serviceName)
    local links = _GetLinkIndex(TRAINING_LOCK, true)
    if spellId and spellId > 0 then return links[spellId], spellId end
    if not serviceName or serviceName == "" then return end
    local matchedSpellId
    for id in pairs(links) do
        if C_Spell.GetSpellName(id) == serviceName then
            if matchedSpellId then return end -- Ambiguous recipe.
            matchedSpellId = id
        end
    end
    if matchedSpellId then return links[matchedSpellId], matchedSpellId end
end

function BreadcrumbQuests.GetRewardLocks(id)
    local locks = _GetReverseLinks(REWARD_LOCK, id, true)
    local children = _GetMissableChildren(id, false)
    if not children then return locks end
    -- Keep the cached reverse links immutable across interactions.
    for candidate in pairs(locks or {}) do children[candidate] = true end
    return children
end

-- Compare the work, independent of the localized title, objective text and map
-- icons. For a delivery with no objective targets the destination is the step.
local function _StepTargets(questId)
    local targets = {}
    for kind, objectives in pairs(QuestieDB.QueryQuestSingle(questId, "objectives") or {}) do
        if kind == 4 and objectives[1] then
            targets[kind] = objectives -- reputation faction and threshold
        elseif #objectives > 0 then
            local ids = {}
            for index, objective in ipairs(objectives) do
                if kind == 5 then
                    ids[index] = {objective[1], objective[2]} -- kill credit list and root
                else
                    local id = objective[1]
                    ids[id] = (ids[id] or 0) + 1
                end
            end
            targets[kind] = ids
        end
    end
    if next(targets) then return targets end
    local finishers = QuestieDB.QueryQuestSingle(questId, "finishedBy")
    for _, ids in pairs(finishers or {}) do
        if ids[1] then return {destination = finishers} end
    end
end

-- A choice of prerequisites does not establish which quest selected a version.
-- Match IsPreQuestGroupFulfilled: positive entries allow exclusive substitutes.
local function _RequiredPredecessors(questId)
    local single = QuestieDB.QueryQuestSingle(questId, "preQuestSingle")
    if single then return #single == 1 and single or {} end
    local required = {}
    for _, id in ipairs(QuestieDB.QueryQuestSingle(questId, "preQuestGroup") or {}) do
        if id < 0 or not next(QuestieDB.QueryQuestSingle(id, "exclusiveTo") or {}) then
            required[#required + 1] = math.abs(id)
        end
    end
    return required
end

-- An expiry can trade one member of a mutually exclusive group for another.
-- The reward must unlock the alternative, and the player must qualify for it
-- with the selector completed and out of the log.
function BreadcrumbQuests.IsReplacedAtTurnIn(questId, expiringId, state)
    -- A child also loses its active parent, independently of the expiry.
    if QuestieDB.QueryQuestSingle(expiringId, "parentQuest") == questId then return false end
    local after
    for _, other in ipairs(QuestieDB.QueryQuestSingle(expiringId, ACCEPTANCE_LOCK) or {}) do
        if other ~= questId and other ~= expiringId and QuestieDB.QuestPointers[other]
            and tContains(QuestieDB.QueryQuestSingle(other, ACCEPTANCE_LOCK) or {}, expiringId)
            and tContains(_RequiredPredecessors(other), questId) then
            after = after or {
                completed = setmetatable({[questId] = true}, {__index = state.completed}),
                active = setmetatable({[questId] = false}, {__index = state.active}),
            }
            if BreadcrumbQuests.CanProtectNow(other, after) then return true end
        end
    end
    return false
end

local function _HasSelectedVariant(questId, blockedId, state)
    local function IsVariant(other, selector)
        if other == questId or other == blockedId or not QuestieDB.QuestPointers[other] then return false end
        if not tContains(_RequiredPredecessors(other), selector) or not BreadcrumbQuests.IsOneTimeQuest(other) then return false end
        if not state.completed[other] and not state.active[other] then
            if not _CanStillCompleteQuest(other, state, nil, questId)
                or QuestieDB.QueryQuestSingle(other, "availableUntilCompleted") == questId
                or QuestieDB.QueryQuestSingle(other, "nextQuestInChain") == questId then
                return false
            end
        end
        local targets = _StepTargets(other)
        return targets and QuestieLib.equals(targets, _StepTargets(blockedId))
    end

    -- The accepted quest selects an alternative that excludes the blocked
    -- record. This exclusion can be one-sided, so use the reverse index.
    for other in pairs(_GetReverseLinks(ACCEPTANCE_LOCK, blockedId, true) or {}) do
        if IsVariant(other, questId) then return true end
    end

    -- A previous turn-in can already have selected a version. Both versions
    -- must feed the same continuation, which must accept either one.
    local nextId = QuestieDB.QueryQuestSingle(blockedId, "nextQuestInChain")
    if not nextId or not QuestieDB.QuestPointers[nextId] then return false end
    local versions = QuestieDB.QueryQuestSingle(nextId, "preQuestSingle")
    if not versions or not tContains(versions, blockedId) then return false end
    for _, selector in ipairs(_RequiredPredecessors(questId)) do
        if state.completed[selector] then
            for _, other in ipairs(versions) do
                if IsVariant(other, selector) and QuestieDB.QueryQuestSingle(other, "nextQuestInChain") == nextId then
                    return true
                end
            end
        end
    end
    return false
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
        if not opposingChoices[blockedId] and BreadcrumbQuests.IsOneTimeQuest(blockedId)
            and _CanStillCompleteQuest(blockedId, state, questId, impliedCompletion)
            and not _HasSelectedVariant(questId, blockedId, state)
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
        protectedLabels[#protectedLabels + 1] = BreadcrumbQuests.GetQuestLabel(protectedId)
    end
    Questie:Print(l10n("Automatically abandoned quest %s because accepting it would make %s unavailable.",
        BreadcrumbQuests.GetQuestLabel(questId), table.concat(protectedLabels, ", ")))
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
        local children = _GetMissableChildren(questId, true)
        if children and next(children) then
            local state = BreadcrumbQuests.GetProtectionState()
            for child in pairs(children) do
                if BreadcrumbQuests.CanProtectNow(child, state) then
                    Questie:Print(l10n("Complete %s before turning in %s.", BreadcrumbQuests.GetQuestLabel(child), BreadcrumbQuests.GetQuestLabel(questId)))
                end
            end
        end
    end
    BreadcrumbQuests.CheckQuestBreadcrumbs(questId)
end
