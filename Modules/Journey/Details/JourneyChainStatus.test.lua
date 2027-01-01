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
        QuestieProfessions.GetSpecializationName = function(_, id) return id == 20219 and "Gnomish Engineer" or nil end
        QuestieLoader:ImportModule("JourneyDetails").GetFactText = function(label, value) return label .. ": " .. value end
        QuestieLoader:ImportModule("JourneyPrerequisites").GetOneOf = function() return {} end
        QuestieLoader:ImportModule("QuestieCorrections").phaseHiddenQuests = {[8333] = true}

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
        assert.are_same({}, JourneyChainStatus.GetMissing(1))
    end)

    it("should list what is missing, without other quests and what the player has", function()
        Require("requiredLevel", 40)
        Require("requiredSkill", {165, 225})
        Require("requiredClasses", 1, true)
        Require("preQuestSingle", {10})

        assert.are_same({"Level: 40", "Leatherworking (225)"}, JourneyChainStatus.GetMissing(1))
    end)

    it("should name a specialization, or the profession the player must not have specialized in yet", function()
        Require("requiredSpecialization", 20219)
        Require("requiredSpecialization", 186)

        assert.are_same({"Gnomish Engineer", "No Mining specialization"}, JourneyChainStatus.GetMissing(1))
    end)

    it("should say that a quest of a later phase can't be done yet, but give no reason for one that is hidden otherwise", function()
        stateName = "BLACKLISTED"
        Require("preQuestSingle", {10})

        assert.are_same({"unobtainable", "Not available yet"}, {JourneyChainStatus.Get(8333)})
        assert.are_same({"unobtainable"}, {JourneyChainStatus.Get(1)})
    end)

    describe("after a quest that can't be done anymore", function()
        local fields, states

        before_each(function()
            -- 1 is the choice the player made and 2 the other one
            fields, states = {[1] = {exclusiveTo = {2}}, [2] = {exclusiveTo = {1}}}, {[1] = "COMPLETED", [2] = "EXCLUSIVE_COMPLETED"}
            local categories = {COMPLETED = "completed", EXCLUSIVE_COMPLETED = "unobtainable", EVENT_INACTIVE = "unobtainable"}
            QuestieLoader:ImportModule("JourneyQuestCategories").Get = function(id)
                return categories[states[id]] or "later", nil, states[id] or "NO_PREQUESTSINGLE"
            end
            QuestieLoader:ImportModule("QuestieDB").QueryQuestSingle = function(id, field) return fields[id] and fields[id][field] end
            QuestieLoader:ImportModule("JourneyPrerequisites").GetOneOf = function(id) return fields[id].preQuestSingle end
            Require("preQuestSingle", {})
        end)

        it("should not be locked, and neither should the quests after it", function()
            fields[3], fields[4] = {preQuestSingle = {2}}, {preQuestSingle = {3}}
            fields[5] = {preQuestSingle = {1, 2}}

            assert.are.equal("unobtainable", (JourneyChainStatus.Get(4)))
            assert.are.equal("unobtainable", (JourneyChainStatus.Get(3)))
            assert.are.equal("locked", (JourneyChainStatus.Get(5))) -- One of them is enough
        end)

        it("should go by what a group of quests accepts: the other choice too, unless the ID is negative", function()
            fields[3], fields[4], fields[5] = {preQuestGroup = {2, 6}}, {preQuestGroup = {-2, 6}}, {preQuestGroup = {1, 6}}

            assert.are.equal("locked", (JourneyChainStatus.Get(3)))
            assert.are.equal("unobtainable", (JourneyChainStatus.Get(4)))
            assert.are.equal("locked", (JourneyChainStatus.Get(5)))
        end)

        it("should follow a parent quest, and one that has to be accepted", function()
            fields[3], fields[4] = {parentQuest = 2}, {availableStartingWith = 2}

            assert.are.equal("unobtainable", (JourneyChainStatus.Get(3)))
            assert.are.equal("unobtainable", (JourneyChainStatus.Get(4)))
        end)

        it("should stay locked after a quest of an event, which comes back", function()
            states[6], fields[7] = "EVENT_INACTIVE", {preQuestSingle = {6}}

            assert.are.equal("locked", (JourneyChainStatus.Get(7)))
        end)

        it("should be locked in a chain that goes in circles", function()
            fields[3], fields[4] = {preQuestSingle = {4}}, {preQuestSingle = {3}}

            assert.are.equal("locked", (JourneyChainStatus.Get(3)))
        end)
    end)

    describe("with versions of a quest, which the game completes together", function()
        local names

        before_each(function()
            -- The Great Outdoors in two zones, and another quest that excludes them
            category, names = "completed", {[1] = "The Great Outdoors", [2] = "The Great Outdoors", [3] = "Another Path"}
            QuestieLoader:ImportModule("QuestieDB").QueryQuestSingle = function(id, field)
                return field == "name" and names[id] or field == "exclusiveTo" and ({[1] = {2, 3}, [2] = {1, 3}, [3] = {1, 2}})[id] or nil
            end
        end)

        after_each(function() Questie.db.char.journey = nil end)

        it("should only count the one that the player turned in", function()
            Questie.db.char.journey = {{Event = "Level", NewLevel = 6}, {Event = "Quest", SubType = "Accept", Quest = 1}, {Event = "Quest", SubType = "Complete", Quest = 2}}

            assert.are_same({"unobtainable", "Another version is completed"}, {JourneyChainStatus.Get(1)})
            assert.are.equal("completed", (JourneyChainStatus.Get(2)))
            assert.are.equal("completed", (JourneyChainStatus.Get(3))) -- Not a version of it
        end)

        it("should count all if the history doesn't say which one it was", function()
            Questie.db.char.journey = {{Event = "Quest", SubType = "Accept", Quest = 1}}

            assert.are.equal("completed", (JourneyChainStatus.Get(1)))
            assert.are.equal("completed", (JourneyChainStatus.Get(2)))
        end)

        it("should notice one that is turned in later", function()
            Questie.db.char.journey = {}
            assert.are.equal("completed", (JourneyChainStatus.Get(1)))

            Questie.db.char.journey = {{Event = "Quest", SubType = "Complete", Quest = 2}}
            JourneyChainStatus.Reset(2)

            assert.are.equal("unobtainable", (JourneyChainStatus.Get(1)))
        end)
    end)

    it("should notice a turn-in before the game removes the quest from the log", function()
        category, logState = "log", "ready"
        assert.are.equal("ready", (JourneyChainStatus.Get(1)))

        JourneyChainStatus.Reset(1)

        assert.are.equal("completed", (JourneyChainStatus.Get(1)))
    end)
end)
