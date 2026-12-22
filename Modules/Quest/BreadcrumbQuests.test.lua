dofile("setupTests.lua")
dofile("Modules/Libs/QuestieLib.lua")
dofile("Database/Corrections/QuestieQuestBlacklist.lua")
dofile("Modules/Quest/ActiveQuests.lua")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
dofile("Localization/l10n.lua")

local QUEST_ID = 123

describe("BreadcrumbQuests", function()
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type QuestieAnnounce
    local QuestieAnnounce
    ---@type BreadcrumbQuests
    local BreadcrumbQuests
    local playerLevel

    before_each(function()
        _G.GetQuestLogIndexByID = function(id) return id == QUEST_ID and 1 or 0 end
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = false
        Questie.db.profile.autoAccept = {enabled = false, abandonBreadcrumbFollowup = false}
        Questie.db.char.complete = {}
        Questie.db.char.hidden = {}
        QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}

        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.QueryQuestSingle = function() return nil end
        QuestieDB.QuestPointers = {[101] = true, [102] = true, [103] = true}
        QuestieDB.IsRepeatable = function() return false end
        QuestieDB.IsDailyQuest = function() return false end
        QuestieDB.IsWeeklyQuest = function() return false end
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        playerLevel = 1
        QuestiePlayer.GetPlayerLevel = function() return playerLevel end
        ActiveQuests.Reset()
        QuestieAnnounce = QuestieLoader:ImportModule("QuestieAnnounce")

        dofile("Modules/Quest/BreadcrumbQuests.lua")
        BreadcrumbQuests = QuestieLoader:ImportModule("BreadcrumbQuests")
    end)

    describe("one-way exclusive quests", function()
        local questFields, questLogIndexes

        before_each(function()
            Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
            questFields = {
                [218] = {name = "The Stolen Journal"},
                [282] = {name = "Senir's Observations", exclusiveTo = {287}, preQuestSingle = {218}},
                [287] = {name = "Frostmane Hold", disabledByQuest = 420},
                [420] = {name = "Senir's Observations", preQuestSingle = {282}},
                [994] = {exclusiveTo = {995}},
                [995] = {exclusiveTo = {994}},
            }
            QuestieDB.QuestPointers = questFields
            QuestieDB.QueryQuestSingle = function(questId, key) return questFields[questId][key] end
            QuestiePlayer.HasRequiredRace = function(mask) return not mask end
            QuestiePlayer.HasRequiredClass = function(mask) return not mask end
            QuestieLoader:ImportModule("QuestieLink").GetQuestHyperLink = function() return nil end
            Questie.Print = spy.new(function() end)
            questLogIndexes = {[287] = 4}
            _G.GetQuestLogIndexByID = function(questId) return questLogIndexes[questId] or 0 end
            _G.SelectQuestLogEntry = spy.new(function() end)
            _G.SetAbandonQuest = function() end
            _G.AbandonQuest = spy.new(function() end)
        end)

        it("abandons Frostmane Hold and names quest 282 even with a prerequisite pending", function()
            ActiveQuests.Add(287, {})

            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.SelectQuestLogEntry).was.called_with(4)
            assert.spy(_G.AbandonQuest).was.called(1)
            assert.spy(Questie.Print).was.called_with(Questie,
                "Automatically abandoned quest Frostmane Hold because accepting it would make Senir's Observations unavailable.")
        end)

        it("allows acceptance in the safe order", function()
            ActiveQuests.Add(282, {})
            BreadcrumbQuests.CheckQuestAcceptance(282)
            ActiveQuests.Reset()
            Questie.db.char.complete[282] = true
            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("honors acceptance markers before or after lifecycle bookkeeping", function()
            local routes = {{13684, 13593, 13686}, {13691, 13707, 13687}, {29577, 30086, 30087}}
            for _, route in ipairs(routes) do
                local first, otherCity, marker = unpack(route)
                questFields[first], questFields[otherCity], questFields[marker] = {}, {exclusiveTo = {first, marker}}, {}
            end
            for _, route in ipairs(routes) do
                local first, blocked, marker = unpack(route)
                questLogIndexes[first] = 1
                assert.are.same({blocked}, BreadcrumbQuests.GetOneWayLockedQuestIds(first))
                BreadcrumbQuests.CheckQuestAcceptance(first, marker)
                assert.is_nil(Questie.db.char.complete[marker])
                Questie.db.char.complete[marker] = true
                BreadcrumbQuests.CheckQuestAcceptance(first)
            end
            assert.spy(_G.AbandonQuest).was.not_called()
        end)

        it("allows either member of a reciprocal pair", function()
            questLogIndexes = {[994] = 1}
            BreadcrumbQuests.CheckQuestAcceptance(994)
            questLogIndexes = {[995] = 1}
            BreadcrumbQuests.CheckQuestAcceptance(995)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("allows either Succubus starter when the blocked quests require the opposite starter", function()
            questFields[1472] = {exclusiveTo = {1507}}
            questFields[1476] = {preQuestSingle = {1472}, exclusiveTo = {1507}}
            questFields[1474] = {preQuestSingle = {1476}, exclusiveTo = {1507}}
            questFields[1507] = {exclusiveTo = {1472}}
            questFields[1508] = {preQuestSingle = {1507}, exclusiveTo = {1472}}
            questFields[1509] = {preQuestSingle = {1508}, exclusiveTo = {1472}}
            questLogIndexes = {[1472] = 1}
            BreadcrumbQuests.CheckQuestAcceptance(1472)
            questLogIndexes = {[1507] = 1}
            BreadcrumbQuests.CheckQuestAcceptance(1507)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("allows all three Brood of Nozdormu ring starters", function()
            questFields[8747] = {exclusiveTo = {8752, 8757}}
            questFields[8748] = {preQuestSingle = {8747}, exclusiveTo = {8752, 8757}}
            questFields[8752] = {exclusiveTo = {8747, 8757}}
            questFields[8753] = {preQuestSingle = {8752}, exclusiveTo = {8747, 8757}}
            questFields[8757] = {exclusiveTo = {8747, 8752}}
            questFields[8758] = {preQuestSingle = {8757}, exclusiveTo = {8747, 8752}}
            for _, starterId in ipairs({8747, 8752, 8757}) do
                questLogIndexes = {[starterId] = 1}
                BreadcrumbQuests.CheckQuestAcceptance(starterId)
            end

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("does not protect repeatable Symbol of Life replacement handouts", function()
            QuestieDB.IsRepeatable = function(id) return id == 1789 or id == 1790 end
            questFields[1784], questFields[1787] = {}, {}
            questFields[1789], questFields[1790] = {exclusiveTo = {1784}}, {exclusiveTo = {1787}}
            for _, id in ipairs({1784, 1787}) do
                questLogIndexes = {[id] = 1}
                BreadcrumbQuests.CheckQuestAcceptance(id)
            end
            assert.spy(_G.AbandonQuest).was.not_called()
        end)

        it("allows The Mogu Menace before the other Shado-Pan routes unlock", function()
            QuestieDB.IsDailyQuest = function(id) return id == 31039 end
            questFields[31039] = {}
            for _, id in ipairs({30933, 31127, 31128, 31220, 31221}) do
                questFields[id] = {exclusiveTo = {31039}}
            end
            questLogIndexes = {[31039] = 1}
            BreadcrumbQuests.CheckQuestAcceptance(31039)
            assert.spy(_G.AbandonQuest).was.not_called()
        end)

        it("allows the normal and Nefarian versions of The Defense of Warsong Hold", function()
            questFields[8745] = {}
            questFields[11595] = {exclusiveTo = {8745}}
            questFields[11596] = {exclusiveTo = {8745}}
            questFields[11597] = {exclusiveTo = {11595, 11596}, preQuestGroup = {8745}}
            for _, id in ipairs({11595, 11596}) do
                questLogIndexes = {[id] = 1}
                BreadcrumbQuests.CheckQuestAcceptance(id)
            end
            assert.spy(_G.AbandonQuest).was.not_called()
        end)

        describe("synthetic prerequisite routes", function()
            local sharedPrerequisite, blockedQuest, acceptedQuest = 900001, 900002, 900003
            local opposingPrerequisite, substitutePrerequisite = 900004, 900005

            before_each(function()
                questFields = {
                    [sharedPrerequisite] = {},
                    [blockedQuest] = {name = "Blocked quest", exclusiveTo = {acceptedQuest}, preQuestSingle = {sharedPrerequisite}},
                    [acceptedQuest] = {name = "Accepted quest", exclusiveTo = {opposingPrerequisite}},
                    [opposingPrerequisite] = {exclusiveTo = {substitutePrerequisite, acceptedQuest}},
                    [substitutePrerequisite] = {exclusiveTo = {opposingPrerequisite}},
                }
                QuestieDB.QuestPointers = questFields
                questLogIndexes = {[acceptedQuest] = 4}
            end)

            it("still protects a quest when one of its alternative prerequisites can be done first", function()
                questFields[blockedQuest].preQuestSingle = {opposingPrerequisite, sharedPrerequisite}

                BreadcrumbQuests.CheckQuestAcceptance(acceptedQuest)

                assert.spy(_G.AbandonQuest).was.called(1)
            end)

            it("skips a quest whose required group includes a strict prerequisite on the opposing route", function()
                questFields[blockedQuest].preQuestSingle = nil
                questFields[blockedQuest].preQuestGroup = {sharedPrerequisite, -opposingPrerequisite}

                BreadcrumbQuests.CheckQuestAcceptance(acceptedQuest)

                assert.spy(_G.AbandonQuest).was.not_called()
            end)

            it("still protects a quest whose group prerequisite can be fulfilled by an exclusive alternative", function()
                questFields[blockedQuest].preQuestSingle = nil
                questFields[blockedQuest].preQuestGroup = {sharedPrerequisite, opposingPrerequisite}

                BreadcrumbQuests.CheckQuestAcceptance(acceptedQuest)

                assert.spy(_G.AbandonQuest).was.called(1)
            end)

            it("protects a one-way quest even when the accepted quest has a separate reciprocal exclusion", function()
                BreadcrumbQuests.CheckQuestAcceptance(acceptedQuest)

                assert.spy(_G.AbandonQuest).was.called(1)
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Automatically abandoned quest Accepted quest because accepting it would make Blocked quest unavailable.")
            end)
        end)

        it("allows acceptance when the blocked quest is already active or belongs to another race", function()
            ActiveQuests.Add(282, {})
            BreadcrumbQuests.CheckQuestAcceptance(287)
            ActiveQuests.Reset()
            questFields[282].requiredRaces = 1
            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("allows acceptance when the blocked quest is in the native log but still waiting for objectives", function()
            questLogIndexes[282] = 2
            assert.is_nil(ActiveQuests.Get(282))

            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("allows acceptance when the blocked quest is above its required maximum level", function()
            questFields[282].requiredMaxLevel = 77
            playerLevel = 80

            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("allows accepting Warchief's Command: Ashenvale when To the Mor'shan Rampart is unavailable", function()
            questFields[28493] = {name = "Warchief's Command: Ashenvale!"}
            questFields[28876] = {name = "To the Mor'shan Rampart", exclusiveTo = {28493}}
            questLogIndexes[28493] = 1
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests[28876] = true

            BreadcrumbQuests.CheckQuestAcceptance(28493)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)

        it("still protects a blocked quest hidden only on the map", function()
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests[282] = QuestieQuestBlacklist.HIDE_ON_MAP

            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.called(1)
        end)

        it("ignores removed breadcrumbs but protects the available Silithus lead", function()
            questFields[8280] = {breadcrumbs = {8275, 8276, 99999}}
            questFields[8275], questFields[8276] = {}, {}
            QuestieDB.QueryQuestSingle = function(id, key) return (questFields[id] or {})[key] end
            questLogIndexes = {[8280] = 1}
            local hidden = QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests
            hidden[8275], hidden[8276] = true, true
            BreadcrumbQuests.CheckQuestAcceptance(8280)
            assert.spy(_G.AbandonQuest).was.not_called()

            hidden[8275] = QuestieQuestBlacklist.HIDE_ON_MAP
            BreadcrumbQuests.CheckQuestAcceptance(8280)
            assert.spy(_G.AbandonQuest).was.called(1)
        end)

        it("protects Chillwind Point instead of Dispelling Evil's erroneous self-link", function()
            questFields[8414] = {breadcrumbs = {8414}}
            questFields[8415] = {breadcrumbForQuestId = 8414}
            local links = spy.new(function() return "quest link" end)
            local QuestieLink = QuestieLoader:ImportModule("QuestieLink")
            QuestieLink.GetQuestHyperLink = links
            questLogIndexes = {[8414] = 1}
            for _, objectivesLoaded in ipairs({true, false}) do
                ActiveQuests.Reset()
                if objectivesLoaded then ActiveQuests.Add(8414, {}) end
                Questie.db.char.complete[8415] = nil
                links:clear()
                BreadcrumbQuests.CheckQuestAcceptance(8414)
                assert.spy(links).was.called_with(QuestieLink, 8415)
                Questie.db.char.complete[8415] = true
                links:clear()
                BreadcrumbQuests.CheckQuestAcceptance(8414)
                assert.spy(links).was.not_called()
            end
            assert.spy(_G.AbandonQuest).was.called(2)
        end)

        it("protects declared breadcrumbs without reversing ordinary chain links", function()
            local Expansions = QuestieLoader:ImportModule("Expansions")
            local previous, wotlk, cata, mop = Expansions.Current, Expansions.Wotlk, Expansions.Cata, Expansions.MoP
            Expansions.Wotlk, Expansions.Cata, Expansions.MoP = 3, 4, 5
            local cases = {{12795, 12503, 3}, {12469, 12044, 3}, {12542, 12545, 3}, {13227, 13036, 3},
                {13226, 13036, 3}, {11302, 11313, 3}, {11312, 11313, 3}, {11996, 11999, 3},
                {12542, 12545, 4}, {12542, 12545, 5}, {26176, 26842, 5}, {24632, 24684, 5}}
            local abandonCounts = {}
            for _, case in ipairs(cases) do
                local lead, target, expansion = unpack(case)
                Expansions.Current = expansion
                Questie.db.char.complete[lead] = nil
                questFields[lead], questFields[target] = {nextQuestInChain = target}, {breadcrumbs = {lead}}
                questLogIndexes = {[target] = 1}
                _G.AbandonQuest:clear()
                BreadcrumbQuests.CheckQuestAcceptance(target)
                Questie.db.char.complete[lead] = true
                BreadcrumbQuests.CheckQuestAcceptance(target)
                abandonCounts[#abandonCounts + 1] = #_G.AbandonQuest.calls
            end
            questFields[800], questFields[801] = {nextQuestInChain = 801}, {preQuestSingle = {800}}
            questLogIndexes = {[801] = 1}
            _G.AbandonQuest:clear()
            BreadcrumbQuests.CheckQuestAcceptance(801)
            Expansions.Current, Expansions.Wotlk, Expansions.Cata, Expansions.MoP = previous, wotlk, cata, mop
            for index in ipairs(cases) do assert.are.equal(1, abandonCounts[index]) end
            assert.spy(_G.AbandonQuest).was.not_called()
        end)

        it("announces daily leads without abandoning their follow-ups, including reverse-only links", function()
            Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
            QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)
            questFields[32200], questFields[32729] = {}, {breadcrumbForQuestId = 32200}
            questFields[32118], questFields[32449] = {breadcrumbs = {32449}}, {}
            QuestieDB.IsDailyQuest = function(id) return id == 32729 or id == 32449 end
            for _, pair in ipairs({{32200, 32729}, {32118, 32449}}) do
                local target, lead = unpack(pair)
                questLogIndexes[target] = 1
                BreadcrumbQuests.CheckQuestAcceptance(target)
                assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called_with(target, lead)
            end
            assert.spy(_G.AbandonQuest).was.not_called()
        end)

        it("warns about Valik when Infiltration is accepted, before the missive is looted", function()
            questFields[533] = {name = "Infiltration", childQuests = {535}, objectives = {[3] = {{3601}}}}
            questFields[535] = {name = "Valik", parentQuest = 533}
            QuestieDB.QueryItemSingle = function(id, field)
                assert.are.equal(3601, id)
                return ({questRewards = {535}, npcDrops = {2240, 2241}})[field]
            end
            QuestieDB.IsDoable = function() return true end
            questLogIndexes = {[533] = 1}
            BreadcrumbQuests.CheckQuestAcceptance(533)
            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.called_with(Questie, "Complete Valik before turning in Infiltration.")
            Questie.db.char.complete[535] = true
            BreadcrumbQuests.CheckQuestAcceptance(533)
            assert.spy(Questie.Print).was.called(1)
        end)

        it("still protects a blocked quest hidden by the player", function()
            Questie.db.char.hidden[282] = true

            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.called(1)
        end)

        it("allows acceptance when the protection option is off", function()
            Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false

            BreadcrumbQuests.CheckQuestAcceptance(287)

            assert.spy(_G.AbandonQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
        end)
    end)

    it("warms only the breadcrumb index for announcements and reads one field on first ordinary acceptance", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)
        local reads, yields = {}, 0
        for id = 1000, 1999 do QuestieDB.QuestPointers[id] = true end
        QuestieDB.QueryQuestSingle = function(id, field)
            reads[field] = (reads[field] or 0) + 1
            if id == 101 and field == "breadcrumbForQuestId" then return QUEST_ID end
        end
        BreadcrumbQuests.WarmLinkIndexes(function() yields = yields + 1 end)
        assert.are.same({breadcrumbForQuestId = 1003}, reads)
        assert.are.equal(1003, yields)

        reads = {}
        BreadcrumbQuests.CheckQuestAcceptance(1000)
        assert.are.same({breadcrumbs = 1}, reads)
        BreadcrumbQuests.CheckQuestAcceptance(QUEST_ID)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called_with(QUEST_ID, 101)
    end)

    it("indexes only spells that lock quests and refreshes them on correction", function()
        local fields = {[101] = {requiredSpell = -101}, [102] = {requiredSpell = 101}, [103] = {requiredSpell = -101}}
        QuestieDB.QuestPointers = fields
        QuestieDB.QueryQuestSingle = function(id, field) return fields[id][field] end
        local wasForever = Questie.IsForever
        Questie.IsForever = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        BreadcrumbQuests.WarmLinkIndexes(function() end)
        Questie.IsForever = wasForever
        assert.are.same({[101] = true, [103] = true}, BreadcrumbQuests.GetTrainingLocks(101))
        fields[103].requiredSpell = -202
        BreadcrumbQuests.RefreshLinkIndexes(fields, {[103] = true})
        assert.are.same({[101] = true}, BreadcrumbQuests.GetTrainingLocks(101))
        assert.are.same({[103] = true}, BreadcrumbQuests.GetTrainingLocks(202))
        local originalSpell = _G.C_Spell
        _G.C_Spell = {GetSpellName = function(id) if id == 202 then return "Recipe" end end}
        local candidates, spellId = BreadcrumbQuests.GetTrainingLocks(nil, "Recipe")
        assert.are.same({[103] = true}, candidates)
        assert.are.equal(202, spellId)
        _G.C_Spell = {GetSpellName = function() return "Same name" end}
        assert.is_nil(BreadcrumbQuests.GetTrainingLocks(nil, "Same name"))
        _G.C_Spell = originalSpell
    end)

    it("invalidates stale snapshots and refreshes only changed quest links after a correction", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        local fields = {[101] = {breadcrumbForQuestId = 201, exclusiveTo = {201}, availableUntilCompleted = 201}}
        QuestieDB.QuestPointers = fields
        local reads = {}
        QuestieDB.QueryQuestSingle = function(id, field)
            reads[#reads + 1] = id
            return (fields[id] or {})[field]
        end
        local swapped = false
        BreadcrumbQuests.WarmLinkIndexes(function()
            if not swapped then
                swapped = true
                fields = {[102] = {breadcrumbForQuestId = 202, exclusiveTo = {202}, availableUntilCompleted = 202}}
                QuestieDB.QuestPointers = fields
            end
        end)
        assert.are.same({}, BreadcrumbQuests.GetBreadcrumbIds(201, true))
        assert.are.same({102}, BreadcrumbQuests.GetBreadcrumbIds(202, true))

        local previousPointers = QuestieDB.QuestPointers
        fields = {[102] = {breadcrumbForQuestId = 203, exclusiveTo = {203}, availableUntilCompleted = 203}, [103] = {}}
        QuestieDB.QuestPointers = fields
        reads = {}
        BreadcrumbQuests.RefreshLinkIndexes(previousPointers, {[102] = true})
        assert.are.same({102, 102, 102}, reads)
        assert.are.same({}, BreadcrumbQuests.GetBreadcrumbIds(202, true))
        assert.are.same({102}, BreadcrumbQuests.GetBreadcrumbIds(203, true))
        assert.is_nil(BreadcrumbQuests.GetRewardLocks(202))
        assert.are.same({[102] = true}, BreadcrumbQuests.GetRewardLocks(203))
    end)

    it("checks the post-reward choice without changing the log or ignoring an active parent requirement", function()
        local fields = {
            [100] = {}, [102] = {availableUntilCompleted = 100, exclusiveTo = {103}},
            [103] = {exclusiveTo = {102}, preQuestSingle = {100}},
        }
        QuestieDB.QuestPointers = fields
        QuestieDB.QueryQuestSingle = function(id, field) return fields[id][field] end
        local state = {active = {[100] = true}, completed = {}}
        BreadcrumbQuests.CanProtectNow = function(id, after)
            assert.are.equal(103, id)
            assert.is_true(after.completed[100])
            assert.is_false(after.active[100])
            return not after.active[104]
        end

        assert.is_true(BreadcrumbQuests.IsReplacedAtTurnIn(100, 102, state))
        assert.are.same({active = {[100] = true}, completed = {}}, state)
        state.active[104] = true
        assert.is_false(BreadcrumbQuests.IsReplacedAtTurnIn(100, 102, state))
        state.active[104], fields[102].parentQuest = nil, 100
        assert.is_false(BreadcrumbQuests.IsReplacedAtTurnIn(100, 102, state))
    end)

    it("restarts a yielded index when a correction changes links without changing the quest IDs", function()
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        local target = 201
        QuestieDB.QuestPointers = {[101] = true}
        QuestieDB.QueryQuestSingle = function(id, field)
            if id ~= 101 then return end
            if field == "exclusiveTo" then return {target} end
            if field == "breadcrumbForQuestId" or field == "availableUntilCompleted" then return target end
        end

        BreadcrumbQuests.WarmLinkIndexes(function()
            if target == 201 then
                target = 202
                BreadcrumbQuests.RefreshLinkIndexes(QuestieDB.QuestPointers, {[101] = true})
            end
        end)

        assert.are.same({}, BreadcrumbQuests.GetBreadcrumbIds(201, true))
        assert.are.same({101}, BreadcrumbQuests.GetBreadcrumbIds(202, true))
        assert.are.same({}, BreadcrumbQuests.GetOneWayLockedQuestIds(201, nil, {active = {}, completed = {}}))
        assert.are.same({101}, BreadcrumbQuests.GetOneWayLockedQuestIds(202, nil, {active = {}, completed = {}}))
        assert.is_nil(BreadcrumbQuests.GetRewardLocks(201))
        assert.are.same({[101] = true}, BreadcrumbQuests.GetRewardLocks(202))
    end)

    it("should do nothing for quests without breadcrumbs", function()
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end

        local abandonCalls = 0
        _G.GetQuestLogIndexByID = function() return 1 end
        _G.SelectQuestLogEntry = function() end
        _G.SetAbandonQuest = function() end
        _G.AbandonQuest = function() abandonCalls = abandonCalls + 1 end

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.are.equal(0, abandonCalls)
    end)

    it("should abandon with fallback names when the quests are missing from the database", function()
        QuestieLoader:ImportModule("QuestieLink").GetQuestHyperLink = function() return nil end
        Questie.Print = spy.new(function() end)
        _G.GetQuestLogIndexByID = function() return 1 end
        _G.SelectQuestLogEntry = function() end
        _G.SetAbandonQuest = function() end
        _G.AbandonQuest = function() end

        local result = BreadcrumbQuests.AbandonQuest(QUEST_ID, 101)

        assert.is_true(result)
        assert.spy(Questie.Print).was.called_with(Questie,
            "Automatically abandoned quest no quest name because accepting it would make no quest name unavailable.")
    end)

    it("should do nothing when all breadcrumbs are completed", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        Questie.db.char.complete = {[101] = true, [102] = true}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101, 102}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        local abandonCalls = 0
        _G.GetQuestLogIndexByID = function() return 1 end
        _G.SelectQuestLogEntry = function() end
        _G.SetAbandonQuest = function() end
        _G.AbandonQuest = function() abandonCalls = abandonCalls + 1 end

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
        assert.are.equal(0, abandonCalls)
    end)

    it("should announce every incomplete breadcrumb when quest is newly accepted", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101, 102, 103}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called(3)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called_with(QUEST_ID, 101)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called_with(QUEST_ID, 102)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called_with(QUEST_ID, 103)
    end)

    it("should NOT announce when questAnnounceIncompleteBreadcrumb is disabled", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = false
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101, 102}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should abandon the quest using the last incomplete breadcrumb", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = false
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101, 102, 103}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end

        local linkedQuestIds = {}
        QuestieLoader:ImportModule("QuestieLink").GetQuestHyperLink = function(...)
            for i = 1, select("#", ...) do
                local arg = select(i, ...)
                if type(arg) ~= "table" then
                    table.insert(linkedQuestIds, arg)
                end
            end
            return "link"
        end

        local abandonCalls = 0
        _G.GetQuestLogIndexByID = function(questId) return questId == QUEST_ID and 1 or 0 end
        _G.SelectQuestLogEntry = function() end
        _G.SetAbandonQuest = function() end
        _G.AbandonQuest = function() abandonCalls = abandonCalls + 1 end

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.are.equal(1, abandonCalls)
        assert.are.same({QUEST_ID, 103}, linkedQuestIds)
    end)

    it("should not abandon when autoAccept.abandonBreadcrumbFollowup is disabled", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = false
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101, 102}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end

        local abandonCalls = 0
        _G.GetQuestLogIndexByID = function(id) return id == QUEST_ID and 1 or 0 end
        _G.SelectQuestLogEntry = function() end
        _G.SetAbandonQuest = function() end
        _G.AbandonQuest = function() abandonCalls = abandonCalls + 1 end

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.are.equal(0, abandonCalls)
    end)

    it("should skip breadcrumb for wrong race", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            elseif questId == 101 and key == "requiredRaces" then
                return 1 -- Human only (numeric race mask)
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = spy.new(function(_requiredRaces)
            -- Player is Orc (race 2), breadcrumb requires Human (race 1)
            return false
        end)
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestiePlayer.HasRequiredRace).was.called_with(1)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should skip breadcrumb for wrong class", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            elseif questId == 101 and key == "requiredClasses" then
                return 1 -- Warrior only (numeric class mask)
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = spy.new(function(_requiredClasses)
            -- Player is Mage (class 8), breadcrumb requires Warrior (class 1)
            return false
        end)
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestiePlayer.HasRequiredClass).was.called_with(1)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should skip breadcrumb when exclusive quest is completed", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {[201] = true} -- Exclusive quest completed
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            elseif questId == 101 and key == "exclusiveTo" then
                return {201}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should skip breadcrumb when exclusive quest is in current questlog", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})
        ActiveQuests.Add(201, {}) -- Exclusive quest in log

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            elseif questId == 101 and key == "exclusiveTo" then
                return {201}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should skip breadcrumb when availableUntilCompleted quest is completed", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {[301] = true} -- availableUntilCompleted quest completed
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            elseif questId == 101 and key == "availableUntilCompleted" then
                return 301
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should announce breadcrumb when availableUntilCompleted quest is NOT completed", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {} -- availableUntilCompleted quest NOT completed
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            elseif questId == 101 and key == "availableUntilCompleted" then
                return 301
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called(1)
        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called_with(QUEST_ID, 101)
    end)

    it("should skip breadcrumb when breadcrumb quest is already in the quest log", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})
        ActiveQuests.Add(101, {}) -- Breadcrumb quest in log

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.not_called()
    end)

    it("should announce and abandon when both options enabled", function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
        Questie.db.char.complete = {}
        ActiveQuests.Reset()
        ActiveQuests.Add(QUEST_ID, {})

        QuestieDB.QueryQuestSingle = spy.new(function(questId, key)
            if questId == QUEST_ID and key == "breadcrumbs" then
                return {101, 102}
            end
            return nil
        end)
        QuestiePlayer.HasRequiredRace = function() return true end
        QuestiePlayer.HasRequiredClass = function() return true end
        QuestieAnnounce.IncompleteBreadcrumbQuest = spy.new(function() end)

        local linkedQuestIds = {}
        QuestieLoader:ImportModule("QuestieLink").GetQuestHyperLink = function(...)
            for i = 1, select("#", ...) do
                local arg = select(i, ...)
                if type(arg) ~= "table" then
                    table.insert(linkedQuestIds, arg)
                end
            end
            return "link"
        end

        local abandonCalls = 0
        _G.GetQuestLogIndexByID = function(questId) return questId == QUEST_ID and 1 or 0 end
        _G.SelectQuestLogEntry = function() end
        _G.SetAbandonQuest = function() end
        _G.AbandonQuest = function() abandonCalls = abandonCalls + 1 end

        BreadcrumbQuests.CheckQuestBreadcrumbs(QUEST_ID)

        assert.spy(QuestieAnnounce.IncompleteBreadcrumbQuest).was.called(2)
        assert.are.equal(1, abandonCalls)
        assert.are.same({QUEST_ID, 102}, linkedQuestIds)
    end)
end)
