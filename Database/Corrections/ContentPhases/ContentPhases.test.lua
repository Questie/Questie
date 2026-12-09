dofile("setupTests.lua")

dofile("Database/Corrections/ContentPhases/Anniversary.lua")
dofile("Database/Corrections/ContentPhases/Forever.lua")
dofile("Database/Corrections/ContentPhases/SeasonOfMastery.lua")
dofile("Database/Corrections/ContentPhases/SeasonOfDiscovery.lua")

describe("ContentPhases", function()

    ---@type ContentPhases
    local ContentPhases

    before_each(function()
        dofile("Database/Corrections/ContentPhases/ContentPhases.lua")
        ContentPhases = QuestieLoader:ImportModule("ContentPhases")
    end)

    describe("IsInvasionActiveForCurrentFlavor", function()
        local flags = {"IsEra", "IsSoM", "IsSoD", "IsAnniversaryEra", "IsAnniversaryHardcore", "IsForever", "IsTBC", "IsWotlk", "IsTitanReforged", "IsCata", "IsMoP"}
        local original = {}

        before_each(function()
            for _, flag in ipairs(flags) do
                original[flag] = Questie[flag]
                Questie[flag] = false
            end
            for flavor in pairs(ContentPhases.IsInvasionActive) do
                ContentPhases.IsInvasionActive[flavor] = false
            end
        end)

        after_each(function()
            for _, flag in ipairs(flags) do
                Questie[flag] = original[flag]
            end
        end)

        for flag, flavor in pairs({
            IsEra = "Era", IsSoM = "SoM", IsSoD = "SoD", IsAnniversaryEra = "Anniversary", IsAnniversaryHardcore = "Anniversary",
            IsForever = "Forever", IsTBC = "TBC", IsWotlk = "Wotlk", IsTitanReforged = "TitanReforged", IsCata = "Cata", IsMoP = "MoP",
        }) do
            it("should follow the " .. flavor .. " switch on " .. flag, function()
                Questie[flag] = true
                assert.is_false(ContentPhases.IsInvasionActiveForCurrentFlavor())

                ContentPhases.IsInvasionActive[flavor] = true
                assert.is_true(ContentPhases.IsInvasionActiveForCurrentFlavor())
            end)
        end

        it("should keep Wotlk and TitanReforged independent", function()
            Questie.IsWotlk, Questie.IsTitanReforged = true, true
            ContentPhases.IsInvasionActive.Wotlk = true

            assert.is_false(ContentPhases.IsInvasionActiveForCurrentFlavor())
        end)

        it("should be inactive on flavors without a switch", function()
            assert.is_false(ContentPhases.IsInvasionActiveForCurrentFlavor())
        end)
    end)

    describe("BlacklistAnniversaryQuestsByPhase", function()
        it("should blacklist correct quests for phase 1", function()
            local questToBlacklist = ContentPhases.BlacklistAnniversaryQuestsByPhase({}, 1)

            assert.is_true(questToBlacklist[7761]) -- Phase 3
            assert.is_true(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8286]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 7
        end)

        it("should blacklist correct quests for phase 2", function()
            local questToBlacklist = ContentPhases.BlacklistAnniversaryQuestsByPhase({}, 2)

            assert.is_true(questToBlacklist[7761]) -- Phase 3
            assert.is_true(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8286]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 7
        end)

        it("should blacklist correct quests for phase 3", function()
            local questToBlacklist = ContentPhases.BlacklistAnniversaryQuestsByPhase({}, 3)

            assert.is_nil(questToBlacklist[7761]) -- Phase 3
            assert.is_nil(questToBlacklist[8411]) -- Phase 3
            assert.is_true(questToBlacklist[8286]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 7
        end)

        it("should blacklist correct quests for phase 4", function()
            local questToBlacklist = ContentPhases.BlacklistAnniversaryQuestsByPhase({}, 4)

            assert.is_nil(questToBlacklist[7761]) -- Phase 3
            assert.is_nil(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8286]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 7
        end)

        it("should blacklist correct quests for phase 5", function()
            local questToBlacklist = ContentPhases.BlacklistAnniversaryQuestsByPhase({}, 5)

            assert.is_nil(questToBlacklist[7761]) -- Phase 3
            assert.is_nil(questToBlacklist[8411]) -- Phase 4
            assert.is_nil(questToBlacklist[8286]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 7
        end)

        it("should not blacklist anything for phase 6", function()
            local questToBlacklist = ContentPhases.BlacklistAnniversaryQuestsByPhase({}, 6)

            assert.same({}, questToBlacklist)
        end)
    end)

    describe("BlacklistForeverQuestsByPhase", function()
        it("should blacklist later phase quests for phase 1", function()
            local questToBlacklist = ContentPhases.BlacklistForeverQuestsByPhase({}, 1)

            assert.is_true(questToBlacklist[7761]) -- Phase 3
            assert.is_true(questToBlacklist[8041]) -- Phase 4
            assert.is_true(questToBlacklist[8286]) -- Phase 5
        end)

        it("should not blacklist the phase 3 quests for phase 3", function()
            local questToBlacklist = ContentPhases.BlacklistForeverQuestsByPhase({}, 3)

            assert.is_nil(questToBlacklist[7761])
        end)
    end)

    describe("BlacklistSoMQuestsByPhase", function()
        it("should blacklist correct quests for phase 1", function()
            local questToBlacklist = ContentPhases.BlacklistSoMQuestsByPhase({}, 1)

            assert.is_true(questToBlacklist[7761]) -- Phase 3
            assert.is_true(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8277]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 6
        end)

        it("should blacklist correct quests for phase 2", function()
            local questToBlacklist = ContentPhases.BlacklistSoMQuestsByPhase({}, 2)

            assert.is_true(questToBlacklist[7761]) -- Phase 3
            assert.is_true(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8277]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 6
        end)

        it("should blacklist correct quests for phase 3", function()
            local questToBlacklist = ContentPhases.BlacklistSoMQuestsByPhase({}, 3)

            assert.is_nil(questToBlacklist[7761]) -- Phase 3
            assert.is_true(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8277]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 6
        end)

        it("should blacklist correct quests for phase 4", function()
            local questToBlacklist = ContentPhases.BlacklistSoMQuestsByPhase({}, 4)

            assert.is_nil(questToBlacklist[7761]) -- Phase 3
            assert.is_nil(questToBlacklist[8411]) -- Phase 4
            assert.is_true(questToBlacklist[8277]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 6
        end)

        it("should blacklist correct quests for phase 5", function()
            local questToBlacklist = ContentPhases.BlacklistSoMQuestsByPhase({}, 5)

            assert.is_nil(questToBlacklist[7761]) -- Phase 3
            assert.is_nil(questToBlacklist[8411]) -- Phase 4
            assert.is_nil(questToBlacklist[8277]) -- Phase 5
            assert.is_true(questToBlacklist[9250]) -- Phase 6
        end)

        it("should blacklist correct quests for phase 6", function()
            local questToBlacklist = ContentPhases.BlacklistSoMQuestsByPhase({}, 6)

            assert.same({}, questToBlacklist)
        end)
    end)

    describe("BlacklistSoDQuestsByPhase", function()
        it("should blacklist correct quests for phase 1", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 1)

            assert.is_true(questToBlacklist[1152]) -- Phase 2
            assert.is_true(questToBlacklist[2847]) -- Phase 3
            assert.is_true(questToBlacklist[4788]) -- Phase 5
            assert.is_true(questToBlacklist[8286]) -- Phase 6
            assert.is_true(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)

        it("should blacklist correct quests for phase 2", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 2)

            assert.is_nil(questToBlacklist[1152]) -- Phase 2
            assert.is_true(questToBlacklist[2847]) -- Phase 3
            assert.is_true(questToBlacklist[4788]) -- Phase 5
            assert.is_true(questToBlacklist[8286]) -- Phase 6
            assert.is_true(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)

        it("should blacklist correct quests for phase 3", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 3)

            assert.is_nil(questToBlacklist[1152]) -- Phase 2
            assert.is_nil(questToBlacklist[2847]) -- Phase 3
            assert.is_true(questToBlacklist[4788]) -- Phase 5
            assert.is_true(questToBlacklist[8286]) -- Phase 6
            assert.is_true(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)

        it("should blacklist correct quests for phase 4", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 4)

            assert.is_nil(questToBlacklist[1152]) -- Phase 2
            assert.is_nil(questToBlacklist[2847]) -- Phase 3
            assert.is_true(questToBlacklist[4788]) -- Phase 5
            assert.is_true(questToBlacklist[8286]) -- Phase 6
            assert.is_true(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)

        it("should blacklist correct quests for phase 5", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 5)

            assert.is_nil(questToBlacklist[1152]) -- Phase 2
            assert.is_nil(questToBlacklist[2847]) -- Phase 3
            assert.is_nil(questToBlacklist[4788]) -- Phase 5
            assert.is_true(questToBlacklist[8286]) -- Phase 6
            assert.is_true(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)

        it("should blacklist correct quests for phase 6", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 6)

            assert.is_nil(questToBlacklist[1152]) -- Phase 2
            assert.is_nil(questToBlacklist[2847]) -- Phase 3
            assert.is_nil(questToBlacklist[4788]) -- Phase 5
            assert.is_nil(questToBlacklist[8286]) -- Phase 6
            assert.is_true(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)

        it("should blacklist correct quests for phase 7", function()
            local questToBlacklist = ContentPhases.BlacklistSoDQuestsByPhase({}, 7)

            assert.is_nil(questToBlacklist[1152]) -- Phase 2
            assert.is_nil(questToBlacklist[2847]) -- Phase 3
            assert.is_nil(questToBlacklist[4788]) -- Phase 5
            assert.is_nil(questToBlacklist[8286]) -- Phase 6
            assert.is_nil(questToBlacklist[9250]) -- Phase 7
            assert.is_true(questToBlacklist[1203]) -- Never available
        end)
    end)
end)
