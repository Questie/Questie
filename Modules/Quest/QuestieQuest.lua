---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class QuestieQuest
local QuestieQuest = QuestieLoader:CreateModule("QuestieQuest")
QuestieQuest.private = QuestieQuest.private or {}
---@class QuestieQuestPrivate
local _QuestieQuest = QuestieQuest.private
-------------------------
--Import modules.
-------------------------
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type QuestieReputation
local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
---@type SecretUnitTooltipCache
local SecretUnitTooltipCache = QuestieLoader:ImportModule("SecretUnitTooltipCache")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type QuestieDBMIntegration
local QuestieDBMIntegration = QuestieLoader:ImportModule("QuestieDBMIntegration")
---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type MapDrawQueue
local MapDrawQueue = QuestieLoader:ImportModule("MapDrawQueue")
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@type QuestiePartyObjectives
local QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
---@type QuestiePolygon
local QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")
---@type QuestieFramePool
local QuestieFramePool = QuestieLoader:ImportModule("QuestieFramePool")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type QuestieAnnounce
local QuestieAnnounce = QuestieLoader:ImportModule("QuestieAnnounce")
---@type QuestieMenu
local QuestieMenu = QuestieLoader:ImportModule("QuestieMenu")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type AvailableQuests
local AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
---@type Phasing
local Phasing = QuestieLoader:ImportModule("Phasing")
---@type QuestFinisher
local QuestFinisher = QuestieLoader:ImportModule("QuestFinisher")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
---@type CommsVisibility
local CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
---@type JourneyWindow
local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")

--We should really try and squeeze out all the performance we can, especially in this.
local tostring = tostring;
local tinsert = table.insert;
local pairs = pairs;
local coYield = coroutine.yield;

local NOP_FUNCTION = function() end

-- forward declaration
local _UnloadAlreadySpawnedIcons
local _RegisterObjectiveTooltips, _DetermineIconsToDraw, _GetIconsSortedByDistance
local _DrawObjectiveIcons, _DrawObjectiveWaypoints

---A row can finish and reopen while the same quest is still active. Its new draw owns a different spawn record.
---Party draws have their own objective and do not depend on the local quest's completion.
---@param acceptance Acceptance?
---@param objective QuestObjective
---@param data QuestObjectiveIconData?
---@return boolean
local function _ShouldStopDrawing(acceptance, objective, data)
    if objective.Completed then return true end
    if data then
        local spawn = objective.AlreadySpawned[data.AlreadySpawnedId]
        if not spawn or spawn.data ~= data then return true end
    end
    if not acceptance then return false end
    return not ActiveQuests.IsRetained(acceptance) or (acceptance.quest ~= nil and acceptance.quest.WasComplete == true)
end

---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")

-- this variable defines how many operations to run (batched at a time) before yielding for a frame.
-- 1 would mean yielding every operation (so lower = slower but less lag)
-- this variable is not a hard limit when invoked, but rather a guideline;
-- each code block may put a modifier on it, for instance 10x  if the loop is lightweight
local TICKS_PER_YIELD = 60

if Questie.IsHardcore then
    -- The addon timing restrictions from the Blizzard watchdog are much higher for HC servers.
    -- Therefore we need a quite low tick rate to make sure we don't get bitten on less performant machines.
    TICKS_PER_YIELD = 30
end

function QuestieQuest:Initialize()
    Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest]: Getting all completed quests")
    Questie.db.char.complete = QuestieCompat.GetQuestsCompleted()

    QuestieProfessions:Update()
    QuestieReputation:Update(true)
end

---@param category AutoBlacklistString
function QuestieQuest.ResetAutoblacklistCategory(category)
    Questie.Debug(Questie.DEBUG_SPAM, "[QuestieQuest]: Resetting autoblacklist category", category)
    for questId, questCategory in pairs(QuestieDB.autoBlacklist) do
        if questCategory == category then
            QuestieDB.autoBlacklist[questId] = nil
        end
    end
end

function QuestieQuest.ToggleAvailableQuests(showIcons)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:ToggleAvailableQuests] showIcons:", showIcons)

    ThreadLib.ThreadCallbackInstant(
        function()
            QuestieQuest:GetAllQuestIds() -- add notes that weren't added from previous hidden state
        end,
        function()
            AvailableQuests.CalculateAndDrawAll(function()
                ThreadLib.ThreadInstant(function()
                    if showIcons then
                        MapIconVisibility.ShowQuestIcons()
                    else
                        MapIconVisibility.HideQuestIcons()
                    end
                end)
            end)
        end
    )
end

function QuestieQuest:ToggleNotes(showIcons)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:ToggleNotes] showIcons:", showIcons)

    ThreadLib.ThreadCallbackInstant(
        function()
            QuestieQuest:GetAllQuestIds() -- add notes that weren't added from previous hidden state
        end,
        function()
            ThreadLib.ThreadInstant(function()
                if showIcons then
                    MapIconVisibility.ShowQuestIcons()
                    MapIconVisibility.ShowManualIcons()
                else
                    MapIconVisibility.HideQuestIcons()
                    MapIconVisibility.HideManualIcons()
                end
            end)
        end
    )
end

function QuestieQuest:ClearAllNotes()
    QuestiePolygon.Reset()
    for _, acceptance in ActiveQuests.Iterate() do
        local quest = acceptance.quest
        -- A quest the database lacks has no objectives, but the other quests still need their cleanup
        if quest then
            for _, s in pairs(quest.Objectives) do
                s.AlreadySpawned = {}
            end

            if next(quest.SpecialObjectives) then
                for _, s in pairs(quest.SpecialObjectives) do
                    s.AlreadySpawned = {}
                end
            end
        end
    end

    local yieldCount = 0
    for _, frameList in pairs(QuestieMap.questIdFrames) do
        for _, frameName in pairs(frameList) do
            local icon = _G[frameName]
            if icon and icon.Unload then
                QuestieFramePool:UnloadFrame(icon)
                yieldCount = yieldCount + 1
                if yieldCount >= (TICKS_PER_YIELD / 6) then
                    yieldCount = 0
                    coYield()
                end
            end
        end
    end

    QuestieMap.questIdFrames = {}
end

function QuestieQuest:ClearAllToolTips()
    for _, acceptance in ActiveQuests.Iterate() do
        local quest = acceptance.quest
        -- A quest the database lacks has no objectives, but the other quests still need their cleanup
        if quest then
            if quest.Objectives then
                for _, objective in pairs(quest.Objectives) do
                    if objective.hasRegisteredTooltips then
                        objective.hasRegisteredTooltips = false
                    end

                    if objective.registeredItemTooltips then
                        objective.registeredItemTooltips = false
                    end
                end
            end

            if quest.ObjectiveData then
                for _, objective in pairs(quest.ObjectiveData) do
                    if objective.hasRegisteredTooltips then
                        objective.hasRegisteredTooltips = false
                    end

                    if objective.registeredItemTooltips then
                        objective.registeredItemTooltips = false
                    end
                end
            end

            if next(quest.SpecialObjectives) then
                for _, objective in pairs(quest.SpecialObjectives) do
                    if objective.hasRegisteredTooltips then
                        objective.hasRegisteredTooltips = false
                    end

                    if objective.registeredItemTooltips then
                        objective.registeredItemTooltips = false
                    end
                end
            end
        end
    end

    QuestieTooltips.lookupByKey = {}
    QuestieTooltips.lookupKeyByQuestId = {}
    SecretUnitTooltipCache.Invalidate()
end

-- This is only needed for SmoothReset(), normally special objectives don't need to update
---@param questId number
local function _UpdateSpecials(questId)
    local quest = QuestieDB.GetQuest(questId)
    local acceptance = ActiveQuests.Get(questId)
    if quest and acceptance and next(quest.SpecialObjectives) then
        for _, objective in pairs(quest.SpecialObjectives) do
            ThreadLib.ThreadInstant(function()
                if (not ActiveQuests.IsCurrent(acceptance)) then
                    return
                end
                QuestieQuest:PopulateObjective(quest, 0, objective, true, acceptance)
            end)
        end
    end
end

