---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class AutoQuesting
local AutoQuesting = QuestieLoader:CreateModule("AutoQuesting")
---@type TaintWatch
local TaintWatch = QuestieLoader:ImportModule("TaintWatch")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type BreadcrumbQuests
local BreadcrumbQuests = QuestieLoader:ImportModule("BreadcrumbQuests")
---@type DailyQuests
local DailyQuests = QuestieLoader:ImportModule("DailyQuests")

local _StartStoppedTalkingTimer, _AllQuestWindowsClosed, _IsAllowedNPC, _IsQuestAllowedToAccept, _IsQuestAllowedToTurnIn, _IsGossipQuestTrivial, _IsDungeonOrRaidQuest

local shouldRunAuto = true

local function _GetPendingRequirement(questId, state, turnInId, ignoredActiveBlocker)
    local visiting, reachable = {}, {}
    -- This is a per-candidate search on the reward event. Treat unproven routes
    -- conservatively rather than scanning an unbounded prerequisite graph here.
    local remaining = 128
    local function CanFinish(id)
        if state.completed[id] or reachable[id] then return true end
        -- The reward being guarded cannot itself be part of the route to the
        -- quest it would lock. A prerequisite cycle is also no route.
        if id == turnInId or visiting[id] or remaining == 0 then return false end
        if state.active[id] then return true end
        if not QuestieDB.QuestPointers[id] then return false end
        remaining = remaining - 1
        visiting[id] = true
        local pending
        local probe = setmetatable({}, {__index = state})
        -- A logged breadcrumb can be turned in before attempting its target.
        probe.canFinishActiveBreadcrumb = function(lead)
            return lead ~= turnInId and not visiting[lead]
        end
        probe.canFinishPrerequisites = function(ids, allOf)
            for _, prerequisite in ipairs(ids) do
                local required = math.abs(prerequisite)
                local met = state.completed[required]
                local options = allOf and prerequisite > 0 and QuestieDB.QueryQuestSingle(required, "exclusiveTo") or {}
                for _, alternative in ipairs(options) do met = met or state.completed[alternative] end
                local finishable
                if not met then
                    if CanFinish(required) then finishable = required end
                    if not finishable then
                        for _, alternative in ipairs(options) do
                            if CanFinish(alternative) then
                                finishable = alternative
                                break
                            end
                        end
                    end
                end
                if not allOf and (met or finishable) then
                    pending = pending or finishable
                    return true
                end
                if allOf and not (met or finishable) then return false end
                pending = pending or finishable
            end
            return allOf
        end
        local doable = BreadcrumbQuests.CanProtectNow(id, probe, ignoredActiveBlocker)
        visiting[id] = nil
        if doable then
            reachable[id] = true
            return true, pending
        end
        return false
    end

    local canFinish, pending = CanFinish(questId)
    return canFinish and pending or nil
end

-- Checked Blizzard_TrainerUI on Forever 1.60.1, Era, Anniversary, Titan,
-- Cata 4.4.2 and Mists. All buy by service index. Only Forever supplies
-- the tooltip API used here and returns availability in the second slot.
local function _ProtectTraining(index)
    local name, status = GetTrainerServiceInfo(index)
    if status ~= "available" then return false end
    local tooltip = C_TooltipInfo.GetTrainerService(index)
    local spellId = tooltip and tooltip.type == Enum.TooltipDataType.Spell and tooltip.id or nil
    local candidates, learnedSpellId = BreadcrumbQuests.GetTrainingLocks(spellId, name)
    if not candidates then return false end

    local state = BreadcrumbQuests.GetProtectionState()
    for id in pairs(candidates) do
        if BreadcrumbQuests.CanProtectNow(id, state) or _GetPendingRequirement(id, state) then
            local label = C_Spell.GetSpellLink(learnedSpellId) or name
                or C_Spell.GetSpellName(learnedSpellId) or tostring(learnedSpellId)
            Questie:Print(l10n("Automatically prevented learning %s because it would make %s unavailable.",
                label, BreadcrumbQuests.GetQuestLabel(id)))
            return true
        end
    end
    return false
end

-- A post-hook runs after the purchase. Guard the shared call while the
-- trainer is open so Train All can continue buying unrelated services.
local previousBuyer, guardedBuyer

function AutoQuesting.OnTrainerShow()
    if guardedBuyer or not Questie.db.profile.autoAccept.abandonBreadcrumbFollowup then return end
    -- Keep the original callable even if another addon caches our wrapper.
    local buy = BuyTrainerService
    guardedBuyer = function(index, ...)
        if Questie.db.profile.autoAccept.abandonBreadcrumbFollowup and _ProtectTraining(index) then return end
        return buy(index, ...)
    end
    previousBuyer = buy
    _G.BuyTrainerService = guardedBuyer
