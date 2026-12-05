---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class QuestEventHandler
local QuestEventHandler = QuestieLoader:CreateModule("QuestEventHandler")
---@class QuestEventHandlerPrivate
local _QuestEventHandler = QuestEventHandler.private
---@type TaintWatch
local TaintWatch = QuestieLoader:ImportModule("TaintWatch")

---@type QuestEventHandlerPrivate
QuestEventHandler.private = QuestEventHandler.private or {}
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type QuestieJourney
local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
---@type JourneyWindow
local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
---@type QuestieNameplate
local QuestieNameplate = QuestieLoader:ImportModule("QuestieNameplate")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type AutoQuesting
local AutoQuesting = QuestieLoader:ImportModule("AutoQuesting")
---@type QuestieAnnounce
local QuestieAnnounce = QuestieLoader:ImportModule("QuestieAnnounce")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type IsleOfQuelDanas
local IsleOfQuelDanas = QuestieLoader:ImportModule("IsleOfQuelDanas")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type QuestLifecycle
local QuestLifecycle = QuestieLoader:ImportModule("QuestLifecycle")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type AutoCompleteFrame
local AutoCompleteFrame = QuestieLoader:ImportModule("AutoCompleteFrame")
---@type WatchFrameHook
local WatchFrameHook = QuestieLoader:ImportModule("WatchFrameHook")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestieAPI
local QuestieAPI = QuestieLoader:ImportModule("QuestieAPI")
---@type QuestiePartyObjectives
local QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
---@type AvailableQuests
local AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
---@type BreadcrumbQuests
local BreadcrumbQuests = QuestieLoader:ImportModule("BreadcrumbQuests")
---@type CompletedQuests
local CompletedQuests = QuestieLoader:ImportModule("CompletedQuests")

local GetItemInfo = QuestieCompat.GetItemInfo

local QUEST_LOG_STATES = {
    QUEST_ACCEPTED = "QUEST_ACCEPTED",
    QUEST_TURNED_IN = "QUEST_TURNED_IN",
    QUEST_REMOVED = "QUEST_REMOVED",
}

local questLog = {}
local deletedQuestItem = false

-- Marker events (e.g. QWU, UQLC) allow subsequent QUEST_LOG_UPDATE events to scan objectives for this window.
-- The timestamp only gates event-driven scans; it cannot recover missing data if Blizzard stops sending events.
local lastMarkerQuestEventTime = 0
local MARKER_EVENT_TIMEFRAME = 20 -- seconds
local questLogRetryTimer
-- The fallback doubles its delay each time it fires without resolving loading, so a quest that never
-- loads costs one scan every few minutes instead of every 20s for the whole session.
local QUEST_LOG_RETRY_MAX_DELAY = 320 -- seconds; 20, 40, 80, 160, then 320
local questLogRetryDelay = MARKER_EVENT_TIMEFRAME

-- QUEST_LOG_UPDATE can fire every second and the combat queue does not drain in combat.
-- Keep at most one queued update; it reads current data when it runs.
local trackerUpdateQueued = false
local trackerUpdateForced = false

---Queues one tracker update unless one is already waiting in the combat queue.
---@param onlyIfChanged boolean? See QuestieTracker:Update. A forced request sharing the queued update keeps it forced.
local function _QueueTrackerUpdate(onlyIfChanged)
    trackerUpdateForced = trackerUpdateForced or not onlyIfChanged
    if trackerUpdateQueued then
        return
    end
    trackerUpdateQueued = true
    QuestieCombatQueue:Queue(function()
        local forced = trackerUpdateForced
        -- Clear first so events during the update can queue the next one.
        trackerUpdateQueued = false
        trackerUpdateForced = false
        QuestieTracker:Update(not forced)
    end)
end