---Rebuild notes and coalesce repeated reset requests. Rebuild party draws after the final pass drains the map draw queue.
function QuestieQuest:SmoothReset()
    QuestiePolygon.Reset()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:SmoothReset]")
    if QuestieQuest._isResetting then
        QuestieQuest._resetAgain = true
        return
    end
    QuestieQuest._isResetting = true
    QuestieQuest._resetNeedsAvailables = false

    -- bit of a hack (there has to be a better way to do logic like this
    QuestieDBMIntegration:ClearAll()
    local restQuestIds, restIndex
    local stepTable = {
        function()
            -- Wait until game cache has quest log okay.
            return QuestLogCache.TestGameCache()
        end,
        function()
            return MapDrawQueue.IsEmpty() -- wait until draw queue is finished
        end,
        function()
            QuestieQuest._clearAllNotesDone = false
            ThreadLib.ThreadCallbackInstant(function()
                QuestieQuest:ClearAllNotes()
            end, function()
                QuestieQuest._clearAllNotesDone = true
            end)
            QuestieQuest:ClearAllToolTips()
            return true
        end,
        function()
            return QuestieQuest._clearAllNotesDone == true
        end,
        function()
            QuestieMenu:OnLogin(true) -- remove icons
            return true
        end,
        function()
            return MapDrawQueue.IsEmpty() -- wait until draw queue is finished
        end,
        function()
            -- reset quest log. Derived completion goes too: UpdateQuest below rebuilds it from the quest log.
            for _, acceptance in ActiveQuests.Iterate() do
                if acceptance.quest then
                    acceptance.quest.WasComplete = nil
                    acceptance.quest.isComplete = nil
                end
            end
            ActiveQuests.Reset()

            --- reset the blacklist
            QuestieDB.autoBlacklist = {}

            -- make sure complete db is correct
            Questie.db.char.complete = QuestieCompat.GetQuestsCompleted()
            QuestieProfessions:Update()
            QuestieReputation:Update(true)

            QuestieQuest:GetAllQuestIdsNoObjectives()
            restQuestIds, restIndex = {}, 1
            for questId in ActiveQuests.Iterate() do
                restQuestIds[#restQuestIds + 1] = questId
            end
            return true
        end,
        function()
            QuestieMenu:OnLogin()
            return true
        end,
        function()
            QuestieQuest._resetNeedsAvailables = true
            AvailableQuests.CalculateAndDrawAll(function() QuestieQuest._resetNeedsAvailables = false end)
            return true
        end,
        function()
            for _ = 1, 64 do
                local questId = restQuestIds[restIndex]
                if questId then
                    restIndex = restIndex + 1
                    -- Spread over several ticks, so a quest can leave the quest log meanwhile
                    if ActiveQuests.Get(questId) then
                        -- As AddToQuestLog: a quest missing its source item gets an objective for it
                        QuestieQuest:CheckQuestSourceItem(questId, true)
                        QuestieQuest:UpdateQuest(questId)
                        _UpdateSpecials(questId)
                    end
                else
                    QuestieCombatQueue:Queue(function()
                        C_Timer.After(2.0, function()
                            QuestieTracker.QueueUpdate()
                        end)
                    end)
                    break
                end
            end
            return restIndex > #restQuestIds
        end,
        function()
            return (not QuestieQuest._resetNeedsAvailables) and MapDrawQueue.IsEmpty()
        end,
        function()
            QuestieQuest._isResetting = nil
            if QuestieQuest._resetAgain then
                QuestieQuest._resetAgain = nil
                QuestieQuest:SmoothReset()
            else
                -- The reset unloaded party icons too. Changed settings may now let a previously blocked objective fit.
                QuestiePartyObjectives:Update()
            end
            return true
        end
    }
    local step = 1
    local ticker
    ticker = C_Timer.NewTicker(0.01, function()
        if stepTable[step]() then
            step = step + 1
            if not stepTable[step] then
                ticker:Cancel()
            end
        end
        if QuestieQuest._resetAgain and not QuestieQuest._resetNeedsAvailables then -- we can stop the current reset
            ticker:Cancel()
            QuestieQuest._resetAgain = nil
            QuestieQuest._isResetting = nil
            QuestieQuest:SmoothReset()
        end
    end)
end

---@param questId number
---@return boolean @true if the local player is tracking this quest (independent of any option)
function QuestieQuest:IsQuestTracked(questId)
    -- When the Questie tracker is disabled the AutoUntrackedQuests / TrackedQuests tables are
    -- never kept in sync: the AddQuestWatch / RemoveQuestWatch hooks that maintain them live in
    -- QuestieTracker:HookBaseTracker(), which only runs past the trackerEnabled gate in
    -- QuestieTracker.Initialize(). With the tracker off those tables go stale (an empty
    -- AutoUntrackedQuests reads as "everything tracked"), so the "Hide icons of untracked quests"
    -- map filter stops following what the player is actually watching. In that case the player is
    -- tracking through the default Blizzard tracker, so defer to the live quest-watch state.
    if not Questie.db.profile.trackerEnabled then
        return QuestieCompat.IsQuestWatched(QuestieCompat.GetQuestLogIndexByID(questId)) and true or false
    end

    local autoWatch = Questie.db.profile.autoTrackQuests
    local trackedAuto = autoWatch and (not Questie.db.char.AutoUntrackedQuests or not Questie.db.char.AutoUntrackedQuests[questId])
    local trackedManual = not autoWatch and (Questie.db.char.TrackedQuests and Questie.db.char.TrackedQuests[questId])
    return (trackedAuto or trackedManual) and true or false
end

---@param questId number
---@return boolean
function QuestieQuest:ShouldShowQuestNotes(questId)
    if not Questie.db.profile.hideUntrackedQuestsMapIcons then
        return true
    end

    return QuestieQuest:IsQuestTracked(questId)
end

---Whether a quest is ready to turn in, including legacy objective-based completion. A failed quest is never ready.
---@param quest Quest
---@return boolean
function QuestieQuest.IsReadyToTurnIn(quest)
    local complete = quest:IsComplete()
    return complete == 1 or (complete == 0 and quest.isComplete == true)
end

---Whether a completed quest keeps its turn-in pin and tooltip while untracked quests are hidden.
---@param questId QuestId
---@return boolean
function QuestieQuest.KeepsUntrackedTurnIn(questId)
    if not Questie.db.profile.showUntrackedTurnInIcons then
        return false
    end
    local quest = QuestieDB.GetQuest(questId)
    return quest ~= nil and QuestieQuest.IsReadyToTurnIn(quest)
end

---Hides or shows the icons of a quest, also those of party members who have it when the player doesn't.
---@param questId QuestId
local function _UpdateIconVisibility(questId)
    for _, icon in pairs(QuestieMap:GetFramesForQuest(questId)) do
        if icon:ShouldBeHidden() then
            icon:FakeHide()
        else
            icon:FakeShow()
        end
    end
end

---Hides a quest from the map until the player shows it again, whatever happens to it.
---@param questId QuestId
function QuestieQuest:HideQuest(questId)
    Questie.db.char.hidden[questId] = true
    -- Removing an available quest leaves party markers in place. Apply the hidden flag to those too.
    _UpdateIconVisibility(questId)
    if not ActiveQuests.Get(questId) then
        AvailableQuests.RemoveQuest(questId)
    end
    CommsVisibility:ScheduleSnapshot("HIDE_QUEST")
    JourneyWindow.Refresh()
end

---@param questId QuestId
function QuestieQuest:UnhideQuest(questId)
    Questie.db.char.hidden[questId] = nil
    CommsVisibility:ScheduleSnapshot("UNHIDE_QUEST")

    _UpdateIconVisibility(questId)
    if (not ActiveQuests.Get(questId)) then
        AvailableQuests.CalculateAndDrawAll()
    end
    JourneyWindow.Refresh()
end

---Whether the client still lists an unfinished objective, including rows the database does not map.
---Completion inferred from mapped objectives alone must not override such a row.
---@param objectives table<ObjectiveIndex, QuestLogCacheObjectiveData>? @The quest's cached native rows
---@return boolean
local function _HasUnfinishedNativeObjective(objectives)
    for _, objective in pairs(objectives or {}) do
        if not objective.finished then
            return true
        end
    end
    return false
end

---Whether mapped objectives can supply a missing completion flag on legacy clients. On Forever the cache
---already handles the empty-row exceptions, so the map must respect its incomplete result.
---@param quest Quest
---@param questLogEntry? QuestLogCacheData @Borrowed, read-only snapshot. Omit to look up the latest entry.
---@return boolean allFinished @False with no mapped objectives, a sequenced quest or any unfinished native row.
---@return number numCompleteObjectives @Finished mapped objectives, even when a native row prevents completion.
local function _AreAllObjectivesFinished(quest, questLogEntry)
    local numCompleteObjectives = 0
    if (not quest.Objectives) or #quest.Objectives == 0 then
        return false, numCompleteObjectives
    end

    for i = 1, #quest.Objectives do
        if quest.Objectives[i] and quest.Objectives[i].Completed == true then
            numCompleteObjectives = numCompleteObjectives + 1
        end
    end

    if Questie.IsForever or numCompleteObjectives ~= #quest.Objectives or QuestieCompat.IsQuestSequenced(quest.Id) then
        return false, numCompleteObjectives
    end
    questLogEntry = questLogEntry or QuestLogCache.TryGetQuest(quest.Id)
    return not _HasUnfinishedNativeObjective(questLogEntry and questLogEntry.objectives), numCompleteObjectives
end

---When the quest flag is 0, keep an earlier turn-in only while the native rows still justify it.
---A hidden quest can have turn-in readiness without having started its completion cleanup.
---@param quest Quest
---@return boolean
function QuestieQuest.HasLostCompletion(quest)
    if not (quest.WasComplete or quest.isComplete) then return false end

    local entry = QuestLogCache.TryGetQuest(quest.Id)
    if not (entry and entry.objectives and next(entry.objectives)) then return true end
    local finished = _AreAllObjectivesFinished(quest, entry)
    return not finished
end

---Tracking can change during cleanup. Only restore tooltips for turn-ins that should still be visible.
---@param quest Quest
local function _AddVisibleFinisher(quest)
    if QuestieQuest:ShouldShowQuestNotes(quest.Id) or QuestieQuest.KeepsUntrackedTurnIn(quest.Id) then
        QuestFinisher.AddFinisher(quest)
    end
end

---On the first completion remove local icons, keeping the tooltips and party icons. Further updates wait for that unload.
---Once it finishes, AddFinisher can restore a missing turn-in without another cleanup.
---@param quest Quest
---@param wasComplete boolean? @Completion state captured before refreshing the quest from the log.
local function _ShowFinisher(quest, wasComplete)
    local questId = quest.Id
    local acceptance = ActiveQuests.Get(questId)
    if not acceptance or acceptance.removingObjectives then return end
    if wasComplete then
        _AddVisibleFinisher(quest)
        return
    end

    -- The quest can be accepted again before either the unload or its callback runs.
    ---@param failed? boolean @ThreadLib passes no arguments on success. A failed unload must retry on the next quest update.
    local function _Finish(failed)
        acceptance.removingObjectives = nil
        if not ActiveQuests.IsRetained(acceptance) then return end
        QuestiePartyObjectives:ScheduleUpdate(questId)
        if failed then
            -- A later incomplete update skips the lifecycle reset once WasComplete is gone.
            quest.WasComplete = nil
            quest.isComplete = nil
        elseif quest.WasComplete and ActiveQuests.IsCurrent(acceptance) then
            _AddVisibleFinisher(quest)
        end
    end

    local function _UnloadLocalObjectives()
        if ActiveQuests.IsRetained(acceptance) then
            QuestieMap.UnloadLocalQuestFrames(questId)
        end
    end

    -- The quest object can be reused on re-acceptance. Keep the pending flag on this acceptance alone.
    acceptance.removingObjectives = true
    ThreadLib.Thread(_UnloadLocalObjectives, 0, nil, _Finish, function() _Finish(true) end)
end

---Untracked quests skip PopulateObjective. A row can finish mid-draw and reopen before retracking,
---so release its buttons and any targets reserved before the draw yielded.
---@param objectives table<ObjectiveIndex, QuestObjective>
local function _UnloadFinishedObjectives(objectives)
    for _, objective in pairs(objectives) do
        if objective.Completed and objective.AlreadySpawned and next(objective.AlreadySpawned) then
            _UnloadAlreadySpawnedIcons(objective)
        end
    end
end

---Draws a logged quest for its current state: its finisher once complete, as available again once failed, else its
---objectives. Resetting a quest that is no longer complete is a lifecycle change, see QuestLifecycle:UpdateQuest.
---@param questId number
function QuestieQuest:UpdateQuest(questId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:UpdateQuest]", questId)

    local quest = QuestieDB.GetQuest(questId)

    if quest and (not Questie.db.char.complete[questId]) then
        local wasComplete = quest.WasComplete
        QuestieQuest:PopulateQuestLogInfo(quest)
        -- Secret unit tooltips prepare progress text ahead of the hover.
        SecretUnitTooltipCache.Invalidate()

        local isComplete = quest:IsComplete()

        Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:UpdateQuest] QuestDB:IsComplete() flag is: " .. isComplete)

        if isComplete == 1 then
            -- Quest is complete
            Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:UpdateQuest] Quest is: Complete!")

            quest.WasComplete = true

            -- Register tooltips for completed quest objectives (synchronous, avoids QuestLogCache race if the quest is abandoned shortly after)
            QuestieQuest.RegisterObjectiveTooltips(quest)
            -- Synchronous too: the broadcast reads QuestLogCache, which a quick turn-in empties before the unload below finishes
            Questie:SendMessage("QC_ID_BROADCAST_QUEST_UPDATE", questId)

            _ShowFinisher(quest, wasComplete)
        elseif isComplete == -1 then
            -- Failed quests should be shown as available again
            Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:UpdateQuest] Quest has: Failed!")

            AvailableQuests.RecreateFailedQuest(quest)

            -- Reset any collapsed quest flags
            if Questie.db.char.collapsedQuests then
                Questie.db.char.collapsedQuests[questId] = nil
            end
        elseif isComplete == 0 then
            -- Legacy clients can leave the quest flag unset after all items have been collected.
            if quest.Objectives and #quest.Objectives > 0 then
                local allObjectivesFinished, numCompleteObjectives = _AreAllObjectivesFinished(quest)

                if allObjectivesFinished then
                    Questie.Debug(Questie.DEBUG_DEVELOP,
                        "[QuestieQuest:UpdateQuest] All Quest Objective(s) are Complete! Manually setting quest to Complete!")

                    quest.WasComplete = true
                    quest.isComplete = true
                    -- An untracked quest had its tooltips removed. Its finisher stays visible, so restore them as above.
                    if QuestieQuest.KeepsUntrackedTurnIn(questId) then
                        QuestieQuest.RegisterObjectiveTooltips(quest)
                    end
                    -- Sent before the unload, as for a complete quest above
                    Questie:SendMessage("QC_ID_BROADCAST_QUEST_UPDATE", questId)

                    _ShowFinisher(quest, wasComplete)
                else
                    Questie.Debug(Questie.DEBUG_DEVELOP,
                        "[QuestieQuest:UpdateQuest] Quest Objective Status is: " ..
                        numCompleteObjectives .. ", out of: " .. #quest.Objectives .. ". No updates required.")

                    -- Keep in-progress notes current, including a finished stage of an incomplete sequenced quest.
                    if QuestieQuest:ShouldShowQuestNotes(questId) then
                        QuestieQuest:UpdateObjectiveNotes(quest)
                    else
                        _UnloadFinishedObjectives(quest.Objectives)
                        _UnloadFinishedObjectives(quest.SpecialObjectives)
                    end
                    Questie:SendMessage("QC_ID_BROADCAST_QUEST_UPDATE", questId)
                end
            end
        end
    end
end

---@param questId number
function QuestieQuest:SetObjectivesDirty(questId)
    local quest = QuestieDB.GetQuest(questId)

    if quest then
        for _, objective in pairs(quest.Objectives) do
            objective.isUpdated = false
        end
    end
end

---Adds a quest the game's quest log lists to Questie's and draws it, as at login: its objectives, or its finisher once
---complete, with the icons the tracker hid kept hidden; a failed quest is drawn as available again. It removes no icons
---drawn before, so a quest already drawn as available needs AvailableQuests.RemoveQuest first.
---@param quest Quest
function QuestieQuest:AddToQuestLog(quest)
    local questId = quest.Id
    local complete = quest:IsComplete()

    -- A log rebuild can see lost progress before QuestLifecycle:UpdateQuest does. Retire the pending
    -- completion work and its spawn reservations before drawing the reopened quest.
    if complete == 0 and QuestieQuest.HasLostCompletion(quest) then
        ActiveQuests.ResetProgress(quest)
        ActiveQuests.Add(questId, quest)
    else
        ActiveQuests.Restore(questId, quest)
    end

    if complete == -1 then
        QuestieQuest:UpdateQuest(questId)
        return
    end

    QuestieQuest:CheckQuestSourceItem(questId, true)
    QuestieQuest:PopulateQuestLogInfo(quest)

    -- Restore HideIcons flags from saved tracker state before spawning icons,
    -- so they are created in the correct hidden/visible state from the start.
    if Questie.db.char.TrackerHiddenQuests[questId] then
        quest.HideIcons = true
    end

    local questIdStr = tostring(questId)
    for _, objective in pairs(quest.Objectives) do
        if Questie.db.char.TrackerHiddenObjectives[questIdStr .. " " .. tostring(objective.Index)] then
            objective.HideIcons = true
        end
    end
    for _, objective in pairs(quest.SpecialObjectives) do
        if Questie.db.char.TrackerHiddenObjectives[questIdStr .. " " .. tostring(objective.Index)] then
            objective.HideIcons = true
        end
    end

    -- Apply the same legacy completion rule at login as in UpdateQuest.
    if complete == 0 and _AreAllObjectivesFinished(quest) then
        quest.isComplete = true
    end

    -- An untracked quest ready to turn in keeps its finisher and tooltips. Its objective icons stay hidden,
    -- see _QuestieFrame.ShouldBeHidden.
    if QuestieQuest:ShouldShowQuestNotes(questId) or QuestieQuest.KeepsUntrackedTurnIn(questId) then
        QuestieQuest:PopulateObjectiveNotes(quest)
    else
        QuestieTooltips:RemoveQuest(questId)
    end
end

-- Run this if you want to re-create the quest log in ActiveQuests.
-- This function needs to be called from within a coroutine.
function QuestieQuest:GetAllQuestIds()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] Getting all quests")

    assert(coroutine.running(), "GetAllQuestIds must be called from a coroutine")

    ActiveQuests.Reset()

    -- The log can change between batches. Recheck membership before restoring each quest.
    local questTitles = {}
    for questId, data in pairs(QuestLogCache.questLog_DO_NOT_MODIFY) do
        questTitles[questId] = data.title
    end

    local yieldCounter = 0
    for questId, title in pairs(questTitles) do
        if (not QuestLogCache.questLog_DO_NOT_MODIFY[questId]) then
            -- Turned in or abandoned while the rebuild yielded; the removal already unlogged it
            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest] Skipping the quest which left the quest log", questId)
        elseif ActiveQuests.Get(questId) then
            -- An accept or adoption during the yield owns the redraw and broadcast after its unload.
            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest] Quest already logged during rebuild", questId)
        elseif (not QuestieDB.QuestPointers[questId]) then
            if Questie.db.profile.debugEnabled and not Questie._sessionWarnings[questId] then
                if not Questie.IsSoD then
                    Questie.Warning(l10n("The quest %s is missing from Questie's database. Please report this on GitHub or Discord!",
                        tostring(questId)))
                end
                Questie._sessionWarnings[questId] = true
            end
        else
            --Keep the object in the questlog to save searching
            local quest = QuestieDB.GetQuest(questId)

            if quest then
                QuestieQuest:AddToQuestLog(quest)
            else
                ActiveQuests.Restore(questId)
            end

            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest] Adding the quest", questId)
        end

        yieldCounter = yieldCounter + 1
        if yieldCounter >= (TICKS_PER_YIELD / 6) then -- 5 quests processed per frame in hardcore, 10 otherwise
            yieldCounter = 0
            coYield()
        end
    end

    QuestieTracker.QueueUpdate()
