dofile("setupTests.lua")

describe("JourneyChainStatus", function()
    ---@type JourneyChainStatus
    local JourneyChainStatus
    local category, reason, stateName, logState, requirements

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        category, reason, stateName, logState, requirements = nil, nil, nil, "active", {}

        local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
        JourneyQuestCategories.Get = function() return category, reason, stateName end
        JourneyQuestCategories.GetLogState = function() return logState end
        JourneyQuestCategories.GetMissingQuest = function() return 10 end
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.raceKeys = {ALL_ALLIANCE = 77, ALL_HORDE = 178}
        QuestieDB.IsDoableVerbose = function() return "", false, 0, requirements end
        QuestieDB.QueryQuestSingle = function() return "The Earlier Quest" end
        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetRaceString = function() return "Human" end
        local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
        QuestieProfessions.GetProfessionName = function(_, id) return id == 186 and "Mining" or "Leatherworking" end
        QuestieProfessions.GetRankName = function(_, rank) return ({"Apprentice", "Journeyman", "Expert", "Artisan"})[rank] end
        QuestieLoader:ImportModule("JourneyDetails").GetFactText = function(label, value) return label .. ": " .. value end

        dofile("Modules/Journey/Details/JourneyChainStatus.lua")
        JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
    end)

    ---@param field string
    ---@param value any
    ---@param isMet boolean?
    local function Require(field, value, isMet)
        table.insert(requirements, {field = field, value = value, isMet = isMet or false})
    end

    it("should not show QuestieDB's text for a quest that is excluded by one in the quest log", function()
        category, reason, stateName = "unobtainable", "Exclusive quest in quest log", "EXCLUSIVE_IN_QUEST_LOG"

        assert.are_same({"unobtainable"}, {JourneyChainStatus.Get(1)})
    end)

    it("should not blame the level for a quest that is not needed anymore", function()
        category, reason, stateName = "unobtainable", "Exclusive quest completed", "EXCLUSIVE_COMPLETED"
        Require("requiredLevel", 40)
        Require("preQuestSingle", {10})

        assert.are_same({"unobtainable"}, {JourneyChainStatus.Get(1)})
    end)

    it("should say why the player can never do a quest", function()
        Require("requiredRaces", 1)

        assert.are_same({"unobtainable", "Race: Human", "Human"}, {JourneyChainStatus.Get(1)})
    end)

    it("should say which event has to run", function()
        category, reason, stateName = "unobtainable", "Midsummer isn't active", "EVENT_INACTIVE"

        assert.are_same({"unobtainable", "Midsummer isn't active"}, {JourneyChainStatus.Get(1)})
    end)

    it("should show a missing profession as something the player can still get", function()
        category, reason, stateName = "unobtainable", "Missing profession", "PROFESSION_MISSING"
        Require("requiredSkill", {165, 225})

        assert.are_same({"missing", "Leatherworking (225)"}, {JourneyChainStatus.Get(1)})
    end)

    it("should name every profession the player can choose from", function()
        Require("requiredRanks", {{165, 4}, {186, 4}})

        assert.are_same({"missing", "Leatherworking (Artisan), Mining (Artisan)"}, {JourneyChainStatus.Get(1)})
    end)

    it("should say that the player must not have a rank", function()
        Require("requiredRanks", {{165, -4}})

        assert.are_same({"missing", "Not Leatherworking (Artisan)"}, {JourneyChainStatus.Get(1)})
    end)

    it("should be locked without saying more while an earlier quest is missing", function()
        category, reason, stateName = "later", "Level 40", "LEVEL_TOO_LOW"
        Require("requiredLevel", 40)
        Require("preQuestSingle", {10})

        assert.are_same({"locked"}, {JourneyChainStatus.Get(1)})
    end)

    it("should only say what is missing once the earlier quests are done", function()
        category, reason, stateName = "later", "Level 40", "LEVEL_TOO_LOW"
        Require("requiredLevel", 40)
        Require("preQuestSingle", {10}, true)

        assert.are_same({"missing", "Level: 40", "40"}, {JourneyChainStatus.Get(1)})
    end)

    it("should fall back to the Journey's reason for a requirement without a text", function()
        category, reason, stateName = "later", "Spell not yet learned", "SPELL_MISSING"
        Require("requiredSpell", 1234)

        assert.are_same({"missing", "Spell not yet learned"}, {JourneyChainStatus.Get(1)})
        assert.are_same({}, JourneyChainStatus.GetRequirements(1))
    end)

    it("should notice a turn-in before the game removes the quest from the log", function()
        category, logState = "log", "ready"
        assert.are.equal("ready", (JourneyChainStatus.Get(1)))

        JourneyChainStatus.Reset(1)

        assert.are.equal("completed", (JourneyChainStatus.Get(1)))
    end)
end)
