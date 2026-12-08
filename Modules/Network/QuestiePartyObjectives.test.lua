dofile("setupTests.lua")

describe("QuestiePartyObjectives", function()
    ---@type QuestiePartyObjectives
    local QuestiePartyObjectives
    ---@type QuestieComms
    local QuestieComms
    ---@type QuestieQuest
    local QuestieQuest
    ---@type QuestieMap
    local QuestieMap
    ---@type QuestieDBMIntegration
    local QuestieDBMIntegration
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieLib
    local QuestieLib
    ---@type QuestieFramePool
    local QuestieFramePool
    ---@type QuestLogCache
    local QuestLogCache
    ---@type ThreadLib
    local ThreadLib
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type CommsVisibility
    local CommsVisibility
    ---@type GamepadMapHover
    local GamepadMapHover
    ---@type MapIconTooltip
    local MapIconTooltip

    local QUEST_ID = 42
    local MAX_PARTY_ICONS = 500

    -- Queue thread bodies instead of running them, so a test controls when (and whether) they run.
    -- This mirrors ThreadLib.ThreadInstant, which never runs its body synchronously. A fake that
    -- runs inline cannot observe this class of bug at all.
    local pendingThreads
    local allowThreadErrors

    -- Objectives handed to PopulateObjective, in draw order, so a test can reach the frames that
    -- were produced. The module keeps them in a file-local table.
    local drawnObjectives

    -- Per draw, whether the objective arrived with a spawn list already built (i.e. from the cache).
    local spawnListPrefilled

    local function runPendingThreads()
        local queued = pendingThreads
        pendingThreads = {}
        for _, body in ipairs(queued) do
            body()
        end
    end

    -- Capture the callbacks passed to ContinueOnQuestObjectivesLoad so a test can invoke them
    -- manually when ready (simulating the async load completing or failing).
    local pendingObjectiveLoadSuccess
    local pendingObjectiveLoadFailure
    local function mockContinueOnQuestObjectivesLoad()
        return function(_, onSuccess, onFailure)
            pendingObjectiveLoadSuccess = onSuccess
            pendingObjectiveLoadFailure = onFailure
        end
    end

    ---Build one or more party quests, each drawing the given number of map and minimap icons.
    ---@param spec table<number, number> @questId -> icons drawn per objective
    local function givenPartyQuests(spec)
        QuestieComms.remoteQuestLogs = {}
        for questId in pairs(spec) do
            QuestieComms.remoteQuestLogs[questId] = {
                ["Partymember"] = {
                    [1] = {finished = false, type = "m", id = 100},
                },
            }
        end

        QuestieDB.GetQuest = function(questId)
            return {
                Id = questId,
                Color = {1, 1, 1},
                ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                -- What the local quest draws itself: only objectives with ObjectiveData have one
                Objectives = {[1] = {Id = 100}},
                SpecialObjectives = {},
            }
        end

        -- Stand in for the real draw: populate AlreadySpawned with the frames it would have created.
        QuestieQuest.PopulateObjective = function(_, quest, _, objective)
            -- Record whether the pipeline handed us a pre-built spawn list before we overwrite it.
            spawnListPrefilled[#spawnListPrefilled + 1] = next(objective.spawnList) ~= nil
            -- The real PopulateObjective builds the spawn list when it arrives empty.
            objective.spawnList[1] = {Name = "spawn", Spawns = {}}

            local mapRefs = {}
            local minimapRefs = {}
            for i = 1, (spec[quest.Id] or 0) do
                mapRefs[i] = {data = objective}
                minimapRefs[i] = {data = objective}
                mapRefs[i].minimapTwin = minimapRefs[i]
            end
            objective.AlreadySpawned[1] = {data = objective, mapRefs = mapRefs, minimapRefs = minimapRefs}
            drawnObjectives[#drawnObjectives + 1] = objective
        end
    end

    -- A member finished another objective, so the quest's icons must be redrawn
    local function givenFinishedObjective(questId)
        QuestieComms.remoteQuestLogs[questId].Partymember[2] = {finished = true, type = "m", id = 101}
    end

    ---@param spawnCount number
    local function givenPartyQuest(spawnCount)
        givenPartyQuests({[QUEST_ID] = spawnCount})
    end

    -- Same DB/comms type, but the API wording can differ from the target name.
    local function givenPartyQuestWithUnloadedText()
        givenPartyQuest(1)
        QuestieLib.ContinueOnQuestObjectivesLoad = mockContinueOnQuestObjectivesLoad()
    end

    before_each(function()
        pendingThreads = {}
        drawnObjectives = {}
        spawnListPrefilled = {}
        pendingObjectiveLoadSuccess = nil
        pendingObjectiveLoadFailure = nil

        Questie.db.profile.showPartyQuestObjectives = true
        Questie.db.profile.partyIconLimit = MAX_PARTY_ICONS
        Questie.db.profile.enableObjectives = true

        _G.UnitIsConnected = function() return true end
        _G.GetNumGroupMembers = function() return 2 end
        _G.HaveQuestData = function() return true end
        -- Fire the debounce immediately so ScheduleUpdate is synchronous and a test can drive
        -- quests one at a time in a deterministic order (a full Update() clears everything first).
        _G.C_Timer = {After = function(_, callback) callback() end}

        QuestieComms = QuestieLoader:ImportModule("QuestieComms")
        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestieMap.RegisterHudQuestIcon = spy.new(function() end)
        QuestieDBMIntegration = QuestieLoader:ImportModule("QuestieDBMIntegration")
        QuestieDBMIntegration.private.hudEnabled = true
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        dofile("Modules/Libs/QuestieLib.lua")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieFramePool = QuestieLoader:ImportModule("QuestieFramePool")
        QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        ThreadLib = QuestieLoader:ImportModule("ThreadLib")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
        GamepadMapHover = QuestieLoader:ImportModule("GamepadMapHover")
        GamepadMapHover.RefreshQuest = spy.new(function() end)
        MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
        MapIconTooltip.RefreshQuest = spy.new(function() end)

        QuestiePlayer.GetGroupType = function() return "party" end
        CommsVisibility.ShouldShowPartyObjective = function() return true end
        QuestieLib.ColorWheel = function() return {1, 1, 1} end
        -- Drawing/lifetime tests do not wait on API data. Loading tests capture callbacks explicitly.
        QuestieLib.ContinueOnQuestObjectivesLoad = function(_, onSuccess)
            onSuccess({})
        end
        QuestieFramePool.UnloadFrame = spy.new(function() end)
        QuestLogCache.questLog_DO_NOT_MODIFY = {}

        -- Like the real library, a failing thread calls its error callback; unexpected failures still fail the test
        allowThreadErrors = false
        ThreadLib.Thread = function(body, _, _, _, onError)
            pendingThreads[#pendingThreads + 1] = function()
                local ok, err = pcall(body)
                if not ok then
                    if onError then
                        onError(err)
                    end
                    if not (allowThreadErrors and onError) then
                        error(err, 0)
                    end
                end
            end
        end

        dofile("Modules/Network/QuestiePartyObjectives.lua")
        QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")

        QuestiePartyObjectives:Clear()
    end)

    describe("Update", function()
        it("only registers accepted party icons while HUD integration is active", function()
            givenPartyQuest(2)
            QuestieDBMIntegration.private.hudEnabled = false
            QuestiePartyObjectives:Update()
            runPendingThreads()
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.not_called()

            QuestieDBMIntegration.private.hudEnabled = true
            QuestiePartyObjectives:Update()
            runPendingThreads()
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(2)

            QuestieDBMIntegration.private.hudEnabled = false
            QuestiePartyObjectives:Update()
            runPendingThreads()
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(2)
        end)

        it("should record what it drew so Clear can unload it", function()
            givenPartyQuest(3)

            QuestiePartyObjectives:Update()
            runPendingThreads()

            QuestiePartyObjectives:Clear()

            -- 3 map + 3 minimap frames. Previously the entry was only published after the draw
            -- threads were scheduled, when the objective list was still empty, so it was never
            -- published at all and Clear had nothing to unload.
            assert.spy(QuestieFramePool.UnloadFrame).was.called(6)
        end)

        it("should unload the previous icons when the same quest is redrawn", function()
            givenPartyQuest(2)

            QuestiePartyObjectives:Update()
            runPendingThreads()

            QuestiePartyObjectives:Update()
            runPendingThreads()

            -- A redraw clears first. With the draw unrecorded, every refresh stacked another copy
            -- of the icons instead of replacing them.
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should draw nothing when the quest was already cleared before the thread ran", function()
            givenPartyQuest(2)

            QuestiePartyObjectives:Update()

            -- Cleared while the draw threads are still queued.
            QuestiePartyObjectives:Clear()
            runPendingThreads()

            -- The pre-draw staleness check means no frames are created, so none need releasing.
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()

            -- Nothing was adopted either, so a later Clear finds nothing.
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("should release icons when the quest is cleared while the draw is in progress", function()
            givenPartyQuest(2)

            -- PopulateObjective yields in production, so the quest can be cleared midway through it.
            local populate = QuestieQuest.PopulateObjective
            QuestieQuest.PopulateObjective = function(self, quest, objectiveIndex, objective, block)
                populate(self, quest, objectiveIndex, objective, block)
                QuestiePartyObjectives:Clear()
            end

            QuestiePartyObjectives:Update()
            runPendingThreads()

            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.not_called()
        end)

        it("should not adopt icons when the group grew past the draw threshold", function()
            givenPartyQuest(2)

            QuestiePartyObjectives:Update()

            -- Party converts to a raid. GROUP_ROSTER_UPDATE schedules a refresh, but Clear only runs
            -- once the 1.5s debounce fires, so the entry is still current here: only _ShouldDraw()
            -- reveals that these icons must not be adopted.
            _G.GetNumGroupMembers = function() return 12 end

            runPendingThreads()

            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("rejects an oversized objective without registering HudMap markers", function()
            givenPartyQuest(MAX_PARTY_ICONS + 1)

            QuestiePartyObjectives:Update()
            runPendingThreads()

            assert.spy(QuestieFramePool.UnloadFrame).was.called((MAX_PARTY_ICONS + 1) * 2)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.not_called()
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("should draw nothing at all once the icon budget is exhausted", function()
            local otherQuest = QUEST_ID + 1
            givenPartyQuests({[QUEST_ID] = MAX_PARTY_ICONS, [otherQuest] = 2})

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.is_equal(1, #drawnObjectives) -- budget now fully spent

            -- The second quest must be abandoned before anything is drawn. Reaching PopulateObjective
            -- would allocate frames only to release them, and a frame unloaded while still queued
            -- merely sets _needsUnload, so the draw queue publishes it to HBD for a tick first.
            QuestiePartyObjectives:ScheduleUpdate(otherQuest)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("rejects an interleaved objective that no longer fits, without registering its HUD markers", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 2})
            Questie.db.profile.partyIconLimit = 3
            local threads = {}
            ThreadLib.Thread = function(body)
                threads[#threads + 1] = coroutine.create(body)
            end
            QuestieQuest.PopulateObjective = function(_, _, _, objective)
                local spawn = {data = objective, mapRefs = {}, minimapRefs = {}}
                objective.AlreadySpawned[1] = spawn
                drawnObjectives[#drawnObjectives + 1] = objective
                for i = 1, 2 do
                    spawn.minimapRefs[i] = {data = objective}
                    spawn.mapRefs[i] = {data = objective, minimapTwin = spawn.minimapRefs[i]}
                end
                coroutine.yield()
            end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(43)
            assert.is_true(coroutine.resume(threads[1]))
            assert.is_true(coroutine.resume(threads[2]))
            assert.is_true(coroutine.resume(threads[1]))

            assert.are.equal(2, #drawnObjectives[1].AlreadySpawned[1].mapRefs)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(2)
            assert.is_true(coroutine.resume(threads[2]))
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(2)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(8)
        end)

        it("does not register an in-flight draw cleared while yielding", function()
            givenPartyQuest(2)
            local thread
            ThreadLib.Thread = function(body) thread = coroutine.create(body) end
            QuestieQuest.PopulateObjective = function(_, _, _, objective)
                local spawn = {data = objective, mapRefs = {}, minimapRefs = {}}
                objective.AlreadySpawned[1] = spawn
                drawnObjectives[#drawnObjectives + 1] = objective
                spawn.minimapRefs[1] = {data = objective}
                spawn.mapRefs[1] = {data = objective, minimapTwin = spawn.minimapRefs[1]}
                coroutine.yield()
            end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            assert.is_true(coroutine.resume(thread))
            QuestiePartyObjectives:Clear()
            assert.is_true(coroutine.resume(thread))
            assert.are.equal(1, #drawnObjectives[1].AlreadySpawned[1].mapRefs)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(2)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.not_called()
        end)

        it("does not register a frame recycled while its objective was drawing", function()
            givenPartyQuest(1)
            local populate = QuestieQuest.PopulateObjective
            QuestieQuest.PopulateObjective = function(...)
                populate(...)
                drawnObjectives[1].AlreadySpawned[1].mapRefs[1].data = {}
            end
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.spy(QuestieMap.RegisterHudQuestIcon).was.not_called()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(1)
        end)

        it("retries when a local quest clears the in-flight objective's frame list", function()
            givenPartyQuest(1)
            local populate = QuestieQuest.PopulateObjective
            local clearDuringDraw = true
            QuestieQuest.PopulateObjective = function(_, quest, index, objective, block)
                populate(QuestieQuest, quest, index, objective, block)
                if clearDuringDraw then
                    objective.AlreadySpawned = {}
                end
            end
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.not_called()

            clearDuringDraw = false
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(1)
        end)

        it("should not draw a quest the local player also has", function()
            givenPartyQuest(2)

            -- The local player's own pipeline draws this quest's objectives, so drawing it as a
            -- party objective too would double up on the same questIdFrames key.
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(0, #drawnObjectives)
        end)

        it("should count adopted icons against the budget of later quests", function()
            local otherQuest = QUEST_ID + 1
            givenPartyQuests({[QUEST_ID] = 300, [otherQuest] = 300})

            -- Drawn one at a time so the order is deterministic; a full refresh iterates a hash table.
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestiePartyObjectives:ScheduleUpdate(otherQuest)
            runPendingThreads()

            -- The second objective is rejected as a whole.
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(600)
        end)

        it("should return a redrawn quest's icons to the budget", function()
            givenPartyQuest(300)

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- An incremental redraw clears the quest through _ClearQuest, which must refund the
            -- icons it released before the redraw is charged again. Without the refund the quest
            -- prices itself out: 300 already spent + 300 requested exceeds the ceiling, so the
            -- redraw is refused and the quest silently loses its icons.
            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(600)
        end)

        it("should skip frames that were already recycled elsewhere", function()
            givenPartyQuest(2)

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- Party icons share their questIdFrames key with the local player's own quest, so a
            -- frame can be unloaded and handed out again by the main pipeline. Unload clears
            -- frame.data, so a frame whose data no longer matches is not ours to release.
            local spawn = drawnObjectives[1].AlreadySpawned[1]
            spawn.mapRefs[1].data = {someoneElse = true}

            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()

            -- 2 minimap + 1 remaining map frame; the reused one is left alone.
            assert.spy(QuestieFramePool.UnloadFrame).was.called(3)
        end)

        it("should cache a standard objective's spawn list and reuse it on redraw", function()
            givenPartyQuest(2)

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- Nothing cached yet, so the first draw builds the spawn list itself.
            assert.same({false}, spawnListPrefilled)

            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- The redraw must receive the cached list rather than rebuilding it. Spawn data is
            -- static per questId + objectiveIndex, so this is the module's main redraw saving.
            assert.same({false, true}, spawnListPrefilled)
        end)

        it("should draw a row an extra objective describes with that row's spawns, also without an id", function()
            givenPartyQuest(1)
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1] = {finished = false, type = "e", id = 0}
            local towerSpawns = {{Spawns = {[1519] = {{40.5, 60.5}}}}}
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "event", Icon = 3, spawnList = towerSpawns}},
                    Objectives = {},
                    SpecialObjectives = {},
                }
            end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.same({true}, spawnListPrefilled)
            assert.are.equal(towerSpawns, drawnObjectives[1].spawnList)
            assert.are.equal(3, drawnObjectives[1].Icon)
        end)

        it("should route special objectives through the same scheduling path", function()
            givenPartyQuest(1)

            -- One special objective alongside the standard one, both routed through the shared
            -- scheduling helper so the budget is applied consistently.
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                    SpecialObjectives = {
                        {Id = 200, Type = "object", Description = "Use the thing", spawnList = {}},
                    },
                }
            end

            QuestiePartyObjectives:Update()
            runPendingThreads()

            QuestiePartyObjectives:Clear()

            -- Both objectives adopted: 2 frames each.
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)
    end)

    describe("incremental redraw", function()
        -- A second needed objective, drawn from the database like the first one
        local function givenSecondObjective()
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[2] = {finished = false, type = "m", id = 101}
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {
                        [1] = {Type = "monster", Id = 100, Text = "Kill things"},
                        [2] = {Type = "monster", Id = 101, Text = "Kill other things"},
                    },
                    SpecialObjectives = {},
                }
            end
        end

        it("removes only a finished task while preserving another task's frames and HUD identity", function()
            givenPartyQuest(2)
            givenSecondObjective()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            local retained
            for _, objective in ipairs(drawnObjectives) do
                if objective.Index == 2 then
                    retained = objective
                end
            end
            local mapIcon = retained.AlreadySpawned[1].mapRefs[1]
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].finished = true

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called_with(QuestieFramePool, mapIcon)
            assert.are.equal(retained, mapIcon.data)

            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].finished = false
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.are.equal(4, #drawnObjectives)
        end)

        it("also removes a finished task's linked special objective without redrawing remaining tasks", function()
            givenPartyQuest(1)
            givenSecondObjective()
            local quest = QuestieDB.GetQuest(QUEST_ID)
            quest.SpecialObjectives = {
                {Id = 200, Type = "object", RealObjectiveIndex = 1, Description = "Use the thing", spawnList = {}},
            }
            QuestieDB.GetQuest = function() return quest end
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.are.equal(3, #drawnObjectives)
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].finished = true

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(6)
        end)

        it("does not trim a draw still queued when a task finishes", function()
            givenPartyQuest(1)
            givenSecondObjective()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].finished = true

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(1, #drawnObjectives)
            assert.are.equal(2, drawnObjectives[1].Index)
        end)

        it("refunds only finished task icons so another quest can use the remaining budget", function()
            givenPartyQuests({[QUEST_ID] = 1, [43] = 1})
            local otherQuest = QuestieDB.GetQuest(43)
            givenSecondObjective()
            local quest = QuestieDB.GetQuest(QUEST_ID)
            QuestieDB.GetQuest = function(questId) return questId == QUEST_ID and quest or otherQuest end
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].finished = true

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(2)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(6)
        end)

        it("should not redraw a quest when only the progress counts changed", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].fulfilled = 3
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("should keep unchanged quests through full visibility and roster reconciliations", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("should clear a removed remote quest without redrawing another quest", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()
            QuestieComms.remoteQuestLogs[QUEST_ID] = nil

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should reconcile visibility changes without touching still-visible quests", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()
            CommsVisibility.ShouldShowPartyObjective = function(_, _, questId) return questId ~= QUEST_ID end

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)

            CommsVisibility.ShouldShowPartyObjective = function() return true end
            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()
            assert.are.equal(3, #drawnObjectives)
        end)

        it("should restore missing icons during a full reconciliation without redrawing intact quests", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()
            local damaged = drawnObjectives[1]
            damaged.AlreadySpawned[1].minimapRefs[1].data = nil
            local iconCount = #damaged.AlreadySpawned[1].mapRefs

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(iconCount * 2 - 1)
        end)

        it("should not revive a removed quest whose drawing is still queued during a full reconciliation", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate()
            QuestieComms.remoteQuestLogs[QUEST_ID] = nil

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(0, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("should use a removed quest's refunded budget to draw a previously blocked quest", function()
            givenPartyQuests({[QUEST_ID] = MAX_PARTY_ICONS, [43] = 1})
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            assert.are.equal(1, #drawnObjectives)
            QuestieComms.remoteQuestLogs[QUEST_ID] = nil

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(43, drawnObjectives[2].questId)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(MAX_PARTY_ICONS * 2)
        end)

        for _, reason in ipairs({"hidden", "offline"}) do
            it("should refund a later " .. reason .. " quest before drawing additions without clearing unchanged pins", function()
                givenPartyQuests({[1] = 1, [2] = 1, [3] = 2})
                Questie.db.profile.partyIconLimit = 3
                QuestieComms.remoteQuestLogs[3].OfflineMember = QuestieComms.remoteQuestLogs[3].Partymember
                QuestieComms.remoteQuestLogs[3].Partymember = nil
                QuestiePartyObjectives:ScheduleUpdate(2)
                runPendingThreads()
                local retained = drawnObjectives[1].AlreadySpawned[1].mapRefs[1]
                QuestiePartyObjectives:ScheduleUpdate(3)
                runPendingThreads()
                if reason == "hidden" then
                    CommsVisibility.ShouldShowPartyObjective = function(_, _, questId) return questId ~= 3 end
                else
                    _G.UnitIsConnected = function(name) return name ~= "OfflineMember" end
                end

                QuestiePartyObjectives:ScheduleUpdate()
                runPendingThreads()

                assert.are.equal(3, #drawnObjectives)
                assert.are.equal(1, drawnObjectives[3].questId)
                assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
                assert.spy(QuestieFramePool.UnloadFrame).was.not_called_with(QuestieFramePool, retained)
                assert.spy(MapIconTooltip.RefreshQuest).was.called(1)
                assert.spy(MapIconTooltip.RefreshQuest).was.called_with(2)
            end)
        end

        it("should refund finished tasks in later quests before drawing additions", function()
            givenPartyQuests({[1] = 1, [2] = 1})
            Questie.db.profile.partyIconLimit = 2
            local getQuest = QuestieDB.GetQuest
            local quest = getQuest(2)
            quest.ObjectiveData[2] = {Type = "monster", Id = 101, Text = "Kill other things"}
            QuestieDB.GetQuest = function(questId) return questId == 2 and quest or getQuest(questId) end
            QuestieComms.remoteQuestLogs[2].Partymember[2] = {finished = false, type = "m", id = 101}
            QuestiePartyObjectives:ScheduleUpdate(2)
            runPendingThreads()
            QuestieComms.remoteQuestLogs[2].Partymember[1].finished = true

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.are.equal(1, drawnObjectives[3].questId)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(2)
        end)

        it("should release budget across queued chunks before starting additions", function()
            givenPartyQuests({[1] = 1, [12] = 2})
            Questie.db.profile.partyIconLimit = 2
            for questId = 2, 11 do
                QuestieComms.remoteQuestLogs[questId] = {
                    Partymember = {[1] = {finished = true, type = "m", id = 100}},
                }
            end
            QuestiePartyObjectives:ScheduleUpdate(12)
            runPendingThreads()
            CommsVisibility.ShouldShowPartyObjective = function(_, _, questId) return questId ~= 12 end
            local callbacks = {}
            _G.C_Timer.After = function(_, callback) callbacks[#callbacks + 1] = callback end

            QuestiePartyObjectives:ScheduleUpdate()
            callbacks[1]()
            callbacks[2]()
            assert.are.equal(0, #pendingThreads)
            local index = 3
            while callbacks[index] do
                local callback = callbacks[index]
                index = index + 1
                callback()
            end
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(1, drawnObjectives[2].questId)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should not redraw a quest when another member reports the same needed objectives", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestieComms.remoteQuestLogs[QUEST_ID]["Othermember"] = {[1] = {finished = false, type = "m", id = 100}}
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("keeps one set of pins as four members report progress and some finish or leave", function()
            givenPartyQuest(2)
            _G.GetNumGroupMembers = function() return 5 end
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            local players = QuestieComms.remoteQuestLogs[QUEST_ID]
            for _, name in ipairs({"Two", "Three", "Four"}) do
                players[name] = {[1] = {finished = false, type = "m", id = 100, fulfilled = 1}}
                QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
                runPendingThreads()
            end
            players.Partymember[1].finished = true
            players.Two = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(1, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()

            players.Three[1].finished = true
            players.Four[1].finished = true
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should redraw a quest whose icons were unloaded by someone else", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- QuestieMap:UnloadQuestFrames of the local player's own quest unloads every icon of the quest id
            -- and forgets the objective's spawns
            local objective = drawnObjectives[1]
            objective.AlreadySpawned[1].mapRefs[1].data = nil
            objective.AlreadySpawned = {}
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
        end)

        it("should redraw a quest when one of its icons was unloaded by someone else", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            drawnObjectives[1].AlreadySpawned[1].minimapRefs[2].data = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
        end)

        it("should redraw a quest whose objective text arrived while the group was too large", function()
            givenPartyQuestWithUnloadedText()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            local onLoaded = pendingObjectiveLoadSuccess
            _G.GetNumGroupMembers = function() return 12 end
            onLoaded({{text = "Wolf slain: 1/5", type = "monster"}})
            runPendingThreads()
            _G.GetNumGroupMembers = function() return 2 end
            pendingObjectiveLoadSuccess = nil

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)

            assert.is_not_nil(pendingObjectiveLoadSuccess)
        end)

        it("should redraw a quest whose objective text timed out while the group was too large", function()
            givenPartyQuestWithUnloadedText()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            local onFailed = pendingObjectiveLoadFailure
            _G.GetNumGroupMembers = function() return 12 end
            onFailed()
            runPendingThreads()
            _G.GetNumGroupMembers = function() return 2 end
            pendingObjectiveLoadSuccess = nil

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)

            assert.is_not_nil(pendingObjectiveLoadSuccess)
        end)

        it("should refresh open tooltips instead of redrawing when only the progress changed", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.spy(GamepadMapHover.RefreshQuest).was.not_called()
            assert.spy(MapIconTooltip.RefreshQuest).was.not_called()

            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].fulfilled = 3
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.spy(GamepadMapHover.RefreshQuest).was.called_with(QUEST_ID)
            assert.spy(MapIconTooltip.RefreshQuest).was.called_with(QUEST_ID)
            assert.is_equal(1, #drawnObjectives)
        end)

        it("should redraw a quest drawn while objectives were disabled once they are enabled", function()
            givenPartyQuest(2)
            -- QuestieQuest draws no icons while the objectives are disabled
            local populate = QuestieQuest.PopulateObjective
            QuestieQuest.PopulateObjective = function(...)
                if Questie.db.profile.enableObjectives then
                    populate(...)
                end
            end
            Questie.db.profile.enableObjectives = false
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.is_equal(0, #drawnObjectives)

            Questie.db.profile.enableObjectives = true
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].fulfilled = 3
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should draw every quest again when objectives were enabled and a full refresh was scheduled", function()
            givenPartyQuest(2)
            local populate = QuestieQuest.PopulateObjective
            QuestieQuest.PopulateObjective = function(...)
                if Questie.db.profile.enableObjectives then
                    populate(...)
                end
            end
            Questie.db.profile.enableObjectives = false
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            Questie.db.profile.enableObjectives = true
            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should redraw a quest whose objective failed to draw", function()
            givenPartyQuest(2)
            local populate = QuestieQuest.PopulateObjective
            local failing = true
            QuestieQuest.PopulateObjective = function(...)
                if failing then
                    error("broken objective")
                end
                populate(...)
            end
            allowThreadErrors = true
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.is_equal(0, #drawnObjectives)

            failing = false
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should release the icons a failing objective already drew", function()
            givenPartyQuest(2)
            local populate = QuestieQuest.PopulateObjective
            QuestieQuest.PopulateObjective = function(...)
                populate(...)
                error("broken objective")
            end
            allowThreadErrors = true

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- 2 map and 2 minimap icons were drawn before it failed
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should redraw a quest even when releasing the icons of its failed objective failed too", function()
            givenPartyQuest(2)
            local populate = QuestieQuest.PopulateObjective
            local failing = true
            QuestieQuest.PopulateObjective = function(...)
                populate(...)
                if failing then
                    error("broken objective")
                end
            end
            QuestieFramePool.UnloadFrame = function() error("broken frame") end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            pcall(runPendingThreads)
            assert.is_equal(1, #drawnObjectives)

            failing = false
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
        end)

        it("should redraw a quest whose objectives failed to be scheduled", function()
            givenPartyQuest(2)
            local load = QuestieLib.ContinueOnQuestObjectivesLoad
            local failing = true
            QuestieLib.ContinueOnQuestObjectivesLoad = function(...)
                if failing then
                    error("broken load")
                end
                load(...)
            end
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.is_equal(0, #drawnObjectives)

            failing = false
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should redraw a quest whose loaded objective text failed to be used", function()
            givenPartyQuestWithUnloadedText()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            local onLoaded = pendingObjectiveLoadSuccess
            local getFullText = QuestieLib.GetFullObjectiveText
            QuestieLib.GetFullObjectiveText = function() error("broken text") end
            assert.has_error(function() onLoaded({{text = "Wolf slain: 1/5", type = "monster"}}) end)
            QuestieLib.GetFullObjectiveText = getFullText
            pendingObjectiveLoadSuccess = nil

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)

            assert.is_not_nil(pendingObjectiveLoadSuccess)
        end)

        it("should unload only the finished objective without redrawing the quest", function()
            givenPartyQuest(2)
            givenSecondObjective()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.is_equal(2, #drawnObjectives)

            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[2].finished = true
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            assert.is_equal(2, #drawnObjectives)
        end)

        it("should redraw a quest when an objective's target changed", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].id = 101
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            assert.is_equal(2, #drawnObjectives)
            local redrawn = drawnObjectives[2].AlreadySpawned[1]
            assert.is_equal(2, #redrawn.mapRefs)
            assert.is_equal(2, #redrawn.minimapRefs)
        end)

        it("should clear a quest's icons when the local player accepted it", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = false}}}}
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            -- The local quest draws the objective itself now
            assert.is_equal(1, #drawnObjectives)
        end)

        it("should clear a quest's icons when its only member went offline", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            _G.UnitIsConnected = function() return false end
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should automatically retry a budget-refused quest after another quest's targeted removal", function()
            local otherQuest = QUEST_ID + 1
            givenPartyQuests({[QUEST_ID] = MAX_PARTY_ICONS, [otherQuest] = 2})
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(otherQuest)
            runPendingThreads()

            QuestieComms.remoteQuestLogs[QUEST_ID] = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
            assert.is_equal(otherQuest, drawnObjectives[2].questId)
        end)

        it("keeps a rejected objective blocked during progress and retries after capacity is released", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 2})
            _G.GetNumGroupMembers = function() return 5 end
            Questie.db.profile.partyIconLimit = 3
            QuestieComms.remoteQuestLogs[43].Othermember = {
                [1] = {finished = false, type = "m", id = 100, fulfilled = 2},
            }
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(2)

            QuestieComms.remoteQuestLogs[43].Partymember[1].fulfilled = 3
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            QuestieComms.remoteQuestLogs[43].Othermember[1].fulfilled = 3
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            assert.are.equal(2, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(2)

            QuestieComms.remoteQuestLogs[QUEST_ID] = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.are.equal(43, drawnObjectives[3].questId)
            assert.are.equal(2, #drawnObjectives[3].AlreadySpawned[1].mapRefs)
            assert.spy(QuestieMap.RegisterHudQuestIcon).was.called(4)
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should retry a blocked quest after a targeted finished-task refund without redrawing the intact task", function()
            givenPartyQuests({[QUEST_ID] = 1, [43] = 1})
            Questie.db.profile.partyIconLimit = 2
            givenSecondObjective()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            local retained = drawnObjectives[2].AlreadySpawned[1].mapRefs[1]
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()

            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].finished = true
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.are.equal(43, drawnObjectives[3].questId)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(2)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called_with(QuestieFramePool, retained)
        end)

        it("should not retry a blocked quest against a holder's temporary redraw refund", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()

            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(QUEST_ID, drawnObjectives[2].questId)
            assert.are.equal(0, #pendingThreads)
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should retry blocked quests after a replacement draw finishes with fewer icons", function()
            local spec = {[QUEST_ID] = 2, [43] = 1}
            givenPartyQuests(spec)
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()

            spec[QUEST_ID] = 1
            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            runPendingThreads()

            assert.are.equal(3, #drawnObjectives)
            assert.are.equal(43, drawnObjectives[3].questId)
            assert.are.equal(0, #pendingThreads)
        end)

        it("should not lend a later quest's temporary redraw budget to an earlier blocked quest", function()
            givenPartyQuests({[1] = 1, [2] = 2})
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(2)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(1)
            runPendingThreads()
            givenFinishedObjective(2)

            QuestiePartyObjectives:ScheduleUpdate()
            runPendingThreads()
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(2, drawnObjectives[2].questId)
            assert.are.equal(0, #pendingThreads)
            QuestieFramePool.UnloadFrame = spy.new(function() end)
            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(4)
        end)

        it("should retry blocked quests if a replacement is removed before its asynchronous draw finishes", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            local load = QuestieLib.ContinueOnQuestObjectivesLoad
            local onLoaded
            QuestieLib.ContinueOnQuestObjectivesLoad = function(questId, onSuccess, onFailure)
                if questId == QUEST_ID then
                    onLoaded = onSuccess
                else
                    load(questId, onSuccess, onFailure)
                end
            end
            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            assert.is_not_nil(onLoaded)

            QuestieComms.remoteQuestLogs[QUEST_ID] = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            onLoaded({})
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(43, drawnObjectives[2].questId)
            assert.are.equal(0, #pendingThreads)
        end)

        it("should forget budget refusals when all party icons are cleared", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            QuestiePartyObjectives:Clear()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestieComms.remoteQuestLogs[QUEST_ID] = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(0, #pendingThreads)
        end)

        it("should process a budget retry even when the refunding quest's redraw raises an error", function()
            givenPartyQuests({[QUEST_ID] = 2, [43] = 1})
            Questie.db.profile.partyIconLimit = 2
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            local load = QuestieLib.ContinueOnQuestObjectivesLoad
            QuestieLib.ContinueOnQuestObjectivesLoad = function(questId, ...)
                if questId == QUEST_ID then
                    error("broken load")
                end
                load(questId, ...)
            end
            givenFinishedObjective(QUEST_ID)

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(43, drawnObjectives[2].questId)
            assert.are.equal(0, #pendingThreads)
        end)

        it("does not redraw a quest with a rejected objective on an unchanged update", function()
            givenPartyQuest(MAX_PARTY_ICONS)
            givenSecondObjective()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(MAX_PARTY_ICONS * 2)
        end)

        it("should redraw a quest whose objective text failed to load", function()
            givenPartyQuestWithUnloadedText()
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            pendingObjectiveLoadFailure()
            runPendingThreads()
            pendingObjectiveLoadSuccess = nil

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            assert.is_not_nil(pendingObjectiveLoadSuccess)
            pendingObjectiveLoadSuccess({{text = "Wolf slain: 1/5", type = "monster"}})
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
            assert.is_equal("Wolf slain", drawnObjectives[2].Description)
        end)

        it("should redraw a quest whose draw was dropped while the group was too large", function()
            givenPartyQuest(2)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            _G.GetNumGroupMembers = function() return 12 end
            runPendingThreads()
            _G.GetNumGroupMembers = function() return 2 end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)
    end)

    describe("quests the local player also has", function()
        it("waits for completion cleanup before handing the local quest's objectives to the party", function()
            givenPartyQuests({[QUEST_ID] = 1, [43] = 1})
            local quest, otherQuest = QuestieDB.GetQuest(QUEST_ID), QuestieDB.GetQuest(43)
            QuestieDB.GetQuest = function(questId) return questId == QUEST_ID and quest or otherQuest end
            QuestiePartyObjectives:ScheduleUpdate(43)
            runPendingThreads()
            local retainedFrame = drawnObjectives[1].AlreadySpawned[1].mapRefs[1]
            quest.finisherUnloadPending = {}
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = 1, objectives = {{finished = true}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.are.equal(1, #drawnObjectives)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()

            -- The completion callback releases this token and requests only this quest's handoff.
            quest.finisherUnloadPending = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(QUEST_ID, drawnObjectives[2].questId)
            assert.is_true(drawnObjectives[2].IsPartyObjective)
            assert.are.equal(1, #drawnObjectives[2].AlreadySpawned[1].mapRefs)
            assert.are.equal(1, #drawnObjectives[2].AlreadySpawned[1].minimapRefs)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called_with(QuestieFramePool, retainedFrame)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.are.equal(2, #drawnObjectives)
        end)

        it("drops a queued party draw when completion cleanup starts before it runs", function()
            givenPartyQuest(1)
            local quest = QuestieDB.GetQuest(QUEST_ID)
            QuestieDB.GetQuest = function() return quest end
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = 1, objectives = {{finished = true}}}}
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            quest.finisherUnloadPending = {}

            runPendingThreads()
            assert.are.equal(0, #drawnObjectives)
            quest.finisherUnloadPending = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.are.equal(1, #drawnObjectives)
        end)

        it("releases an in-progress party draw if completion cleanup starts before its pins are adopted", function()
            givenPartyQuest(1)
            QuestieFramePool.UnloadFrame = spy.new(function(_, frame) frame.data = nil end)
            local quest = QuestieDB.GetQuest(QUEST_ID)
            QuestieDB.GetQuest = function() return quest end
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = 1, objectives = {{finished = true}}}}
            local populate = QuestieQuest.PopulateObjective
            QuestieQuest.PopulateObjective = function(...)
                populate(...)
                quest.finisherUnloadPending = {}
            end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(2)
            assert.is_nil(drawnObjectives[1].AlreadySpawned[1].mapRefs[1].data)
            assert.is_nil(drawnObjectives[1].AlreadySpawned[1].minimapRefs[1].data)

            QuestieQuest.PopulateObjective = populate
            quest.finisherUnloadPending = nil
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.are.equal(2, #drawnObjectives)
            assert.are.equal(1, #drawnObjectives[2].AlreadySpawned[1].mapRefs)
            assert.are.equal(1, #drawnObjectives[2].AlreadySpawned[1].minimapRefs)
        end)

        it("should draw a party member's objective the local player already finished", function()
            givenPartyQuest(2)
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = true}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should not draw a party member's objective the local player still needs", function()
            givenPartyQuest(2)
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(0, #drawnObjectives)
        end)

        it("should draw a party member's objective the local quest has no objective for", function()
            givenPartyQuest(2)
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[2] = {finished = false, type = "m", id = 101}
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {
                        [1] = {Type = "monster", Id = 100, Text = "Kill things"},
                        [2] = {Type = "monster", Id = 101, Text = "Kill other things"},
                    },
                    Objectives = {[1] = {Id = 100}},
                    SpecialObjectives = {},
                }
            end
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
            assert.is_equal(2, drawnObjectives[1].Index)
        end)

        it("should draw a party member's objective the local quest has a row for but no objective data", function()
            givenPartyQuest(2)
            -- The log lists the objective, but the database does not map it, so the local quest draws nothing for it
            local quest = QuestieDB.GetQuest(QUEST_ID)
            quest.Objectives = {}
            QuestieDB.GetQuest = function() return quest end
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should not draw the special objectives of a sequenced quest whose visible objectives are finished", function()
            givenPartyQuest(2)
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                    Objectives = {[1] = {Id = 100}},
                    SpecialObjectives = {
                        {Id = 300, Type = "object", Description = "Look around", spawnList = {}},
                    },
                }
            end
            -- The next stage shows up with more objectives, which the local quest draws including its specials
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = 0, objectives = {{finished = true}}}}
            local originalIsQuestSequenced = _G.IsQuestSequenced
            _G.IsQuestSequenced = function() return true end

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            _G.IsQuestSequenced = originalIsQuestSequenced

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should draw a special objective linked to an objective the local player finished", function()
            givenPartyQuest(2)
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                    SpecialObjectives = {
                        {Id = 200, Type = "object", Description = "Use the thing", spawnList = {}, RealObjectiveIndex = 1},
                        {Id = 300, Type = "object", Description = "Look around", spawnList = {}},
                    },
                }
            end
            -- The local quest still draws the unlinked special objective itself
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = true}, {finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
            assert.is_equal(1, drawnObjectives[1].Index)
            assert.is_equal(65, drawnObjectives[2].Index)
        end)

        it("should not draw a special objective linked to an objective the local player still needs", function()
            givenPartyQuest(2)
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                    Objectives = {[1] = {Id = 100}},
                    SpecialObjectives = {
                        {Id = 200, Type = "object", Description = "Use the thing", spawnList = {}, RealObjectiveIndex = 1},
                    },
                }
            end
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {{finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(0, #drawnObjectives)
        end)

        it("should draw the party's objectives once the local player's quest is complete", function()
            givenPartyQuest(2)
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = 1, objectives = {}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should draw a party member's objective after the local player finished it", function()
            givenPartyQuest(2)
            local localObjective = {finished = false}
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {objectives = {localObjective}}}
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            localObjective.finished = true
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should draw the party's objectives when the local player's quest failed", function()
            givenPartyQuest(2)
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = -1, objectives = {{finished = false}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
        end)

        it("should draw special objectives once all of the local player's objectives are finished", function()
            givenPartyQuest(2)
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                    SpecialObjectives = {
                        {Id = 200, Type = "object", Description = "Use the thing", spawnList = {}},
                    },
                }
            end
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = {isComplete = 0, objectives = {{finished = true}}}}

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(2, #drawnObjectives)
        end)

        it("should draw special objectives only once the local player's quest is complete", function()
            givenPartyQuest(2)
            QuestieDB.GetQuest = function()
                return {
                    Id = QUEST_ID,
                    Color = {1, 1, 1},
                    ObjectiveData = {[1] = {Type = "monster", Id = 100, Text = "Kill things"}},
                    SpecialObjectives = {
                        {Id = 200, Type = "object", Description = "Use the thing", spawnList = {}},
                    },
                }
            end
            local localEntry = {objectives = {{finished = true}, {finished = false}}}
            QuestLogCache.questLog_DO_NOT_MODIFY = {[QUEST_ID] = localEntry}
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            assert.is_equal(1, #drawnObjectives)

            localEntry.isComplete = 1
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(3, #drawnObjectives)
        end)
    end)

    describe("unloading", function()
        local pendingTimers

        local function deferTimers()
            pendingTimers = {}
            _G.C_Timer = {After = function(_, callback) pendingTimers[#pendingTimers + 1] = callback end}
        end

        local function runNextFrame()
            local queued = pendingTimers
            pendingTimers = {}
            for _, callback in ipairs(queued) do
                callback()
            end
        end

        it("should unload the icons of a cleared group over several frames", function()
            givenPartyQuest(60)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            deferTimers()

            QuestiePartyObjectives:Clear()
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()

            runNextFrame()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(50)

            runNextFrame()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(100)

            runNextFrame()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(120)
            assert.is_equal(0, #pendingTimers)
        end)

        it("should unload the icons of a redrawn quest over several frames", function()
            givenPartyQuest(60)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            deferTimers()

            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            -- The update's debounce timer
            runNextFrame()
            runNextFrame()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(50)

            runNextFrame()
            runNextFrame()
            assert.spy(QuestieFramePool.UnloadFrame).was.called(120)
        end)

        it("should not unload an icon that was reused before its turn", function()
            givenPartyQuest(60)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            deferTimers()

            QuestiePartyObjectives:Clear()
            drawnObjectives[1].AlreadySpawned[1].minimapRefs[60].data = {someoneElse = true}
            runNextFrame()
            runNextFrame()
            runNextFrame()

            assert.spy(QuestieFramePool.UnloadFrame).was.called(119)
        end)

        it("should drop the finished queue even when its last icon failed to unload", function()
            givenPartyQuest(1)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            deferTimers()
            local lastIcon = drawnObjectives[1].AlreadySpawned[1].minimapRefs[1]
            local watcher = setmetatable({lastIcon}, {__mode = "v"})
            QuestieFramePool.UnloadFrame = function(_, icon)
                if icon == lastIcon then
                    error("broken frame")
                end
            end

            QuestiePartyObjectives:Clear()
            runNextFrame()
            lastIcon = nil
            drawnObjectives = {}
            QuestieMap.RegisterHudQuestIcon = function() end
            collectgarbage()
            collectgarbage()

            assert.is_nil(watcher[1])
        end)

        it("should keep unloading the remaining icons after one failed", function()
            givenPartyQuest(60)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()
            deferTimers()
            local failingIcon = drawnObjectives[1].AlreadySpawned[1].mapRefs[1]
            local unloaded = 0
            QuestieFramePool.UnloadFrame = function(_, icon)
                if icon == failingIcon then
                    error("broken frame")
                end
                unloaded = unloaded + 1
            end

            QuestiePartyObjectives:Clear()
            runNextFrame()
            runNextFrame()
            runNextFrame()
            runNextFrame()

            assert.is_equal(119, unloaded)
        end)
    end)

    describe("API objective text", function()
        it("should preserve native wording and a counter-free fallback description", function()
            givenPartyQuestWithUnloadedText()

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            pendingObjectiveLoadSuccess({{text = "Wolf slain: 1/1", type = "monster"}})
            runPendingThreads()

            assert.equals("Wolf slain", drawnObjectives[1].Description)
            assert.equals("Wolf slain: 1/1", drawnObjectives[1].NativeText)
        end)

        it("should use API wording for matching types and request current wording on redraw", function()
            givenPartyQuestWithUnloadedText()

            -- First draw: cache empty -> ContinueOnQuestObjectivesLoad called
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- Load callback hasn't been invoked yet; no objectives drawn yet
            assert.is_equal(0, #drawnObjectives)
            assert.is_not_nil(pendingObjectiveLoadSuccess)

            -- Simulate the async load resolving with API objectives
            pendingObjectiveLoadSuccess({
                [1] = {text = "Fallen Sky Ridge Revitalized: 0/1", type = "monster"},
            })
            runPendingThreads()

            -- Now the quest should be drawn with the API text as Description (counter stripped)
            assert.is_equal(1, #drawnObjectives)
            assert.is_equal("Fallen Sky Ridge Revitalized", drawnObjectives[1].Description)
            assert.equals("Fallen Sky Ridge Revitalized: 0/1", drawnObjectives[1].NativeText)
            assert.equals("monster", drawnObjectives[1].Type)
            assert.equals(100, drawnObjectives[1].Id)

            -- The fetcher owns readiness. A ready result on redraw must not be hidden by a second cache.
            QuestieLib.ContinueOnQuestObjectivesLoad = function(_, onSuccess)
                onSuccess({{text = "Protect the ritual: 0/1", type = "monster"}})
            end
            drawnObjectives = {}
            givenFinishedObjective(QUEST_ID)
            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_equal(1, #drawnObjectives)
            assert.is_equal("Protect the ritual", drawnObjectives[1].Description)
            assert.equals("Protect the ritual: 0/1", drawnObjectives[1].NativeText)
            -- Spawn list should be reused on second draw
            assert.same({false, true}, spawnListPrefilled)
        end)

        it("should still use API wording when DB and comms types differ", function()
            givenPartyQuestWithUnloadedText()
            QuestieComms.remoteQuestLogs[QUEST_ID].Partymember[1].type = "o"

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            -- Before the load callback runs, nothing should be drawn
            assert.is_equal(0, #drawnObjectives)
            assert.is_not_nil(pendingObjectiveLoadSuccess)

            -- Now invoke the callback
            pendingObjectiveLoadSuccess({
                [1] = {text = "Loaded from API: 0/3", type = "monster"},
            })
            runPendingThreads()

            -- After callback, the quest is drawn
            assert.is_equal(1, #drawnObjectives)
            assert.is_equal("Loaded from API", drawnObjectives[1].Description)
        end)

        it("should not redraw if quest was cleared before load callback", function()
            givenPartyQuestWithUnloadedText()

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_not_nil(pendingObjectiveLoadSuccess)

            -- Clear the quest before the load resolves
            QuestiePartyObjectives:Clear()
            -- Reset the spy to track only new calls
            QuestieFramePool.UnloadFrame = spy.new(function() end)

            -- Now invoke the callback - it should detect staleness and bail out
            pendingObjectiveLoadSuccess({
                [1] = {text = "Should not be used", type = "monster"},
            })
            runPendingThreads()

            -- No new frames should have been created/adopted
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
            -- drawnObjectives should still be empty (the old ones were cleared)
            assert.is_equal(0, #drawnObjectives)
        end)

        it("should use database wording when objective text loading times out", function()
            givenPartyQuestWithUnloadedText()

            QuestiePartyObjectives:ScheduleUpdate(QUEST_ID)
            runPendingThreads()

            assert.is_not_nil(pendingObjectiveLoadSuccess)
            assert.is_not_nil(pendingObjectiveLoadFailure)

            -- Simulate the load timing out by invoking onFailure
            pendingObjectiveLoadFailure()
            runPendingThreads()

            -- Should draw with default text (from DB, since no API text available)
            assert.is_equal(1, #drawnObjectives)
            assert.is_equal("Kill things", drawnObjectives[1].Description)
            assert.is_nil(drawnObjectives[1].NativeText)
        end)

    end)
end)