end

-- This checks and manually adds quest item tooltips for sourceItems
local function _AddSourceItemObjective(quest)
    if quest.sourceItemId then
        -- Save the itemObjective table from the quests objectives table
        local objectives = QuestieDB.QueryQuestSingle(quest.Id, "objectives")[3]

        -- Look for an itemObjective Id that matches sourceItemId - if found exit
        if objectives then
            for _, itemObjectiveIndex in pairs(objectives) do
                for _, itemObjectiveId in pairs(itemObjectiveIndex) do
                    if itemObjectiveId == quest.sourceItemId then
                        Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_AddSourceItemObjective] This item is already part of a quest objective.")
                        return
                    end
                end
            end
        end

        local item = QuestieDB.QueryItemSingle(quest.sourceItemId, "name") --local item = QuestieDB:GetItem(quest.sourceItemId);

        if item then
            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_AddSourceItemObjective] Adding Source Item Id for:", quest.sourceItemId)

            -- We fake an objective for the sourceItems because this allows us
            -- to simply reuse "QuestieTooltips.GetTooltip".
            -- This should be all the data required for the tooltip
            local fakeObjective = {
                Id = quest.Id,
                IsSourceItem = true,
                QuestData = quest,
                Index = 1,
                Needed = 1,
                Collected = 1,
                text = item,
                Description = item
            }

            QuestieTooltips:RegisterObjectiveTooltip(quest.Id, "i_" .. quest.sourceItemId, fakeObjective);
        end
    end
