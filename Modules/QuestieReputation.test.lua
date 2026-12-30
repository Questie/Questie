dofile("setupTests.lua")
local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("QuestieReputation", function()
    ---@type QuestieReputation
    local QuestieReputation
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type QuestieQuest
    local QuestieQuest
    ---@type QuestieDB
    local QuestieDB
    ---@type Expansions
    local Expansions
    ---@type QuestieDBMock
    local mock

    before_each(function()
        _G.GetNumFactions = spy.new(function()
            return 1
        end)
        _G.GetFactionInfo = spy.new(function()
            return "Wintersaber Trainer", "They are a faction in Winterspring", 5, nil, nil, 4500, nil, nil, false, nil, nil, nil, nil, 589, false, nil
        end)
        _G.GetFactionInfoByID = spy.new(function()
            return "Wintersaber Trainer", "They are a faction in Winterspring", 5, nil, nil, 4500, nil, nil, false, nil, nil, nil, nil, 589, false, nil
        end)
        _G.IsPlayerSpell = spy.new(function()
            return false
        end)
        _G.IsInInstance = spy.new(function()
            return false
        end)
        _G.UnitAura = spy.new(function()
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
        end)

        Expansions = QuestieLoader:ImportModule("Expansions")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestiePlayer.HasRequiredRace = spy.new(function() return false end)
        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieQuest.ResetAutoblacklistCategory = spy.new(function() end)

        -- QuestieDB binds the provider schema and queries at file load.
        mock = LoadQuestieDBMock()
        dofile("Database/QuestieDB.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.raceKeys = {HUMAN = 1}

        dofile("Modules/QuestieReputation.lua")
        QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
    end)

    describe("Update", function()
        local ALDOR, SCRYERS = 932, 934
        local originalExpansion, originalReputation, originalUnitRace
        local factions
        ---@type JourneyFactions
        local JourneyFactions

        before_each(function()
            originalExpansion, originalReputation, originalUnitRace = Expansions.Current, _G.C_Reputation, _G.UnitRace
            Expansions.Current = Expansions.Cata
            factions = {}
            _G.C_Reputation = {
                GetNumFactions = function() return #factions end,
                GetFactionDataByIndex = function(index) return factions[index] end,
            }
            dofile("Modules/Journey/Data/JourneyFactions.lua")
            JourneyFactions = QuestieLoader:ImportModule("JourneyFactions")
        end)

        after_each(function()
            Expansions.Current, _G.C_Reputation, _G.UnitRace = originalExpansion, originalReputation, originalUnitRace
        end)

        it("uses a tracked zero for the Aldor and the starting value for the undiscovered Scryers", function()
            _G.UnitRace = function() return "Blood Elf", "BloodElf", 10 end
            mock.startingReputation[ALDOR] = -3500
            mock.startingReputation[SCRYERS] = 3500
            factions[1] = {factionID = ALDOR, name = "The Aldor", description = "", reaction = 4, currentStanding = 0}

            QuestieReputation:Update(true)

            assert.is_true(QuestieReputation.HasReputation({ALDOR, 0}, {ALDOR, 1}))
            assert.is_true(QuestieReputation.HasReputation({SCRYERS, 3500}, {SCRYERS, 3501}))
            assert.is_true(JourneyFactions.IsMet(ALDOR))
            assert.is_false(JourneyFactions.IsMet(SCRYERS))
        end)

        it("refreshes blocked quests on first discovery even when the standing stays Neutral", function()
            _G.UnitRace = function() return "Human", "Human", 1 end
            -- In Cata, More Marks of Kil'jaeden (10326) requires one point with the Aldor.
            local minimum = {ALDOR, 1}
            QuestieReputation:Update(true)
            assert.is_false(QuestieReputation.HasReputation(minimum, nil))

            factions[1] = {factionID = ALDOR, name = "The Aldor", description = "", reaction = 4, currentStanding = 250}
            local _, discovered = QuestieReputation:Update(false)

            assert.is_true(discovered)
            assert.is_true(QuestieReputation.HasReputation(minimum, nil))
            assert.is_true(JourneyFactions.IsMet(ALDOR))
            assert.spy(QuestieQuest.ResetAutoblacklistCategory).was.called_with("rep")
            QuestieReputation:Update(false)
            assert.spy(QuestieQuest.ResetAutoblacklistCategory).was.called(1)
        end)

        it("reports crossing one point with the Scryers in either direction without rediscovering them", function()
            factions[1] = {factionID = SCRYERS, name = "The Scryers", description = "", reaction = 4, currentStanding = 0}
            QuestieReputation:Update(true)

            factions[1].currentStanding = 1
            assert.are_same({true, false}, {QuestieReputation:Update(false)})

            factions[1].currentStanding = 250
            assert.are_same({false, false}, {QuestieReputation:Update(false)})

            factions[1].currentStanding = 0
            assert.are_same({true, false}, {QuestieReputation:Update(false)})
        end)

        it("still refreshes at the Wintersaber thresholds within Friendly and Honored", function()
            local trainers = {factionID = 589, name = "Wintersaber Trainers", description = "", reaction = 5, currentStanding = 4499}
            factions[1] = trainers
            QuestieReputation:Update(true)

            trainers.currentStanding = 4500
            assert.are_same({true, false}, {QuestieReputation:Update(false)})

            trainers.reaction, trainers.currentStanding = 6, 12999
            assert.are_same({true, false}, {QuestieReputation:Update(false)})
            trainers.currentStanding = 13000
            assert.are_same({true, false}, {QuestieReputation:Update(false)})
        end)
    end)

    describe("HasFactionAndReputationLevel", function()
        it("should detect if the player has reached the min required reputation value", function()
            QuestieReputation:Update()

            local requiredMinRep = { 589, 4500 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, nil)

            assert.is_true(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        it("should detect if the player has not reached the min required reputation value", function()
            QuestieReputation:Update()

            local requiredMinRep = { 589, 5000 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, nil)

            assert.is_false(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        it("should detect if the player exceeds the max required reputation value", function()
            QuestieReputation:Update()

            local requiredMaxRep = { 589, 4500 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(nil, requiredMaxRep)

            assert.is_true(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_false(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        it("should detect if the player has not reached the max required reputation value", function()
            QuestieReputation:Update()

            local requiredMaxRep = { 589, 5000 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(nil, requiredMaxRep)

            assert.is_true(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        it("should detect if the player has reached the min required reputation value and not the max required reputation value", function()
            QuestieReputation:Update()

            local requiredMinRep = { 589, 4500 }
            local requiredMaxRep = { 589, 5000 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, requiredMaxRep)

            assert.is_true(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        it("should detect if the player has not reached the min required reputation value and has not reached the max required reputation value", function()
            QuestieReputation:Update()

            local requiredMinRep = { 589, 5000 }
            local requiredMaxRep = { 589, 6000 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, requiredMaxRep)

            assert.is_false(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        it("should detect if the player does not know the faction", function()
            QuestieReputation:Update()

            local requiredMinRep = { 1, 4500 }
            local requiredMaxRep = { 1, 5000 }

            local aboveMinRep, hasMinFaction, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(requiredMinRep, requiredMaxRep)

            assert.is_false(aboveMinRep)
            assert.is_true(hasMinFaction)
            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)

        describe("for a faction the player hasn't met", function()
            local TIMBERMAW_HOLD, STORMWIND, WINTERSABER_TRAINERS = 576, 72, 589
            local HOSTILE, NEUTRAL = -6000, 0

            it("compares where QuestieDB says the player starts with the minimum", function()
                QuestieReputation:Update()
                mock.startingReputation[TIMBERMAW_HOLD] = -3500 -- Hostile, not Hated

                local aboveHostile = QuestieReputation:HasFactionAndReputationLevel({TIMBERMAW_HOLD, HOSTILE}, nil)
                local aboveNeutral = QuestieReputation:HasFactionAndReputationLevel({TIMBERMAW_HOLD, NEUTRAL}, nil)

                assert.are_same({true, false}, {aboveHostile, aboveNeutral})
            end)

            it("compares where QuestieDB says the player starts with the maximum", function()
                QuestieReputation:Update()
                mock.startingReputation[STORMWIND] = -42000 -- Hated, as every Horde race starts there

                local _, _, belowHostile, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(nil, {STORMWIND, HOSTILE})

                assert.is_true(belowHostile)
                assert.is_true(hasMaxFaction)
            end)

            it("uses the tracked standing once the player has met the faction", function()
                QuestieReputation:Update() -- Tracks Wintersaber Trainers at 4500
                mock.startingReputation[WINTERSABER_TRAINERS] = -42000

                local aboveMinRep = QuestieReputation:HasFactionAndReputationLevel({WINTERSABER_TRAINERS, 4500}, nil)

                assert.is_true(aboveMinRep)
            end)
        end)

        it("should detect if the player does not know the Darkmoon Faire faction", function()
            QuestieReputation:Update()

            local requiredMaxRep = { 909, 5000 }

            local _, _, belowMaxRep, hasMaxFaction = QuestieReputation:HasFactionAndReputationLevel(nil, requiredMaxRep)

            assert.is_true(belowMaxRep)
            assert.is_true(hasMaxFaction)
        end)
    end)

    describe("GetReputationReward", function()
        describe("combat buff bonuses", function()
            local originalInCombatLockdown, originalUnitAura, originalIsForever, originalExpansion, originalCTraits
            local diplomatRank

            before_each(function()
                originalInCombatLockdown = _G.InCombatLockdown
                originalUnitAura = _G.UnitAura
                originalIsForever = Questie.IsForever
                originalCTraits = _G.C_Traits
                diplomatRank = 0
                _G.C_Traits = {
                    GetConfigIDBySystemID = function() return 1 end,
                    GetConfigInfo = function() return {treeIDs = {1}} end,
                    GetTreeNodes = function() return {1} end,
                    GetNodeInfo = function() return {entryIDs = {1}, currentRank = diplomatRank} end,
                    GetEntryInfo = function() return {definitionID = 1} end,
                    GetDefinitionInfo = function() return {spellID = 1225485} end,
                }
                originalExpansion = Expansions.Current
                Expansions.Current = Expansions.Era
                Questie.IsForever = true
                _G.InCombatLockdown = function() return false end
                _G.UnitAura = spy.new(function(_, index)
                    if index == 1 then return nil, nil, nil, nil, nil, nil, nil, nil, nil, 46668 end
                end)
                QuestieDB.QueryQuestSingle = function() return {{909, 75}} end
            end)

            after_each(function()
                _G.InCombatLockdown = originalInCombatLockdown
                _G.UnitAura = originalUnitAura
                _G.C_Traits = originalCTraits
                Questie.IsForever = originalIsForever
                Expansions.Current = originalExpansion
            end)

            it("skips Forever combat aura reads without dropping the Human racial bonus", function()
                assert.are_same({{909, 82.5}}, QuestieReputation.GetReputationReward(1))
                _G.UnitAura:clear()
                _G.InCombatLockdown = function() return true end
                diplomatRank = 5

                assert.are_same({{909, 82.5}}, QuestieReputation.GetReputationReward(1))
                assert.spy(UnitAura).was.not_called()

                _G.InCombatLockdown = function() return false end
                diplomatRank = 0
                _G.UnitAura = spy.new(function() return nil end)
                assert.are_same({{909, 75}}, QuestieReputation.GetReputationReward(1))
                assert.spy(UnitAura).was.called_with("player", 1, "HELPFUL")
            end)

            it("keeps Classic reputation buff calculations active during combat", function()
                Questie.IsForever = false
                _G.InCombatLockdown = function() return true end

                assert.are_same({{909, 82.5}}, QuestieReputation.GetReputationReward(1))
                assert.spy(UnitAura).was.called_with("player", 1, "HELPFUL")
            end)
        end)

        it("should return the reputation reward for a quest", function()
            Questie.IsCata = false
            Expansions.Current = Expansions.Wotlk
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 250}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.spy(QuestieDB.QueryQuestSingle).was.called_with(1, "reputationReward")
            assert.are_same({{909, 250}}, reputationReward)
        end)

        it("should return an empty table when a quest has no reputation reward", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return nil
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.spy(QuestieDB.QueryQuestSingle).was.called_with(1, "reputationReward")
            assert.are_same({}, reputationReward)
        end)

        it("should return 10 as reward value for difficulty 1 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 1}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 10}}, reputationReward)
        end)

        it("should return 25 as reward value for difficulty 2 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 2}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 25}}, reputationReward)
        end)

        it("should return 75 as reward value for difficulty 3 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 75}}, reputationReward)
        end)

        it("should return 150 as reward value for difficulty 4 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 4}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 150}}, reputationReward)
        end)

        it("should return 250 as reward value for difficulty 5 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 5}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 250}}, reputationReward)
        end)

        it("should return 350 as reward value for difficulty 6 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 6}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 350}}, reputationReward)
        end)

        it("should return 500 as reward value for difficulty 7 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 7}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 500}}, reputationReward)
        end)

        it("should return 1000 as reward value for difficulty 8 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 8}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 1000}}, reputationReward)
        end)

        it("should return 5 as reward value for difficulty 9 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 9}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 5}}, reputationReward)
        end)

        it("should return DB value for unknown difficulty when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 99}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 99}}, reputationReward)
        end)

        it("should return -10 as reward value for difficulty -1 when Questie.IsCata is true", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, -1}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, -10}}, reputationReward)
        end)

        it("should respect diplomacy bonus for WotLK and before", function()
            Expansions.Current = Expansions.Wotlk
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 75}}
            end)
            QuestiePlayer.HasRequiredRace = spy.new(function() return true end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 82.5}}, reputationReward)
            assert.spy(QuestiePlayer.HasRequiredRace).was.called_with(QuestieDB.raceKeys.HUMAN)
        end)

        it("should respect diplomacy bonus", function()
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            QuestiePlayer.HasRequiredRace = spy.new(function() return true end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 82.5}}, reputationReward)
            assert.spy(QuestiePlayer.HasRequiredRace).was.called_with(QuestieDB.raceKeys.HUMAN)
        end)

        it("should not apply diplomacy bonus to reputation losses for WotLK and before", function()
            Expansions.Current = Expansions.Wotlk
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, -75}}
            end)
            QuestiePlayer.HasRequiredRace = spy.new(function() return true end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, -75}}, reputationReward)
            assert.spy(QuestiePlayer.HasRequiredRace).was.called_with(QuestieDB.raceKeys.HUMAN)
        end)

        it("should not apply diplomacy bonus to reputation losses", function()
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, -1}}
            end)
            QuestiePlayer.HasRequiredRace = spy.new(function() return true end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, -10}}, reputationReward)
            assert.spy(QuestiePlayer.HasRequiredRace).was.called_with(QuestieDB.raceKeys.HUMAN)
        end)

        it("should respect Mr. Popularity rank 1 guild perk", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            _G.IsPlayerSpell = spy.new(function(spellId)
                return spellId == 78634
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 78.75}}, reputationReward)
            assert.spy(_G.IsPlayerSpell).was.called_with(78634)
        end)

        it("should respect Mr. Popularity rank 2 guild perk", function()
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            _G.IsPlayerSpell = spy.new(function(spellId)
                return spellId == 78635
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 82.5}}, reputationReward)
            assert.spy(_G.IsPlayerSpell).was.called_with(78635)
        end)

        it("should respect DMF buff bonus", function()
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            _G.UnitAura = spy.new(function(_, i, _)
                if i == 1 then
                    return nil, nil, nil, nil, nil, nil, nil, nil, nil, 46668, nil
                end
                return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 82.5}}, reputationReward)
            assert.spy(UnitAura).was.called_with("player", 1, "HELPFUL")

        end)

        it("should respect Hallow's End Alliance buff bonus", function()
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            _G.UnitAura = spy.new(function(_, i, _)
                if i == 1 then
                    return nil, nil, nil, nil, nil, nil, nil, nil, nil, 95987, nil
                end
                return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 82.5}}, reputationReward)
            assert.spy(UnitAura).was.called_with("player", 1, "HELPFUL")
        end)

        it("should respect Hallow's End Horde buff bonus", function()
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            _G.UnitAura = spy.new(function(_, i, _)
                if i == 1 then
                    return nil, nil, nil, nil, nil, nil, nil, nil, nil, 24705, nil
                end
                return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 82.5}}, reputationReward)
            assert.spy(UnitAura).was.called_with("player", 1, "HELPFUL")
        end)

        it("should respect DMF + Hallow's End buff bonus", function()
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{909, 3}}
            end)
            _G.UnitAura = spy.new(function(_, i, _)
                if i == 1 then
                    return nil, nil, nil, nil, nil, nil, nil, nil, nil, 24705, nil
                end
                if i == 2 then
                    return nil, nil, nil, nil, nil, nil, nil, nil, nil, 46668, nil
                end
                return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)

            assert.are_same({{909, 90}}, reputationReward)
            assert.spy(UnitAura).was.called_with("player", 1, "HELPFUL")
        end)

        it("should show Sha'tar reputation on Aldor quests when player is below honored reputation with Sha'tar", function()
            Expansions.Current = Expansions.Cata
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {
                    {QuestieDB.factionIDs.THE_ALDOR, 8},
                    {QuestieDB.factionIDs.THE_SHATAR, 8},
                }
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_ALDOR, 1000},
                {QuestieDB.factionIDs.THE_SHATAR, 1000},
                {QuestieDB.factionIDs.THE_SCRYERS, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should show Sha'tar reputation on Scryers quests when player is below honored reputation with Sha'tar", function()
            Expansions.Current = Expansions.Cata
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {
                    {QuestieDB.factionIDs.THE_SCRYERS, 8},
                    {QuestieDB.factionIDs.THE_SHATAR, 8},
                }
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_SCRYERS, 1000},
                {QuestieDB.factionIDs.THE_SHATAR, 1000},
                {QuestieDB.factionIDs.THE_ALDOR, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should not show Sha'tar reputation on Aldor quests when player is already honored with Sha'tar", function()
            Expansions.Current = Expansions.Cata
            QuestieReputation.HasReputation = spy.new(function()
                return true
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {
                    {QuestieDB.factionIDs.THE_ALDOR, 8},
                    {QuestieDB.factionIDs.THE_SHATAR, 8},
                }
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_ALDOR, 1000},
                {QuestieDB.factionIDs.THE_SCRYERS, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should not show Sha'tar reputation on Scryers quests when player is already honored with Sha'tar", function()
            Expansions.Current = Expansions.Cata
            QuestieReputation.HasReputation = spy.new(function()
                return true
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {
                    {QuestieDB.factionIDs.THE_SCRYERS, 8},
                    {QuestieDB.factionIDs.THE_SHATAR, 8},
                }
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_SCRYERS, 1000},
                {QuestieDB.factionIDs.THE_ALDOR, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should show Scryers reputation penalty on Aldor quests for WotLK and before", function()
            Expansions.Current = Expansions.Wotlk
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{QuestieDB.factionIDs.THE_ALDOR, 1000}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_ALDOR, 1000},
                {QuestieDB.factionIDs.THE_SCRYERS, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should show Aldor reputation penalty on Scryers quests for WotLK and before", function()
            Expansions.Current = Expansions.Wotlk
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{QuestieDB.factionIDs.THE_SCRYERS, 1000}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_SCRYERS, 1000},
                {QuestieDB.factionIDs.THE_ALDOR, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should show Scryers reputation penalty on Aldor quests for Cata and beyond", function()
            Expansions.Current = Expansions.Cata
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{QuestieDB.factionIDs.THE_ALDOR, 8}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_ALDOR, 1000},
                {QuestieDB.factionIDs.THE_SCRYERS, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should show Aldor reputation penalty on Scryers quests for Cata and beyond", function()
            Expansions.Current = Expansions.Cata
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{QuestieDB.factionIDs.THE_SCRYERS, 8}}
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({
                {QuestieDB.factionIDs.THE_SCRYERS, 1000},
                {QuestieDB.factionIDs.THE_ALDOR, -1100},
            }, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.called_with({QuestieDB.factionIDs.THE_SHATAR, 9000}, nil)
        end)

        it("should not check Sha'tar reputation for pre TBC", function()
            Expansions.Current = Expansions.Era
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {
                    {QuestieDB.factionIDs.WINTERSABER_TRAINERS, 250},
                }
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({{QuestieDB.factionIDs.WINTERSABER_TRAINERS, 250}}, reputationReward)
            assert.spy(QuestieReputation.HasReputation).was.not_called()
        end)

        it("should respect Grand Commendation bonus", function()
            Expansions.Current = Expansions.MoP
            QuestieReputation.HasReputation = spy.new(function()
                return false
            end)
            QuestieDB.QueryQuestSingle = spy.new(function()
                return {{QuestieDB.factionIDs.SHADO_PAN, 5}}
            end)
            _G.GetFactionInfoByID = spy.new(function()
                return "Shado Pan", "They are a faction in Townlong Steppes", 5, nil, nil, 4500, nil, nil, false, nil, nil, nil, nil, 1270, true, nil
            end)

            local reputationReward = QuestieReputation.GetReputationReward(1)
            assert.are_same({{QuestieDB.factionIDs.SHADO_PAN, 500}}, reputationReward)
        end)
    end)

    describe("GetFactionName", function()
        it("should return nil without querying the API when the faction ID is not a number", function()
            _G.C_GossipInfo = {GetFriendshipReputation = spy.new(function() return {} end)}

            assert.is_nil(QuestieReputation.GetFactionName(nil))
            assert.spy(_G.C_GossipInfo.GetFriendshipReputation).was.not_called()
        end)

        it("should return friend name when found", function()
            _G.C_GossipInfo = {
                GetFriendshipReputation = spy.new(function()
                    return {name = "Jogu the Drunk"}
                end)
            }
            _G.GetFactionInfoByID = spy.new(function() end)

            local factionName = QuestieReputation.GetFactionName(1273)

            assert.is_equal("Jogu the Drunk", factionName)
            assert.spy(_G.C_GossipInfo.GetFriendshipReputation).was.called_with(1273)
            assert.spy(_G.GetFactionInfoByID).was.not_called()
        end)

        it("should return faction name when not a friend", function()
            _G.C_GossipInfo = {
                GetFriendshipReputation = spy.new(function()
                    return {}
                end)
            }
            _G.GetFactionInfoByID = spy.new(function()
                return "Wintersaber Trainers", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)

            local factionName = QuestieReputation.GetFactionName(589)

            assert.is_equal("Wintersaber Trainers", factionName)
            assert.spy(_G.C_GossipInfo.GetFriendshipReputation).was.called_with(589)
            assert.spy(_G.GetFactionInfoByID).was.called_with(589)
        end)

        it("should return nil when factionId is unknown", function()
            _G.C_GossipInfo = {
                GetFriendshipReputation = spy.new(function()
                    return {}
                end)
            }
            _G.GetFactionInfoByID = spy.new(function()
                return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)

            local factionName = QuestieReputation.GetFactionName(1)

            assert.is_nil(factionName)
            assert.spy(_G.C_GossipInfo.GetFriendshipReputation).was.called_with(1)
            assert.spy(_G.GetFactionInfoByID).was.called_with(1)
        end)

        -- The client only names the factions the player met
        describe("that the client doesn't know", function()
            local l10n

            before_each(function()
                _G.C_GossipInfo = {GetFriendshipReputation = function() return {} end}
                _G.GetFactionInfoByID = function() end
                dofile("Localization/l10n.lua")
                l10n = QuestieLoader:ImportModule("l10n")
                l10n.factionLookup = {[910] = {["enUS"] = "Brood of Nozdormu", ["deDE"] = "Brut Nozdormus"}}
            end)

            it("should be Questie's own name of the faction, in the language of the UI", function()
                l10n:SetUILocale("deDE")

                assert.are.equal("Brut Nozdormus", QuestieReputation.GetFactionName(910))
            end)

            it("should be the English name when there is none in the language of the UI", function()
                l10n:SetUILocale("frFR")

                assert.are.equal("Brood of Nozdormu", QuestieReputation.GetFactionName(910))
            end)

            it("should still be the client's name when it has one", function()
                _G.GetFactionInfoByID = function() return "Brut von Nozdormu" end

                assert.are.equal("Brut von Nozdormu", QuestieReputation.GetFactionName(910))
            end)
        end)

        -- One file for each version, which its TOC loads, like QuestieDB has one for each
        describe("Questie's names", function()
            local LOCALES = {"enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW"}

            ---@param path string Of the file in Localization/lookups/Factions
            ---@return table<FactionId, table<string, string>>
            local function Load(path)
                dofile("Localization/l10n.lua")
                local l10n = QuestieLoader:ImportModule("l10n")
                dofile("Localization/lookups/Factions/" .. path)
                return l10n.factionLookup
            end

            for _, case in ipairs({
                -- Like the reputation of a profession's specialization, which only the corrections of Era name
                {path = "Classic/classicLookupFactions.lua", has = {72, 910, 83, 471}, hasNot = {911, 2747}, stormwind = "Stormwind", ironforgeFr = "Ironforge"},
                {path = "Forever/foreverLookupFactions.lua", has = {72, 910, 2641, 2747}, hasNot = {911}, stormwind = "Stormwind",
                    ironforgeFr = "Forgefer"},
                {path = "TBC/tbcLookupFactions.lua", has = {72, 911, 1077}, hasNot = {1090, 2747}, stormwind = "Sturmwind"},
                {path = "Wotlk/wotlkLookupFactions.lua", has = {911, 1090}, hasNot = {1133}, stormwind = "Sturmwind"},
                {path = "Cata/cataLookupFactions.lua", has = {1090, 1133, 630}, hasNot = {1272}, stormwind = "Sturmwind"},
                {path = "MoP/mopLookupFactions.lua", has = {1090, 1272, 1492}, hasNot = {2747}, stormwind = "Sturmwind"},
            }) do
                it("should have the factions the quests of " .. case.path .. " need, in every supported language, named like its client", function()
                    local factionLookup = Load(case.path)

                    for _, factionId in ipairs(case.has) do
                        assert.is_not_nil(factionLookup[factionId], factionId)
                        for _, locale in ipairs(LOCALES) do
                            assert.is_truthy((factionLookup[factionId][locale] or "") ~= "", factionId .. " " .. locale)
                        end
                    end
                    for _, factionId in ipairs(case.hasNot) do
                        assert.is_nil(factionLookup[factionId], factionId)
                    end
                    assert.are.equal(case.stormwind, factionLookup[72]["deDE"])
                    if case.ironforgeFr then
                        assert.are.equal(case.ironforgeFr, factionLookup[47]["frFR"])
                    end
                end)

            -- Blizzard's names of the specializations of professions start with a space, to come first in a list
            it("should have names without spaces around them", function()
                for _, path in ipairs({"Classic/classicLookupFactions.lua", "Forever/foreverLookupFactions.lua", "TBC/tbcLookupFactions.lua",
                    "Wotlk/wotlkLookupFactions.lua", "Cata/cataLookupFactions.lua", "MoP/mopLookupFactions.lua"}) do
                    for factionId, names in pairs(Load(path)) do
                        for locale, name in pairs(names) do
                            assert.are.equal(name:match("^%s*(.-)%s*$"), name, path .. " " .. factionId .. " " .. locale)
                        end
                    end
                end
            end)
            end

            it("should leave out factions no quest needs, like tests and the forces of the battlegrounds", function()
                local factionLookup = Load("Forever/foreverLookupFactions.lua")

                for _, factionId in ipairs({1, 46, 709, 891, 2800, 2807}) do
                    assert.is_nil(factionLookup[factionId], factionId)
                end
            end)
        end)
    end)

    describe("GetReputationRewardString", function()
        it("should return formatted reputation string", function()
            _G.GetFactionInfoByID = spy.new(function()
                return "Darkmoon Faire", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
            end)
            local reputationReward = {
                {QuestieDB.factionIDs.DARKMOON_FAIRE, 250},
            }

            local reputationString = QuestieReputation.GetReputationRewardString(reputationReward)

            assert.is_equal("+250 Darkmoon Faire", reputationString)
        end)

        it("should return formatted reputation string with negative values", function()
            _G.GetFactionInfoByID = spy.new(function(factionId)
                if factionId == QuestieDB.factionIDs.THE_ALDOR then
                    return "The Aldor", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
                elseif factionId == QuestieDB.factionIDs.THE_SCRYERS then
                    return "The Scryers", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
                elseif factionId == QuestieDB.factionIDs.THE_SHATAR then
                    return "The Sha'tar", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
                end
                return nil
            end)
            local reputationReward = {
                {QuestieDB.factionIDs.THE_ALDOR, 1000},
                {QuestieDB.factionIDs.THE_SHATAR, 500},
                {QuestieDB.factionIDs.THE_SCRYERS, -1100},
            }

            local reputationString = QuestieReputation.GetReputationRewardString(reputationReward)

            assert.is_equal("+1000 The Aldor / +500 The Sha'tar / -1100 The Scryers", reputationString)
        end)

        it("should skip factions without a name", function()
            _G.GetFactionInfoByID = spy.new(function(factionId)
                if factionId == QuestieDB.factionIDs.DARKMOON_FAIRE then
                    return "Darkmoon Faire", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
                end
                return nil
            end)
            local reputationReward = {
                {QuestieDB.factionIDs.DARKMOON_FAIRE, 250},
                {12345, 250},
            }

            local reputationString = QuestieReputation.GetReputationRewardString(reputationReward)

            assert.is_equal("+250 Darkmoon Faire", reputationString)
            assert.spy(_G.GetFactionInfoByID).was.called_with(QuestieDB.factionIDs.DARKMOON_FAIRE)
            assert.spy(_G.GetFactionInfoByID).was.called_with(12345)
        end)
    end)
end)
