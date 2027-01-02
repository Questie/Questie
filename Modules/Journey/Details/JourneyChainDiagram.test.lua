dofile("setupTests.lua")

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

    describe("Show", function()
        local view, shown

        before_each(function()
            view, shown = QuestieLoader:ImportModule("JourneyChainView"), {}
            view.Show = function(graph, id) shown[#shown + 1] = {graph = graph, id = id} end
            view.Hide = spy.new(function() end)
            view.Refresh = spy.new(function() end)
            QuestieLoader:ImportModule("JourneyChainTestButtons").Show = function() end
            dofile("Localization/l10n.lua")
        end)

        it("warns and leaves the diagram closed when opened in combat", function()
            fields[1] = {}
            inCombat = true
            neededFor.WhenChainsBuilt = spy.new(function() end)
            local print = require("luassert.stub")(Questie, "Print")

            diagram.Show(1, {}, {}, function() end)

            assert.stub(print).was.called_with(Questie, "Can't open the quest chain diagram while in combat.")
            print:revert()
            assert.spy(neededFor.WhenChainsBuilt).was.not_called()
            assert.are.equal(0, #shown)
        end)

        it("does not open when combat starts while waiting for quest data", function()
            fields[1] = {}
            local pending
            neededFor.WhenChainsBuilt = function(callback) pending = callback end
            diagram.Show(1, {}, {}, function() end)

            inCombat = true
            pending()

            assert.are.equal(0, #shown)
        end)

        it("does not open a chain that was closed while waiting for quest data", function()
            fields[1] = {}
            local pending
            neededFor.WhenChainsBuilt = function(callback) pending = callback end
            diagram.Show(1, {}, {}, function() end)

            diagram.Hide()
            pending()

            assert.are.equal(0, #shown)
            assert.spy(view.Hide).was.called(1)
        end)

        it("only opens the last one of several chains that were waiting for quest data", function()
            local pending = {}
            fields[1], fields[2] = {nextQuestInChain = 2}, {}
            neededFor.BuildChains(function() end)
            neededFor.WhenChainsBuilt = function(callback) pending[#pending + 1] = callback end

            diagram.Show(1, {}, {}, function() end)
            diagram.Show(2, {}, {}, function() end)
            for _, callback in ipairs(pending) do callback() end

            assert.are.equal(1, #shown)
            assert.are.equal(2, shown[1].id)
        end)

        it("opens the quest that replaced another one on Forever", function()
            LoadForeverBlacklist()
            for _, id in ipairs({8906, 84148}) do fields[id] = {nextQuestInChain = 8922, objectives = {[3] = {{21928}}}} end
            fields[8922] = {preQuestSingle = {8906, 84148}, nextQuestInChain = 8938}
            for _, id in ipairs({8938, 84172}) do
                fields[id] = {preQuestSingle = {8922}, nextQuestInChain = 8930, objectives = {[3] = {{16680}, {16676}}}}
            end
            fields[8930] = {preQuestSingle = {8938, 84172}}
            neededFor.BuildChains(function() end)

            for oldId, replacementId in pairs({[8906] = 84148, [8938] = 84172}) do
                assert.is_true(diagram.HasRelatedQuest(oldId))
                diagram.Show(oldId, {}, {8938, 8930}, function() end)

                local last = shown[#shown]
                assert.are.equal(replacementId, last.id)
                assert.are.equal(4, #last.graph.nodes)
                assert.are.equal(3, #last.graph.edges)
                assert.are.equal(last.graph.byId[84148], last.graph.byId[8922].incoming[1].from)
                assert.are.equal(last.graph.byId[8922], last.graph.byId[84172].incoming[1].from)
                assert.are.equal(last.graph.byId[84172], last.graph.byId[8930].incoming[1].from)
                assert.is_nil(last.graph.byId[8906])
                assert.is_nil(last.graph.byId[8938])
            end

            Questie.IsForever = false
            neededFor.BuildChains(function() end)
            diagram.Show(8906, {}, {}, function() end)
            assert.are.equal(8906, shown[#shown].id)
        end)

        it("passes on which quest was turned in", function()
            diagram.RefreshQuestState(1517)
            diagram.RefreshQuestState()

            assert.spy(view.Refresh).was.called_with(1517)
            assert.spy(view.Refresh).was.called(2)
        end)
    end)

    ---@param id QuestId
    ---@return JourneyChainDiagram.Graph
    local function BuildChain(id)
        neededFor.BuildChains(function() end)
        return diagram.Build(id, {}, {})
    end

    it("keeps map-hidden quests when they are prerequisites", function()
        QuestieLoader:ImportModule("QuestieQuestBlacklist").HIDE_ON_MAP = "HIDE_ON_MAP"
        fields[1], fields[2], fields[3] = {preQuestGroup = {2, 3}}, {}, {}
        hidden[3] = "HIDE_ON_MAP"
        for _, reason in ipairs({"HIDE_ON_MAP", true}) do
            hidden[1] = reason -- The quest itself can be opened for whatever reason it is hidden
            assert.is_true(diagram.CanShow(1))
            local graph = BuildChain(1)
            assert.is_not_nil(graph.byId[2])
            assert.is_not_nil(graph.byId[3])
        end
        assert.is_false(diagram.CanShow(404))
    end)

    describe("with missing requirements", function()
        it("marks a hidden mandatory clause or active quest requirement as incomplete", function()
            fields[12867], fields[13417] = {}, {}
            fields[12869] = {preQuestGroup = {12867, 13417}}
            fields[6921], fields[6922] = {}, {availableStartingWith = 6921}
            hidden[13417], hidden[6921] = true, true

            for _, id in ipairs({12869, 6922}) do
                local graph = BuildChain(id)
                assert.is_true(diagram.HasRelatedQuest(id))
                assert.is_true(graph.missingRequirements)
                assert.is_nil(graph.byId[13417])
                assert.is_nil(graph.byId[6921])
            end
            local fromHidden = BuildChain(6921)
            assert.are.equal("startsWith", fromHidden.byId[6922].incoming[1].kind)
            assert.is_nil(fromHidden.missingRequirements)

            hidden[13417], hidden[6921] = nil, nil
            local andGraph, activeGraph = BuildChain(12869), BuildChain(6922)
            assert.are.equal("AND", andGraph.byId[12869].incoming[1].from.operator)
            assert.are.equal("startsWith", activeGraph.byId[6922].incoming[1].kind)
            assert.is_nil(andGraph.missingRequirements)
            assert.is_nil(activeGraph.missingRequirements)
        end)

        it("marks an entirely hidden required choice incomplete until a source becomes visible", function()
            fields[302] = {preQuestSingle = {301}}
            fields[1499] = {preQuestSingle = {1470, 1485, 8344}, nextQuestInChain = 794}
            fields[794] = {}
            for _, id in ipairs({301, 1470, 1485, 8344}) do fields[id], hidden[id] = {}, true end

            for _, id in ipairs({302, 1499}) do
                local graph = BuildChain(id)
                assert.is_true(diagram.HasRelatedQuest(id))
                assert.is_true(graph.missingRequirements)
                assert.are.equal(0, #graph.byId[id].incoming)
            end

            hidden[1485] = nil
            local graph = BuildChain(1499)
            assert.are.equal(1485, graph.byId[1499].incoming[1].from.id)
            assert.is_nil(graph.missingRequirements)

            -- If the provider has no row at all, the declared requirement is still missing.
            fields[301] = nil
            assert.is_true(BuildChain(302).missingRequirements)
        end)

        it("stays complete when the only filtered inputs are optional breadcrumbs", function()
            fields[1], fields[2], fields[3] = {breadcrumbs = {2}, nextQuestInChain = 3}, {}, {}
            hidden[2] = true

            local graph = BuildChain(1)

            assert.is_nil(graph.byId[2])
            assert.is_nil(graph.missingRequirements)
        end)

        it("distinguishes losing an alternative from losing a mandatory clause", function()
            fields[1], fields[2], fields[3] = {exclusiveTo = {2}}, {exclusiveTo = {1}}, {}
            fields[4] = {preQuestGroup = {1, 3}}
            hidden[1] = true

            local graph = BuildChain(4)
            assert.is_nil(graph.missingRequirements)
            assert.are.equal("AND", graph.byId[4].incoming[1].from.operator)
            assert.is_not_nil(graph.byId[2])
            hidden[2] = true
            graph = BuildChain(4)
            assert.is_true(graph.missingRequirements)
            assert.are.equal(3, graph.byId[4].incoming[1].from.id)
        end)
    end)

    describe("junctions", function()
        it("keeps child quests apart from a quest that needs the same one finished", function()
            fields[310] = {childQuests = {308, 403}, nextQuestInChain = 311} -- Bitter Rivals
            fields[308], fields[403] = {parentQuest = 310}, {parentQuest = 310}
            fields[311] = {preQuestSingle = {310}}

            for _, id in ipairs({310, 308, 311, 403}) do
                local graph = BuildChain(id)
                for target, kind in pairs({[308] = "parent", [403] = "parent", [311] = "required"}) do
                    assert.are.equal(1, #graph.byId[target].incoming)
                    assert.are.equal(kind, graph.byId[target].incoming[1].kind)
                    assert.are.equal(graph.byId[310], graph.byId[target].incoming[1].from)
                end
            end
        end)

        it("connects every Call of Earth quest to the versions it accepts", function()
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

            for _, selected in ipairs({1516, 1517}) do
                local graph = BuildChain(selected)
                local shared, other = graph.byId[1518].incoming[1].from, graph.byId[1462].incoming[1].from
                assert.are.equal("XOR", shared.operator)
                assert.are.equal(3, #shared.incoming)
                assert.are.equal(3, #shared.outgoing)
                assert.are.equal("XOR", other.operator)
                assert.are.equal(2, #other.incoming)
                assert.are.equal(graph.byId[1517], graph.byId[1463].incoming[1].from)
            end
        end)

        it("shares one junction between quests with the same requirement, in any order", function()
            fields[20], fields[98387] = {nextQuestInChain = 115}, {}
            fields[19], fields[115] = {preQuestGroup = {20, 98387}}, {preQuestGroup = {98387, 20}}

            local graph = BuildChain(19)

            local junction = graph.byId[19].incoming[1].from
            assert.are.equal("AND", junction.operator)
            assert.are.equal(junction, graph.byId[115].incoming[1].from)
            assert.are.equal(5, #graph.nodes)
            assert.are.equal(4, #graph.edges)
        end)

        it("keeps different prerequisite rules separate for the same quests", function()
            fields[1], fields[2] = {}, {}
            fields[3], fields[6] = {preQuestGroup = {1, 2}}, {preQuestGroup = {1, 2}}
            fields[4], fields[5] = {preQuestSingle = {1, 2}}, {breadcrumbs = {1, 2}}

            local graph = BuildChain(1)

            local allOf, anyOf, optional = graph.byId[3].incoming[1], graph.byId[4].incoming[1], graph.byId[5].incoming[1]
            assert.are.equal("AND", allOf.from.operator)
            assert.are.equal("OR", anyOf.from.operator)
            assert.are.equal("OR", optional.from.operator)
            assert.are.equal("breadcrumb", optional.kind)
            assert.are_not.equal(anyOf.from, optional.from)
            assert.are.equal(allOf.from, graph.byId[6].incoming[1].from)
        end)

        it("gives a quest a connection to each group it is needed for", function()
            fields[1], fields[2], fields[3] = {}, {}, {}
            fields[4], fields[5] = {preQuestGroup = {1, 2}}, {preQuestGroup = {1, 3}}

            local edges = BuildChain(1).byId[1].outgoing

            assert.are.equal(2, #edges)
            assert.are.equal("AND", edges[1].to.operator)
            assert.are.equal("AND", edges[2].to.operator)
            assert.are_not.equal(edges[1].to, edges[2].to)
        end)

        it("shares the Wild Leather junction when the seasonal vest is hidden", function()
            fields[2854] = {}
            for _, id in ipairs({2855, 2856, 2857, 82656}) do fields[id] = {preQuestSingle = {2854}} end
            fields[2856].exclusiveTo, fields[82656].exclusiveTo = {82656}, {2856}
            hidden[82656] = true
            fields[2858], fields[2859] = {preQuestGroup = {2855, 2856, 2857}}, {preQuestGroup = {2855, 2856, 2857}}
            fields[2860] = {preQuestGroup = {2858, 2859}, nextQuestInChain = 5148}
            fields[5148] = {preQuestSingle = {2860}}

            for _, id in ipairs({2858, 2859, 2860}) do
                local graph = BuildChain(id)
                local junction = graph.byId[2858].incoming[1].from
                assert.are.equal(junction, graph.byId[2859].incoming[1].from)
                assert.are.equal("AND", junction.operator)
                assert.are.equal(3, #junction.incoming)
                assert.is_nil(graph.byId[82656])
                assert.is_nil(graph.missingRequirements)
            end
        end)

        it("keeps distinct prerequisite clauses separate when they reduce to the same visible inputs", function()
            fields[1], fields[2] = {exclusiveTo = {4}}, {exclusiveTo = {4}}
            fields[3], fields[4] = {}, {}
            hidden[1], hidden[2] = true, true
            fields[5], fields[6] = {preQuestGroup = {1, 3}}, {preQuestGroup = {2, 3}}
            fields[7] = {preQuestGroup = {5, 6}}

            local graph = BuildChain(7)

            local first, second = graph.byId[5].incoming[1].from, graph.byId[6].incoming[1].from
            assert.are_not.equal(first, second)
            assert.are.equal("AND", first.operator)
            assert.are.equal("AND", second.operator)
            assert.is_nil(graph.missingRequirements)
        end)

        it("shares a complete five-clause prerequisite across eight Whitepetal Lake-style targets", function()
            local group, reversed = {31760, 31764, 31768, 31772, 31776}, {}
            for index, id in ipairs(group) do
                fields[id], fields[id + 2] = {exclusiveTo = {id + 2}}, {exclusiveTo = {id}}
                reversed[#group - index + 1] = id + 2
            end
            for id = 31131, 31138 do fields[id] = {preQuestGroup = id % 2 == 0 and group or reversed} end

            local graph = BuildChain(31131)
            assert.are.equal(24, #graph.nodes)
            assert.are.equal(23, #graph.edges)
            local shared = graph.byId[31131].incoming[1].from
            assert.are.equal("AND", shared.operator)
            assert.are.equal(5, #shared.incoming)
            local choices = {}
            for _, edge in ipairs(shared.incoming) do
                assert.are.equal("XOR", edge.from.operator)
                assert.are.equal(2, #edge.from.incoming)
                local a, b = edge.from.incoming[1].from.id, edge.from.incoming[2].from.id
                choices[math.min(a, b)] = math.max(a, b)
            end
            for _, id in ipairs(group) do assert.are.equal(id + 2, choices[id]) end
            for id = 31131, 31138 do assert.are.equal(shared, graph.byId[id].incoming[1].from) end

            hidden[31760], hidden[31762] = true, true
            graph = BuildChain(31131)
            assert.is_true(graph.missingRequirements)
            assert.are_not.equal(graph.byId[31131].incoming[1].from, graph.byId[31132].incoming[1].from)
        end)

        it("marks follow-ups that exclude each other, but not one beside them", function()
            fields[40] = {nextQuestInChain = 60}
            fields[50], fields[60] = {preQuestSingle = {40}, exclusiveTo = {60}}, {preQuestSingle = {40}, exclusiveTo = {50}}
            fields[70] = {preQuestSingle = {40}}

            local graph = BuildChain(40)

            local fork = graph.byId[50].incoming[1].exclusiveFork
            assert.is_not_nil(fork)
            assert.are.equal(fork, graph.byId[60].incoming[1].exclusiveFork)
            assert.are.equal(2, #fork.quests)
            assert.is_nil(graph.byId[70].incoming[1].exclusiveFork)
        end)

        it("joins the breadcrumbs of a faction that exclude each other, also when only they know where they lead", function()
            local versions = {Alliance = {4965, 4968}, Horde = {4967, 4969}}
            fields[1799] = {breadcrumbs = {4965, 4968}}
            for faction, ids in pairs(versions) do
                for index, id in ipairs(ids) do
                    fields[id] = {
                        requiredRaces = faction == "Alliance" and ALLIANCE or HORDE, breadcrumbForQuestId = 1799, exclusiveTo = {ids[3 - index]},
                    }
                end
            end

            for faction, ids in pairs(versions) do
                player.faction = faction
                for _, selected in ipairs({1799, ids[1], ids[2]}) do
                    local target = BuildChain(selected).byId[1799]
                    assert.are.equal(1, #target.incoming)
                    assert.are.equal("breadcrumb", target.incoming[1].kind)
                    assert.are.equal("XOR", target.incoming[1].from.operator)
                    assert.are.equal(2, #target.incoming[1].from.incoming)
                end
            end
        end)

        it("joins child quests that exclude each other, but not one that is only excluded from one side", function()
            fields[1799] = {childQuests = {4962, 4963, 5000}, nextQuestInChain = 4961}
            fields[4961], fields[5000] = {}, {exclusiveTo = {4962}}
            fields[4962], fields[4963] = {exclusiveTo = {4963}}, {exclusiveTo = {4962}}

            local graph = BuildChain(1799)

            local junction = graph.byId[4962].incoming[1].from
            assert.are.equal("XOR", junction.operator)
            assert.are.equal(1, #junction.incoming)
            assert.are.equal(2, #junction.outgoing)
            assert.are.equal(graph.byId[1799], junction.incoming[1].from)
            assert.are.equal("parent", junction.incoming[1].kind)
            for _, id in ipairs({4962, 4963}) do
                assert.are.equal("parent", graph.byId[id].incoming[1].kind)
                assert.are.equal(junction, graph.byId[id].incoming[1].from)
            end
            assert.are.equal(graph.byId[1799], graph.byId[5000].incoming[1].from)
            assert.are.equal(graph.byId[1799], graph.byId[4961].incoming[1].from)
        end)
    end)
end)