end

-- This checks and manually adds quest item tooltips for SpellItems
local function _AddSpellItemObjective(quest)
    if quest.SpellItemId then
        local spellobjectives = QuestieDB.QueryQuestSingle(quest.Id, "objectives")[6]

        if spellobjectives then
            local depthIndex = 1 -- TODO: What is better for this?
            local fakeObjective = {
                Id = quest.Id,
                IsSourceItem = true,
                QuestData = quest,
                Index = 1,
                Needed = quest.Objectives[depthIndex].Needed,
                Collected = quest.Objectives[depthIndex].Collected,
                text = nil,
                Description = quest.Objectives[depthIndex].Description,
            }

            QuestieTooltips:RegisterObjectiveTooltip(quest.Id, "i_" .. quest.SpellItemId, fakeObjective);
            return
        end
    end
end

-- This checks and manually adds quest item tooltips for requiredSourceItems
local function _AddRequiredSourceItemObjective(quest)
    if quest.requiredSourceItems then
        for index, requiredSourceItemId in pairs(quest.requiredSourceItems) do
            -- Save the itemObjective table from the quests objectives table
            local objectives = QuestieDB.QueryQuestSingle(quest.Id, "objectives")[3]

            -- TODO: This is not required anymore since we validate the database for this case
            -- Look for an itemObjective Id that matches a requiredSourceItem Id - if found exit
            if objectives then
                for _, itemObjectiveIndex in pairs(objectives) do
                    for _, itemObjectiveId in pairs(itemObjectiveIndex) do
                        if itemObjectiveId == requiredSourceItemId or quest.sourceItemId == requiredSourceItemId then
                            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_AddRequiredSourceItemObjective] This item is already part of a quest objective.")
                            return
                        end
                    end
                end
            end

            local item = QuestieDB.QueryItemSingle(requiredSourceItemId, "name")

            if item then
                Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_AddRequiredSourceItemObjective] Adding Source Item Id for:", requiredSourceItemId)

                -- We fake an objective for the requiredSourceItem because this allows us
                -- to simply reuse "QuestieTooltips.GetTooltip".
                -- This should be all the data required for the tooltip
                local fakeObjective = {
                    Id = quest.Id,
                    IsRequiredSourceItem = true,
                    QuestData = quest,
                    Index = index,
                    text = item,
                    Description = item
                }

                QuestieTooltips:RegisterObjectiveTooltip(quest.Id, "i_" .. requiredSourceItemId, fakeObjective);
            end
        end
    end
end

function QuestieQuest:GetAllQuestIdsNoObjectives()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] Getting all quests without objectives")
    ActiveQuests.Reset()

    for questId, data in pairs(QuestLogCache.questLog_DO_NOT_MODIFY) do -- DO NOT MODIFY THE RETURNED TABLE
        if (not QuestieDB.QuestPointers[questId]) then
            if Questie.db.profile.debugEnabled and not Questie._sessionWarnings[questId] then
                if not Questie.IsSoD then
                    Questie.Warning(l10n("The quest %s is missing from Questie's database. Please report this on GitHub or Discord!",
                        tostring(questId)))
                end
                Questie._sessionWarnings[questId] = true
            end
        else
            --Keep the object in the questlog to save searching
            local quest = QuestieDB.GetQuest(questId)
            if quest then
                ActiveQuests.Restore(questId, quest)
                _AddSourceItemObjective(quest)
                _AddRequiredSourceItemObjective(quest)
            else
                ActiveQuests.Restore(questId)
            end

            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest] Adding the quest", questId)
        end
    end
end

