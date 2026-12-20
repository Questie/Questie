---@class QuestLifecycle
local QuestLifecycle = QuestieLoader:CreateModule("QuestLifecycle")

---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type AvailableQuests
local AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type CommsVisibility
local CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")

local pairs = pairs

-- QuestieDB records exclusions against hidden flags, but not the server events
-- that set them. Both protection and lifecycle bookkeeping use these same events.
local acceptanceMarkers, championMarkers = {}, {}
for _, group in ipairs({
    { -- Alliance tournament eligibility
        marker = 13686, clearOnAbandon = true,
        quests = {13684, 13685, 13688, 13689, 13690, 13593, 13703, 13704, 13705, 13706},
        champion = 13700, challenges = {13699, 13713, 13723, 13724, 13725},
    },
    { -- Horde tournament eligibility
        marker = 13687, clearOnAbandon = true,
        quests = {13691, 13693, 13694, 13695, 13696, 13707, 13708, 13709, 13710, 13711},
        champion = 13701, challenges = {13726, 13727, 13728, 13729, 13731},
    },
    { -- Xiao's breadcrumb flag persists after abandonment.
        marker = 30087, quests = {29577, 29981, 30079},
    },
}) do
    for _, id in ipairs(group.quests) do acceptanceMarkers[id] = group end
    for _, id in ipairs(group.challenges or {}) do championMarkers[id] = group end
end

---The marker implied by acceptance, even while the objective cache is loading.
function QuestLifecycle.GetAcceptanceMarker(questId)
    local group = acceptanceMarkers[questId]
    return group and group.marker
end

---Draws a logged quest from scratch: its objectives or finisher replace its starter/finisher frames.
---@param questId QuestId
---@param quest Quest
local function _RedrawLoggedQuest(questId, quest)
    -- Remove the starter/finisher frames first, then draw objective notes once the
    -- unload coroutine has finished. This prevents the draw coroutines from racing
    -- with the unload coroutine and leaving stale entries in questIdFrames.
    QuestLifecycle.RemoveFramesOfLoggedQuest(questId, function()
        QuestieQuest:PopulateQuestLogInfo(quest)
        -- This needs to happen after QuestieQuest:PopulateQuestLogInfo because that is the place where quest.Objectives is generated
        Questie:SendMessage("QC_ID_BROADCAST_QUEST_UPDATE", questId)
        QuestieQuest:PopulateObjectiveNotes(quest)

        AvailableQuests.CalculateAndDrawAll()
    end)
end

---@param questId number
function QuestLifecycle:AcceptQuest(questId)
    local quest = QuestieDB.GetQuest(questId)

    if (not quest) then
        -- Tracking belongs to the live quest log even when map enrichment is unavailable.
        Questie.db.char.collapsedQuests[questId] = nil
        Questie.db.char.AutoUntrackedQuests[questId] = nil
        CommsVisibility:ScheduleSnapshot("ACCEPT_QUEST")
        QuestieTracker.QueueUpdate()
        return
    end

    -- QUEST_ACCEPTED fires only for a new acceptance, so a quest Questie already logs is reset and added again. Its
    -- completion cannot tell whether that is needed: a failed quest re-accepted in place can be complete at once, when
    -- the giver hands over the quest item with the quest.
    if ActiveQuests.Get(questId) then
        Questie.Debug(Questie.DEBUG_INFO, "[QuestLifecycle:AcceptQuest] Quest", questId, " was accepted before and needs to be reset.")

        ActiveQuests.ResetProgress(quest)

        -- Reset tooltips
        QuestieTooltips:RemoveQuest(questId)
    end

    local childQuests = QuestieDB.QueryQuestSingle(questId, "childQuests")
    if childQuests then
        for _, childQuestId in pairs(childQuests) do
            -- Daily quest status is reset after parent accept
            if QuestieDB.IsDailyQuest(childQuestId) then
                Questie.db.char.complete[childQuestId] = false -- And not nil, so CompletedQuests doesn't add it again
            end
        end
    end

    Questie.Debug(Questie.DEBUG_INFO, "[QuestLifecycle:AcceptQuest] Quest", questId, "will be added to the quest log.")

    ActiveQuests.Add(questId, quest)

    local marker = QuestLifecycle.GetAcceptanceMarker(questId)
    if marker then
        Questie.db.char.complete[marker] = true
    end

    -- Re-accepted quest can be collapsed. Expand it. Especially dailies.
    Questie.db.char.collapsedQuests[questId] = nil
    -- Re-accepted quest can be untracked. Clear it. Especially timed quests.
    Questie.db.char.AutoUntrackedQuests[questId] = nil

    -- QuestieV1 snapshots are full-state maps. Re-accepting can clear a stale remote
    -- false entry, so notify peers after the local quest-log/tracking state is updated.
    CommsVisibility:ScheduleSnapshot("ACCEPT_QUEST")

    _RedrawLoggedQuest(questId, quest)
