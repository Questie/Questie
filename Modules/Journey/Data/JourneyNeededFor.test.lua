dofile("setupTests.lua")

describe("JourneyNeededFor", function()
    ---@type JourneyNeededFor
    local JourneyNeededFor
    ---@type table<QuestId, table>
    local quests
    ---@type table<ItemId, table>
    local items
    local function NoYield() end
    local wasForever, corrections

    before_each(function()
        wasForever = Questie.IsForever
        Questie.IsForever = false
        dofile("Modules/Libs/QuestieLib.lua")
        quests, items = {}, {}
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.QuestPointers = quests
        QuestieDB.QueryQuestSingle = function(questId, field) return quests[questId][field] end
        QuestieDB.GetNextQuestInChain = function(questId) return quests[questId].nextQuestInChain end
        QuestieDB.QueryItemSingle = function(itemId, field) return items[itemId] and items[itemId][field] end
        corrections = QuestieLoader:ImportModule("QuestieCorrections")
        corrections.questItemBlacklist, corrections.hiddenQuests, corrections.phaseHiddenQuests = {}, {}, {}
        corrections.questReplacements = {}

        dofile("Modules/Journey/Data/JourneyNeededFor.lua")
        JourneyNeededFor = QuestieLoader:ImportModule("JourneyNeededFor")
    end)

    after_each(function() Questie.IsForever = wasForever end)

    ---The order is up to Lua
    ---@param ids number[]
    ---@return number[]
    local function Sorted(ids)
        table.sort(ids)
        return ids
    end

    -- objectives: {creatures, objects, items, reputation, kill credits, spells}. One of the first three is {id, text}, a kill
    -- credit {{creatures}, base creature, text}.
    describe("GetQuestIds", function()
        it("should be the quests that need an item as an objective, or otherwise to be done", function()
            quests[102] = {objectives = {nil, nil, {{725}, {726, "Gnoll Collar"}}}}
            quests[103] = {objectives = {{{299, "Young Wolf"}}}, requiredSourceItems = {725}}
            quests[104] = {objectives = {nil, nil, {{727}}}}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({102, 103}, Sorted(JourneyNeededFor.GetQuestIds("item", 725)))
            assert.are_same({102}, JourneyNeededFor.GetQuestIds("item", 726))
        end)

        it("should be the quests that need an NPC or an object, also for kill credit", function()
            quests[102] = {objectives = {{{299}}, {{55, "Examine the body"}}}}
            quests[103] = {objectives = {nil, nil, nil, nil, {{{300, 301}, 302, "Gnolls slain"}}}}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({102}, JourneyNeededFor.GetQuestIds("npc", 299))
            assert.are_same({102}, JourneyNeededFor.GetQuestIds("object", 55))
            assert.are_same({103}, JourneyNeededFor.GetQuestIds("npc", 301))
            assert.are_same({103}, JourneyNeededFor.GetQuestIds("npc", 302))
            assert.are_same({}, JourneyNeededFor.GetQuestIds("npc", 55))
        end)

        -- {spell, text, the item it is cast with}
        it("should be the quests that need an item to cast a spell", function()
            quests[102] = {objectives = {nil, nil, nil, nil, nil, {{410121, nil, 206168}, {410122}}}}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({102}, JourneyNeededFor.GetQuestIds("item", 206168))
        end)

        -- Like the Taming Rod of Taming the Beast, which QuestieDB only knows as the item the quest gives
        it("should be the quests that give the item they need", function()
            quests[6084] = {objectives = {}, sourceItemId = 15913}
            quests[102] = {objectives = {}, sourceItemId = 0}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({6084}, JourneyNeededFor.GetQuestIds("item", 15913))
            assert.are_same({}, JourneyNeededFor.GetQuestIds("item", 0))
        end)

        -- QuestieDB names the item that starts a quest as the item the quest gives as well. Like Arena Master, which starts
        -- the quest of that name, and which Arena Grandmaster needs.
        it("should not be the quest that an item starts, unless the quest needs it otherwise", function()
            quests[7810] = {objectives = {}, startedBy = {nil, nil, {18706}}, sourceItemId = 18706}
            quests[635] = {objectives = {}, startedBy = {nil, nil, {4614}}, sourceItemId = 4614}
            quests[7838] = {objectives = {nil, nil, {{18706}}}}
            items[18706], items[4614] = {npcDrops = {10}}, {npcDrops = {11}}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({7838}, JourneyNeededFor.GetQuestIds("item", 18706))
            assert.are_same({}, JourneyNeededFor.GetQuestIds("item", 4614))
            assert.are_same({18706}, JourneyNeededFor.GetQuestItemIds("npc", 10))
            assert.are_same({}, JourneyNeededFor.GetQuestItemIds("npc", 11))
        end)

        it("should name a quest once that needs an item both as an objective and otherwise", function()
            quests[102] = {objectives = {nil, nil, {{725}}}, requiredSourceItems = {725}, sourceItemId = 725}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({102}, JourneyNeededFor.GetQuestIds("item", 725))
        end)

        it("should add the quests QuestieDB relates to an item, once", function()
            quests[102] = {objectives = {nil, nil, {{725}}}}
            items[725] = {relatedQuests = {102, 116}}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({102, 116}, Sorted(JourneyNeededFor.GetQuestIds("item", 725)))
        end)

        it("should be none for what no quest needs", function()
            quests[102] = {objectives = {nil, nil, {{726}}}}

            JourneyNeededFor.Build(NoYield)

            assert.are_same({}, JourneyNeededFor.GetQuestIds("item", 725))
        end)

    end)

    describe("GetQuestItemIds", function()
        it("should be the items quests need that an NPC drops or an object contains", function()
            quests[102] = {objectives = {nil, nil, {{725}}}}
            quests[103] = {requiredSourceItems = {726}}
            items[725] = {npcDrops = {299, 300}, objectDrops = {55}}
            items[726] = {npcDrops = {300}}
            items[727] = {npcDrops = {300}} -- That no quest needs

            JourneyNeededFor.Build(NoYield)

            assert.are_same({725}, JourneyNeededFor.GetQuestItemIds("npc", 299))
            assert.are_same({725, 726}, Sorted(JourneyNeededFor.GetQuestItemIds("npc", 300)))
            assert.are_same({725}, JourneyNeededFor.GetQuestItemIds("object", 55))
        end)

        -- Like cloth, which every humanoid drops
        it("should leave out the items that have too many sources", function()
            quests[102] = {objectives = {nil, nil, {{2589}}}}
            items[2589] = {npcDrops = {299}}
            QuestieLoader:ImportModule("QuestieCorrections").questItemBlacklist[2589] = true

            JourneyNeededFor.Build(NoYield)

            assert.are_same({}, JourneyNeededFor.GetQuestItemIds("npc", 299))
            assert.are_same({102}, JourneyNeededFor.GetQuestIds("item", 2589))
        end)

    end)

    describe("GetDependentQuestIds", function()
        it("indexes the current rows and resolves legacy prerequisite IDs on Forever", function()
            Questie.IsForever = true
            corrections.hiddenQuests[8938] = true
            quests[8938] = {preQuestSingle = {1}, name = "Una compensación justa", objectives = {[3] = {{16680}, {16676}}}}
            quests[84172] = {preQuestSingle = {1}, name = "Just Compensation", objectives = {[3] = {{16680}, {16676}}}}
            quests[8930] = {preQuestGroup = {-8938}}
            JourneyNeededFor.BuildChains(NoYield)

            assert.are_same({8930}, JourneyNeededFor.GetDependentQuestIds(84172))
            assert.are_same({}, JourneyNeededFor.GetDependentQuestIds(8938))
            assert.are_same({84172}, JourneyNeededFor.GetDependentQuestIds(1))
        end)

        it("requires one matching step and excludes permanent, phase and map visibility false positives", function()
            Questie.IsForever = true
            local function Step()
                return {
                    nextQuestInChain = 99, requiredClasses = 4, requiredRaces = 2, zoneOrSort = 12,
                    requiredSkill = {202, 100}, requiredLevel = 10, requiredMinRep = {1, 3000}, objectives = {{{34}}},
                }
            end
            quests[99], quests[10], quests[11] = {}, Step(), Step()
            corrections.hiddenQuests[10] = true
            for _, key in ipairs({"requiredClasses", "requiredRaces", "requiredSkill", "requiredLevel", "requiredMinRep", "zoneOrSort", "objectives", "nextQuestInChain"}) do
                quests[11] = Step()
                quests[11][key] = nil
                JourneyNeededFor.BuildChains(NoYield)
                assert.are.equal(10, JourneyNeededFor.ResolveQuestId(10), key)
            end
            quests[10].objectives, quests[11].objectives = {{}}, {{}}
            quests[11].nextQuestInChain = 99
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.equal(10, JourneyNeededFor.ResolveQuestId(10))
            quests[10], quests[11], quests[12] = Step(), Step(), Step()
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.equal(10, JourneyNeededFor.ResolveQuestId(10))
            corrections.hiddenQuests[12] = true
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.equal(11, JourneyNeededFor.ResolveQuestId(10))
            corrections.phaseHiddenQuests[10] = true
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.equal(10, JourneyNeededFor.ResolveQuestId(10))
            corrections.phaseHiddenQuests[10], corrections.hiddenQuests[10] = nil, "HIDE_ON_MAP"
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.equal(10, JourneyNeededFor.ResolveQuestId(10))
        end)

        it("uses explicit rewrites only when their destination exists and treats it as authoritative", function()
            Questie.IsForever = true
            corrections.questReplacements = {[20] = 40, [21] = 40, [22] = 41}
            quests[20], quests[21], quests[40] = {preQuestSingle = {1}}, {}, {}
            -- A missing destination must not silently redirect to a similar quest.
            corrections.hiddenQuests[22] = true
            quests[22] = {nextQuestInChain = 42, objectives = {{{34}}}}
            quests[23] = {nextQuestInChain = 42, objectives = {{{34}}}}
            quests[42] = {preQuestSingle = {20, 21}, parentQuest = 20, breadcrumbs = {21}}
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.same({}, JourneyNeededFor.GetDependentQuestIds(1))
            assert.are.same({42}, JourneyNeededFor.GetDependentQuestIds(40))
            assert.are.same({40}, JourneyNeededFor.GetQuestHierarchyIds(42, "parent"))
            assert.are.same({40}, JourneyNeededFor.GetBreadcrumbInputs(42))
            assert.are.equal(22, JourneyNeededFor.ResolveQuestId(22))
            Questie.IsForever = false
            JourneyNeededFor.BuildChains(NoYield)
            assert.are.equal(20, JourneyNeededFor.ResolveQuestId(20))
        end)

        it("indexes both prerequisite fields, including exact IDs and possible group substitutions", function()
            quests[10], quests[11] = {exclusiveTo = {11}}, {exclusiveTo = {10}}
            quests[100] = {preQuestGroup = {10}, preQuestSingle = {10}}
            quests[101] = {preQuestGroup = {-10}}

            JourneyNeededFor.BuildChains(NoYield)

            assert.are_same({100, 101}, JourneyNeededFor.GetDependentQuestIds(10))
            assert.are_same({100}, JourneyNeededFor.GetDependentQuestIds(11))
            assert.are_same({}, JourneyNeededFor.GetDependentQuestIds(101))
        end)

        it("opens from the tracker without reading objectives and reuses the chain index when Journey opens", function()
            quests[10] = {}
            quests[100] = {preQuestSingle = {10}, objectives = {{{299}}}}
            local db = QuestieLoader:ImportModule("QuestieDB")
            local read = spy.on(db, "QueryQuestSingle")
            local jobs = {}
            QuestieLoader:ImportModule("JourneyThread").StartInBackground = function(_, job) table.insert(jobs, job) end
            local ready = spy.new(NoYield)
            JourneyNeededFor.WhenChainsBuilt(ready)
            JourneyNeededFor.WhenChainsBuilt(ready)
            assert.are.equal(1, #jobs)
            jobs[1](NoYield)
            assert.spy(ready).was.called(2)
            assert.are.same({100}, JourneyNeededFor.GetDependentQuestIds(10))
            assert.spy(read).was_not.called_with(100, "objectives")
            assert.are.equal(1, #jobs)

            JourneyNeededFor.Start(NoYield)
            assert.are.equal(2, #jobs)
            jobs[2](NoYield)
            assert.are.same({100}, JourneyNeededFor.GetQuestIds("npc", 299))
            assert.are.equal(2, #jobs)
        end)

        it("notifies a diagram opened before the index is ready", function()
            local work
            QuestieLoader:ImportModule("JourneyThread").StartInBackground = function(_, job) work = job end
            quests[10], quests[100] = {}, {preQuestSingle = {10}}
            local found
            JourneyNeededFor.Start(NoYield)
            JourneyNeededFor.WhenChainsBuilt(function() found = JourneyNeededFor.GetDependentQuestIds(10) end)

            assert.is_nil(found)
            work(NoYield)
            assert.are_same({100}, found)
            local ready = spy.new(NoYield)
            JourneyNeededFor.WhenChainsBuilt(ready)
            assert.spy(ready).was.called_with()
        end)
    end)

    describe("GetQuestHierarchyIds", function()
        it("indexes both directions from either field and deduplicates reciprocal declarations", function()
            quests[10] = {childQuests = {11, 12}}
            quests[11] = {parentQuest = 10}
            quests[12] = {}
            quests[13] = {parentQuest = 10}
            quests[14] = {parentQuest = 0}

            JourneyNeededFor.BuildChains(NoYield)

            assert.are_same({11, 12, 13}, JourneyNeededFor.GetQuestHierarchyIds(10, "child"))
            for _, id in ipairs({11, 12, 13}) do
                assert.are_same({10}, JourneyNeededFor.GetQuestHierarchyIds(id, "parent"))
            end
            assert.are_same({}, JourneyNeededFor.GetQuestHierarchyIds(14, "parent"))
        end)
    end)

    -- The first time the Journey is opened
    describe("Start", function()
        it("reports failed refreshes without skipping later diagram requests", function()
            local work, reported, notified = nil, {}, 0
            QuestieLoader:ImportModule("JourneyThread").StartInBackground = function(_, job) work = job end
            local original = CallErrorHandler
            _G.CallErrorHandler = function(message) table.insert(reported, message) end
            JourneyNeededFor.WhenChainsBuilt(function() error("details", 0) end)
            JourneyNeededFor.WhenChainsBuilt(function() error("diagram", 0) end)
            JourneyNeededFor.WhenChainsBuilt(function() notified = notified + 1 end)

            work(NoYield)
            _G.CallErrorHandler = original
            assert.are_same({"details", "diagram"}, reported)
            assert.are.equal(1, notified)
        end)

        it("should build it in a thread the first time, and say so once it is built", function()
            local threads, knownWhenSaid = {}, {}
            QuestieLoader:ImportModule("JourneyThread").StartInBackground = function(_, work) table.insert(threads, work) end
            quests[102] = {objectives = {nil, nil, {{725}}}}
            local function OnBuilt() table.insert(knownWhenSaid, JourneyNeededFor.GetQuestIds("item", 725)) end

            JourneyNeededFor.Start(OnBuilt)
            JourneyNeededFor.Start(OnBuilt)
            assert.are.equal(1, #threads)
            assert.are_same({}, JourneyNeededFor.GetQuestIds("item", 725))

            threads[1](NoYield)
            assert.are.equal(2, #threads)
            assert.are.same({}, knownWhenSaid)
            threads[2](NoYield)

            assert.are_same({{102}}, knownWhenSaid)
        end)
    end)

    describe("Build", function()
        -- Otherwise it would hold up the frame it is in for all of the time it takes
        it("should yield while it goes through the quests, and only give what it found once it is done", function()
            quests[102] = {objectives = {nil, nil, {{725}}}}
            quests[103] = {objectives = {nil, nil, {{725}}}}
            local thread = coroutine.create(JourneyNeededFor.Build)

            assert.is_true(coroutine.resume(thread, coroutine.yield))
            assert.are.equal("suspended", coroutine.status(thread))
            assert.are_same({}, JourneyNeededFor.GetQuestIds("item", 725))
            while coroutine.status(thread) ~= "dead" do assert(coroutine.resume(thread)) end

            assert.are_same({102, 103}, Sorted(JourneyNeededFor.GetQuestIds("item", 725)))
        end)

        -- The pages leave it out until then, and are shown again once it is built
        it("should know of nothing before it is built, but what QuestieDB relates to an item", function()
            quests[102] = {objectives = {nil, nil, {{725}}, nil, nil}}
            items[725] = {relatedQuests = {116}}

            assert.are_same({116}, JourneyNeededFor.GetQuestIds("item", 725))
            assert.are_same({}, JourneyNeededFor.GetQuestIds("npc", 299))
            assert.are_same({}, JourneyNeededFor.GetQuestItemIds("npc", 299))
        end)
    end)
end)