-- iterate all notes, update / remove as needed
---@param quest Quest
function QuestieQuest:UpdateObjectiveNotes(quest)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] UpdateObjectiveNotes:", quest.Id)
    local acceptance = ActiveQuests.Get(quest.Id)
    if (not acceptance) then
        return
    end

    for objectiveIndex, objective in pairs(quest.Objectives) do
        ThreadLib.ThreadCallbackInstant(function()
            if (not ActiveQuests.IsCurrent(acceptance)) then
                return
            end
            QuestieQuest:PopulateObjective(quest, objectiveIndex, objective, false, acceptance)
        end, function()
            QuestieTracker.QueueUpdate()
        end)
    end

    if next(quest.SpecialObjectives) then
        for _, objective in pairs(quest.SpecialObjectives) do
            ThreadLib.ThreadCallbackInstant(function()
                if (not ActiveQuests.IsCurrent(acceptance)) then
                    return
                end
                QuestieQuest:PopulateObjective(quest, 0, objective, true, acceptance)
            end, function()
                QuestieTracker.QueueUpdate()
            end)
        end
    end
end

-- Register tooltips for quest objectives synchronously without reading QuestLogCache
-- This is used for complete quests where objectives are already populated and we only need tooltip registration
---@param quest Quest
function QuestieQuest.RegisterObjectiveTooltips(quest)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] RegisterObjectiveTooltips:", quest.Id)

    for objectiveIndex, objective in pairs(quest.Objectives) do
        -- Assign Index if not already set (e.g., for source item objectives created at line 916)
        if (not objective.Index) then
            objective.Index = objectiveIndex
        end
        local objectiveData = quest.ObjectiveData[objective.Index] or objective
        -- Populate spawnList if needed
        if ((not objective.spawnList) or (not next(objective.spawnList))) and _QuestieQuest.objectiveSpawnListCallTable[objectiveData.Type] then
            objective.spawnList = _QuestieQuest.objectiveSpawnListCallTable[objectiveData.Type](objective.Id, objective, objectiveData)
        end
        _RegisterObjectiveTooltips(objective, quest.Id, false)
    end

    if next(quest.SpecialObjectives) then
        for index, objective in pairs(quest.SpecialObjectives) do
            -- Assign Index like PopulateQuestLogInfo does (line 1418) so tooltips can use it
            if (not objective.Index) then
                objective.Index = 64 + index
            end
            local objectiveData = quest.ObjectiveData[objective.Index] or objective
            -- Populate spawnList if needed
            if ((not objective.spawnList) or (not next(objective.spawnList))) and _QuestieQuest.objectiveSpawnListCallTable[objectiveData.Type] then
                objective.spawnList = _QuestieQuest.objectiveSpawnListCallTable[objectiveData.Type](objective.Id, objective, objectiveData)
            end
            _RegisterObjectiveTooltips(objective, quest.Id, true)
        end
    end
end

-- This function is used to check the players bags for an item that matches quest.sourceItemId.
-- A good example for this edge case is [18] The Price of Shoes (118) where upon acceptance, Verner's Note (1283) is given
-- to the player and the Quest is immediately flagged as Complete. If the note is destroyed then a slightly modified version
-- of QuestieDB.IsComplete() that uses this function, returns zero allowing the quest updates to properly set the quests state.
---@param questId number @QuestID
---@param makeObjective boolean @If set to true, then this will create an incomplete objective for the missing quest item
---@return boolean @Returns true if quest.sourceItemId matches an item in a players bag
function QuestieQuest:CheckQuestSourceItem(questId, makeObjective)
    local quest = QuestieDB.GetQuest(questId)
    if quest and quest.sourceItemId > 0 then
        if QuestieCompat.GetItemCount(quest.sourceItemId) > 0 then
            return true
        end

        -- If we are missing the sourceItem for zero objective quests then make an objective for it so the
        -- player has a visual indication as to what item is missing and so the quest has a "tag" of some kind.
        -- Also double check the quests leaderboard and make sure an objective doesn't already exist.
        if makeObjective then
            local leaderBoard = QuestieQuest:GetAllLeaderBoardDetails(quest.Id)
            if leaderBoard and (not leaderBoard[1]) then
                local itemName = QuestieDB.QueryItemSingle(quest.sourceItemId, "name")
                quest.Objectives = {
                    [1] = {
                        Description = itemName,
                        Type = "item",
                        Needed = 1,
                        Collected = 0,
                        Completed = false,
                        Id = quest.sourceItemId,
                        questId = quest.Id
                    }
                }
            end
        end
    else
        return true
    end

    return false
end

---@param quest Quest
---@param objectiveIndex ObjectiveIndex
---@param objective QuestObjective
---@param blockItemTooltips any
---@param acceptance? Acceptance @Local draws stop after a yield if the quest completed or left the log. Party draws omit it.
function QuestieQuest:PopulateObjective(quest, objectiveIndex, objective, blockItemTooltips, acceptance)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:PopulateObjective]", objective.Description)

    assert(coroutine.running(), "PopulateObjective must be called from a coroutine")

    if (not objective.Update) then
        Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:PopulateObjective] - Quest is already updated. --> Exiting!")
        return
    end

    objective:Update()
    local completed = objective.Completed
    local objectiveData = quest.ObjectiveData[objective.Index] or
        objective -- the reason for "or objective" is to handle "SpecialObjectives" aka non-listed objectives (demonic runestones for closing the portal)

    if (not objective.spawnList or (not next(objective.spawnList))) and _QuestieQuest.objectiveSpawnListCallTable[objectiveData.Type] then
        objective.spawnList = _QuestieQuest.objectiveSpawnListCallTable[objectiveData.Type](objective.Id, objective, objectiveData);
    end

    -- Tooltips should always show.
    -- For completed and uncompleted objectives
    _RegisterObjectiveTooltips(objective, quest.Id, blockItemTooltips)

    -- A draw queued before completion can start afterward. Even a required source item can outlast the quest.
    -- Other party members can still need that objective, regardless of our own completion flag.
    if completed or (quest.WasComplete and not objective.IsPartyObjective) then
        _UnloadAlreadySpawnedIcons(objective)
        return
    end

    if (not objective.Color) then
        -- Special objectives arrive with index 0; their canonical Index keeps their colors apart.
        objective.Color = QuestieLib:GetObjectiveColor(quest.Id, objective.Index or objectiveIndex)
    end

    if objective.spawnList and next(objective.spawnList) then
        local maxPerType = Questie.db.profile.enableIconLimit and Questie.db.profile.iconLimit or 1500

        local zoneCount = 0
        ---@type table<AreaId, boolean>
        local zones = {}
        local objectiveZone

        for _, spawnData in pairs(objective.spawnList) do
            for zone in pairs(spawnData.Spawns) do
                zones[zone] = true
            end
        end

        for zone in pairs(zones) do
            objectiveZone = zone
            zoneCount = zoneCount + 1
        end

        local objectiveCenter
        if zoneCount == 1 then -- this objective happens in 1 zone, clustering should be relative to that zone
            local x, y = HBD:GetWorldCoordinatesFromZone(0.5, 0.5, ZoneDB:GetUiMapIdByAreaId(objectiveZone))
            objectiveCenter = {x = x, y = y}
        else
            objectiveCenter = DistanceUtils.GetNearestFinisherOrStarter(quest.Starts)
        end

        if (not objectiveCenter) or (not objectiveCenter.x) or (not objectiveCenter.y) then
            -- When an NPC doesn't have any spawns objectiveCenter will be nil.
            -- Also for some areas HBD will return nil for the world coordinates.
            -- This will create a distance of 0 but it doesn't matter.
            objectiveCenter = {x = 0, y = 0}
        end

        -- Blob mode changes only the local player's world-map presentation. Ordinary
        -- minimap pins, party objectives, tooltip registration and quest state stay shared.
        local polygonMode = QuestiePolygon.IsEnabled() and not objective.IsPartyObjective
        local iconsToDraw, _ = _DetermineIconsToDraw(quest, objective, objectiveIndex, objectiveCenter, acceptance)
        if (not iconsToDraw) then
            return
        end
        local icon, iconPerZone = _DrawObjectiveIcons(quest.Id, iconsToDraw, objective, maxPerType, acceptance, polygonMode and "minimap" or nil)
        if (not iconPerZone) then
            return
        end
        if polygonMode then
            local mapIcon, mapZones, waypointWork = QuestiePolygon.UpdateObjective(quest, objective, objectiveIndex)
            -- Minimap waypoint-only zones still get their ordinary pins, independently
            -- of the cached cluster markers that own world-map routes.
            _DrawObjectiveWaypoints(objective, icon, iconPerZone, acceptance, "minimap", waypointWork)
            _DrawObjectiveWaypoints(objective, mapIcon, mapZones, acceptance, "map", waypointWork)
        else
            _DrawObjectiveWaypoints(objective, icon, iconPerZone, acceptance)
        end
    else
        QuestiePolygon.RemoveObjective(quest.Id, objective.Index or objectiveIndex)
    end