end

---Tracks a quest a quest log scan found in the game's log without Questie accepting it: the game listed it only after
---Questie's start-up, or Questie missed its QUEST_ACCEPTED. It is set up as at login, not as an accept, so the
---player's collapsed and untracked choices are not reset; the quest giver's "!", drawn while Questie did not have the
---quest, goes first.
---@param questId number
function QuestLifecycle:AdoptQuest(questId)
    local quest = QuestieDB.GetQuest(questId)
    if not quest then
        return
    end

    ActiveQuests.Add(questId, quest)
    CommsVisibility:ScheduleSnapshot("ACCEPT_QUEST")

    -- As in AcceptQuest: draw the quest once the unload coroutine has removed its starter frames.
    QuestLifecycle.RemoveFramesOfLoggedQuest(questId, function()
        QuestieQuest:AddToQuestLog(quest)
        -- Party members learn of the quest and its progress here, as from AcceptQuest. AddToQuestLog sends nothing, so
        -- start-up does not send every quest on its own: a joining party member asks for the whole quest log.
        Questie:SendMessage("QC_ID_BROADCAST_QUEST_UPDATE", questId)
        AvailableQuests.CalculateAndDrawAll()
    end)
end

---Removes the quest's starter/finisher frames, then runs onComplete only if the same acceptance of the quest is still
---logged. The unload coroutine spans several frames. A quest turned in or abandoned meanwhile has left QuestLogCache,
---so populating or drawing it then would fail or bring it back.
---@param questId QuestId
---@param onComplete function
function QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)
    local acceptance = ActiveQuests.Get(questId)
    if not acceptance then
        AvailableQuests.RemoveQuest(questId)
        return
    end

    acceptance.redrawPending = true
    local function _ReleaseRedraw()
        acceptance.redrawPending = nil
    end
    AvailableQuests.RemoveQuest(questId, function()
        _ReleaseRedraw()
        if (not ActiveQuests.IsCurrent(acceptance)) or (not QuestLogCache.TryGetQuest(questId)) then
            return
        end
        onComplete()
    end, _ReleaseRedraw)
end

---Update a logged quest. If the game reports 0 after completion, keep the finisher while the objective rows still justify it.
---Lost progress or a missing source item requires a fresh acceptance and redraw, even if a previous unload is pending.
---@param questId QuestId
function QuestLifecycle:UpdateQuest(questId)
    local quest = QuestieDB.GetQuest(questId)
    if (not quest) or Questie.db.char.complete[questId] then
        return
    end

    if quest:IsComplete() == 0 and (QuestieQuest.HasLostCompletion(quest) or
        (quest.sourceItemId > 0 and QuestieQuest:CheckQuestSourceItem(questId, false) == false)) then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestLifecycle:UpdateQuest] Quest was once complete or Quest Item(s) were removed. Resetting quest.")

        ActiveQuests.ResetProgress(quest)
        -- Work still pending from before the reset must not draw over the redraw below
        ActiveQuests.Add(questId, quest)
        QuestieQuest:CheckQuestSourceItem(questId, true)
        Questie.db.char.collapsedQuests[questId] = nil
        _RedrawLoggedQuest(questId, quest)
        return
    end

    QuestieQuest:UpdateQuest(questId)
