dofile("setupTests.lua")

describe("QuestLogCache", function()
    ---@type QuestLogCache
    local QuestLogCache
    ---@type Sounds
    local Sounds

    local QUEST_ID = 1234

    local questLogTitles = {}
    local questObjectives = {}
    local originalHaveQuestData, originalGetQuestLogTitle, originalQuestLog

    before_each(function()
        originalHaveQuestData, originalGetQuestLogTitle, originalQuestLog = _G.HaveQuestData, _G.GetQuestLogTitle, _G.C_QuestLog
        questLogTitles = {}
        questObjectives = {}

        _G.HaveQuestData = function() return true end
        _G.GetQuestLogTitle = function(index)
            local entry = questLogTitles[index]
            if entry then
                return table.unpack(entry)
            end
            return nil
        end
        _G.C_QuestLog = {
            GetQuestObjectives = function(questId)
                return questObjectives[questId]
            end
        }

        dofile("Modules/Libs/QuestieLib.lua")

        Sounds = QuestieLoader:ImportModule("Sounds")
        Sounds.PlayQuestComplete = spy.new(function() end)
        Sounds.PlayObjectiveComplete = spy.new(function() end)
        Sounds.PlayObjectiveProgress = spy.new(function() end)

        dofile("Modules/Quest/QuestLogCache.lua")
        QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
    end)

    after_each(function()
        _G.HaveQuestData, _G.GetQuestLogTitle, _G.C_QuestLog = originalHaveQuestData, originalGetQuestLogTitle, originalQuestLog
    end)

    local function checkReopenedProgress()
        questLogTitles[1] = {"Visit the shrine", 10, nil, false, false, 1, nil, QUEST_ID}
        questObjectives[QUEST_ID] = {
            {text = "Visit the shrine", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
        }
        QuestLogCache.CheckForChanges(nil)
        local completed = QuestLogCache.GetQuest(QUEST_ID).objectives[1]
        assert.is_true(completed.finished)
        assert.are.equal(1, completed.numFulfilled)

        questLogTitles[1][6] = nil
        local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
        local reopened = QuestLogCache.GetQuest(QUEST_ID)

        assert.is_false(cacheMiss)
        assert.are.same({[QUEST_ID] = {1}}, changes)
        assert.are.equal(0, reopened.isComplete)
        assert.is_false(reopened.objectives[1].finished)
        assert.are.equal(0, reopened.objectives[1].numFulfilled)
        assert.is_true(completed.finished)
        assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
    end

    it("does not infer legacy completion from the cache's own progress override", checkReopenedProgress)

    describe("Forever quest completion", function()
        local originalIsForever

        before_each(function()
            originalIsForever = Questie.IsForever
            Questie.IsForever = true
        end)

        after_each(function()
            Questie.IsForever = originalIsForever
        end)

        it("waits for the quest flag before announcing No Honor Among Thieves", function()
            questLogTitles[1] = {"No Honor Among Thieves", 40, nil, false, false, nil, nil, 79242}
            questObjectives[79242] = {{text = "0/1 Illari", type = "monster", numFulfilled = 0, numRequired = 1, finished = false}}
            QuestLogCache.CheckForChanges(nil)

            -- The only objective finished 37 seconds before the quest in the recording.
            questObjectives[79242] = {{text = "1/1 Illari", type = "monster", numFulfilled = 1, numRequired = 1, finished = true}}
            QuestLogCache.CheckForChanges(nil)
            assert.is_true(QuestLogCache.GetQuest(79242).objectives[1].finished)
            assert.are.equal(0, QuestLogCache.GetQuest(79242).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questLogTitles[1][6] = 1
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.are.same({[79242] = {1}}, changes)
            assert.are.equal(1, QuestLogCache.GetQuest(79242).isComplete)
            QuestLogCache.CheckForChanges(nil)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        it("reopens Screecher Spirits when the bramble is banked with all three spirits collected", function()
            questLogTitles[1] = {"Screecher Spirits", 44, nil, false, false, 1, nil, 3520}
            questObjectives[3520] = {{text = "3/3 Spirits", type = "monster", numFulfilled = 3, numRequired = 3, finished = true}}
            QuestLogCache.CheckForChanges(nil)

            questLogTitles[1][6] = nil
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[3520] = {1}}, changes)
            assert.are.equal(0, QuestLogCache.GetQuest(3520).isComplete)
            assert.is_true(QuestLogCache.GetQuest(3520).objectives[1].finished)
        end)

        it("restores unchanged native progress when only the quest flag clears", checkReopenedProgress)

        it("waits for a finished row that goes blank during loading before inferring completion", function()
            questLogTitles[1] = {"Two goals", 10, nil, false, false, nil, nil, QUEST_ID}
            local rows = {
                {text = "Visit the shrine", type = "event", numFulfilled = 1, numRequired = 1, finished = true},
                {text = "Return to camp", type = "event", numFulfilled = 1, numRequired = 1, finished = true},
            }
            questObjectives[QUEST_ID] = rows
            QuestLogCache.CheckForChanges(nil)
            QuestLogCache.OnLoadingScreenEnabled()

            rows[2].text = ""
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            assert.are.equal("Return to camp", QuestLogCache.GetQuest(QUEST_ID).objectives[2].text)

            rows[2].text = "Return to camp"
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.are.same({}, changes)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("preserves delivery and empty-row workarounds", function()
            questLogTitles[1] = {"Deliver", 10, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {}
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)

            local blank = {text = "", type = "event", numFulfilled = 0, numRequired = 1, finished = false}
            questObjectives[QUEST_ID] = {blank}
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)

            questObjectives[QUEST_ID][2] = {text = "1/1 Book", type = "item", numFulfilled = 1, numRequired = 1, finished = true}
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
        end)
    end)

    describe("sequenced quest completion", function()
        local compat, originalIsSequenced

        before_each(function()
            compat = QuestieLoader:ImportModule("QuestieCompat")
            originalIsSequenced = compat.IsQuestSequenced
            compat.IsQuestSequenced = function() return true end
            questLogTitles[1] = {"A Last Request", 8, nil, false, false, nil, nil, QUEST_ID}
        end)

        after_each(function()
            compat.IsQuestSequenced = originalIsSequenced
        end)

        it("takes a new stage with fewer rows during a loading screen's recovery", function()
            questObjectives[QUEST_ID] = {
                {text = "Find Aanders: 0/1", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
                {text = "Wolf Pelt: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false},
            }
            QuestLogCache.CheckForChanges(nil)
            QuestLogCache.OnLoadingScreenEnabled()

            questObjectives[QUEST_ID] = {
                {text = "Aanders slain: 0/1", type = "monster", numFulfilled = 0, numRequired = 1, finished = false},
            }
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal("Aanders slain: 0/1", QuestLogCache.GetQuest(QUEST_ID).objectives[1].text)
        end)

        it("accepts later stages without announcing completion until the native quest completes", function()
            questObjectives[QUEST_ID] = {
                {text = "Read note: 0/1", type = "item", numFulfilled = 0, numRequired = 1, finished = false},
            }
            QuestLogCache.CheckForChanges(nil)
            questObjectives[QUEST_ID][1] = {
                text = "Read note: 1/1", type = "item", numFulfilled = 1, numRequired = 1, finished = true,
            }
            QuestLogCache.CheckForChanges(nil)

            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.is_true(QuestLogCache.GetQuest(QUEST_ID).objectives[1].finished)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questObjectives[QUEST_ID][2] = {
                text = "Aanders slain: 0/1", type = "monster", numFulfilled = 0, numRequired = 1, finished = false,
            }
            QuestLogCache.CheckForChanges(nil)

            assert.are.equal(2, #QuestLogCache.GetQuest(QUEST_ID).objectives)
            assert.is_false(QuestLogCache.GetQuest(QUEST_ID).objectives[2].finished)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questLogTitles[1][6] = 1
            questObjectives[QUEST_ID][2] = {
                text = "Aanders slain: 1/1", type = "monster", numFulfilled = 1, numRequired = 1, finished = true,
            }
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)

            local completed = QuestLogCache.GetQuest(QUEST_ID)
            QuestLogCache.OnLoadingScreenEnabled()
            questLogTitles[1][6] = nil
            questObjectives[QUEST_ID] = {}
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(completed, QuestLogCache.GetQuest(QUEST_ID))
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        it("publishes native completion when the final stage removes visible objectives", function()
            questObjectives[QUEST_ID] = {
                {text = "Read note: 1/1", type = "item", numFulfilled = 1, numRequired = 1, finished = true},
            }
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)

            questLogTitles[1][6] = 1
            questObjectives[QUEST_ID] = {}
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {}}, changes)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.are.same({}, QuestLogCache.GetQuest(QUEST_ID).objectives)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.are.same({}, changes)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        it("preserves native indices when completion exposes rows around an omitted empty objective", function()
            questObjectives[QUEST_ID] = {
                {text = "Read note: 1/1", type = "item", numFulfilled = 1, numRequired = 1, finished = true},
            }
            QuestLogCache.CheckForChanges(nil)
            questLogTitles[1][6] = 1
            questObjectives[QUEST_ID] = {
                questObjectives[QUEST_ID][1],
                {text = "", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
                {text = "Visit the shrine", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
                {text = "Return to camp", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
            }

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            local cached = QuestLogCache.GetQuest(QUEST_ID)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1, 3, 4}}, changes)
            assert.are.equal(1, cached.isComplete)
            assert.is_nil(cached.objectives[2])
            assert.is_true(cached.objectives[3].finished)
            assert.is_true(cached.objectives[4].finished)
            assert.are.equal(1, cached.objectives[3].numFulfilled)
            assert.is_false(cached.objectives[3].raw_finished)
            assert.are.equal(0, cached.objectives[3].raw_numFulfilled)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        it("does not infer completion from an empty initial stage and retains native failure", function()
            questObjectives[QUEST_ID] = {}
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)

            questLogTitles[1][6] = -1
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(-1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)
    end)

    describe("TryGetQuest", function()
        local originalPrint, originalError

        before_each(function()
            originalPrint, originalError = Questie.Print, Questie.Error
            Questie.Print = spy.new(function() end)
            Questie.Error = spy.new(function() end)
            _G.HaveQuestData = spy.new(function() return true end)
            _G.C_QuestLog.GetQuestObjectives = spy.new(_G.C_QuestLog.GetQuestObjectives)
            -- The cache captures the client function at load time.
            dofile("Modules/Quest/QuestLogCache.lua")
            QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        end)

        after_each(function()
            Questie.Print, Questie.Error = originalPrint, originalError
        end)

        it("returns nil silently without requesting missing quest data", function()
            assert.is_nil(QuestLogCache.TryGetQuest(QUEST_ID))

            assert.spy(Questie.Print).was.not_called()
            assert.spy(Questie.Error).was.not_called()
            assert.spy(_G.HaveQuestData).was.not_called()
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.not_called()
            assert.are.equal(0, QuestLogCache.GetQuestCount())
        end)

        it("returns the same accepted snapshot as GetQuest without refreshing it", function()
            questLogTitles[1] = {"Collect Items", 2, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{text = "Item: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false}}
            QuestLogCache.CheckForChanges(nil)
            local accepted = QuestLogCache.GetQuest(QUEST_ID)
            questObjectives[QUEST_ID][1].text = "Item: 3/5"
            questObjectives[QUEST_ID][1].numFulfilled = 3
            _G.C_QuestLog.GetQuestObjectives:clear()
            _G.HaveQuestData:clear()

            local result = QuestLogCache.TryGetQuest(QUEST_ID)

            assert.are.equal(accepted, result)
            assert.are.equal("Item: 2/5", result.objectives[1].text)
            assert.are.equal(2, result.objectives[1].numFulfilled)
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.not_called()
            assert.spy(_G.HaveQuestData).was.not_called()
            assert.spy(Questie.Print).was.not_called()
            assert.spy(Questie.Error).was.not_called()
        end)
    end)

    describe("CheckForChanges with a list of quests", function()
        it("checks only the listed quests and returns the game's other quests as unlisted", function()
            local otherId = QUEST_ID + 1
            questLogTitles[1] = {"Kalimdor", nil, nil, true, false, nil, nil, 0}
            questLogTitles[2] = {"Collect Items", 2, nil, false, false, nil, nil, QUEST_ID}
            questLogTitles[3] = {"Kill Things", 2, nil, false, false, nil, nil, otherId}
            questObjectives[QUEST_ID] = {{text = "Item: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false}}
            questObjectives[otherId] = {{text = "Boar slain: 0/5", type = "monster", numFulfilled = 0, numRequired = 5, finished = false}}

            local _, changes, questIdsChecked, questIdsUnlisted = QuestLogCache.CheckForChanges({[QUEST_ID] = true})

            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.same({[QUEST_ID] = true}, questIdsChecked)
            assert.are.same({[otherId] = true}, questIdsUnlisted)
            assert.is_nil(QuestLogCache.TryGetQuest(otherId))
        end)
    end)

    describe("HasUnfinishedCriteriaObjective", function()
        local CRITERIA_TREE = 14

        it("is true only while a cached criteria-tree objective is unfinished", function()
            -- Sparring Match (99108): duels won count with only CRITERIA_UPDATE and QUEST_LOG_UPDATE.
            questLogTitles[1] = {"Sparring Match", 6, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{text = "0/3 Duels won", type = "object", objectiveType = CRITERIA_TREE,
                                          numFulfilled = 0, numRequired = 3, finished = false}}
            QuestLogCache.CheckForChanges(nil)
            assert.is_true(QuestLogCache.HasUnfinishedCriteriaObjective())

            questObjectives[QUEST_ID] = {{text = "3/3 Duels won", type = "object", objectiveType = CRITERIA_TREE,
                                          numFulfilled = 3, numRequired = 3, finished = true}}
            QuestLogCache.CheckForChanges(nil)
            assert.is_false(QuestLogCache.HasUnfinishedCriteriaObjective())
        end)

        it("is false for unfinished objectives of other types", function()
            questLogTitles[1] = {"Collect Items", 2, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{text = "Item: 2/5", type = "item", objectiveType = 1,
                                          numFulfilled = 2, numRequired = 5, finished = false}}
            QuestLogCache.CheckForChanges(nil)

            assert.is_false(QuestLogCache.HasUnfinishedCriteriaObjective())
        end)
    end)

    describe("client objective placeholders", function()
        local originalItemsNeeded, originalMonstersKilled
        local cases = {
            {name = "Classic item", itemFormat = "%s: %d/%d", monsterFormat = "%s slain: %d/%d",
                type = "item", missing = " : 0/8", loaded = "item: 0/8", progress = "item: 2/8"},
            {name = "Forever item", itemFormat = "%2$d/%3$d %1$s", monsterFormat = "%2$d/%3$d %1$s slain",
                type = "item", missing = "0/8  ", loaded = "0/8 item", progress = "2/8 item"},
            {name = "Forever monster", itemFormat = "%2$d/%3$d %1$s", monsterFormat = "%2$d/%3$d %1$s slain",
                type = "monster", missing = "0/8   slain", loaded = "0/8 Wolf slain", progress = "2/8 Wolf slain"},
            -- Constructed unknown-suffix fixtures exercise the literal spacing check, not the localized parser.
            {name = "unknown English suffix", itemFormat = "%2$d/%3$d %1$s", monsterFormat = "%2$d/%3$d %1$s slain",
                type = "monster", missing = "0/8   destroyed", loaded = "0/8 Roiling Winds destroyed",
                progress = "2/8 Roiling Winds destroyed"},
            {name = "unknown UTF-8 suffix", itemFormat = "%2$d/%3$d %1$s", monsterFormat = "%2$d/%3$d %1$s slain",
                type = "monster", missing = "0/8   已摧毁", loaded = "0/8 烈风已摧毁",
                progress = "2/8 烈风已摧毁"},
        }

        before_each(function()
            originalItemsNeeded, originalMonstersKilled = _G.QUEST_ITEMS_NEEDED, _G.QUEST_MONSTERS_KILLED
        end)

        after_each(function()
            _G.QUEST_ITEMS_NEEDED, _G.QUEST_MONSTERS_KILLED = originalItemsNeeded, originalMonstersKilled
        end)

        for _, case in ipairs(cases) do
            it("does not cache missing " .. case.name .. " names and retains loaded rows until the client recovers", function()
                _G.QUEST_ITEMS_NEEDED, _G.QUEST_MONSTERS_KILLED = case.itemFormat, case.monsterFormat
                dofile("Modules/Libs/QuestieLib.lua")
                questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
                -- Missing names are a single space: two spaces after the item counter, three before "slain".
                questObjectives[QUEST_ID] = {
                    {text = case.missing, type = case.type, numFulfilled = 0, numRequired = 8, finished = false},
                }
                local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_true(cacheMiss)
                assert.are.same({}, changes)
                assert.are.equal(0, QuestLogCache.GetQuestCount())
                assert.is_false(QuestLogCache.TestGameCache())

                questObjectives[QUEST_ID][1].text = case.loaded
                cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_false(cacheMiss)
                assert.are.same({[QUEST_ID] = {1}}, changes)
                local previous = QuestLogCache.GetQuest(QUEST_ID)
                assert.are.equal(case.loaded, previous.objectives[1].text)
                assert.are.equal(0, previous.isComplete)
                assert.is_true(QuestLogCache.TestGameCache())

                -- HaveQuestData stays true and counters stay valid while the client loses the name.
                questObjectives[QUEST_ID][1].text = case.missing
                for _ = 1, 2 do
                    cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                    assert.is_true(cacheMiss)
                    assert.are.same({}, changes)
                    assert.are.equal(previous, QuestLogCache.GetQuest(QUEST_ID))
                    assert.is_false(QuestLogCache.TestGameCache())
                end
                questObjectives[QUEST_ID][1].text = case.loaded
                cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_false(cacheMiss)
                assert.are.same({}, changes)
                assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
                assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
                assert.spy(Sounds.PlayQuestComplete).was.not_called()

                questObjectives[QUEST_ID][1].text = case.progress
                questObjectives[QUEST_ID][1].numFulfilled = 2
                cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_false(cacheMiss)
                assert.are.same({[QUEST_ID] = {1}}, changes)
                assert.are.equal(2, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)
                assert.are.equal(case.progress, QuestLogCache.GetQuest(QUEST_ID).objectives[1].text)
                assert.spy(Sounds.PlayObjectiveProgress).was.called(1)
            end)
        end
    end)

    describe("CheckForChanges", function()
        it("caches the final space in Smith Mathiel's log instruction without requesting a retry", function()
            local text = "Bring the Case of Elunite to Smith Mathiel. "
            questLogTitles[1] = {"Smith Mathiel", 10, nil, false, false, 1, nil, 1692}
            questObjectives[1692] = {{text = text, type = "log", numFulfilled = 1, numRequired = 1, finished = true}}

            local cacheMiss = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.equal(text, QuestLogCache.GetQuest(1692).objectives[1].text)
            assert.is_true(QuestLogCache.TestGameCache())
        end)

        it("retries a nil objective response without publishing an empty completed quest", function()
            questLogTitles[1] = {"Return the book", 2, nil, false, false, nil, nil, QUEST_ID}

            local cacheMiss, changes, checked = QuestLogCache.CheckForChanges(nil)

            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            assert.are.same({[QUEST_ID] = true}, checked)
            assert.is_nil(QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID])

            questObjectives[QUEST_ID] = {{text = "Return the book.", type = "log", numFulfilled = 0, numRequired = 1, finished = false}}
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
        end)

        it("retains the last valid snapshot when a row loses its type and publishes it when ready", function()
            questLogTitles[1] = {"Collect Items", 2, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{text = "Item: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false}}
            QuestLogCache.CheckForChanges(nil)
            local previous = QuestLogCache.GetQuest(QUEST_ID)
            questObjectives[QUEST_ID] = {{text = "Item: 3/5", numFulfilled = 3, numRequired = 5, finished = false}}

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            assert.are.equal(previous, QuestLogCache.GetQuest(QUEST_ID))
            assert.are.equal(2, previous.objectives[1].numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()

            questObjectives[QUEST_ID][1].type = "item"
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal(3, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)
        end)

        it("does not play progress sounds when a later objective is missing its type", function()
            questLogTitles[1] = {"Collect Items", 2, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {
                {text = "Item: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false},
                {text = "Wolf slain: 0/3", type = "monster", numFulfilled = 0, numRequired = 3, finished = false},
            }
            QuestLogCache.CheckForChanges(nil)
            local previous = QuestLogCache.GetQuest(QUEST_ID)
            questObjectives[QUEST_ID][1].text = "Item: 3/5"
            questObjectives[QUEST_ID][1].numFulfilled = 3
            questObjectives[QUEST_ID][2].type = nil

            assert.is_true(QuestLogCache.CheckForChanges(nil))
            assert.is_true(QuestLogCache.CheckForChanges(nil))
            assert.are.equal(previous, QuestLogCache.GetQuest(QUEST_ID))
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()

            questObjectives[QUEST_ID][2].type = "monster"
            assert.is_false(QuestLogCache.CheckForChanges(nil))
            assert.are.equal(3, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.called(1)
        end)

        it("plays the objective complete sound once when the next stage appears before its names load", function()
            -- Sequenced quests (e.g. 93927) add rows in the same update that finishes the first one.
            questLogTitles[1] = {"A Last Request", 2, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {
                {text = "Note: 0/1", type = "item", numFulfilled = 0, numRequired = 1, finished = false},
            }
            QuestLogCache.CheckForChanges(nil)
            questObjectives[QUEST_ID] = {
                {text = "Note: 1/1", type = "item", numFulfilled = 1, numRequired = 1, finished = true},
                {text = " : 0/1", type = "item", numFulfilled = 0, numRequired = 1, finished = false},
            }

            assert.is_true(QuestLogCache.CheckForChanges(nil))
            assert.is_true(QuestLogCache.CheckForChanges(nil))
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()

            questObjectives[QUEST_ID][2].text = "Feather: 0/1"
            assert.is_false(QuestLogCache.CheckForChanges(nil))
            assert.is_false(QuestLogCache.CheckForChanges(nil))
            assert.spy(Sounds.PlayObjectiveComplete).was.called(1)
        end)

        it("should add a new quest to the cache on first scan without playing any sounds", function()
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "monster",
                    numRequired = 3,
                    text = "Boss slain: 0/3",
                    finished = false,
                    numFulfilled = 0,
                }}
            }

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_not_nil(QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID])
            assert.is_equal(0, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
        end)

        it("should play PlayQuestComplete when quest transitions from incomplete to complete", function()
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "monster",
                    numRequired = 1,
                    text = "Boss slain: 0/1",
                    finished = false,
                    numFulfilled = 0,
                }}
            }

            -- Step 1: Initial scan — quest enters cache as isComplete=0
            QuestLogCache.CheckForChanges(nil)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()

            -- Step 2: Quest completes
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, 1, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{
                type = "monster",
                numRequired = 1,
                text = "Boss slain: 1/1",
                finished = true,
                numFulfilled = 1,
            }}

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
            assert.spy(Sounds.PlayObjectiveComplete).was.called(1)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
        end)

        it("should play PlayObjectiveProgress when an objective partially progresses", function()
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "item",
                    numRequired = 5,
                    text = "Item: 0/5",
                    finished = false,
                    numFulfilled = 0,
                }}
            }

            -- Step 1: Initial scan
            QuestLogCache.CheckForChanges(nil)

            -- Step 2: Partial progress
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 3/5",
                finished = false,
                numFulfilled = 3,
            }}

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.spy(Sounds.PlayObjectiveProgress).was.called(1)
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("should play PlayObjectiveComplete when an objective reaches its required count and quest is still incomplete", function()
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {
                    {
                        type = "item",
                        numRequired = 5,
                        text = "Item: 0/5",
                        finished = false,
                        numFulfilled = 0,
                    },
                    {
                        type = "monster",
                        numRequired = 3,
                        text = "Enemy slain: 0/3",
                        finished = false,
                        numFulfilled = 0,
                    },
                }
            }

            -- Step 1: Initial scan
            QuestLogCache.CheckForChanges(nil)

            -- Step 2: First objective finishes, second still incomplete
            questObjectives[QUEST_ID] = {
                {
                    type = "item",
                    numRequired = 5,
                    text = "Item: 5/5",
                    finished = true,
                    numFulfilled = 5,
                },
                {
                    type = "monster",
                    numRequired = 3,
                    text = "Enemy slain: 0/3",
                    finished = false,
                    numFulfilled = 0,
                },
            }

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.spy(Sounds.PlayObjectiveComplete).was.called(1)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("should return cacheMiss=true and no changes when HaveQuestData returns false", function()
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            _G.HaveQuestData = function() return false end

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_true(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
        end)

        it("should skip header entries", function()
            questLogTitles = {
                [1] = {"Zone Header", 0, nil, true, false, nil, nil, 0},
                [2] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {}
            }

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.is_nil(changes[0])
            assert.is_not_nil(changes[QUEST_ID])
        end)

        it("should only process quests listed in questIdsToCheck", function()
            local OTHER_QUEST_ID = 5678
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID},
                [2] = {"Collect Items", 60, nil, false, false, nil, nil, OTHER_QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {},
                [OTHER_QUEST_ID] = {},
            }

            local cacheMiss, changes = QuestLogCache.CheckForChanges({[QUEST_ID] = true})

            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_nil(changes[OTHER_QUEST_ID])
        end)

        it("should not re-trigger PlayQuestComplete when isCompleteAccordingToBlizzard temporarily returns nil", function()
            -- title, level, questTag, isHeader, isCollapsed, isComplete, frequency, questId
            questLogTitles = {
                [1] = {"Kill the Boss", 60, "Dungeon", false, false, 1, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "monster",
                    numRequired = 1,
                    text = "Boss killed",
                    finished = true,
                    numFulfilled = 1,
                }}
            }

            -- Step 1: Normal completion scan — quest enters cache as isComplete=1
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()

            -- Step 2: Zone transition — Blizzard incorrectly returns nil for isComplete
            QuestLogCache.OnLoadingScreenEnabled()
            questLogTitles[1] = {"Kill the Boss", 60, "Dungeon", false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{
                type = "monster",
                numRequired = 1,
                text = "Boss killed",
                finished = false,   -- Blizzard reports event objectives as unfinished when uncached
                numFulfilled = 0,
            }}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.is_equal(0, #changes)
            -- isComplete must NOT be downgraded to 0
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()

            -- Step 3: Blizzard restores isComplete=1 — must NOT be treated as a fresh completion
            questLogTitles[1] = {"Kill the Boss", 60, "Dungeon", false, false, 1, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{
                type = "monster",
                numRequired = 1,
                text = "Boss killed",
                finished = true,
                numFulfilled = 1,
            }}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_equal(0, #changes)
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
        end)

        it("should not play sounds when objective numFulfilled regresses during zone transition", function()
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "item",
                    numRequired = 5,
                    text = "Item: 3/5",
                    finished = false,
                    numFulfilled = 3,
                }}
            }

            -- Step 1: Initial scan — objective cached at 3/5
            QuestLogCache.CheckForChanges(nil)
            assert.is_equal(3, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)

            -- Step 2: Zone transition — Blizzard returns stale 0/5 (first QUEST_LOG_UPDATE)
            QuestLogCache.OnLoadingScreenEnabled()
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 0/5",
                finished = false,
                numFulfilled = 0,
            }}

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(3, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            -- Step 3: Second QUEST_LOG_UPDATE still stale — must NOT be accepted
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(3, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            -- Step 4: Blizzard restores 3/5 — must not look like forward progress
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 3/5",
                finished = false,
                numFulfilled = 3,
            }}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(3, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("accepts a recovered quest's item decrease after another quest was unavailable", function()
            local OTHER_QUEST_ID = 5678
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
                [2] = {"Collect Other Items", 60, nil, false, false, nil, nil, OTHER_QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{text = "Item: 5/10", type = "item", numFulfilled = 5, numRequired = 10, finished = false}},
                [OTHER_QUEST_ID] = {{text = "Other Item: 2/10", type = "item", numFulfilled = 2, numRequired = 10, finished = false}},
            }
            QuestLogCache.CheckForChanges(nil)
            QuestLogCache.OnLoadingScreenEnabled()

            _G.HaveQuestData = function(questId) return questId ~= OTHER_QUEST_ID end
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.are.same({}, changes)

            questObjectives[QUEST_ID][1].text = "Item: 4/10"
            questObjectives[QUEST_ID][1].numFulfilled = 4

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal(4, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)

            _G.HaveQuestData = function() return true end
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.are.same({}, changes)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("keeps a partially recovered quest protected until all objective rows recover", function()
            questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
            local validObjectives = {
                {text = "Item: 5/10", type = "item", numFulfilled = 5, numRequired = 10, finished = false},
                {text = "Other Item: 2/10", type = "item", numFulfilled = 2, numRequired = 10, finished = false},
            }
            questObjectives[QUEST_ID] = validObjectives
            QuestLogCache.CheckForChanges(nil)
            QuestLogCache.OnLoadingScreenEnabled()

            questObjectives[QUEST_ID] = {
                validObjectives[1],
                {text = " ", type = "item", numFulfilled = 0, numRequired = 10, finished = false},
            }
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            assert.are.equal(2, QuestLogCache.GetQuest(QUEST_ID).objectives[2].numFulfilled)

            questObjectives[QUEST_ID] = {
                {text = "Item: 0/10", type = "item", numFulfilled = 0, numRequired = 10, finished = false},
                {text = "Other Item: 0/10", type = "item", numFulfilled = 0, numRequired = 10, finished = false},
            }
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            local cached = QuestLogCache.GetQuest(QUEST_ID)
            assert.are.equal(5, cached.objectives[1].numFulfilled)
            assert.are.equal(2, cached.objectives[2].numFulfilled)

            questObjectives[QUEST_ID] = validObjectives
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.are.same({}, changes)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questObjectives[QUEST_ID] = {
                {text = "Item: 4/10", type = "item", numFulfilled = 4, numRequired = 10, finished = false},
                validObjectives[2],
            }
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal(4, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)
        end)

        for _, missingResponse in ipairs({"quest data", "nil objectives", "placeholder text", "missing type"}) do
            it("keeps an unrecovered quest protected after " .. missingResponse .. " and a successful restricted scan", function()
                local OTHER_QUEST_ID = 5678
                questLogTitles = {
                    [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
                    [2] = {"Collect Other Items", 60, nil, false, false, nil, nil, OTHER_QUEST_ID},
                }
                local validObjectives = {
                    {text = "Item: 5/10", type = "item", numFulfilled = 5, numRequired = 10, finished = false},
                }
                questObjectives = {
                    [QUEST_ID] = validObjectives,
                    [OTHER_QUEST_ID] = {{text = "Other Item: 2/10", type = "item", numFulfilled = 2,
                        numRequired = 10, finished = false}},
                }
                QuestLogCache.CheckForChanges(nil)
                QuestLogCache.OnLoadingScreenEnabled()

                if missingResponse == "quest data" then
                    _G.HaveQuestData = function(questId) return questId ~= QUEST_ID end
                elseif missingResponse == "nil objectives" then
                    questObjectives[QUEST_ID] = nil
                elseif missingResponse == "placeholder text" then
                    questObjectives[QUEST_ID] = {{text = " ", type = "item", numFulfilled = 0,
                        numRequired = 10, finished = false}}
                else
                    questObjectives[QUEST_ID] = {{text = "Item: 5/10", numFulfilled = 5, numRequired = 10, finished = false}}
                end
                assert.is_true(QuestLogCache.CheckForChanges(nil))

                -- A successful scan of B must not establish recovery for A.
                assert.is_false(QuestLogCache.CheckForChanges({[OTHER_QUEST_ID] = true}))
                _G.HaveQuestData = function() return true end
                questObjectives[QUEST_ID] = {{text = "Item: 0/10", type = "item", numFulfilled = 0,
                    numRequired = 10, finished = false}}
                local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_true(cacheMiss)
                assert.are.same({}, changes)
                assert.are.equal(5, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)

                questObjectives[QUEST_ID] = validObjectives
                assert.is_false(QuestLogCache.CheckForChanges(nil))
                assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
                assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
                assert.spy(Sounds.PlayQuestComplete).was.not_called()

                questObjectives[QUEST_ID] = {{text = "Item: 4/10", type = "item", numFulfilled = 4,
                    numRequired = 10, finished = false}}
                cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_false(cacheMiss)
                assert.are.same({[QUEST_ID] = {1}}, changes)
                assert.are.equal(4, QuestLogCache.GetQuest(QUEST_ID).objectives[1].numFulfilled)
            end)
        end

        -- Once cached, a false completion stays: the stale-data check rejects every later scan Blizzard reports incomplete.
        for _, missingRows in ipairs({"no rows", "empty rows", "one empty row"}) do
            it("does not complete a quest whose unfinished rows load as " .. missingRows .. " after a loading screen", function()
                questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
                local pelts = {text = "Wolf Pelt: 5/5", type = "item", numFulfilled = 5, numRequired = 5, finished = true}
                questObjectives[QUEST_ID] = {
                    pelts,
                    {text = "Bear Claw: 2/6", type = "item", numFulfilled = 2, numRequired = 6, finished = false},
                }
                QuestLogCache.CheckForChanges(nil)
                QuestLogCache.OnLoadingScreenEnabled()

                local emptyRow = {text = "", type = "item", numFulfilled = 0, numRequired = 6, finished = false}
                if missingRows == "no rows" then
                    questObjectives[QUEST_ID] = {}
                elseif missingRows == "empty rows" then
                    questObjectives[QUEST_ID] = {emptyRow, emptyRow}
                else
                    questObjectives[QUEST_ID] = {pelts, emptyRow}
                end
                local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

                assert.is_true(cacheMiss)
                assert.are.same({}, changes)
                assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
                assert.spy(Sounds.PlayQuestComplete).was.not_called()

                questObjectives[QUEST_ID] = {
                    pelts,
                    {text = "Bear Claw: 3/6", type = "item", numFulfilled = 3, numRequired = 6, finished = false},
                }
                cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

                assert.is_false(cacheMiss)
                assert.are.same({[QUEST_ID] = {2}}, changes)
                assert.are.equal(3, QuestLogCache.GetQuest(QUEST_ID).objectives[2].numFulfilled)
                assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            end)
        end

        -- 2026-10-08_050109Z s1, quest 93740: a QUEST_LOG_UPDATE inside the loading screen answered no rows.
        -- LOADING_SCREEN_ENABLED is not known to come first, so this must hold without the recovery guard.
        it("does not complete a quest whose rows vanish while Blizzard does not call it complete", function()
            questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
            local claws = {text = "Bear Claw: 0/10", type = "item", numFulfilled = 0, numRequired = 10, finished = false}
            questObjectives[QUEST_ID] = {claws}
            QuestLogCache.CheckForChanges(nil)

            questObjectives[QUEST_ID] = {}
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.are.equal("Bear Claw: 0/10", QuestLogCache.GetQuest(QUEST_ID).objectives[1].text)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questObjectives[QUEST_ID] = {claws}
            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({}, changes)
        end)

        it("accepts a failed quest whose rows vanish", function()
            questLogTitles[1] = {"Escort the Caravan", 60, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{text = "Escort the caravan", type = "event", numFulfilled = 0, numRequired = 1, finished = false}}
            QuestLogCache.CheckForChanges(nil)

            questLogTitles[1] = {"Escort the Caravan", 60, nil, false, false, -1, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {}
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {}}, changes)
            assert.are.equal(-1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
        end)

        -- Test of Faith (1149): "leap from the planks" is an empty row; Questie showed it complete 12 s before the client.
        it("leaves a quest whose only rows are empty incomplete until Blizzard completes it", function()
            questLogTitles[1] = {"Test of Faith", 26, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {{text = "", type = "event", numFulfilled = 0, numRequired = 1, finished = false}}
            QuestLogCache.CheckForChanges(nil)

            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)

            questLogTitles[1] = {"Test of Faith", 26, nil, false, false, 1, nil, QUEST_ID}
            QuestLogCache.CheckForChanges(nil)

            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        -- One of two unfinished rows blank, then both: the first snapshot must not end the recovery.
        it("keeps recovering while one of several unfinished rows is blank, so a later blank snapshot cannot complete the quest", function()
            questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
            local pelts = {text = "Wolf Pelt: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false}
            local claws = {text = "Bear Claw: 2/6", type = "item", numFulfilled = 2, numRequired = 6, finished = false}
            local blank = {text = "", type = "item", numFulfilled = 0, numRequired = 6, finished = false}
            questObjectives[QUEST_ID] = {pelts, claws}
            QuestLogCache.CheckForChanges(nil)
            QuestLogCache.OnLoadingScreenEnabled()

            questObjectives[QUEST_ID] = {pelts, blank}
            assert.is_true((QuestLogCache.CheckForChanges(nil)))

            questObjectives[QUEST_ID] = {blank, blank}
            assert.is_true((QuestLogCache.CheckForChanges(nil)))
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questObjectives[QUEST_ID] = {pelts, claws}
            assert.is_false((QuestLogCache.CheckForChanges(nil)))
        end)

        -- The cache leaves Test of Faith's only row out, so it holds no rows for the loading screen's answer to vanish.
        it("does not complete a quest whose only rows are empty when the rows vanish", function()
            questLogTitles[1] = {"Test of Faith", 26, nil, false, false, nil, nil, QUEST_ID}
            local leap = {text = "", type = "event", numFulfilled = 0, numRequired = 1, finished = false}
            questObjectives[QUEST_ID] = {leap}
            QuestLogCache.CheckForChanges(nil)

            questObjectives[QUEST_ID] = {}
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_true(cacheMiss)
            assert.are.same({}, changes)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.not_called()

            questLogTitles[1] = {"Test of Faith", 26, nil, false, false, 1, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {leap}
            QuestLogCache.CheckForChanges(nil)

            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        it("still infers completion when Blizzard adds an empty row to finished objectives", function()
            questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {
                {text = "Bear Claw: 5/6", type = "item", numFulfilled = 5, numRequired = 6, finished = false},
            }
            QuestLogCache.CheckForChanges(nil)

            questObjectives[QUEST_ID] = {
                {text = "Bear Claw: 6/6", type = "item", numFulfilled = 6, numRequired = 6, finished = true},
                {text = "", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
            }
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        it("still infers completion when an unfinished row goes blank outside a loading screen", function()
            questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
            local claws = {text = "Bear Claw: 6/6", type = "item", numFulfilled = 6, numRequired = 6, finished = true}
            questObjectives[QUEST_ID] = {
                claws,
                {text = "Visit the shrine", type = "event", numFulfilled = 0, numRequired = 1, finished = false},
            }
            QuestLogCache.CheckForChanges(nil)

            questObjectives[QUEST_ID] = {claws, {text = "", type = "event", numFulfilled = 0, numRequired = 1, finished = false}}
            local cacheMiss = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)
            assert.spy(Sounds.PlayQuestComplete).was.called(1)
        end)

        -- Nothing is cached after login or /reload, so empty rows on the first read still infer completion.
        it("corrects a completion inferred from empty rows on the first read once the rows load", function()
            questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
            questObjectives[QUEST_ID] = {}
            QuestLogCache.CheckForChanges(nil)
            assert.are.equal(1, QuestLogCache.GetQuest(QUEST_ID).isComplete)

            questObjectives[QUEST_ID] = {
                {text = "Bear Claw: 2/6", type = "item", numFulfilled = 2, numRequired = 6, finished = false},
            }
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.are.same({[QUEST_ID] = {1}}, changes)
            assert.are.equal(0, QuestLogCache.GetQuest(QUEST_ID).isComplete)
        end)

        it("should not play sounds on second zone transition when no objective progress was made", function()
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "item",
                    numRequired = 5,
                    text = "Item: 3/5",
                    finished = false,
                    numFulfilled = 3,
                }}
            }

            -- Step 1: Initial scan — objective cached at 3/5
            QuestLogCache.CheckForChanges(nil)

            -- Step 2: First zone transition (enter dungeon) — Blizzard returns stale 0/5
            QuestLogCache.OnLoadingScreenEnabled()
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 0/5",
                finished = false,
                numFulfilled = 0,
            }}
            local cacheMiss = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)

            -- Step 3: Blizzard restores 3/5 — objective unchanged, no sounds
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 3/5",
                finished = false,
                numFulfilled = 3,
            }}
            QuestLogCache.CheckForChanges(nil)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()

            -- Step 4: Second zone transition (leave dungeon) — stale 0/5 again
            QuestLogCache.OnLoadingScreenEnabled()
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 0/5",
                finished = false,
                numFulfilled = 0,
            }}
            cacheMiss = QuestLogCache.CheckForChanges(nil)

            assert.is_true(cacheMiss)
            assert.is_equal(3, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("should accept a regression outside of zone transition (e.g. item deletion)", function()
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "item",
                    numRequired = 5,
                    text = "Item: 3/5",
                    finished = false,
                    numFulfilled = 3,
                }}
            }

            -- Step 1: Initial scan — objective cached at 3/5
            QuestLogCache.CheckForChanges(nil)

            -- Step 2: Player deletes items; no loading-screen recovery is pending.
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 1/5",
                finished = false,
                numFulfilled = 1,
            }}

            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        describe("complete quest whose items drop below the required count", function()
            before_each(function()
                -- title, level, questTag, isHeader, isCollapsed, isComplete, frequency, questId
                questLogTitles = {
                    [1] = {"Collect Items", 60, nil, false, false, 1, nil, QUEST_ID},
                }
                questObjectives = {
                    [QUEST_ID] = {{type = "item", numRequired = 5, text = "Item: 5/5", finished = true, numFulfilled = 5}}
                }
                QuestLogCache.CheckForChanges(nil)
                assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

                -- The player uses up four of the items, e.g. crafting with them.
                questLogTitles[1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID}
                questObjectives[QUEST_ID] = {{type = "item", numRequired = 5, text = "Item: 1/5", finished = false, numFulfilled = 1}}
            end)

            it("should become incomplete outside of zone transition", function()
                local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

                assert.is_false(cacheMiss)
                assert.are.same({[QUEST_ID] = {1}}, changes)
                local cached = QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID]
                assert.is_equal(0, cached.isComplete)
                assert.is_equal(1, cached.objectives[1].raw_numFulfilled)
                assert.spy(Sounds.PlayQuestComplete).was.not_called()
                assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            end)

            it("should stay complete during zone transition", function()
                QuestLogCache.OnLoadingScreenEnabled()

                local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)

                assert.is_true(cacheMiss)
                assert.is_nil(changes[QUEST_ID])
                assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
            end)
        end)

        it("should not accept a regression during zone transition even on repeated scans", function()
            questLogTitles = {
                [1] = {"Collect Items", 60, nil, false, false, nil, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "item",
                    numRequired = 5,
                    text = "Item: 3/5",
                    finished = false,
                    numFulfilled = 3,
                }}
            }

            -- Step 1: Initial scan — objective cached at 3/5
            QuestLogCache.CheckForChanges(nil)

            QuestLogCache.OnLoadingScreenEnabled()
            questObjectives[QUEST_ID] = {{
                type = "item",
                numRequired = 5,
                text = "Item: 0/5",
                finished = false,
                numFulfilled = 0,
            }}

            -- Repeated stale scans — all must be cache misses
            for _ = 1, 5 do
                local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
                assert.is_true(cacheMiss)
                assert.is_nil(changes[QUEST_ID])
                assert.is_equal(3, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].objectives[1].raw_numFulfilled)
            end
            assert.spy(Sounds.PlayObjectiveProgress).was.not_called()
            assert.spy(Sounds.PlayObjectiveComplete).was.not_called()
            assert.spy(Sounds.PlayQuestComplete).was.not_called()
        end)

        it("should update isComplete to -1 when quest fails after being complete with incomplete inbetween", function()
            -- Sequence: accepted -> 1 -> fails -> nil -> 1 -> -1 -> -1
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, 1, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "monster",
                    numRequired = 1,
                    text = "Boss slain: 1/1",
                    finished = true,
                    numFulfilled = 1,
                }}
            }

            -- Step 1: Quest is complete — enters cache as isComplete=1
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 2: Quest fails — Blizzard temporarily returns nil, objectives unchanged
            -- Without a loading screen the finished row is trusted and still infers completion.
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 3: Blizzard returns 1 briefly before settling on -1, objectives still unchanged
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, 1, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 4: Blizzard settles on -1 (failed), objectives still unchanged
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, -1, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(-1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
        end)

        it("should update isComplete to -1 when quest fails after being complete", function()
            -- Sequence: accepted -> 1 -> fails -> -1 -> -1
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, 1, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {{
                    type = "monster",
                    numRequired = 1,
                    text = "Boss slain: 1/1",
                    finished = true,
                    numFulfilled = 1,
                }}
            }

            -- Step 1: Quest is complete — enters cache as isComplete=1
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 2: Quest fails — Blizzard directly settles on -1 (failed)
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, -1, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(-1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
        end)

        it("should update isComplete to -1 when quest with no objectives fails after being complete", function()
            questLogTitles = {
                [1] = {"Kill the Boss", 60, nil, false, false, 1, nil, QUEST_ID},
            }
            questObjectives = {
                [QUEST_ID] = {}
            }

            -- Step 1: Quest is complete — enters cache as isComplete=1
            local cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 2: Quest fails — Blizzard temporarily returns nil
            -- Without a loading screen a quest with no rows still infers completion.
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, nil, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 3: Blizzard briefly returns 1
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, 1, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_nil(changes[QUEST_ID])
            assert.is_equal(1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)

            -- Step 4: Blizzard settles on -1 (failed)
            questLogTitles[1] = {"Kill the Boss", 60, nil, false, false, -1, nil, QUEST_ID}

            cacheMiss, changes = QuestLogCache.CheckForChanges(nil)
            assert.is_false(cacheMiss)
            assert.is_not_nil(changes[QUEST_ID])
            assert.is_equal(-1, QuestLogCache.questLog_DO_NOT_MODIFY[QUEST_ID].isComplete)
        end)
    end)
end)