end

_RegisterObjectiveTooltips = function(objective, questId, blockItemTooltips)
    Questie.Debug(Questie.DEBUG_INFO, "Registering objective tooltips for", objective.Description)

    if objective.spawnList then
        if (not objective.hasRegisteredTooltips) then
            for _, spawnData in pairs(objective.spawnList) do
                if spawnData.TooltipKey then
                    QuestieTooltips:RegisterObjectiveTooltip(questId, spawnData.TooltipKey, objective)
                end
            end

            objective.hasRegisteredTooltips = true
        end
    else
        Questie.Error("[QuestieQuest]: [Tooltips] " ..
            l10n("There was an error populating objectives for %s %s %s %s", objective.Description or "No objective text", questId or "No quest id",
                0 or "No objective", "No error"));
    end

    if (not objective.registeredItemTooltips) and objective.Type == "item" and (not blockItemTooltips) and objective.Id then
        local itemName = QuestieDB.QueryItemSingle(objective.Id, "name")

        if itemName then
            QuestieTooltips:RegisterObjectiveTooltip(questId, "i_" .. objective.Id, objective)
        end

        objective.registeredItemTooltips = true
    end
end

---Release only buttons still carrying the spawn's own IconData. Map and minimap buttons can be recycled independently.
---@param objective QuestObjective
_UnloadAlreadySpawnedIcons = function(objective)
    if objective.spawnList and next(objective.spawnList) then
        for id, _ in pairs(objective.spawnList) do
            local spawn = objective.AlreadySpawned[id]
            if spawn then
                for _, mapIcon in pairs(spawn.mapRefs) do
                    if mapIcon.data == spawn.data then
                        QuestieFramePool:UnloadFrame(mapIcon)
                    end
                end
                for _, minimapIcon in pairs(spawn.minimapRefs) do
                    if minimapIcon.data == spawn.data then
                        QuestieFramePool:UnloadFrame(minimapIcon)
                    end
                end
                spawn.mapRefs = {}
                spawn.minimapRefs = {}
            end
        end
        objective.AlreadySpawned = {}
    end
end

---@class QuestObjectiveIconData : IconData
---@field AlreadySpawnedId number|string @Spawn key, which can differ from the target ID when creature and object IDs collide.
---@field ObjectiveData QuestObjective

---A spawn considered for clustering. Dungeon entrances can replace the destination zone during drawing.
---@class QuestDrawCandidate
---@field data QuestObjectiveIconData
---@field zone AreaId @Current drawing area.
---@field AreaID AreaId @Original spawn area.
---@field UiMapID UiMapId? @Some dungeons only have an entrance on another map.
---@field x number @Zone percentage, or -1 with y for a dungeon entrance.
---@field y number @Zone percentage, or -1 with x for a dungeon entrance.
---@field worldX number @World X in yards, falling back to zero when conversion fails.
---@field worldY number @World Y in yards, falling back to zero when conversion fails.
---@field distance number @Distance to the objective center in yards.

---@alias QuestPatrolAnchors table<AreaId, {[1]: IconFrame, [2]: number, [3]: number}> Zone to map button and local x/y percentages.