-- One fallback for the whole quest log, not one timer per quest. Repeated requests keep the existing deadline.
-- Re-enter the normal update path so cache reconciliation, notifications and combat-queued rendering stay together.
-- UpdateAllQuests cancels the fallback when it runs and rearms it only while loading remains unresolved.
local function _ScheduleQuestLogRetry()
    if questLogRetryTimer then
        return
    end
    questLogRetryTimer = C_Timer.NewTimer(questLogRetryDelay, function()
        -- Release ownership before updating so another cache miss can schedule the next retry.
        questLogRetryTimer = nil
        -- Firing means no event resolved loading in time. If this scan still misses, wait longer next time.
        questLogRetryDelay = math.min(questLogRetryDelay * 2, QUEST_LOG_RETRY_MAX_DELAY)
        -- Timer delivery can be late. Refresh the marker or QuestLogUpdate could skip this recovery scan.
        lastMarkerQuestEventTime = GetTime()
        QuestEventHandler.QuestLogUpdate()
    end)
end

---Returns a backed-off fallback to its shortest delay, rearming a waiting timer so it uses that delay.
local function _ResetQuestLogRetryBackoff()
    if questLogRetryDelay == MARKER_EVENT_TIMEFRAME then
        return -- Not backed off: keep any existing deadline.
    end
    questLogRetryDelay = MARKER_EVENT_TIMEFRAME
    if questLogRetryTimer then
        questLogRetryTimer:Cancel()
        questLogRetryTimer = nil
        _ScheduleQuestLogRetry()
    end
end

function QuestEventHandler:Initialize()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] Initialize")

    -- StaticPopup dialog hooks. Deleting Quest items do not always trigger a Quest Log Update.
    if StaticPopup_Show then
        hooksecurefunc("StaticPopup_Show", function(...)
            -- Hook StaticPopup_Show. If we find the "DELETE_ITEM" dialog, check for Quest Items and notify the player.
            local which, text_arg1 = ...
            if which == "DELETE_ITEM" then
                local quest
                local questName
                local foundQuestItem = false

                Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] StaticPopup_Show: Item Name: ", text_arg1)

                if deletedQuestItem == true then
                    deletedQuestItem = false
                end

                for questLogIndex = 1, 75 do
                    local title, _, _, isHeader, _, _, _, questId = QuestieCompat.GetQuestLogTitle(questLogIndex)

                    if (not title) then
                        break
                    end

                    if (not isHeader) then
                        quest = QuestieDB.GetQuest(questId)

                        if quest then
                            local sourceItemId = quest.sourceItemId
                            local sourceItemName
                            local reqSourceItemId, reqSoureItemName

                            if sourceItemId then
                                sourceItemName, _, _, _, _, _, _, _, _, _, _, _ = GetItemInfo(sourceItemId)
                            end

                            if quest.requiredSourceItems then
                                reqSourceItemId = quest.requiredSourceItems[1]

                                if reqSourceItemId then
                                    reqSoureItemName, _, _, _, _, _, _, _, _, _, _, _ = GetItemInfo(reqSourceItemId)
                                end
                            end

                            if sourceItemId and sourceItemName and QuestieDB.QueryItemSingle(sourceItemId, "class") == 12 and text_arg1 == sourceItemName then
                                questName = quest.name
                                foundQuestItem = true
                                break
                            elseif reqSourceItemId and reqSoureItemName and QuestieDB.QueryItemSingle(reqSourceItemId, "class") == 12 and text_arg1 == reqSoureItemName then
                                questName = quest.name
                                foundQuestItem = true
                                break
                            else
                                if quest.Objectives and #quest.Objectives > 0 then
                                    for _, objective in pairs(quest.Objectives) do
                                        -- Display wording can include verbs, punctuation or counters. The popup
                                        -- supplies an item name, so resolve it from the item objective's identity.
                                        -- Description="Étoffe de laine " -> ignored, rather than compared with "Étoffe de laine".
                                        if objective.Type == "item" and objective.Id then
                                            -- Item ID -> GetItemInfo -> "Étoffe de laine"; popup "Étoffe de laine" -> match.
                                            local itemName = GetItemInfo(objective.Id)
                                            if itemName and text_arg1 == itemName then
                                                questName = quest.name
                                                foundQuestItem = true
                                                break
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end

                if foundQuestItem and quest and questName then
                    TaintWatch.Note("StaticPopup text rewrite")
                    if StaticPopup_ForEachShownDialog then
                        -- MoP+
                        StaticPopup_ForEachShownDialog(function(dialog)
                            if dialog.Text.text_arg1 == text_arg1 then
                                local text = dialog.Text
                                local updateText = l10n("Quest Item %%s might be needed for the quest %%s. \n\nAre you sure you want to delete this?")
                                text:SetFormattedText(updateText, text_arg1, questName)
                                text.text_arg1 = updateText

                                StaticPopup_ResizeShownDialogs()
                                deletedQuestItem = true

                                Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] StaticPopup_Show: Quest Item Detected. Updating Static Popup.")
                            end
                        end)
                    else
                        -- Pre-MoP
                        for i = 1, STATICPOPUP_NUMDIALOGS do
                            local frame = _G["StaticPopup" .. i]
                            if (frame:IsShown()) and frame.text.text_arg1 == text_arg1 then
                                local text = _G[frame:GetName() .. "Text"]

                                local updateText = l10n("Quest Item %%s might be needed for the quest %%s. \n\nAre you sure you want to delete this?")
                                text:SetFormattedText(updateText, text_arg1, questName)
                                text.text_arg1 = updateText

                                QuestieCompat.StaticPopup_Resize(frame, which)
                                deletedQuestItem = true

                                Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] StaticPopup_Show: Quest Item Detected. Updating Static Popup.")
                                break
                            end
                        end
                    end
                end
            end
        end)
    end

    if DeleteCursorItem then
        hooksecurefunc("DeleteCursorItem", function()
            -- Hook DeleteCursorItem so we know when the player clicks the Accept button
            if deletedQuestItem then
                Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] DeleteCursorItem: Quest Item deleted. Update all quests.")

                _QuestEventHandler:UpdateAllQuests(true)
                deletedQuestItem = false
            end
        end)
    end
