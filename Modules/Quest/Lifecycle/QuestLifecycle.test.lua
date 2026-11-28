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
    ---@type QuestieCombatQueue
    local QuestieCombatQueue
    ---@type CommsVisibility
    local CommsVisibility
    ---@type QuestLogCache
    local QuestLogCache
    ---@type ActiveQuests
    local ActiveQuests

    before_each(function()
        _G.WOW_PROJECT_ID = nil
        Questie.db.char = {
            complete = {},
            collapsedQuests = {},
            AutoUntrackedQuests = {},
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
        QuestieTracker.Update = spy.new(function() end)

        QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
        QuestieCombatQueue.Queue = function(_, callback) callback() end

        CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
        CommsVisibility.ScheduleSnapshot = spy.new(function() end)

        QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        QuestLogCache.TryGetQuest = spy.new(function() return {} end)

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
            assert.spy(QuestieTracker.Update).was.called(1)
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
        it("should add the quest as at login once the giver's frames are unloaded, keeping the player's tracker choices", function()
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
            unloaded()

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

    describe("RedrawItemObjectives", function()
        local GELKIS = 92
        local MAGRAM = 93
        local questId = 1366
        local quest, earObjective, killObjective, unloaded

        before_each(function()
            -- Only the quest's item objective is looted here, and only from the Gelkis
            QuestieQuest.private.ResetSpawnListsLootedFromFactions = spy.new(function(resetQuest, factionIds)
                if resetQuest == quest and factionIds[GELKIS] then
                    earObjective.spawnList = {}
                    return true
                end
                return false
            end)
            QuestieQuest.AddToQuestLog = spy.new(function() end)
            unloaded = nil
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloaded = callback end)

            earObjective = {Index = 1, Id = 6067, spawnList = {[4632] = {}, [4638] = {}}, AlreadySpawned = {[4632] = {}}}
            killObjective = {Index = 2, Id = 4632, spawnList = {[4632] = {}}, AlreadySpawned = {[4632] = {}}}
            quest = {
                Id = questId,
                ObjectiveData = {{Type = "item"}, {Type = "monster"}},
                Objectives = {earObjective, killObjective},
                SpecialObjectives = {},
            }
            ActiveQuests.Add(questId, quest)
        end)

        it("should draw a quest again whose item objective NPCs of the faction drop", function()
            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
            assert.are_equal(questId, AvailableQuests.RemoveQuest.calls[1].vals[1])
            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()

            unloaded()

            assert.spy(QuestieQuest.AddToQuestLog).was.called(1)
            assert.spy(QuestieQuest.AddToQuestLog).was.called_with(QuestieQuest, quest)
        end)

        it("should empty the spawn lists and forget the icons of all objectives before the frames are unloaded", function()
            local killSpawnList = killObjective.spawnList
            local specialObjective = {Type = "item", Id = 4984, isSpecial = true, spawnList = {}, AlreadySpawned = {[4632] = {}}}
            quest.SpecialObjectives = {[4984] = specialObjective}
            AvailableQuests.RemoveQuest = spy.new(function()
                assert.are_same({}, earObjective.spawnList)
                assert.are_equal(killSpawnList, killObjective.spawnList)
                assert.are_same({}, earObjective.AlreadySpawned)
                assert.are_same({}, killObjective.AlreadySpawned)
                assert.are_same({}, specialObjective.AlreadySpawned)
            end)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
            assert.are_same({[4632] = {}}, killObjective.spawnList)
        end)

        it("should stop the work pending for the old spawn lists", function()
            local acceptance = ActiveQuests.Get(questId)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            assert.is_false(ActiveQuests.IsCurrent(acceptance))
            assert.are_equal(quest, ActiveQuests.Get(questId).quest)
        end)

        it("should leave a quest alone no NPC of the faction drops an item for", function()
            local acceptance = ActiveQuests.Get(questId)

            QuestLifecycle.RedrawItemObjectives({[MAGRAM] = true})

            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()
            assert.is_true(ActiveQuests.IsCurrent(acceptance))
            assert.are_same({[4632] = {}, [4638] = {}}, earObjective.spawnList)
            assert.are_same({[4632] = {}}, earObjective.AlreadySpawned)
        end)

        it("should only draw the quests again which are concerned", function()
            local otherQuest = {
                Id = 2,
                ObjectiveData = {{Type = "monster"}},
                Objectives = {{Index = 1, Id = 4632, spawnList = {}, AlreadySpawned = {}}},
                SpecialObjectives = {},
            }
            ActiveQuests.Add(2, otherQuest)
            -- A quest the database lacks has no quest object
            ActiveQuests.Add(999)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            unloaded()

            assert.spy(QuestieQuest.private.ResetSpawnListsLootedFromFactions).was.called(2)
            assert.spy(AvailableQuests.RemoveQuest).was.called(1)
            assert.spy(QuestieQuest.AddToQuestLog).was.called(1)
            assert.spy(QuestieQuest.AddToQuestLog).was.called_with(QuestieQuest, quest)
        end)

        it("should not draw a quest turned in before its frames were unloaded", function()
            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            QuestLifecycle:CompleteQuest(questId)
            unloaded = AvailableQuests.RemoveQuest.calls[1].vals[2]
            unloaded()

            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()
        end)

        it("should not unload a quest a second time when the reputation changes again during the unload", function()
            local unloads = {}
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloads[#unloads + 1] = callback end)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            local redrawnAcceptance = ActiveQuests.Get(questId)
            -- What a draw would have built again by now
            earObjective.spawnList = {[4632] = {}}

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            -- One unload, still the same acceptance, and the spawn list is emptied for the latest reputation
            assert.are_equal(1, #unloads)
            assert.are_equal(redrawnAcceptance, ActiveQuests.Get(questId))
            assert.is_true(ActiveQuests.Get(questId).isRedrawing)
            assert.are_same({}, earObjective.spawnList)
            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()

            unloads[1]()

            assert.spy(QuestieQuest.AddToQuestLog).was.called(1)
            assert.is_nil(ActiveQuests.Get(questId).isRedrawing)
        end)

        it("should unload a quest again for a reputation change after its redraw is done", function()
            local unloads = {}
            AvailableQuests.RemoveQuest = spy.new(function(_, callback) unloads[#unloads + 1] = callback end)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            unloads[1]()
            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            assert.are_equal(2, #unloads)

            unloads[2]()

            assert.spy(QuestieQuest.AddToQuestLog).was.called(2)
        end)

        it("should keep the objectives from being drawn until the frames are unloaded", function()
            local isRedrawingWhenUnloadStarted, isRedrawingWhenDrawn
            AvailableQuests.RemoveQuest = spy.new(function(_, callback)
                isRedrawingWhenUnloadStarted = ActiveQuests.Get(questId).isRedrawing
                unloaded = callback
            end)
            QuestieQuest.AddToQuestLog = spy.new(function()
                isRedrawingWhenDrawn = ActiveQuests.Get(questId).isRedrawing
            end)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            assert.is_true(isRedrawingWhenUnloadStarted)
            assert.is_true(ActiveQuests.Get(questId).isRedrawing)

            unloaded()

            assert.spy(QuestieQuest.AddToQuestLog).was.called(1)
            assert.is_nil(isRedrawingWhenDrawn)
            assert.is_nil(ActiveQuests.Get(questId).isRedrawing)
        end)

        it("should let the objectives be drawn again when unloading the frames fails, without drawing the quest", function()
            local unloadFailed
            AvailableQuests.RemoveQuest = spy.new(function(_, _, onError) unloadFailed = onError end)

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})

            assert.is_true(ActiveQuests.Get(questId).isRedrawing)

            unloadFailed("error in the unload")

            assert.is_nil(ActiveQuests.Get(questId).isRedrawing)
            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()
        end)

        it("should let the objectives be drawn again when the quest is not in the quest log once the frames are unloaded", function()
            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            QuestLogCache.TryGetQuest = function() return nil end

            unloaded()

            assert.spy(QuestieQuest.AddToQuestLog).was.not_called()
            assert.is_nil(ActiveQuests.Get(questId).isRedrawing)
        end)
    end)

    -- QuestieQuest is real here: its drawing and the unload meet in the objectives' AlreadySpawned
    describe("RedrawItemObjectives of a quest which is updated before its frames are unloaded", function()
        local GELKIS = 92
        local KOLKAR_CENTAUR, GELKIS_OUTRUNNER, WARUG = 4632, 4646, 6069
        local CENTAUR_EAR = 6067
        local SPAWNS_PER_NPC = 300
        local questId = 1366

        local quest, unloaded
        ---@type {thread: thread, callback: function?}[] @What ThreadLib would resume on the next frame
        local threads
        ---@type table[] @The map icons which exist
        local frames
        ---@type table<string, number> @How often an icon was drawn, by NPC and spawn
        local drawCounts
        local isGelkisAttackable
        local replacements, questieQuestFunctions, questieQuestPrivates

        local function replace(owner, key, value)
            replacements[#replacements + 1] = {owner, key, owner[key]}
            owner[key] = value
        end

        ---@param npcId NpcId
        local function SpawnListEntry(npcId)
            local spawns = {}
            for index = 1, SPAWNS_PER_NPC do
                spawns[index] = {index * 0.1, 50}
            end
            return {Id = npcId, Name = "NPC " .. npcId, Icon = Questie.ICON_TYPE_LOOT, GetIconScale = function() return 1 end,
                Spawns = {[405] = spawns}, TooltipKey = "m_" .. npcId, Hostile = true}
        end

        ---Resumes each thread once, as ThreadLib does every frame.
        local function Tick()
            local resumed = threads
            threads = {}
            for _, entry in ipairs(resumed) do
                local ok, err = coroutine.resume(entry.thread)
                assert.is_true(ok, err)
                if coroutine.status(entry.thread) ~= "dead" then
                    threads[#threads + 1] = entry
                elseif entry.callback then
                    entry.callback()
                end
            end
        end

        local function RunThreads()
            while #threads > 0 do
                Tick()
            end
        end

        ---What QuestieMap:UnloadQuestFrames does to the icons existing now: they go, and the objective of each forgets its icons.
        local function UnloadFrames()
            for _, frame in ipairs(frames) do
                frame.data.ObjectiveData.AlreadySpawned = {}
            end
            frames = {}
        end

        ---@return number iconCount
        local function CountIcons()
            local iconCount = 0
            for _ in pairs(drawCounts) do
                iconCount = iconCount + 1
            end
            return iconCount
        end

        before_each(function()
            replacements, threads, frames, drawCounts = {}, {}, {}, {}
            isGelkisAttackable = false

            replace(Questie.db, "profile", {enableObjectives = true, objectiveFilterDistance = 0, enableIconLimit = false})
            Questie.db.char.TrackerHiddenQuests = {}
            Questie.db.char.TrackerHiddenObjectives = {}

            local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
            local function Thread(work, callback)
                threads[#threads + 1] = {thread = coroutine.create(work), callback = callback}
            end
            replace(ThreadLib, "ThreadCallbackInstant", Thread)
            replace(ThreadLib, "ThreadInstant", Thread)

            local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
            replace(QuestieMap, "DrawWorldIcon", function(_, data, _, x)
                local frame = {data = data}
                frames[#frames + 1] = frame
                local key = data.ObjectiveTargetId .. " " .. x
                drawCounts[key] = (drawCounts[key] or 0) + 1
                return frame, {data = data}
            end)
            replace(QuestieMap, "DrawWaypoints", function() end)
            replace(QuestieLoader:ImportModule("HBD"), "GetWorldCoordinatesFromZone", function(_, x, y) return x, y, 1 end)
            replace(QuestieLoader:ImportModule("Phasing"), "IsSpawnVisible", function() return true end)
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            replace(ZoneDB, "GetDungeons", function() return {} end)
            replace(ZoneDB, "GetUiMapIdByAreaId", function(_, areaId) return areaId * 10 end)
            replace(ZoneDB, "GetDungeonLocation", function() return nil end)
            local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            replace(QuestieLib, "Euclid", function() return 0 end)
            replace(QuestieLib, "ColorWheel", function() return {1, 1, 1} end)
            replace(QuestieLib, "GetFullObjectiveText", function(text) return text end)
            replace(QuestieTooltips, "RegisterObjectiveTooltip", function() end)
            replace(QuestieLoader:ImportModule("QuestieAnnounce"), "ObjectiveChanged", function() end)
            local questLogEntry = {
                isComplete = 0,
                objectives = {{type = "item", text = "Centaur Ear", numFulfilled = 0, numRequired = 10, finished = false}},
            }
            replace(QuestLogCache, "GetQuest", function() return questLogEntry end)
            replace(QuestLogCache, "TryGetQuest", function() return questLogEntry end)
            replace(QuestLogCache, "GetQuestObjectives", function() return questLogEntry.objectives end)
            replace(QuestieDB, "QueryQuestSingle", function() return {} end)
            replace(QuestieDB, "QueryItemSingle", function() return nil end)
            replace(AvailableQuests, "RemoveQuest", function(_, callback) unloaded = callback end)

            local QuestieQuestModule = QuestieLoader:ImportModule("QuestieQuest")
            questieQuestFunctions, questieQuestPrivates = {}, {}
            for key, value in pairs(QuestieQuestModule) do
                questieQuestFunctions[key] = value
            end
            for key, value in pairs(QuestieQuestModule.private) do
                questieQuestPrivates[key] = value
            end
            dofile("Modules/Map/MapIconVisibility.lua")
            dofile("Modules/Quest/QuestieQuest.lua")

            -- A required source item only Warug has: a special objective, whose table and spawn list outlast the redraw
            local specialObjective = {Type = "monster", Id = WARUG, isSpecial = true, spawnList = {[WARUG] = SpawnListEntry(WARUG)}}
            quest = {
                Id = questId, sourceItemId = 0, Color = {1, 1, 1},
                IsComplete = function() return 0 end,
                ObjectiveData = {{Type = "item", Id = CENTAUR_EAR}},
                Objectives = {},
                SpecialObjectives = {specialObjective},
            }
            replace(QuestieDB, "GetQuest", function() return quest end)
            -- As item() of QuestieQuestPrivates: the Gelkis only while the player can attack them
            QuestieQuest.private.objectiveSpawnListCallTable = {item = function()
                local spawnList = {[KOLKAR_CENTAUR] = SpawnListEntry(KOLKAR_CENTAUR)}
                if isGelkisAttackable then
                    spawnList[GELKIS_OUTRUNNER] = SpawnListEntry(GELKIS_OUTRUNNER)
                end
                return spawnList
            end}
            QuestieQuest.private.ResetSpawnListsLootedFromFactions = function(resetQuest)
                resetQuest.Objectives[1].spawnList = {}
                return true
            end

            QuestieQuest:AddToQuestLog(quest)
            RunThreads()
        end)

        after_each(function()
            for index = #replacements, 1, -1 do
                local entry = replacements[index]
                entry[1][entry[2]] = entry[3]
            end
            -- The other tests of this file expect QuestieQuest to be a stub
            local QuestieQuestModule = QuestieLoader:ImportModule("QuestieQuest")
            for key in pairs(QuestieQuestModule) do
                QuestieQuestModule[key] = questieQuestFunctions[key]
            end
            for key in pairs(QuestieQuestModule.private) do
                QuestieQuestModule.private[key] = questieQuestPrivates[key]
            end
        end)

        it("should draw each icon once, also when the unload forgets the icons after the update", function()
            assert.are_equal(2 * SPAWNS_PER_NPC, CountIcons())
            drawCounts = {}
            isGelkisAttackable = true

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            -- New progress or the like, while the unload spans the next frames. Drawn here, the icons would be lost to it.
            QuestLifecycle:UpdateQuest(questId)
            Tick()
            Tick()
            UnloadFrames()
            RunThreads()

            assert.are_same({}, drawCounts)

            unloaded()
            RunThreads()

            assert.are_equal(3 * SPAWNS_PER_NPC, CountIcons())
            for key, drawCount in pairs(drawCounts) do
                assert.are_equal(1, drawCount, key)
            end
            assert.are_equal(3 * SPAWNS_PER_NPC, #frames)
            assert.is_nil(ActiveQuests.Get(questId).isRedrawing)
        end)

        it("should draw the quest for an update after the frames are unloaded as before", function()
            drawCounts = {}
            isGelkisAttackable = true

            QuestLifecycle.RedrawItemObjectives({[GELKIS] = true})
            UnloadFrames()
            unloaded()
            RunThreads()
            QuestLifecycle:UpdateQuest(questId)
            RunThreads()

            assert.are_equal(3 * SPAWNS_PER_NPC, CountIcons())
            for key, drawCount in pairs(drawCounts) do
                assert.are_equal(1, drawCount, key)
            end
        end)
    end)

    describe("CompleteQuest", function()
        it("should remove quest from the quest log", function()
            local questId = 100
            ActiveQuests.Add(questId, {WasComplete = true, isComplete = true})

            QuestLifecycle:CompleteQuest(questId)

            assert.is_nil(ActiveQuests.Get(questId))
        end)

        it("should reset WasComplete and isComplete flags before removing from log", function()
            local questId = 100
            local quest = {WasComplete = true, isComplete = true}
            ActiveQuests.Add(questId, quest)

            QuestLifecycle:CompleteQuest(questId)

            assert.is_nil(quest.WasComplete)
            assert.is_nil(quest.isComplete)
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
            assert.spy(QuestieTracker.Update).was.called(1)
            assert.spy(QuestieDB.GetQuest).was.not_called()
            assert.spy(AvailableQuests.RemoveQuest).was.not_called()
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