end

---Retire this acceptance and clear its cached progress before turn-in cleanup. Repeatable quests can reuse the same quest object.
---@param questId QuestId
function QuestLifecycle:CompleteQuest(questId)
    local acceptance = ActiveQuests.Remove(questId)
    -- Quests which are turn in only were never added to the quest log
    if acceptance and acceptance.quest then
        ActiveQuests.ResetProgress(acceptance.quest)
    end

    -- Only quests that are daily quests or aren't repeatable should be marked complete,
    -- otherwise objectives for repeatable quests won't track correctly - #1433
    Questie.db.char.complete[questId] = (not QuestieDB.IsRepeatable(questId)) or QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId) or
        QuestieDB.IsMonthlyQuest(questId);

    local tournament = championMarkers[questId]
    if tournament and Expansions.Current >= Expansions.Wotlk then
        Questie.db.char.complete[tournament.champion] = true
        Questie.db.char.complete[tournament.marker] = false
    end
    if Expansions.Current >= Expansions.MoP then
        if questId == 31450 then -- A New Fate (Pandaren faction quest)
            QuestiePlayer:Initialize() -- Reinitialize to update player race flags
        end
    end

    local childQuests = QuestieDB.QueryQuestSingle(questId, "childQuests")
    if childQuests then
        for _, childQuestId in pairs(childQuests) do
            if (not ActiveQuests.Get(childQuestId)) then
                -- Make sure all other childQuests are unloaded: all exclusives, chains etc
                AvailableQuests.RemoveQuest(childQuestId)
            end
        end
    end

    QuestieTracker:RemoveQuest(questId)
    QuestieTracker.QueueUpdate()

    -- Removing the quest from our snapshot clears any previous false visibility entry on peers.
    CommsVisibility:ScheduleSnapshot("COMPLETE_QUEST")

    AvailableQuests.RemoveQuest(questId, function()
        AvailableQuests.CalculateAndDrawAll()
    end)

    Questie.Debug(Questie.DEBUG_INFO, "[QuestLifecycle:CompleteQuest]", questId)
end

---@param questId number
function QuestLifecycle:AbandonQuest(questId)
    local acceptance = ActiveQuests.Remove(questId)
    -- Unknown quests have tracker state without an entry in the enriched map quest log.
    QuestieTracker:RemoveQuest(questId)
    QuestieTracker.QueueUpdate()

    if (not acceptance) then
        return
    end

    local quest = QuestieDB.GetQuest(questId)

    if (not quest) then
        return
    end

    ActiveQuests.ResetProgress(quest)

    local group = acceptanceMarkers[questId]
    if group and group.clearOnAbandon then
        Questie.db.char.complete[group.marker] = false
    end

    local childQuests = QuestieDB.QueryQuestSingle(questId, "childQuests")
    if childQuests then
        for _, childQuestId in pairs(childQuests) do
            if (not ActiveQuests.Get(childQuestId)) then
                -- Make sure all other childQuests are unloaded: all exclusives, chains etc
                AvailableQuests.RemoveQuest(childQuestId)
            end
        end
    end

    -- Removing the quest from our snapshot clears any previous false visibility entry on peers.
    CommsVisibility:ScheduleSnapshot("ABANDON_QUEST")

    AvailableQuests.RemoveQuest(questId, function()
        AvailableQuests.CalculateAndDrawAll()
    end)

    Questie.Debug(Questie.DEBUG_INFO, "[QuestLifecycle:AbandonQuest]", questId)
end
