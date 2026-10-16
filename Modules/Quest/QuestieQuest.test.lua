dofile("setupTests.lua")

describe("QuestieQuest", function()
    ---@type QuestieQuest
    local QuestieQuest
    ---@type AvailableQuests
    local AvailableQuests
    ---@type ZoneDB
    local ZoneDB
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieMap
    local QuestieMap
    ---@type QuestLogCache
    local QuestLogCache
    ---@type ActiveQuests
    local ActiveQuests
    ---@type QuestieCombatQueue
    local QuestieCombatQueue
    ---@type CommsVisibility
    local CommsVisibility
    ---@type JourneyWindow
    local JourneyWindow
    ---@type l10n
    local l10n

    before_each(function()
        Questie.db.char = {}
        local Polygon = QuestieLoader:ImportModule("QuestiePolygon")
        Polygon.Reset = spy.new(function() end)
        Polygon.IsChosen = function() return Questie.db.profile.enableQuestiePolygons == true end
        Polygon.IsEnabled = function()
            return Questie.db.profile.enableQuestiePolygons == true and Questie.db.profile.enableObjectives ~= false
                and Questie.db.profile.enabled ~= false
        end
        Polygon.RemoveObjective = spy.new(function() end)
        Polygon.UpdateObjective = spy.new(function() return nil, {} end)
        _G.debugstack = function() return "stack line" end
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        ZoneDB.GetDungeons = function() return {} end
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.GetQuest = spy.new(function() return {} end)
        AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
        AvailableQuests.CalculateAndDrawAll = spy.new(function() end)
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        QuestLogCache.TryGetQuest = function() end
        dofile("Modules/Quest/ActiveQuests.lua")
        ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
        QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
        QuestieCombatQueue.Queue = function() end
        QuestieLoader:ImportModule("QuestieTracker").QueueUpdate = function() end
        CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
        CommsVisibility.ScheduleSnapshot = spy.new(function() end)
        JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
        JourneyWindow.Refresh = function() end
        l10n = QuestieLoader:ImportModule("l10n")
        setmetatable(l10n, {__call = function(_, key, ...) return key end})
        QuestieLoader:ImportModule("SecretUnitTooltipCache").Invalidate = function() end

        dofile("Modules/Map/MapIconVisibility.lua")
        dofile("Modules/Quest/QuestieQuest.lua")
        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
    end)

    describe("IsReadyToTurnIn", function()
        it("accepts a quest the game flags complete", function()
            assert.is_true(QuestieQuest.IsReadyToTurnIn({IsComplete = function() return 1 end}))
        end)

        it("accepts a quest whose objectives are all done while the game flag is still 0", function()
            assert.is_true(QuestieQuest.IsReadyToTurnIn({IsComplete = function() return 0 end, isComplete = true}))
        end)

        it("rejects an incomplete quest", function()
            assert.is_false(QuestieQuest.IsReadyToTurnIn({IsComplete = function() return 0 end}))
        end)

        it("rejects a failed quest with a stale completion flag", function()
            assert.is_false(QuestieQuest.IsReadyToTurnIn({IsComplete = function() return -1 end, isComplete = true}))
        end)
    end)

    describe("KeepsUntrackedTurnIn", function()
        it("keeps a completed quest when the option is on", function()
            Questie.db.profile.showUntrackedTurnInIcons = true
            QuestieDB.GetQuest = function()
                return {IsComplete = function() return 1 end}
            end

            assert.is_true(QuestieQuest.KeepsUntrackedTurnIn(123))
        end)

        it("does not keep an incomplete quest", function()
            Questie.db.profile.showUntrackedTurnInIcons = true
            QuestieDB.GetQuest = function()
                return {IsComplete = function() return 0 end}
            end

            assert.is_false(QuestieQuest.KeepsUntrackedTurnIn(123))
        end)

        it("does not keep a completed quest when the option is off", function()
            Questie.db.profile.showUntrackedTurnInIcons = false
            QuestieDB.GetQuest = function()
                return {IsComplete = function() return 1 end}
            end

            assert.is_false(QuestieQuest.KeepsUntrackedTurnIn(123))
        end)

        it("keeps a quest whose objectives are all done while the game flag is still 0", function()
            Questie.db.profile.showUntrackedTurnInIcons = true
            QuestieDB.GetQuest = function()
                return {IsComplete = function() return 0 end, isComplete = true}
            end

            assert.is_true(QuestieQuest.KeepsUntrackedTurnIn(123))
        end)

        it("does not keep a failed quest with a stale completion flag", function()
            Questie.db.profile.showUntrackedTurnInIcons = true
            QuestieDB.GetQuest = function()
                return {IsComplete = function() return -1 end, isComplete = true}
            end

            assert.is_false(QuestieQuest.KeepsUntrackedTurnIn(123))
        end)

        it("does not keep a quest missing from the database", function()
            Questie.db.profile.showUntrackedTurnInIcons = true
            QuestieDB.GetQuest = function() return nil end

            assert.is_false(QuestieQuest.KeepsUntrackedTurnIn(123))
        end)
    end)

    describe("quest completion overrides", function()
        local quest, compat, originalIsSequenced, finisher
        local originalSendMessage, originalThread
        local partyObjectives, originalScheduleUpdate

        before_each(function()
            compat = QuestieLoader:ImportModule("QuestieCompat")
            originalIsSequenced = compat.IsQuestSequenced
            compat.IsQuestSequenced = function() return true end
            Questie.db.char.complete = {}
            quest = {
                Id = 93927, sourceItemId = 0, Objectives = {{Completed = true}},
                ObjectiveData = {}, SpecialObjectives = {}, Finisher = {NPC = {100}},
                IsComplete = function() return 0 end,
            }
            QuestieDB.GetQuest = function() return quest end
            ActiveQuests.Add(quest.Id, quest)
            finisher = QuestieLoader:ImportModule("QuestFinisher")
            finisher.AddFinisher = spy.new(function() end)
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) if callback then callback() end end)
            originalThread = QuestieLoader:ImportModule("ThreadLib").Thread
            ---@param work fun()
            ---@param _delay number
            ---@param _message string?
            ---@param callback fun()
            QuestieLoader:ImportModule("ThreadLib").Thread = function(work, _delay, _message, callback)
                work()
                callback()
            end
            QuestieMap.UnloadLocalQuestFrames = function() end
            originalSendMessage = Questie.SendMessage
            Questie.SendMessage = spy.new(function() end)
            QuestieQuest.UpdateObjectiveNotes = spy.new(function() end)
            QuestieQuest.RegisterObjectiveTooltips = spy.new(function() end)
            QuestieQuest.ShouldShowQuestNotes = function() return true end
            partyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
            originalScheduleUpdate = partyObjectives.ScheduleUpdate
            partyObjectives.ScheduleUpdate = spy.new(function() end)
        end)

        after_each(function()
            compat.IsQuestSequenced = originalIsSequenced
            Questie.SendMessage = originalSendMessage
            QuestieLoader:ImportModule("ThreadLib").Thread = originalThread
            partyObjectives.ScheduleUpdate = originalScheduleUpdate
        end)

        it("should invalidate the secret unit candidates after reading the quest's progress", function()
            local calls = {}
            QuestieQuest.PopulateQuestLogInfo = function() calls[#calls + 1] = "populate" end
            local SecretUnitTooltipCache = QuestieLoader:ImportModule("SecretUnitTooltipCache")
            local original = SecretUnitTooltipCache.Invalidate
            SecretUnitTooltipCache.Invalidate = function() calls[#calls + 1] = "invalidate" end

            local ok, err = pcall(QuestieQuest.UpdateQuest, QuestieQuest, 93927)
            SecretUnitTooltipCache.Invalidate = original

            assert.is_true(ok, err)
            assert.are.same({"populate", "invalidate"}, calls)
        end)

        it("updates a finished visible stage without promoting the whole quest to complete", function()
            QuestieQuest.PopulateQuestLogInfo = function() end

            QuestieQuest:UpdateQuest(93927)

            assert.is_nil(quest.isComplete)
            assert.is_nil(quest.WasComplete)
            assert.spy(finisher.AddFinisher).was.not_called()
            assert.spy(QuestieQuest.UpdateObjectiveNotes).was.called_with(QuestieQuest, quest)
        end)

        describe("on Forever with a finished objective and an incomplete quest", function()
            local originalIsForever, originalGetQuest, entry

            before_each(function()
                originalIsForever = Questie.IsForever
                originalGetQuest = QuestLogCache.GetQuest
                Questie.IsForever = true
                compat.IsQuestSequenced = function() return false end
                entry = {isComplete = 0, objectives = {{finished = true}}}
                quest.IsComplete = function() return entry.isComplete end
                QuestLogCache.TryGetQuest = function() return entry end
                QuestLogCache.GetQuest = QuestLogCache.TryGetQuest
                QuestieQuest.GetAllLeaderBoardDetails = function() return {} end
            end)

            after_each(function()
                Questie.IsForever = originalIsForever
                QuestLogCache.GetQuest = originalGetQuest
            end)

            it("does not start cleanup or show a finisher when the last objective finishes early", function()
                QuestieMap.UnloadLocalQuestFrames = spy.new(function() end)

                QuestieQuest:UpdateQuest(quest.Id)

                assert.is_false(QuestieQuest.IsReadyToTurnIn(quest))
                assert.spy(QuestieMap.UnloadLocalQuestFrames).was.not_called()
                assert.spy(finisher.AddFinisher).was.not_called()
            end)

            it("does not retain an inferred finisher after losing quest completion", function()
                quest.WasComplete = true
                quest.isComplete = true

                assert.is_true(QuestieQuest.HasLostCompletion(quest))
            end)

            it("does not restore stale turn-in readiness on a log rebuild", function()
                quest.WasComplete = true
                quest.isComplete = true
                Questie.db.char.TrackerHiddenQuests = {}
                Questie.db.char.TrackerHiddenObjectives = {}
                QuestieQuest.PopulateObjectiveNotes = function() end
                QuestieMap.UnloadLocalQuestFrames = spy.new(function() end)

                ActiveQuests.Reset()
                QuestieQuest:AddToQuestLog(quest)

                assert.is_nil(quest.isComplete)
                assert.is_false(QuestieQuest.IsReadyToTurnIn(quest))

                -- A later completion must clean up the new objectives, even on the same quest object.
                entry.isComplete = 1
                QuestieQuest:UpdateQuest(quest.Id)
                assert.spy(QuestieMap.UnloadLocalQuestFrames).was.called(1)
            end)
        end)

        it("restores an inferred turn-in on retracking without another cleanup", function()
            quest.isComplete = true
            quest.WasComplete = true
            quest.Color = {}
            quest.sourceItemId = nil
            QuestieMap.UnloadLocalQuestFrames = spy.new(function() end)

            QuestieQuest:PopulateObjectiveNotes(quest)

            assert.spy(finisher.AddFinisher).was.called_with(quest)
            assert.spy(QuestieMap.UnloadLocalQuestFrames).was.not_called()
        end)

        it("keeps the legacy all-objectives-complete workaround for unclassified quests", function()
            compat.IsQuestSequenced = function() return false end
            QuestieQuest.PopulateQuestLogInfo = function() end

            QuestieQuest:UpdateQuest(93927)

            assert.is_true(quest.isComplete)
            assert.is_true(quest.WasComplete)
            assert.spy(finisher.AddFinisher).was.called_with(quest)
        end)

        it("restores the tooltips of a kept untracked quest completed through its objectives", function()
            compat.IsQuestSequenced = function() return false end
            QuestieQuest.PopulateQuestLogInfo = function() end
            Questie.db.profile.showUntrackedTurnInIcons = true

            QuestieQuest:UpdateQuest(93927)

            assert.is_true(quest.isComplete)
            assert.spy(QuestieQuest.RegisterObjectiveTooltips).was.called_with(quest)
            assert.spy(finisher.AddFinisher).was.called_with(quest)
        end)

        it("does not restore tooltips for a quest completed through its objectives when the option is off", function()
            compat.IsQuestSequenced = function() return false end
            QuestieQuest.PopulateQuestLogInfo = function() end
            Questie.db.profile.showUntrackedTurnInIcons = false

            QuestieQuest:UpdateQuest(93927)

            assert.is_true(quest.isComplete)
            assert.spy(QuestieQuest.RegisterObjectiveTooltips).was.not_called()
        end)

        it("does not infer completion from mapped objectives while an unmapped native row is unfinished", function()
            compat.IsQuestSequenced = function() return false end
            QuestieQuest.PopulateQuestLogInfo = function() end
            -- Unending Torment (97291): the database maps 1 of the client's 3 item rows.
            QuestLogCache.TryGetQuest = function()
                return {objectives = {{finished = true}, {finished = true}, {finished = false}}}
            end

            QuestieQuest:UpdateQuest(93927)

            assert.is_nil(quest.isComplete)
            assert.is_nil(quest.WasComplete)
            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        it("shows the finisher when the accepted quest state is complete", function()
            QuestieQuest.PopulateQuestLogInfo = function() end
            QuestieQuest.RegisterObjectiveTooltips = function() end
            quest.IsComplete = function() return 1 end

            QuestieQuest:UpdateQuest(93927)

            assert.is_true(quest.WasComplete)
            assert.spy(finisher.AddFinisher).was.called_with(quest)
        end)

        it("should not add the finisher when the quest was abandoned and accepted again during the icon unload", function()
            QuestieQuest.PopulateQuestLogInfo = function() end
            QuestieQuest.RegisterObjectiveTooltips = function() end
            quest.IsComplete = function() return 1 end
            local unloaded
            ---@param _work fun()
            ---@param _delay number
            ---@param _message string?
            ---@param callback fun()
            QuestieLoader:ImportModule("ThreadLib").Thread = function(_work, _delay, _message, callback) unloaded = callback end

            QuestieQuest:UpdateQuest(93927)
            -- AbandonQuest and AcceptQuest reset the progress of the same quest object
            quest.WasComplete = nil
            quest.isComplete = nil
            unloaded()

            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        it("should not add the inferred finisher when the quest was abandoned and accepted again during the icon unload", function()
            compat.IsQuestSequenced = function() return false end
            QuestieQuest.PopulateQuestLogInfo = function() end
            local unloaded
            ---@param _work fun()
            ---@param _delay number
            ---@param _message string?
            ---@param callback fun()
            QuestieLoader:ImportModule("ThreadLib").Thread = function(_work, _delay, _message, callback) unloaded = callback end

            QuestieQuest:UpdateQuest(93927)
            quest.WasComplete = nil
            quest.isComplete = nil
            unloaded()

            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        -- The broadcast reads QuestLogCache. A quest turned in before the icon unload finishes has already left it.
        it("broadcasts a complete quest without waiting for the icon unload", function()
            QuestieQuest.PopulateQuestLogInfo = function() end
            QuestieQuest.RegisterObjectiveTooltips = function() end
            quest.IsComplete = function() return 1 end
            QuestieLoader:ImportModule("ThreadLib").Thread = function() end

            QuestieQuest:UpdateQuest(93927)

            assert.spy(Questie.SendMessage).was.called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", 93927)
        end)

        it("broadcasts an inferred complete quest without waiting for the icon unload", function()
            compat.IsQuestSequenced = function() return false end
            QuestieQuest.PopulateQuestLogInfo = function() end
            QuestieLoader:ImportModule("ThreadLib").Thread = function() end

            QuestieQuest:UpdateQuest(93927)

            assert.is_true(quest.isComplete)
            assert.spy(Questie.SendMessage).was.called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", 93927)
        end)

        it("does not infer completion from absent objective mappings even when a finisher exists", function()
            quest.Objectives = {}
            QuestLogCache.GetQuest = function() return {isComplete = 0} end
            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "item", text = "Read note: 0/1"}}
            end

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.is_nil(quest.isComplete)
            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        it("does not infer completion from absent objective mappings while a native row is unfinished", function()
            compat.IsQuestSequenced = function() return false end
            quest.Objectives = {}
            QuestLogCache.GetQuest = function() return {isComplete = 0} end
            -- Destruction in Deadmines (92753): the database has no objectives, the client one unfinished row.
            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "monster", text = "0/1 Explosives placed", finished = false}}
            end

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.is_nil(quest.isComplete)
            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        it("does not infer completion from an empty stage or a trigger-end location", function()
            quest.Objectives = {}
            quest.triggerEnd = {1}
            QuestLogCache.GetQuest = function() return {isComplete = 0} end
            QuestieQuest.GetAllLeaderBoardDetails = function() return {} end

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.is_nil(quest.isComplete)
            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        -- The cache infers completion for a quest the client lists no rows for, though Blizzard reports it incomplete.
        -- Each finisher request draws a full set of icons, so a second one stacks copies on the turn-in.
        it("requests the finisher of a complete quest without objectives once", function()
            quest.Objectives = {}
            quest.IsComplete = function() return 1 end
            QuestLogCache.GetQuest = function() return {isComplete = 1} end
            QuestieQuest.GetAllLeaderBoardDetails = function() return {} end
            QuestieQuest.RegisterObjectiveTooltips = function() end

            QuestieQuest:UpdateQuest(93927)

            assert.is_true(quest.isComplete)
            assert.spy(finisher.AddFinisher).was.called(1)
            assert.spy(finisher.AddFinisher).was.called_with(quest)
        end)

        it("gives a failed quest without objective mappings no finisher", function()
            compat.IsQuestSequenced = function() return false end
            quest.Objectives = {}
            QuestLogCache.GetQuest = function() return {isComplete = -1} end
            QuestieQuest.GetAllLeaderBoardDetails = function() return {} end

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.is_nil(quest.isComplete)
            assert.spy(finisher.AddFinisher).was.not_called()
        end)

        it("preserves accepted completion when no database objectives exist", function()
            quest.Objectives = {}
            QuestLogCache.GetQuest = function() return {isComplete = 1} end
            QuestieQuest.GetAllLeaderBoardDetails = function() return {} end

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.is_true(quest.isComplete)
        end)

        it("requires every native row to remain finished even when the mapped objective still looks complete", function()
            compat.IsQuestSequenced = function() return false end
            quest.isComplete = true
            local rows = {{finished = true}}
            QuestLogCache.TryGetQuest = function() return {objectives = rows} end

            assert.is_false(QuestieQuest.HasLostCompletion(quest))
            rows[2] = {finished = false}
            assert.is_true(QuestieQuest.HasLostCompletion(quest))
        end)

        it("resets if native completion loses its evidence or starts a sequenced stage", function()
            quest.WasComplete = true
            QuestLogCache.TryGetQuest = function() return {objectives = {{finished = true}}} end
            assert.is_true(QuestieQuest.HasLostCompletion(quest))
            compat.IsQuestSequenced = function() return false end
            QuestLogCache.TryGetQuest = function() return {objectives = {}} end
            assert.is_true(QuestieQuest.HasLostCompletion(quest))
            QuestLogCache.TryGetQuest = function() end
            assert.is_true(QuestieQuest.HasLostCompletion(quest))
        end)

        for _, completion in ipairs({"native", "inferred"}) do
            it("keeps the existing pins on repeated " .. completion .. " completion", function()
                QuestieQuest.PopulateQuestLogInfo = function() end
                QuestieMap.UnloadLocalQuestFrames = spy.new(function() end)
                compat.IsQuestSequenced = function() return false end
                quest.IsComplete = function() return completion == "native" and 1 or 0 end

                QuestieQuest:UpdateQuest(quest.Id)
                QuestieQuest:UpdateQuest(quest.Id)

                assert.spy(QuestieMap.UnloadLocalQuestFrames).was.called(1)
                assert.spy(Questie.SendMessage).was.called(2)
                assert.spy(finisher.AddFinisher).was.called(2)
            end)
        end

        describe("pending completion cleanup", function()
            ---@type {work: fun(), finish: fun(), fail: fun()}[] @Run completion and its callbacks separately to simulate a log change.
            local jobs

            before_each(function()
                jobs = {}
                quest.IsComplete = function() return 1 end
                QuestieQuest.PopulateQuestLogInfo = function() end
                QuestieMap.UnloadLocalQuestFrames = spy.new(function() end)
                ---@param work fun()
                ---@param _delay number
                ---@param _message string?
                ---@param finish fun()
                ---@param fail fun()
                QuestieLoader:ImportModule("ThreadLib").Thread = function(work, _delay, _message, finish, fail)
                    jobs[#jobs + 1] = {work = work, finish = finish, fail = fail}
                end
            end)

            it("waits for the first unload before drawing the finisher", function()
                QuestieQuest:UpdateQuest(quest.Id)
                QuestieQuest:UpdateQuest(quest.Id)
                assert.are.equal(1, #jobs)
                assert.spy(finisher.AddFinisher).was.not_called()

                jobs[1].work()
                jobs[1].finish()
                assert.spy(finisher.AddFinisher).was.called(1)
            end)

            it("keeps a turn-in hidden if untracked during cleanup and restores it once retracked", function()
                local tracked = true
                QuestieQuest.ShouldShowQuestNotes = function() return tracked end
                Questie.db.profile.showUntrackedTurnInIcons = false
                QuestieQuest:UpdateQuest(quest.Id)
                jobs[1].work()
                tracked = false
                jobs[1].finish()
                QuestieQuest:UpdateQuest(quest.Id)
                assert.spy(finisher.AddFinisher).was.not_called()

                tracked = true
                quest.sourceItemId = nil
                QuestieQuest:PopulateObjectiveNotes(quest)
                assert.spy(finisher.AddFinisher).was.called(1)
                assert.are.equal(1, #jobs)
            end)

            it("requests one party update after cleanup even when there were no frames", function()
                QuestieQuest:UpdateQuest(quest.Id)
                jobs[1].work()
                assert.spy(partyObjectives.ScheduleUpdate).was.not_called()

                jobs[1].finish()
                QuestieQuest:UpdateQuest(quest.Id)
                assert.spy(partyObjectives.ScheduleUpdate).was.called_with(partyObjectives, quest.Id)
                assert.spy(partyObjectives.ScheduleUpdate).was.called(1)
                assert.spy(finisher.AddFinisher).was.called(2)
            end)

            it("retries after a failed unload and wakes the party renderer", function()
                QuestieQuest:UpdateQuest(quest.Id)
                jobs[1].fail()
                assert.spy(partyObjectives.ScheduleUpdate).was.called_with(partyObjectives, quest.Id)

                QuestieQuest:UpdateQuest(quest.Id)
                assert.are.equal(2, #jobs)
                assert.spy(finisher.AddFinisher).was.not_called()
            end)

            it("drops inferred readiness after a failed unload and can infer completion again", function()
                compat.IsQuestSequenced = function() return false end
                quest.IsComplete = function() return 0 end
                local row = {finished = true}
                QuestLogCache.TryGetQuest = function() return {objectives = {row}} end
                QuestieQuest:UpdateQuest(quest.Id)
                assert.is_true(QuestieQuest.IsReadyToTurnIn(quest))

                jobs[1].fail()
                row.finished = false
                QuestieQuest:UpdateQuest(quest.Id)
                assert.is_false(QuestieQuest.IsReadyToTurnIn(quest))
                assert.spy(finisher.AddFinisher).was.not_called()

                row.finished = true
                QuestieQuest:UpdateQuest(quest.Id)
                jobs[2].work()
                jobs[2].finish()
                assert.is_true(QuestieQuest.IsReadyToTurnIn(quest))
                assert.spy(finisher.AddFinisher).was.called(1)
            end)

            for _, completion in ipairs({"native", "inferred"}) do
                it("keeps " .. completion .. " cleanup when the log rebuild yields before restoring this quest", function()
                    compat.IsQuestSequenced = function() return false end
                    quest.IsComplete = function() return completion == "native" and 1 or 0 end
                    QuestLogCache.TryGetQuest = function() return {objectives = {{finished = true}}} end
                    quest.sourceItemId = nil
                    quest.Color = {1, 1, 1}
                    QuestieQuest.CheckQuestSourceItem = function() return true end
                    Questie.db.char.TrackerHiddenQuests = {}
                    Questie.db.char.TrackerHiddenObjectives = {}
                    QuestieQuest:UpdateQuest(quest.Id)

                    -- GetAllQuestIds has reset the index but has not reached AddToQuestLog for this quest yet.
                    ActiveQuests.Reset()
                    jobs[1].work()
                    jobs[1].finish()
                    assert.spy(QuestieMap.UnloadLocalQuestFrames).was.called_with(quest.Id)
                    assert.spy(partyObjectives.ScheduleUpdate).was.called(1)
                    assert.spy(finisher.AddFinisher).was.not_called()

                    QuestieQuest:AddToQuestLog(quest)
                    assert.spy(finisher.AddFinisher).was.called_with(quest)
                    assert.are.equal(1, #jobs)
                end)
            end

            it("keeps the party update when the rebuild starts between unloading and the callback", function()
                QuestieQuest:UpdateQuest(quest.Id)
                jobs[1].work()
                ActiveQuests.Reset()
                jobs[1].finish()

                assert.spy(partyObjectives.ScheduleUpdate).was.called_with(partyObjectives, quest.Id)
                assert.spy(finisher.AddFinisher).was.not_called()
                ActiveQuests.Restore(quest.Id, quest)
                QuestieQuest:UpdateQuest(quest.Id)
                assert.spy(finisher.AddFinisher).was.called(1)
                assert.are.equal(1, #jobs)
            end)

            it("ignores an older failure during the next acceptance's cleanup", function()
                QuestieQuest:UpdateQuest(quest.Id)
                ActiveQuests.Add(quest.Id, quest)
                quest.WasComplete = nil
                QuestieQuest:UpdateQuest(quest.Id)
                jobs[1].fail()

                assert.is_true(quest.WasComplete)
                assert.spy(partyObjectives.ScheduleUpdate).was.not_called()
                QuestieQuest:UpdateQuest(quest.Id)
                assert.are.equal(2, #jobs)
                assert.spy(finisher.AddFinisher).was.not_called()
            end)

            it("does not unload or redraw a reaccepted quest from an older job", function()
                QuestieQuest:UpdateQuest(quest.Id)
                ActiveQuests.Remove(quest.Id)
                ActiveQuests.Add(quest.Id, quest)

                jobs[1].work()
                jobs[1].finish()
                assert.spy(QuestieMap.UnloadLocalQuestFrames).was.not_called()
                assert.spy(finisher.AddFinisher).was.not_called()
                assert.spy(partyObjectives.ScheduleUpdate).was.not_called()
            end)
        end)
    end)

    describe("SmoothReset", function()
        local originalCTimer, originalThreadCallback, originalThreadInstant
        local replacements

        local function replace(owner, key, value)
            replacements[#replacements + 1] = {owner, key, owner[key]}
            owner[key] = value
        end

        before_each(function()
            replacements = {}
            originalCTimer = _G.C_Timer
            local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
            originalThreadCallback = ThreadLib.ThreadCallbackInstant
            originalThreadInstant = ThreadLib.ThreadInstant
            ThreadLib.ThreadCallbackInstant = function(_, callback) callback() end
            QuestLogCache.TestGameCache = function() return true end
            replace(QuestieLoader:ImportModule("MapDrawQueue"), "IsEmpty", function() return true end)
            QuestieLoader:ImportModule("QuestieDBMIntegration").ClearAll = function() end
            QuestieLoader:ImportModule("QuestieMenu").OnLogin = function() end
            QuestieLoader:ImportModule("QuestieCompat").GetQuestsCompleted = function() return {} end
            QuestieLoader:ImportModule("QuestieProfessions").Update = function() end
            QuestieLoader:ImportModule("QuestieReputation").Update = function() end
            QuestieQuest.ClearAllToolTips = function() end
            QuestieQuest.GetAllQuestIdsNoObjectives = function() end
        end)

        after_each(function()
            for index = #replacements, 1, -1 do
                local entry = replacements[index]
                entry[1][entry[2]] = entry[3]
            end
            _G.C_Timer = originalCTimer
            QuestieLoader:ImportModule("ThreadLib").ThreadCallbackInstant = originalThreadCallback
            QuestieLoader:ImportModule("ThreadLib").ThreadInstant = originalThreadInstant
            QuestieQuest._isResetting = nil
        end)

        -- A quest no longer complete keeps no stale flags, which would hide its objectives until its next log change
        it("should clear the derived completion of logged quests before rebuilding the quest log", function()
            local tick
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            local quest = {Id = 5, WasComplete = true, isComplete = true}
            ActiveQuests.Reset()
            ActiveQuests.Add(5, quest)
            ActiveQuests.Add(6)

            QuestieQuest:SmoothReset()
            for _ = 1, 7 do
                tick()
            end

            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
            assert.is_nil(ActiveQuests.Get(5))
            assert.is_nil(ActiveQuests.Get(6))
        end)

        it("should restore the source item objective of each logged quest", function()
            local tick
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            local quest = {Id = 5}
            QuestieQuest.GetAllQuestIdsNoObjectives = function() ActiveQuests.Reset()
            ActiveQuests.Add(5, quest) end
            QuestieDB.GetQuest = function() return nil end
            QuestieQuest.CheckQuestSourceItem = spy.new(function() end)
            QuestieQuest.UpdateQuest = spy.new(function() end)

            QuestieQuest:SmoothReset()
            for _ = 1, 10 do
                tick()
            end

            -- Spies store copies of their arguments, so the module table logged with self no longer equals QuestieQuest
            local sourceItemCall = QuestieQuest.CheckQuestSourceItem.calls[1]
            assert.are.same({5, true}, {sourceItemCall.vals[2], sourceItemCall.vals[3]})
            assert.are.equal(5, QuestieQuest.UpdateQuest.calls[1].vals[2])
        end)

        it("rebuilds party objectives after resetting settings, including previously refused draws", function()
            local tick
            local finished = false
            _G.C_Timer = {
                After = function() end,
                NewTicker = function(_, callback)
                    tick = callback
                    return {Cancel = function() finished = true end}
                end,
            }
            AvailableQuests.CalculateAndDrawAll = function(callback) callback() end
            local QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
            local resettingWhenRebuilt
            replace(QuestiePartyObjectives, "Update", spy.new(function() resettingWhenRebuilt = QuestieQuest._isResetting end))
            ActiveQuests.Reset()

            QuestieQuest:SmoothReset()
            for _ = 1, 20 do
                if finished then
                    break
                end
                tick()
            end

            assert.is_true(finished)
            assert.spy(QuestiePartyObjectives.Update).was.called(1)
            assert.is_nil(resettingWhenRebuilt)
        end)

        it("should keep the acceptance of a quest still logged after the rebuild", function()
            local tick
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            local quest = {Id = 5, SpecialObjectives = {}}
            local acceptance = ActiveQuests.Add(5, quest)
            QuestieDB.GetQuest = function() return quest end
            QuestieQuest.GetAllQuestIdsNoObjectives = function()
                ActiveQuests.Reset()
                ActiveQuests.Restore(5, quest)
            end
            QuestieQuest.CheckQuestSourceItem = function() end
            QuestieQuest.UpdateQuest = function() end

            QuestieQuest:SmoothReset()
            for _ = 1, 10 do
                tick()
            end

            assert.is_true(ActiveQuests.IsCurrent(acceptance))
        end)

        it("should not update a quest that left the quest log during the reset", function()
            local tick
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            local quest = {Id = 5, SpecialObjectives = {}}
            local removedQuest = {Id = 6, SpecialObjectives = {}}
            QuestieDB.GetQuest = function(questId) return questId == 5 and quest or removedQuest end
            QuestieQuest.GetAllQuestIdsNoObjectives = function()
                ActiveQuests.Reset()
                ActiveQuests.Restore(5, quest)
                ActiveQuests.Restore(6, removedQuest)
            end
            AvailableQuests.CalculateAndDrawAll = function(callback)
                ActiveQuests.Remove(6)
                callback()
            end
            QuestieQuest.CheckQuestSourceItem = spy.new(function() end)
            QuestieQuest.UpdateQuest = spy.new(function() end)

            QuestieQuest:SmoothReset()
            for _ = 1, 10 do
                tick()
            end

            assert.spy(QuestieQuest.UpdateQuest).was.called(1)
            assert.are.equal(5, QuestieQuest.UpdateQuest.calls[1].vals[2])
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.called(1)
        end)

        it("should not populate special objectives of a quest that left the quest log before the thread ran", function()
            local tick
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            local quest = {Id = 5, SpecialObjectives = {{}}}
            QuestieDB.GetQuest = function() return quest end
            QuestieQuest.GetAllQuestIdsNoObjectives = function()
                ActiveQuests.Reset()
                ActiveQuests.Restore(5, quest)
            end
            QuestieQuest.CheckQuestSourceItem = function() end
            QuestieQuest.UpdateQuest = function() end
            QuestieQuest.PopulateObjective = spy.new(function() end)
            local pending = {}
            QuestieLoader:ImportModule("ThreadLib").ThreadInstant = function(work) table.insert(pending, work) end

            QuestieQuest:SmoothReset()
            for _ = 1, 10 do
                tick()
            end
            ActiveQuests.Remove(5)
            for _, work in ipairs(pending) do work() end

            assert.are.equal(1, #pending)
            assert.spy(QuestieQuest.PopulateObjective).was.not_called()
        end)

        it("should redraw required item markers only for quests still incomplete when the thread runs", function()
            local tick
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            local completed, delayed, incomplete = 5, 6, 7
            local questLog = {
                [completed] = {isComplete = 1},
                [delayed] = {isComplete = 0},
                [incomplete] = {isComplete = 0},
            }
            local quests = {}
            for questId in pairs(questLog) do
                quests[questId] = {
                    Id = questId, Objectives = {}, ObjectiveData = {},
                    IsComplete = function(quest) return questLog[quest.Id].isComplete end,
                    SpecialObjectives = {{
                        Id = 8, Type = "item", Color = {}, isSpecial = true,
                        spawnList = {[8] = {
                            Id = 8, Name = "Required item", TooltipKey = "m_1",
                            Spawns = {[1] = {{10, 20}}}, GetIconScale = function() return 1 end,
                        }},
                    }},
                }
            end
            local pending, draws, finishers, tooltips = {}, {}, {}, {}
            local threadLib = QuestieLoader:ImportModule("ThreadLib")
            replace(threadLib, "Thread",
                ---@param work fun()
                ---@param _delay number
                ---@param _message string?
                ---@param callback fun()
                function(work, _delay, _message, callback) work() callback() end)
            threadLib.ThreadCallbackInstant = function(work, callback) work() callback() end
            threadLib.ThreadInstant = function(work) table.insert(pending, work) end
            QuestieDB.GetQuest = function(questId) return quests[questId] end
            QuestieQuest.GetAllQuestIdsNoObjectives = function()
                for questId, quest in pairs(quests) do ActiveQuests.Restore(questId, quest) end
            end
            QuestieQuest.CheckQuestSourceItem = function() end
            replace(QuestLogCache, "GetQuest", function(questId) return questLog[questId] end)
            replace(QuestLogCache, "GetQuestObjectives", function() return {} end)
            replace(Questie.db, "profile", {enableObjectives = true, objectiveFilterDistance = 0})
            replace(QuestieLoader:ImportModule("HBD"), "GetWorldCoordinatesFromZone", function() return 0, 0 end)
            replace(QuestieLoader:ImportModule("Phasing"), "IsSpawnVisible", function() return true end)
            replace(QuestieLoader:ImportModule("QuestieLib"), "Euclid", function() return 0 end)
            replace(ZoneDB, "GetUiMapIdByAreaId", function() return 10 end)
            replace(ZoneDB, "GetDungeonLocation", function() end)
            replace(QuestieMap, "DrawWorldIcon", function(_, data) draws[data.Id] = true end)
            replace(QuestieMap, "UnloadLocalQuestFrames", function() end)
            replace(QuestieLoader:ImportModule("QuestiePartyObjectives"), "ScheduleUpdate", function() end)
            replace(QuestieLoader:ImportModule("QuestFinisher"), "AddFinisher", function(quest) finishers[quest.Id] = true end)
            replace(QuestieLoader:ImportModule("QuestieTooltips"), "RegisterObjectiveTooltip", function(_, questId, key)
                tooltips[questId] = key
            end)
            local oldIcon = {Unload = function() end}
            local unload = spy.new(function() end)
            replace(QuestieLoader:ImportModule("QuestieFramePool"), "UnloadFrame", unload)
            replace(_G, "QuestieTestSpecialIcon", oldIcon)
            replace(QuestieMap, "questIdFrames", {[completed] = {"QuestieTestSpecialIcon"}})
            ActiveQuests.Add(completed, quests[completed])

            QuestieQuest:SmoothReset()
            for _ = 1, 10 do tick() end
            questLog[delayed].isComplete = 1
            QuestieQuest:UpdateQuest(delayed)
            for _, work in ipairs(pending) do coroutine.wrap(work)() end

            assert.are.equal(oldIcon, unload.calls[1].refs[2])
            assert.are.same({[completed] = true, [delayed] = true}, finishers)
            assert.are.same({[completed] = "m_1", [delayed] = "m_1", [incomplete] = "m_1"}, tooltips)
            assert.are.same({[incomplete] = true}, draws)
        end)
    end)

    describe("ClearAllNotes", function()
        it("should unload the frames even when a logged quest has no quest object", function()
            local QuestieFramePool = QuestieLoader:ImportModule("QuestieFramePool")
            local originalUnloadFrame = QuestieFramePool.UnloadFrame
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            local icon = {Unload = function() end}
            _G.QuestieTestFrame = icon
            QuestieMap.questIdFrames = {[1] = {"QuestieTestFrame"}}
            ActiveQuests.Add(1)

            coroutine.wrap(function() QuestieQuest:ClearAllNotes() end)()
            local unloadFrame = QuestieFramePool.UnloadFrame
            QuestieFramePool.UnloadFrame = originalUnloadFrame
            _G.QuestieTestFrame = nil

            assert.are.equal(icon, unloadFrame.calls[1].refs[2])
            assert.are.same({}, QuestieMap.questIdFrames)
        end)
    end)

    describe("ClearAllToolTips", function()
        it("should reset the tooltip lookups even when a logged quest has no quest object", function()
            local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
            QuestieTooltips.lookupByKey = {["m_1"] = {}}
            ActiveQuests.Add(1)

            QuestieQuest:ClearAllToolTips()

            assert.are.same({}, QuestieTooltips.lookupByKey)
        end)
    end)

    describe("hiding a quest", function()
        local QUEST_ID = 123
        local shownAsHidden, icons

        ---@param questId QuestId
        ---@param isHiddenAtFirst boolean
        ---@param isHiddenAnyway boolean? By something else than the player hiding the quest
        ---@return table icon
        local function DrawIcon(questId, isHiddenAtFirst, isHiddenAnyway)
            local icon = {
                hidden = isHiddenAtFirst,
                ShouldBeHidden = function() return isHiddenAnyway or Questie.db.char.hidden[questId] == true end,
            }
            icon.FakeHide = function() icon.hidden = true end
            icon.FakeShow = function() icon.hidden = false end
            icons[questId] = icons[questId] or {}
            table.insert(icons[questId], icon)
            return icon
        end

        before_each(function()
            Questie.db.char = {hidden = {}}
            AvailableQuests.RemoveQuest = spy.new(function() end)
            icons = {}
            QuestieMap.GetFramesForQuest = function(_, questId) return icons[questId] or {} end
            shownAsHidden = nil
            JourneyWindow.Refresh = function() shownAsHidden = Questie.db.char.hidden[QUEST_ID] == true end
        end)

        it("should remove it from the map as an available quest, and calculate them again when it is shown again", function()
            QuestieQuest:HideQuest(QUEST_ID)
            assert.is_true(Questie.db.char.hidden[QUEST_ID])
            assert.spy(AvailableQuests.RemoveQuest).was.called_with(QUEST_ID)
            assert.spy(CommsVisibility.ScheduleSnapshot).was.called(1)

            QuestieQuest:UnhideQuest(QUEST_ID)
            assert.is_nil(Questie.db.char.hidden[QUEST_ID])
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
            assert.spy(CommsVisibility.ScheduleSnapshot).was.called(2)
        end)

        -- Removed icons would come back with the next update of the quest
        it("should hide its icons while it is in the quest log, and show them again", function()
            ActiveQuests.Add(QUEST_ID)
            local icon, finisher, iconOfAnotherQuest = DrawIcon(QUEST_ID, false), DrawIcon(QUEST_ID, false), DrawIcon(456, false)

            QuestieQuest:HideQuest(QUEST_ID)
            assert.are_same({true, true, false}, {icon.hidden, finisher.hidden, iconOfAnotherQuest.hidden})
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()

            QuestieQuest:UnhideQuest(QUEST_ID)
            assert.are_same({false, false, false}, {icon.hidden, finisher.hidden, iconOfAnotherQuest.hidden})
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()
            assert.spy(CommsVisibility.ScheduleSnapshot).was.called(2)
        end)

        it("hides and restores party icons even when the player doesn't have the quest", function()
            local icon = DrawIcon(QUEST_ID, false)

            QuestieQuest:HideQuest(QUEST_ID)
            assert.is_true(icon.hidden)

            QuestieQuest:UnhideQuest(QUEST_ID)

            assert.is_false(icon.hidden)
        end)

        -- The tracker hides the objectives of a quest, but not where to turn it in
        it("should only show the icons again that nothing else hides", function()
            ActiveQuests.Add(QUEST_ID)
            Questie.db.char.TrackerHiddenQuests = {[QUEST_ID] = true}
            local objective, finisher = DrawIcon(QUEST_ID, true, true), DrawIcon(QUEST_ID, false)
            QuestieQuest:HideQuest(QUEST_ID)

            QuestieQuest:UnhideQuest(QUEST_ID)

            assert.are_same({true, false}, {objective.hidden, finisher.hidden})
        end)

        for _, isInQuestLog in ipairs({false, true}) do
            it("should show in the Journey right away, " .. (isInQuestLog and "in" or "not in") .. " the quest log", function()
                if isInQuestLog then ActiveQuests.Add(QUEST_ID) end

                QuestieQuest:HideQuest(QUEST_ID)
                assert.is_true(shownAsHidden)

                QuestieQuest:UnhideQuest(QUEST_ID)
                assert.is_false(shownAsHidden)
            end)
        end
    end)

    describe("ToggleNotes manual icons", function()
        local mapIcon
        local minimapIcon
        local originalProfile
        local originalManualFrames
        local originalQuestFrames
        local originalThreadInstant
        local originalThreadCallback
        local ThreadLib

        ---@param miniMapIcon boolean
        ---@return {miniMapIcon: boolean, hidden: boolean, FakeHide: luassert.spy, FakeShow: luassert.spy}
        local function _CreateIcon(miniMapIcon)
            return {
                miniMapIcon = miniMapIcon,
                hidden = false,
                FakeHide = spy.new(function(icon) icon.hidden = true end),
                FakeShow = spy.new(function(icon) icon.hidden = false end),
            }
        end

        before_each(function()
            originalProfile = Questie.db.profile
            Questie.db.profile = {enabled = true, enableMapIcons = true, enableMiniMapIcons = true}
            originalManualFrames = QuestieMap.manualFrames
            originalQuestFrames = QuestieMap.questIdFrames
            QuestieMap.questIdFrames = {}
            QuestieMap.manualFrames = {
                any = {[3014] = {"QuestieTestManualMapIcon", "QuestieTestManualMinimapIcon"}},
            }
            mapIcon = _CreateIcon(false)
            minimapIcon = _CreateIcon(true)
            _G.QuestieTestManualMapIcon = mapIcon
            _G.QuestieTestManualMinimapIcon = minimapIcon

            ---@type ThreadLib
            ThreadLib = QuestieLoader:ImportModule("ThreadLib")
            originalThreadInstant = ThreadLib.ThreadInstant
            originalThreadCallback = ThreadLib.ThreadCallbackInstant
            ThreadLib.ThreadInstant = function(callback) coroutine.wrap(callback)() end
            ThreadLib.ThreadCallbackInstant = function(_, callback) callback() end
        end)

        after_each(function()
            Questie.db.profile = originalProfile
            QuestieMap.manualFrames = originalManualFrames
            QuestieMap.questIdFrames = originalQuestFrames
            ThreadLib.ThreadInstant = originalThreadInstant
            ThreadLib.ThreadCallbackInstant = originalThreadCallback
            _G.QuestieTestManualMapIcon = nil
            _G.QuestieTestManualMinimapIcon = nil
        end)

        it("should leave map markers visible when minimap icons are disabled", function()
            Questie.db.profile.enableMiniMapIcons = false

            QuestieQuest:ToggleNotes(false)

            assert.is_false(mapIcon.hidden)
            assert.is_true(minimapIcon.hidden)
        end)

        it("should leave minimap markers visible when map icons are disabled", function()
            Questie.db.profile.enableMapIcons = false

            QuestieQuest:ToggleNotes(false)

            assert.is_true(mapIcon.hidden)
            assert.is_false(minimapIcon.hidden)
        end)

        it("should not restore disabled minimap markers when map icons are toggled off and on", function()
            Questie.db.profile.enableMiniMapIcons = false
            QuestieQuest:ToggleNotes(false)
            Questie.db.profile.enableMapIcons = false
            QuestieQuest:ToggleNotes(false)
            Questie.db.profile.enableMapIcons = true

            QuestieQuest:ToggleNotes(true)

            assert.is_false(mapIcon.hidden)
            assert.is_true(minimapIcon.hidden)
        end)

        it("should not restore disabled map markers when minimap icons are toggled off and on", function()
            Questie.db.profile.enableMapIcons = false
            QuestieQuest:ToggleNotes(false)
            Questie.db.profile.enableMiniMapIcons = false
            QuestieQuest:ToggleNotes(false)
            Questie.db.profile.enableMiniMapIcons = true

            QuestieQuest:ToggleNotes(true)

            assert.is_true(mapIcon.hidden)
            assert.is_false(minimapIcon.hidden)
        end)

        it("should restore only enabled map types after the global icon toggle", function()
            Questie.db.profile.enableMiniMapIcons = false
            Questie.db.profile.enabled = false
            QuestieQuest:ToggleNotes(false)
            assert.is_true(mapIcon.hidden)
            assert.is_true(minimapIcon.hidden)

            Questie.db.profile.enabled = true
            QuestieQuest:ToggleNotes(true)

            assert.is_false(mapIcon.hidden)
            assert.is_true(minimapIcon.hidden)
        end)

        it("should keep manual markers hidden when icons are globally disabled", function()
            Questie.db.profile.enabled = false
            QuestieQuest:ToggleNotes(false)

            QuestieQuest:ToggleNotes(true)

            assert.is_true(mapIcon.hidden)
            assert.is_true(minimapIcon.hidden)
        end)

        it("should leave manual markers alone when quest objectives are disabled", function()
            Questie.db.profile.enableObjectives = false

            QuestieQuest:ToggleNotes(false)

            assert.is_false(mapIcon.hidden)
            assert.is_false(minimapIcon.hidden)
        end)

        for _, marker in ipairs({{group = "any", id = -31}, {group = "Repair", id = 2994}}) do
            it("should respect map settings for manual group " .. marker.group .. " and ID " .. marker.id, function()
                QuestieMap.manualFrames = {
                    [marker.group] = {[marker.id] = {"QuestieTestManualMapIcon", "QuestieTestManualMinimapIcon"}},
                }
                Questie.db.profile.enableMapIcons = false
                QuestieQuest:ToggleNotes(false)
                assert.is_true(mapIcon.hidden)
                assert.is_false(minimapIcon.hidden)

                Questie.db.profile.enableMapIcons = true
                QuestieQuest:ToggleNotes(true)
                assert.is_false(mapIcon.hidden)
                assert.is_false(minimapIcon.hidden)
            end)
        end

        describe("with hideUnexploredMapIcons", function()
            local originalUtils

            before_each(function()
                originalUtils = QuestieMap.utils
                Questie.db.profile.hideUnexploredMapIcons = true
                mapIcon.x, mapIcon.y, mapIcon.UiMapID = 50, 60, 1429
                minimapIcon.x, minimapIcon.y, minimapIcon.UiMapID = 50, 60, 1429
            end)

            after_each(function()
                QuestieMap.utils = originalUtils
            end)

            it("should hide townsfolk icons in unexplored areas", function()
                QuestieMap.utils = {IsExplored = function() return false end}

                QuestieQuest:ToggleNotes(false)

                assert.is_true(mapIcon.hidden)
                assert.is_true(minimapIcon.hidden)
            end)

            it("should keep icons shown from search visible in unexplored areas", function()
                QuestieMap.utils = {IsExplored = function() return false end}
                mapIcon.manualType = "any"
                minimapIcon.manualType = "any"

                QuestieQuest:ToggleNotes(false)

                assert.is_false(mapIcon.hidden)
                assert.is_false(minimapIcon.hidden)
            end)

            it("should keep townsfolk icons in explored areas visible", function()
                QuestieMap.utils = {IsExplored = function() return true end}

                QuestieQuest:ToggleNotes(false)

                assert.is_false(mapIcon.hidden)
                assert.is_false(minimapIcon.hidden)
            end)

            it("should keep townsfolk icons visible when the option is off", function()
                QuestieMap.utils = {IsExplored = function() return false end}
                Questie.db.profile.hideUnexploredMapIcons = false

                QuestieQuest:ToggleNotes(true)

                assert.is_false(mapIcon.hidden)
                assert.is_false(minimapIcon.hidden)
            end)

            it("should show townsfolk icons again once their area is explored", function()
                local explored = false
                QuestieMap.utils = {IsExplored = function() return explored end}
                QuestieQuest:ToggleNotes(false)
                assert.is_true(mapIcon.hidden)

                explored = true
                QuestieQuest:ToggleNotes(true)

                assert.is_false(mapIcon.hidden)
                assert.is_false(minimapIcon.hidden)
            end)
        end)

        it("should not repeat hide or show calls for unchanged visibility", function()
            Questie.db.profile.enableMiniMapIcons = false
            QuestieQuest:ToggleNotes(false)
            QuestieQuest:ToggleNotes(false)
            assert.spy(mapIcon.FakeHide).was.not_called()
            assert.spy(minimapIcon.FakeHide).was.called(1)

            Questie.db.profile.enableMiniMapIcons = true
            QuestieQuest:ToggleNotes(true)
            QuestieQuest:ToggleNotes(true)
            assert.spy(mapIcon.FakeShow).was.not_called()
            assert.spy(minimapIcon.FakeShow).was.called(1)
        end)
    end)

    describe("GetAllQuestIds", function()
        local originalQuestPointers, originalQuestLog, originalSendMessage

        before_each(function()
            originalSendMessage = Questie.SendMessage
            originalQuestPointers = QuestieDB.QuestPointers
            originalQuestLog = QuestLogCache.questLog_DO_NOT_MODIFY
        end)

        after_each(function()
            Questie.SendMessage = originalSendMessage
            QuestieDB.QuestPointers = originalQuestPointers
            QuestLogCache.questLog_DO_NOT_MODIFY = originalQuestLog
        end)

        it("should not throw an error when called from a coroutine", function()
            QuestLogCache.questLog_DO_NOT_MODIFY = {}

            local co = coroutine.create(function()
                QuestieQuest:GetAllQuestIds()
            end)

            assert.is_true(coroutine.resume(co))
        end)

        it("should throw an error when not called from a coroutine", function()
            assert.has_error(function()
                QuestieQuest:GetAllQuestIds()
            end, "GetAllQuestIds must be called from a coroutine")
        end)

        local function startRebuild()
            QuestieDB.QuestPointers = {}
            local questLog = {}
            for questId = 1, 20 do
                questLog[questId] = {title = "Quest " .. questId}
                QuestieDB.QuestPointers[questId] = true
            end
            QuestLogCache.questLog_DO_NOT_MODIFY = questLog
            QuestieDB.GetQuest = function() return nil end
            QuestieCombatQueue.Queue = function() end

            local co = coroutine.create(function()
                QuestieQuest:GetAllQuestIds()
            end)
            assert.is_true(coroutine.resume(co))
            assert.are.equal("suspended", coroutine.status(co))
            for questId in pairs(questLog) do
                if not ActiveQuests.Get(questId) then
                    return co, questId
                end
            end
            error("Expected a quest still waiting to be restored")
        end

        local function finishRebuild(co)
            while coroutine.status(co) ~= "dead" do
                local ok, err = coroutine.resume(co)
                assert.is_true(ok, err)
            end
        end

        it("should not log a quest that left the quest log while the rebuild was yielding", function()
            local co, removedQuestId = startRebuild()
            QuestLogCache.questLog_DO_NOT_MODIFY[removedQuestId] = nil
            finishRebuild(co)

            assert.is_nil(ActiveQuests.Get(removedQuestId))
        end)

        local function adoptDuringRebuild()
            local co, questId = startRebuild()
            local quest = {
                Id = questId, WasComplete = true, isComplete = true, IsComplete = function() return 0 end,
                Objectives = {}, SpecialObjectives = {}, sourceItemId = 0,
            }
            QuestieDB.GetQuest = function(id) if id == questId then return quest end end
            QuestLogCache.TryGetQuest = function() return {isComplete = 0, objectives = {{finished = false}}} end
            Questie.db.char.TrackerHiddenQuests = {}
            Questie.db.char.TrackerHiddenObjectives = {}
            QuestieQuest.PopulateQuestLogInfo = function() end
            QuestieQuest.ShouldShowQuestNotes = function() return true end
            QuestieQuest.PopulateObjectiveNotes = spy.new(function() end)
            local unloaded
            AvailableQuests.RemoveQuest = function(_, callback) unloaded = callback end
            dofile("Modules/Quest/Lifecycle/QuestLifecycle.lua")
            QuestieLoader:ImportModule("QuestLifecycle"):AdoptQuest(questId)

            Questie.SendMessage = spy.new(function() end)
            finishRebuild(co)
            return questId, unloaded
        end

        local function checkAdoption(questId)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called(1)
            assert.spy(Questie.SendMessage).was.called(1)
            assert.spy(Questie.SendMessage).was.called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", questId)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
        end

        it("lets a quest adopted during the rebuild finish unloading before drawing and broadcasting", function()
            local questId, unloaded = adoptDuringRebuild()
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
            unloaded()
            checkAdoption(questId)
        end)

        it("keeps the adoption callback when another rebuild finishes before the unload", function()
            local questId, unloaded = adoptDuringRebuild()
            finishRebuild(coroutine.create(function() QuestieQuest:GetAllQuestIds() end))
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
            unloaded()
            checkAdoption(questId)
        end)

        it("keeps the adoption callback when the unload finishes during a second rebuild", function()
            local questId, unloaded = adoptDuringRebuild()
            local second = coroutine.create(function() QuestieQuest:GetAllQuestIds() end)
            assert(coroutine.resume(second))
            unloaded()
            finishRebuild(second)
            checkAdoption(questId)
        end)
    end)

    describe("AddToQuestLog", function()
        before_each(function()
            QuestieQuest.UpdateQuest = spy.new(function() end)
            QuestieQuest.CheckQuestSourceItem = spy.new(function() end)
            QuestieQuest.PopulateQuestLogInfo = spy.new(function() end)
            QuestieQuest.ShouldShowQuestNotes = function() return true end
            QuestieQuest.PopulateObjectiveNotes = spy.new(function() end)
        end)

        it("leaves a failed quest to UpdateQuest, which draws it as available again", function()
            local quest = {Id = 5, IsComplete = function() return -1 end}

            QuestieQuest:AddToQuestLog(quest)

            assert.are.equal(quest, ActiveQuests.Get(5).quest)
            assert.spy(QuestieQuest.UpdateQuest).was.called_with(QuestieQuest, 5)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
        end)

        it("hides the icons the tracker hid before drawing the quest's notes", function()
            Questie.db.char.TrackerHiddenQuests = {[5] = true}
            Questie.db.char.TrackerHiddenObjectives = {["5 2"] = true}
            local quest = {Id = 5, IsComplete = function() return 0 end, Objectives = {{Index = 1}, {Index = 2}}, SpecialObjectives = {}}
            local hiddenWhenDrawn
            QuestieQuest.PopulateObjectiveNotes = spy.new(function()
                hiddenWhenDrawn = {quest.HideIcons, quest.Objectives[1].HideIcons, quest.Objectives[2].HideIcons}
            end)

            QuestieQuest:AddToQuestLog(quest)

            assert.are.equal(quest, ActiveQuests.Get(5).quest)
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.called_with(QuestieQuest, 5, true)
            assert.are.same({true, nil, true}, hiddenWhenDrawn)
        end)

        describe("with hideUntrackedQuestsMapIcons", function()
            local QuestieTooltips, originalProfile, originalRemoveQuest

            before_each(function()
                QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
                originalProfile = Questie.db.profile
                originalRemoveQuest = QuestieTooltips.RemoveQuest
                Questie.db.profile = {hideUntrackedQuestsMapIcons = true, showUntrackedTurnInIcons = true}
                Questie.db.char.TrackerHiddenQuests = {}
                Questie.db.char.TrackerHiddenObjectives = {}
                QuestieTooltips.RemoveQuest = spy.new(function() end)
                QuestieQuest.ShouldShowQuestNotes = function() return false end
            end)

            after_each(function()
                Questie.db.profile = originalProfile
                QuestieTooltips.RemoveQuest = originalRemoveQuest
            end)

            local function untrackedQuest(complete)
                local quest = {Id = 5, IsComplete = function() return complete end, Objectives = {}, SpecialObjectives = {}}
                QuestieDB.GetQuest = function() return quest end
                return quest
            end

            it("draws the finisher and keeps the tooltip of an untracked completed quest", function()
                local quest = untrackedQuest(1)

                QuestieQuest:AddToQuestLog(quest)

                assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, quest)
                assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
            end)

            it("removes the tooltip of an untracked completed quest when the option is off", function()
                Questie.db.profile.showUntrackedTurnInIcons = false
                local quest = untrackedQuest(1)

                QuestieQuest:AddToQuestLog(quest)

                assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
                assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 5)
            end)

            it("does not draw the objectives of an untracked incomplete quest", function()
                local quest = untrackedQuest(0)

                QuestieQuest:AddToQuestLog(quest)

                assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
                assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 5)
            end)

            describe("when all objectives are finished while the game flag is still 0", function()
                local compat, originalIsSequenced

                before_each(function()
                    compat = QuestieLoader:ImportModule("QuestieCompat")
                    originalIsSequenced = compat.IsQuestSequenced
                    compat.IsQuestSequenced = function() return false end
                end)

                after_each(function()
                    compat.IsQuestSequenced = originalIsSequenced
                end)

                it("derives the completion and keeps the turn-in of an untracked quest", function()
                    local quest = untrackedQuest(0)
                    quest.Objectives = {{Index = 1, Completed = true}, {Index = 2, Completed = true}}

                    QuestieQuest:AddToQuestLog(quest)

                    assert.is_true(quest.isComplete)
                    assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, quest)
                    assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
                end)

                it("does not derive the completion while the client lists an unfinished objective", function()
                    local quest = untrackedQuest(0)
                    quest.Objectives = {{Index = 1, Completed = true}}
                    QuestLogCache.TryGetQuest = function() return {objectives = {{finished = true}, {finished = false}}} end

                    QuestieQuest:AddToQuestLog(quest)

                    assert.is_nil(quest.isComplete)
                    assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
                    assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 5)
                end)

                it("does not derive the completion of a sequenced quest", function()
                    compat.IsQuestSequenced = function() return true end
                    local quest = untrackedQuest(0)
                    quest.Objectives = {{Index = 1, Completed = true}}

                    QuestieQuest:AddToQuestLog(quest)

                    assert.is_nil(quest.isComplete)
                    assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 5)
                end)

                it("does not derive the completion when an objective is unfinished", function()
                    local quest = untrackedQuest(0)
                    quest.Objectives = {{Index = 1, Completed = true}, {Index = 2, Completed = false}}

                    QuestieQuest:AddToQuestLog(quest)

                    assert.is_nil(quest.isComplete)
                    assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 5)
                end)
            end)
        end)
    end)

    describe("Missing quest warnings", function()
        local originalSessionWarnings
        local originalDebugEnabled
        local originalIsSoD
        local originalWarning
        local originalQuestPointers
        local originalQuestLog

        before_each(function()
            originalSessionWarnings = Questie._sessionWarnings
            originalDebugEnabled = Questie.db.profile.debugEnabled
            originalIsSoD = Questie.IsSoD
            originalWarning = Questie.Warning
            originalQuestPointers = QuestieDB.QuestPointers
            originalQuestLog = QuestLogCache.questLog_DO_NOT_MODIFY
            Questie._sessionWarnings = {}
            Questie.db.profile.debugEnabled = false
            Questie.IsSoD = false
            Questie.Warning = spy.new(function() end)
            QuestieDB.QuestPointers = {}
            QuestLogCache.questLog_DO_NOT_MODIFY = {[42] = {title = "Missing quest"}}
            dofile("Localization/l10n.lua")
        end)

        after_each(function()
            Questie._sessionWarnings = originalSessionWarnings
            Questie.db.profile.debugEnabled = originalDebugEnabled
            Questie.IsSoD = originalIsSoD
            Questie.Warning = originalWarning
            QuestieDB.QuestPointers = originalQuestPointers
            QuestLogCache.questLog_DO_NOT_MODIFY = originalQuestLog
        end)

        it("should not consume the once-per-session warning before debug mode is enabled", function()
            QuestieQuest:GetAllQuestIdsNoObjectives()
            coroutine.wrap(function() QuestieQuest:GetAllQuestIds() end)()

            assert.spy(Questie.Warning).was.not_called()
            assert.is_nil(Questie._sessionWarnings[42])

            Questie.db.profile.debugEnabled = true
            QuestieQuest:GetAllQuestIdsNoObjectives()
            coroutine.wrap(function() QuestieQuest:GetAllQuestIds() end)()

            assert.spy(Questie.Warning).was.called(1)
            assert.spy(Questie.Warning).was.called_with(
                "The quest 42 is missing from Questie's database. Please report this on GitHub or Discord!")
            assert.is_true(Questie._sessionWarnings[42])
        end)
    end)

    describe("PopulateQuestLogInfo", function()
        local originalGetQuest
        local originalGetLeaderBoardDetails
        local originalWarning
        local originalRemoveQuest, originalAddFinisher
        local QuestFinisher

        before_each(function()
            originalWarning = Questie.Warning
            Questie.Warning = spy.new(function() end)
            originalGetQuest = QuestLogCache.GetQuest
            originalGetLeaderBoardDetails = QuestieQuest.GetAllLeaderBoardDetails
            dofile("Modules/Libs/QuestieLib.lua")
            QuestLogCache.GetQuest = function() return {isComplete = 0} end
            ActiveQuests.Add(42, {})
            originalRemoveQuest = AvailableQuests.RemoveQuest
            QuestFinisher = QuestieLoader:ImportModule("QuestFinisher")
            originalAddFinisher = QuestFinisher.AddFinisher
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) callback() end)
            QuestFinisher.AddFinisher = spy.new(function() end)
            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "monster", text = "Wolf slain: 0/1", numFulfilled = 0, numRequired = 1}}
            end
        end)

        after_each(function()
            QuestLogCache.GetQuest = originalGetQuest
            QuestieQuest.GetAllLeaderBoardDetails = originalGetLeaderBoardDetails
            Questie.Warning = originalWarning
            AvailableQuests.RemoveQuest = originalRemoveQuest
            QuestFinisher.AddFinisher = originalAddFinisher
        end)

        it("keeps an unfinished log objective instead of treating the quest as empty and adding its finisher", function()
            local native = {type = "log", text = "Read the note.",
                numFulfilled = 1, numRequired = 1, finished = false}
            QuestieQuest.GetAllLeaderBoardDetails = function() return {native} end
            local quest = {
                Id = 42, ObjectiveData = {{Id = 100, Type = "event"}}, Objectives = {}, SpecialObjectives = {},
                Finisher = {NPC = {123}},
            }

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.is_nil(quest.isComplete)
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
            assert.spy(QuestFinisher.AddFinisher).was.not_called()
            assert.are.equal("log", quest.Objectives[1].Type)
            assert.are.equal("Read the note.", quest.Objectives[1].Description)
            assert.is_false(quest.Objectives[1].Completed)
            assert.are.equal(0, quest.Objectives[1].Collected)
            assert.are.equal(1, native.numFulfilled)
        end)

        it("preserves native indices and special-objective completion links when a log row precedes a monster row", function()
            local native = {
                {type = "log", text = "Read the note.",
                    numFulfilled = 1, numRequired = 1, finished = false},
                {type = "monster", text = "Wolf slain: 2/5",
                    numFulfilled = 2, numRequired = 5, finished = false},
            }
            QuestieQuest.GetAllLeaderBoardDetails = function() return native end
            local special = {RealObjectiveIndex = 1}
            local quest = {
                Id = 42, ObjectiveData = {{Id = 100, Type = "event"}, {Id = 101, Type = "monster"}},
                Objectives = {}, SpecialObjectives = {special},
            }
            QuestieDB.GetQuest = function() return quest end

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.are.equal(1, quest.Objectives[1].Index)
            assert.are.equal(100, quest.Objectives[1].Id)
            assert.are.equal(2, quest.Objectives[2].Index)
            assert.are.equal(101, quest.Objectives[2].Id)
            assert.are.equal(2, quest.Objectives[2].Collected)
            assert.is_false(special.Completed)

            native[1].finished = true
            QuestieQuest:SetObjectivesDirty(42)
            quest.Objectives[1]:Update()
            special:Update()

            assert.is_true(quest.Objectives[1].Completed)
            assert.is_true(special.Completed)
            assert.is_false(quest.Objectives[2].Completed)
        end)

        it("creates a row described by an extra objective once the quest log shows it, with the extra objective's spawns", function()
            local native = {
                {type = "event", text = "Scout the camp: 0/1", numFulfilled = 0, numRequired = 1, finished = false},
            }
            QuestieQuest.GetAllLeaderBoardDetails = function() return native end
            local towerSpawns = {{Spawns = {[1519] = {{40.5, 60.5}}}}}
            local quest = {
                Id = 42,
                ObjectiveData = {
                    {Type = "event", Coordinates = {[1519] = {{10.5, 20.5}}}},
                    {Type = "event", Icon = 3, spawnList = towerSpawns},
                },
                Objectives = {}, SpecialObjectives = {},
            }
            QuestieDB.GetQuest = function() return quest end

            QuestieQuest:PopulateQuestLogInfo(quest)

            -- Some quests add rows while they are being done
            assert.are_same({}, quest.Objectives[1].spawnList)
            assert.is_nil(quest.Objectives[2])

            native[2] = {type = "event", text = "Scout the tower: 0/1", numFulfilled = 0, numRequired = 1, finished = false}
            QuestieQuest:SetObjectivesDirty(42)
            QuestieQuest:PopulateQuestLogInfo(quest)

            local tower = quest.Objectives[2]
            assert.are.equal(towerSpawns, tower.spawnList)
            assert.are.equal(3, tower.Icon)
            assert.are.equal("Scout the tower", tower.Description)
            assert.is_false(tower.Completed)

            native[2].finished = true
            native[2].numFulfilled = 1
            QuestieQuest:SetObjectivesDirty(42)
            tower:Update()

            assert.is_true(tower.Completed)
        end)

        it("treats a linked extra objective as not done while the progress of its quest is reset", function()
            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "monster", text = "Wolf slain: 5/5", numFulfilled = 5, numRequired = 5, finished = true}}
            end
            local special = {RealObjectiveIndex = 1}
            local quest = {
                Id = 42, ObjectiveData = {{Id = 101, Type = "monster"}},
                Objectives = {}, SpecialObjectives = {special},
            }
            QuestieDB.GetQuest = function() return quest end
            QuestieQuest:PopulateQuestLogInfo(quest)
            assert.is_true(special.Completed)

            -- As QuestLifecycle does before populating the quest again
            quest.Objectives = {}
            special:Update()

            assert.is_falsy(special.Completed)
        end)

        it("does not warn for a log objective with no objective data table", function()
            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "log", text = "Read the note."}}
            end
            local quest = {Id = 42, Objectives = {}, SpecialObjectives = {}}

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.spy(Questie.Warning).was.not_called()
            assert.are_same({}, quest.Objectives)
        end)

        it("does not warn for a log objective with no mapped objective data entry", function()
            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "log", text = "Read the note."}}
            end
            local quest = {Id = 42, ObjectiveData = {}, Objectives = {}, SpecialObjectives = {}}

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.spy(Questie.Warning).was.not_called()
            assert.are_same({}, quest.Objectives)
        end)

        it("warns with the quest ID and text when non-log objective data is missing", function()
            local quest = {Id = 42, ObjectiveData = {}, Objectives = {}, SpecialObjectives = {}}

            QuestieQuest:PopulateQuestLogInfo(quest)

            assert.spy(Questie.Warning).was.called_with("Missing objective data for quest ", 42, " ", "Wolf slain: 0/1")
            assert.are_same({}, quest.Objectives)
        end)

        it("keeps counter-free native wording when creating and updating shared objectives", function()
            local quest = {Id = 42, ObjectiveData = {{Id = 100}}, Objectives = {}, SpecialObjectives = {}}

            QuestieQuest:PopulateQuestLogInfo(quest)

            local objective = quest.Objectives[1]
            assert.equals("Wolf slain", objective.Description)

            QuestieQuest.GetAllLeaderBoardDetails = function()
                return {{type = "monster", text = "2/5 Timber Wolves slain", numFulfilled = 2, numRequired = 5}}
            end
            objective.isUpdated = false
            objective:Update()

            assert.equals("Timber Wolves slain", objective.Description)
            assert.are.equal(2, objective.Collected)
        end)

        it("should not read leaderboard details when the quest left the quest log", function()
            local quest = {Id = 42, ObjectiveData = {{Id = 100}}, Objectives = {}, SpecialObjectives = {}}
            QuestieQuest:PopulateQuestLogInfo(quest)
            local objective = quest.Objectives[1]
            ActiveQuests.Remove(42)
            QuestieQuest.GetAllLeaderBoardDetails = spy.new(function() end)
            objective.isUpdated = false

            objective:Update()

            assert.spy(QuestieQuest.GetAllLeaderBoardDetails).was.not_called()
            assert.is_false(objective.isUpdated)
        end)
    end)

    describe("CheckQuestSourceItem", function()
        local QuestieCompat, originalGetItemCount, itemCount

        before_each(function()
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            originalGetItemCount = QuestieCompat.GetItemCount
            itemCount = 0
            QuestieCompat.GetItemCount = spy.new(function() return itemCount end)
        end)

        after_each(function()
            QuestieCompat.GetItemCount = originalGetItemCount
        end)

        it("should not error when the quest left QuestLogCache", function()
            QuestieDB.GetQuest = function() return {Id = 42, sourceItemId = 5} end
            QuestieQuest.GetAllLeaderBoardDetails = function() end

            assert.is_false(QuestieQuest:CheckQuestSourceItem(42, true))
        end)

        it("should return true when the player owns the source item", function()
            QuestieDB.GetQuest = function() return {Id = 42, sourceItemId = 5} end
            itemCount = 1

            assert.is_true(QuestieQuest:CheckQuestSourceItem(42, false))
            assert.spy(QuestieCompat.GetItemCount).was.called_with(5)
        end)

        it("should return true when the quest has no source item", function()
            QuestieDB.GetQuest = function() return {Id = 42, sourceItemId = 0} end

            assert.is_true(QuestieQuest:CheckQuestSourceItem(42, false))
        end)
    end)

    describe("GetAllLeaderBoardDetails", function()
        it("announces accepted native text using the original objective index", function()
            local objectives = {[3] = {text = "Wolf slain: 2/5", numFulfilled = 2, numRequired = 5}}
            QuestLogCache.GetQuestObjectives = function() return objectives end
            local announce = QuestieLoader:ImportModule("QuestieAnnounce")
            announce.ObjectiveChanged = spy.new(function() end)

            assert.are.equal(objectives, QuestieQuest:GetAllLeaderBoardDetails(42))
            assert.spy(announce.ObjectiveChanged).was.called_with(announce, 42, 3, "Wolf slain: 2/5", 2, 5)
        end)
    end)

    describe("UpdateObjectiveNotes", function()
        local ThreadLib, originalThreadCallback

        before_each(function()
            ThreadLib = QuestieLoader:ImportModule("ThreadLib")
            originalThreadCallback = ThreadLib.ThreadCallbackInstant
            ThreadLib.ThreadCallbackInstant = function(work) work() end
            QuestieQuest.PopulateObjective = spy.new(function() end)
        end)

        after_each(function()
            ThreadLib.ThreadCallbackInstant = originalThreadCallback
        end)

        it("should populate objectives of a quest in the quest log", function()
            local quest = {Id = 42, Objectives = {{}}, SpecialObjectives = {{}}}
            ActiveQuests.Add(42, quest)

            QuestieQuest:UpdateObjectiveNotes(quest)

            assert.spy(QuestieQuest.PopulateObjective).was.called(2)
        end)

        it("should not populate objectives of a quest that is not in the quest log", function()
            local quest = {Id = 42, Objectives = {{}}, SpecialObjectives = {{}}}

            QuestieQuest:UpdateObjectiveNotes(quest)

            assert.spy(QuestieQuest.PopulateObjective).was.not_called()
        end)

        it("should not populate objectives once the acceptance they were scheduled for ended", function()
            local quest = {Id = 42, Objectives = {{}}, SpecialObjectives = {{}}}
            ActiveQuests.Add(42, quest)
            local pending = {}
            ThreadLib.ThreadCallbackInstant = function(work) table.insert(pending, work) end

            QuestieQuest:UpdateObjectiveNotes(quest)
            ActiveQuests.Remove(42)
            ActiveQuests.Add(42, quest)
            for _, work in ipairs(pending) do work() end

            assert.spy(QuestieQuest.PopulateObjective).was.not_called()
        end)
    end)

    describe("PopulateObjective", function()
        local originalLibStub
        before_each(function()
            originalLibStub = _G.LibStub
            _G.LibStub = function()
                return {GetWorldCoordinatesFromZone = function(_, x, y) return x, y, 1 end}
            end
            dofile("Modules/Quest/QuestieQuest.lua")
            QuestieQuest.private.objectiveSpawnListCallTable = {}
        end)
        after_each(function() _G.LibStub = originalLibStub end)

        it("leaves both maps to the polygon cluster markers, drawing no ordinary objective icons", function()
            Questie.db.profile = {enableQuestiePolygons = true, enableObjectives = true, objectiveFilterDistance = 0}
            local Phasing = QuestieLoader:ImportModule("Phasing")
            Phasing.IsSpawnVisible = function() return true end
            ZoneDB.GetUiMapIdByAreaId = function() return 10 end
            ZoneDB.GetDungeonLocation = function() return nil end
            QuestieLoader:ImportModule("QuestieLib").Euclid = function() return 0 end
            QuestieMap.DrawWorldIcon = spy.new(function() return nil, {name = "minimap"} end)
            local Polygon = QuestieLoader:ImportModule("QuestiePolygon")
            local objective = {Index = 1, Description = "Wolves", Type = "monster", Update = function() end,
                Color = {1, 1, 1}, AlreadySpawned = {}, spawnList = {[123] = {Id = 123, Name = "Wolf", Icon = 1,
                    GetIconScale = function() return 1 end, Spawns = {[1] = {{10, 20}}}}}}
            local quest = {Id = 42, Color = {1, 1, 1}, ObjectiveData = {objective}}
            QuestieLoader:ImportModule("QuestieTooltips").RegisterObjectiveTooltip = function() end
            local thread = coroutine.create(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)

            local ok, err = coroutine.resume(thread)
            assert.is_true(ok, err)
            assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
            assert.are.same({}, objective.AlreadySpawned)
            -- Nameplates still read the objective's icon.
            assert.are.equal(1, objective.Icon)
            assert.spy(Polygon.UpdateObjective).was.called_with(quest, objective, 1)
        end)

        it("draws no ordinary objective icons in polygon mode while Questie or its objectives are off", function()
            QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function() return true end
            ZoneDB.GetUiMapIdByAreaId = function() return 10 end
            ZoneDB.GetDungeonLocation = function() return nil end
            QuestieLoader:ImportModule("QuestieLib").Euclid = function() return 0 end
            QuestieLoader:ImportModule("QuestieTooltips").RegisterObjectiveTooltip = function() end
            local Polygon = QuestieLoader:ImportModule("QuestiePolygon")
            -- Switching Questie or its objectives off and on again repopulates every objective. Ordinary
            -- icons drawn while off would show beside the areas once on again.
            for _, switchedOff in ipairs({{enabled = false}, {enableObjectives = false}}) do
                Questie.db.profile = {enableQuestiePolygons = true, enableObjectives = true, objectiveFilterDistance = 0}
                for key, value in pairs(switchedOff) do Questie.db.profile[key] = value end
                QuestieMap.DrawWorldIcon = spy.new(function() return {name = "map"}, {name = "minimap"} end)
                Polygon.UpdateObjective:clear()
                local objective = {Index = 1, Description = "Wolves", Type = "monster", Update = function() end,
                    Color = {1, 1, 1}, AlreadySpawned = {}, spawnList = {[123] = {Id = 123, Name = "Wolf", Icon = 1,
                        GetIconScale = function() return 1 end, Spawns = {[1] = {{10, 20}}}}}}
                local quest = {Id = 42, Color = {1, 1, 1}, ObjectiveData = {objective}}
                local thread = coroutine.create(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)

                local ok, err = coroutine.resume(thread)
                assert.is_true(ok, err)
                assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
                assert.are.same({}, objective.AlreadySpawned)
                -- The polygon path itself draws nothing while switched off.
                assert.spy(Polygon.UpdateObjective).was.called_with(quest, objective, 1)
            end
        end)

        it("retains paired ordinary icons for party objectives even in polygon mode", function()
            Questie.db.profile = {enableQuestiePolygons = true, enableObjectives = true, objectiveFilterDistance = 0}
            QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function() return true end
            ZoneDB.GetUiMapIdByAreaId = function() return 10 end
            ZoneDB.GetDungeonLocation = function() return nil end
            QuestieLoader:ImportModule("QuestieLib").Euclid = function() return 0 end
            QuestieMap.DrawWorldIcon = spy.new(function() return {name = "map"}, {name = "minimap"} end)
            local objective = {Index = 1, Description = "Wolves", Type = "monster", IsPartyObjective = true,
                Update = function() end, Color = {1, 1, 1}, AlreadySpawned = {}, spawnList = {[123] = {Id = 123,
                    Name = "Wolf", Icon = 1, GetIconScale = function() return 1 end, Spawns = {[1] = {{10, 20}}}}}}
            local quest = {Id = 42, Color = {1, 1, 1}, ObjectiveData = {objective}}
            QuestieLoader:ImportModule("QuestieTooltips").RegisterObjectiveTooltip = function() end
            local thread = coroutine.create(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)

            local ok, err = coroutine.resume(thread)
            assert.is_true(ok, err)
            assert.is_nil(QuestieMap.DrawWorldIcon.calls[1].vals[8])
            assert.are.equal(1, #objective.AlreadySpawned[123].mapRefs)
            assert.are.equal(1, #objective.AlreadySpawned[123].minimapRefs)
            assert.spy(QuestieLoader:ImportModule("QuestiePolygon").UpdateObjective).was.not_called()
        end)

        describe("polygon waypoint ownership", function()
            local Polygon, quest, objective, miniFrames, mapFrames, originals
            local originalRendererNew, originalCacheNew

            local function Populate()
                local thread = coroutine.create(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)
                while coroutine.status(thread) ~= "dead" do
                    local ok, err = coroutine.resume(thread)
                    assert.is_true(ok, err)
                end
            end

            before_each(function()
                originals = {C_Timer = _G.C_Timer, WorldMapFrame = _G.WorldMapFrame,
                    CreateFromMixins = _G.CreateFromMixins, MapCanvasDataProviderMixin = _G.MapCanvasDataProviderMixin}
                _G.C_Timer = {After = function() end, NewTicker = function() return {} end}
                _G.MapCanvasDataProviderMixin = {}
                _G.CreateFromMixins = function(base, methods)
                    local result = {}
                    for key, value in pairs(base) do result[key] = value end
                    for key, value in pairs(methods) do result[key] = value end
                    return result
                end
                _G.WorldMapFrame = {GetCanvas = function() return {} end, IsShown = function() return false end,
                    AddDataProvider = function(self, provider) provider:OnAdded(self) end,
                    RemoveDataProvider = function(_, provider) provider:OnRemoved() end}
                local Renderer = QuestieLoader:ImportModule("PolygonRenderer")
                local RenderCache = QuestieLoader:ImportModule("PolygonRenderCache")
                originalRendererNew, originalCacheNew = Renderer.New, RenderCache.New
                local renderer = {}
                Renderer.New = function() return renderer end
                -- Drawing is outside waypoint ownership; the cache remains a separate dependency.
                RenderCache.New = function(renderDependency)
                    assert.are.equal(renderer, renderDependency)
                    return {Present = function() return true end, Hide = function() end,
                        Clear = function() end, Release = function() end}
                end
                QuestieLoader:ImportModule("PolygonNudging").New = function()
                    return {Update = function() end, Remove = function() end, Clear = function() end,
                        SetEnabled = function() end, Reapply = function() end}
                end
                QuestieLoader:ImportModule("PolygonMinimap").New = function()
                    return {Invalidate = function() end, Clear = function() end}
                end
                local WorldMapLayers = QuestieLoader:ImportModule("WorldMapLayers")
                WorldMapLayers.AddLayer, WorldMapLayers.Invalidate = function() end, function() end
                WorldMapLayers.FrameLevel = function() return 10 end
                QuestieLoader:ImportModule("QuestieFrame").Subscribe = function() end
                dofile("Polygon/PolygonGeometry.lua")
                QuestieLoader:ImportModule("PolygonGeometry").Build = spy.new(function(points)
                    return {{uiMapId = 10, x = 10, y = 20, representative = points[1]}}
                end)
                Questie.db.profile = {enableQuestiePolygons = true, enableObjectives = true, objectiveFilterDistance = 0}
                Questie.usedIcons = {[1] = "icon"}
                QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function() return true end
                ZoneDB.GetUiMapIdByAreaId = function(_, areaId) return areaId * 10 end
                ZoneDB.GetDungeonLocation = function() return nil end
                QuestieLoader:ImportModule("QuestieLib").Euclid = function() return 0 end
                QuestieLoader:ImportModule("QuestieTooltips").RegisterObjectiveTooltip = function() end
                QuestieLoader:ImportModule("QuestieFramePool").UnloadFrame = spy.new(function(_, frame) frame.data = nil end)
                miniFrames, mapFrames = {}, {}
                QuestieMap.DrawWorldIcon = spy.new(function(_, data, areaId, x, y, _phase, _showFlag, destination)
                    local mapFrame, miniFrame
                    if destination ~= "minimap" then
                        mapFrame = {data = data, AreaID = areaId, UiMapID = areaId * 10, x = x, y = y,
                            texture = {r = 1, g = 1, b = 1, a = 1, SetVertexColor = function() end},
                            UpdateTexture = function() end}
                        mapFrames[#mapFrames + 1] = mapFrame
                    end
                    if destination ~= "map" then
                        miniFrame = {data = data, AreaID = areaId, miniMapIcon = true, UpdateTexture = function() end}
                        miniFrames[#miniFrames + 1] = miniFrame
                    end
                    return mapFrame, miniFrame
                end)
                QuestieMap.DrawWaypoints = spy.new(function() end)
                QuestieMap.GetScaleValue = function() return 1 end
                QuestieMap.utils = {RescaleIcon = function() end}
                objective = {Index = 1, Description = "Wolves", Type = "monster", Update = function() end,
                    Color = {1, 1, 1}, AlreadySpawned = {}, spawnList = {[123] = {Id = 123, Name = "Wolf", Icon = 1,
                        GetIconScale = function() return 1 end, Spawns = {[1] = {{10, 20}}},
                        Waypoints = {[2] = {{{30, 40}, {40, 50}}}}}}}
                quest = {Id = 42, Color = {1, 1, 1}, ObjectiveData = {objective}}
                ActiveQuests.Add(42, quest)
                dofile("Polygon/QuestiePolygon.lua")
                Polygon = QuestieLoader:ImportModule("QuestiePolygon")
            end)

            after_each(function()
                Polygon.Reset()
                QuestieLoader:ImportModule("PolygonRenderer").New = originalRendererNew
                QuestieLoader:ImportModule("PolygonRenderCache").New = originalCacheNew
                _G.C_Timer = originals.C_Timer
                _G.WorldMapFrame = originals.WorldMapFrame
                _G.CreateFromMixins = originals.CreateFromMixins
                _G.MapCanvasDataProviderMixin = originals.MapCanvasDataProviderMixin
            end)

            it("gives a waypoint-only zone one polygon-owned fallback marker on both maps", function()
                Populate()
                -- The cluster's marker and minimap icon, then the fallback pair for waypoint zone 2.
                assert.are.equal(2, #miniFrames)
                assert.are.equal(2, #mapFrames)
                assert.are.same({}, objective.AlreadySpawned)
                assert.are.same({2, 2}, {mapFrames[2].AreaID, miniFrames[2].AreaID})
                assert.is_not_nil(mapFrames[2].polygonMarker)
                assert.are.equal(mapFrames[2].polygonMarker, miniFrames[2].polygonMinimapMarker)
                -- Route lines attach to icon data: each fallback icon has its own, apart from the cluster's.
                local mapData, minimapData = mapFrames[2].data, miniFrames[2].data
                assert.are_not.equal(mapData, minimapData)
                assert.are_not.equal(mapFrames[1].data, mapData)
                assert.are_not.equal(mapFrames[1].data, minimapData)
                assert.are.same({42, "Wolf"}, {minimapData.Id, minimapData.Name})
                assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, mapFrames[2], nil, {{{30, 40}, {40, 50}}}, 2, nil)

                objective.Collected = 3
                Populate()
                assert.are.equal(2, #miniFrames)
                assert.are.equal(2, #mapFrames)
                assert.spy(QuestieMap.DrawWaypoints).was.called(1)
                assert.spy(QuestieLoader:ImportModule("PolygonGeometry").Build).was.called(1)
            end)

            it("leaves normal paired waypoint-zone drawing unchanged when polygon mode is off", function()
                Questie.db.profile.enableQuestiePolygons = false
                Populate()
                assert.are.equal(2, #miniFrames)
                assert.are.equal(2, #mapFrames)
                assert.are.equal(2, #objective.AlreadySpawned[123].minimapRefs)
                assert.are.equal(2, #objective.AlreadySpawned[123].mapRefs)
                assert.spy(QuestieMap.DrawWaypoints).was.called(1)
                assert.spy(QuestieLoader:ImportModule("PolygonGeometry").Build).was.not_called()
            end)

            it("does not allocate or use recycled map owners after removal during waypoint generation", function()
                local waypoints = {}
                for zone = 2, 62 do waypoints[zone] = {{{30, 40}, {40, 50}}} end
                objective.spawnList[123].Waypoints = waypoints
                local thread = coroutine.create(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)
                assert.is_true(coroutine.resume(thread)) -- Yields after sixty routes.
                -- The cluster's pair, then a fallback pair per routed zone.
                assert.are.equal(61, #miniFrames)
                assert.are.equal(61, #mapFrames)
                assert.spy(QuestieMap.DrawWaypoints).was.called(60)
                Polygon.RemoveQuest(42)
                mapFrames[61].data = {Id = 99} -- A released frame can now belong to another quest.
                local ok, err = coroutine.resume(thread)
                assert.is_true(ok, err)
                assert.are.equal("dead", coroutine.status(thread))
                assert.are.same({61, 61}, {#mapFrames, #miniFrames})
                assert.are.equal(99, mapFrames[61].data.Id)
                assert.spy(QuestieMap.DrawWaypoints).was.called(60)
            end)
        end)

        it("removes completed special-objective polygons using the canonical objective index", function()
            local objective = {Index = 65, Description = "Special", Type = "event", Completed = true,
                Update = function() end, spawnList = {}, AlreadySpawned = {}}
            local thread = coroutine.create(function()
                QuestieQuest:PopulateObjective({Id = 42, ObjectiveData = {}}, 0, objective, false)
            end)
            assert.is_true(coroutine.resume(thread))
            assert.spy(QuestieLoader:ImportModule("QuestiePolygon").RemoveObjective).was.called_with(42, 65)
        end)

        it("colors special objectives by their canonical index, not the shared index 0", function()
            local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            local originalGetObjectiveColor = QuestieLib.GetObjectiveColor
            local color = {0.1, 0.2, 0.3}
            local getObjectiveColor = spy.new(function() return color end)
            QuestieLib.GetObjectiveColor = getObjectiveColor
            local objective = {Index = 65, Description = "Special", Type = "event", Completed = false,
                Update = function() end, spawnList = {}, AlreadySpawned = {}}
            local thread = coroutine.create(function()
                QuestieQuest:PopulateObjective({Id = 42, ObjectiveData = {}}, 0, objective, false)
            end)
            local ok, err = coroutine.resume(thread)
            QuestieLib.GetObjectiveColor = originalGetObjectiveColor
            assert.is_true(ok, err)
            assert.spy(getObjectiveColor).was.called(1)
            local args = getObjectiveColor.calls[1].vals
            assert.are.same({42, 65}, {args[2], args[3]})
            assert.are.equal(color, objective.Color)
        end)

        it("should not throw an error when called from a coroutine", function()
            local quest = {ObjectiveData = {}}
            local objective = {Description = "test"}

            local co = coroutine.create(function()
                QuestieQuest:PopulateObjective(quest, 1, objective, false)
            end)

            assert.is_true(coroutine.resume(co))
        end)

        it("should throw an error when not called from a coroutine", function()
            assert.has_error(function()
                QuestieQuest:PopulateObjective({}, 1, {Description = "test"}, false)
            end, "PopulateObjective must be called from a coroutine")
        end)

        it("does not unload a completed objective's frames after they have been reused for party pins", function()
            local ownData, partyData = {}, {}
            local ownFrame = {data = ownData}
            local partyMapFrame, partyMinimapFrame = {data = partyData}, {data = partyData}
            local objective = {
                Index = 1, Description = "Finished task", Type = "monster", Completed = true, Update = function() end,
                hasRegisteredTooltips = true, spawnList = {[1] = {}},
                AlreadySpawned = {[1] = {data = ownData,
                    mapRefs = {ownFrame, partyMapFrame}, minimapRefs = {partyMinimapFrame}}},
            }
            local pool = QuestieLoader:ImportModule("QuestieFramePool")
            pool.UnloadFrame = spy.new(function() end)
            local thread = coroutine.create(function()
                QuestieQuest:PopulateObjective({Id = 42, ObjectiveData = {}}, 1, objective, false)
            end)

            local ok, err = coroutine.resume(thread)
            assert.is_true(ok, err)
            assert.spy(pool.UnloadFrame).was.called(1)
            assert.spy(pool.UnloadFrame).was.called_with(pool, ownFrame)
            assert.are.same({}, objective.AlreadySpawned)
        end)
    end)

    describe("no-map dungeon objectives", function()
        local entrances, draws, replacements

        local function replace(owner, key, value)
            replacements[#replacements + 1] = {owner, key, owner[key]}
            owner[key] = value
        end

        before_each(function()
            replacements, draws = {}, {}
            entrances = {{1537, 27.63, 47.83}} -- The Hall of Thanes -> Ironforge
            replace(QuestieLoader:ImportModule("HBD"), "GetWorldCoordinatesFromZone", function() end)
            replace(Questie, "Warning", spy.new(function() end))
            replace(Questie.db, "profile", {enableObjectives = true, objectiveFilterDistance = 0})
            replace(ZoneDB, "GetUiMapIdByAreaId", function(_, area) if area == 1537 then return 1455 end end)
            replace(ZoneDB, "GetDungeonLocation", function() return entrances end)
            replace(QuestieLoader:ImportModule("Phasing"), "IsSpawnVisible", function() return true end)
            replace(QuestieLoader:ImportModule("QuestieTooltips"), "RegisterObjectiveTooltip", function() end)
            replace(QuestieLoader:ImportModule("QuestieLib"), "Euclid", function() return 0 end)
            replace(QuestieMap, "DrawWorldIcon", function(_, data, area, x, y)
                draws[#draws + 1] = {area, x, y, data.ObjectiveTargetId}
                return {}, {}
            end)
            dofile("Modules/Quest/QuestieQuest.lua")
            QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        end)

        after_each(function()
            for index = #replacements, 1, -1 do
                local entry = replacements[index]
                entry[1][entry[2]] = entry[3]
            end
        end)

        local function populate(spawnKey)
            local objective = {
                Id = 673474, Index = 1, Type = "object", Description = "Treaty of Understanding",
                Update = function() end, Color = {}, AlreadySpawned = {},
                spawnList = {[spawnKey or 673474] = {
                    Id = 673474, Name = "Treaty of Understanding", Spawns = {[16919] = {{-1, -1}}},
                    GetIconScale = function() return 1 end,
                }},
            }
            local quest = {Id = 96403, ObjectiveData = {objective}, Color = {}}
            coroutine.wrap(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)()
            return objective
        end

        it("draws the entrance without a dungeon UiMap or a 0 override", function()
            -- A creature with the same numeric ID can already own the numeric spawn key.
            local objective = populate("o_673474")

            assert.are.same({{1537, 27.63, 47.83, 673474}}, draws)
            assert.are.equal("o_673474", objective.AlreadySpawned["o_673474"].data.AlreadySpawnedId)
            assert.are.equal(1, #objective.AlreadySpawned["o_673474"].mapRefs)
            assert.spy(Questie.Warning).was.not_called()
        end)

        it("keeps both entrances and their frame references", function()
            entrances[2] = {1537, 40, 50}
            local objective = populate()

            assert.are.same({{1537, 40, 50, 673474}, {1537, 27.63, 47.83, 673474}}, draws)
            assert.are.equal(2, #objective.AlreadySpawned[673474].mapRefs)
            assert.are.equal(2, #objective.AlreadySpawned[673474].minimapRefs)
        end)

        it("reports a missing entrance instead of indexing by nil", function()
            entrances = nil
            populate()

            assert.are.same({}, draws)
            assert.spy(Questie.Warning).was.called_with("[QuestieQuest] Cannot draw quest", 96403, "target", 673474,
                "area", 16919, "missing dungeon entrance or UiMap mapping")
        end)

        describe("with an acceptance", function()
            local quest, objective, acceptance

            before_each(function()
                replace(Questie.db, "profile", {enableObjectives = true, objectiveFilterDistance = 0, enableIconLimit = false})
                local spawns = {}
                for index = 1, 100 do
                    spawns[index] = {index * 0.5, index * 0.5}
                end
                objective = {
                    Id = 1, Index = 1, Type = "monster", Description = "Wolf",
                    Update = function() end, Color = {}, AlreadySpawned = {},
                    spawnList = {[1] = {Id = 1, Name = "Wolf", Spawns = {[1537] = spawns}, GetIconScale = function() return 1 end}},
                }
                quest = {Id = 42, ObjectiveData = {objective}, Color = {}}
                acceptance = ActiveQuests.Add(42, quest)
            end)

            local function populateUntilDone(afterFirstYield)
                local co = coroutine.create(function()
                    QuestieQuest:PopulateObjective(quest, 1, objective, false, acceptance)
                end)
                assert.is_true(coroutine.resume(co))
                afterFirstYield()
                while coroutine.status(co) ~= "dead" do
                    assert.is_true(coroutine.resume(co))
                end
            end

            local function rebuildIncompleteQuest(rows)
                Questie.db.char.TrackerHiddenQuests = {}
                Questie.db.char.TrackerHiddenObjectives = {}
                local entry = {isComplete = 0, objectives = rows}
                QuestLogCache.GetQuest = function() return entry end
                QuestLogCache.TryGetQuest = QuestLogCache.GetQuest
                QuestieQuest.GetAllLeaderBoardDetails = function() return rows end
                QuestieQuest.ShouldShowQuestNotes = function() return true end
                QuestieQuest.CheckQuestSourceItem = function() return true end
                replace(QuestieLoader:ImportModule("QuestieLib"), "GetFullObjectiveText", function(text) return text end)
                replace(QuestieLoader:ImportModule("QuestieLib"), "ColorWheel", function() return {1, 1, 1} end)
                replace(QuestieLoader:ImportModule("ThreadLib"), "ThreadCallbackInstant", function(work, finish)
                    local co = coroutine.create(work)
                    repeat
                        local ok, err = coroutine.resume(co)
                        assert.is_true(ok, err)
                    until coroutine.status(co) == "dead"
                    finish()
                end)
                quest.IsComplete = function() return entry.isComplete end
                quest.isComplete = true
                quest.WasComplete = true
                ActiveQuests.Reset()
                QuestieQuest:AddToQuestLog(quest)
            end

            it("draws the unfinished legacy objective when a completed quest reopens during a rebuild", function()
                replace(Questie, "IsForever", false)
                objective.questId = quest.Id
                objective.Update = QuestieQuest.private.ObjectiveUpdate
                quest.Objectives = {objective}
                quest.SpecialObjectives = {}

                rebuildIncompleteQuest({{text = "Wolf: 0/1", type = "monster", finished = false, numFulfilled = 0, numRequired = 1}})

                assert.are.equal(100, #draws)
                assert.is_false(QuestieQuest.IsReadyToTurnIn(quest))
            end)

            it("redraws a special reserved before completion interrupted a draw on Forever", function()
                replace(Questie, "IsForever", true)
                quest.Objectives = {}
                quest.ObjectiveData = {}
                quest.SpecialObjectives = {objective}
                populateUntilDone(function() quest.WasComplete = true end)
                assert.are.equal(0, #draws)

                rebuildIncompleteQuest({{text = "Visit the shrine", type = "log", finished = true}})

                assert.are.equal(100, #draws)
                assert.is_false(ActiveQuests.IsRetained(acceptance))
            end)

            it("should draw the objective while its acceptance is current", function()
                populateUntilDone(function() end)

                assert.is_true(#draws > 0)
            end)

            it("stops a local draw that yielded before completion", function()
                populateUntilDone(function() quest.WasComplete = true end)
                assert.are.same({}, draws)
            end)

            it("finishes an in-flight draw while a rebuild has temporarily set the quest aside", function()
                populateUntilDone(function() ActiveQuests.Reset() end)

                assert.are.equal(100, #draws)
                assert.are.equal(acceptance, ActiveQuests.Restore(quest.Id, quest))
            end)

            it("drops the old draw when a quest leaves and returns during a rebuild", function()
                populateUntilDone(function()
                    ActiveQuests.Reset()
                    ActiveQuests.Remove(quest.Id)
                    ActiveQuests.Add(quest.Id, quest)
                end)

                assert.are.equal(0, #draws)
            end)

            it("redraws an item that finished and reopened while its quest was untracked", function()
                local row = {text = "Pelts: 4/5", type = "item", numFulfilled = 4, numRequired = 5}
                local entry = {isComplete = 0, objectives = {row, {type = "log", finished = false}}}
                Questie.db.char.complete = {}
                Questie.db.char.AutoUntrackedQuests = {}
                Questie.db.profile.trackerEnabled = true
                Questie.db.profile.autoTrackQuests = true
                Questie.db.profile.hideUntrackedQuestsMapIcons = true
                replace(Questie, "SendMessage", function() end)
                replace(Questie, "IsForever", true)
                replace(QuestieDB, "GetQuest", function() return quest end)
                replace(QuestieDB, "QueryItemSingle", function() end)
                replace(QuestLogCache, "GetQuest", function() return entry end)
                replace(QuestieQuest, "GetAllLeaderBoardDetails", function() return entry.objectives end)
                replace(QuestieLoader:ImportModule("QuestieLib"), "GetFullObjectiveText", function(text) return text end)
                quest.IsComplete = function() return entry.isComplete end
                quest.Objectives = {objective}
                quest.SpecialObjectives = {}
                objective.questId = quest.Id
                objective.Update = QuestieQuest.private.ObjectiveUpdate

                populateUntilDone(function()
                    assert.is_table(objective.AlreadySpawned[1])
                    Questie.db.char.AutoUntrackedQuests[42] = true
                    row.numFulfilled, row.finished = 5, true
                    QuestieQuest:SetObjectivesDirty(42)
                    QuestieQuest:UpdateQuest(42)
                end)
                assert.are.equal(0, #draws)

                row.numFulfilled, row.finished = 4, false
                QuestieQuest:SetObjectivesDirty(42)
                QuestieQuest:UpdateQuest(42)
                Questie.db.char.AutoUntrackedQuests[42] = nil
                populateUntilDone(function() end)
                assert.are.equal(100, #draws)
            end)

            it("can draw targets reserved before a log rebuild replaced the acceptance", function()
                quest.Objectives = {objective}
                populateUntilDone(function()
                    assert.is_table(objective.AlreadySpawned[1])
                    ActiveQuests.Reset()
                    ActiveQuests.Add(quest.Id, quest)
                end)
                assert.are.equal(0, #draws)

                acceptance = ActiveQuests.Get(quest.Id)
                populateUntilDone(function() end)
                assert.are.equal(100, #draws)
            end)

            it("stops a draw when its objective finishes before the quest", function()
                populateUntilDone(function()
                    objective.Completed = true
                    coroutine.wrap(function() QuestieQuest:PopulateObjective(quest, 1, objective, false, acceptance) end)()
                end)
                assert.are.equal(0, #draws)
                assert.are.same({}, objective.AlreadySpawned)
            end)

            it("does not append stale buttons after the same objective reopens", function()
                populateUntilDone(function()
                    objective.Completed = true
                    coroutine.wrap(function() QuestieQuest:PopulateObjective(quest, 1, objective, false, acceptance) end)()
                    objective.Completed = false
                    populateUntilDone(function() end)
                end)
                assert.are.equal(100, #draws)
                assert.are.equal(100, #objective.AlreadySpawned[1].mapRefs)
            end)

            it("still draws a party objective after local completion", function()
                quest.WasComplete = true
                objective.IsPartyObjective = true
                acceptance = nil
                populateUntilDone(function() end)
                assert.is_true(#draws > 0)
            end)

            -- The draw yields after 120 candidates. Cleanup can run before adoption or before the next button.
            for _, count in ipairs({120, 121}) do
                it("keeps all " .. count .. " party spawns when the local quest unloads mid-draw", function()
                    local drawIcon = QuestieMap.DrawWorldIcon
                    dofile("Modules/Map/QuestieMap.lua")
                    QuestieMap.DrawWorldIcon = drawIcon
                    replace(QuestieLoader:ImportModule("QuestiePartyObjectives"), "ScheduleUpdate", function() end)
                    replace(QuestieLoader:ImportModule("QuestieFramePool"), "UnloadFrame", function() end)

                    objective.IsPartyObjective = true
                    Questie.db.profile.partyObjectiveFilterDistance = 0
                    local coords = objective.spawnList[1].Spawns[1537]
                    for index = #coords + 1, count do coords[index] = {index * 0.5, 50} end

                    local draw = coroutine.create(function()
                        QuestieQuest:PopulateObjective(quest, 1, objective, true)
                    end)
                    repeat assert(coroutine.resume(draw)) until #draws > 0 or coroutine.status(draw) == "dead"
                    assert.are.equal("suspended", coroutine.status(draw))

                    -- All buttons for this target share one spawn record. Releasing even one can erase it.
                    local spawn = objective.AlreadySpawned[1]
                    local first = spawn.mapRefs[1]
                    first.data, first.poolGeneration = spawn.data, 1
                    replace(_G, "TestPartyIcon", first)
                    replace(QuestieMap.questIdFrames, quest.Id, {TestPartyIcon = "TestPartyIcon"})
                    coroutine.wrap(function() QuestieMap:UnloadQuestFrames(quest.Id) end)()

                    while coroutine.status(draw) ~= "dead" do assert(coroutine.resume(draw)) end
                    assert.are.equal(spawn, objective.AlreadySpawned[1])
                    assert.are.equal(count, #spawn.mapRefs)
                    assert.are.equal(count, #spawn.minimapRefs)
                end)
            end

            it("should stop drawing once its acceptance ended while it yielded", function()
                populateUntilDone(function() ActiveQuests.Remove(42) end)

                assert.are.same({}, draws)
            end)
        end)
    end)

    describe("RegisterObjectiveTooltips", function()
        before_each(function()
            QuestieQuest.private.objectiveSpawnListCallTable = {}
        end)

        it("should not crash when objectives have nil spawnList (guard against nil in next())", function()
            -- The bug was that RegisterObjectiveTooltips called next(objective.spawnList) without checking if spawnList was nil first
            -- This should complete without error (not crash on "bad argument #1 to next")
            local quest = {
                Id = 123,
                Objectives = {},
                SpecialObjectives = {},
                ObjectiveData = {}
            }

            -- Should not throw an error
            QuestieQuest.RegisterObjectiveTooltips(quest)
            assert.is_true(true)
        end)

        it("should not crash when special objectives have nil spawnList", function()
            -- Same check for SpecialObjectives path
            local quest = {
                Id = 123,
                Objectives = {},
                SpecialObjectives = {},
                ObjectiveData = {}
            }

            -- Should not throw an error
            QuestieQuest.RegisterObjectiveTooltips(quest)
            assert.is_true(true)
        end)

        it("should assign Index to regular objectives if not already set", function()
            local quest = {
                Id = 123,
                Objectives = {
                    [1] = {Description = "Objective 1", spawnList = {}},
                    [5] = {Description = "Objective 5", spawnList = {}},
                },
                SpecialObjectives = {},
                ObjectiveData = {}
            }

            assert.is_nil(quest.Objectives[1].Index)
            assert.is_nil(quest.Objectives[5].Index)

            QuestieQuest.RegisterObjectiveTooltips(quest)

            assert.are_equal(1, quest.Objectives[1].Index)
            assert.are_equal(5, quest.Objectives[5].Index)
        end)

        it("should assign Index to special objectives (64 + loop index) before processing", function()
            local quest = {
                Id = 123,
                Objectives = {},
                SpecialObjectives = {
                    {Description = "Special 1", spawnList = {}},
                    {Description = "Special 2", spawnList = {}},
                },
                ObjectiveData = {}
            }

            assert.is_nil(quest.SpecialObjectives[1].Index)
            assert.is_nil(quest.SpecialObjectives[2].Index)

            QuestieQuest.RegisterObjectiveTooltips(quest)

            assert.are_equal(65, quest.SpecialObjectives[1].Index) -- 64 + 1
            assert.are_equal(66, quest.SpecialObjectives[2].Index) -- 64 + 2
        end)
    end)

    describe("IsQuestTracked", function()
        local QuestieCompat

        before_each(function()
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            Questie.db.profile = Questie.db.profile or {}
            Questie.db.char.AutoUntrackedQuests = {}
            Questie.db.char.TrackedQuests = {}
        end)

        it("defers to the Blizzard watch state when the Questie tracker is disabled", function()
            Questie.db.profile.trackerEnabled = false
            QuestieCompat.GetQuestLogIndexByID = spy.new(function() return 7 end)
            QuestieCompat.IsQuestWatched = spy.new(function() return false end)

            assert.is_false(QuestieQuest:IsQuestTracked(123))
            assert.spy(QuestieCompat.GetQuestLogIndexByID).was.called_with(123)
            assert.spy(QuestieCompat.IsQuestWatched).was.called_with(7)

            QuestieCompat.IsQuestWatched = spy.new(function() return true end)
            assert.is_true(QuestieQuest:IsQuestTracked(123))
        end)

        it("normalizes a nil watch result to false when the tracker is disabled", function()
            Questie.db.profile.trackerEnabled = false
            QuestieCompat.GetQuestLogIndexByID = spy.new(function() return 0 end)
            QuestieCompat.IsQuestWatched = spy.new(function() return nil end)

            assert.is_false(QuestieQuest:IsQuestTracked(123))
        end)

        it("uses Questie's own tables and ignores the watch state when the tracker is enabled", function()
            Questie.db.profile.trackerEnabled = true
            Questie.db.profile.autoTrackQuests = true
            QuestieCompat.IsQuestWatched = spy.new(function() return false end)

            -- autoTrack on and not in AutoUntrackedQuests => tracked
            assert.is_true(QuestieQuest:IsQuestTracked(123))

            Questie.db.char.AutoUntrackedQuests[123] = true
            assert.is_false(QuestieQuest:IsQuestTracked(123))

            -- the Blizzard watch state must not be consulted while the tracker is enabled
            assert.spy(QuestieCompat.IsQuestWatched).was.not_called()
        end)
    end)

    describe("PopulateObjective", function()
        local HBD, originalGetWorldCoordinatesFromZone, patrolsDrawn

        before_each(function()
            HBD = QuestieLoader:ImportModule("HBD")
            originalGetWorldCoordinatesFromZone = HBD.GetWorldCoordinatesFromZone
            HBD.GetWorldCoordinatesFromZone = function(_, x, y) return x, y, 1 end
            Questie.db.profile = {enableObjectives = true, objectiveFilterDistance = 0}
            QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function() return true end
            ZoneDB.GetUiMapIdByAreaId = function(_, areaId) return areaId * 10 end
            ZoneDB.GetDungeonLocation = function() return nil end
            QuestieLoader:ImportModule("QuestieLib").Euclid = function() return 0 end
            QuestieLoader:ImportModule("QuestieTooltips").RegisterObjectiveTooltip = function() end
            QuestieMap.DrawWorldIcon = function(_, data, areaId, x, y)
                return {data = data, AreaID = areaId, x = x, y = y}, {data = data, AreaID = areaId, miniMapIcon = true}
            end
            patrolsDrawn = {}
            QuestieMap.DrawWaypoints = function(_, _, tooltipKey) patrolsDrawn[#patrolsDrawn + 1] = tooltipKey end
        end)

        after_each(function()
            HBD.GetWorldCoordinatesFromZone = originalGetWorldCoordinatesFromZone
        end)

        ---An NPC target spawning and patrolling in zone 1.
        ---@param isRare true?
        local function Target(npcId, isRare)
            return {Id = npcId, Name = "Wolf " .. npcId, Icon = 1, GetIconScale = function() return 1 end,
                Spawns = {[1] = {{10, 20}}}, Waypoints = {[1] = {{{30, 40}, {40, 50}}}}, TooltipKey = "m_" .. npcId,
                Hostile = true, IsRare = isRare}
        end

        ---@return string[] patrolsDrawn The tooltip keys of the NPCs whose patrols were drawn, sorted.
        local function Populate(spawnList)
            local objective = {Index = 1, Description = "Wolves", Type = "monster", Update = function() end,
                Color = {1, 1, 1}, AlreadySpawned = {}, spawnList = spawnList}
            local quest = {Id = 42, Color = {1, 1, 1}, ObjectiveData = {objective}}
            local thread = coroutine.create(function() QuestieQuest:PopulateObjective(quest, 1, objective, false) end)
            while coroutine.status(thread) ~= "dead" do
                local ok, err = coroutine.resume(thread)
                assert.is_true(ok, err)
            end
            table.sort(patrolsDrawn)
            return patrolsDrawn
        end

        it("should leave out a rare target's patrol while a common target shows where to go", function()
            assert.are.same({"m_1"}, Populate({[1] = Target(1), [2] = Target(2, true)}))
        end)

        it("should draw a rare target's patrol when every target is rare", function()
            assert.are.same({"m_2", "m_3"}, Populate({[2] = Target(2, true), [3] = Target(3, true)}))
        end)

        it("should draw a rare target's patrol when the other targets have nothing to show", function()
            local unknown = Target(1)
            unknown.Spawns, unknown.Waypoints = {}, {}

            assert.are.same({"m_2"}, Populate({[1] = unknown, [2] = Target(2, true)}))
        end)
    end)

    describe("objective spawn lists", function()
        local saved, Corrections

        before_each(function()
            Corrections = QuestieLoader:ImportModule("QuestieCorrections")
            saved = {QueryObjectSingle = QuestieDB.QueryObjectSingle, QueryNPCSingle = QuestieDB.QueryNPCSingle,
                GetItem = QuestieDB.GetItem, blacklist = Corrections.questNPCBlacklist}
            Questie.db.profile = {}
            Corrections.questNPCBlacklist = {}
            QuestieDB.QueryObjectSingle = function(_, field) return ({name = "Crate", spawns = {[1] = {{30, 40}}}})[field] end
            QuestieDB.QueryNPCSingle = function(_, field) return ({name = "Wolf", spawns = {[1] = {{10, 20}}}, rank = 0})[field] end
            QuestieDB.GetItem = function()
                return {Id = 7, Sources = {{Type = "object", Id = 456}, {Type = "monster", Id = 123}}}
            end
            dofile("Modules/Quest/QuestieQuestPrivates.lua")
        end)

        after_each(function()
            QuestieDB.QueryObjectSingle, QuestieDB.QueryNPCSingle, QuestieDB.GetItem = saved.QueryObjectSingle,
                saved.QueryNPCSingle, saved.GetItem
            Corrections.questNPCBlacklist = saved.blacklist
        end)

        it("marks game objects, directly and as item sources, but never creatures", function()
            local build, objective = QuestieQuest.private.objectiveSpawnListCallTable, {Description = "Crates"}
            assert.is_true(build.object(456, objective)[456].IsObject)
            local itemSources = build.item(7, objective)
            assert.is_true(itemSources[456].IsObject)
            assert.is_nil(itemSources[123].IsObject)
            assert.is_nil(build.monster(123, objective)[123].IsObject)
        end)
    end)
end)