end

--- On Login mark all quests in the quest log with QUEST_ACCEPTED state
function QuestEventHandler.InitQuestLogStates(changes)
    -- Startup may proceed before every objective loads; do not depend on another quest event.
    if next(changes) then
        _ScheduleQuestLogRetry()
    end
    for questId, _ in pairs(changes) do
        questLog[questId] = {
            state = QUEST_LOG_STATES.QUEST_ACCEPTED
        }
        QuestieLib.RepairMissingItemNames(questId)
    end
end

--- Fires when a quest is accepted in anyway.
---@param questLogIndex number
---@param questId number
function QuestEventHandler.QuestAccepted(questLogIndex, questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_ACCEPTED", questLogIndex, questId)

    if questLog[questId] and questLog[questId].timer then
        -- We had a QUEST_REMOVED event which started this timer and now it was accepted again.
        -- So the quest was abandoned before, because QUEST_TURNED_IN would have run before QUEST_ACCEPTED.
        questLog[questId].timer:Cancel()
        questLog[questId].timer = nil
        QuestieCombatQueue:Queue(function()
            _QuestEventHandler:MarkQuestAsAbandoned(questId)
        end)
    end

    -- No state means the client accepted the quest, but Questie's acceptance work is waiting for valid objectives.
    -- This new table also identifies this particular acceptance to delayed callbacks after removal/reacceptance.
    questLog[questId] = {}
    lastMarkerQuestEventTime = GetTime()
    -- A new quest's objectives usually load within seconds. Do not let an older stuck quest's backoff delay it.
    _ResetQuestLogRetryBackoff()

    QuestieLib.RepairMissingItemNames(questId)
    _QuestEventHandler:HandleQuestAccepted(questId, false)
    -- The title can be displayed before objective data finishes loading.
    _QueueTrackerUpdate()

    BreadcrumbQuests.CheckQuestBreadcrumbs(questId)
end

---@param questId number
function _QuestEventHandler:HandleQuestAccepted(questId, isRetry)
    local pending = questLog[questId]
    -- A natural event may finish acceptance before a retry runs. Do not repeat its notifications or map work.
    if not pending or pending.state then
        return
    end

    -- The quest may have been abandoned (e.g. auto-abandon for incomplete breadcrumb) while waiting for the cache
    local questLogIndex = QuestieCompat.GetQuestLogIndexByID(questId)
    if not questLogIndex or questLogIndex == 0 then
        Questie.Debug(Questie.DEBUG_INFO, "Quest", questId, "is no longer in the quest log, skipping accept logic")
        return
    end

    -- Acceptance side effects require valid cached objectives. Events, the quick retry and the shared fallback
    -- all return here; the state guard above ensures acceptance is completed only once.
    local cacheMiss, _ = QuestLogCache.CheckForChanges({[questId] = true})
    if cacheMiss then
        -- if cacheMiss, no need to check changes as only 1 questId
        Questie.Debug(Questie.DEBUG_INFO, "Objectives are not cached yet")
        if (not isRetry) then
            -- Keep the quick retry for ordinary load delays; the shared fallback covers silence after it fails.
            _ScheduleQuestLogRetry()
            C_Timer.After(0.5, function()
                -- A removed/re-accepted quest has a different lifecycle, even with the same ID.
                if questLog[questId] == pending then
                    _QuestEventHandler:HandleQuestAccepted(questId, true)
                end
            end)
        end
        return
    end

    Questie.Debug(Questie.DEBUG_INFO, "Objectives are correct. Calling accept logic. quest:", questId)
    questLog[questId].state = QUEST_LOG_STATES.QUEST_ACCEPTED
    QuestieQuest:SetObjectivesDirty(questId)

    QuestieJourney:AcceptQuest(questId)
    if isRetry then
        _QueueTrackerUpdate()
    end
    QuestieAnnounce:AcceptedQuest(questId)

    QuestieAPI.PropagateQuestUpdate(questId, {}, QuestieAPI.Enums.QuestUpdateTriggerReason.QUEST_ACCEPTED)

    local isLastIslePhase = Questie.db.global.isleOfQuelDanasPhase == IsleOfQuelDanas.MAX_ISLE_OF_QUEL_DANAS_PHASES
    if Expansions.Current >= Expansions.Tbc and (not isLastIslePhase) and IsleOfQuelDanas.CheckForActivePhase(questId) then
        QuestieQuest:SmoothReset()
    else
        QuestLifecycle:AcceptQuest(questId)

        if Questie.db.profile.autoAccept.enabled and (not AutoQuesting.IsModifierHeld()) and ImmersionFrame and ImmersionFrame:IsShown() then
            ImmersionFrame:Hide()
        end
    end

    -- The local player now has this quest, so stop drawing it as a party member's objective.
    QuestiePartyObjectives:ScheduleUpdate(questId)
end

--- Fires when a quest is turned in
---@param questId number
---@param xpReward number
---@param moneyReward number
function QuestEventHandler.QuestTurnedIn(questId, xpReward, moneyReward)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_TURNED_IN", xpReward, moneyReward, questId)

    if questLog[questId] and questLog[questId].lateTurnInExpected then
        -- The late event of a quest MarkQuestAsAbandoned found flagged completed and turned in already. Running it
        -- again would repeat the Journey entry and the announcement. Only that turn-in is skipped, once: a later one
        -- of the same quest is real, e.g. a repeatable turned in without being accepted.
        questLog[questId] = nil
        return
    end

    if questLog[questId] and questLog[questId].timer then
        -- Cancel the timer so the quest is not marked as abandoned
        questLog[questId].timer:Cancel()
        questLog[questId].timer = nil
    end

    Questie.Debug(Questie.DEBUG_INFO, "Quest:", questId, "was turned in and is completed")

    if questLog[questId] then
        -- There are quests which you just turn in so there is no preceding QUEST_ACCEPTED event and questLog[questId]
        -- is empty
        questLog[questId].state = QUEST_LOG_STATES.QUEST_TURNED_IN
    end

    local parentQuest = QuestieDB.QueryQuestSingle(questId, "parentQuest")

    if parentQuest and parentQuest > 0 then
        -- Quests like "The Warsong Reports" have child quests which are just turned in. These child quests only
        -- fire QUEST_TURNED_IN + QUEST_LOG_UPDATE
        Questie.Debug(Questie.DEBUG_DEVELOP, "Quest:", questId, "Has a Parent Quest - do a full Quest Log check")
        lastMarkerQuestEventTime = GetTime()
    end

    local _, _, _, quality, _, itemID = GetQuestLogRewardInfo(GetNumQuestLogRewards(questId), questId)

    if itemID ~= nil and quality == Enum.ItemQuality.Standard then
        Questie.Debug(Questie.DEBUG_DEVELOP, "Quest:", questId, "Received a possible Quest Item - do a full Quest Log check")
        lastMarkerQuestEventTime = GetTime()
    end

    -- Ends the acceptance before the quest leaves QuestLogCache, so no deferred work reads the cache for it after
    QuestLifecycle:CompleteQuest(questId)
    QuestLogCache.RemoveQuest(questId)
    QuestieAPI.PropagateQuestUpdate(questId, {}, QuestieAPI.Enums.QuestUpdateTriggerReason.QUEST_TURNED_IN)

    QuestieJourney:CompleteQuest(questId)
    QuestieAnnounce:CompletedQuest(questId)
    CompletedQuests.ScheduleUpdate()

    -- The local player no longer has this quest; a party member helping out may still need it.
    QuestiePartyObjectives:ScheduleUpdate(questId)
end

--- Fires when a quest is removed from the quest log. This includes turning it in and abandoning it.
---@param questId number
function QuestEventHandler.QuestRemoved(questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_REMOVED", questId)

    if (not questLog[questId]) then
        questLog[questId] = {}
    end

    -- The party members don't care whether a quest was turned in or abandoned, so we can just broadcast here
    Questie:SendMessage("QC_ID_BROADCAST_QUEST_REMOVE", questId)

    -- QUEST_TURNED_IN was called before QUEST_REMOVED --> quest was turned in
    if questLog[questId].state == QUEST_LOG_STATES.QUEST_TURNED_IN then
        Questie.Debug(Questie.DEBUG_INFO, "Quest:", questId, "was turned in before. Nothing do to.")
        questLog[questId] = nil
        -- The game usually adds the quest to its completed ones only now. In the other order, QuestTurnedIn does this.
        CompletedQuests.ScheduleUpdate()
        return
    end

    -- QUEST_REMOVED can fire before QUEST_TURNED_IN. If QUEST_TURNED_IN is not called after X seconds the quest
    -- was abandoned
    questLog[questId] = {
        state = QUEST_LOG_STATES.QUEST_REMOVED,
        -- Kept when QUEST_TURNED_IN comes after: the quest has left the game's log, so a scan finding it there again
        -- has found a new acceptance.
        leftLog = true,
        -- For the abandon check. Questie can learn from the game's list that the quest is completed before it, from
        -- CompletedQuests if the quest is unknown to QuestieDB, or from SmoothReset.
        wasCompletedBefore = Questie.db.char.complete[questId],
        timer = C_Timer.NewTicker(1, function()
            _QuestEventHandler:MarkQuestAsAbandoned(questId)
        end, 1)
    }
end

---@param questId number
function _QuestEventHandler:MarkQuestAsAbandoned(questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "QuestEventHandler:MarkQuestAsAbandoned")
    if questLog[questId] and questLog[questId].state == QUEST_LOG_STATES.QUEST_REMOVED then
        -- Forever can report QUEST_TURNED_IN seconds or a minute after QUEST_REMOVED, or not at all. The server flags a
        -- turned-in quest completed by QUEST_REMOVED; an abandoned one stays unflagged. A quest that was already completed
        -- when it was removed cannot be told apart by the flag, so it keeps the abandon path.
        if QuestieCompat.IsQuestFlaggedCompleted(questId) and not questLog[questId].wasCompletedBefore then
            Questie.Debug(Questie.DEBUG_INFO, "Quest:", questId, "is flagged completed: turned in")
            QuestEventHandler.QuestTurnedIn(questId)
            questLog[questId].lateTurnInExpected = true
            return
        end

        Questie.Debug(Questie.DEBUG_INFO, "Quest:", questId, "was abandoned")

        -- As for a turn-in: the acceptance ends before the quest leaves QuestLogCache
        QuestLifecycle:AbandonQuest(questId)
        QuestLogCache.RemoveQuest(questId)
        questLog[questId] = nil

        QuestieAPI.PropagateQuestUpdate(questId, {}, QuestieAPI.Enums.QuestUpdateTriggerReason.QUEST_ABANDONED)

        AvailableQuests.ResetLastNpcGuid()
        QuestieJourney:AbandonQuest(questId)
        if Expansions.Current >= Expansions.Cata then
            AutoCompleteFrame.HideIfShowing(questId)
        end
        QuestieAnnounce:AbandonedQuest(questId)

        -- The local player no longer has this quest; a party member may still need it.
        QuestiePartyObjectives:ScheduleUpdate(questId)
    end
end

---Fires when the quest log changed in any way. This event fires very often!
function QuestEventHandler.QuestLogUpdate()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_LOG_UPDATE")

    -- Pending accepts must keep retrying after the initial timer, including beyond the marker window.
    for questId, data in pairs(questLog) do
        if not data.state then
            _QuestEventHandler:HandleQuestAccepted(questId, true)
        end
    end

    local now = GetTime()
    if lastMarkerQuestEventTime > 0 and (now - lastMarkerQuestEventTime) > MARKER_EVENT_TIMEFRAME then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_LOG_UPDATE - No recent marker; skipping objective scan")
        _QuestEventHandler:UpdateAllQuests(false, true)
    else
        _QuestEventHandler:UpdateAllQuests(true)
    end

    -- Don't update tracker if we're in a pet battle
    if Expansions.Current >= Expansions.MoP and Questie.db.profile.hideTrackerInPetBattles and C_PetBattles and C_PetBattles.IsInBattle() then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] Skipped tracker update - in pet battle")
        return
    end

    -- Native membership and loading titles can change even when no objective scan is needed.
    -- The tracker compares its quest data and skips the layout when nothing changed.
    _QueueTrackerUpdate(true)
end

--- Fires whenever a quest objective progressed
---@param questId number
function QuestEventHandler.QuestWatchUpdate(questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_WATCH_UPDATE", questId)

    -- We do a full scan even though we have the questId because many QUEST_WATCH_UPDATE can fire before
    -- a QUEST_LOG_UPDATE. Also not every QUEST_WATCH_UPDATE gets a single QUEST_LOG_UPDATE and doing a full
    -- scan is less error prone
    lastMarkerQuestEventTime = GetTime()
end

---Some Quests are not turned in at an NPC or object. QUEST_AUTOCOMPLETE is fired for these quests.
---Good quest to test this: https://www.wowhead.com/quest=24502/necessary-roughness
---@param questId number
function QuestEventHandler.QuestAutoComplete(questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] QUEST_AUTOCOMPLETE", questId)

    if Questie.db.profile.trackerEnabled then
        QuestieCombatQueue:Queue(WatchFrameHook.Hide)
        AutoCompleteFrame.ShowAutoComplete(questId)
    end
end

--- Fires for any achievement or quest criteria progress, hundreds of times per session. Criteria-tree objectives,
--- e.g. Forever's duel and emote quests, progress with only this event and QUEST_LOG_UPDATE. It is a marker only while
--- such an objective is unfinished, so other sessions do not rescan the quest log more often.
function QuestEventHandler.CriteriaUpdate()
    if QuestLogCache.HasUnfinishedCriteriaObjective() then
        lastMarkerQuestEventTime = GetTime()
    end
end

--- Fires when an objective changed in the quest log of the unitTarget. The required data is not available yet though
---@param unitTarget string
function QuestEventHandler.UnitQuestLogChanged(unitTarget)
    if unitTarget ~= "player" then
        return
    end

    lastMarkerQuestEventTime = GetTime()
end

---True once Questie has finished accepting the quest: objectives loaded and accept side effects ran.
---Quests in the native log at login count as accepted. Independent of QuestieDB.
---@param questId QuestId
---@return boolean
function QuestEventHandler.IsQuestAccepted(questId)
    local entry = questLog[questId]
    return entry ~= nil and entry.state == QUEST_LOG_STATES.QUEST_ACCEPTED
end

--- This is for debugging of #6734
function QuestEventHandler.GetQuestLogStates()
    return questLog
end

---Reconciles native quest membership and, unless onlyCheckMembership, accepted quests' objective changes.
---@param doRetryWithoutChanges boolean @Start the initial retry window even if the first scan has no changes
---@param onlyCheckMembership boolean? @Read native membership without scanning already accepted quests' objectives
function _QuestEventHandler:UpdateAllQuests(doRetryWithoutChanges, onlyCheckMembership)
    Questie.Debug(Questie.DEBUG_INFO, onlyCheckMembership and "Checking questlog membership" or "Running full questlog check")
    -- Cancel only when a scan actually runs. Cancelling on every incoming event would lose recovery when
    -- QuestLogUpdate skips the scan because its marker expired. This also covers scans started by other callers.
    if questLogRetryTimer and not onlyCheckMembership then
        questLogRetryTimer:Cancel()
        questLogRetryTimer = nil
    end
    local questIdsToCheck = {}
    local pendingAccept = false

    -- TODO replace with a ready table so no need to generate at each call
    for questId, data in pairs(questLog) do
        if data.state == QUEST_LOG_STATES.QUEST_ACCEPTED and not onlyCheckMembership then
            questIdsToCheck[questId] = true
        elseif not data.state then
            -- HandleQuestAccepted owns these entries until their first valid objective load finishes.
            -- They are excluded from questIdsToCheck, so this scan cannot report their cache misses.
            pendingAccept = true
        end
    end

    local cacheMiss, changes, _, questIdsUnlisted = QuestLogCache.CheckForChanges(questIdsToCheck)
    -- A quest can join the game's log without a QUEST_ACCEPTED Questie saw: the server's quest log arrived after
    -- startup filled the cache, or the accept fired before the event was registered. Adopt it as at login, without a
    -- Journey entry or announcement: Questie cannot tell a missed accept from a quest the log already had.
    -- A quest turned in after its QUEST_REMOVED keeps its entry, e.g. for a late QUEST_TURNED_IN, and can be adopted
    -- too. Between a QUEST_TURNED_IN and its QUEST_REMOVED the quest is still in the log: it is not adopted again.
    local adopted = {}
    for questId in pairs(questIdsUnlisted or {}) do
        local entry = questLog[questId]
        if not entry or (entry.state == QUEST_LOG_STATES.QUEST_TURNED_IN and entry.leftLog) then
            adopted[questId] = true
        end
    end
    if next(adopted) then
        QuestEventHandler.InitQuestLogStates(adopted)
        local adoptedCacheMiss, adoptedChanges = QuestLogCache.CheckForChanges(adopted)
        cacheMiss = cacheMiss or adoptedCacheMiss
        for questId, objIds in pairs(adoptedChanges) do
            changes[questId] = objIds
        end
    end
    -- A successful accepted-quest scan does not mean pending accepts are ready. Keep the fallback for either
    -- case; otherwise a new quest could remain title-only forever if Blizzard sends no further event.
    if cacheMiss or pendingAccept then
        _ScheduleQuestLogRetry()
    elseif not onlyCheckMembership then
        questLogRetryDelay = MARKER_EVENT_TIMEFRAME
    end

    if next(changes) then
        for questId, objIds in pairs(changes) do
            Questie.Debug(Questie.DEBUG_INFO, "Quest:", questId, "will be updated")
            QuestieQuest:SetObjectivesDirty(questId)

            QuestieNameplate:UpdateNameplate()
            if ActiveQuests.Get(questId) then
                QuestLifecycle:UpdateQuest(questId)
                -- Party members' objectives are drawn for the objectives the local player finished
                QuestiePartyObjectives:ScheduleUpdate(questId)
            elseif QuestieDB.GetQuest(questId) then
                -- Not in the player's quest log: adopted above, or not in the cache right after login (e.g. the API is
                -- really slow). AdoptQuest adds and draws it as at login, completion included, so no UpdateQuest here.
                Questie.Debug(Questie.DEBUG_INFO, "Quest:", questId, "is not in the player's quest log, but is in the questLog of QuestEventHandler")
                QuestLifecycle:AdoptQuest(questId)
                -- The local player now has this quest, so stop drawing it as a party member's objective.
                QuestiePartyObjectives:ScheduleUpdate(questId)
            elseif not (Questie.IsSoD or Questie.IsForever) then
                Questie.Error("Quest", questId, "is not in the player's quest log and not in the QuestDB. Please report this on Github or Discord!")
            end
            QuestieTracker.UpdateQuestLines(questId)

            QuestieAPI.PropagateQuestUpdate(questId, objIds, QuestieAPI.Enums.QuestUpdateTriggerReason.QUEST_UPDATED)
        end
        JourneyWindow.Refresh() -- A quest can be ready to turn in now
        QuestieCombatQueue:Queue(function()
            C_Timer.After(1.0, function()
                -- Don't update tracker if we're in a pet battle
                if Expansions.Current >= Expansions.MoP and Questie.db.profile.hideTrackerInPetBattles and C_PetBattles and C_PetBattles.IsInBattle() then
                    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] Skipped UnitQuestLogChanged tracker update - in pet battle")
                    return
                end
                QuestieTracker:Update()
            end)
        end)
    else
        Questie.Debug(Questie.DEBUG_INFO, "Nothing to update")
    end

    if cacheMiss or next(changes) or (doRetryWithoutChanges and lastMarkerQuestEventTime == 0) then
        -- Loading or real progress extends the window; unchanged scans must not keep it open forever.
        lastMarkerQuestEventTime = GetTime()
    end
