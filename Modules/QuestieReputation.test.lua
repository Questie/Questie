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
        LoadQuestieDBMock()
        dofile("Database/QuestieDB.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.raceKeys = {HUMAN = 1}

        dofile("Modules/QuestieReputation.lua")
        QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
    end)

    local GELKIS = 92
    local MAGRAM = 93
    local HATED, HOSTILE, UNFRIENDLY, NEUTRAL, FRIENDLY, HONORED, EXALTED = 1, 2, 3, 4, 5, 6, 8

    ---Mocks the reputations of a Classic client.
    ---@param factions {[1]: number, [2]: number, [3]: number, [4]: boolean}[] @factionId, standingId, barValue, atWarWith
    ---@param listedFactions table[]? @The factions the reputation list shows, when not all: the others are below a collapsed header
    local function _SetFactions(factions, listedFactions)
        local function _FactionInfo(faction)
            if (not faction) then
                return nil
            end
            local id, standingId, barValue, atWarWith = faction[1], faction[2], faction[3], faction[4]
            return "Faction " .. id, "A faction", standingId, nil, nil, barValue, atWarWith, true, false, nil, nil, nil, nil, id, false, nil
        end

        listedFactions = listedFactions or factions
        _G.GetNumFactions = function() return #listedFactions end
        _G.GetFactionInfo = function(index) return _FactionInfo(listedFactions[index]) end
        _G.GetFactionInfoByID = spy.new(function(factionId)
            for _, faction in pairs(factions) do
                if faction[1] == factionId then
                    return _FactionInfo(faction)
                end
            end
            return nil
        end)
    end

    ---Mocks the reputation of one faction as Forever's C_Reputation returns it by ID.
    ---@param factionData {factionID: number, reaction: number, atWarWith: boolean}
    local function _SetForeverFaction(factionData)
        _G.C_Reputation = {
            GetFactionDataByID = function(factionId)
                if factionId ~= factionData.factionID then
                    return nil
                end
                return {
                    name = "Faction " .. factionId, description = "A faction", reaction = factionData.reaction, currentStanding = 3000,
                    atWarWith = factionData.atWarWith, canToggleAtWar = true, isHeader = false, factionID = factionId,
                }
            end,
        }
    end

    describe("CanAttackFaction", function()
        local originalCReputation

        before_each(function()
            originalCReputation = _G.C_Reputation
        end)

        after_each(function()
            _G.C_Reputation = originalCReputation
        end)

        it("should return true for a faction the player has not discovered", function()
            _SetFactions({})

            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should return true up to Neutral", function()
            for _, standingId in pairs({HATED, HOSTILE, UNFRIENDLY, NEUTRAL}) do
                _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
                QuestieReputation.UpdateAttackableFactions()
                assert.is_false(QuestieReputation.CanAttackFaction(GELKIS), "standing " .. standingId)

                _SetFactions({{GELKIS, standingId, 0, false}})
                QuestieReputation.UpdateAttackableFactions()

                assert.is_true(QuestieReputation.CanAttackFaction(GELKIS), "standing " .. standingId)
            end
        end)

        it("should return false from Friendly on", function()
            for _, standingId in pairs({FRIENDLY, HONORED, EXALTED}) do
                _SetFactions({{GELKIS, NEUTRAL, 0, false}})
                QuestieReputation.UpdateAttackableFactions()
                assert.is_true(QuestieReputation.CanAttackFaction(GELKIS), "standing " .. standingId)

                _SetFactions({{GELKIS, standingId, 0, false}})
                QuestieReputation.UpdateAttackableFactions()

                assert.is_false(QuestieReputation.CanAttackFaction(GELKIS), "standing " .. standingId)
            end
        end)

        it("should return true when the player is at war with a Friendly faction", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, true}})

            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should return true when the player is at war with an Exalted faction", function()
            _SetFactions({{GELKIS, EXALTED, 42000, true}})

            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should tell the factions apart", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}, {MAGRAM, HATED, -6000, true}})

            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
            assert.is_true(QuestieReputation.CanAttackFaction(MAGRAM))
        end)

        it("should know a faction the reputation list does not show, as below a collapsed header", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}}, {})
            QuestieReputation:Update(true)

            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should keep its answer until UpdateAttackableFactions reads the faction again", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
            _SetFactions({{GELKIS, FRIENDLY, 3000, true}})

            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
            assert.spy(_G.GetFactionInfoByID).was.not_called()

            QuestieReputation.UpdateAttackableFactions()
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should read the standing and the at war state of Forever's faction data", function()
            _SetForeverFaction({factionID = GELKIS, reaction = FRIENDLY, atWarWith = false})
            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
            assert.is_true(QuestieReputation.CanAttackFaction(MAGRAM))

            _SetForeverFaction({factionID = GELKIS, reaction = FRIENDLY, atWarWith = true})
            QuestieReputation.UpdateAttackableFactions()
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))

            _SetForeverFaction({factionID = GELKIS, reaction = NEUTRAL, atWarWith = false})
            QuestieReputation.UpdateAttackableFactions()
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)
    end)

    describe("UpdateAttackableFactions", function()
        local originalCReputation

        before_each(function()
            originalCReputation = _G.C_Reputation
        end)

        after_each(function()
            _G.C_Reputation = originalCReputation
        end)

        it("should read nothing while CanAttackFaction was not asked about any faction", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})

            assert.is_nil(QuestieReputation.UpdateAttackableFactions())
            assert.spy(_G.GetFactionInfoByID).was.not_called()
        end)

        it("should only read the factions CanAttackFaction was asked about", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}, {MAGRAM, HATED, -6000, true}})
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}, {MAGRAM, HATED, -6000, true}})

            QuestieReputation.UpdateAttackableFactions()

            assert.spy(_G.GetFactionInfoByID).was.called(1)
            assert.spy(_G.GetFactionInfoByID).was.called_with(GELKIS)
        end)

        it("should report a faction reaching Friendly", function()
            _SetFactions({{GELKIS, NEUTRAL, 2900, false}, {MAGRAM, NEUTRAL, 0, false}})
            QuestieReputation.CanAttackFaction(GELKIS)
            QuestieReputation.CanAttackFaction(MAGRAM)
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}, {MAGRAM, NEUTRAL, 0, false}})

            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
            assert.is_true(QuestieReputation.CanAttackFaction(MAGRAM))
        end)

        it("should report a faction falling below Friendly", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, NEUTRAL, 2900, false}})

            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should report a Friendly faction the player went to war with", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, true}})

            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should report a Friendly faction the player made peace with", function()
            _SetFactions({{GELKIS, HONORED, 9000, true}})
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, HONORED, 9000, false}})

            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
        end)

        it("should report a faction found Friendly which was not discovered before", function()
            _SetFactions({})
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})

            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
        end)

        it("should report a change only once", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, true}})
            QuestieReputation.UpdateAttackableFactions()

            assert.is_nil(QuestieReputation.UpdateAttackableFactions())
            local _, _, attackabilityChanged = QuestieReputation:Update(false)
            assert.is_nil(attackabilityChanged)
        end)

        it("should not report an ordinary reputation gain", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}, {MAGRAM, HATED, -6000, true}})
            QuestieReputation.CanAttackFaction(GELKIS)
            QuestieReputation.CanAttackFaction(MAGRAM)
            _SetFactions({{GELKIS, FRIENDLY, 3500, false}, {MAGRAM, HATED, -6500, true}})

            assert.is_nil(QuestieReputation.UpdateAttackableFactions())
        end)

        it("should not report a new standing on the same side of Friendly", function()
            _SetFactions({{GELKIS, FRIENDLY, 5999, false}, {MAGRAM, HOSTILE, -3001, true}})
            QuestieReputation.CanAttackFaction(GELKIS)
            QuestieReputation.CanAttackFaction(MAGRAM)
            _SetFactions({{GELKIS, HONORED, 6000, false}, {MAGRAM, UNFRIENDLY, -3000, false}})

            assert.is_nil(QuestieReputation.UpdateAttackableFactions())
        end)

        it("should not report going to war with a faction the player can attack either way", function()
            _SetFactions({{MAGRAM, NEUTRAL, 0, false}})
            QuestieReputation.CanAttackFaction(MAGRAM)
            _SetFactions({{MAGRAM, NEUTRAL, 0, true}})

            assert.is_nil(QuestieReputation.UpdateAttackableFactions())
            assert.is_true(QuestieReputation.CanAttackFaction(MAGRAM))
        end)

        it("should report the at war state of Forever's faction data being toggled", function()
            _SetForeverFaction({factionID = GELKIS, reaction = FRIENDLY, atWarWith = false})
            QuestieReputation.CanAttackFaction(GELKIS)

            _SetForeverFaction({factionID = GELKIS, reaction = FRIENDLY, atWarWith = true})
            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))

            _SetForeverFaction({factionID = GELKIS, reaction = FRIENDLY, atWarWith = false})
            assert.are_same({[GELKIS] = true}, QuestieReputation.UpdateAttackableFactions())
            assert.is_false(QuestieReputation.CanAttackFaction(GELKIS))
        end)
    end)

    describe("Update", function()
        it("should report a faction reaching Friendly, next to its new standing", function()
            _SetFactions({{GELKIS, NEUTRAL, 2900, false}})
            QuestieReputation:Update(true)
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})

            local factionChanged, newFaction, attackabilityChanged = QuestieReputation:Update(false)

            assert.is_true(factionChanged)
            assert.is_false(newFaction)
            assert.are_same({[GELKIS] = true}, attackabilityChanged)
        end)

        it("should report a Friendly faction the player went to war with, without a standing change", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
            QuestieReputation:Update(true)
            QuestieReputation.CanAttackFaction(GELKIS)
            QuestieQuest.ResetAutoblacklistCategory:clear()
            _SetFactions({{GELKIS, FRIENDLY, 3000, true}})

            local factionChanged, newFaction, attackabilityChanged = QuestieReputation:Update(false)

            assert.is_false(factionChanged)
            assert.is_false(newFaction)
            assert.are_same({[GELKIS] = true}, attackabilityChanged)
            assert.spy(QuestieQuest.ResetAutoblacklistCategory).was.not_called()
        end)

        it("should report a faction the reputation list does not show, as below a collapsed header", function()
            _SetFactions({{GELKIS, NEUTRAL, 2900, false}}, {})
            QuestieReputation:Update(true)
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}}, {})

            local factionChanged, newFaction, attackabilityChanged = QuestieReputation:Update(false)

            assert.is_false(factionChanged)
            assert.is_false(newFaction)
            assert.are_same({[GELKIS] = true}, attackabilityChanged)
        end)

        it("should not report an ordinary reputation gain", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}, {MAGRAM, HATED, -6000, true}})
            QuestieReputation:Update(true)
            QuestieReputation.CanAttackFaction(GELKIS)
            QuestieReputation.CanAttackFaction(MAGRAM)
            _SetFactions({{GELKIS, FRIENDLY, 3500, false}, {MAGRAM, HATED, -6500, true}})

            local factionChanged, newFaction, attackabilityChanged = QuestieReputation:Update(false)

            assert.is_false(factionChanged)
            assert.is_false(newFaction)
            assert.is_nil(attackabilityChanged)
        end)

        it("should not report a faction CanAttackFaction was not asked about", function()
            _SetFactions({{GELKIS, NEUTRAL, 2900, false}})
            QuestieReputation:Update(true)
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})

            local factionChanged, _, attackabilityChanged = QuestieReputation:Update(false)

            assert.is_true(factionChanged)
            assert.is_nil(attackabilityChanged)
        end)

        it("should report nothing on the first init, when CanAttackFaction was not asked yet", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})

            local factionChanged, newFaction, attackabilityChanged = QuestieReputation:Update(true)

            assert.is_false(factionChanged)
            assert.is_true(newFaction)
            assert.is_nil(attackabilityChanged)
        end)

        -- QuestieQuest:SmoothReset runs Update(true): a change it is the first to notice must not be lost
        it("should report a change on a later init as well", function()
            _SetFactions({{GELKIS, FRIENDLY, 3000, false}})
            QuestieReputation:Update(true)
            QuestieReputation.CanAttackFaction(GELKIS)
            _SetFactions({{GELKIS, FRIENDLY, 3000, true}})

            local factionChanged, newFaction, attackabilityChanged = QuestieReputation:Update(true)

            assert.is_false(factionChanged)
            assert.is_false(newFaction)
            assert.are_same({[GELKIS] = true}, attackabilityChanged)
            assert.is_true(QuestieReputation.CanAttackFaction(GELKIS))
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