end

function AutoQuesting.OnTrainerClosed()
    -- Never replace a newer wrapper installed by another addon.
    if BuyTrainerService == guardedBuyer then
        _G.BuyTrainerService = previousBuyer
        previousBuyer, guardedBuyer = nil, nil
    end
end

local function _ProtectQuestTurnIn()
    local questId = GetQuestID()
    if not questId or questId <= 0 then
        return false
    end

    local turnInLocks = BreadcrumbQuests.GetRewardLocks(questId)
    local state = BreadcrumbQuests.GetProtectionState()
    -- A logged quest may have been adopted on startup without running acceptance protection.
    local acceptanceLocks = {}
    local breadcrumbs = BreadcrumbQuests.GetBreadcrumbIds(questId, true)
    local exclusiveLocks = BreadcrumbQuests.GetOneWayLockedQuestIds(questId, nil, state)
    for _, candidates in ipairs({breadcrumbs, exclusiveLocks}) do
        for _, candidate in ipairs(candidates) do acceptanceLocks[candidate] = true end
    end
    local protectedIds = {}
    for candidate in pairs(acceptanceLocks) do protectedIds[candidate] = true end
    for candidate in pairs(turnInLocks or {}) do
        if not BreadcrumbQuests.IsReplacedAtTurnIn(questId, candidate, state) then protectedIds[candidate] = true end
    end
    local markerLocks = {}
    local marker = DailyQuests.GetTurnInMarker(questId)
    if marker and not state.completed[marker] then
        for _, candidate in ipairs(BreadcrumbQuests.GetOneWayLockedQuestIds(marker, nil, state)) do
            protectedIds[candidate] = true
            markerLocks[candidate] = true
        end
    end

    local inLog = state.active[questId]
    local protectedNames, readyCandidates, requiresAbandon, abandonCandidates = {}, {}, {}, {}
    local pendingRequirements = {}
    for candidate in pairs(protectedIds) do
        if BreadcrumbQuests.CanProtectNow(candidate, state) then
            table.insert(protectedNames, BreadcrumbQuests.GetQuestLabel(candidate))
            table.insert(readyCandidates, candidate)
        else
            local canAbandon = inLog and acceptanceLocks[candidate]
            if canAbandon and BreadcrumbQuests.CanProtectNow(candidate, state, questId) then
                table.insert(requiresAbandon, BreadcrumbQuests.GetQuestLabel(candidate))
                table.insert(abandonCandidates, candidate)
            elseif acceptanceLocks[candidate] or markerLocks[candidate] then
                local pending = _GetPendingRequirement(candidate, state, questId)
                if not pending and canAbandon then
                    pending = _GetPendingRequirement(candidate, state, questId, questId)
                    if pending then
                        table.insert(requiresAbandon, BreadcrumbQuests.GetQuestLabel(candidate))
                        table.insert(abandonCandidates, candidate)
                    end
                end
                if pending then pendingRequirements[candidate] = pending end
            end
        end
    end
    if #protectedNames == 0 and #requiresAbandon == 0 and not next(pendingRequirements) then
        return false
    end

    local turnInLabel = BreadcrumbQuests.GetQuestLabel(questId)

    -- Close the reward interaction itself, so the player cannot click through the warning.
    -- Classic Era, Anniversary, Titan and MoP handle QUEST_FINISHED by hiding the quest frame.
    TaintWatch.Note("CloseQuest")
    CloseQuest()
    if #protectedNames > 0 then
        table.sort(protectedNames)
        local names = table.concat(protectedNames, ", ")
        local shape = BreadcrumbQuests.GetChoiceShape(readyCandidates)
        if shape == "choice" then
            Questie:Print(l10n("Automatically prevented turning in quest %s. Accept one of these quests first: %s.", turnInLabel, names))
        elseif shape == "mixed" then
            Questie:Print(l10n("Automatically prevented turning in quest %s because it would close these quest routes: %s.", turnInLabel, names))
        else
            Questie:Print(l10n("Automatically prevented turning in quest %s because it would make these quests unavailable: %s. Accept them first.",
                turnInLabel, names))
        end
    end
    if #requiresAbandon > 0 then
        table.sort(requiresAbandon)
        local names = table.concat(requiresAbandon, ", ")
        if BreadcrumbQuests.GetChoiceShape(abandonCandidates) == "independent" then
            Questie:Print(l10n("Abandon %s first to make these quests available again: %s.", turnInLabel, names))
        else
            Questie:Print(l10n("Abandon %s first to reopen these quest routes: %s.", turnInLabel, names))
        end
    end
    local pendingCandidates = {}
    for candidate in pairs(pendingRequirements) do pendingCandidates[#pendingCandidates + 1] = candidate end
    table.sort(pendingCandidates)
    local alternatives = {}
    for index, candidate in ipairs(pendingCandidates) do
        local prerequisite = pendingRequirements[candidate]
        for otherIndex = index + 1, #pendingCandidates do
            local other = pendingCandidates[otherIndex]
            if BreadcrumbQuests.GetChoiceShape({candidate, other}) == "choice"
                or BreadcrumbQuests.GetChoiceShape({prerequisite, pendingRequirements[other]}) == "choice" then
                alternatives[candidate], alternatives[other] = true, true
            end
        end
    end
    for _, candidate in ipairs(pendingCandidates) do
        local prerequisite = pendingRequirements[candidate]
        local prerequisiteLabel = BreadcrumbQuests.GetQuestLabel(prerequisite)
        local candidateLabel = BreadcrumbQuests.GetQuestLabel(candidate)
        if alternatives[candidate] then
            Questie:Print(l10n("One option before turning in %s is to complete %s to unlock %s.",
                turnInLabel, prerequisiteLabel, candidateLabel))
        else
            Questie:Print(l10n("Complete %s to unlock %s before turning in %s.", prerequisiteLabel, candidateLabel, turnInLabel))
        end
    end
    return true
end

function AutoQuesting.OnQuestDetail()
    if (not shouldRunAuto) or AutoQuesting.IsModifierHeld() or (not _IsAllowedNPC("questnpc")) then
        return
    end

    local questId = GetQuestID()
    if questId == 0 then
        -- GetQuestID returns 0 when the dialog is closed. Nothing left to do for us
        return
    end

    if Questie.db.profile.autoAccept.rejectSharedInBattleground and UnitInBattleground("player") then
        local giverGuid = UnitGUID("questnpc")
        local unitType = giverGuid and strsplit("-", giverGuid)
        if unitType == "Player" then
            TaintWatch.Note("DeclineQuest")
            DeclineQuest()
            Questie:Print(l10n("Automatically rejected quest shared by player."))
            return
        end
    end

    if (not Questie.db.profile.autoAccept.enabled) or (not _IsQuestAllowedToAccept()) then
        return
    end

    -- Validate every disabled Auto Accept variant without letting later checks re-allow a rejected quest.
    local doAcceptQuest = true
    if (not Questie.db.profile.autoAccept.trivial) then
        local questLevel = QuestieDB.QueryQuestSingle(questId, "questLevel")
        doAcceptQuest = (not QuestieDB.IsTrivial(questLevel))
    end
    if (not Questie.db.profile.autoAccept.repeatable) then
        doAcceptQuest = doAcceptQuest and (not QuestieDB.IsRepeatable(questId))
    end
    if (not Questie.db.profile.autoAccept.pvp) then
        doAcceptQuest = doAcceptQuest and (not QuestieDB.IsPvPQuest(questId))
    end
    if (not Questie.db.profile.autoAccept.dungeon) then
        doAcceptQuest = doAcceptQuest and (not _IsDungeonOrRaidQuest(questId))
    end

    if doAcceptQuest then
        TaintWatch.Note("AcceptQuest")
        AcceptQuest()
    end
end

function AutoQuesting.OnQuestGreeting()
    if (not shouldRunAuto) or AutoQuesting.IsModifierHeld() or (not _IsAllowedNPC("npc")) then
        shouldRunAuto = false
        return
    end

    if Questie.db.profile.autocomplete then
        for index = 1, GetNumActiveQuests() do
            local quest, isComplete = GetActiveTitle(index)
            if isComplete then
                TaintWatch.Note("SelectActiveQuest")
                SelectActiveQuest(index)
                return
            end
        end
    end

    if Questie.db.profile.autoAccept.enabled then
        local availableQuestsCount = GetNumAvailableQuests()
        if availableQuestsCount > 0 then
            -- It is correct to use SelectAvailableQuest, instead of QuestieCompat.SelectAvailableQuest
            -- TODO: Do we want to call SelectAvailableQuest in QuestieCompat.SelectAvailableQuest when C_GossipInfo.GetAvailableQuests() is an empty table?
            local indexToAccept = 1
            local filterTrivial = (not Questie.db.profile.autoAccept.trivial)
            local filterDungeon = (not Questie.db.profile.autoAccept.dungeon)
            if filterTrivial or filterDungeon then
                indexToAccept = 0
                local npcGuid = UnitGUID("npc")
                for i = 1, availableQuestsCount do
                    local questId = QuestieCompat.GetQuestGreetingQuestID(i, false, npcGuid)
                    local shouldAccept = true
                    if filterTrivial then
                        local questLevel = questId > 0 and QuestieDB.QueryQuestSingle(questId, "questLevel") or nil
                        if QuestieDB.IsTrivial(questLevel) then
                            shouldAccept = false
                        end
                    end
                    if shouldAccept and filterDungeon and questId > 0 and _IsDungeonOrRaidQuest(questId) then
                        shouldAccept = false
                    end
                    if shouldAccept then
                        indexToAccept = i
                        break
                    end
                end
            end

            if indexToAccept > 0 then
                TaintWatch.Note("SelectAvailableQuest")
                SelectAvailableQuest(indexToAccept)
            end
        end
    end
end

function AutoQuesting.OnGossipShow()
    if (not shouldRunAuto) or AutoQuesting.IsModifierHeld() or (not _IsAllowedNPC("npc")) then
        shouldRunAuto = false
        return
    end

    if Questie.db.profile.autocomplete then
        local completeQuests = QuestieCompat.GetActiveQuests()
        if #completeQuests > 0 then
            local firstCompleteQuestIndex = 0
            for i = 1, #completeQuests do
                local isComplete = completeQuests[i].isComplete
                if isComplete then
                    firstCompleteQuestIndex = i
                    break
                end
            end

            if firstCompleteQuestIndex > 0 then
                TaintWatch.Note("SelectActiveQuest")
                QuestieCompat.SelectActiveQuest(firstCompleteQuestIndex)
                return
            end
        end
    end

    if Questie.db.profile.autoAccept.enabled then
        local availableQuests = QuestieCompat.GetAvailableQuests()
        if #availableQuests > 0 then
            local indexToAccept = 0

            -- Skip per-quest filtering only when all Auto Accept variants are allowed.
            if Questie.db.profile.autoAccept.trivial and Questie.db.profile.autoAccept.repeatable
                and Questie.db.profile.autoAccept.pvp and Questie.db.profile.autoAccept.dungeon then
                indexToAccept = 1
            else
                for i = 1, #availableQuests do
                    local shouldAccept = true
                    if (not Questie.db.profile.autoAccept.trivial) then
                        if _IsGossipQuestTrivial(availableQuests[i]) then
                            shouldAccept = false
                        end
                    end
                    if (not Questie.db.profile.autoAccept.repeatable) then
                        local isRepeatable = availableQuests[i].repeatable
                        if isRepeatable then
                            shouldAccept = false
                        end
                    end
                    if (not Questie.db.profile.autoAccept.pvp) then
                        local isPvP = QuestieDB.IsPvPQuest(availableQuests[i].questID)
                        if isPvP then
                            shouldAccept = false
                        end
                    end

                    if (not Questie.db.profile.autoAccept.dungeon) then
                        if _IsDungeonOrRaidQuest(availableQuests[i].questID) then
                            shouldAccept = false
                        end
                    end

                    if shouldAccept then
                        indexToAccept = i
                        break
                    end
                end
            end

            if indexToAccept > 0 then
                TaintWatch.Note("SelectAvailableQuest")
                QuestieCompat.SelectAvailableQuest(indexToAccept)
            end
        end
    end
end

function AutoQuesting.OnGossipClosed()
    _StartStoppedTalkingTimer()
end

function AutoQuesting.OnQuestFinished()
    _StartStoppedTalkingTimer()
end

function AutoQuesting.OnQuestProgress()
    if (not shouldRunAuto) or (not Questie.db.profile.autocomplete) or AutoQuesting.IsModifierHeld()
        or (not IsQuestCompletable()) or (not _IsQuestAllowedToTurnIn()) or (not _IsAllowedNPC("questnpc")) then
        return
    end

    TaintWatch.Note("CompleteQuest")
    CompleteQuest()
end

function AutoQuesting.OnQuestAcceptConfirm()
    if (not Questie.db.profile.autoAccept.enabled) then
        return
    end

    TaintWatch.Note("ConfirmAcceptQuest")
    ConfirmAcceptQuest()
end

function AutoQuesting.OnQuestComplete()
    -- QUEST_COMPLETE opens the reward pane, including for turn-ins that skip QUEST_PROGRESS.
    if Questie.db.profile.autoAccept.abandonBreadcrumbFollowup and _ProtectQuestTurnIn() then
        return
    end

    if (not shouldRunAuto) or (not Questie.db.profile.autocomplete) or AutoQuesting.IsModifierHeld()
        or GetNumQuestChoices() > 1 or (not _IsQuestAllowedToTurnIn()) or (not _IsAllowedNPC("questnpc")) then
        return
    end

    TaintWatch.Note("GetQuestReward")
    GetQuestReward(1)
end

function AutoQuesting.Reset()
    shouldRunAuto = true
end

_StartStoppedTalkingTimer = function()
    -- We need to wait a bit, because in between quest dialogs, there is a short time where all windows are closed.
    -- Without waiting we would reset while we are actually still talking to the NPC.
    C_Timer.After(0.5, function()
        if (not shouldRunAuto) and _AllQuestWindowsClosed() then
            AutoQuesting.Reset()
        end
    end)
end

local bindTruthTable = {
    ["shift"] = function()
        return IsShiftKeyDown()
    end,
    ["ctrl"] = function()
        return IsControlKeyDown()
    end,
    ["alt"] = function()
        return IsAltKeyDown()
    end,
    ["disabled"] = function() return false; end,
}

---@return boolean @True if the modifier key is held down, false otherwise
function AutoQuesting.IsModifierHeld()
    local bind = Questie.db.profile.autoModifier
    if (not bind) then
        return false
    end

    return bindTruthTable[bind]()
end

---@param unit string
---@return boolean
_IsAllowedNPC = function(unit)
    -- The selected target can be unrelated to an item offer or the open dialog.
    local npcGuid = UnitGUID(unit)
    if issecretvalue and issecretvalue(npcGuid) then
        -- Leave the interaction manual when the NPC's automation exclusions cannot be checked.
        return false
    end
    if npcGuid then
        local kind, _, _, _, _, npcIDStr = strsplit("-", npcGuid)
        if kind == "Creature" or kind == "Vehicle" then
            local npcId = tonumber(npcIDStr)
            if AutoQuesting.private.disallowedNPCs[npcId] then
                return false
            end
        end
    end

    return true
end

---@param quest GossipQuestUIInfo
---@return boolean?
_IsGossipQuestTrivial = function(quest)
    local questLevel = quest.questLevel
    if quest.questID and quest.questID > 0 then
        questLevel = QuestieDB.QueryQuestSingle(quest.questID, "questLevel") or questLevel
    end
    if questLevel == nil then
        return quest.isTrivial
    end

    return QuestieDB.IsTrivial(questLevel)
end

--- Dungeon, raid and heroic quests are filtered. A quest whose data is not loaded yet can't be classified
--- (a missing tag looks like an untagged quest), so it is filtered too and left for the player to accept manually.
---@param questId number?
---@return boolean
_IsDungeonOrRaidQuest = function(questId)
    if (not questId) or questId == 0 then
        return false
    end
    if (not HaveQuestData(questId)) then
        return true
    end

    return QuestieDB.IsDungeonQuest(questId) or QuestieDB.IsRaidQuest(questId) or QuestieDB.IsHeroicQuest(questId)
end

_IsQuestAllowedToAccept = function()
    local questId = GetQuestID()
    if questId > 0 then
        if AutoQuesting.private.disallowedQuests.accept[questId] then
            return false
        end

        local questTagId = QuestieDB.GetQuestTagInfo(questId)
        if questTagId == QuestieDB.questTagIds.ESCORT then
            return false
        end
    end

    return true
end

_IsQuestAllowedToTurnIn = function()
    local questId = GetQuestID()
    if questId > 0 then
        if AutoQuesting.private.disallowedQuests.turnIn[questId] then
            return false
        end
    end

    return true
end

_AllQuestWindowsClosed = function()
    if ((not GossipFrame) or (not GossipFrame:IsVisible()))
        and ((not GossipFrameGreetingPanel) or (not GossipFrameGreetingPanel:IsVisible()))
        and ((not QuestFrameGreetingPanel) or (not QuestFrameGreetingPanel:IsVisible()))
        and ((not QuestFrameDetailPanel) or (not QuestFrameDetailPanel:IsVisible()))
        and ((not QuestFrameProgressPanel) or (not QuestFrameProgressPanel:IsVisible()))
        and ((not QuestFrameRewardPanel) or (not QuestFrameRewardPanel:IsVisible()))
        -- Immersion addon support
        and ((not ImmersionFrame) or (not ImmersionFrame.TitleButtons) or (not ImmersionFrame.TitleButtons:IsVisible()))
        and ((not ImmersionContentFrame) or (not ImmersionContentFrame:IsVisible())) --
    then
        return true
    end
    return false
end