---@param quest Quest
---@param objective QuestObjective
---@param objectiveIndex ObjectiveIndex
---@param objectiveCenter {x:X, y:Y} @World coordinates in yards used for distance ordering.
---@param acceptance Acceptance? @Nil for party draws, whose owner checks for stale work after PopulateObjective returns.
---@return table<number, QuestDrawCandidate[]>? byDistance @Equal distances share a bucket. Nil stops a superseded draw.
---@return ItemId? spawnItemId @Item associated with a spawn, if present.
_DetermineIconsToDraw = function(quest, objective, objectiveIndex, objectiveCenter, acceptance)
    Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_DetermineIconsToDraw]")

    ---@type table<number, QuestDrawCandidate[]>
    local iconsToDraw = {}
    local spawnItemId

    local yieldCount = 0
    for id, spawnData in pairs(objective.spawnList) do
        if spawnData.ItemId then
            spawnItemId = spawnData.ItemId
        end

        if (not objective.Icon) and spawnData.Icon then
            objective.Icon = spawnData.Icon
        end

        if (not objective.AlreadySpawned[id]) and (not objective.Completed) and Questie.db.profile.enableObjectives then
            local data = {
                Id = quest.Id,
                ObjectiveIndex = objectiveIndex,
                QuestData = quest,
                ObjectiveData = objective,
                Icon = spawnData.Icon,
                IconColor = quest.Color,
                GetIconScale = spawnData.GetIconScale,
                IconScale = spawnData.GetIconScale(),
                Name = spawnData.Name,
                Type = objective.Type,
                ObjectiveTargetId = spawnData.Id,
                AlreadySpawnedId = id,
            }

            objective.AlreadySpawned[id] = {
                data = data,
                minimapRefs = {},
                mapRefs = {},
            }

            for zone, spawns in pairs(spawnData.Spawns) do
                local uiMapId = ZoneDB:GetUiMapIdByAreaId(zone)
                for _, spawn in pairs(spawns) do
                    if spawn[1] and spawn[2] and Phasing.IsSpawnVisible(spawn[3]) then
                        local drawIcon = {
                            data = data,
                            zone = zone,
                            AreaID = zone,
                            UiMapID = uiMapId,
                            x = spawn[1],
                            y = spawn[2],
                            worldX = 0,
                            worldY = 0,
                            distance = 0,
                            touched = nil, -- TODO change. This is meant to let lua reserve memory for all keys needed for sure.
                        }
                        local x, y, _ = HBD:GetWorldCoordinatesFromZone(drawIcon.x / 100, drawIcon.y / 100, uiMapId)
                        if (not x) or (not y) then
                            x, y = 0, 0 -- Fallback to 0,0 if no coordinates are found
                        end

                        -- Cache world coordinates for clustering calculations
                        drawIcon.worldX = x
                        drawIcon.worldY = y
                        local distance = QuestieLib.Euclid(objectiveCenter.x or 0, objectiveCenter.y or 0, x, y);
                        drawIcon.distance = distance or 0 -- cache for clustering
                        -- there can be multiple icons at same distance at different directions
                        --local distance = floor(distance)
                        local iconList = iconsToDraw[distance]
                        if iconList then
                            iconList[#iconList + 1] = drawIcon
                        else
                            iconsToDraw[distance] = {drawIcon}
                        end

                        yieldCount = yieldCount + 1
                        if yieldCount >= TICKS_PER_YIELD then
                            yieldCount = 0
                            coYield()
                            if _ShouldStopDrawing(acceptance, objective, data) then
                                return nil
                            end
                        end
                    end
                end
            end
        end
    end

    return iconsToDraw, spawnItemId
end

---Returns true if coords are far enough from every already-placed icon in the same zone.
---@param coords table  {x, y} in zone-local coordinates (numeric indices)
---@param placed table  array of {x, y} coords already placed in this zone
---@param minDist number  minimum allowed distance (0 disables filtering)
---@return boolean
local function _HasProperDistanceToAlreadyPlacedObjectives(coords, placed, minDist)
    if minDist == 0 then
        return true
    end
    for _, placedCoords in ipairs(placed) do
        if QuestieLib.GetSpawnDistance(coords, placedCoords) < minDist then
            return false
        end
    end
    return true
end

---Draw nearby candidates first and retain an anchor for each zone's patrols. A stale local draw must skip the patrol pass.
---@param questId QuestId
---@param iconsToDraw table<number, QuestDrawCandidate[]> @Candidates grouped by distance.
---@param objective QuestObjective
---@param maxPerType number @Per-objective icon limit.
---@param acceptance Acceptance? @Checked after each yield for local draws.
---@return QuestDrawCandidate? icon @Last candidate visited, if any.
---@return QuestPatrolAnchors? iconPerZone @Nil together with icon on cancellation. An empty table still permits patrols.
_DrawObjectiveIcons = function(questId, iconsToDraw, objective, maxPerType, acceptance)
    Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_DrawObjectiveIcons] Adding Icons for quest:", questId)

    -- Party members' objectives use their own clustering distance so a full
    -- group can be thinned separately from the local player's icons.
    local minDist = objective.IsPartyObjective and Questie.db.profile.partyObjectiveFilterDistance or Questie.db.profile.objectiveFilterDistance

    local spawnedIconCount = 0
    local icon
    ---@type QuestPatrolAnchors
    local iconPerZone = {}

    local iconCount, orderedList = _GetIconsSortedByDistance(iconsToDraw)

    ---@type table<UiMapId, CoordPair[]>
    local alreadyPlacedByZone = {}
    ---@param zoneKey number?
    ---@param coords CoordPair
    local function _MarkCoordsAsAlready(zoneKey, coords)
        if (not zoneKey) then
            return
        end
        if (not alreadyPlacedByZone[zoneKey]) then
            alreadyPlacedByZone[zoneKey] = {}
        end
        tinsert(alreadyPlacedByZone[zoneKey], coords)
    end

    local yieldCount = 0
    for i = 1, iconCount do
        icon = orderedList[i]
        if spawnedIconCount > maxPerType then
            Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest] Too many icons for quest:", questId)
            break
        end

        local dungeonLocation = ZoneDB:GetDungeonLocation(icon.zone)
        local zoneKey = icon.UiMapID
        -- A no-map dungeon uses its entrance map before UiMap-keyed indexing.
        if not zoneKey and icon.x == -1 and icon.y == -1 then
            local entrance = dungeonLocation and dungeonLocation[1]
            zoneKey = entrance and ZoneDB:GetUiMapIdByAreaId(entrance[1])
        end
        if not zoneKey then
            Questie.Warning("[QuestieQuest] Cannot draw quest", questId, "target", icon.data.ObjectiveTargetId,
                "area", icon.zone, "missing dungeon entrance or UiMap mapping")
        elseif (not alreadyPlacedByZone[zoneKey]) then
            alreadyPlacedByZone[zoneKey] = {}
        end

        local coords = {icon.x, icon.y}
        if zoneKey and _HasProperDistanceToAlreadyPlacedObjectives(coords, alreadyPlacedByZone[zoneKey], minDist) then
            local spawn = objective.AlreadySpawned[icon.data.AlreadySpawnedId]
            if not spawn or spawn.data ~= icon.data then return nil, nil end
            local spawnsMapRefs, spawnsMinimapRefs = spawn.mapRefs, spawn.minimapRefs

            local x, y = icon.x, icon.y

            if dungeonLocation and x == -1 and y == -1 then
                if dungeonLocation[2] then -- We have more than 1 instance entrance (e.g. Blackrock dungeons)
                    local secondDungeonLocation = dungeonLocation[2]
                    icon.zone = secondDungeonLocation[1]
                    icon.UiMapID = ZoneDB:GetUiMapIdByAreaId(icon.zone)
                    zoneKey = icon.UiMapID
                    local dX, dY = secondDungeonLocation[2], secondDungeonLocation[3]

                    local iconMap, iconMini = QuestieMap:DrawWorldIcon(icon.data, icon.zone, dX, dY, nil, nil, destination)
                    if iconMap then
                        iconPerZone[icon.zone] = {iconMap, dX, dY}
                        spawnsMapRefs[#spawnsMapRefs + 1] = iconMap
                    end
                    if iconMini then
                        if destination == "minimap" then
                            iconPerZone[icon.zone] = {iconMini, dX, dY}
                        end
                        spawnsMinimapRefs[#spawnsMinimapRefs + 1] = iconMini
                    end

                    _MarkCoordsAsAlready(zoneKey, {dX, dY})
                    spawnedIconCount = spawnedIconCount + 1
                end

                local firstDungeonLocation = dungeonLocation[1]
                icon.zone = firstDungeonLocation[1]
                icon.UiMapID = ZoneDB:GetUiMapIdByAreaId(icon.zone)
                zoneKey = icon.UiMapID
                x = firstDungeonLocation[2]
                y = firstDungeonLocation[3]
                coords = {x, y}
            end

            local iconMap, iconMini = QuestieMap:DrawWorldIcon(icon.data, icon.zone, x, y, nil, nil, destination)
            if iconMap then
                iconPerZone[icon.zone] = {iconMap, x, y}
                spawnsMapRefs[#spawnsMapRefs + 1] = iconMap
            end
            if iconMini then
                if destination == "minimap" then
                    iconPerZone[icon.zone] = {iconMini, x, y}
                end
                spawnsMinimapRefs[#spawnsMinimapRefs + 1] = iconMini
            end

            _MarkCoordsAsAlready(zoneKey, coords)
            spawnedIconCount = spawnedIconCount + 1
        end
        yieldCount = yieldCount + 1
        if yieldCount >= (TICKS_PER_YIELD * 2) then
            yieldCount = 0
            coYield()
            if _ShouldStopDrawing(acceptance, objective, icon.data) then
                return nil, nil
            end
        end
    end

    return icon, iconPerZone
end

_GetIconsSortedByDistance = function(icons)
    local iconCount = 0;
    local orderedList = {}
    local distances = {}

    local i = 0

    for distance in pairs(icons) do
        i = i + 1
        distances[i] = distance
    end

    table.sort(distances)

    -- use the keys to retrieve the values in the sorted order
    for distIndex = 1, #distances do
        local iconsAtDistance = icons[distances[distIndex]]

        for iconIndex = 1, #iconsAtDistance do
            local icon = iconsAtDistance[iconIndex]

            iconCount = iconCount + 1
            orderedList[iconCount] = icon
        end
    end

    return iconCount, orderedList
end

---@param spawnList table<number, SpawnListNPC>
---@return boolean @True when a target that is not rare has a spawn or patrol to show
local function _HasCommonTargetToShow(spawnList)
    for _, spawnData in pairs(spawnList) do
        if (not spawnData.IsRare) and (next(spawnData.Spawns or {}) or next(spawnData.Waypoints or {})) then
            return true
        end
    end
    return false
end

---Attach patrols to existing zone icons, creating a button at the first waypoint where a patrol has no anchor.
---@param objective QuestObjective
---@param icon QuestDrawCandidate? @Supplies the spawn record for new patrol buttons.
---@param iconPerZone QuestPatrolAnchors @Updated as new anchors are drawn.
---@param acceptance Acceptance? @A local quest can complete between patrol batches.
_DrawObjectiveWaypoints = function(objective, icon, iconPerZone, acceptance)
    -- A rare might not be there, so its patrol shows only when no other target marks where to go. todo: option for this
    local hideRarePatrols = _HasCommonTargetToShow(objective.spawnList)
    if not icon and not next(iconPerZone) then return end
    local yieldCount = 0
    for _, spawnData in pairs(objective.spawnList) do -- spawnData.Name, spawnData.Spawns
        if spawnData.Waypoints and not (hideRarePatrols and spawnData.IsRare) then
            for zone, waypoints in pairs(spawnData.Waypoints) do
                -- A reset/removal can recycle every referenced marker during a yield.
                -- Check the captured generation before allocation or using zone owners.
                if destination and not QuestiePolygon.IsCurrentObjective(waypointWork) then return end
                local firstWaypoint = waypoints[1][1]

                -- Create a fallback owner only when no spawn marker represents this waypoint zone.
                if (not iconPerZone[zone]) and icon and firstWaypoint[1] ~= -1 and firstWaypoint[2] ~= -1 then
                    -- Phase is already checked in _DetermineIconsToDraw.
                    local iconMap, iconMini = QuestieMap:DrawWorldIcon(icon.data, zone, firstWaypoint[1], firstWaypoint[2],
                        nil, nil, destination)
                    if iconMap then
                        if destination == "map" then
                            if not QuestiePolygon.OwnWaypointMarker(iconMap, waypointWork) then return end
                        else
                            tinsert(objective.AlreadySpawned[icon.AlreadySpawnedId].mapRefs, iconMap)
                        end
                        iconPerZone[zone] = {iconMap, firstWaypoint[1], firstWaypoint[2]}
                        local spawn = objective.AlreadySpawned[icon.data.AlreadySpawnedId]
                        tinsert(spawn.mapRefs, iconMap)
                        tinsert(spawn.minimapRefs, iconMini)
                    end
                end

                -- Routes remain world-map only and follow the current marker's cleanup ownership.
                local zoneOwner = iconPerZone[zone]
                if zoneOwner and destination ~= "minimap" then
                    local marker = zoneOwner[1].polygonMarker
                    local ownsZoneMarker = not destination or (marker and marker.entry == waypointWork.entry)
                    if ownsZoneMarker then
                        QuestieMap:DrawWaypoints(zoneOwner[1], spawnData.TooltipKey, waypoints, zone, spawnData.Hostile)
                    end
                end
                yieldCount = yieldCount + 1
                if yieldCount >= TICKS_PER_YIELD then
                    yieldCount = 0
                    coYield() -- We declare the yieldCount at the top level, but increment it every time we try to draw a point, because otherwise we could draw 29x 29-point paths and never call a coYield when TICKS_PER_YIELD is 30.
                    if _ShouldStopDrawing(acceptance, objective, icon and icon.data) then
                        return
                    end
                    if destination and not QuestiePolygon.IsCurrentObjective(waypointWork) then return end
                end
            end

            Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:_DrawObjectiveWaypoints]")
        end
    end
end

---@param quest Quest
function QuestieQuest:PopulateObjectiveNotes(quest) -- this should be renamed to PopulateNotes as it also handles finishers now
    if (not quest) then
        return
    end

    local complete = quest:IsComplete()
    if complete == 1 then
        Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:PopulateObjectiveNotes] Quest Complete! Adding Finisher for:", quest.Id)

        QuestieQuest:UpdateQuest(quest.Id)
        _AddSourceItemObjective(quest)
        _AddRequiredSourceItemObjective(quest)
        _AddSpellItemObjective(quest)

        return
    end

    -- Rebuilding and retracking also restore inferred turn-ins, whose native flag is still 0.
    if complete == 0 and quest.isComplete and quest.WasComplete then
        _ShowFinisher(quest, true)
    end

    if (not quest.Color) then
        quest.Color = QuestieLib:ColorWheel()
    end

    Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:PopulateObjectiveNotes] Populating objectives for:", quest.Id)

    QuestieQuest:UpdateObjectiveNotes(quest)
    _AddSourceItemObjective(quest)
    _AddRequiredSourceItemObjective(quest)
    _AddSpellItemObjective(quest)
end

---@param quest Quest
function QuestieQuest:PopulateQuestLogInfo(quest)
    if (not quest) then
        return
    end

    Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:PopulateQuestLogInfo] ", quest.Id)

    local questLogEntry = QuestLogCache.GetQuest(quest.Id) -- DO NOT MODIFY THE RETURNED TABLE

    if (not questLogEntry) then return end

    if questLogEntry.isComplete == 1 then
        quest.isComplete = true
    end

    --Uses the category order to draw the quests and trusts the database order.

    local questObjectives = QuestieQuest:GetAllLeaderBoardDetails(quest.Id) or {} -- DO NOT MODIFY THE RETURNED TABLE

    -- Keep mapped native rows, including "log", at their original indices.
    -- Completion checks and linked special objectives depend on these rows being present.
    for objectiveIndex, objective in pairs(questObjectives) do
        if objective.type and string.len(objective.type) > 1 then
            if (not quest.ObjectiveData) or (not quest.ObjectiveData[objectiveIndex]) then
                -- Log objectives are just empty.
                if objective.type ~= "log" then
                    Questie.Warning(l10n("Missing objective data for quest "), quest.Id, " ", objective.text)
                end
            else
                if not quest.Objectives[objectiveIndex] then
                    quest.Objectives[objectiveIndex] = {
                        Id = quest.ObjectiveData[objectiveIndex].Id,
                        Index = objectiveIndex,
                        questId = quest.Id,
                        _lastUpdate = 0,
                        -- Counter-free fallback wording for consumers that supply their own progress.
                        Description = QuestieLib.GetFullObjectiveText(objective.text) or objective.text,
                        -- Only a row described by an extra objective comes with its spawns, see QuestieDB.GetQuest
                        spawnList = quest.ObjectiveData[objectiveIndex].spawnList or {},
                        AlreadySpawned = {},
                        Update = _QuestieQuest.ObjectiveUpdate,
                        Coordinates = quest.ObjectiveData[objectiveIndex].Coordinates, -- Only for type "event"
                        RequiredRepValue = quest.ObjectiveData[objectiveIndex].RequiredRepValue,
                        Icon = quest.ObjectiveData[objectiveIndex].Icon
                    }
                end

                quest.Objectives[objectiveIndex]:Update()
            end
        end

        if (not quest.Objectives[objectiveIndex]) or (not quest.Objectives[objectiveIndex].Id) then
            Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieQuest:PopulateQuestLogInfo] Error finding entry ID for objective", objectiveIndex, objective.type,
                objective.text, "of questId:", quest.Id)
        end
    end

    -- find special unlisted objectives
    if next(quest.SpecialObjectives) then
        for index, specialObjective in pairs(quest.SpecialObjectives) do
            if (not specialObjective.Description) then
                specialObjective.Description = "Special objective"
            end

            specialObjective.questId = quest.Id

            if specialObjective.RealObjectiveIndex and quest.Objectives[specialObjective.RealObjectiveIndex] then
                -- This specialObjective is an extraObjective and has a RealObjectiveIndex set
                specialObjective.Completed = quest.Objectives[specialObjective.RealObjectiveIndex].Completed
                specialObjective.Update = function(self)
                    -- Resetting a quest's progress empties quest.Objectives until the next population
                    local linkedObjective = quest.Objectives[self.RealObjectiveIndex]
                    self.Completed = linkedObjective and linkedObjective.Completed
                end
            else
                specialObjective.Update = NOP_FUNCTION
            end

            specialObjective.Index = 64 + index -- offset to not conflict with real objectives
            specialObjective.AlreadySpawned = specialObjective.AlreadySpawned or {}
        end
    end