end

local lastTimeQuestRelatedFrameClosedEvent = -1
--- Blizzard does not fire any event when quest items are received or retrieved from sources other than looting.
--- So we hook events which fires once or twice after closing certain frames and do a full quest log check.
function _QuestEventHandler:QuestRelatedFrameClosed(event)
    local now = GetTime()
    -- Don't do update if event fired twice
    if lastTimeQuestRelatedFrameClosedEvent ~= now then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event]", event)

        lastTimeQuestRelatedFrameClosedEvent = now
        _QuestEventHandler:UpdateAllQuests(false)

        -- Don't update tracker if we're in a pet battle
        if Expansions.Current >= Expansions.MoP and Questie.db.profile.hideTrackerInPetBattles and C_PetBattles and C_PetBattles.IsInBattle() then
            Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] Skipped QuestRelatedFrameClosed tracker update - in pet battle")
            return
        end

        QuestieTracker:Update()
    end
end

function QuestEventHandler.ReputationChange()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] CHAT_MSG_COMBAT_FACTION_CHANGE")

    -- Reputational quest progression doesn't fire UNIT_QUEST_LOG_CHANGED event, only QUEST_LOG_UPDATE event.
    lastMarkerQuestEventTime = GetTime()
end

-- Spell objectives; Runes in SoD count as recipes because "Engraving" is a profession?
function QuestEventHandler.NewRecipeLearned()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] NEW_RECIPE_LEARNED (QuestEventHandler)")

    -- If this event is related to a spell objective, a QUEST_LOG_UPDATE will be fired afterwards
    lastMarkerQuestEventTime = GetTime()
end

function QuestEventHandler.CurrencyDisplayUpdate()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] CURRENCY_DISPLAY_UPDATE (QuestEventHandler)")

    -- We want to make sure we are doing a full quest log scan, when the currency changed. There are quests which reward a currency and this
    -- currency is also a quest objective.
    lastMarkerQuestEventTime = GetTime()
end

function QuestEventHandler.PlayerInteractionManagerFrameHide(eventType)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[Quest Event] PLAYER_INTERACTION_MANAGER_FRAME_HIDE", eventType)

    local eventName
    if eventType == 1 then
        eventName = "TRADE_CLOSED"
    elseif eventType == 5 then
        eventName = "MERCHANT_CLOSED"
    elseif eventType == 8 then
        eventName = "BANKFRAME_CLOSED"
    elseif eventType == 10 then
        eventName = "GUILDBANKFRAME_CLOSED"
    elseif eventType == 12 then
        eventName = "VENDOR_CLOSED"
    elseif eventType == 17 then
        eventName = "MAIL_CLOSED"
    elseif eventType == 21 then
        eventName = "AUCTION_HOUSE_CLOSED"
    else
        -- Unknown events are simply ignored
        return
    end

    _QuestEventHandler:QuestRelatedFrameClosed(eventName)
end
