dofile("setupTests.lua")

describe("QuestLifecycle", function()
    ---@type QuestLifecycle
    local QuestLifecycle
    ---@type QuestieQuest
    local QuestieQuest
    ---@type AvailableQuests
    local AvailableQuests
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieTooltips
    local QuestieTooltips
    ---@type QuestieTracker
    local QuestieTracker
    ---@type CommsVisibility
    local CommsVisibility
    ---@type QuestLogCache
    local QuestLogCache
    ---@type ActiveQuests
    local ActiveQuests
    ---@type QuestiePolygon
    local QuestiePolygon

    before_each(function()
        _G.WOW_PROJECT_ID = nil
        Questie.db.char = {
            complete = {},
            collapsedQuests = {},
            AutoUntrackedQuests = {},
            hidden = {},
        }
        Questie.SendMessage = spy.new(function() end)

        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.GetQuest = spy.new(function() return nil end)
        QuestieDB.QueryQuestSingle = spy.new(function() return nil end)
        QuestieDB.IsDailyQuest = spy.new(function() return false end)
        QuestieDB.IsRepeatable = spy.new(function() return false end)
        QuestieDB.IsWeeklyQuest = spy.new(function() return false end)
        QuestieDB.IsMonthlyQuest = spy.new(function() return false end)

        AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
        AvailableQuests.RemoveQuest = spy.new(function() end)
        AvailableQuests.CalculateAndDrawAll = spy.new(function() end)
        dofile("Modules/Quest/ActiveQuests.lua")
        ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")

        QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
        QuestieTooltips.RemoveQuest = spy.new(function() end)

        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        QuestieTracker.RemoveQuest = spy.new(function() end)
        QuestieTracker.QueueUpdate = spy.new(function() end)

        CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
        CommsVisibility.ScheduleSnapshot = spy.new(function() end)

        QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        QuestLogCache.TryGetQuest = spy.new(function() return {} end)

        QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")
        QuestiePolygon.ForgetQuest = spy.new(function() end)

        dofile("Modules/Quest/Lifecycle/QuestLifecycle.lua")
        QuestLifecycle = QuestieLoader:ImportModule("QuestLifecycle")
        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")

        -- Stub out functions in QuestieQuest that are not under test here
        QuestieQuest.PopulateQuestLogInfo = spy.new(function() end)
        QuestieQuest.PopulateObjectiveNotes = spy.new(function() end)
    end)

    describe("AcceptQuest", function()
        it("tracks an unknown quest without creating map enrichment", function()
            QuestieDB.GetQuest = spy.new(function() return nil end)

            Questie.db.char.collapsedQuests[999] = true
            Questie.db.char.AutoUntrackedQuests[999] = true

            QuestLifecycle:AcceptQuest(999)

            assert.is_nil(Questie.db.char.collapsedQuests[999])
            assert.is_nil(Questie.db.char.AutoUntrackedQuests[999])
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
            assert.spy(QuestieDB.QueryQuestSingle).was.not_called()
            assert.is_nil(ActiveQuests.Get(999))
        end)

        it("should log a new quest and populate it", function()
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) callback() end)

            QuestLifecycle:AcceptQuest(100)

            assert.are_equal(quest, ActiveQuests.Get(100).quest)
            assert.spy(CommsVisibility.ScheduleSnapshot).was.called()
            assert.spy(AvailableQuests.RemoveQuest).was.called()
            assert.spy(QuestieQuest.PopulateQuestLogInfo).was.called_with(QuestieQuest, quest)
            assert.spy(Questie.SendMessage).was.called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", 100)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, quest)
        end)

        it("clears completion when a quest is abandoned during a rebuild and accepted again", function()
            local quest = {Id = 100, WasComplete = true, isComplete = true}
            QuestieDB.GetQuest = function() return quest end
            ActiveQuests.Add(100, quest)
            ActiveQuests.Reset()

            QuestLifecycle:AbandonQuest(100)
            QuestLifecycle:AcceptQuest(100)

            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
            assert.are.equal(quest, ActiveQuests.Get(100).quest)
        end)

        it("should reset stale quest state before re-accepting", function()
            local questId = 100
            local quest = {
                IsComplete = function() return 0 end,
                WasComplete = true,
                isComplete = true,
                Objectives = {{}}
            }
            QuestieDB.GetQuest = spy.new(function() return quest end)
            ActiveQuests.Add(questId, quest)

            QuestLifecycle:AcceptQuest(questId)

            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
            assert.are_same({}, quest.Objectives)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, questId)
        end)

        it("should set Alliance tournament eligibility marker", function()
            local allianceQuestId = 13684
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)

            QuestLifecycle:AcceptQuest(allianceQuestId)

            assert.is_true(Questie.db.char.complete[13686])
        end)

        it("should set Horde tournament eligibility marker", function()
            local hordeQuestId = 13691
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)

            QuestLifecycle:AcceptQuest(hordeQuestId)

            assert.is_true(Questie.db.char.complete[13687])
        end)

        it("should set Xiao breadcrumb marker", function()
            local xiaoQuestId = 29577
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)

            QuestLifecycle:AcceptQuest(xiaoQuestId)

            assert.is_true(Questie.db.char.complete[30087])
        end)

        it("should clear character flags on re-accept", function()
            local questId = 100
            Questie.db.char.collapsedQuests = {[questId] = true}
            Questie.db.char.AutoUntrackedQuests = {[questId] = true}
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)

            QuestLifecycle:AcceptQuest(questId)

            assert.is_nil(Questie.db.char.collapsedQuests[questId])
            assert.is_nil(Questie.db.char.AutoUntrackedQuests[questId])
        end)

        it("should keep a quest hidden that the player hid", function()
            Questie.db.char.hidden[100] = true
            QuestieDB.GetQuest = function() return {IsComplete = function() return 0 end} end

            QuestLifecycle:AcceptQuest(100)

            assert.is_true(Questie.db.char.hidden[100])
        end)

        it("should reset and repopulate a failed quest re-accepted in place", function()
            local questId = 100
            local quest = {
                IsComplete = function() return 1 end, -- the giver handed over the quest item with the quest
                Objectives = {{}},
            }
            QuestieDB.GetQuest = spy.new(function() return quest end)
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) callback() end)
            ActiveQuests.Add(questId, quest) -- still logged from the failed acceptance, without flags

            QuestLifecycle:AcceptQuest(questId)

            assert.are_same({}, quest.Objectives)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, questId)
            assert.are_equal(quest, ActiveQuests.Get(questId).quest)
            assert.spy(QuestieQuest.PopulateQuestLogInfo).was.called_with(QuestieQuest, quest)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, quest)
        end)

        it("should not populate a quest abandoned before the giver's frames were unloaded", function()
            local questId = 100
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            local acceptUnloaded -- AcceptQuest's callback; AbandonQuest's comes second
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) acceptUnloaded = acceptUnloaded or callback end)

            QuestLifecycle:AcceptQuest(questId)
            QuestLifecycle:AbandonQuest(questId)
            acceptUnloaded()

            assert.spy(QuestieQuest.PopulateQuestLogInfo).was.not_called()
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
            assert.spy(Questie.SendMessage).was.not_called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", questId)
        end)

        it("should draw a quest abandoned and accepted again during the unload only for the new acceptance", function()
            local questId = 100
            local quest = {Id = questId, IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            local unloads = {}
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloads[#unloads + 1] = callback end)

            QuestLifecycle:AcceptQuest(questId)
            QuestLifecycle:AbandonQuest(questId)
            QuestLifecycle:AcceptQuest(questId)
            for _, unloaded in ipairs(unloads) do
                if unloaded then
                    unloaded()
                end
            end

            assert.spy(QuestieQuest.PopulateQuestLogInfo).was.called(1)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called(1)
        end)

        it("should reset child daily quests when parent is accepted", function()
            local questId = 100
            local childQuestId = 200
            local quest = {IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            QuestieDB.QueryQuestSingle = spy.new(function(_, key)
                if key == "childQuests" then
                    return {childQuestId}
                end
            end)
            QuestieDB.IsDailyQuest = spy.new(function() return true end)
            Questie.db.char.complete[childQuestId] = true

            QuestLifecycle:AcceptQuest(questId)

            assert.is_false(Questie.db.char.complete[childQuestId])
        end)
    end)

    describe("AdoptQuest", function()
        it("should add the quest as at login once the giver's frames are unloaded, keeping what the player chose about it", function()
            local questId = 100
            local quest = {Id = questId}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            QuestieQuest.AddToQuestLog = spy.new(function() end)
            local removedQuestId, unloaded
            AvailableQuests.RemoveQuest = spy.new(function(id, callback)
                removedQuestId, unloaded = id, callback
            end)
            Questie.db.char.collapsedQuests[questId] = true
            Questie.db.char.AutoUntrackedQuests[questId] = true
            Questie.db.char.hidden[questId] = true

            QuestLifecycle:AdoptQuest(questId)

            assert.are_equal(quest, ActiveQuests.Get(questId).quest)
            assert.are_equal(questId, removedQuestId)
            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()

            unloaded()

            assert.spy(QuestieQuest.AddToQuestLog).was.called_with(QuestieQuest, quest)
            assert.spy(Questie.SendMessage).was.called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", questId)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
            assert.spy(CommsVisibility.ScheduleSnapshot).was.called(1)
            assert.is_true(Questie.db.char.collapsedQuests[questId])
            assert.is_true(Questie.db.char.AutoUntrackedQuests[questId])
            assert.is_true(Questie.db.char.hidden[questId])
        end)

        it("should not bring back a quest turned in before the giver's frames were unloaded", function()
            local questId = 100
            local quest = {Id = questId}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            QuestieQuest.AddToQuestLog = spy.new(function() end)
            local adoptionUnloaded -- AdoptQuest's callback; CompleteQuest's comes second
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) adoptionUnloaded = adoptionUnloaded or callback end)

            QuestLifecycle:AdoptQuest(questId)
            QuestLifecycle:CompleteQuest(questId)
            adoptionUnloaded()

            assert.is_nil(ActiveQuests.Get(questId))
            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()
            assert.spy(Questie.SendMessage).was.not_called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", questId)
        end)

        it("should not add a quest the database does not know", function()
            QuestieDB.GetQuest = spy.new(function() return nil end)

            QuestLifecycle:AdoptQuest(999)

            assert.is_nil(ActiveQuests.Get(999))
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
        end)
    end)

    describe("RemoveFramesOfLoggedQuest", function()
        local questId = 100
        local quest, onComplete, unloaded

        before_each(function()
            quest = {Id = questId}
            onComplete = spy.new(function() end)
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloaded = callback end)
        end)

        it("should run onComplete after the unload when the quest is still logged", function()
            ActiveQuests.Add(questId, quest)

            QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)

            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
            assert.spy(onComplete).was.not_called()
            unloaded()
            assert.spy(onComplete).was.called(1)
        end)

        it("should not run onComplete when the quest left the quest log during the unload", function()
            ActiveQuests.Add(questId, quest)

            QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)
            ActiveQuests.Remove(questId)
            unloaded()

            assert.spy(onComplete).was.not_called()
        end)

        it("should not run onComplete when the quest was abandoned and accepted again during the unload", function()
            ActiveQuests.Add(questId, quest)

            QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)
            local staleUnload = unloaded
            QuestLifecycle:AbandonQuest(questId)
            QuestLifecycle:AcceptQuest(questId)
            staleUnload()

            assert.spy(onComplete).was.not_called()
        end)

        it("should not run onComplete when the quest is not logged", function()
            QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)

            assert.spy(AvailableQuests.RemoveQuest).was.called_with(questId)
            assert.spy(onComplete).was.not_called()
        end)

        it("allows another rebuild after a failed unload without drawing over the old frames", function()
            local acceptance = ActiveQuests.Add(questId, quest)
            local fail
            AvailableQuests.RemoveQuest = function(_, _, onError) fail = onError end
            QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)
            ActiveQuests.Reset()
            assert.is_true(ActiveQuests.IsCurrent(acceptance))

            fail("unload failed")
            ActiveQuests.Reset()
            assert.is_false(ActiveQuests.IsCurrent(acceptance))
            assert.spy(onComplete).was.not_called()
        end)

        it("should not run onComplete when the quest left QuestLogCache during the unload", function()
            ActiveQuests.Add(questId, quest)

            QuestLifecycle.RemoveFramesOfLoggedQuest(questId, onComplete)
            QuestLogCache.TryGetQuest = spy.new(function() return nil end)
            unloaded()

            assert.spy(onComplete).was.not_called()
        end)
    end)

    describe("UpdateQuest", function()
        local questId = 100
        local quest, unloaded

        before_each(function()
            quest = {Id = questId, sourceItemId = 0, Objectives = {{}}, IsComplete = function() return 0 end}
            QuestieDB.GetQuest = spy.new(function() return quest end)
            ActiveQuests.Add(questId, quest)
            QuestieQuest.HasLostCompletion = function(q) return q.WasComplete end
            QuestieQuest.UpdateQuest = spy.new(function() end)
            QuestieQuest.CheckQuestSourceItem = spy.new(function() return true end)
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloaded = callback end)
        end)

        it("should draw a quest that needs no reset for its current state", function()
            QuestLifecycle:UpdateQuest(questId)

            assert.spy(QuestieQuest.UpdateQuest).was.called_with(QuestieQuest, questId)
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
        end)

        it("should not update a quest the character has completed", function()
            Questie.db.char.complete[questId] = true

            QuestLifecycle:UpdateQuest(questId)

            assert.spy(QuestieQuest.UpdateQuest).was.not_called()
        end)

        it("keeps the same acceptance until the quest loses its completion evidence", function()
            quest.WasComplete = true
            quest.isComplete = true
            local acceptance = ActiveQuests.Get(questId)
            local finished = true
            QuestieQuest.HasLostCompletion = function() return not finished end

            QuestLifecycle:UpdateQuest(questId)
            assert.is_true(ActiveQuests.IsCurrent(acceptance))
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()

            finished = false
            QuestLifecycle:UpdateQuest(questId)
            assert.is_false(ActiveQuests.IsCurrent(acceptance))
            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
        end)

        it("should reset and redraw a quest that is no longer complete", function()
            quest.WasComplete = true
            quest.isComplete = true
            Questie.db.char.collapsedQuests[questId] = true

            QuestLifecycle:UpdateQuest(questId)

            assert.are_same({}, quest.Objectives)
            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
            assert.is_nil(Questie.db.char.collapsedQuests[questId])
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.called_with(QuestieQuest, questId, true)
            assert.spy(QuestieQuest.UpdateQuest).was.not_called()
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()

            unloaded()

            assert.spy(QuestieQuest.PopulateQuestLogInfo).was.called_with(QuestieQuest, quest)
            assert.spy(Questie.SendMessage).was.called_with(Questie, "QC_ID_BROADCAST_QUEST_UPDATE", questId)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, quest)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
        end)

        it("forgets an interrupted special draw when the quest becomes incomplete again", function()
            local special = {AlreadySpawned = {[1] = {mapRefs = {}, minimapRefs = {}}}, spawnList = {{Id = 1}}}
            quest.SpecialObjectives = {special}
            quest.WasComplete = true

            QuestLifecycle:UpdateQuest(questId)
            unloaded()

            assert.are.same({}, special.AlreadySpawned)
            assert.are.equal(1, quest.SpecialObjectives[1].spawnList[1].Id)
        end)

        it("resets a quest that lost its source item even if all native objectives are finished", function()
            quest.WasComplete = true
            quest.sourceItemId = 254871
            QuestieQuest.HasLostCompletion = function() return false end
            QuestieQuest.CheckQuestSourceItem = function() return false end

            QuestLifecycle:UpdateQuest(questId)

            assert.is_nil(quest.WasComplete)
            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
        end)

        it("should reset and redraw a quest that lost its source item", function()
            quest.sourceItemId = 254871
            QuestieQuest.CheckQuestSourceItem = spy.new(function() return false end)

            QuestLifecycle:UpdateQuest(questId)

            assert.spy(QuestieQuest.CheckQuestSourceItem).was.called_with(QuestieQuest, questId, true)
            assert.spy(QuestieQuest.UpdateQuest).was.not_called()
            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
        end)

        it("should redraw overlapping resets only for the latest one", function()
            local unloads = {}
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloads[#unloads + 1] = callback end)

            quest.WasComplete = true
            QuestLifecycle:UpdateQuest(questId)
            quest.WasComplete = true
            QuestLifecycle:UpdateQuest(questId)
            unloads[1]()
            unloads[2]()

            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called(1)
        end)

        it("should not draw a reset quest turned in before its frames were unloaded", function()
            quest.WasComplete = true

            QuestLifecycle:UpdateQuest(questId)
            QuestLifecycle:CompleteQuest(questId)
            unloaded = AvailableQuests.RemoveQuest.calls[1].vals[2]
            unloaded()

            assert.spy(QuestieQuest.PopulateQuestLogInfo).was.not_called()
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.not_called()
        end)
    end)

    describe("CompleteQuest", function()
        it("should forget the quest's area choices, so a repeatable quest starts fresh", function()
            ActiveQuests.Add(100, {})

            QuestLifecycle:CompleteQuest(100)

            assert.spy(QuestiePolygon.ForgetQuest).was.called_with(100)
        end)

        it("should remove quest from the quest log", function()
            local questId = 100
            ActiveQuests.Add(questId, {WasComplete = true, isComplete = true})

            QuestLifecycle:CompleteQuest(questId)

            assert.is_nil(ActiveQuests.Get(questId))
        end)

        it("should keep a quest hidden that the player hid", function()
            Questie.db.char.hidden[100] = true
            ActiveQuests.Add(100, {})

            QuestLifecycle:CompleteQuest(100)

            assert.is_true(Questie.db.char.hidden[100])
        end)

        it("should reset WasComplete and isComplete flags before removing from log", function()
            local questId = 100
            local quest = {WasComplete = true, isComplete = true}
            ActiveQuests.Add(questId, quest)

            QuestLifecycle:CompleteQuest(questId)

            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
        end)

        it("clears a repeatable quest turned in before the rebuild restores it", function()
            local quest = {Id = 100, WasComplete = true, isComplete = true}
            quest.SpecialObjectives = {{AlreadySpawned = {[1] = {mapRefs = {}, minimapRefs = {}}}}}
            QuestieDB.IsRepeatable = function() return true end
            ActiveQuests.Add(100, quest)
            ActiveQuests.Reset()

            QuestLifecycle:CompleteQuest(100)

            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
            assert.are.same({}, quest.SpecialObjectives[1].AlreadySpawned)
            assert.is_false(Questie.db.char.complete[100])
        end)

        it("should mark non-repeatable quest as complete", function()
            local questId = 100
            QuestieDB.IsRepeatable = spy.new(function() return false end)
            QuestieDB.IsDailyQuest = spy.new(function() return false end)
            QuestieDB.IsWeeklyQuest = spy.new(function() return false end)
            QuestieDB.IsMonthlyQuest = spy.new(function() return false end)

            QuestLifecycle:CompleteQuest(questId)

            assert.is_true(Questie.db.char.complete[questId])
        end)

        it("should not mark repeatable non-daily quest as complete", function()
            local questId = 100
            QuestieDB.IsRepeatable = spy.new(function() return true end)
            QuestieDB.IsDailyQuest = spy.new(function() return false end)
            QuestieDB.IsWeeklyQuest = spy.new(function() return false end)
            QuestieDB.IsMonthlyQuest = spy.new(function() return false end)

            QuestLifecycle:CompleteQuest(questId)

            assert.is_false(Questie.db.char.complete[questId])
        end)

        it("should mark repeatable daily quest as complete", function()
            local questId = 100
            QuestieDB.IsRepeatable = spy.new(function() return true end)
            QuestieDB.IsDailyQuest = spy.new(function() return true end)
            QuestieDB.IsWeeklyQuest = spy.new(function() return false end)
            QuestieDB.IsMonthlyQuest = spy.new(function() return false end)

            QuestLifecycle:CompleteQuest(questId)

            assert.is_true(Questie.db.char.complete[questId])
        end)

        it("should set Alliance champion marker and clear tournament eligibility marker on WotLK+", function()
            _G.WOW_PROJECT_ID = 11 -- WotLK
            dofile("Modules/Expansions.lua")
            local questId = 13699 -- in allianceChampionMarkerQuests
            Questie.db.char.complete[13686] = true

            QuestLifecycle:CompleteQuest(questId)

            _G.WOW_PROJECT_ID = nil
            dofile("Modules/Expansions.lua")
            assert.is_true(Questie.db.char.complete[13700])
            assert.is_false(Questie.db.char.complete[13686])
        end)

        it("should set Horde champion marker and clear tournament eligibility marker on WotLK+", function()
            _G.WOW_PROJECT_ID = 11 -- WotLK
            dofile("Modules/Expansions.lua")
            local questId = 13726 -- in hordeChampionMarkerQuests
            Questie.db.char.complete[13687] = true

            QuestLifecycle:CompleteQuest(questId)

            _G.WOW_PROJECT_ID = nil
            dofile("Modules/Expansions.lua")
            assert.is_true(Questie.db.char.complete[13701])
            assert.is_false(Questie.db.char.complete[13687])
        end)

        it("should remove child quests that are not in the quest log", function()
            local questId = 100
            local childQuestId = 200
            QuestieDB.QueryQuestSingle = spy.new(function(_, key)
                if key == "childQuests" then
                    return {childQuestId}
                end
            end)

            QuestLifecycle:CompleteQuest(questId)

            assert.spy(AvailableQuests.RemoveQuest).was.called_with(childQuestId)
        end)

        it("should not remove child quest if it is in the quest log", function()
            local questId = 100
            local childQuestId = 200
            ActiveQuests.Add(childQuestId, {})
            QuestieDB.QueryQuestSingle = spy.new(function(_, key)
                if key == "childQuests" then
                    return {childQuestId}
                end
            end)

            QuestLifecycle:CompleteQuest(questId)

            -- RemoveQuest is called for the parent quest itself, but not for the child
            assert.spy(AvailableQuests.RemoveQuest).was.not_called_with(childQuestId)
        end)

        it("should remove quest from tracker", function()
            local questId = 100

            QuestLifecycle:CompleteQuest(questId)

            assert.spy(QuestieTracker.RemoveQuest).was.called_with(QuestieTracker, questId)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
        end)

        it("should schedule snapshot for comms visibility", function()
            local questId = 100

            QuestLifecycle:CompleteQuest(questId)

            assert.spy(CommsVisibility.ScheduleSnapshot).was.called()
        end)

        it("should call AvailableQuests.RemoveQuest with callback that calls CalculateAndDrawAll", function()
            local questId = 100
            AvailableQuests.RemoveQuest = spy.new(function(_questId, callback)
                if callback then
                    callback()
                end
            end)

            QuestLifecycle:CompleteQuest(questId)

            assert.spy(AvailableQuests.RemoveQuest).was.called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called()
        end)

        it("should work when quest is not in the quest log", function()
            local questId = 999

            -- Should not error
            QuestLifecycle:CompleteQuest(questId)

            assert.is_nil(ActiveQuests.Get(questId))
        end)
    end)

    describe("AbandonQuest", function()
        it("removes tracker state even without a database-backed quest", function()
            QuestLifecycle:AbandonQuest(999)

            assert.spy(QuestieTracker.RemoveQuest).was.called_with(QuestieTracker, 999)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(QuestieDB.GetQuest).was.not_called()
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
        end)

        it("should keep a quest hidden that the player hid", function()
            Questie.db.char.hidden[100] = true
            ActiveQuests.Add(100, {})
            QuestieDB.GetQuest = function() return {} end

            QuestLifecycle:AbandonQuest(100)

            assert.is_true(Questie.db.char.hidden[100])
        end)

        it("should remove quest from the quest log", function()
            local questId = 100
            local quest = {}
            ActiveQuests.Add(questId, quest)
            QuestieDB.GetQuest = spy.new(function() return quest end)
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) callback() end)

            QuestLifecycle:AbandonQuest(questId)

            assert.is_nil(ActiveQuests.Get(questId))

            assert.spy(QuestieTracker.RemoveQuest).was.called_with(QuestieTracker, questId)

            assert.spy(CommsVisibility.ScheduleSnapshot).was.called()
            assert.spy(AvailableQuests.RemoveQuest).was.called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called()
        end)

        it("should forget the quest's area choices", function()
            ActiveQuests.Add(100, {})
            QuestieDB.GetQuest = spy.new(function() return {} end)

            QuestLifecycle:AbandonQuest(100)

            assert.spy(QuestiePolygon.ForgetQuest).was.called_with(100)
        end)

        it("should reset quest objectives and flags", function()
            local questId = 100
            local quest = {WasComplete = true, isComplete = true, Objectives = {{}}}
            ActiveQuests.Add(questId, quest)
            QuestieDB.GetQuest = spy.new(function() return quest end)

            QuestLifecycle:AbandonQuest(questId)

            assert.are_same({}, quest.Objectives)
            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
        end)

        it("should clear Alliance tournament eligibility marker", function()
            local questId = 13684 -- in allianceTournamentMarkerQuests
            ActiveQuests.Add(questId, {})
            QuestieDB.GetQuest = spy.new(function() return {} end)
            Questie.db.char.complete[13686] = true

            QuestLifecycle:AbandonQuest(questId)

            assert.is_false(Questie.db.char.complete[13686])
        end)

        it("should clear Horde tournament eligibility marker", function()
            local questId = 13691 -- in hordeTournamentMarkerQuests
            ActiveQuests.Add(questId, {})
            QuestieDB.GetQuest = spy.new(function() return {} end)
            Questie.db.char.complete[13687] = true

            QuestLifecycle:AbandonQuest(questId)

            assert.is_false(Questie.db.char.complete[13687])
        end)

        it("should remove child quests that are not in the quest log", function()
            local questId = 100
            local childQuestId = 200
            ActiveQuests.Add(questId, {})
            QuestieDB.GetQuest = spy.new(function() return {} end)
            QuestieDB.QueryQuestSingle = spy.new(function(_id, key)
                if key == "childQuests" then
                    return {childQuestId}
                end
            end)

            QuestLifecycle:AbandonQuest(questId)

            assert.spy(AvailableQuests.RemoveQuest).was.called_with(childQuestId)
        end)

        it("should not remove child quest if it is in the quest log", function()
            local questId = 100
            local childQuestId = 200
            ActiveQuests.Add(questId, {})
            ActiveQuests.Add(childQuestId, {})
            QuestieDB.GetQuest = spy.new(function() return {} end)
            QuestieDB.QueryQuestSingle = spy.new(function(_id, key)
                if key == "childQuests" then
                    return {childQuestId}
                end
            end)

            QuestLifecycle:AbandonQuest(questId)

            assert.spy(AvailableQuests.RemoveQuest).was.not_called_with(childQuestId)
        end)
    end)
end)
