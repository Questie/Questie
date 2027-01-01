dofile("setupTests.lua")

dofile("Database/Corrections/ContentPhases/Anniversary.lua")
dofile("Database/Corrections/ContentPhases/Forever.lua")
dofile("Database/Corrections/ContentPhases/SeasonOfMastery.lua")
dofile("Database/Corrections/ContentPhases/SeasonOfDiscovery.lua")
dofile("Database/Corrections/ContentPhases/MistsOfPandaria.lua")

dofile("Database/Corrections/ContentPhases/ContentPhases.lua")
local ContentPhases = QuestieLoader:ImportModule("ContentPhases")
dofile("Database/Corrections/QuestieQuestBlacklist.lua")
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")

describe("QuestieQuestBlacklist", function()
    before_each(function()
        _G.GetLocale = function() return "enUS" end
        Questie.IsSoD = false
        Questie.IsTBC = false
        Questie.IsMoP = false
        Questie.IsCata = false
        Questie.IsTitanReforged = false
        Questie.IsForever = false
    end)

    it("does not use the general blacklist to isolate Titan-only quests", function()
        local titanQuestIds = {
            93950, 93975, 94376, 94576, 94577, 94579, 95037, 95072, 95074, 95075, 95076, 95077,
            95078, 95079, 95080, 95081, 95082, 95083, 95084, 95085, 95088, 95089, 95090, 95092,
            95093, 95094, 95095, 95096, 95097, 95098, 95099, 95100, 95101, 95102, 95103, 95104,
            95105, 95106, 95205, 95705, 95706, 95844, 95845, 96211, 96312, 96315, 96318, 98183,
        }

        local generalBlacklist = QuestieQuestBlacklist:Load()

        for _, questId in ipairs(titanQuestIds) do
            assert.is_nil(generalBlacklist[questId], "Titan quest unexpectedly remains in the general blacklist: " .. questId)
        end
    end)

    it("should blacklist SoD quests which are never available", function()
        Questie.IsSoD = true

        local questToBlacklist = QuestieQuestBlacklist:Load()

        assert.is_true(questToBlacklist[971]) -- Blackfathom Deeps
        assert.is_true(questToBlacklist[2841]) -- Gnomeregan
        assert.is_true(questToBlacklist[1446]) -- Sunken Temple
        assert.is_true(questToBlacklist[1203]) -- Jarl Needs a Blade - Replaced by 81570
        assert.is_true(questToBlacklist[1878]) -- Water Pouch Bounty - Replaced by 82209
    end)

    it("should blacklist Classic Anniversary quests", function()
        Questie.IsSoM = false
        Questie.IsSoD = false
        Questie.IsAnniversaryEra = true
        ContentPhases.activePhases.Anniversary = 3

        local questToBlacklist = QuestieQuestBlacklist:Load()

        assert.is_false(questToBlacklist[7877]) -- Phase 2
        assert.is_nil(questToBlacklist[7761]) -- Phase 3
        assert.is_true(questToBlacklist[8056]) -- Phase 4
        assert.is_true(questToBlacklist[8277]) -- Phase 5
        assert.is_true(questToBlacklist[9085]) -- Phase 6
    end)

    it("should blacklist Classic Anniversary quests", function()
        Questie.IsSoM = false
        Questie.IsSoD = false
        Questie.IsAnniversaryEra = false
        Questie.IsAnniversaryHardcore = true
        ContentPhases.activePhases.Anniversary = 3

        local questToBlacklist = QuestieQuestBlacklist:Load()

        assert.is_false(questToBlacklist[7877]) -- Phase 2
        assert.is_nil(questToBlacklist[7761]) -- Phase 3
        assert.is_true(questToBlacklist[8056]) -- Phase 4
        assert.is_true(questToBlacklist[8277]) -- Phase 5
        assert.is_true(questToBlacklist[9085]) -- Phase 6
    end)

    it("should blacklist SoM quests", function()
        Questie.IsSoM = true
        Questie.IsSoD = false
        Questie.IsAnniversaryEra = false
        ContentPhases.activePhases.SoM = 3

        local questToBlacklist = QuestieQuestBlacklist:Load()

        assert.is_nil(questToBlacklist[7761]) -- Phase 3
        assert.is_true(questToBlacklist[8056]) -- Phase 4
        assert.is_true(questToBlacklist[8277]) -- Phase 5
        assert.is_true(questToBlacklist[9085]) -- Phase 6
    end)

    it("should blacklist the Hearts of the Lost chain which is not in the game on Forever", function()
        local questToBlacklist = QuestieQuestBlacklist:Load()

        assert.is_true(questToBlacklist[87318]) -- Hearts of the Lost
        assert.is_true(questToBlacklist[88757]) -- Accessories of the Lost
        assert.is_true(questToBlacklist[88758]) -- Sentiments of the Lost
    end)

    it("should hide both factions' The Heart of the Void outside of Season of Discovery", function()
        Questie.IsSoD = false
        local nonSodBlacklist = QuestieQuestBlacklist:Load()
        assert.is_true(nonSodBlacklist[78916]) -- Alliance
        assert.is_true(nonSodBlacklist[78917]) -- Horde

        Questie.IsSoD = true
        local sodBlacklist = QuestieQuestBlacklist:Load()
        assert.is_falsy(sodBlacklist[78916])
        assert.is_falsy(sodBlacklist[78917])
    end)

    it("should hide the classic Khan Jehn quest on Forever only", function()
        Questie.IsForever = true
        assert.is_true(QuestieQuestBlacklist:Load()[1374])

        Questie.IsForever = false
        assert.is_falsy(QuestieQuestBlacklist:Load()[1374])
    end)

    it("keeps the reasons for phase-gated and superseded Forever quests separate", function()
        Questie.IsSoM = false
        Questie.IsAnniversaryEra, Questie.IsAnniversaryHardcore = false, false
        Questie.IsForever = true
        local hidden, phaseHidden, replacements = QuestieQuestBlacklist:Load()

        assert.is_nil(replacements[8938])
        assert.are.same({[1374] = 93128, [1380] = 96222, [1381] = 96222, [9032] = 8960}, replacements)
        assert.is_true(hidden[8938])
        assert.is_falsy(hidden[84172])
        assert.is_nil(phaseHidden[8938])
        for _, id in ipairs({6822, 8556}) do
            assert.is_true(hidden[id])
            assert.is_true(phaseHidden[id])
        end
    end)

    it("retains the original blacklist policy for every mapped legacy quest", function()
        local expansions = QuestieLoader:ImportModule("Expansions")
        local current, wasForever = expansions.Current, Questie.IsForever
        Questie.IsSoM = false
        Questie.IsAnniversaryEra, Questie.IsAnniversaryHardcore = false, false
        expansions.Current, Questie.IsForever = expansions.Era, false
        local era, _, eraReplacements = QuestieQuestBlacklist:Load()
        Questie.IsForever = true
        local forever, phaseHidden = QuestieQuestBlacklist:Load()
        expansions.Current, Questie.IsForever = expansions.Cata, false
        local cata, _, cataReplacements = QuestieQuestBlacklist:Load()
        expansions.Current, Questie.IsForever = current, wasForever

        assert.are.same({}, eraReplacements)
        assert.are.same({}, cataReplacements)
        for _, id in ipairs({
            1374, 1380, 1381, 8905, 8906, 8907, 8908, 8909, 8910, 8911, 8912, 8913, 8914, 8915,
            8916, 8917, 8918, 8919, 8920, 8926, 8927, 8931, 8932, 8933, 8934, 8935, 8936, 8937,
            8938, 8939, 8940, 8941, 8942, 8943, 8944, 8951, 8952, 8953, 8954, 8955, 8956, 8957,
            8958, 8959, 8999, 9000, 9001, 9002, 9003, 9004, 9005, 9006, 9007, 9008, 9009, 9010,
            9011, 9012, 9013, 9014, 9016, 9017, 9018, 9019, 9020, 9021, 9022, 9032,
        }) do
            assert.is_false(era[id], "Era quest " .. id)
            assert.is_true(forever[id], "Forever quest " .. id)
            assert.is_true(cata[id], "Cataclysm quest " .. id)
            assert.is_nil(phaseHidden[id], "Phase flag for superseded quest " .. id)
        end
    end)

    it("should hide the classic Khan Hratha quests on Forever only", function()
        Questie.IsForever = true
        local foreverBlacklist = QuestieQuestBlacklist:Load()
        assert.is_true(foreverBlacklist[1380])
        assert.is_true(foreverBlacklist[1381])

        Questie.IsForever = false
        local eraBlacklist = QuestieQuestBlacklist:Load()
        assert.is_falsy(eraBlacklist[1380])
        assert.is_falsy(eraBlacklist[1381])
    end)

    describe("invasion quests", function()
        before_each(function()
            Questie.IsEra = true
            Questie.IsWotlk = false
            Questie.IsSoM = false
            Questie.IsAnniversaryEra = false
            Questie.IsAnniversaryHardcore = false
            ContentPhases.IsInvasionActive.Era = false
        end)

        after_each(function()
            Questie.IsEra = false
            Questie.IsForever = false
        end)

        it("should blacklist invasion quests on Cata and MoP", function()
            Questie.IsEra = false

            for _, flag in ipairs({"IsCata", "IsMoP"}) do
                Questie[flag] = true
                assert.is_true(QuestieQuestBlacklist:Load()[9085])
                Questie[flag] = false
            end
        end)

        it("should blacklist invasion quests while the invasion is inactive", function()
            local questToBlacklist = QuestieQuestBlacklist:Load()

            assert.is_true(questToBlacklist[9085])
            assert.is_true(questToBlacklist[9343])
            assert.is_true(questToBlacklist[12752])
            assert.is_true(questToBlacklist[12616])
        end)

        it("should not blacklist invasion quests while the invasion is active", function()
            ContentPhases.IsInvasionActive.Era = true

            local questToBlacklist = QuestieQuestBlacklist:Load()

            assert.is_falsy(questToBlacklist[9085])
            assert.is_falsy(questToBlacklist[9343])
            assert.is_falsy(questToBlacklist[12752])
            assert.is_falsy(questToBlacklist[12616])
        end)

        it("should not blacklist invasion quests on Forever while its invasion is active", function()
            Questie.IsEra = false
            Questie.IsForever = true
            ContentPhases.IsInvasionActive.Forever = true

            assert.is_falsy(QuestieQuestBlacklist:Load()[9085])

            ContentPhases.IsInvasionActive.Forever = false
        end)
    end)
end)
