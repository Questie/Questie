dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")
local ALLIANCE, HORDE = 4294967373, 8589934770

describe("JourneyChainDiagram", function()
    local diagram, fields, db, hidden, neededFor, player, inCombat
    local wasForever, wasDebug

    before_each(function()
        wasForever = Questie.IsForever
        wasDebug = Questie.db.profile.debugEnabled
        Questie.db.profile.debugEnabled = false
        Questie.IsForever = false
        _G.C_CharacterCreation = nil
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Modules/Libs/QuestieLib.lua")
        dofile("Database/Constants.lua")
        fields, hidden = {}, {}
        Questie.db.char.complete = {}
        db = QuestieLoader:ImportModule("QuestieDB")
        db.QuestPointers = fields
        db.raceKeys = {ALL_ALLIANCE = ALLIANCE, ALL_HORDE = HORDE}
        db.classKeys = {ALL_CLASSES = 1503}
        db.QueryQuestSingle = function(id, key) return fields[id] and fields[id][key] end
        db.GetNextQuestInChain = function(id) return db.QueryQuestSingle(id, "nextQuestInChain") end
        QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = hidden
        QuestieLoader:ImportModule("QuestieCorrections").phaseHiddenQuests = {}
        local journeyThread = QuestieLoader:ImportModule("JourneyThread")
        journeyThread.StartInBackground = function(_, work) work(function() end) end
        inCombat = false
        journeyThread.IsInCombat = function() return inCombat end
        dofile("Modules/Journey/Data/JourneyNeededFor.lua")
        neededFor = QuestieLoader:ImportModule("JourneyNeededFor")
        player = QuestieLoader:ImportModule("QuestiePlayer")
        QuestieLoader:ImportModule("LibQuestieDB").Enum = {raceMaskById = {1, 2, 4, 8, 16, 32, 64, 128, 4294967296, 8589934592}}
        dofile("Modules/Journey/Data/JourneyPrerequisites.lua")
        dofile("Modules/Journey/Details/JourneyChainDiagram.lua")
        diagram = QuestieLoader:ImportModule("JourneyChainDiagram")
    end)

    after_each(function()
        Questie.IsForever = wasForever
        Questie.db.profile.debugEnabled = wasDebug
    end)

    local function LoadForeverBlacklist()
        Questie.IsForever = true
        local expansions = QuestieLoader:ImportModule("Expansions")
        expansions.Era, expansions.Tbc, expansions.Wotlk, expansions.Cata, expansions.MoP = 1, 2, 3, 4, 5
        expansions.Current = expansions.Era
        dofile("Database/Corrections/ContentPhases/ContentPhases.lua")
        dofile("Database/Corrections/ContentPhases/Forever.lua")
        dofile("Database/Corrections/QuestieQuestBlacklist.lua")
        local corrections = QuestieLoader:ImportModule("QuestieCorrections")
        local blacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
        corrections.hiddenQuests, corrections.phaseHiddenQuests, corrections.questReplacements = blacklist:Load()
    end

    it("filters the Mindless Ones branches by class while preserving faction rules", function()
        local undead, priest, mage, paladin = 16, 16, 128, 2
        fields[364] = {requiredRaces = HORDE, breadcrumbs = {363}}
        fields[363] = {requiredRaces = undead, breadcrumbForQuestId = 364}
        fields[3097] = {preQuestSingle = {364}, requiredRaces = undead, requiredClasses = priest}
        fields[3098] = {preQuestSingle = {364}, requiredRaces = undead, requiredClasses = mage}
        fields[90902] = {preQuestSingle = {364}, requiredRaces = HORDE, requiredClasses = paladin, nextQuestInChain = 91208}
        fields[91208] = {preQuestSingle = {90902}, requiredRaces = HORDE, requiredClasses = paladin, requiredLevel = 4}
        fields[2000] = {preQuestSingle = {364}, requiredRaces = HORDE, requiredMinRep = {72, 3000}}
        fields[2001] = {preQuestSingle = {364}, requiredRaces = ALLIANCE}
        neededFor.BuildChains(function() end)

        player.faction = "Horde"
        player.HasRequiredRace = function() return false end
        player.HasRequiredClass = function(mask) return mask == priest end
        local graph = diagram.Build(364, {}, {})
        assert.is_not_nil(graph.byId[363])
        assert.is_not_nil(graph.byId[3097])
        assert.is_nil(graph.byId[3098])
        assert.is_nil(graph.byId[90902])
        assert.is_not_nil(graph.byId[2000])
        assert.is_nil(graph.byId[2001])

        player.faction = "Alliance"
        player.HasRequiredClass = function(mask) return mask == paladin end
        graph = diagram.Build(364, {}, {})
        assert.is_not_nil(graph.byId[363])
        assert.is_nil(graph.byId[3097])
        assert.is_nil(graph.byId[3098])
        assert.is_not_nil(graph.byId[90902])
        assert.is_not_nil(graph.byId[91208])
        assert.is_not_nil(graph.byId[2000])
        assert.is_nil(graph.byId[2001])
    end)

    it("keeps each Nesingwary Safari breadcrumb when opened through Journey details from either faction", function()
        fields[10113] = {requiredRaces = ALLIANCE, nextQuestInChain = 9789, breadcrumbForQuestId = 9789}
        fields[10114] = {requiredRaces = HORDE, nextQuestInChain = 9854, breadcrumbForQuestId = 9854}
        fields[9789], fields[9854] = {nextQuestInChain = 9850}, {nextQuestInChain = 9855}
        fields[9850], fields[9855] = {preQuestSingle = {9789}}, {preQuestSingle = {9854}}
        neededFor.BuildChains(function() end)
        QuestieLoader:ImportModule("JourneyQuestCategories").ChoosePrerequisite = function() end
        dofile("Modules/Journey/Details/JourneyQuestDetails.lua")
        local details = QuestieLoader:ImportModule("JourneyQuestDetails")
        diagram.Show = function(id, previous, following)
            local target = fields[id].breadcrumbForQuestId
            assert.are.same({target, fields[target].nextQuestInChain}, following)
            local graph = diagram.Build(id, previous, following)
            local outputs = graph.byId[id].outgoing
            assert.are.equal(1, #outputs)
            assert.are.equal("breadcrumb", outputs[1].kind)
            assert.are.equal(target, outputs[1].to.id)
            assert.are.equal(1, #graph.byId[target].incoming)
        end
        for _, faction in ipairs({"Alliance", "Horde"}) do
            player.faction = faction
            for _, id in ipairs({10113, 10114}) do
                assert.is_true(diagram.HasRelatedQuest(id))
                details.OpenChainDiagram(id)
            end
        end
    end)

    describe("what the chain view says a quest needs", function()
        ---@type JourneyChainLayout
        local JourneyChainLayout

        before_each(function()
            dofile("Modules/Journey/Details/JourneyChainLayout.lua")
            JourneyChainLayout = QuestieLoader:ImportModule("JourneyChainLayout")
        end)

        ---@param id QuestId
        ---@return string text Like "1 + any(2 3), optional 4". The numbers are quests, and "1/2" are two versions of one.
        local function Describe(id)
            neededFor.BuildChains(function() end)
            local _, unitByQuest = JourneyChainLayout.GetUnits(diagram.Build(id, {}, {}, {maxQuests = 2000, isOneFaction = true}), {
                GetName = function(questId) return fields[questId].name end,
                GetExclusives = function(questId) return fields[questId].exclusiveTo or {} end,
                GetRank = function() return 1 end,
                CanOfferBoth = function() return true end,
            })
            local needed, optional = {}, {}
            for _, input in ipairs(unitByQuest[id].inputs) do
                local ids = table.concat(input.unit.ids, "/")
                if input.kind == "required" then needed[#needed + 1] = ids elseif input.kind == "optional" then optional[#optional + 1] = ids end
            end
            for _, choice in ipairs(unitByQuest[id].choices) do
                local ids = {}
                for index, unit in ipairs(choice) do ids[index] = table.concat(unit.ids, "/") end
                needed[#needed + 1] = "any(" .. table.concat(ids, " ") .. ")"
            end
            local text = #needed > 0 and table.concat(needed, " + ") or "nothing"
            return #optional > 0 and text .. ", optional " .. table.concat(optional, " ") or text
        end

        -- All of these are as in QuestieDB for Classic and Forever. QuestieDB.IsDoable is what they have to agree with.
        it("should not need quests that only lead there, however many there are", function()
            fields[5149] = {name = "Pamela's Doll", breadcrumbs = {5142, 5601}}
            fields[5142] = {name = "Little Pamela", breadcrumbForQuestId = 5149}
            fields[5601] = {name = "Sister Pamela", breadcrumbForQuestId = 5149}
            assert.are.equal("nothing, optional 5142 5601", Describe(5149))

            fields[3781] = {name = "Morrowgrain Research"}
            fields[3791] = {name = "The Mystery of Morrowgrain", preQuestSingle = {3781}, breadcrumbs = {3787, 3788}}
            fields[3787] = {name = "Jonespyre's Request", breadcrumbForQuestId = 3791, exclusiveTo = {3788}}
            fields[3788] = {name = "Jonespyre's Request", breadcrumbForQuestId = 3791, exclusiveTo = {3787}}
            assert.are.equal("3781, optional 3787/3788", Describe(3791))
        end)

        it("should not need a quest just because it names this one as the next", function()
            fields[1649] = {name = "The Tome of Valor"}
            fields[1793] = {name = "The Tome of Valor", nextQuestInChain = 1649}
            fields[1794] = {name = "The Tome of Valor", nextQuestInChain = 1649}
            assert.are.equal("nothing, optional 1793 1794", Describe(1649))

            fields[322] = {name = "Blessed Arm", preQuestSingle = {324}}
            fields[324] = {name = "The Lost Ingots"}
            fields[526] = {name = "Lightforge Ingots", nextQuestInChain = 322}
            assert.are.equal("324, optional 526", Describe(322))
        end)

        it("should need one of the quests that the versions of a quest need", function()
            fields[3638], fields[3640] = {name = "The Pledge of Secrecy"}, {name = "The Pledge of Secrecy"}
            fields[3639] = {name = "Show Your Work", preQuestSingle = {3638}, exclusiveTo = {3641}}
            fields[3641] = {name = "Show Your Work", preQuestSingle = {3640}, exclusiveTo = {3639}}
            -- After both of them, which is why they are in one chain
            fields[3643] = {name = "Membership Card", preQuestSingle = {3639, 3641}}

            assert.are.equal("any(3638 3640)", Describe(3639))
        end)

        it("should keep the choice between two quests apart from the quest that is needed besides it", function()
            fields[1799] = {name = "Fragments of the Orb of Orahil"}
            fields[4961] = {name = "Cleansing of the Orb of Orahil", preQuestGroup = {1799, 4962}}
            fields[4962] = {name = "Shard of a Felhound", preQuestSingle = {1799}, exclusiveTo = {4963}}
            fields[4963] = {name = "Shard of an Infernal", preQuestSingle = {1799}, exclusiveTo = {4962}}

            assert.are.equal("1799 + any(4962 4963)", Describe(4961))
        end)

        it("should need exactly the quest of a negative ID", function()
            fields[1], fields[2] = {name = "Aldor", exclusiveTo = {2}}, {name = "Scryers", exclusiveTo = {1}}
            fields[3], fields[4] = {name = "Either", preQuestGroup = {1, 5}}, {name = "Aldor only", preQuestGroup = {-1, 5}}
            fields[5] = {name = "Marks"}

            assert.are.equal("5 + any(1 2)", Describe(3))
            assert.are.equal("1 + 5", Describe(4))
        end)
    end)

    it("should not open a chain that the player closed while it was still prepared, or one that isn't the last", function()
        local shown, waiting = {}, {}
        QuestieLoader:ImportModule("JourneyChainView").Show = function(_, id) shown[#shown + 1] = id end
        QuestieLoader:ImportModule("JourneyChainView").Hide = function() end
        QuestieLoader:ImportModule("JourneyChainTestButtons").Show = function() end
        fields[1], fields[2] = {nextQuestInChain = 2}, {}
        neededFor.BuildChains(function() end)
        neededFor.WhenChainsBuilt = function(callback) waiting[#waiting + 1] = callback end

        diagram.Show(1, {}, {}, function() end)
        diagram.Hide()
        diagram.Show(1, {}, {}, function() end)
        diagram.Show(2, {}, {}, function() end)
        for _, callback in ipairs(waiting) do callback() end

        assert.are_same({2}, shown)
    end)

    it("stops routes at filtered steps and keeps the quest the player explicitly opened", function()
        player.HasRequiredClass = function() return false end
        fields[10] = {nextQuestInChain = 11}
        fields[11] = {preQuestSingle = {10}, nextQuestInChain = 12, requiredClasses = 128}
        fields[12] = {preQuestSingle = {11}}
        neededFor.BuildChains(function() end)

        assert.is_false(diagram.HasRelatedQuest(10))
        assert.is_nil(diagram.Build(10, {}, {11, 12}).byId[12])
        assert.is_not_nil(diagram.Build(12, {10, 11}, {}).byId[10])
        local selected = diagram.Build(11, {10}, {12})
        assert.is_not_nil(selected.byId[11])
        assert.are.equal(3, #selected.nodes)
    end)

    it("keeps the Demon Forge's class-restricted prerequisite without expanding unrelated class branches", function()
        fields[5126] = {requiredClasses = 67}
        fields[5127] = {preQuestSingle = {5126}}
        fields[5128] = {preQuestSingle = {5126}, requiredClasses = 67}
        player.HasRequiredClass = function() return false end
        neededFor.BuildChains(function() end)

        assert.is_true(diagram.HasRelatedQuest(5127))
        for _, id in ipairs({5126, 5127}) do
            local graph = diagram.Build(id, {}, {})
            assert.are.equal(graph.byId[5126], graph.byId[5127].incoming[1].from)
            if id == 5127 then assert.is_nil(graph.byId[5128]) end
        end
    end)

    it("keeps every map-hidden prerequisite choice for Research Access", function()
        QuestieLoader:ImportModule("QuestieQuestBlacklist").HIDE_ON_MAP = "HIDE_ON_MAP"
        fields[97286] = {preQuestSingle = {}}
        for id = 78124, 78163 do
            fields[id], hidden[id] = {}, "HIDE_ON_MAP"
            table.insert(fields[97286].preQuestSingle, id)
        end
        neededFor.BuildChains(function() end)
        for _, id in ipairs({78124, 97286}) do
            assert.is_true(diagram.HasRelatedQuest(id))
            local graph = diagram.Build(id, {}, {})
            assert.are.equal(40, #graph.byId[97286].incoming[1].from.incoming)
        end
    end)

    it("shows the entire Warrior chain when a non-Warrior opens one of its quests", function()
        local warrior, mage = 1, 128
        local chain = {1718, 1719, 1791, 1712, 1713, 1792}
        for index, id in ipairs(chain) do
            fields[id] = {requiredClasses = warrior}
            if index > 1 then fields[id].preQuestSingle = {chain[index - 1]} end
        end
        fields[500] = {preQuestSingle = {1718}, requiredClasses = mage}
        fields[501] = {preQuestSingle = {1718}, requiredClasses = warrior}
        hidden[501] = true
        neededFor.BuildChains(function() end)
        player.HasRequiredClass = function(mask) return mask == mage end

        assert.is_true(diagram.HasRelatedQuest(1719))
        for _, selectedId in ipairs(chain) do
            local graph = diagram.Build(selectedId, {}, {})
            assert.are.equal(#chain, #graph.nodes)
            assert.are.equal(#chain - 1, #graph.edges)
            for index, id in ipairs(chain) do
                assert.are.equal(index, graph.byId[id].row)
            end
        end
    end)

    it("shows the Conqueror chain from any of its quests while phase-hidden on Forever", function()
        LoadForeverBlacklist()
        local phaseHidden = QuestieLoader:ImportModule("QuestieCorrections").phaseHiddenQuests

        fields[8752] = {}
        for id = 8753, 8756 do fields[id] = {preQuestSingle = {id - 1}} end
        neededFor.BuildChains(function() end)

        assert.is_true(diagram.HasRelatedQuest(8752))
        for id = 8752, 8756 do
            assert.is_true(phaseHidden[id])
            assert.is_true(diagram.CanShow(id))
            local graph = diagram.Build(id, {}, {})
            assert.are.equal(5, #graph.nodes)
            for step = 8753, 8756 do
                assert.are.equal(graph.byId[step - 1], graph.byId[step].incoming[1].from)
            end
        end
    end)

    it("follows phase-gated Molten Core and AQ40 steps from an available quest", function()
        LoadForeverBlacklist()
        fields[100] = {nextQuestInChain = 6822}
        fields[6822] = {preQuestSingle = {100}}
        fields[8556] = {preQuestGroup = {6822}}
        fields[6606] = {preQuestSingle = {6822}} -- Permanently hidden.
        neededFor.BuildChains(function() end)

        assert.is_true(diagram.HasRelatedQuest(100))
        local graph = diagram.Build(100, {}, {})
        assert.are.equal(3, #graph.nodes)
        assert.are.equal(graph.byId[100], graph.byId[6822].incoming[1].from)
        assert.are.equal(graph.byId[6822], graph.byId[8556].incoming[1].from)
        assert.is_nil(graph.byId[6606])
    end)

    it("follows one-sided chain and breadcrumb links from either end for hidden quests", function()
        fields[1], fields[2] = {nextQuestInChain = 2}, {breadcrumbForQuestId = 3}
        fields[3], fields[4], fields[5] = {}, {}, {breadcrumbs = {3}}
        for id in pairs(fields) do hidden[id] = true end
        neededFor.BuildChains(function() end)

        assert.is_false(diagram.HasRelatedQuest(4))
        for _, id in ipairs({1, 2, 3, 5}) do
            local graph = diagram.Build(id, {}, {})
            assert.are.equal(4, #graph.nodes)
            assert.are.equal(3, #graph.edges)
            assert.are.equal("next", graph.byId[2].incoming[1].kind)
            assert.are.equal("breadcrumb", graph.byId[3].incoming[1].kind)
            assert.are.equal("breadcrumb", graph.byId[5].incoming[1].kind)
        end
        assert.is_true(diagram.HasRelatedQuest(1))
        assert.is_true(diagram.HasRelatedQuest(3))
    end)

    it("draws AND and OR branches and keeps optional breadcrumbs separate", function()
        fields[1] = {preQuestGroup = {2, 3}, preQuestSingle = {4, 5}, breadcrumbs = {6}, nextQuestInChain = 7}
        for id = 2, 7 do fields[id] = {} end
        fields[6].nextQuestInChain = 1

        local graph = diagram.Build(1, {4}, {7})
        local current = graph.byId[1]
        assert.are.equal("AND", current.incoming[1].from.operator)
        assert.are.equal("OR", current.incoming[2].from.operator)
        assert.are.equal(2, #current.incoming[1].from.incoming)
        assert.are.equal(2, #current.incoming[2].from.incoming)
        assert.are.equal("breadcrumb", current.incoming[3].kind)
        assert.is_true(graph.byId[6].breadcrumb)
        assert.are.equal("next", current.outgoing[1].kind)
        assert.are.equal(3, current.row)
        assert.are.equal(4, graph.byId[7].row)
    end)

    it("uses XOR for the mutually exclusive 994 and 995 quest choices", function()
        fields[990] = {preQuestSingle = {994, 995}}
        fields[994] = {exclusiveTo = {995}}
        fields[995] = {exclusiveTo = {994}}

        local graph = diagram.Build(990, {}, {})
        assert.are.equal("XOR", graph.byId[990].incoming[1].from.operator)
    end)

    it("shows both shards as one required choice and keeps signed prerequisites exact", function()
        fields[1799] = {childQuests = {4962, 4963}}
        fields[4961] = {preQuestGroup = {1799, 4962}}
        fields[4962] = {exclusiveTo = {4963}}
        fields[4963] = {exclusiveTo = {4962}}
        fields[4964], fields[4975] = {preQuestGroup = {-4962}}, {preQuestGroup = {-4963}}
        neededFor.BuildChains(function() end)

        for _, selected in ipairs({4961, 4963}) do
            local graph = diagram.Build(selected, {}, {})
            local all = graph.byId[4961].incoming[1].from
            assert.are.equal("AND", all.operator)
            assert.are.equal(graph.byId[1799], all.incoming[1].from)
            local choice = all.incoming[2].from
            assert.are.equal("XOR", choice.operator)
            assert.are.equal(graph.byId[4962], choice.incoming[1].from)
            assert.are.equal(graph.byId[4963], choice.incoming[2].from)
            assert.are.equal(graph.byId[4962], graph.byId[4964].incoming[1].from)
            assert.are.equal(graph.byId[4963], graph.byId[4975].incoming[1].from)
        end
    end)

    it("shows the active-or-finished unlock for Parts of the Swarm from either end", function()
        fields[1146] = {}
        fields[1147] = {preQuestSingle = {1146}}
        fields[1148] = {availableStartingWith = 1147, nextQuestInChain = 1184}
        fields[1184] = {}
        neededFor.BuildChains(function() end)

        for _, id in ipairs({1147, 1148}) do
            assert.is_true(diagram.HasRelatedQuest(id))
            local graph = diagram.Build(id, {}, {})
            local unlock = graph.byId[1148].incoming[1]
            assert.are.equal(graph.byId[1147], unlock.from)
            assert.are.equal("startsWith", unlock.kind)
            assert.are.equal("required", graph.byId[1147].incoming[1].kind)
            assert.are.equal(graph.byId[1184], graph.byId[1148].outgoing[1].to)
        end
    end)

    it("does not draw half of a capped AND or OR group as a single prerequisite", function()
        for _, field in ipairs({"preQuestGroup", "preQuestSingle"}) do
            local inputs = {}
            fields[1] = {[field] = inputs}
            for id = 2, 65 do
                fields[id] = {nextQuestInChain = 1}
                inputs[#inputs + 1] = id
            end
            local graph = diagram.Build(1, {2}, {})
            assert.is_true(graph.limited)
            assert.are.equal(1, #graph.nodes)
            assert.are.equal(0, #graph.edges)
            assert.are.equal(0, #graph.byId[1].incoming)
        end
    end)

    it("reserves complete Great Outdoors alternatives before filling the quest budget with Camping follow-ups", function()
        local versions = {96101, 96102, 96103, 96104}
        for _, id in ipairs(versions) do fields[id] = {zoneOrSort = db.sortKeys.CAMPING} end
        for id = 96030, 96097 do
            fields[id] = {zoneOrSort = db.sortKeys.CAMPING, preQuestSingle = versions}
        end
        -- The first dependent also requires a separate group that cannot fit,
        -- so it must use none of the space available to the others.
        fields[96030].preQuestGroup = {}
        for id = 96400, 96463 do
            fields[id] = {}
            table.insert(fields[96030].preQuestGroup, id)
        end
        neededFor.BuildChains(function() end)

        for _, selected in ipairs({96101, 96031}) do
            local graph = diagram.Build(selected, {}, {})
            assert.is_true(graph.limited)
            assert.is_nil(graph.byId[96030])
            assert.is_nil(graph.byId[96400])
            local choice = graph.byId[96031].incoming[1].from
            assert.are.equal("OR", choice.operator)
            assert.are.equal(#versions, #choice.incoming)
            for _, id in ipairs(versions) do assert.is_not_nil(graph.byId[id]) end
            local reachable, queue = {[graph.byId[selected]] = true}, {graph.byId[selected]}
            for _, node in ipairs(queue) do
                for _, edges in ipairs({node.incoming, node.outgoing}) do
                    for _, edge in ipairs(edges) do
                        local neighbor = edge.from == node and edge.to or edge.from
                        if not reachable[neighbor] then
                            reachable[neighbor] = true
                            queue[#queue + 1] = neighbor
                        end
                    end
                end
            end
            assert.are.equal(#graph.nodes, #queue)
            assert.is_true(#choice.outgoing > 1)
        end
    end)

    it("discards a precomputed route component that has no relationship to the selected quest", function()
        fields[1], fields[2], fields[3] = {}, {nextQuestInChain = 3}, {preQuestSingle = {2}}
        local graph = diagram.Build(1, {}, {2, 3})
        assert.are.equal(1, #graph.nodes)
        assert.are.equal(0, #graph.edges)
        assert.is_nil(graph.byId[2])
        assert.is_nil(graph.byId[3])
    end)

    it("classifies only the visible prerequisites for Bodley's Unfortunate Fate", function()
        fields[8960] = {preQuestSingle = {84185, 84186, 84194}}
        fields[84185] = {requiredClasses = 256}
        fields[84186] = {requiredClasses = 1, exclusiveTo = {84194}}
        fields[84194] = {requiredClasses = 1, exclusiveTo = {84186}}
        player.HasRequiredClass = function(mask) return mask == 1 end
        local graph = diagram.Build(8960, {}, {})
        assert.is_nil(graph.byId[84185])
        local choice = graph.byId[8960].incoming[1].from
        assert.are.equal("XOR", choice.operator)
        assert.are.equal(2, #choice.incoming)
    end)

    it("uses OR when alternative prerequisites also point forward to the target", function()
        fields[5048] = {nextQuestInChain = 5050}
        fields[5049] = {nextQuestInChain = 5050}
        fields[5050] = {preQuestSingle = {5048, 5049}, nextQuestInChain = 5051}
        fields[5051] = {preQuestSingle = {5050}}

        local graph = diagram.Build(5049, {}, {})
        local junction = graph.byId[5050].incoming[1].from
        assert.are.equal("OR", junction.operator)
        assert.are.equal(2, #junction.incoming)
        assert.are.equal(junction, graph.byId[5048].outgoing[1].to)
        assert.are.equal(junction, graph.byId[5049].outgoing[1].to)
    end)

    it("follows the selected faction through shared quests and shows both routes in debug mode", function()
        fields[1] = {nextQuestInChain = 3}
        fields[2] = {requiredRaces = HORDE, breadcrumbForQuestId = 1}
        fields[3] = {requiredRaces = ALLIANCE, parentQuest = 1}
        fields[4] = {requiredRaces = HORDE, preQuestSingle = {1}}
        fields[5] = {preQuestSingle = {3, 4}}
        fields[6] = {requiredRaces = ALLIANCE, availableStartingWith = 5}
        fields[7] = {requiredRaces = HORDE, availableStartingWith = 5}
        fields[8] = {preQuestSingle = {5}}
        neededFor.BuildChains(function() end)

        local function AssertFaction(selected, expected, excluded)
            assert.is_true(diagram.HasRelatedQuest(selected))
            local graph = diagram.Build(selected, {}, selected == 1 and {3} or {})
            for _, id in ipairs(expected) do assert.is_not_nil(graph.byId[id], tostring(id)) end
            for _, id in ipairs(excluded) do assert.is_nil(graph.byId[id], tostring(id)) end
            assert.is_nil(graph.missingRequirements)
        end

        player.faction = "Horde"
        AssertFaction(1, {1, 2, 4, 5, 7, 8}, {3, 6})
        AssertFaction(3, {1, 3, 5, 6, 8}, {2, 4, 7})
        player.faction = "Alliance"
        AssertFaction(1, {1, 3, 5, 6, 8}, {2, 4, 7})
        AssertFaction(4, {1, 2, 4, 5, 7, 8}, {3, 6})

        Questie.db.profile.debugEnabled = true
        AssertFaction(1, {1, 2, 3, 4, 5, 6, 7, 8}, {})
        AssertFaction(4, {1, 2, 3, 4, 5, 6, 7, 8}, {})
    end)

    it("labels both faction alternatives for The Mithril Order as exactly one in debug mode", function()
        Questie.db.profile.debugEnabled = true
        fields[2757] = {requiredRaces = HORDE, nextQuestInChain = 2760}
        fields[2759] = {requiredRaces = ALLIANCE, nextQuestInChain = 2760}
        fields[2760] = {preQuestSingle = {2757, 2759}}
        for faction, leadIn in pairs({Horde = 2757, Alliance = 2759}) do
            player.faction = faction
            for _, selected in ipairs({leadIn, 2760}) do
                local graph = diagram.Build(selected, {}, {})
                local junction = graph.byId[2760].incoming[1].from
                assert.are.equal("XOR", junction.operator)
                assert.are.equal(2, #junction.incoming)
                assert.are.equal("Horde", graph.byId[2757].faction)
                assert.are.equal("Alliance", graph.byId[2759].faction)
            end
        end
    end)

    it("uses dashed choices throughout the visible Bodley chain and marks the faction finales", function()
        Questie.db.profile.debugEnabled = true
        fields[8922] = {requiredRaces = ALLIANCE}
        fields[8923] = {requiredRaces = HORDE}
        fields[8921] = {preQuestSingle = {8922, 8923}}
        fields[8928] = {preQuestSingle = {8921}}
        fields[8977] = {requiredRaces = ALLIANCE, preQuestSingle = {8928}}
        fields[8978] = {requiredRaces = HORDE, preQuestSingle = {8928}}
        fields[8945] = {preQuestSingle = {8977, 8978}}
        fields[9015] = {preQuestSingle = {8945}}
        fields[84179] = {requiredRaces = ALLIANCE, requiredClasses = 1024, preQuestSingle = {9015}, exclusiveTo = {84187}}
        fields[84187] = {requiredRaces = HORDE, requiredClasses = 1024, preQuestSingle = {9015}, exclusiveTo = {84179}}
        fields[84194] = {requiredRaces = HORDE, requiredClasses = 1, preQuestSingle = {9015}}
        fields[8960] = {preQuestSingle = {84179, 84187, 84194}}
        fields[8996] = {preQuestSingle = {8960}}
        fields[8997] = {requiredRaces = ALLIANCE, preQuestSingle = {8996}}
        fields[8998] = {requiredRaces = HORDE, preQuestSingle = {8996}}
        fields[84195] = {requiredRaces = ALLIANCE, requiredClasses = 1024, preQuestSingle = {8997}}
        fields[84203] = {requiredRaces = HORDE, requiredClasses = 1024, preQuestSingle = {8998}}
        fields[100000] = {preQuestSingle = {8996}}
        player.HasRequiredClass = function(mask) return mask == 1024 end
        neededFor.BuildChains(function() end)

        for _, faction in ipairs({"Alliance", "Horde"}) do
            player.faction = faction
            local graph = diagram.Build(8960, {}, {})
            assert.is_nil(graph.byId[84194])
            for _, id in ipairs({8921, 8945, 8960}) do
                assert.are.equal("XOR", graph.byId[id].incoming[1].from.operator)
                assert.is_nil(graph.byId[id].faction)
            end
            for _, id in ipairs({8928, 9015, 8996}) do
                local group
                for _, edge in ipairs(graph.byId[id].outgoing) do
                    if edge.to.requiredFaction then
                        assert.is_not_nil(edge.exclusiveFork)
                        group = group or edge.exclusiveFork
                        assert.are.equal(group, edge.exclusiveFork)
                    else
                        assert.is_nil(edge.exclusiveFork)
                    end
                end
            end
            assert.are.equal("Alliance", graph.byId[84195].faction)
            assert.are.equal("Horde", graph.byId[84203].faction)
            assert.is_nil(graph.byId[84195].incoming[1].exclusiveFork)
            assert.is_nil(graph.byId[84203].incoming[1].exclusiveFork)
        end
    end)

    it("shows both In Nightmares hand-ins from every quest on either faction", function()
        Questie.db.profile.debugEnabled = true
        fields[3369] = {requiredRaces = HORDE, preQuestSingle = {6981}}
        fields[3370] = {requiredRaces = ALLIANCE, preQuestSingle = {6981}}
        fields[6981] = {requiredRaces = 0}
        for faction, nextId in pairs({Horde = 3369, Alliance = 3370}) do
            player.faction = faction
            fields[6981].nextQuestInChain = nextId
            neededFor.BuildChains(function() end)

            for _, selected in ipairs({6981, 3369, 3370}) do
                local graph = diagram.Build(selected, {}, {})
                assert.are.equal(3, #graph.nodes)
                assert.are.equal(2, #graph.edges)
                assert.are.equal(graph.byId[6981], graph.byId[3369].incoming[1].from)
                assert.are.equal(graph.byId[6981], graph.byId[3370].incoming[1].from)
                assert.are.equal("Horde", graph.byId[3369].faction)
                assert.are.equal("Alliance", graph.byId[3370].faction)
                assert.is_nil(graph.byId[6981].faction)
            end
        end
    end)

    it("leaves emblems off quests in a single-faction chain", function()
        fields[1] = {requiredRaces = ALLIANCE}
        fields[2] = {requiredRaces = ALLIANCE, preQuestSingle = {1}}
        fields[3] = {requiredRaces = ALLIANCE, preQuestSingle = {1}}
        fields[4] = {requiredRaces = ALLIANCE, preQuestGroup = {2, 3}}
        fields[5] = {requiredRaces = ALLIANCE, breadcrumbForQuestId = 4}
        neededFor.BuildChains(function() end)

        local graph = diagram.Build(4, {}, {})
        for id = 1, 5 do
            assert.is_nil(graph.byId[id].faction)
        end
    end)

    it("marks the first faction-specific quest even when the shared unlock goes through a junction", function()
        Questie.db.profile.debugEnabled = true
        fields[1] = {}
        fields[2] = {}
        fields[3] = {requiredRaces = HORDE, preQuestGroup = {1, 2}}
        fields[4] = {requiredRaces = ALLIANCE, preQuestSingle = {1}}
        fields[5] = {requiredRaces = HORDE, preQuestSingle = {3}}
        neededFor.BuildChains(function() end)

        local graph = diagram.Build(1, {}, {})
        assert.are.equal("Horde", graph.byId[3].faction)
        assert.are.equal("Alliance", graph.byId[4].faction)
        assert.is_nil(graph.byId[5].faction)
    end)

    it("groups mutually exclusive breadcrumbs as XOR", function()
        fields[1646] = {breadcrumbs = {2997, 2999, 3000}}
        fields[2997] = {exclusiveTo = {2999, 3000}}
        fields[2999] = {exclusiveTo = {2997, 3000}}
        fields[3000] = {exclusiveTo = {2997, 2999}}

        ---@type JourneyChainDiagram.Graph
        local graph = diagram.Build(1646, {}, {})
        local junction = graph.byId[1646].incoming[1].from
        assert.are.equal(junction, graph.rows[junction.row][1])
        assert.are.equal("XOR", junction.operator)
        assert.are.equal(3, #junction.incoming)
        assert.are.equal("breadcrumb", graph.byId[1646].incoming[1].kind)
        for _, edge in ipairs(graph.edges) do
            if edge.from == junction or edge.to == junction then assert.are.equal("breadcrumb", edge.kind) end
        end
    end)

    it("finds the same King's Lands chain from any branch, using prerequisites without forward pointers", function()
        fields[224], fields[267] = {}, {}
        fields[237], fields[263] = {preQuestSingle = {224}}, {preQuestSingle = {237}}
        fields[217] = {preQuestGroup = {263, 267}}
        fields[500] = {preQuestSingle = {263}}
        hidden[500] = true
        neededFor.BuildChains(function() end)

        assert.is_true(diagram.HasRelatedQuest(267))
        assert.is_true(diagram.HasRelatedQuest(217))
        for _, id in ipairs({217, 224, 237, 263, 267}) do
            local graph = diagram.Build(id, {}, {})
            assert.are.equal(6, #graph.nodes)
            assert.are.equal(5, #graph.edges)
            assert.is_nil(graph.byId[500])
            assert.are.equal(graph.byId[237], graph.byId[224].outgoing[1].to)
            assert.are.equal(graph.byId[263], graph.byId[237].outgoing[1].to)
            local junction = graph.byId[217].incoming[1].from
            assert.are.equal("AND", junction.operator)
            assert.are.equal(junction, graph.byId[263].outgoing[1].to)
            assert.are.equal(junction, graph.byId[267].outgoing[1].to)
        end
    end)

    it("draws all parent-to-child arrows when opened from the parent or any child", function()
        fields[1799] = {childQuests = {4962, 4963, 5000}, nextQuestInChain = 4962}
        fields[4962] = {}
        fields[4963] = {}
        fields[5000] = {}
        hidden[5000] = true
        neededFor.BuildChains(function() end)

        assert.is_true(diagram.HasRelatedQuest(1799))
        assert.is_true(diagram.HasRelatedQuest(4962))
        for _, id in ipairs({1799, 4962, 4963}) do
            local graph = diagram.Build(id, {}, {})
            local parent, child = graph.byId[1799], graph.byId[4962]
            assert.are.equal(1, #child.incoming)
            assert.are.equal(parent, child.incoming[1].from)
            assert.are.equal("parent", child.incoming[1].kind)
            assert.is_true(parent.row < child.row)
            assert.is_nil(graph.byId[5000])
            assert.are.equal(parent, graph.byId[4963].incoming[1].from)
            assert.are.equal("parent", graph.byId[4963].incoming[1].kind)
        end
    end)

    it("keeps an active-parent arrow distinct from an explicit prerequisite", function()
        fields[10] = {}
        fields[11] = {parentQuest = 10, preQuestSingle = {10}}
        neededFor.BuildChains(function() end)

        local graph = diagram.Build(11, {}, {})
        local child = graph.byId[11]
        assert.are.equal(2, #child.incoming)
        assert.are.equal("required", child.incoming[1].kind)
        assert.are.equal("parent", child.incoming[2].kind)
    end)

    it("keeps the Senir chain separate from quests that only share its prerequisite", function()
        fields[182] = {nextQuestInChain = 218}
        fields[218] = {preQuestSingle = {182}, nextQuestInChain = 282}
        fields[282] = {preQuestSingle = {218}, nextQuestInChain = 420}
        fields[420] = {preQuestSingle = {282}}
        fields[96628] = {preQuestSingle = {282}, nextQuestInChain = 96608, breadcrumbForQuestId = 96608}
        fields[96608] = {breadcrumbs = {96628}}
        fields[97921] = {preQuestSingle = {96608}}
        for _, id in ipairs({96628, 96608, 97921}) do fields[id].zoneOrSort = db.sortKeys.CAMPING end
        neededFor.BuildChains(function() end)

        local graph = diagram.Build(420, {182, 218, 282}, {})
        assert.are.equal(4, #graph.nodes)
        assert.are.equal(3, #graph.edges)
        assert.are.equal(graph.byId[282], graph.byId[420].incoming[1].from)
        assert.is_nil(graph.byId[96628])
        assert.is_nil(graph.byId[97921])

        for _, id in ipairs({96628, 96608, 97921}) do
            local camping = diagram.Build(id, {}, {})
            assert.is_not_nil(camping.byId[282])
            assert.is_not_nil(camping.byId[97921])
            assert.is_nil(camping.byId[420])
        end
    end)

    it("keeps an optional introduction in its own category even when only its destination declares the breadcrumb", function()
        fields[1] = {zoneOrSort = 12, nextQuestInChain = 2}
        fields[2] = {zoneOrSort = 12, preQuestSingle = {1}, nextQuestInChain = 3}
        fields[3] = {zoneOrSort = 13, preQuestSingle = {2}}
        fields[4] = {zoneOrSort = 12, preQuestSingle = {1}}
        fields[5] = {zoneOrSort = -1234, preQuestSingle = {2}}
        fields[6] = {zoneOrSort = -1234, breadcrumbs = {5}}
        fields[7] = {zoneOrSort = -1234, preQuestSingle = {6}}
        neededFor.BuildChains(function() end)

        local main = diagram.Build(2, {}, {5, 6})
        assert.is_nil(main.byId[5])
        assert.is_not_nil(main.byId[3])
        assert.is_not_nil(main.byId[4])
        for _, id in ipairs({5, 6, 7}) do
            local other = diagram.Build(id, {}, {})
            assert.is_not_nil(other.byId[1])
            assert.is_not_nil(other.byId[2])
            assert.is_not_nil(other.byId[7])
            assert.is_nil(other.byId[3])
            assert.is_nil(other.byId[4])
        end
    end)

    it("keeps direct continuations, ordinary zone changes and breadcrumbs rejoining the same chain", function()
        fields[1] = {zoneOrSort = 12, nextQuestInChain = 2}
        fields[2] = {zoneOrSort = db.sortKeys.CAMPING, preQuestSingle = {1}}
        fields[3] = {zoneOrSort = db.sortKeys.CAMPING, preQuestSingle = {1}, breadcrumbForQuestId = 2}
        fields[4] = {zoneOrSort = 14, preQuestSingle = {1}, breadcrumbForQuestId = 5}
        fields[5] = {zoneOrSort = 14}
        fields[6] = {zoneOrSort = -1234, preQuestSingle = {1}}
        neededFor.BuildChains(function() end)
        assert.is_true(diagram.HasRelatedQuest(1))
        local graph = diagram.Build(1, {}, {})
        for id = 1, 6 do assert.is_not_nil(graph.byId[id], id) end
    end)

    it("shows all Leonid's Letter branches from every quest in the chain", function()
        fields[96895] = {}
        fields[96897] = {preQuestSingle = {96895}}
        fields[96898] = {preQuestSingle = {96895}}
        fields[96899] = {preQuestGroup = {96897, 96898}, nextQuestInChain = 96896}
        fields[96896] = {preQuestSingle = {96899}, nextQuestInChain = 98545}
        for _, id in ipairs({98545, 99152, 99153}) do fields[id] = {preQuestSingle = {96896}} end
        for _, quest in pairs(fields) do quest.requiredRaces = HORDE end
        player.faction = "Horde"
        neededFor.BuildChains(function() end)

        for id in pairs(fields) do
            local graph = diagram.Build(id, {}, {})
            assert.are.equal(9, #graph.nodes)
            assert.are.equal(9, #graph.edges)
            for _, leaf in ipairs({98545, 99152, 99153}) do
                assert.are.equal(graph.byId[96896], graph.byId[leaf].incoming[1].from)
                assert.are.equal(graph.byId[98545].row, graph.byId[leaf].row)
            end
        end
    end)

    it("avoids cycles and excludes unavailable prerequisites", function()
        fields[1] = {preQuestGroup = {2, 3, 4}}
        fields[2] = {preQuestSingle = {1}}
        fields[3] = {}
        hidden[3] = true

        local graph = diagram.Build(1, {}, {})
        assert.are.equal(2, #graph.nodes)
        assert.are.equal(1, #graph.edges)
        assert.is_true(graph.cyclic)
        assert.are.equal(graph.byId[2], graph.edges[1].from)
    end)

    it("keeps distinct forward targets and draws a shared destination only once as optional", function()
        fields[1] = {nextQuestInChain = 2, breadcrumbForQuestId = 3}
        fields[2], fields[3] = {}, {}
        neededFor.BuildChains(function() end)
        local graph = diagram.Build(1, {}, {})
        assert.are.equal(2, #graph.edges)
        assert.are.equal("next", graph.byId[2].incoming[1].kind)
        assert.are.equal("breadcrumb", graph.byId[3].incoming[1].kind)
        assert.are.equal(2, graph.byId[1].nextId)

        fields[1].breadcrumbForQuestId = 2
        neededFor.BuildChains(function() end)
        graph = diagram.Build(1, {}, {})
        assert.are.equal(1, #graph.edges)
        assert.are.equal("breadcrumb", graph.byId[2].incoming[1].kind)
    end)

    it("treats a breadcrumb's own follow-up as optional when there is no reverse entry", function()
        fields[1], fields[2] = {breadcrumbForQuestId = 2}, {}
        neededFor.BuildChains(function() end)

        local graph = diagram.Build(1, {}, {2})
        assert.are.equal("breadcrumb", graph.edges[1].kind)
        assert.is_true(graph.byId[1].breadcrumb)
    end)

    it("keeps an opposite-faction breadcrumb out of a faction-specific quest", function()
        fields[1] = {requiredRaces = ALLIANCE, breadcrumbs = {2, 3}}
        fields[2] = {breadcrumbForQuestId = 1, requiredRaces = HORDE}
        fields[3] = {breadcrumbForQuestId = 1, requiredRaces = ALLIANCE}
        neededFor.BuildChains(function() end)
        for _, faction in ipairs({"Alliance", "Horde"}) do
            player.faction = faction
            local graph = diagram.Build(1, {}, {})
            assert.are.equal(2, #graph.nodes)
            assert.are.equal(1, #graph.edges)
            assert.are.equal(3, graph.edges[1].from.id)
            assert.is_false(diagram.HasRelatedQuest(2))
        end
    end)

    it("groups both faction breadcrumbs into one exclusive edge", function()
        Questie.db.profile.debugEnabled = true
        fields[6607] = {breadcrumbs = {6609}}
        fields[6608] = {breadcrumbForQuestId = 6607, requiredRaces = HORDE}
        fields[6609] = {breadcrumbForQuestId = 6607, requiredRaces = ALLIANCE}
        neededFor.BuildChains(function() end)
        for faction in pairs({Alliance = 6609, Horde = 6608}) do
            player.faction = faction
            local graph = diagram.Build(6607, {}, {})
            assert.are.equal(4, #graph.nodes)
            assert.are.equal(3, #graph.edges)
            local junction = graph.byId[6607].incoming[1].from
            assert.are.equal("XOR", junction.operator)
            assert.are.equal(junction, graph.byId[6608].outgoing[1].to)
            assert.are.equal(junction, graph.byId[6609].outgoing[1].to)
        end
    end)

    describe("the diagram popup", function()
        local ui, previousCreatureInfo, previousGameRules, previousPixelUtil, previousIsOnQuest, inQuestLog, unavailable

        local function BoxPosition(box)
            local _, canvas, _, x, y = box:GetPoint(1)
            local _, _, _, offset = canvas:GetPoint(1)
            return x + offset, y
        end

        before_each(function()
            ui = FakeUI.Install()
            previousCreatureInfo = _G.C_CreatureInfo
            previousGameRules = _G.C_GameRules
            previousPixelUtil = _G.PixelUtil
            previousIsOnQuest = C_QuestLog.IsOnQuest
            inQuestLog = {}
            C_QuestLog.IsOnQuest = function(id) return inQuestLog[id] == true end
            unavailable = {}
            QuestieLoader:ImportModule("JourneyQuestCategories").IsUnavailable = function(id) return unavailable[id] == true end
            -- A 768-pixel display gives one physical pixel per UI unit at scale 1.
            _G.PixelUtil = {
                GetNearestPixelSize = function(size, scale, minimum)
                    return math.max(minimum, math.floor(size * scale + 0.5)) / scale
                end,
            }
            dofile("Modules/QuestieProfessions.lua")
            dofile("Modules/Journey/Window/JourneyIcon.lua")
            UIParent:SetSize(1280, 720)
            local createFrame = CreateFrame
            _G.CreateFrame = function(frameType, name, parent, template)
                local frame = createFrame(frameType, name, parent, template)
                local createTexture = frame.CreateTexture
                frame.CreateTexture = function(self, ...)
                    local texture = createTexture(self, ...)
                    texture.SetColorTexture = function(region, ...) region.color = {...} end
                    texture.SetSnapToPixelGrid = function(region, value) region.snapToPixelGrid = value end
                    texture.SetTexelSnappingBias = function(region, value) region.snappingBias = value end
                    return texture
                end
                if name == "QuestieJourneyChainDiagramFrame" then
                    frame.SetTitle = function(self, title) self.title = title end
                end
                if frameType == "ScrollFrame" then
                    frame:SetSize(720, 540)
                    frame.EnableMouseWheel = function() end
                    frame.SetScrollChild = function(self, child) self.child = child end
                    frame.UpdateScrollChildRect = function() end
                    frame.GetHorizontalScrollRange = function(self) return self.child:GetWidth() - self:GetWidth() end
                    frame.GetVerticalScrollRange = function(self) return self.child:GetHeight() - self:GetHeight() end
                    frame.SetHorizontalScroll = function(self, x) self.scrollX = x end
                    frame.SetVerticalScroll = function(self, y) self.scrollY = y end
                    frame.GetHorizontalScroll = function(self) return self.scrollX end
                    frame.GetVerticalScroll = function(self) return self.scrollY end
                end
                return frame
            end
            dofile("Localization/l10n.lua")
            dofile("Modules/Options/QuestieOptionsUtils.lua")
            dofile("Modules/Options/QuestieOptionsWindow.lua")
        end)

        after_each(function()
            _G.C_CreatureInfo = previousCreatureInfo
            _G.C_GameRules = previousGameRules
            _G.PixelUtil = previousPixelUtil
            C_QuestLog.IsOnQuest = previousIsOnQuest
            ui.Restore()
        end)

        it("warns and leaves the diagram closed when opened in combat", function()
            fields[1] = {}
            inCombat = true
            neededFor.WhenChainsBuilt = spy.new(function() end)
            local previousPrint = Questie.Print
            local messages = {}
            Questie.Print = function(_, message) messages[#messages + 1] = message end

            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            Questie.Print = previousPrint

            assert.are.same({"Can't open the quest chain diagram while in combat."}, messages)
            assert.spy(neededFor.WhenChainsBuilt).was.not_called()
            local popups = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)
            assert.are.equal(0, #popups)
        end)

        it("discards a pending diagram draw if combat starts while waiting for quest data", function()
            fields[1] = {}
            local pending
            neededFor.WhenChainsBuilt = function(callback) pending = callback end
            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]

            inCombat = true
            pending()
            assert.is_false(popup:IsShown())
            assert.is_nil(popup.chainRequest)
            assert.are.equal(0, #popup.canvas.boxes)
        end)

        it("refocuses on left-click and opens the quest on right-click", function()
            fields[1] = {nextQuestInChain = 2}
            fields[2] = {preQuestSingle = {1}}
            local createFrame = CreateFrame
            _G.CreateFrame = function(frameType, ...)
                local frame = createFrame(frameType, ...)
                if frameType == "Button" then
                    frame.RegisterForClicks = function(self, ...) self.registeredClicks = {...} end
                end
                return frame
            end
            local openJourney = spy.new(function() end)
            local function Step(id)
                return {text = tostring(id), onClick = function() openJourney(id) end}
            end
            local function Select(id, anchor)
                diagram.Show(id, id == 2 and {1} or {}, id == 1 and {2} or {}, Step, Select, anchor)
            end
            Select(1)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local onHide = spy.new(function() end)
            popup:HookScript("OnHide", onHide)
            local function ClickQuest(id, button)
                for _, box in ipairs(popup.canvas.boxes) do
                    if box:IsShown() and box.label.text == tostring(id) then
                        assert.are.same({"LeftButtonUp"}, box.registeredClicks)
                        if button == "RightButton" then
                            box.mouseOver = true
                            box:GetScript("OnMouseUp")(box, button)
                            box.mouseOver = nil
                        else
                            box:Click()
                        end
                        return
                    end
                end
                error("No box for quest " .. id)
            end

            ClickQuest(2)
            assert.is_true(popup:IsShown())
            assert.are.equal("Chain  /  2", popup.title)

            ClickQuest(2)
            assert.are.equal("Chain  /  2", popup.title)
            ClickQuest(1)
            assert.are.equal("Chain  /  1", popup.title)
            assert.spy(openJourney).was.not_called()
            assert.spy(onHide).was.not_called()

            ClickQuest(2, "RightButton")
            ClickQuest(1, "RightButton")
            assert.spy(openJourney).was.called(2)
            assert.spy(openJourney).was.called_with(2)
            assert.spy(openJourney).was.called_with(1)
            assert.are.equal("Chain  /  1", popup.title)
        end)

        it("keeps the Hunt chain's Tauren portrait facing the same way when changing focus", function()
            fields[747] = {nextQuestInChain = 750}
            fields[750] = {preQuestSingle = {747}, nextQuestInChain = 780}
            fields[780] = {preQuestSingle = {750}}
            fields[3093] = {preQuestSingle = {747}, requiredRaces = 32, requiredClasses = 64}
            neededFor.BuildChains(function() end)
            player.faction = "Horde"
            player.HasRequiredClass = function() return true end
            _G.C_GameRules = {AccountHasSDEnabled = function() return true end}
            _G.C_CreatureInfo = {
                GetRaceInfo = function(id) return id == 6 and {clientFileString = "Tauren"} or nil end,
                GetClassInfo = function(id) return id == 7 and {classFile = "SHAMAN"} or nil end,
            }
            local atlas = "raceicon-tauren-male-sd"
            ui.atlases = {[atlas] = {texCoord = {0.1, 0.2, 0.1, 0.5, 0.4, 0.2, 0.4, 0.5}}}
            local function Step(id) return {text = tostring(id)} end
            local function Select(id, anchor) diagram.Show(id, {}, {}, Step, Select, anchor) end
            Select(750)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local function Box(id)
                for _, box in ipairs(popup.canvas.boxes) do
                    if box:IsShown() and box.questId == id then return box end
                end
                error("Missing quest " .. id)
            end
            local portrait = Box(3093).requirementIcons[1]
            local mirrored = {0.4, 0.2, 0.4, 0.5, 0.1, 0.2, 0.1, 0.5}
            assert.are.equal(atlas, portrait.atlas)
            assert.are.same(mirrored, {portrait:GetTexCoord()})

            Box(780):Click()
            assert.is_true(portrait == Box(3093).requirementIcons[1])
            assert.are.same(mirrored, {portrait:GetTexCoord()})
            for _, id in ipairs({750, 747, 780, 750}) do
                Box(id):Click()
                assert.are.equal("Chain  /  " .. id, popup.title)
                local icon = Box(3093).requirementIcons[1]
                assert.are.equal(atlas, icon.atlas)
                assert.are.same(mirrored, {icon:GetTexCoord()})
            end
        end)

        it("keeps the clicked box in place on both axes but centers an external open", function()
            fields[10] = {preQuestGroup = {1, 2, 3, 4, 5, 6, 7, 8}}
            for id = 1, 8 do fields[id] = {} end
            for id = 11, 18 do fields[id] = {preQuestSingle = {id - 1}} end
            neededFor.BuildChains(function() end)
            local function Step(id) return {text = tostring(id)} end
            local function Select(id, anchor) diagram.Show(id, {}, {}, Step, Select, anchor) end
            Select(18)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local scroll = popup.scroll
            local function Locate(id)
                for _, box in ipairs(popup.canvas.boxes) do
                    if box.questId == id and box:IsShown() then
                        local x, y = BoxPosition(box)
                        return {x - scroll.scrollX, -y - scroll.scrollY}, box
                    end
                end
                error("Missing quest " .. id)
            end
            scroll:SetHorizontalScroll(275)
            scroll:SetVerticalScroll(100)
            local before, box = Locate(10)
            box:Click()
            local after, selected = Locate(10)
            assert.is_true(selected.isCurrent)
            assert.are.same(before, after)
            assert.are.same({275, 100}, {scroll.scrollX, scroll.scrollY})
            Select(10)
            assert.are.equal(0, scroll.scrollY)
            assert.are_not.equal(275, scroll.scrollX)
        end)

        it("builds each box label once per opening and reuses it on resize", function()
            fields[1], fields[2] = {nextQuestInChain = 2}, {}
            local makeStep = spy.new(function(id) return {text = tostring(id)} end)
            diagram.Show(1, {}, {}, makeStep)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            popup.resizeGrip:OnMouseDown()
            popup:SetWidth(550)
            popup.resizeGrip:OnMouseUp()
            assert.spy(makeStep).was.called(2)
            assert.spy(makeStep).was.called_with(1)
            assert.spy(makeStep).was.called_with(2)
            diagram.Show(2, {}, {}, makeStep)
            assert.spy(makeStep).was.called(4)
            assert.are.equal(2, makeStep.calls[3].vals[1])
        end)

        it("marks a hidden mandatory clause or active quest requirement as incomplete", function()
            fields[12867], fields[13417] = {}, {}
            fields[12869] = {preQuestGroup = {12867, 13417}}
            fields[6921], fields[6922] = {}, {availableStartingWith = 6921}
            hidden[13417], hidden[6921] = true, true
            neededFor.BuildChains(function() end)

            for _, id in ipairs({12869, 6922}) do
                assert.is_true(diagram.HasRelatedQuest(id))
                local graph = diagram.Build(id, {}, {})
                assert.is_true(graph.missingRequirements)
                assert.is_nil(graph.byId[13417])
                assert.is_nil(graph.byId[6921])
                diagram.Show(id, {}, {}, function(questId) return {text = tostring(questId)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                assert.are.equal("Incomplete chain  /  " .. id, popup.title)
            end
            local fromHidden = diagram.Build(6921, {}, {})
            assert.are.equal("startsWith", fromHidden.byId[6922].incoming[1].kind)
            assert.is_nil(fromHidden.missingRequirements)
            for _, blocker in ipairs({13417, 6921}) do hidden[blocker] = nil end
            local andGraph, activeGraph = diagram.Build(12869, {}, {}), diagram.Build(6922, {}, {})
            assert.are.equal("AND", andGraph.byId[12869].incoming[1].from.operator)
            assert.are.equal("startsWith", activeGraph.byId[6922].incoming[1].kind)
            assert.is_nil(andGraph.missingRequirements)
            assert.is_nil(activeGraph.missingRequirements)
        end)

        it("marks an entirely hidden required choice incomplete until a source becomes visible", function()
            fields[302] = {preQuestSingle = {301}}
            fields[1499] = {preQuestSingle = {1470, 1485, 8344}, nextQuestInChain = 794}
            fields[794] = {}
            for _, id in ipairs({301, 1470, 1485, 8344}) do
                fields[id], hidden[id] = {}, true
            end
            neededFor.BuildChains(function() end)

            local function Open(id, expectedTitle)
                diagram.Show(id, {}, {}, function(questId) return {text = tostring(questId)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                assert.are.equal(expectedTitle .. "  /  " .. id, popup.title)
            end
            for _, id in ipairs({302, 1499}) do
                Open(id, "Incomplete chain")
                assert.is_true(diagram.HasRelatedQuest(id))
                local graph = diagram.Build(id, {}, {})
                assert.are.equal(0, #graph.byId[id].incoming)
                assert.is_nil(graph.limited)
            end

            hidden[1485] = nil
            Open(1499, "Chain")
            local graph = diagram.Build(1499, {}, {})
            assert.are.equal(1485, graph.byId[1499].incoming[1].from.id)
            assert.is_nil(graph.missingRequirements)

            -- If the provider has no row at all, the declared requirement is still missing.
            fields[301] = nil
            Open(302, "Incomplete chain")
        end)

        it("keeps the normal title when the only filtered inputs are optional breadcrumbs", function()
            fields[1], fields[2], fields[3] = {breadcrumbs = {2}, nextQuestInChain = 3}, {}, {}
            hidden[2] = true
            neededFor.BuildChains(function() end)

            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            assert.are.equal("Chain  /  1", popup.title)
            assert.is_nil(diagram.Build(1, {}, {}).byId[2])
        end)

        it("distinguishes losing an alternative from losing a mandatory clause", function()
            fields[1], fields[2], fields[3] = {exclusiveTo = {2}}, {exclusiveTo = {1}}, {}
            fields[4] = {preQuestGroup = {1, 3}}
            hidden[1] = true
            neededFor.BuildChains(function() end)

            local graph = diagram.Build(4, {}, {})
            assert.is_nil(graph.missingRequirements)
            assert.are.equal("AND", graph.byId[4].incoming[1].from.operator)
            assert.is_not_nil(graph.byId[2])
            hidden[2] = true
            graph = diagram.Build(4, {}, {})
            assert.is_true(graph.missingRequirements)
            assert.are.equal(3, graph.byId[4].incoming[1].from.id)
        end)

        it("marks diagrams that exceed the quest limit as incomplete", function()
            local ids = {}
            fields[1] = {preQuestGroup = ids}
            for id = 2, 65 do
                fields[id] = {}
                table.insert(ids, id)
            end
            local function Step(id) return {text = tostring(id)} end
            diagram.Show(1, {}, {}, Step)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            assert.are.equal("Incomplete chain  /  1", popup.title)
            assert.are.equal(1, #popup.canvas.boxes)

            table.remove(ids)
            diagram.Show(1, {}, {}, Step)
            assert.are.equal("Chain  /  1", popup.title)
        end)

        it("colors nodes by quest status and updates a follow-up as it unlocks", function()
            fields[1], fields[2] = {nextQuestInChain = 2}, {}
            local function MakeStep(id) return {text = "Quest " .. id} end

            inQuestLog[1] = true
            unavailable[2] = true
            diagram.Show(1, {}, {2}, MakeStep)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local selected, following = unpack(popup.canvas.boxes)
            local gold, green, neutral = {0.26, 0.19, 0.08, 1}, {0.10, 0.24, 0.15, 1}, {0.09, 0.13, 0.18, 1}
            local goldBorder = {0.91, 0.72, 0.35, 1}
            assert.are.same(gold, selected.fill.color)
            assert.are.same(goldBorder, selected.border.color)
            assert.are.equal(3, (select(4, selected.fill:GetPoint(1))))
            assert.are.same({0.27, 0.10, 0.11, 1}, following.fill.color)
            assert.are.same({0.87, 0.32, 0.31, 1}, following.border.color)

            -- A logged quest keeps its gold fill even if an eligibility check would flag it.
            inQuestLog[2] = true
            diagram.RefreshQuestState()
            assert.are.same(gold, following.fill.color)
            assert.are.same(goldBorder, following.border.color)
            assert.are.equal(1, (select(4, following.fill:GetPoint(1))))

            inQuestLog[2] = nil
            Questie.db.char.complete[1] = true
            unavailable[1] = true
            unavailable[2] = nil
            local x, y = popup.scroll:GetHorizontalScroll(), popup.scroll:GetVerticalScroll()
            diagram.RefreshQuestState(1)
            assert.are.same(green, selected.fill.color)
            assert.are.same(neutral, following.fill.color)
            assert.are.equal(x, popup.scroll:GetHorizontalScroll())
            assert.are.equal(y, popup.scroll:GetVerticalScroll())
            assert.are.same({0.35, 0.82, 0.38, 1}, selected.border.color)
            assert.are.same({0.32, 0.41, 0.51, 1}, following.border.color)
            local _, _, _, selectedInset = selected.fill:GetPoint(1)
            local _, _, _, followingInset = following.fill:GetPoint(1)
            assert.are.equal(3, selectedInset)
            assert.are.equal(1, followingInset)

            -- A repeatable turn-in may still be in the client log and not count as completed.
            inQuestLog[2] = true
            Questie.db.char.complete[2] = false
            diagram.RefreshQuestState(2)
            assert.are.same(neutral, following.fill.color)
        end)

        it("makes the selected outline three pixels thick without changing available or breadcrumb colors", function()
            fields[1] = {breadcrumbs = {2}, nextQuestInChain = 3}
            fields[2] = {breadcrumbForQuestId = 1}
            fields[3] = {preQuestSingle = {1}}
            neededFor.BuildChains(function() end)
            local function Step(id) return {text = tostring(id)} end
            local function Select(id, anchor) diagram.Show(id, {}, {}, Step, Select, anchor) end
            Select(1)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local slate, blue = {0.32, 0.41, 0.51, 1}, {0.50, 0.75, 0.93, 1}
            local function CheckOutlines(selected)
                for _, box in ipairs(popup.canvas.boxes) do
                    assert.are.same(box.questId == 2 and blue or slate, box.border.color)
                    assert.are.equal(box.questId == selected and 3 or 1, (select(4, box.fill:GetPoint(1))))
                end
            end
            CheckOutlines(1)
            for _, id in ipairs({2, 3, 1}) do
                for _, box in ipairs(popup.canvas.boxes) do
                    if box.questId == id then
                        box:Click()
                        break
                    end
                end
                CheckOutlines(id)
            end
        end)

        it("keeps all four edges of adjacent boxes visible at fractional scales while resizing", function()
            fields[1] = {}
            fields[2], fields[3] = {preQuestSingle = {1}}, {preQuestSingle = {1}}
            neededFor.BuildChains(function() end)
            local function Step(id) return {text = tostring(id)} end
            diagram.Show(2, {}, {}, Step)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local function CheckEdges(box, pixels)
                for _, texture in ipairs({box.border, box.fill}) do
                    assert.is_false(texture.snapToPixelGrid)
                    assert.are.equal(0, texture.snappingBias)
                end
                local _, _, _, left, top = box.fill:GetPoint(1)
                local _, _, _, right, bottom = box.fill:GetPoint(2)
                local inset = pixels / box:GetEffectiveScale()
                assert.are.same({inset, -inset, -inset, inset}, {left, top, right, bottom})
            end
            for _, sample in ipairs({{0.4, 1}, {0.7, 1}, {1.2, 1}, {1.6, 2}}) do
                local scale, normalPixels = unpack(sample)
                local selectedPixels = math.max(3, math.floor(3 * scale + 0.5))
                for _, box in ipairs(popup.canvas.boxes) do box.effectiveScale = scale end
                diagram.Show(2, {}, {}, Step)
                for _, width in ipairs({621, 622, 623}) do
                    popup.scroll:SetSize(width, width - 220)
                    for _, box in ipairs(popup.canvas.boxes) do
                        CheckEdges(box, box.isCurrent and selectedPixels or normalPixels)
                    end
                end
                Questie.db.char.complete[2] = true
                diagram.RefreshQuestState(2)
                CheckEdges(popup.canvas.boxes[1], selectedPixels)
                Questie.db.char.complete[2] = nil
            end
        end)

        it("refreshes all Call of Earth variants in place after the game's completion list catches up", function()
            fields[1517], fields[1519], fields[1520] = {}, {}, {}
            fields[1518] = {preQuestSingle = {1517, 1519, 1520}}
            neededFor.BuildChains(function() end)
            diagram.Show(1517, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local boxes = {}
            for _, box in ipairs(popup.canvas.boxes) do
                boxes[box.questId] = box
                box.border.SetColorTexture = function(texture, ...) texture.color = {...} end
            end
            local x, y = popup.scroll:GetHorizontalScroll(), popup.scroll:GetVerticalScroll()
            local green = {0.35, 0.82, 0.38, 1}
            Questie.db.char.complete[1517] = true
            diagram.RefreshQuestState(1517)
            assert.are.same(green, boxes[1517].border.color)
            local slate = {0.32, 0.41, 0.51, 1}
            assert.are.same(slate, boxes[1519].border.color)
            assert.are.same(slate, boxes[1520].border.color)

            dofile("Modules/Quest/CompletedQuests.lua")
            local completed = QuestieLoader:ImportModule("CompletedQuests")
            completed.Initialize(diagram.RefreshQuestState)
            QuestieLoader:ImportModule("QuestieCompat").GetQuestsCompleted = function() return {[1519] = true, [1520] = true} end
            QuestieLoader:ImportModule("ActiveQuests").Get = function() return nil end
            local available = QuestieLoader:ImportModule("AvailableQuests")
            available.RemoveQuest = function() end
            available.CalculateAndDrawAll = function() end
            local isOnQuest = require("luassert.stub")(C_QuestLog, "IsOnQuest", function() return false end)
            completed.Update()
            isOnQuest:revert()

            for _, id in ipairs({1517, 1519, 1520}) do
                assert.are.same(green, boxes[id].border.color)
                assert.are.same({0.10, 0.24, 0.15, 1}, boxes[id].fill.color)
            end
            assert.are.same(slate, boxes[1518].border.color)
            assert.are.same({x, y}, {popup.scroll:GetHorizontalScroll(), popup.scroll:GetVerticalScroll()})
        end)

        it("draws the four quest status boxes separately from equal-thickness connection samples", function()
            fields[1], fields[2] = {childQuests = {2}}, {}
            local scale = 0.7
            local createFrame = CreateFrame
            _G.CreateFrame = function(...)
                local frame = createFrame(...)
                frame.effectiveScale = scale
                return frame
            end
            diagram.Show(1, {}, {}, function(id) return {text = "Quest " .. id} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            popup:SetWidth(1200)
            local wideHeight = popup.legend:GetHeight()
            popup:SetWidth(550) -- Wrap the legend so the swatches render on different rows.
            assert.is_true(popup.legend:GetHeight() > wideHeight)
            local labels = ui.FindAll(popup.legend, function(frame) return frame:IsObjectType("FontString") end)
            local names, samples = {}, {}
            local boxColors = {
                Available = {{0.32, 0.41, 0.51, 1}, {0.09, 0.13, 0.18, 1}},
                Active = {{0.91, 0.72, 0.35, 1}, {0.26, 0.19, 0.08, 1}},
                Completed = {{0.35, 0.82, 0.38, 1}, {0.10, 0.24, 0.15, 1}},
                Unavailable = {{0.87, 0.32, 0.31, 1}, {0.27, 0.10, 0.11, 1}},
            }
            for _, label in ipairs(labels) do
                local name = label:GetText()
                names[#names + 1] = name
                local marks = ui.FindAll(label:GetParent(), function(frame) return frame:IsObjectType("Texture") end)
                if boxColors[name] then
                    assert.are.equal(2, #marks)
                    assert.are.same(boxColors[name], {marks[1].color, marks[2].color})
                    assert.are.same({16, 12}, {marks[1]:GetParent():GetSize()})
                else
                    local widths = {}
                    for _, mark in ipairs(marks) do
                        assert.are.equal(1, mark:GetHeight() * scale)
                        assert.is_false(mark.snapToPixelGrid)
                        assert.are.equal(0, mark.snappingBias)
                        widths[#widths + 1] = mark:GetWidth()
                    end
                    samples[#samples + 1] = widths
                end
            end
            assert.are.same({
                "Available", "Active", "Completed", "Unavailable",
                "Pre Quests", "Breadcrumb Quests", "Parent to child quest", "in your quest log or finished", "At least one", "Exactly one",
            }, names)
            local _, _, _, _, lastBoxY = labels[4]:GetParent():GetPoint(1)
            local _, _, _, _, firstLineY = labels[5]:GetParent():GetPoint(1)
            assert.is_true(firstLineY < lastBoxY)
            assert.are.same({{32}, {32}, {32}, {32}, {2, 2, 2, 2, 2, 2}, {7, 7, 7}}, samples)
            assert.is_nil(popup.footerText)

            local wires = popup.canvas.wires
            assert.are.equal(2, wires.used) -- A stem and one arrowhead
            assert.are.same({0.78, 0.57, 0.95, 1}, wires.textures[1].color)
            assert.are.same(wires.textures[1].color, wires.textures[2].vertexColor)
        end)

        it("opens above Journey and draws the selected quest and its breadcrumb", function()
            fields[1], fields[2] = {breadcrumbs = {2}}, {}
            local windows = QuestieLoader:ImportModule("QuestieOptionsWindow")
            local journey = windows.Create({
                name = "QuestieJourneyFrame", title = "Journey", strata = "FULLSCREEN_DIALOG", width = 800, height = 500,
            })
            journey:Show()

            diagram.Show(1, {}, {}, function(id) return {text = "Quest " .. id} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]

            assert.is_true(popup:IsShown())
            assert.are.equal(journey.frameStrata, popup.frameStrata)
            assert.is_true(popup:GetFrameLevel() > journey:GetFrameLevel())
            assert.are.equal("Quest 1", popup.canvas.boxes[1].label.text)
            assert.are.same({0.50, 0.75, 0.93, 1}, popup.canvas.boxes[2].border.color)

            local _, _, _, questX, questY = popup.canvas.boxes[1]:GetPoint(1)
            local _, _, _, crumbX, crumbY = popup.canvas.boxes[2]:GetPoint(1)
            assert.are.equal(questX, crumbX)
            assert.is_true(crumbY > questY)
            local wires = popup.canvas.wires.textures
            assert.are.equal(2, popup.canvas.wires.used)
            assert.are.same({0.50, 0.75, 0.93, 1}, wires[1].color)
            local stem, arrow = unpack(wires)
            local _, _, _, stemX, stemY = stem:GetPoint(1)
            local _, _, _, arrowX, arrowY = arrow:GetPoint(1)
            assert.are.equal("Interface\\AddOns\\Questie\\Icons\\Journey\\chain-arrow.png", arrow:GetTexture())
            assert.are.same(stem.color, arrow.vertexColor)
            assert.are.equal(stemX + stem:GetWidth() / 2, arrowX + arrow:GetWidth() / 2)
            assert.are.equal(stemY - stem:GetHeight(), arrowY)
            assert.are.equal(questY, arrowY - arrow:GetHeight())
        end)

        it("clears the arrow tint when the same texture becomes a wire", function()
            fields[1], fields[2] = {breadcrumbs = {2}}, {}
            fields[3], fields[4], fields[5] = {preQuestGroup = {4, 5}}, {}, {}
            local function Step(id) return {text = tostring(id)} end
            diagram.Show(1, {}, {}, Step)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local texture = popup.canvas.wires.textures[2]
            assert.are.same({0.50, 0.75, 0.93, 1}, texture.vertexColor)
            diagram.Show(3, {}, {}, Step)
            assert.are.equal(texture, popup.canvas.wires.textures[2])
            assert.are.same({1, 1, 1, 1}, texture.vertexColor)
            assert.are.same({0.91, 0.72, 0.35, 1}, texture.color)
        end)

        it("discards pending draws when Journey closes and can open again", function()
            fields[1] = {}
            local pending
            neededFor.WhenChainsBuilt = function(callback) pending = callback end
            local function Step(id) return {text = tostring(id)} end
            diagram.Show(1, {}, {}, Step)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            diagram.Hide()
            assert.is_false(popup:IsShown())
            assert.is_nil(popup.chainRequest)
            pending()
            assert.are.equal(0, #popup.canvas.boxes)
            diagram.Show(1, {}, {}, Step)
            pending()
            assert.is_true(popup:IsShown())
            assert.are.equal(1, #popup.canvas.boxes)
        end)

        it("keeps map-hidden quests when they are prerequisites", function()
            QuestieLoader:ImportModule("QuestieQuestBlacklist").HIDE_ON_MAP = "HIDE_ON_MAP"
            fields[1], fields[2], fields[3] = {preQuestGroup = {2, 3}}, {}, {}
            hidden[1], hidden[3] = "HIDE_ON_MAP", "HIDE_ON_MAP"
            assert.is_true(diagram.CanShow(1))
            assert.is_false(diagram.CanShow(404))
            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            assert.are.equal(3, #popup.canvas.boxes)
            assert.are.equal("1", popup.canvas.boxes[1].label.text)
            assert.are.equal("2", popup.canvas.boxes[2].label.text)
            hidden[1] = true
            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            assert.is_true(popup:IsShown())
            assert.is_true(popup.canvas.boxes[3]:IsShown())
        end)

        it("has a resize grip like the Journey window", function()
            fields[1], fields[2] = {}, {}
            diagram.Show(1, {}, {}, function(id) return {text = "Quest " .. id} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local grip = ui.FindByTemplate(popup, "PanelResizeButtonTemplate")[1]

            assert.are.equal(popup, grip.target)
            assert.are_same({550, 400}, {grip.minWidth, grip.minHeight})
        end)

        local function GetDiagramBounds(canvas)
            local left, right, top = math.huge, -math.huge, math.huge
            local function Include(region)
                local _, _, _, x, y = region:GetPoint(1)
                left, right = math.min(left, x), math.max(right, x + region:GetWidth())
                top = math.min(top, -y)
            end
            for _, box in ipairs(canvas.boxes) do
                if box:IsShown() then Include(box) end
            end
            for index = 1, canvas.wires.used do Include(canvas.wires.textures[index]) end
            return left, right, top
        end

        it("centers the whole diagram horizontally and starts it near the top", function()
            fields[1] = {nextQuestInChain = 2}
            fields[2], fields[3] = {preQuestSingle = {1}}, {preQuestSingle = {1}}
            fields[10] = {preQuestGroup = {11, 12, 13, 14, 15, 16}}
            for id = 11, 16 do fields[id] = {} end
            neededFor.BuildChains(function() end)

            for _, questId in ipairs({1, 10, 3}) do
                diagram.Show(questId, {}, {}, function(id) return {text = tostring(id)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                local scroll, canvas = popup.scroll, popup.canvas
                local left, right, top = GetDiagramBounds(canvas)
                assert.is_true(left >= 0 and right <= canvas:GetWidth())
                local _, _, _, offset = canvas:GetPoint(1)
                assert.are.equal(scroll:GetWidth() / 2, (left + right) / 2 + offset - scroll.scrollX)
                assert.are.equal(20, top)
                assert.are.equal(0, scroll.scrollY)
                assert.are.equal(questId == 10, scroll.scrollX > 0)
            end
        end)

        it("finishes positioning when measuring the viewport triggers a size change", function()
            fields[1] = {}
            for id = 2, 6 do fields[id] = {preQuestSingle = {id - 1}} end
            neededFor.BuildChains(function() end)
            local createFrame = CreateFrame
            local pendingSize = {620, 420}
            _G.CreateFrame = function(frameType, ...)
                local frame = createFrame(frameType, ...)
                if frameType == "ScrollFrame" then
                    frame:SetVerticalScroll(0)
                    frame.UpdateScrollChildRect = spy.new(frame.UpdateScrollChildRect)
                    local getSize = frame.GetSize
                    frame.GetSize = function(self)
                        -- WoW can resolve the anchored frame's size and fire OnSizeChanged inside GetSize.
                        if pendingSize then
                            local size = pendingSize
                            pendingSize = nil
                            self:SetSize(unpack(size))
                        end
                        return getSize(self)
                    end
                end
                return frame
            end

            diagram.Show(6, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local scroll, selected = popup.scroll, popup.canvas.boxes[1]
            local function AssertView(width, height)
                local x, y = BoxPosition(selected)
                assert.are.equal(width / 2, x + selected:GetWidth() / 2 - scroll.scrollX)
                assert.are.equal(height - 20, -y + selected:GetHeight() - scroll.scrollY)
            end
            AssertView(620, 420)
            assert.spy(scroll.UpdateScrollChildRect).was.called(1)

            pendingSize = {650, 470}
            scroll:SetWidth(640)
            AssertView(650, 470)
            assert.spy(scroll.UpdateScrollChildRect).was.called(2)
        end)

        it("recenters a narrow diagram and rewraps the same legend items on resize", function()
            fields[1] = {}
            ui.stringWidth = 120
            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local legend = popup.legend
            local height, count = legend:GetHeight(), #legend.children
            for _, width in ipairs({550, 960}) do
                popup.resizeGrip:OnMouseDown()
                popup:SetWidth(width)
                popup.scroll:SetSize(width - 24, width - 100) -- FakeUI does not resize anchored children
                assert.are.equal(width == 550, legend:GetHeight() > height)
                assert.are.equal(count, #legend.children)
                local box = popup.canvas.boxes[1]
                local x, y = BoxPosition(box)
                assert.are.equal(popup.scroll:GetWidth() / 2, x + box:GetWidth() / 2)
                assert.are.equal(-20, y)
                assert.are.equal(0, popup.scroll.scrollY)
                popup.resizeGrip:OnMouseUp()
            end
        end)

        it("restores the default size and reflows the diagram when the grip is double-clicked", function()
            fields[1] = {}
            ui.stringWidth = 120
            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local grip = popup.resizeGrip
            local defaultWidth, defaultHeight = popup:GetSize()
            local legendHeight = popup.legend:GetHeight()
            popup:HookScript("OnSizeChanged", function(_, width, height)
                -- FakeUI does not resize anchored children.
                popup.scroll:SetSize(width - 24, height - 100)
            end)
            grip:OnMouseDown()
            popup:SetSize(550, 400)
            grip:OnMouseUp()
            assert.is_true(popup.legend:GetHeight() > legendHeight)

            grip.scripts.OnDoubleClick(grip)

            assert.are.same({defaultWidth, defaultHeight}, {popup:GetSize()})
            assert.are.equal(legendHeight, popup.legend:GetHeight())
            local box = popup.canvas.boxes[1]
            local x = BoxPosition(box)
            assert.are.equal(popup.scroll:GetWidth() / 2, x + box:GetWidth() / 2)
        end)

        it("recenters horizontally on resize while preserving vertical pan until a double click", function()
            fields[10] = {preQuestGroup = {1, 2, 3, 4, 5, 6, 7, 8}}
            for id = 1, 8 do fields[id] = {} end
            for id = 11, 18 do fields[id] = {preQuestSingle = {id - 1}} end
            diagram.Show(18, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local scroll = popup.scroll
            local defaultX, defaultY = scroll.scrollX, scroll.scrollY
            local defaultWidth, defaultHeight = scroll:GetSize()
            local selected = popup.canvas.boxes[1]
            local _, _, _, _, selectedY = selected:GetPoint(1)
            assert.are.equal("18", selected.label.text)
            assert.is_true(defaultY > 0)
            assert.are.equal(defaultHeight - 20, -selectedY + selected:GetHeight() - defaultY)
            scroll:SetHorizontalScroll(500)
            scroll:SetVerticalScroll(300)
            for _, width in ipairs({800, 1350}) do
                popup.resizeGrip:OnMouseDown()
                popup:SetSize(width + 24, width - 100)
                scroll:SetSize(width, width - 200)
                popup.resizeGrip:OnMouseUp()
                local selectedX = BoxPosition(selected)
                assert.are.equal(width / 2, selectedX + selected:GetWidth() / 2 - scroll.scrollX)
                assert.are.equal(math.min(300, scroll:GetVerticalScrollRange()), scroll.scrollY)
            end
            popup:HookScript("OnSizeChanged", function()
                scroll:SetSize(defaultWidth, defaultHeight)
            end)
            popup.resizeGrip.scripts.OnDoubleClick(popup.resizeGrip)
            assert.are.same({defaultX, defaultY}, {scroll.scrollX, scroll.scrollY})
        end)

        it("centers Plainstrider Menace's visible quests as its lower branch moves into view on resize", function()
            local route = {861, 860, 844, 845, 903, 881, 905, 3261, 882, 907, 913, 874, 873}
            fields[861] = {nextQuestInChain = 860}
            fields[860] = {preQuestSingle = {861}, breadcrumbForQuestId = 844}
            fields[844] = {breadcrumbs = {860}, nextQuestInChain = 845}
            for index = 4, #route do
                fields[route[index]] = {preQuestSingle = {route[index - 1]}, nextQuestInChain = route[index + 1]}
            end
            fields[6382] = {preQuestSingle = {882}}
            neededFor.BuildChains(function() end)

            diagram.Show(844, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local scroll, main, side = popup.scroll
            for _, box in ipairs(popup.canvas.boxes) do
                if box.label.text == "844" then main = box end
                if box.label.text == "6382" then side = box end
            end
            local function Center(box)
                local x = BoxPosition(box)
                return x + box:GetWidth() / 2 - scroll.scrollX
            end
            assert.are.equal(scroll:GetWidth() / 2, Center(main))
            assert.are.equal(0, scroll.scrollY)

            for _, size in ipairs({{530, 400}, {900, 1100}, {670, 540}}) do
                local width, height = unpack(size)
                popup.resizeGrip:OnMouseDown()
                popup:SetSize(width + 24, height + 100)
                scroll:SetSize(width, height)
                popup.resizeGrip:OnMouseUp()

                local _, _, _, _, sideY = side:GetPoint(1)
                local center = -sideY < height and (Center(main) + Center(side)) / 2 or Center(main)
                assert.are.equal(width / 2, center)
                assert.are.equal(0, scroll.scrollY)
            end
        end)

        it("keeps an outer prerequisite in view when the centered graph is wider than the window", function()
            fields[10] = {preQuestGroup = {1, 2, 3, 4, 5, 6, 7, 8}}
            for id = 1, 8 do fields[id] = {} end
            for _, selected in ipairs({1, 8}) do
                diagram.Show(selected, {}, {}, function(id) return {text = tostring(id)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                local box, scroll = popup.canvas.boxes[1], popup.scroll
                assert.are.equal(tostring(selected), box.label.text)
                local x = BoxPosition(box)
                assert.is_true(scroll:GetHorizontalScrollRange() > 0)
                assert.is_true(x >= scroll.scrollX and x + box:GetWidth() <= scroll.scrollX + scroll:GetWidth())
                assert.are.equal(selected == 1, x + box:GetWidth() / 2 - scroll.scrollX < scroll:GetWidth() / 2)

                popup.resizeGrip:OnMouseDown()
                popup:SetWidth(960)
                scroll:SetWidth(936)
                popup.resizeGrip:OnMouseUp()
                x = BoxPosition(box)
                assert.is_true(x >= scroll.scrollX and x + box:GetWidth() <= scroll.scrollX + scroll:GetWidth())
            end
        end)

        it("keeps the Hunt chain on the centerline with class notes on either side", function()
            fields[747] = {nextQuestInChain = 750}
            fields[750] = {preQuestSingle = {747}, nextQuestInChain = 780}
            fields[780] = {preQuestSingle = {750}}
            for id = 3091, 3094 do fields[id] = {preQuestSingle = {747}} end
            neededFor.BuildChains(function() end)

            for _, hideLastNote in ipairs({false, true}) do
                hidden[3094] = hideLastNote
                diagram.Show(747, {}, {750, 780}, function(id) return {text = tostring(id)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                local root = popup.canvas.boxes[1]
                local _, _, _, rootX = root:GetPoint(1)
                local axis = rootX + root:GetWidth() / 2
                local left, right = 0, 0
                for _, box in ipairs(popup.canvas.boxes) do
                    if box:IsShown() then
                        local _, _, _, x = box:GetPoint(1)
                        local offset = x + box:GetWidth() / 2 - axis
                        if tonumber(box.label.text) < 3091 then
                            assert.are.equal(0, offset)
                        elseif offset < 0 then
                            left = left + 1
                        elseif offset > 0 then
                            right = right + 1
                        end
                    end
                end
                assert.are.equal(hideLastNote and 3 or 4, left + right)
                assert.is_true(math.abs(left - right) <= 1)

                local straightLength = 0
                for _, wire in ipairs(popup.canvas.wires.textures) do
                    local _, _, _, x = wire:GetPoint(1)
                    if wire:IsShown() and x == axis and wire:GetWidth() == 2 and wire:GetHeight() > 8 then
                        straightLength = straightLength + wire:GetHeight()
                    end
                end
                assert.are.equal(2 * (52 - 8), straightLength) -- Row gaps minus arrowheads.
            end
        end)

        it("follows the explicit continuation at a fork with a longer side branch", function()
            fields[10] = {nextQuestInChain = 11}
            fields[11] = {preQuestSingle = {10}}
            fields[20] = {preQuestSingle = {10}, nextQuestInChain = 21}
            fields[21] = {preQuestSingle = {20}, nextQuestInChain = 22}
            fields[22] = {preQuestSingle = {21}}
            neededFor.BuildChains(function() end)

            diagram.Show(10, {}, {11}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local offsets = {}
            for _, box in ipairs(popup.canvas.boxes) do
                local _, _, _, x = box:GetPoint(1)
                offsets[tonumber(box.label.text)] = x
            end
            assert.are.equal(offsets[10], offsets[11])
            for id = 20, 22 do assert.is_not_nil(offsets[id]) end
            assert.are_not.equal(offsets[10], offsets[20])
            assert.are.equal(offsets[20], offsets[21])
            assert.are.equal(offsets[20], offsets[22])
        end)

        local function AssertNoCrossings(wires)
            local horizontal, vertical = {}, {}
            for index = 1, wires.used do
                local texture = wires.textures[index]
                local _, _, _, x, y = texture:GetPoint(1)
                local width, height = texture:GetWidth(), texture:GetHeight()
                if width > 2 and height == 2 then
                    table.insert(horizontal, {x = x, lastX = x + width, y = -y})
                elseif width == 2 and height > 2 then
                    table.insert(vertical, {x = x, y = -y, lastY = -y + height})
                end
            end
            for _, across in ipairs(horizontal) do
                for _, down in ipairs(vertical) do
                    local crosses = across.x < down.x and down.x < across.lastX
                        and down.y < across.y and across.y < down.lastY
                    assert.is_false(crosses)
                end
            end
        end

        local function ShowGraph(currentId, previous, following, makeStep)
            local build, graph = diagram.Build
            diagram.Build = function(...)
                graph = build(...)
                return graph
            end
            diagram.Show(currentId, previous or {}, following or {}, makeStep or function(id) return {text = tostring(id)} end)
            diagram.Build = build
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            return graph, popup.canvas, popup
        end

        it("updates the viewport throughout a drag without rerouting or rebuilding boxes", function()
            fields[1], fields[2] = {nextQuestInChain = 2}, {}
            local graph, canvas, popup = ShowGraph(1)
            local points, box = graph.edges[1].points, canvas.boxes[1]
            local hide = spy.new(function() end)
            box:HookScript("OnHide", hide)
            popup.resizeGrip:OnMouseDown()
            for _, width in ipairs({940, 550, 760}) do
                popup:SetWidth(width)
                popup.scroll:SetWidth(width - 24)
                local x = BoxPosition(box)
                assert.are.equal((width - 24) / 2, x + box:GetWidth() / 2)
                assert.are.equal(points, graph.edges[1].points)
            end
            popup.resizeGrip:OnMouseUp()
            assert.spy(hide).was.not_called()
        end)

        it("opens the Forever replacements and draws one connected node per step", function()
            LoadForeverBlacklist()
            for _, id in ipairs({8906, 84148}) do
                fields[id] = {nextQuestInChain = 8922, objectives = {[3] = {{21928}}}}
            end
            fields[8922] = {preQuestSingle = {8906, 84148}, nextQuestInChain = 8938}
            for _, id in ipairs({8938, 84172}) do
                fields[id] = {preQuestSingle = {8922}, nextQuestInChain = 8930, objectives = {[3] = {{16680}, {16676}}}}
            end
            fields[8930] = {preQuestSingle = {8938, 84172}}
            for oldId, replacementId in pairs({[8906] = 84148, [8938] = 84172}) do
                local graph, canvas = ShowGraph(oldId, {}, {8938, 8930})
                assert.is_true(diagram.HasRelatedQuest(oldId))
                assert.are.equal(4, #graph.nodes)
                assert.are.equal(3, #graph.edges)
                assert.are.equal(graph.byId[84148], graph.byId[8922].incoming[1].from)
                assert.are.equal(graph.byId[8922], graph.byId[84172].incoming[1].from)
                assert.are.equal(graph.byId[84172], graph.byId[8930].incoming[1].from)
                assert.is_nil(graph.byId[8906])
                assert.is_nil(graph.byId[8938])
                for _, box in ipairs(canvas.boxes) do
                    if box.isCurrent then assert.are.equal(replacementId, box.questId) end
                end
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                assert.are.equal("Chain  /  " .. replacementId, popup.title)
            end

            Questie.IsForever = false
            neededFor.BuildChains(function() end)
            local graph = ShowGraph(8906)
            assert.is_not_nil(graph.byId[8906])
        end)

        it("centers ordinary parallel prerequisites around their split and merge", function()
            fields[5154] = {}
            fields[5210] = {preQuestSingle = {5154}, nextQuestInChain = 5181}
            fields[5168] = {preQuestSingle = {5210}}
            fields[5181] = {preQuestSingle = {5210}}
            fields[5206] = {preQuestGroup = {5168, 5181}}
            neededFor.BuildChains(function() end)

            for _, selected in ipairs({5210, 5168, 5181, 5206}) do
                local graph, canvas = ShowGraph(selected)
                local left, right = graph.byId[5168], graph.byId[5181]
                local axis = graph.byId[5210].x + graph.byId[5210].width / 2
                assert.are.equal(left.y, right.y)
                assert.are.equal(axis, (left.x + right.x + left.width) / 2)
                assert.are.equal(axis, graph.byId[5206].incoming[1].exitX)
                assert.are.equal(axis, graph.forks[1].x)
                assert.are.equal(axis, (graph.forks[1].left + graph.forks[1].right) / 2)
                AssertNoCrossings(canvas.wires)
            end
        end)

        it("centers each tier of a multi-step parallel branch", function()
            fields[10] = {nextQuestInChain = 20}
            for _, start in ipairs({20, 30, 40}) do
                fields[start] = {preQuestSingle = {10}, nextQuestInChain = start + 1}
                fields[start + 1] = {preQuestSingle = {start}}
            end
            fields[50] = {preQuestGroup = {21, 31, 41}}
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(10)
            local axis = graph.byId[10].x
            for _, tier in ipairs({{20, 30, 40}, {21, 31, 41}}) do
                table.sort(tier, function(a, b) return graph.byId[a].x < graph.byId[b].x end)
                local left, middle, right = graph.byId[tier[1]], graph.byId[tier[2]], graph.byId[tier[3]]
                assert.are.equal(left.y, right.y)
                assert.are.equal(axis, (left.x + right.x) / 2)
                assert.are.equal(axis, middle.x)
            end
            for _, id in ipairs({20, 30, 40}) do
                assert.are.equal(graph.byId[id].x, graph.byId[id + 1].x)
            end
        end)

        it("centers a fork of terminal siblings despite an explicit next quest", function()
            fields[10] = {nextQuestInChain = 20}
            fields[20] = {preQuestSingle = {10}}
            fields[30] = {preQuestSingle = {10}}
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(10)
            assert.are.equal(graph.byId[10].x, (graph.byId[20].x + graph.byId[30].x) / 2)
        end)

        it("marks profession requirements that apply to only some steps", function()
            local professions = QuestieLoader:ImportModule("QuestieProfessions")
            local engineering = professions.professionKeys.ENGINEERING
            fields[705] = {nextQuestInChain = 1559}
            fields[1559] = {preQuestSingle = {705}, requiredSkill = {engineering, 1}}
            neededFor.BuildChains(function() end)

            local _, canvas = ShowGraph(1559)
            local recipe, pearls = canvas.boxes[1], canvas.boxes[2]
            assert.are.equal(1559, recipe.questId)
            assert.are.equal("Interface\\Icons\\trade_engineering", recipe.requirementIcons[1]:GetTexture())
            assert.is_true(recipe.requirementIcons[1]:IsShown())
            assert.are.equal(0, #pearls.requirementIcons)

            fields[705].requiredRanks = {{engineering, 1}}
            fields[1559].requiredSkill = nil
            fields[1559].requiredSpecialization = professions.specializationKeys.ENGINEERING_GNOMISH
            ShowGraph(1559)
            assert.is_false(recipe.requirementIcons[1]:IsShown())

            fields[705].requiredRanks = {{engineering, -1}}
            ShowGraph(1559)
            assert.is_true(recipe.requirementIcons[1]:IsShown())
            assert.are.equal(0, #pearls.requirementIcons)
        end)

        it("shows race and class icons only when their requirements vary across the diagram", function()
            _G.C_CreatureInfo = {
                GetRaceInfo = function(id)
                    local token = ({[2] = "Orc", [8] = "Troll"})[id]
                    return token and {raceName = token, clientFileString = token}
                end,
                GetClassInfo = function(id)
                    local token = ({[7] = "SHAMAN", [8] = "MAGE"})[id]
                    return token and {classFile = token}
                end,
            }
            ui.atlases = {["raceicon-troll-male"] = {}, ["classicon-shaman"] = {}, ["classicon-mage"] = {}}
            fields[788] = {requiredRaces = HORDE, requiredClasses = 64}
            fields[3084] = {preQuestSingle = {788}, requiredRaces = 128, requiredClasses = 64}
            fields[3089] = {preQuestSingle = {788}, requiredRaces = 2, requiredClasses = 64}
            fields[4000] = {}
            player.HasRequiredClass = function(mask) return mask == 64 or mask == 128 end
            player.faction = "Horde"
            neededFor.BuildChains(function() end)

            local _, canvas = ShowGraph(788)
            local boxes = {}
            for _, box in ipairs(canvas.boxes) do boxes[box.questId] = box end
            assert.are.equal(0, #boxes[788].requirementIcons)
            assert.are.equal("raceicon-troll-male", boxes[3084].requirementIcons[1].atlas)
            assert.are.equal("Interface\\Icons\\Achievement_Character_orc_Male", boxes[3089].requirementIcons[1]:GetTexture())
            assert.are.equal(1, #boxes[3084].requirementIcons)
            assert.are.equal(1, #boxes[3089].requirementIcons)

            fields[3089].requiredClasses = 128
            ShowGraph(788)
            assert.is_true(boxes[788].requirementIcons[1]:IsShown())
            for id, classAtlas in pairs({[3084] = "classicon-shaman", [3089] = "classicon-mage"}) do
                local race, class = unpack(boxes[id].requirementIcons)
                local point, raceX, raceY = race:GetPoint(1)
                local _, classX, classY = class:GetPoint(1)
                assert.are.equal("TOPRIGHT", point)
                assert.are.equal(-7, classX)
                assert.is_true(raceX < classX)
                assert.are.equal(raceY, classY)
                assert.are.equal(classAtlas, class.atlas)
                boxes[id]:GetScript("OnEnter")(boxes[id])
                assert.are.equal(tostring(id), GameTooltip:GetText())
                assert.is_nil(GameTooltip.lines)
            end

            fields[3089].requiredClasses = nil
            ShowGraph(788)
            assert.is_true(boxes[788].requirementIcons[1]:IsShown())
            assert.are.equal("classicon-shaman", boxes[3084].requirementIcons[2].atlas)
            assert.is_false(boxes[3089].requirementIcons[2]:IsShown())

            fields[788].requiredRaces = 128
            fields[3089].requiredRaces = 128
            local _, reused = ShowGraph(3084)
            assert.are.equal("classicon-shaman", reused.boxes[1].requirementIcons[1].atlas)
            local extra = reused.boxes[1].requirementIcons[2]
            assert.is_true(not extra or not extra:IsShown())

            -- The same multi-class requirement on every step is also redundant.
            for _, id in ipairs({788, 3084, 3089}) do fields[id].requiredClasses = 64 + 128 end
            player.HasRequiredClass = function() return true end
            ShowGraph(3084)
            for _, box in ipairs(reused.boxes) do
                for _, icon in ipairs(box.requirementIcons) do assert.is_false(icon:IsShown()) end
            end
            ShowGraph(4000)
            assert.is_false(reused.boxes[1].requirementIcons[1]:IsShown())
        end)

        it("shows every class bit supplied by the provider when the client knows its icon", function()
            _G.C_CreatureInfo = {GetClassInfo = function(id)
                return id == 13 and {classFile = "EXAMPLE"}
            end}
            ui.atlases = {["classicon-example"] = {}}
            player.HasRequiredClass = function() return true end
            fields[1], fields[2] = {}, {preQuestSingle = {1}, requiredClasses = 2^12}
            neededFor.BuildChains(function() end)
            local _, canvas = ShowGraph(2)
            assert.are.equal("classicon-example", canvas.boxes[1].requirementIcons[1].atlas)
        end)

        it("shows the Rethban race restrictions without repeating the chain's Alliance crest", function()
            local races = {[1] = "Human", [3] = "Dwarf", [4] = "NightElf", [7] = "Gnome"}
            _G.C_CreatureInfo = {GetRaceInfo = function(id) return {clientFileString = races[id]} end}
            ui.atlases = {}
            for _, race in pairs(races) do ui.atlases["raceicon-" .. race:lower() .. "-male"] = {} end
            Questie.icons.faction_alliance = "Alliance crest"
            fields[1782] = {requiredRaces = ALLIANCE}
            fields[1700] = {requiredRaces = 1, preQuestSingle = {1782}, breadcrumbForQuestId = 1705}
            fields[1704] = {requiredRaces = 4 + 64, preQuestSingle = {1782}, breadcrumbForQuestId = 1708}
            fields[1703] = {requiredRaces = 8, preQuestSingle = {1782}, breadcrumbForQuestId = 1710}
            for _, id in ipairs({1705, 1708, 1710}) do fields[id] = {requiredRaces = ALLIANCE, preQuestSingle = {1782}} end
            neededFor.BuildChains(function() end)

            for _, faction in ipairs({"Horde", "Alliance"}) do
                player.faction = faction
                local _, canvas = ShowGraph(1782)
                local pictures = {}
                for _, box in ipairs(canvas.boxes) do
                    assert.is_false(box.factionIcon:IsShown())
                    local icons = {}
                    for _, icon in ipairs(box.requirementIcons) do
                        if icon:IsShown() then icons[#icons + 1] = icon.atlas or icon:GetTexture() end
                    end
                    if #icons > 0 then pictures[box.questId] = icons end
                end
                assert.are.same({
                    [1700] = {"raceicon-human-male"},
                    [1704] = {"raceicon-dwarf-male", "raceicon-gnome-male"},
                    [1703] = {"raceicon-nightelf-male"},
                }, pictures)
            end
        end)

        it("uses a single crest for multiple races from one faction in a mixed diagram", function()
            Questie.db.profile.debugEnabled = true
            local allianceSkyborne, hordeSkyborne = 4294967296, 8589934592
            QuestieLoader:ImportModule("LibQuestieDB").Enum.raceMaskById = {
                [4] = 8, [6] = 32, [95] = allianceSkyborne, [96] = hordeSkyborne,
            }
            _G.C_CreatureInfo = {
                GetRaceInfo = function(id)
                    local race = ({[4] = "NightElf", [6] = "Tauren", [95] = "SkyborneAlliance", [96] = "SkyborneHorde"})[id]
                    return race and {clientFileString = race}
                end,
                GetClassInfo = function(id) return id == 11 and {classFile = "DRUID"} end,
            }
            ui.atlases = {["classicon-druid"] = {}, ["raceicon-tauren-male"] = {},
                ["raceicon-skybornealliance-male"] = {}, ["raceicon-skybornehorde-male"] = {}}
            _G.C_CharacterCreation = {
                GetRaceDataByID = function(id)
                    local atlas = ({[95] = "raceicon-skybornealliance-male", [96] = "raceicon-skybornehorde-male"})[id]
                    return atlas and {createScreenIconAtlas = atlas}
                end,
            }
            _G.C_GameRules = {AccountHasSDEnabled = function() return true end}
            Questie.icons.faction_horde = "Horde crest"
            Questie.icons.faction_alliance = "Alliance crest"
            player.HasRequiredClass = function(mask) return mask == 1024 end
            fields[98340] = {requiredRaces = 32 + hordeSkyborne, requiredClasses = 1024, exclusiveTo = {98393}}
            fields[98393] = {requiredRaces = 8 + allianceSkyborne, requiredClasses = 1024, exclusiveTo = {98340}}
            fields[98341] = {preQuestSingle = {98340, 98393}, requiredRaces = allianceSkyborne + hordeSkyborne, requiredClasses = 1024}
            fields[98362] = {requiredRaces = 32 + hordeSkyborne, requiredClasses = 1024}
            fields[98405] = {requiredRaces = 32, requiredClasses = 1024}
            neededFor.BuildChains(function() end)

            local _, canvas = ShowGraph(98341)
            local boxes = {}
            for _, box in ipairs(canvas.boxes) do boxes[box.questId] = box end
            for id, crest in pairs({[98340] = "Horde crest", [98393] = "Alliance crest"}) do
                local box = boxes[id]
                assert.is_false(box.factionIcon:IsShown()) -- The requirement crest also serves as the route emblem.
                assert.are.equal(1, #box.requirementIcons)
                assert.are.equal(crest, box.requirementIcons[1]:GetTexture())
            end
            assert.are.equal("raceicon-skybornealliance-male", boxes[98341].requirementIcons[1].atlas)
            assert.are.equal("raceicon-skybornehorde-male", boxes[98341].requirementIcons[2].atlas)
            assert.are.equal(2, #boxes[98341].requirementIcons)
            assert.are.equal("the part that is the atlas", boxes[98341].requirementIcons[1].texCoord)
            assert.are.same({1, 0, 1, 1, 0, 0, 0, 1}, boxes[98341].requirementIcons[2].texCoord)

            ShowGraph(98362)
            local reused = canvas.boxes[1]
            assert.is_false(reused.requirementIcons[1]:IsShown())
            assert.is_false(reused.requirementIcons[2]:IsShown())

            ShowGraph(98405)
            assert.is_false(reused.requirementIcons[1]:IsShown())
            assert.is_false(reused.requirementIcons[2]:IsShown())
        end)

        it("shows faction emblems on restricted steps only when debug is enabled", function()
            fields[901] = {}
            fields[901].nextQuestInChain = 902
            fields[902] = {preQuestSingle = {901}, nextQuestInChain = 3921}
            for _, id in ipairs({3921, 3922, 3923, 3924}) do
                fields[id] = {preQuestSingle = {id - 1}, requiredRaces = HORDE, nextQuestInChain = id < 3924 and id + 1 or nil}
            end
            player.faction = "Horde"
            neededFor.BuildChains(function() end)
            Questie.icons.faction_horde = "Horde crest"

            Questie.db.profile.debugEnabled = true
            local _, canvas = ShowGraph(901)
            local boxes = {}
            for _, box in ipairs(canvas.boxes) do boxes[box.questId] = box end
            assert.is_false(boxes[901].factionIcon:IsShown())
            assert.is_false(boxes[902].factionIcon:IsShown())
            for _, id in ipairs({3921, 3922, 3923, 3924}) do
                assert.is_true(boxes[id].factionIcon:IsShown())
                assert.are.equal("Horde crest", boxes[id].factionIcon:GetTexture())
            end

            Questie.db.profile.debugEnabled = false
            ShowGraph(901)
            for _, box in ipairs(canvas.boxes) do assert.is_false(box.factionIcon:IsShown()) end
        end)

        it("omits a lone class badge when the matching faction route is hidden outside debug mode", function()
            player.faction = "Horde"
            player.HasRequiredClass = function() return true end
            _G.C_CreatureInfo = {
                GetClassInfo = function(id)
                    local file = ({[7] = "SHAMAN", [8] = "MAGE"})[id]
                    return file and {classFile = file}
                end,
            }
            ui.atlases = {["classicon-shaman"] = {}, ["classicon-mage"] = {}}
            Questie.icons.faction_horde = "Horde crest"
            Questie.icons.faction_alliance = "Alliance crest"
            fields[1] = {}
            fields[2] = {preQuestSingle = {1}, requiredRaces = HORDE, requiredClasses = 64}
            fields[3] = {preQuestSingle = {1}, requiredRaces = ALLIANCE, requiredClasses = 64}
            fields[4] = {preQuestSingle = {2, 3}}
            neededFor.BuildChains(function() end)

            local function VisibleBadges()
                local _, canvas = ShowGraph(1)
                local badges = {}
                for _, box in ipairs(canvas.boxes) do
                    if box:IsShown() then
                        local pictures = {}
                        for _, icon in ipairs(box.requirementIcons) do
                            if icon:IsShown() then pictures[#pictures + 1] = icon.atlas or icon:GetTexture() end
                        end
                        if box.factionIcon:IsShown() then pictures[#pictures + 1] = box.factionIcon:GetTexture() end
                        badges[box.questId] = pictures
                    end
                end
                return badges
            end

            assert.are.same({[1] = {}, [2] = {}, [4] = {}}, VisibleBadges())
            Questie.db.profile.debugEnabled = true
            assert.are.same({
                [1] = {}, [2] = {"classicon-shaman", "Horde crest"},
                [3] = {"classicon-shaman", "Alliance crest"}, [4] = {},
            }, VisibleBadges())
            Questie.db.profile.debugEnabled = false
            assert.are.same({[1] = {}, [2] = {}, [4] = {}}, VisibleBadges())

            fields[5] = {preQuestSingle = {1}, requiredRaces = HORDE, requiredClasses = 128}
            neededFor.BuildChains(function() end)
            assert.are.same({[1] = {}, [2] = {"classicon-shaman"}, [4] = {}, [5] = {"classicon-mage"}}, VisibleBadges())
        end)

        local function FindUpvalue(fn, name)
            local index = 1
            while true do
                local key, value = debug.getupvalue(fn, index)
                assert(key, "Missing upvalue " .. name)
                if key == name then return value, index end
                index = index + 1
            end
        end

        local function GetLayout()
            return FindUpvalue(FindUpvalue(diagram.Show, "_DrawGraph"), "_Layout")
        end

        local function AssertSeparateVerticalWires(first, second)
            for i = 2, #first.points do
                local start, finish = first.points[i - 1], first.points[i]
                if start.x == finish.x then
                    for j = 2, #second.points do
                        local otherStart, otherFinish = second.points[j - 1], second.points[j]
                        if otherStart.x == otherFinish.x and math.abs(start.x - otherStart.x) < 2 then
                            assert.is_true(finish.y <= otherStart.y or otherFinish.y <= start.y,
                                "Unrelated vertical wire segments overlap")
                        end
                    end
                end
            end
        end

        it("keeps the Valgarde through-wire separate from the Trust is Earned connector", function()
            local routes = {
                {11228, 11243, 11244, 11255},
                {11244, 11273, 11274, 11276, 11277, 11299, 11300, 11278, 11448, 11474},
                {11278, 11460, 11465, 11468},
            }
            fields[11228] = {nextQuestInChain = 11243}
            fields[11251], fields[11252] = {preQuestSingle = {11228}, nextQuestInChain = 11252}, {}
            fields[11475] = {preQuestSingle = {11244}}
            for _, route in ipairs(routes) do
                for i = 2, #route do
                    fields[route[i]] = {preQuestSingle = {route[i - 1]}, nextQuestInChain = route[i + 1]}
                end
            end
            fields[11474].nextQuestInChain = 11475
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(11252)
            local trust, tools
            for _, edge in ipairs(graph.edges) do
                if edge.from.id == 11278 and edge.to.id == 11460 then trust = edge end
                if edge.from.id == 11244 and edge.to.id == 11475 then tools = edge end
            end
            assert.is_not_nil(trust)
            assert.is_not_nil(tools)
            AssertSeparateVerticalWires(trust, tools)
        end)

        it("keeps vertical stems separate even when two hops must exchange columns", function()
            local route = FindUpvalue(GetLayout(), "_RouteHops")
            local function Node(id, row, x)
                return {id = id, row = row, x = x, y = row == 1 and 20 or 126, width = 172, incoming = {}, outgoing = {}}
            end
            local left, right, leftTarget, rightTarget = Node(1, 1, 20), Node(2, 1, 214), Node(3, 2, 20), Node(4, 2, 214)
            local function Edge(from, to, exit, entry)
                local edge = {from = from, to = to, exitX = exit, entryX = entry, waypoints = {}, kind = "required"}
                from.outgoing[1], to.incoming[1] = edge, edge
                return edge
            end
            local first, second = Edge(left, rightTarget, 106, 300), Edge(right, leftTarget, 300, 106)
            route({
                nodes = {left, right, leftTarget, rightTarget}, edges = {first, second},
                rows = {{left, right}, {leftTarget, rightTarget}}, rowY = {20, 126}, rowHeights = {54, 54}, rowGaps = {52},
            })
            AssertSeparateVerticalWires(first, second)
            for _, edge in ipairs({first, second}) do
                assert.are.same({x = edge.exitX, y = 74}, edge.points[1])
                assert.are.same({x = edge.entryX, y = 126}, edge.points[#edge.points])
            end
        end)

        it("preserves junction departure space beside the middle quest in a row", function()
            local spaceRows = FindUpvalue(GetLayout(), "_SpaceQuestRowsEvenly")
            local zahlia = {id = 10020, x = 220, width = 172}
            local junction = {operator = "OR", x = 414, width = 64}
            local row = {{id = 10019, x = 0, width = 172}, zahlia, junction, {id = 10021, x = 600, width = 172}}

            spaceRows({row}, {}, {edges = {}}, 900)

            assert.is_true(zahlia.x + zahlia.width + 22 <= junction.x)
        end)

        it("preserves all branch tiers when centering would take a reserved connector lane", function()
            local centerBranches = FindUpvalue(GetLayout(), "_CenterParallelBranches")
            local centerGroup = FindUpvalue(centerBranches, "_CenterBranchGroup")
            local source = {row = 1, x = 172, width = 172}
            local left = {{x = 0, width = 172}, {x = 0, width = 172}}
            local right = {{x = 194, width = 172}, {x = 194, width = 172}}
            local lane = {waypoint = true, x = 378, width = 0}
            local rows = {{source}, {left[1], right[1]}, {left[2], right[2], lane}}

            centerGroup(rows, source, {branches = {left, right}})

            for i = 1, 2 do
                assert.are.equal(0, left[i].x)
                assert.are.equal(194, right[i].x)
            end
        end)

        it("bounds optional clearance trials in a dense Speak to Salfa layout", function()
            local selected = 28521
            fields[selected] = {}
            for id = selected + 1, selected + 38 do
                fields[id] = {preQuestSingle = {id - 1}}
                if id > selected + 4 and id % 2 == 0 then
                    fields[id].preQuestSingle = nil
                    fields[id].preQuestGroup = {id - 1, id - math.min(20, id - selected)}
                end
            end
            neededFor.BuildChains(function() end)
            local routeHops = FindUpvalue(GetLayout(), "_RouteHops")
            local simplify = FindUpvalue(routeHops, "_SimplifyRoute")
            local shortcut = FindUpvalue(simplify, "_ShortcutBetween")
            local clear, index = FindUpvalue(shortcut, "_IsRouteClear")
            local trials = 0
            debug.setupvalue(shortcut, index, function(...)
                if debug.getinfo(2, "f").func == shortcut then trials = trials + 1 end
                return clear(...)
            end)
            local ok, graph = pcall(ShowGraph, selected)
            debug.setupvalue(shortcut, index, clear)
            assert(ok, graph)
            assert.are.equal(256, trials)
            for _, edge in ipairs(graph.edges) do
                assert.are.equal(edge.to.y, edge.points[#edge.points].y)
            end
        end)

        it("mirrors both Bitter Rivals child paths across the separate prerequisite", function()
            fields[310] = {childQuests = {308, 403}, nextQuestInChain = 311}
            fields[308], fields[403] = {parentQuest = 310}, {parentQuest = 310}
            fields[311] = {preQuestSingle = {310}}
            neededFor.BuildChains(function() end)
            for _, id in ipairs({310, 308, 311, 403}) do
                local graph, canvas = ShowGraph(id)
                local left, right = graph.byId[308].incoming[1], graph.byId[403].incoming[1]
                local middle = graph.byId[311].incoming[1]
                assert.are.equal("parent", left.kind)
                assert.are.equal("parent", right.kind)
                assert.are.equal("required", middle.kind)
                assert.are.equal(2, #middle.points)
                assert.are.equal(4, #left.points)
                assert.are.equal(4, #right.points)
                assert.is_true(left.points[2].x < middle.exitX and middle.exitX < right.points[2].x)
                assert.are.equal(left.points[2].y, right.points[2].y)
                assert.are.equal(0, #graph.forks)
                local source = graph.byId[310]
                local axis = source.x + source.width / 2
                local _, _, _, origin = canvas.wires:GetPoint(1)
                local leftSide, rightSide = {}, {}
                for index = 1, canvas.wires.used do
                    local wire = canvas.wires.textures[index]
                    local _, _, _, x, y = wire:GetPoint(1)
                    local width, height = wire:GetSize()
                    local offset = origin + x + width / 2 - axis
                    if offset ~= 0 then
                        local side = offset < 0 and leftSide or rightSide
                        side[#side + 1] = {
                            distance = math.abs(offset), y = y, width = width, height = height,
                            image = wire:GetTexture(), color = wire.vertexColor or wire.color,
                        }
                    end
                end
                assert.are.equal(4, #leftSide) -- Upper stem, elbow, lower stem and arrowhead
                assert.are.same(leftSide, rightSide)
                assert.are.equal(left.exitX - left.entryX + 2, leftSide[2].width)
                AssertNoCrossings(canvas.wires)
            end
        end)

        it("keeps unrelated Call of Earth forks visually separate", function()
            fields[1516] = {exclusiveTo = {1519}}
            fields[1519] = {exclusiveTo = {1516}}
            fields[1517] = {preQuestSingle = {1516, 1519}}
            fields[1520] = {preQuestSingle = {1516, 1519}}
            fields[1463], fields[1518] = {preQuestSingle = {1517}}, {preQuestSingle = {1517}}
            fields[1462], fields[1521] = {preQuestSingle = {1520}}, {preQuestSingle = {1520}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(1516)
            local first, second = graph.byId[1518].incoming[1], graph.byId[1462].incoming[1]
            assert.are.equal(1517, first.from.id)
            assert.are.equal(1520, second.from.id)
            AssertNoCrossings(canvas.wires)
            local firstFork, secondFork
            for _, fork in ipairs(graph.forks) do
                if fork.x == first.exitX then firstFork = fork end
                if fork.x == second.exitX then secondFork = fork end
            end
            assert.is_not_nil(firstFork)
            assert.is_not_nil(secondFork)
            assert.is_true(firstFork.right + 2 <= secondFork.left or secondFork.right + 2 <= firstFork.left
                or math.abs(firstFork.y - secondFork.y) >= 2)
        end)

        it("lines up shared alternatives and routes terminal side quests outside their junctions", function()
            local starts, middle, finishes = {1516, 1519, 92466}, {1517, 1520, 92467}, {1518, 1521, 92468}
            for _, tier in ipairs({starts, middle}) do
                for index, id in ipairs(tier) do
                    local exclusiveTo = {}
                    for _, other in ipairs(tier) do
                        if other ~= id then table.insert(exclusiveTo, other) end
                    end
                    fields[id] = {exclusiveTo = exclusiveTo, nextQuestInChain = tier == starts and middle[index] or finishes[index]}
                    if tier == middle then fields[id].preQuestSingle = starts end
                end
            end
            for _, id in ipairs(finishes) do fields[id] = {preQuestSingle = middle} end
            fields[1462] = {preQuestSingle = {1517, 1520}}
            fields[1463] = {preQuestSingle = {1517}}
            neededFor.BuildChains(function() end)

            for _, selected in ipairs({1516, 1517}) do
                local graph, canvas = ShowGraph(selected)
                local shared = graph.byId[1518].incoming[1].from
                local other = graph.byId[1462].incoming[1].from
                local side = graph.byId[1463]
                local sideEdge = side.incoming[1]
                assert.are.equal("XOR", shared.operator)
                assert.are.equal(3, #shared.incoming)
                assert.are.equal(3, #shared.outgoing)
                assert.are.equal("XOR", other.operator)
                assert.are.equal(2, #other.incoming)
                assert.are.equal(shared.row, other.row)
                assert.are.equal(1517, sideEdge.from.id)
                assert.are.equal(graph.byId[1518].y, side.y)
                local left, center, right = graph.byId[1518], graph.byId[1521], graph.byId[92468]
                assert.is_true(side.x < left.x)
                assert.is_true(graph.byId[1462].x > right.x)
                assert.are.equal(center.x, (side.x + graph.byId[1462].x) / 2)
                assert.are.equal(center.x, (left.x + right.x) / 2)
                assert.are.equal(4, #sideEdge.points)
                assert.are.equal(other.y, sideEdge.points[2].y)
                assert.are.equal(other.y, sideEdge.points[3].y)
                for index, id in ipairs(finishes) do
                    assert.are.equal(graph.byId[starts[index]].x, graph.byId[id].x)
                    assert.are.equal(graph.byId[middle[index]].x, graph.byId[id].x)
                end
                for _, edge in ipairs(shared.outgoing) do
                    assert.is_true(#edge.points <= 3)
                    assert.are.equal(shared.y, edge.points[#edge.points - 1].y)
                    assert.are.equal(edge.entryX, edge.points[#edge.points - 1].x)
                end
                for _, junction in ipairs({shared, other}) do
                    for _, edge in ipairs(junction.incoming) do
                        assert.are.equal(edge.exitX, edge.points[2].x)
                        assert.are.equal(junction.y, edge.points[2].y)
                    end
                end
                -- The small junction has a visible gap wherever a wire passes through to the lower junction.
                for _, id in ipairs({1520, 92467}) do
                    local x = graph.byId[id].x + graph.byId[id].width / 2
                    local before, after = false, false
                    for index = 1, canvas.wires.used do
                        local mark = canvas.wires.textures[index]
                        local _, _, _, start, y = mark:GetPoint(1)
                        if -y == other.y and mark:GetHeight() == 2 then
                            local finish = start + mark:GetWidth()
                            assert.is_true(finish <= x - 4 or start >= x + 6)
                            before, after = before or finish <= x - 4, after or start >= x + 6
                        end
                    end
                    assert.is_true(before and after)
                end
                AssertNoCrossings(canvas.wires)
            end
        end)

        it("routes competing prerequisite bars with straight stems and visible dash joins", function()
            local groups = {{1, 2}, {3, 4, 5, 6}, {7, 8, 9}}
            for index, sources in ipairs(groups) do
                local target = 10 + index
                for _, id in ipairs(sources) do
                    local exclusiveTo = {}
                    for _, other in ipairs(sources) do
                        if other ~= id then exclusiveTo[#exclusiveTo + 1] = other end
                    end
                    fields[id] = {exclusiveTo = exclusiveTo, nextQuestInChain = target}
                end
                fields[target] = {preQuestSingle = sources}
            end
            fields[14] = {preQuestGroup = {11, 12, 13}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(3)
            local left = graph.byId[11].incoming[1].from
            local middle = graph.byId[12].incoming[1].from
            local right = graph.byId[13].incoming[1].from
            assert.are.equal(left.y, right.y)
            assert.is_true(middle.y < left.y)
            local function HasMark(x, y, horizontal)
                for index = 1, canvas.wires.used do
                    local mark = canvas.wires.textures[index]
                    local _, _, _, startX, startY = mark:GetPoint(1)
                    local width, height = mark:GetWidth(), mark:GetHeight()
                    if (horizontal and startY == -y and height == 2 and startX <= x and startX + width >= x + 2)
                        or (not horizontal and startX == x and width == 2 and -startY <= y and -startY + height >= y + 2) then
                        return true
                    end
                end
                return false
            end
            for _, junction in ipairs({left, middle, right}) do
                for _, edge in ipairs(junction.incoming) do
                    assert.is_true(#edge.points <= 3)
                    assert.are.same({x = edge.exitX, y = junction.y}, edge.points[2])
                    if edge.exitX >= canvas.wires.bounds.left and edge.exitX + 2 <= canvas.wires.bounds.right then
                        assert.is_true(HasMark(edge.exitX, junction.y - 2, false))
                        assert.is_true(HasMark(edge.exitX, junction.y, true))
                    end
                end
                local output = junction.outgoing[1]
                assert.are.equal(2, #output.points)
                assert.is_true(HasMark(output.exitX, junction.y, true))
                assert.is_true(HasMark(output.exitX, junction.y, false))
            end
        end)

        it("shares Tharil'zun's prerequisite junction with Shadow Magic", function()
            fields[20], fields[98387] = {nextQuestInChain = 115}, {}
            fields[19], fields[115] = {preQuestGroup = {20, 98387}}, {preQuestGroup = {98387, 20}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(19)
            local tharilzun, shadowMagic = graph.byId[19].incoming[1], graph.byId[115].incoming[1]
            local junction = tharilzun.from
            assert.are.equal("AND", junction.operator)
            assert.are.equal(junction, shadowMagic.from)
            assert.are.equal(5, #graph.nodes)
            assert.are.equal(4, #graph.edges)
            assert.is_true(shadowMagic.onMainChain)
            assert.is_nil(tharilzun.onMainChain)
            for _, output in ipairs(junction.outgoing) do
                local last = #output.points
                assert.are.equal(output.points[last - 1].x, output.points[last].x)
                assert.are.equal(output.to.y, output.points[last].y)
            end
            AssertNoCrossings(canvas.wires)
        end)

        it("keeps different prerequisite rules separate for the same quests", function()
            fields[1], fields[2] = {}, {}
            fields[3] = {preQuestGroup = {1, 2}}
            fields[4] = {preQuestSingle = {1, 2}}
            fields[5] = {breadcrumbs = {1, 2}}
            fields[6] = {preQuestGroup = {1, 2}}
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(1)
            local allOf = graph.byId[3].incoming[1]
            local anyOf = graph.byId[4].incoming[1]
            local optional = graph.byId[5].incoming[1]
            assert.are.equal("AND", allOf.from.operator)
            assert.are.equal("OR", anyOf.from.operator)
            assert.are.equal("OR", optional.from.operator)
            assert.are.equal("breadcrumb", optional.kind)
            assert.are_not.equal(anyOf.from, optional.from)
            assert.are.equal(allOf.from, graph.byId[6].incoming[1].from)
            assert.are.equal(allOf.from.row, anyOf.from.row)
            assert.are_not.equal(allOf.from.y, anyOf.from.y)
            assert.are_not.equal(allOf.from.y, optional.from.y)
            assert.are_not.equal(anyOf.from.y, optional.from.y)
        end)

        it("draws wires near the viewport and reuses textures when panning across a wide chain", function()
            local prerequisites = {1, 2, 3, 4}
            for _, id in ipairs(prerequisites) do
                local others = {}
                for _, other in ipairs(prerequisites) do
                    if other ~= id then others[#others + 1] = other end
                end
                fields[id] = {exclusiveTo = others}
            end
            for id = 100, 149 do fields[id] = {preQuestSingle = prerequisites} end
            neededFor.BuildChains(function() end)

            local graph, canvas, popup = ShowGraph(100)
            local scroll, wires = popup.scroll, canvas.wires
            local first, last = graph.byId[100].incoming[1], graph.byId[149].incoming[1]
            assert.are.equal(first.from, last.from)
            assert.are.equal(50, #first.from.outgoing)
            assert.is_true(scroll:GetHorizontalScrollRange() > 720)

            local function HasArrow(edge)
                local tip = edge.points[#edge.points]
                for index = 1, wires.used do
                    local texture = wires.textures[index]
                    local _, _, _, x, y = texture:GetPoint(1)
                    if texture:GetWidth() == 8 and x == tip.x - 3 and -y == tip.y - 8 then return true end
                end
                return false
            end

            assert.is_true(HasArrow(first))
            assert.is_false(HasArrow(last))
            assert.is_true(wires.used < 1000)
            local initialBounds, firstTexture = wires.bounds, wires.textures[1]
            local shiftKeyDown = _G.IsShiftKeyDown
            _G.IsShiftKeyDown = function() return true end
            scroll.scripts.OnMouseWheel(scroll, -0.5)
            local smallPanBounds = wires.bounds
            scroll.scripts.OnMouseWheel(scroll, -scroll:GetHorizontalScrollRange() / 66)
            _G.IsShiftKeyDown = shiftKeyDown

            assert.are.equal(initialBounds, smallPanBounds)
            assert.are.equal(firstTexture, wires.textures[1])
            assert.is_true(HasArrow(last))
            assert.is_false(HasArrow(first))
            assert.is_true(wires.used < 1000)
        end)

        it("drops straight from Hard Times before turning into the prerequisite junction", function()
            fields[469] = {breadcrumbForQuestId = 484}
            fields[484] = {breadcrumbs = {469}}
            fields[471] = {preQuestSingle = {484}}
            fields[98072] = {preQuestSingle = {471}}
            fields[98240] = {preQuestSingle = {98072}, breadcrumbForQuestId = 98245}
            fields[98245] = {breadcrumbs = {98240}}
            fields[98246] = {}
            fields[98291] = {preQuestGroup = {98245, 98246}}
            fields[98297] = {preQuestSingle = {98291}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(471, {484})
            local source = graph.byId[98246]
            local edge = source.outgoing[1]
            assert.are.equal("AND", edge.to.operator)
            assert.are.same({
                {x = edge.exitX, y = source.y + canvas.boxes[1]:GetHeight()},
                {x = edge.exitX, y = edge.to.y},
                {x = edge.entryX, y = edge.to.y},
            }, edge.points)
            assert.is_true(edge.entryX > edge.exitX)
            AssertNoCrossings(canvas.wires)
        end)

        local function AssertTopEntry(edge)
            local points = edge.points
            local approach, tip = points[#points - 1], points[#points]
            assert.are.same({x = edge.entryX, y = edge.to.y}, tip)
            assert.are.equal(tip.x, approach.x)
            assert.is_true(approach.y < tip.y)
        end

        it("turns above a quest box when approaching it from the left or right", function()
            fields[2], fields[10] = {}, {preQuestSingle = {2}}

            for _, id in ipairs({1, 3}) do
                fields[id] = {childQuests = {10}}
                neededFor.BuildChains(function() end)
                local graph, canvas = ShowGraph(10)
                local wires = canvas.wires
                local edge = graph.byId[id].outgoing[1]
                assert.are.equal(id > 2, edge.exitX > edge.entryX)
                assert.are.equal(4, #edge.points)
                AssertTopEntry(edge)
                local arrowFound = false
                for index = 1, wires.used do
                    local wire = wires.textures[index]
                    local _, _, _, x, y = wire:GetPoint(1)
                    if x == edge.entryX - 3 and y == -(edge.to.y - 8) and wire:GetWidth() == 8 and wire:GetHeight() == 8 then
                        arrowFound = true
                        break
                    end
                end
                assert.is_true(arrowFound)
                AssertNoCrossings(wires)
                fields[id] = nil
            end
        end)

        it("keeps a detour when a shortcut would cut through stacked quests", function()
            fields[1] = {childQuests = {4}}
            for id = 2, 4 do fields[id] = {preQuestSingle = {id - 1}} end
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(1)
            local height = canvas.boxes[1]:GetHeight()
            local detour
            for _, edge in ipairs(graph.byId[1].outgoing) do
                if edge.to.id == 4 then detour = edge end
            end
            assert.is_not_nil(detour)
            assert.is_true(#detour.points > 3)
            for i = 2, #detour.points do
                local a, b = detour.points[i - 1], detour.points[i]
                for _, node in ipairs({graph.byId[2], graph.byId[3]}) do
                    local intersects = math.min(a.x, b.x) < node.x + node.width and math.max(a.x, b.x) > node.x
                        and a.y < node.y + height and b.y > node.y
                    assert.is_false(intersects)
                end
            end
            AssertNoCrossings(canvas.wires)
        end)

        it("spaces the Scepter branches evenly so the Nefarius connector drops straight to the junction", function()
            fields[8555] = {}
            local chains = {
                {8555, 8730},
                {8555, 8575, 8576, 8577, 8578},
                {8576, 8584, 8585, 8586, 8587},
                {8576, 8597, 8598, 8606, 8620},
                {8555, 8733, 8734, 8735, 8736, 8741},
                {8728, 8729},
                {8742, 8743},
            }
            for _, chain in ipairs(chains) do
                for i = 2, #chain do fields[chain[i]] = {preQuestSingle = {chain[i - 1]}} end
            end
            for from, to in pairs({[8575] = 8576, [8577] = 8578, [8584] = 8585, [8585] = 8586, [8586] = 8587,
                [8597] = 8598, [8598] = 8606, [8606] = 8620, [8733] = 8734, [8735] = 8736, [8736] = 8741}) do
                fields[from].nextQuestInChain = to
            end
            fields[8599] = {parentQuest = 8597}
            fields[8728] = {preQuestGroup = {8578, 8587, 8620}, nextQuestInChain = 8729}
            fields[8742] = {preQuestGroup = {8729, 8730, 8741}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(8743)
            local red, blue, green = graph.byId[8730], graph.byId[8575], graph.byId[8733]
            assert.are.equal(blue.row, red.row)
            assert.are.equal(blue.row, green.row)
            assert.are.equal(green.x - blue.x, blue.x - red.x)
            local edge = graph.byId[8730].outgoing[1]
            assert.are.equal("AND", edge.to.operator)
            assert.are.equal(3, #edge.points)
            assert.are.equal(edge.points[1].x, edge.points[2].x)
            assert.are.equal(edge.to.y, edge.points[2].y)
            assert.are.equal(edge.to.y, edge.points[3].y)
            AssertNoCrossings(canvas.wires)
        end)

        it("keeps the Hyjal side quests on their source's side of the main chain", function()
            fields[92533], fields[93407] = {}, {}
            local main = {92008, 92009, 92011, 92328, 92329, 93444, 96301}
            for index, id in ipairs(main) do
                fields[id] = {preQuestSingle = index > 1 and {main[index - 1]} or nil, nextQuestInChain = main[index + 1]}
            end
            fields[93444].preQuestSingle = nil
            fields[93444].preQuestGroup = {92533, 92329, 93407}

            -- The screenshot's branches leave the right source. Also mirror the
            -- fork to exercise moving leaves to the left of a through-route.
            for _, source in ipairs({93407, 92533}) do
                fields[93127] = {preQuestSingle = {source}}
                fields[93547] = {preQuestSingle = {source}}
                neededFor.BuildChains(function() end)

                local graph, canvas = ShowGraph(92009, {92008}, {92011, 92328, 92329, 93444, 96301})
                local parent, center = graph.byId[source], graph.byId[92009]
                AssertNoCrossings(canvas.wires)
                assert.are.equal(center.x, graph.byId[92008].x)
                for _, id in ipairs({93127, 93547}) do
                    local side = graph.byId[id]
                    assert.are.equal(parent, side.incoming[1].from)
                    assert.are.equal(center.row, side.row)
                    assert.is_true((side.x - center.x) * (parent.x - center.x) > 0)
                end
            end
        end)

        it("keeps 224 on the right and routes 267 without crossings from every entry point", function()
            fields[224], fields[267] = {}, {}
            fields[237], fields[263] = {preQuestSingle = {224}}, {preQuestSingle = {237}}
            fields[217] = {preQuestGroup = {263, 267}}

            for _, id in ipairs({224, 217, 237, 263, 267}) do
                diagram.Show(id, {}, {}, function(questId) return {text = tostring(questId)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                local columns = {}
                for _, box in ipairs(popup.canvas.boxes) do
                    if box.label:IsShown() then
                        local _, _, _, x = box:GetPoint(1)
                        columns[tonumber(box.label.text)] = x + box:GetWidth() / 2
                    end
                end
                assert.is_true(columns[267] < columns[224])
                assert.are.equal(columns[224], columns[237])
                assert.are.equal(columns[237], columns[263])
                AssertNoCrossings(popup.canvas.wires)
            end
        end)

        it("centers Ruga's chain and leaves only wire clearance beside its three branches", function()
            fields[1823] = {breadcrumbForQuestId = 1824}
            fields[1824] = {nextQuestInChain = 1825}
            fields[1825] = {preQuestSingle = {1824}, breadcrumbForQuestId = 1838}
            fields[1838] = {preQuestSingle = {1824}, breadcrumbs = {1825}}
            fields[1848] = {preQuestSingle = {1838}}
            for index = 0, 2 do
                local breadcrumb, step = 1839 + index, 1842 + index * 2
                fields[breadcrumb] = {preQuestSingle = {1848}, breadcrumbForQuestId = step}
                fields[step] = {preQuestSingle = {1848}, breadcrumbs = {breadcrumb}}
                fields[step + 1] = {preQuestSingle = {step}}
            end
            neededFor.BuildChains(function() end)

            local names = {[1823] = "Speak with Ruga", [1840] = "Orm Stonehoof and the Brutal Helm"}
            local graph, canvas = ShowGraph(1823, {}, {1824, 1825, 1838}, function(id)
                return {text = names[id] or ("Quest " .. id)}
            end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local scroll = popup.scroll
            assert.are.equal(14, #canvas.boxes)
            assert.are.equal(0, scroll.scrollY)

            local columns = {}
            local boxWidth, boxHeight = canvas.boxes[1]:GetSize()
            for _, box in ipairs(canvas.boxes) do
                local width = box:GetWidth()
                local x = BoxPosition(box)
                columns[box.label.text] = x + width / 2 - scroll.scrollX
                assert.are.equal(boxWidth, width)
                assert.are.equal(boxHeight, box:GetHeight())
                assert.is_true(x >= scroll.scrollX and x + width <= scroll.scrollX + scroll:GetWidth())
            end
            for _, name in ipairs({"Speak with Ruga", "Quest 1824", "Quest 1825", "Quest 1838", "Quest 1848"}) do
                assert.are.equal(scroll:GetWidth() / 2, columns[name])
            end
            for id = 1842, 1846, 2 do
                assert.are.equal(columns["Quest " .. id], columns["Quest " .. (id + 1)])
            end
            local source = graph.byId[1848]
            assert.is_true(#source.outgoing > 1)
            for _, edge in ipairs(source.outgoing) do
                assert.is_not_nil(edge.sharedSegments)
                assert.are.same({x = source.x + source.width / 2, y = source.y + boxHeight}, edge.points[1])
            end
            for _, id in ipairs({1842, 1844, 1846}) do
                local step = graph.byId[id]
                assert.are.equal(1, #step.outgoing)
                assert.are.same({x = step.x + step.width / 2, y = step.y + boxHeight}, step.outgoing[1].points[1])
            end
            local longestTurn = 0
            for _, edge in ipairs(graph.edges) do
                for index = 2, #edge.points do
                    longestTurn = math.max(longestTurn, math.abs(edge.points[index].x - edge.points[index - 1].x))
                end
            end
            assert.is_true(longestTurn < 2 * boxWidth, ("Widest turn: %.1f"):format(longestTurn))
            AssertNoCrossings(canvas.wires)
        end)

        it("keeps side continuations straight when a middle branch ends early", function()
            fields[1] = {}
            for id = 2, 4 do fields[id] = {preQuestSingle = {1}} end
            fields[5], fields[6] = {preQuestSingle = {2}}, {preQuestSingle = {4}}
            fields[7], fields[8] = {preQuestSingle = {5}}, {preQuestSingle = {6}}
            neededFor.BuildChains(function() end)

            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local columns = {}
            for _, box in ipairs(popup.canvas.boxes) do
                local _, _, _, x = box:GetPoint(1)
                columns[tonumber(box.label.text)] = x
            end
            assert.is_true(columns[2] < columns[3] and columns[3] < columns[4])
            assert.are.equal(columns[2], columns[5])
            assert.are.equal(columns[5], columns[7])
            assert.are.equal(columns[4], columns[6])
            assert.are.equal(columns[6], columns[8])
            AssertNoCrossings(popup.canvas.wires)
        end)

        it("shows Mithril Order emblems and joins prerequisite branches at one height", function()
            Questie.db.profile.debugEnabled = true
            fields[2756] = {requiredRaces = HORDE, nextQuestInChain = 2757}
            fields[2757] = {requiredRaces = HORDE, preQuestSingle = {2756}, nextQuestInChain = 2760}
            fields[2758] = {requiredRaces = ALLIANCE, nextQuestInChain = 2759}
            fields[2759] = {requiredRaces = ALLIANCE, preQuestSingle = {2758}, nextQuestInChain = 2760}
            fields[2760] = {preQuestSingle = {2757, 2759}}
            fields[2761] = {preQuestSingle = {2760}, nextQuestInChain = 2764}
            fields[2762], fields[2763] = {preQuestSingle = {2760}}, {preQuestSingle = {2760}}
            fields[2764] = {preQuestSingle = {2761}}
            fields[2765] = {preQuestGroup = {2761, 2762, 2763}}
            for id = 2771, 2773 do fields[id] = {preQuestSingle = {2764}} end
            fields[3321] = {preQuestGroup = {2771, 2772, 2773}}
            player.faction = "Alliance"
            neededFor.BuildChains(function() end)
            Questie.icons.faction_horde = "Horde crest"
            Questie.icons.faction_alliance = "Alliance crest"

            local graph, canvas = ShowGraph(2759, {2758})
            local emblems = {}
            for _, box in ipairs(canvas.boxes) do
                if box.factionIcon:IsShown() then emblems[tonumber(box.label.text)] = box.factionIcon:GetTexture() end
            end
            assert.are.same({[2756] = "Horde crest", [2757] = "Horde crest",
                [2758] = "Alliance crest", [2759] = "Alliance crest"}, emblems)
            assert.are.equal(1, #graph.byId[2772].incoming)
            assert.are.equal(2764, graph.byId[2772].incoming[1].from.id)
            for _, edge in ipairs(graph.edges) do
                if edge.to.id then AssertTopEntry(edge) end
            end
            for _, id in ipairs({2760, 2765, 3321}) do
                local junction = graph.byId[id].incoming[1].from
                assert.is_not_nil(junction.operator)
                for _, edge in ipairs(junction.incoming) do
                    local points = edge.points
                    local approach, tip = points[#points - 1], points[#points]
                    assert.are.equal(junction.y, tip.y)
                    if approach.x == tip.x then
                        -- A branch may drop straight into the shared line, with no final turn.
                        assert.are.equal(2, #points, ("%d -> %d"):format(edge.from.id, id))
                    else
                        assert.are.equal(junction.y, approach.y)
                    end
                end
            end
            AssertNoCrossings(canvas.wires)

            graph, canvas = ShowGraph(2760, {2758, 2759})
            for _, id in ipairs({2760, 2764}) do
                local source = graph.byId[id]
                local stem = source.outgoing[1].points
                local left, right = stem[2].x, stem[2].x
                for _, edge in ipairs(source.outgoing) do
                    assert.are.same(stem[1], edge.points[1])
                    assert.are.same(stem[2], edge.points[2])
                    assert.is_true(edge.points[2].y > edge.points[1].y)
                    AssertTopEntry(edge)
                    local turn = edge.points[3]
                    if turn.y == stem[2].y then
                        left, right = math.min(left, turn.x), math.max(right, turn.x)
                    end
                end
                local sharedLines = 0
                for index = 1, canvas.wires.used do
                    local wire = canvas.wires.textures[index]
                    local _, _, _, x, y = wire:GetPoint(1)
                    if x == left and y == -stem[2].y and wire:GetHeight() == 2 and wire:GetWidth() == right - left + 2 then
                        sharedLines = sharedLines + 1
                    end
                end
                assert.are.equal(1, sharedLines)
            end
            local junction = graph.byId[2765].incoming[1].from
            local into2764 = graph.byId[2764].incoming[1]
            assert.are.equal(graph.byId[2761], into2764.from)
            local groupInput
            for _, edge in ipairs(into2764.from.outgoing) do
                if edge.to == junction then groupInput = edge end
            end
            assert.is_not_nil(groupInput)
            assert.are.equal(into2764.points[1].y, groupInput.points[1].y)
            assert.are_not.equal(into2764.points[1].x, groupInput.points[1].x)
            local branch = graph.byId[2763].outgoing[1]
            assert.are.equal(junction, branch.to)
            assert.are.same({
                {x = branch.exitX, y = branch.from.y + canvas.boxes[1]:GetHeight()},
                {x = branch.exitX, y = junction.y},
                {x = branch.entryX, y = junction.y},
            }, branch.points)
            local shared = graph.byId[2762].outgoing[1].points
            local approach, endpoint = shared[#shared - 1], shared[#shared]
            assert.are.equal(junction.y, approach.y)
            assert.are.equal(junction.y, endpoint.y)
            assert.is_true(approach.x < branch.exitX and branch.exitX < endpoint.x)
            local into2765 = junction.outgoing[1]
            AssertTopEntry(into2765)
            assert.are.equal(3, #into2765.points)
            assert.are.equal(into2765.points[1].y, into2765.points[2].y)
            AssertNoCrossings(canvas.wires)

            graph, canvas = ShowGraph(2765)
            local source = graph.byId[2760]
            local bottom = source.y + canvas.boxes[1]:GetHeight()
            local turningBranches = 0
            for _, edge in ipairs(source.outgoing) do
                local exit, first = edge.points[1], edge.points[2]
                assert.are.same({x = edge.exitX, y = bottom}, exit)
                assert.are.equal(exit.x, first.x)
                assert.is_true(first.y > exit.y)
                if edge.entryX ~= edge.exitX then
                    assert.are.equal(first.y, edge.points[3].y)
                    turningBranches = turningBranches + 1
                end
                AssertTopEntry(edge)
            end
            assert.is_true(turningBranches >= 2)
            AssertNoCrossings(canvas.wires)
        end)

        it("uses separate exits when a quest is an input to multiple prerequisite groups", function()
            fields[1], fields[2], fields[3] = {}, {}, {}
            fields[4] = {preQuestGroup = {1, 2}}
            fields[5] = {preQuestGroup = {1, 3}}
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(1)
            local edges = graph.byId[1].outgoing
            assert.are.equal(2, #edges)
            assert.are.equal("AND", edges[1].to.operator)
            assert.are.equal("AND", edges[2].to.operator)
            assert.are.equal(edges[1].points[1].y, edges[2].points[1].y)
            assert.are_not.equal(edges[1].points[1].x, edges[2].points[1].x)
        end)

        it("draws one shared Wild Leather prerequisite bar when the seasonal vest is hidden", function()
            fields[2854] = {}
            for _, id in ipairs({2855, 2856, 2857, 82656}) do
                fields[id] = {preQuestSingle = {2854}}
            end
            fields[2856].exclusiveTo, fields[82656].exclusiveTo = {82656}, {2856}
            hidden[82656] = true
            fields[2858] = {preQuestGroup = {2855, 2856, 2857}}
            fields[2859] = {preQuestGroup = {2855, 2856, 2857}}
            fields[2860] = {preQuestGroup = {2858, 2859}, nextQuestInChain = 5148}
            fields[5148] = {preQuestSingle = {2860}}
            neededFor.BuildChains(function() end)

            for _, id in ipairs({2858, 2859, 2860}) do
                local graph, canvas = ShowGraph(id)
                local boots, leggings = graph.byId[2858].incoming[1], graph.byId[2859].incoming[1]
                local junction = boots.from
                assert.is_true(junction == leggings.from)
                assert.are.equal("AND", junction.operator)
                assert.are.equal(3, #junction.incoming)
                assert.are.equal(2, #junction.outgoing)
                assert.is_nil(graph.byId[82656])
                assert.is_nil(graph.missingRequirements)
                for _, edge in ipairs({boots, leggings}) do AssertTopEntry(edge) end
                local bars = 0
                for index = 1, canvas.wires.used do
                    local wire = canvas.wires.textures[index]
                    local _, _, _, _, y = wire:GetPoint(1)
                    if -y == junction.y and wire:GetHeight() == 2 and wire:GetWidth() > 8 then bars = bars + 1 end
                end
                assert.are.equal(1, bars)
                AssertNoCrossings(canvas.wires)
            end
        end)

        it("keeps distinct prerequisite clauses separate when they reduce to the same visible inputs", function()
            fields[1], fields[2] = {exclusiveTo = {4}}, {exclusiveTo = {4}}
            fields[3], fields[4] = {}, {}
            hidden[1], hidden[2] = true, true
            fields[5], fields[6] = {preQuestGroup = {1, 3}}, {preQuestGroup = {2, 3}}
            fields[7] = {preQuestGroup = {5, 6}}
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(7)
            local first, second = graph.byId[5].incoming[1].from, graph.byId[6].incoming[1].from
            assert.is_false(first == second)
            assert.are.equal("AND", first.operator)
            assert.are.equal("AND", second.operator)
            assert.is_nil(graph.missingRequirements)
        end)

        it("shares a complete five-clause prerequisite across eight Whitepetal Lake-style targets", function()
            local group = {31760, 31764, 31768, 31772, 31776}
            local reversed = {}
            for index, id in ipairs(group) do
                fields[id], fields[id + 2] = {exclusiveTo = {id + 2}}, {exclusiveTo = {id}}
                reversed[#group - index + 1] = id + 2
            end
            for id = 31131, 31138 do
                fields[id] = {preQuestGroup = id % 2 == 0 and group or reversed}
            end
            neededFor.BuildChains(function() end)
            local graph = ShowGraph(31131)
            assert.are.equal(24, #graph.nodes)
            assert.are.equal(23, #graph.edges)
            local shared = graph.byId[31131].incoming[1].from
            assert.are.equal("AND", shared.operator)
            assert.are.equal(5, #shared.incoming)
            local choices = {}
            for _, edge in ipairs(shared.incoming) do
                local choice = edge.from
                assert.are.equal("XOR", choice.operator)
                assert.are.equal(2, #choice.incoming)
                local a, b = choice.incoming[1].from.id, choice.incoming[2].from.id
                choices[math.min(a, b)] = math.max(a, b)
            end
            for _, id in ipairs(group) do assert.are.equal(id + 2, choices[id]) end
            for id = 31131, 31138 do
                local target = graph.byId[id]
                assert.are.equal(1, #target.incoming)
                local edge = target.incoming[1]
                assert.are.equal(shared, edge.from)
                assert.are.same({x = edge.entryX, y = target.y}, edge.points[#edge.points])
            end

            hidden[31760], hidden[31762] = true, true
            graph = ShowGraph(31131)
            assert.is_true(graph.missingRequirements)
            assert.are_not.equal(graph.byId[31131].incoming[1].from, graph.byId[31132].incoming[1].from)
        end)

        it("leaves extra space for turns from waypoints into a dense AND junction", function()
            local group = {}
            fields[1] = {preQuestGroup = group}
            for id = 2, 21 do
                fields[id] = {}
                table.insert(group, id)
            end
            -- All other inputs pass through the row occupied by quest 2.
            fields[2].preQuestSingle = {22}
            fields[22] = {}
            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local targetY, questY
            for _, box in ipairs(popup.canvas.boxes) do
                local _, _, _, _, y = box:GetPoint(1)
                if box.label.text == "1" then targetY = y end
                if box.label.text == "2" then questY = y end
            end
            local defaultSpacingWithJunction = 54 + 2 * 52
            assert.is_true(questY - targetY > defaultSpacingWithJunction)
        end)

        it("draws solid AND connectors, dotted OR connectors, and dashed XOR connectors", function()
            fields[2], fields[3] = {}, {}
            local function Step(id) return {text = tostring(id)} end
            for _, pattern in ipairs({
                {field = "preQuestGroup", mark = 52 - 8}, -- Full row gap minus the arrowhead
                {field = "preQuestSingle", mark = 2},
                {field = "preQuestSingle", mark = 7, exclusive = true},
            }) do
                fields[1] = {[pattern.field] = {2, 3}}
                fields[2].exclusiveTo = pattern.exclusive and {3}
                fields[3].exclusiveTo = pattern.exclusive and {2}
                diagram.Show(1, {}, {}, Step)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                assert.are.equal(3, #popup.canvas.boxes)
                local target = popup.canvas.boxes[1]
                local _, _, _, _, targetY = target:GetPoint(1)
                local _, _, _, _, inputY = popup.canvas.boxes[2]:GetPoint(1)
                assert.are.equal(54 + 2 * 52, inputY - targetY)

                local wires = popup.canvas.wires
                if pattern.field == "preQuestGroup" then
                    assert.are.equal(5, wires.used) -- Two inputs, a bar, a stem and one arrow
                else
                    assert.is_true(wires.used > 5)
                end
                local hasExpectedMark = false
                for index = 1, wires.used do
                    local wire = wires.textures[index]
                    if wire:GetWidth() == 2 and wire:GetHeight() == pattern.mark then
                        assert.are.same({0.91, 0.72, 0.35, 1}, wire.color)
                        hasExpectedMark = true
                    end
                end
                assert.is_true(hasExpectedMark)
            end
        end)

        it("centers Nat Pagle below both factions' breadcrumbs with one dashed blue junction", function()
            Questie.db.profile.debugEnabled = true
            fields[6607] = {breadcrumbs = {6609}}
            fields[6608] = {breadcrumbForQuestId = 6607, nextQuestInChain = 6607, requiredRaces = HORDE}
            fields[6609] = {breadcrumbForQuestId = 6607, nextQuestInChain = 6607, requiredRaces = ALLIANCE}
            neededFor.BuildChains(function() end)

            for _, faction in ipairs({"Alliance", "Horde"}) do
                player.faction = faction
                for _, selected in ipairs({6607, 6608, 6609}) do
                    assert.is_true(diagram.HasRelatedQuest(selected))
                    local graph = diagram.Build(selected, {}, {})
                    local target = graph.byId[6607]
                    assert.are.equal(1, #target.incoming)
                    local junction = target.incoming[1].from
                    assert.are.equal("XOR", junction.operator)
                    assert.are.equal(3, #graph.edges)
                    for _, edge in ipairs(graph.edges) do assert.are.equal("breadcrumb", edge.kind) end
                    assert.are.equal(junction, graph.byId[6608].outgoing[1].to)
                    assert.are.equal(junction, graph.byId[6609].outgoing[1].to)
                    assert.are.equal("Horde", graph.byId[6608].faction)
                    assert.are.equal("Alliance", graph.byId[6609].faction)

                    diagram.Show(selected, {}, {}, function(id) return {text = tostring(id)} end)
                    local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                    local centers, tops = {}, {}
                    for _, box in ipairs(popup.canvas.boxes) do
                        local id = tonumber(box.label.text)
                        local x, y = BoxPosition(box)
                        centers[id] = x + box:GetWidth() / 2 - popup.scroll.scrollX
                        tops[id] = y
                        assert.are.equal(id ~= 6607, box.breadcrumb == true)
                    end
                    assert.are.equal(tops[6608], tops[6609])
                    assert.is_true(tops[6607] < tops[6608])
                    assert.is_true(centers[6608] < centers[6609])
                    assert.are.equal((centers[6608] + centers[6609]) / 2, centers[6607])
                    assert.are.equal(popup.scroll:GetWidth() / 2, centers[6607])
                    local firstMark = popup.canvas.wires.textures[1]
                    assert.are.same({0.50, 0.75, 0.93, 1}, firstMark.color)
                    assert.are.equal(7, firstMark:GetHeight())
                end
            end
        end)

        it("centers exclusive branches through merges and terminal forks despite explicit next quests", function()
            fields[10] = {nextQuestInChain = 30}
            fields[20] = {preQuestSingle = {10}, requiredRaces = ALLIANCE}
            fields[30] = {preQuestSingle = {10}, requiredRaces = HORDE, nextQuestInChain = 31}
            fields[21] = {preQuestSingle = {20}, requiredRaces = ALLIANCE}
            fields[31] = {preQuestSingle = {30}, requiredRaces = HORDE, nextQuestInChain = 40}
            fields[40] = {preQuestSingle = {21, 31}, nextQuestInChain = 60}
            fields[50] = {preQuestSingle = {40}, exclusiveTo = {60}}
            fields[60] = {preQuestSingle = {40}, exclusiveTo = {50}, nextQuestInChain = 61}
            fields[51], fields[61] = {preQuestSingle = {50}}, {preQuestSingle = {60}}
            fields[70] = {preQuestSingle = {40}}
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(10)
            local axis = graph.byId[10].x
            assert.are.equal(axis, graph.byId[40].x)
            for _, pair in ipairs({{20, 30}, {21, 31}, {50, 60}, {51, 61}}) do
                local left, right = graph.byId[pair[1]], graph.byId[pair[2]]
                assert.are.equal(left.row, right.row)
                assert.are.equal(axis, (left.x + right.x) / 2)
            end

            for _, fork in ipairs(graph.forks) do
                assert.is_true(fork.exclusive)
                assert.are.equal((fork.left + fork.right) / 2, fork.x)
            end
            assert.is_nil(graph.byId[70].incoming[1].onMainChain)
        end)

        it("uses the dash pattern on both the shared fork and its faction branches", function()
            Questie.db.profile.debugEnabled = true
            fields[1] = {}
            fields[2] = {requiredRaces = ALLIANCE, preQuestSingle = {1}}
            fields[3] = {requiredRaces = HORDE, preQuestSingle = {1}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(1)
            assert.are.equal(1, #graph.forks)
            local fork = graph.forks[1]
            assert.is_true(fork.exclusive)
            local sharedDash, branchDash
            for i = 1, canvas.wires.used do
                local texture = canvas.wires.textures[i]
                local _, _, _, _, y = texture:GetPoint(1)
                sharedDash = sharedDash or (y == -fork.y and texture:GetWidth() == 7 and texture:GetHeight() == 2)
                branchDash = branchDash or (y == -fork.y and texture:GetWidth() == 2 and texture:GetHeight() == 7)
            end
            assert.is_true(sharedDash)
            assert.is_true(branchDash)
        end)

        it("joins both factions' Orb of Orahil breadcrumbs in one exclusive group with faction emblems", function()
            Questie.db.profile.debugEnabled = true
            local factions = {[4965] = ALLIANCE, [4968] = ALLIANCE, [4967] = HORDE, [4969] = HORDE}
            fields[1799] = {breadcrumbs = {4965, 4968}}
            for id, races in pairs(factions) do
                local exclusiveTo = {}
                for other in pairs(factions) do
                    if other ~= id then table.insert(exclusiveTo, other) end
                end
                fields[id] = {requiredRaces = races, breadcrumbForQuestId = 1799, exclusiveTo = exclusiveTo}
            end
            neededFor.BuildChains(function() end)
            Questie.icons.faction_alliance = "Alliance crest"
            Questie.icons.faction_horde = "Horde crest"

            for _, faction in ipairs({"Alliance", "Horde"}) do
                player.faction = faction
                for _, selected in ipairs({1799, 4965, 4967, 4968, 4969}) do
                    local graph = diagram.Build(selected, {}, {})
                    local target = graph.byId[1799]
                    assert.are.equal(1, #target.incoming)
                    local junction = target.incoming[1].from
                    assert.are.equal("breadcrumb", target.incoming[1].kind)
                    assert.are.equal("XOR", junction.operator)
                    assert.are.equal(4, #junction.incoming)
                    for id in pairs(factions) do
                        assert.are.equal(junction, graph.byId[id].outgoing[1].to)
                    end
                end
                diagram.Show(1799, {}, {}, function(id) return {text = tostring(id)} end)
                local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
                local emblems = {}
                for _, box in ipairs(popup.canvas.boxes) do
                    if box.factionIcon:IsShown() then
                        assert.is_true(box.breadcrumb)
                        emblems[tonumber(box.label.text)] = box.factionIcon:GetTexture()
                    end
                end
                assert.are.same({[4965] = "Alliance crest", [4968] = "Alliance crest",
                    [4967] = "Horde crest", [4969] = "Horde crest"}, emblems)
            end
        end)

        it("uses one dashed purple fork for mutually exclusive child quests", function()
            fields[1799] = {childQuests = {4962, 4963, 5000}, nextQuestInChain = 4961}
            fields[4961] = {}
            fields[5000] = {exclusiveTo = {4962}} -- A one-way exclusion is not a choice.
            fields[4962] = {exclusiveTo = {4963}}
            fields[4963] = {exclusiveTo = {4962}}
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(1799)
            local junction = graph.byId[4962].incoming[1].from
            assert.are.equal("XOR", junction.operator)
            assert.are.equal(1, #junction.incoming)
            assert.are.equal(2, #junction.outgoing)
            assert.are.equal(graph.byId[1799], junction.incoming[1].from)
            assert.are.equal("parent", junction.incoming[1].kind)
            for _, id in ipairs({4962, 4963}) do
                local edge = graph.byId[id].incoming[1]
                assert.are.equal("parent", edge.kind)
                assert.are.equal(junction, edge.from)
            end
            assert.are.equal(graph.byId[1799], graph.byId[5000].incoming[1].from)
            assert.are.equal(graph.byId[1799], graph.byId[4961].incoming[1].from)

            local dash
            for index = 1, canvas.wires.used do
                local wire = canvas.wires.textures[index]
                local _, _, _, _, y = wire:GetPoint(1)
                if y == -junction.y and wire:GetHeight() == 2 and wire:GetWidth() == 7 then
                    dash = wire
                    break
                end
            end
            assert.is_not_nil(dash)
            assert.are.same({0.78, 0.57, 0.95, 1}, dash.color)
        end)

        it("keeps the Orb of Orahil child fork level and to the right of the prerequisite line", function()
            fields[1799] = {childQuests = {4962, 4963}, breadcrumbs = {4965, 4967, 4968, 4969}}
            fields[4962] = {exclusiveTo = {4963}}
            fields[4963] = {exclusiveTo = {4962}}
            -- Keep this fixture focused on the fork geometry, independently of nested group inputs.
            fields[4961] = {preQuestGroup = {1799, -4962}}
            fields[4976] = {preQuestSingle = {4961}}
            fields[4964] = {preQuestGroup = {4976, -4962}}
            fields[4975] = {preQuestGroup = {4976, -4963}}
            for _, id in ipairs({4965, 4967, 4968, 4969}) do fields[id] = {} end
            neededFor.BuildChains(function() end)

            local graph = ShowGraph(1799)
            local junction = graph.byId[4962].incoming[1].from
            local mainPath = graph.byId[1799].outgoing[1].points
            assert.are.equal(2, #mainPath)
            assert.are.equal(mainPath[1].x, mainPath[2].x)
            local stem = junction.incoming[1].points[1]
            assert.is_true(stem.x > mainPath[1].x)
            for _, edge in ipairs(junction.outgoing) do
                local start, bend, finish = unpack(edge.points)
                assert.are.equal(3, #edge.points)
                assert.are.equal(start.y, bend.y)
                assert.are.equal(bend.x, finish.x)
                assert.are.equal(edge.to.y, finish.y)
                assert.is_true(edge.to.x > mainPath[1].x)
            end
        end)

        it("keeps the Orb of Orahil's required choice level and its long routes straight through the middle tiers", function()
            fields[1799] = {childQuests = {4962, 4963}, breadcrumbs = {4965, 4967, 4968, 4969}}
            fields[4962] = {exclusiveTo = {4963}}
            fields[4963] = {exclusiveTo = {4962}}
            fields[4961] = {preQuestGroup = {1799, 4962}}
            fields[4976] = {preQuestSingle = {4961}}
            fields[4964] = {preQuestGroup = {4976, -4962}}
            fields[4975] = {preQuestGroup = {4976, -4963}}
            for _, id in ipairs({4965, 4967, 4968, 4969}) do fields[id] = {} end
            neededFor.BuildChains(function() end)

            local graph, canvas = ShowGraph(1799)
            local left, right, parent = graph.byId[4962], graph.byId[4963], graph.byId[1799]
            assert.are.equal(parent.x, (left.x + right.x) / 2)
            local fork = left.incoming[1].from
            assert.are.equal("XOR", fork.operator)
            assert.are.equal(fork, right.incoming[1].from)
            for _, edge in ipairs(fork.outgoing) do
                assert.are.equal(3, #edge.points)
                assert.are.equal(fork.y, edge.points[2].y)
                assert.are.equal(edge.to.y, edge.points[3].y)
            end

            local all = graph.byId[4961].incoming[1].from
            assert.are.equal("AND", all.operator)
            local bypass, alternative = all.incoming[1], all.incoming[2].from
            assert.are.equal("XOR", alternative.operator)
            local shardJoin, questArrow = alternative.outgoing[1].points, all.outgoing[1].points
            assert.are.equal(2, #shardJoin)
            assert.are.equal(questArrow[1].x, shardJoin[1].x)
            assert.are.same(questArrow[1], shardJoin[2])
            local boxCenter = parent.x + parent.width / 2
            local purpleExit = fork.incoming[1].points[1].x
            assert.is_true(bypass.points[1].x < boxCenter)
            assert.are.equal(boxCenter - bypass.points[1].x, purpleExit - boxCenter)

            assert.are.equal(5, #bypass.points)
            assert.are.equal(bypass.points[3].x, bypass.points[4].x)
            assert.is_true(bypass.points[3].x < left.x)
            assert.are.equal(all.y, bypass.points[4].y)
            for _, shard in ipairs({left, right}) do
                for _, edge in ipairs(shard.outgoing) do
                    assert.are.equal(3, #edge.points)
                    assert.are.equal(edge.points[1].x, edge.points[2].x)
                    assert.are.equal(edge.to.y, edge.points[2].y)
                end
            end

            local throughX = left.outgoing[1].exitX
            for _, edge in ipairs(left.outgoing) do
                if edge.to.outgoing[1].to.id == 4964 then throughX = edge.exitX end
            end
            local leftEnd, rightStart = false, false
            for index = 1, canvas.wires.used do
                local wire = canvas.wires.textures[index]
                local _, _, _, x, y = wire:GetPoint(1)
                if y == -math.floor(all.y + 0.5) and wire:GetHeight() == 2 then
                    assert.is_false(x <= throughX and throughX < x + wire:GetWidth())
                    leftEnd = leftEnd or math.abs(x + wire:GetWidth() - throughX) <= 5
                    rightStart = rightStart or math.abs(x - throughX) <= 7
                end
            end
            assert.is_true(leftEnd and rightStart)
        end)

        it("uses blue dashes and borders for exclusive breadcrumbs without an extra icon or label indent", function()
            fields[1] = {breadcrumbs = {2, 3, 4}}
            fields[2] = {exclusiveTo = {3, 4}}
            fields[3] = {exclusiveTo = {2, 4}}
            fields[4] = {exclusiveTo = {2, 3}}

            diagram.Show(1, {}, {}, function(id) return {text = tostring(id)} end)
            local popup = ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainDiagramFrame" end)[1]
            local boxes = popup.canvas.boxes
            assert.are.equal(4, #boxes)
            for index, box in ipairs(boxes) do
                assert.is_nil(box.icon)
                local _, inset = box.label:GetPoint(1)
                assert.are.equal(8, inset)
                if index > 1 then assert.are.same({0.50, 0.75, 0.93, 1}, box.border.color) end
            end
            local firstMark = popup.canvas.wires.textures[1]
            assert.are.same({0.50, 0.75, 0.93, 1}, firstMark.color)
            assert.are.equal(7, firstMark:GetHeight())
        end)
    end)
end)