end

---@param self QuestObjective @quest.Objectives[] entry
function _QuestieQuest.ObjectiveUpdate(self)
    if self.isUpdated then
        return
    end

    -- Deferred work (threads, map icon tooltips) can outlive the quest in the quest log - #7730
    if (not ActiveQuests.Get(self.questId)) then
        return
    end

    local questObjectives = QuestieQuest:GetAllLeaderBoardDetails(self.questId) -- DO NOT MODIFY THE RETURNED TABLE

    if questObjectives and questObjectives[self.Index] then
        local obj = questObjectives[self.Index] -- DO NOT EDIT THE TABLE
        if (obj.type) then
            -- fixes for api bug
            local numFulfilled = obj.numFulfilled or 0
            local numRequired = obj.numRequired or 0

            self.Type = obj.type;
            self.Description = QuestieLib.GetFullObjectiveText(obj.text) or obj.text
            self.Collected = tonumber(numFulfilled);
            self.Needed = tonumber(numRequired);
            self.Finished = obj.finished or false -- ensure its boolean false and not nil (hack)
            -- In Forever some quest objectives can have Collected=1, Needed=1, but Finished=false.
            -- Collected being 1 in these cases is most likely a Blizzard bug, as the Finished value
            -- changes to true when you complete the objective.
            -- We just turn Collected=0 in these cases to reflect the actual situation.
            if self.Collected == 1 and self.Needed == 1 and not self.Finished then
                self.Collected = 0
            end
            self.Completed = (self.Needed == self.Collected and self.Needed > 0) or
                (self.Finished and (self.Needed == 0 or (not self.Needed))) -- some objectives get removed on PLAYER_LOGIN because isComplete is set to true at random????
            -- Mark objective updated
            self.isUpdated = true
        end
    end
end

---@param questId number
---@return table<ObjectiveIndex, QuestLogCacheObjectiveData>|nil @DO NOT EDIT RETURNED TABLE
function QuestieQuest:GetAllLeaderBoardDetails(questId)
    Questie.Debug(Questie.DEBUG_INFO, "[QuestieQuest:GetAllLeaderBoardDetails] for questId", questId)

    local questObjectives = QuestLogCache.GetQuestObjectives(questId) -- DO NOT MODIFY THE RETURNED TABLE
    if (not questObjectives) then return end

    for objectiveIndex, objective in pairs(questObjectives) do -- DO NOT MODIFY THE RETURNED TABLE
        -- TODO Move this to QuestEventHandler module or QuestieQuest:AcceptQuest( ) + QuestieQuest:UpdateQuest( ) (accept quest one required to register objectives without progress)
        -- TODO After ^^^ moving remove this function and use "QuestLogCache.GetQuest(questId).objectives -- DO NOT MODIFY THE RETURNED TABLE" in place of it.
        QuestieAnnounce:ObjectiveChanged(questId, objectiveIndex, objective.text, objective.numFulfilled, objective.numRequired)
    end

    return questObjectives
end

function QuestieQuest.DrawDailyQuest(questId)
    if QuestieDB.IsDoable(questId) then
        local quest = QuestieDB.GetQuest(questId)
        AvailableQuests.DrawAvailableQuest(quest)
    end
end
