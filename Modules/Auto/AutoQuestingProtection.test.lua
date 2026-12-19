dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("Quest protection with production eligibility", function()
    local db, mock, auto, breadcrumbs, active, expansions
    local nativeActive, nativeComplete, rewardQuest
    local globals

    local function Seed(rows)
        for id, fields in pairs(rows) do
            local row = {[db.questKeys.name] = fields.name or tostring(id)}
            for key, value in pairs(fields) do row[db.questKeys[key]] = value end
            mock.SetBaseRow("Quest", id, row)
        end
        db.Initialize()
    end

    before_each(function()
        globals = {}
        for _, key in ipairs({"CloseQuest", "GetQuestReward", "GetQuestID", "GetNumQuestChoices", "UnitGUID", "GetQuestLogIndexByID",
            "SelectQuestLogEntry", "SetAbandonQuest", "AbandonQuest", "C_QuestLog", "C_Timer"}) do
            globals[#globals + 1] = {key, _G[key]}
        end
        dofile("Modules/Libs/QuestieLoader.lua")
        mock = LoadQuestieDBMock()
        expansions = QuestieLoader:ImportModule("Expansions")
        expansions.Era, expansions.Tbc, expansions.Wotlk, expansions.Cata, expansions.MoP = 1, 2, 3, 4, 5
        expansions.Current = expansions.Era
        Questie.db.char.complete, Questie.db.char.hidden = {}, {}
        Questie.db.profile.autocomplete = true
        Questie.db.profile.autoModifier = "disabled"
        Questie.db.profile.autoAccept = {abandonBreadcrumbFollowup = true}
        Questie.Print = spy.new(function() end)

        nativeActive, nativeComplete = {}, {}
        _G.C_QuestLog = {
            IsQuestFlaggedCompleted = function(id) return nativeComplete[id] == true end,
            GetLogIndexForQuestID = function(id) return nativeActive[id] end,
        }
        _G.GetQuestID = function() return rewardQuest end
        _G.GetNumQuestChoices = function() return 1 end
        _G.UnitGUID = function() end
        _G.CloseQuest, _G.GetQuestReward = spy.new(function() end), spy.new(function() end)
        _G.SelectQuestLogEntry, _G.SetAbandonQuest = function() end, function() end
        _G.AbandonQuest = spy.new(function() end)

        QuestieLoader:ImportModule("SupportValidation").ValidateFactionTemplates = function() return true end
        QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        player.HasRequiredRace, player.HasRequiredClass = function() return true end, function() return true end
        player.GetPlayerLevel = function() return 90 end
        local lib = QuestieLoader:ImportModule("QuestieLib")
        lib.TableMemoizeFunction = function(_, fn) return setmetatable({}, {__index = function(_, key) return fn(key) end}) end
        lib.GetEffectiveQuestLevel = function(id)
            return 30, db.QueryQuestSingle(id, "requiredLevel") or 1, db.QueryQuestSingle(id, "requiredMaxLevel")
        end
        QuestieLoader:ImportModule("QuestieLink").GetQuestHyperLink = function() end
        QuestieLoader:ImportModule("TaintWatch").Note = function() end
        dofile("Localization/l10n.lua")
        dofile("Modules/QuestieCompat.lua")
        dofile("Modules/Quest/ActiveQuests.lua")
        dofile("Modules/Quest/DailyQuests/DailyQuests.lua")
        dofile("Database/QuestieDB.lua")
        db = QuestieLoader:ImportModule("QuestieDB")
        db.private.InitializeQuestTagInfoCorrections = function() end
        dofile("Modules/Quest/BreadcrumbQuests.lua")
        dofile("Modules/Auto/AutoQuesting.lua")
        active = QuestieLoader:ImportModule("ActiveQuests")
        breadcrumbs = QuestieLoader:ImportModule("BreadcrumbQuests")
        auto = QuestieLoader:ImportModule("AutoQuesting")
        auto.private.disallowedQuests = {turnIn = {}}
    end)

    after_each(function()
        for _, entry in ipairs(globals) do _G[entry[1]] = entry[2] end
    end)

    it("closes the first protected reward without scanning unrelated quest rows", function()
        local rows = {[11] = {}, [239] = {exclusiveTo = {11}}}
        for id = 1000, 1999 do rows[id] = {} end
        Seed(rows)
        breadcrumbs.WarmLinkIndexes(function() end)
        local read = db.QueryQuestSingle
        local queries = 0
        db.QueryQuestSingle = function(id, field)
            assert.is_true(id == 11 or id == 239)
            queries = queries + 1
            return read(id, field)
        end
        rewardQuest = 11
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.is_true(queries < 50)
    end)

    it("keeps Riverpaw Gnoll Bounty when Westbrook completed in the native state only", function()
        Seed({[11] = {breadcrumbs = {239}}, [76] = {}, [239] = {preQuestSingle = {76}, exclusiveTo = {11}}})
        Questie.db.char.complete[76], nativeActive[11], nativeComplete[239] = true, 4, true
        breadcrumbs.CheckQuestAcceptance(11)
        assert.spy(_G.AbandonQuest).was.not_called()
        assert.is_nil(Questie.db.char.complete[239])
        nativeComplete[239] = false
        breadcrumbs.CheckQuestAcceptance(11)
        assert.spy(_G.AbandonQuest).was.called(1)
    end)

    it("allows either order for verified selectors and their replacement quest variants", function()
        Seed({
            [9977] = {}, [12932] = {exclusiveTo = {9977, 12954}}, [12954] = {preQuestSingle = {9977}, exclusiveTo = {12932}},
            [8745] = {}, [11595] = {exclusiveTo = {8745}}, [11596] = {exclusiveTo = {8745}},
            [11597] = {preQuestGroup = {8745, 11585}, exclusiveTo = {11595, 11596}},
            [10212] = {}, [11585] = {exclusiveTo = {10212, 11586}}, [11586] = {preQuestSingle = {10212}, exclusiveTo = {11585}},
            [26726] = {}, [28174] = {exclusiveTo = {26726, 28416}}, [28416] = {preQuestSingle = {26726}, exclusiveTo = {28174}},
            [29907] = {breadcrumbs = {32018, 32019}}, [31076] = {preQuestSingle = {31068}, exclusiveTo = {29907, 31129}},
            [31129] = {preQuestGroup = {29907, 31068}, exclusiveTo = {31076}},
            [32018] = {exclusiveTo = {32019}}, [32019] = {exclusiveTo = {32018}}, [31068] = {},
        })
        Questie.db.char.complete[32018], Questie.db.char.complete[31068] = true, true
        local routes = {{9977, 12932}, {8745, 11595, 11596}, {10212, 11585}, {26726, 28174}, {29907, 31076}}
        for _, route in ipairs(routes) do
            for _, first in ipairs(route) do
                nativeActive, rewardQuest = {[first] = 3}, first
                breadcrumbs.CheckQuestAcceptance(first)
                auto.OnQuestComplete()
            end
        end
        assert.spy(_G.AbandonQuest).was.not_called()
        assert.spy(_G.CloseQuest).was.not_called()
        assert.spy(_G.GetQuestReward).was.called(11)
    end)

    it("allows both verified MoP selectors and the original quest variants in either order", function()
        expansions.Current = expansions.MoP
        Seed({
            [25860] = {}, [25951] = {preQuestSingle = {25860}, requiredLevel = 80},
            [29611] = {exclusiveTo = {25951, 29612}, nextQuestInChain = 31853, requiredLevel = 85},
            [29612] = {preQuestSingle = {25951}, exclusiveTo = {29611}, nextQuestInChain = 31853, requiredLevel = 85},
            [31853] = {preQuestSingle = {29611, 29612}},
            [31066] = {}, [31439] = {}, [31441] = {preQuestSingle = {31439}},
            [31087] = {preQuestSingle = {31066}, exclusiveTo = {31441, 31679}},
            [31679] = {preQuestGroup = {31066, 31441}, exclusiveTo = {31087}},
        })
        Questie.db.char.complete = {[25860] = true, [31066] = true, [31439] = true}
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        for _, test in ipairs({{25951, 81}, {25951, 90}, {29611, 90}, {31441, 90}, {31087, 90}}) do
            rewardQuest = test[1]
            player.GetPlayerLevel = function() return test[2] end
            nativeActive = {[rewardQuest] = 3}
            breadcrumbs.CheckQuestAcceptance(rewardQuest)
            auto.OnQuestComplete()
        end
        assert.spy(_G.AbandonQuest).was.not_called()
        assert.spy(_G.CloseQuest).was.not_called()
        assert.spy(_G.GetQuestReward).was.called(5)
    end)

    it("keeps The Lord of Blackrock on the selected Warsong Hold route", function()
        expansions.Current = expansions.Wotlk
        Seed({
            [7783] = {nextQuestInChain = 7784}, [7784] = {preQuestSingle = {7783}},
            [11585] = {}, [11595] = {preQuestGroup = {7783, 11585}, nextQuestInChain = 11598, requiredLevel = 68},
            [11596] = {preQuestSingle = {11585}, exclusiveTo = {7784}, nextQuestInChain = 11598, requiredLevel = 68},
            [11598] = {preQuestSingle = {11595, 11596}},
        })
        assert.are.same({11596}, breadcrumbs.GetOneWayLockedQuestIds(7784))
        rewardQuest, nativeActive[7784], nativeComplete[7783] = 7784, 3, true
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        player.GetPlayerLevel = function() return 60 end
        breadcrumbs.CheckQuestAcceptance(7784)
        auto.OnQuestComplete()

        player.GetPlayerLevel = function() return 78 end
        Questie.db.char.complete[11585], Questie.db.char.complete[11595] = true, true
        breadcrumbs.CheckQuestAcceptance(7784)
        auto.OnQuestComplete()
        assert.spy(_G.AbandonQuest).was.not_called()
        assert.spy(_G.CloseQuest).was.not_called()
        assert.spy(_G.GetQuestReward).was.called(2)
    end)

    it("protects optional leads when their breadcrumb is supplied by the provider", function()
        local faction
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        player.HasRequiredRace = function(mask) return not mask or mask == faction end
        Seed({
            [11984] = {}, [12412] = {}, [12212] = {},
            [12208] = {breadcrumbForQuestId = 11984, preQuestSingle = {12412}, requiredRaces = 2},
            [12210] = {breadcrumbForQuestId = 11984, preQuestSingle = {12212}, requiredRaces = 1},
            [1218] = {breadcrumbs = {11177}}, [11177] = {requiredRaces = 1, breadcrumbForQuestId = 1218},
            [11225] = {breadcrumbForQuestId = 1218, requiredRaces = 2},
            [11999] = {}, [11996] = {breadcrumbForQuestId = 11999, requiredRaces = 2},
        })
        Questie.db.char.complete = {[12412] = true, [12212] = true}
        local cases = {
            {"Wotlk", 11984, 12208, 2}, {"Wotlk", 11984, 12210, 1},
            {"Tbc", 1218, 11177, 1}, {"Tbc", 1218, 11225, 2}, {"Wotlk", 1218, 11177, 1}, {"Wotlk", 1218, 11225, 2},
            {"Cata", 11999, 11996, 2}, {"MoP", 11999, 11996, 2},
        }
        for _, case in ipairs(cases) do
            local flavor, target, lead, race = unpack(case)
            faction = race
            expansions.Current = expansions[flavor]
            rewardQuest, nativeActive, nativeComplete = target, {[target] = 3}, {}
            _G.AbandonQuest:clear()
            _G.CloseQuest:clear()
            _G.GetQuestReward:clear()
            breadcrumbs.CheckQuestAcceptance(target)
            auto.OnQuestComplete()
            assert.spy(_G.AbandonQuest).was.called(1)
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.not_called()

            nativeComplete[lead] = true
            breadcrumbs.CheckQuestAcceptance(target)
            auto.OnQuestComplete()
            assert.spy(_G.AbandonQuest).was.called(1)
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.called(1)
        end

        nativeComplete = {}
        Seed({[11999] = {preQuestSingle = {11996}}, [11996] = {nextQuestInChain = 11999, requiredRaces = 2}})
        assert.are.same({}, breadcrumbs.GetBreadcrumbIds(11999, true))
        breadcrumbs.CheckQuestAcceptance(11999)
        auto.OnQuestComplete()
        assert.spy(_G.AbandonQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(2)
    end)

    it("protects a verified child while its parent is only in the native log", function()
        Seed({[533] = {}, [535] = {parentQuest = 533}, [11789] = {}, [11920] = {parentQuest = 11789},
            [800] = {}, [801] = {parentQuest = 800}})
        for _, pair in ipairs({{533, 535}, {11789, 11920}}) do
            local parent, child = unpack(pair)
            rewardQuest, nativeActive[parent] = parent, 3
            assert.is_nil(active.Get(parent))
            assert.is_false(db.IsDoable(child))
            _G.CloseQuest:clear()
            _G.GetQuestReward:clear()
            auto.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.not_called()
            nativeComplete[child] = true
            auto.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.called(1)
        end
        rewardQuest, nativeActive[800] = 800, 3
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(2)
    end)

    local function ExpectPendingThenReadyThenComplete(target, prerequisite, lead, expectedFirst)
        rewardQuest, nativeActive[target] = target, 3
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(Questie.Print).was.called_with(Questie, expectedFirst)
        Questie.db.char.complete[prerequisite] = true
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(2)
        assert.spy(_G.GetQuestReward).was.not_called()
        nativeComplete[lead] = true
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(2)
        assert.spy(_G.GetQuestReward).was.called(1)
    end

    it("protects Senir's Observations before Frostmane Hold while The Stolen Journal is pending", function()
        Seed({[182] = {}, [218] = {name = "The Stolen Journal", preQuestSingle = {182}},
            [282] = {name = "Senir's Observations", exclusiveTo = {287}, preQuestSingle = {218}},
            [287] = {name = "Frostmane Hold", disabledByQuest = 420}, [420] = {preQuestSingle = {282}}})
        ExpectPendingThenReadyThenComplete(287, 218, 282,
            "Complete The Stolen Journal to unlock Senir's Observations before turning in Frostmane Hold.")
    end)

    it("protects Taking a Stand before Defend the Stand while its earlier prerequisite is pending", function()
        expansions.Current = expansions.Wotlk
        Seed({[12503] = {name = "Defend the Stand"}, [12630] = {name = "Kickin' Nass and Takin' Manes", preQuestSingle = {12884}},
            [12795] = {name = "Taking a Stand", preQuestSingle = {12630}, breadcrumbForQuestId = 12503}, [12884] = {}})
        Questie.db.char.complete[12884] = true
        ExpectPendingThenReadyThenComplete(12503, 12630, 12795,
            "Complete Kickin' Nass and Takin' Manes to unlock Taking a Stand before turning in Defend the Stand.")
    end)

    it("protects the Anglers introduction before a daily sets its lock marker", function()
        expansions.Current = expansions.MoP
        dofile("Modules/Quest/DailyQuests/QuestHubs.lua")
        QuestieLoader:ImportModule("DailyQuests").Initialize()
        Seed({[30613] = {name = "Armored Carp"}, [31001] = {}, [30633] = {}, [30634] = {},
            [30637] = {name = "The Guo-Lai Halls", preQuestGroup = {30633, 30634}},
            [31369] = {name = "The Anglers", preQuestGroup = {31001, 30637}, exclusiveTo = {31371}}, [31371] = {}})
        Questie.db.char.complete[31001], Questie.db.char.complete[30633], Questie.db.char.complete[30634] = true, true, true
        ExpectPendingThenReadyThenComplete(30613, 30637, 31369,
            "Complete The Guo-Lai Halls to unlock The Anglers before turning in Armored Carp.")
    end)

    it("requires an attainable alternative and never uses the guarded reward as its own prerequisite", function()
        Seed({[11] = {}, [239] = {exclusiveTo = {11}, preQuestSingle = {11, 240, 241}},
            [240] = {requiredMaxLevel = 30}, [241] = {requiredRaces = 2}})
        QuestieLoader:ImportModule("QuestiePlayer").HasRequiredRace = function(mask) return mask ~= 2 end
        db.Initialize()
        rewardQuest, nativeActive[11] = 11, 3
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.not_called()
        assert.spy(_G.GetQuestReward).was.called(1)

        Seed({[242] = {preQuestGroup = {-241}}, [239] = {exclusiveTo = {11}, preQuestSingle = {11, 242, 243}}, [243] = {}})
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(1)
        assert.spy(Questie.Print).was.called_with(Questie, "Complete 243 to unlock 239 before turning in 11.")
    end)

    it("protects all Anglers dailies while either faction can finish its active Klaxxi lead", function()
        expansions.Current = expansions.MoP
        dofile("Modules/Quest/DailyQuests/QuestHubs.lua")
        local dailies = QuestieLoader:ImportModule("DailyQuests")
        dailies.Initialize()

        local faction
        QuestieLoader:ImportModule("QuestiePlayer").HasRequiredRace = function(mask) return not mask or mask == 0 or mask == faction end
        local rows = {
            [30637] = {}, [31371] = {}, [31001] = {name = "Falling Down", breadcrumbs = {31390, 31391}},
            [31390] = {requiredRaces = 1, breadcrumbForQuestId = 31001},
            [31391] = {requiredRaces = 2, breadcrumbForQuestId = 31001},
            [31369] = {name = "The Anglers", requiredRaces = 1, preQuestGroup = {31001, 30637}, exclusiveTo = {31371}},
            [31370] = {name = "The Anglers", requiredRaces = 2, preQuestGroup = {31001, 30637}, exclusiveTo = {31371}},
        }
        for _, daily in ipairs(dailies.hubs.THE_ANGLERS.quests) do rows[daily] = {} end
        Seed(rows)
        Questie.db.char.complete[30637] = true

        for _, route in ipairs({{1, 31390, 31369}, {2, 31391, 31370}}) do
            local race, lead, introduction = unpack(route)
            faction = race
            nativeActive, nativeComplete = {[lead] = 2}, {}
            assert.is_false(db.IsDoable(31001, false, true, nil, breadcrumbs.GetProtectionState()))
            _G.CloseQuest:clear()
            _G.GetQuestReward:clear()
            for _, daily in ipairs(dailies.hubs.THE_ANGLERS.quests) do
                rewardQuest = daily
                auto.OnQuestComplete()
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Complete Falling Down to unlock The Anglers before turning in " .. daily .. ".")
            end
            assert.spy(_G.CloseQuest).was.called(14)
            assert.spy(_G.GetQuestReward).was.not_called()
            nativeActive[lead], nativeComplete[lead] = nil, true
            auto.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(15)
            nativeComplete[31001], nativeComplete[introduction] = true, true
            auto.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(15)
            assert.spy(_G.GetQuestReward).was.called(1)
        end
    end)

    it("never finishes the guarded reward as a breadcrumb or bypasses an active exclusion", function()
        Seed({[11] = {}, [239] = {exclusiveTo = {11}, preQuestSingle = {240}},
            [240] = {breadcrumbs = {11}}, [241] = {}})
        rewardQuest, nativeActive = 11, {[11] = 2, [241] = 3}
        auto.OnQuestComplete()
        Seed({[240] = {breadcrumbs = {241}, exclusiveTo = {241}}})
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.not_called()
        assert.spy(_G.GetQuestReward).was.called(2)
    end)

    it("pays out Ashenvale Hunt while the native-only lead already rules out its rivals", function()
        Seed({[235] = {exclusiveTo = {742, 6382}}, [742] = {exclusiveTo = {235, 6382}}, [882] = {},
            [6382] = {exclusiveTo = {235, 742}, preQuestSingle = {882}, availableUntilCompleted = 6383},
            [6383] = {breadcrumbs = {235, 742}}})
        rewardQuest, Questie.db.char.complete[882], nativeActive[235] = 6383, true, 3
        assert.is_nil(active.Get(235))
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.not_called()
        assert.spy(_G.GetQuestReward).was.called(1)
        nativeActive[235] = nil
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(1)
    end)

    it("describes the mutually exclusive Wintergarde prerequisite paths as options", function()
        expansions.Current = expansions.Wotlk
        Seed({
            [11250] = {}, [12235] = {},
            [12171] = {exclusiveTo = {12235, 12297}, nextQuestInChain = 12174},
            [12297] = {preQuestSingle = {11250}, exclusiveTo = {12171, 12235}, nextQuestInChain = 12298},
            [12174] = {preQuestSingle = {12171}, exclusiveTo = {12235, 12298}, nextQuestInChain = 12235},
            [12298] = {preQuestSingle = {12297}, exclusiveTo = {12174, 12235}, nextQuestInChain = 12235},
        })
        rewardQuest, nativeActive[12235], nativeComplete[11250] = 12235, 3, true
        auto.OnQuestComplete()
        local messages = {}
        for _, call in ipairs(Questie.Print.calls) do messages[#messages + 1] = call.vals[2] end
        assert.are.same({
            "Abandon 12235 first to reopen these quest routes: 12171, 12174, 12297, 12298.",
            "One option before turning in 12235 is to complete 12171 to unlock 12174.",
            "One option before turning in 12235 is to complete 12297 to unlock 12298.",
        }, messages)
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.not_called()

        nativeComplete[12171], nativeComplete[12174] = true, true
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(1)
    end)

    it("protects Ashenvale Hunt as soon as the blocking lead leaves the native log", function()
        Seed({[235] = {exclusiveTo = {742, 6382}}, [742] = {exclusiveTo = {235, 6382}}, [882] = {},
            [6382] = {exclusiveTo = {235, 742}, preQuestSingle = {882}, availableUntilCompleted = 6383},
            [6383] = {breadcrumbs = {235, 742}}})
        rewardQuest, Questie.db.char.complete[882], nativeActive[235] = 6383, true, 3
        local acceptance = active.Add(235, {})
        dofile("Modules/EventHandler/QuestEventHandler.lua")
        local events = QuestieLoader:ImportModule("QuestEventHandler")
        _G.C_Timer = {NewTicker = spy.new(function() return {} end)}
        auto.OnQuestComplete()
        assert.spy(_G.GetQuestReward).was.called(1)

        nativeActive[235] = nil
        events.QuestRemoved(235)
        assert.spy(_G.C_Timer.NewTicker).was.called(1)
        assert.are.equal(acceptance, active.Get(235))
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(1)

        nativeComplete[235] = true
        auto.OnQuestComplete()
        assert.spy(_G.CloseQuest).was.called(1)
        assert.spy(_G.GetQuestReward).was.called(2)
    end)
end)
