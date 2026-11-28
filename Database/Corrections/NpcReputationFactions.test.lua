dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("NpcReputationFactions", function()
    ---@type NpcReputationFactions
    local NpcReputationFactions
    ---@type QuestieDB
    local QuestieDB

    local GELKIS = 92
    local MAGRAM = 93

    ---@type Expansions
    local Expansions
    local currentExpansion
    local originalError

    before_each(function()
        -- The faction IDs come from the shared QuestieDB mock through the real QuestieDB.lua, as in the addon. Setting them
        -- here would hide a key the mock or the provider lacks: a nil value just leaves the NPC out of the table.
        LoadQuestieDBMock()
        dofile("Database/QuestieDB.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        Expansions = QuestieLoader:ImportModule("Expansions")
        currentExpansion = Expansions.Current
        Expansions.Current = Expansions.Era
        originalError = Questie.Error
        Questie.Error = spy.new(function() end)

        dofile("Database/Corrections/NpcReputationFactions.lua")
        NpcReputationFactions = QuestieLoader:ImportModule("NpcReputationFactions")
    end)

    after_each(function()
        Expansions.Current = currentExpansion
        Questie.Error = originalError
    end)

    describe("factionByNpcId", function()
        it("should list the centaurs on Era with the faction IDs of QuestieDB", function()
            local npcCount = 0
            for _, factionId in pairs(NpcReputationFactions.factionByNpcId) do
                npcCount = npcCount + 1
                assert.is_true(factionId == GELKIS or factionId == MAGRAM)
            end

            assert.are_equal(GELKIS, QuestieDB.factionIDs.GELKIS_CLAN_CENTAUR)
            assert.are_equal(MAGRAM, QuestieDB.factionIDs.MAGRAM_CLAN_CENTAUR)
            assert.are_equal(27, npcCount)
            assert.is_nil(NpcReputationFactions.GetFactionId(1))
            assert.spy(Questie.Error).was.not_called()
        end)

        describe("when QuestieDB lacks a faction ID", function()
            local factionIDs

            before_each(function()
                factionIDs = QuestieDB.factionIDs
            end)

            after_each(function()
                QuestieDB.factionIDs = factionIDs
            end)

            for _, missingKey in pairs({"GELKIS_CLAN_CENTAUR", "MAGRAM_CLAN_CENTAUR"}) do
                it("should list no NPC at all and report it once without " .. missingKey, function()
                    QuestieDB.factionIDs = {GELKIS_CLAN_CENTAUR = GELKIS, MAGRAM_CLAN_CENTAUR = MAGRAM}
                    QuestieDB.factionIDs[missingKey] = nil

                    dofile("Database/Corrections/NpcReputationFactions.lua")

                    assert.is_nil(next(NpcReputationFactions.factionByNpcId))
                    -- Questie.Error does not exist yet while the addon loads its files
                    assert.spy(Questie.Error).was.not_called()

                    assert.is_nil(NpcReputationFactions.GetFactionId(4646))
                    assert.is_nil(NpcReputationFactions.GetFactionId(4638))

                    assert.spy(Questie.Error).was.called(1)
                end)
            end

            it("should report nothing for an expansion after Era, which lists no NPC anyway", function()
                QuestieDB.factionIDs = {}
                Expansions.Current = Expansions.Tbc

                dofile("Database/Corrections/NpcReputationFactions.lua")

                assert.is_nil(NpcReputationFactions.GetFactionId(4646))
                assert.spy(Questie.Error).was.not_called()
            end)
        end)
    end)

    describe("GetFactionId", function()
        it("should return the Gelkis Clan for the Gelkis centaurs", function()
            for _, npcId in pairs({4646, 4647, 4648, 4649, 4651, 4652, 4653, 4661, 5602, 253431, 255561}) do
                assert.are_equal(GELKIS, NpcReputationFactions.GetFactionId(npcId), "NPC " .. npcId)
            end
        end)

        it("should return the Magram Clan for the Magram centaurs", function()
            local magramNpcIds = {4638, 4639, 4640, 4641, 4642, 4643, 4644, 4645, 4662, 5601, 6068, 253272, 253274, 255238, 255560, 262838}
            for _, npcId in pairs(magramNpcIds) do
                assert.are_equal(MAGRAM, NpcReputationFactions.GetFactionId(npcId), "NPC " .. npcId)
            end
        end)

        it("should return nil for the centaurs without a reputation faction", function()
            -- Kolkar Centaur, Kolkar Destroyer, Maraudine Scout, Maraudine Bonepaw, Outcast Necromancer
            for _, npcId in pairs({4632, 4637, 4654, 4660, 11559}) do
                assert.is_nil(NpcReputationFactions.GetFactionId(npcId), "NPC " .. npcId)
            end
        end)

        it("should return nil for an unknown NPC", function()
            assert.is_nil(NpcReputationFactions.GetFactionId(1))
        end)

        it("should list no NPC for an expansion after Era, which the factions were not checked for", function()
            for _, expansion in pairs({Expansions.Tbc, Expansions.Wotlk, Expansions.Cata, Expansions.MoP}) do
                Expansions.Current = expansion
                dofile("Database/Corrections/NpcReputationFactions.lua")

                assert.is_nil(NpcReputationFactions.GetFactionId(4646), "expansion " .. expansion)
                assert.is_nil(next(NpcReputationFactions.factionByNpcId), "expansion " .. expansion)
            end
        end)
    end)
end)
