dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

-- Forever's factions, which have races above 32 bits
local ALLIANCE, HORDE = 4294967373, 8589934770

describe("JourneyPrerequisites", function()
    ---@type JourneyPrerequisites
    local JourneyPrerequisites
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type table<QuestId, number> Race masks of the prerequisites
    local requiredRaces
    local originalLibQuestieDB

    before_each(function()
        originalLibQuestieDB = _G.LibQuestieDB
        LoadQuestieDBMock()

        requiredRaces = {}
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.raceKeys = {ALL_ALLIANCE = ALLIANCE, ALL_HORDE = HORDE}
        QuestieDB.QueryQuestSingle = function(questId, field)
            assert.are_equal("requiredRaces", field)
            return requiredRaces[questId]
        end
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestiePlayer.faction = "Horde"

        dofile("Modules/Journey/Data/JourneyPrerequisites.lua")
        JourneyPrerequisites = QuestieLoader:ImportModule("JourneyPrerequisites")
    end)

    after_each(function()
        _G.LibQuestieDB = originalLibQuestieDB
    end)

    describe("GetOnlyFaction", function()
        it("distinguishes faction-specific race masks from shared and unrestricted masks", function()
            assert.are.equal("Alliance", JourneyPrerequisites.GetOnlyFaction(4294967296))
            assert.are.equal("Horde", JourneyPrerequisites.GetOnlyFaction(8589934592))
            assert.is_nil(JourneyPrerequisites.GetOnlyFaction(ALLIANCE + HORDE))
            assert.is_nil(JourneyPrerequisites.GetOnlyFaction(0))
            assert.is_nil(JourneyPrerequisites.GetOnlyFaction(nil))
        end)
    end)

    describe("GetShown", function()
        it("should leave out the other faction's version of a prerequisite", function()
            requiredRaces = {[79366] = HORDE, [96135] = ALLIANCE}

            local shown = JourneyPrerequisites.GetShown(HORDE, {79366, 96135})

            assert.are_same({79366}, shown)
        end)

        it("should keep the order and every prerequisite the quest's faction has access to", function()
            local dwarfAndGnome, nightElf = 68, 8
            requiredRaces = {
                [95998] = ALLIANCE, [96101] = nil, [96604] = HORDE, [96605] = HORDE, [96606] = nightElf, [96607] = HORDE, [96608] = dwarfAndGnome,
            }

            local shown = JourneyPrerequisites.GetShown(ALLIANCE, {95998, 96101, 96604, 96605, 96606, 96607, 96608})

            assert.are_same({95998, 96101, 96606, 96608}, shown)
        end)

        it("should go by the quest's faction, not the player's", function()
            QuestiePlayer.faction = "Alliance"
            requiredRaces = {[79366] = HORDE, [96135] = ALLIANCE}

            local shown = JourneyPrerequisites.GetShown(HORDE, {79366, 96135})

            assert.are_same({79366}, shown)
        end)

        it("should go by the player's faction for a quest both factions have access to", function()
            requiredRaces = {[92514] = HORDE, [93461] = ALLIANCE}

            QuestiePlayer.faction = "Horde"
            assert.are_same({92514}, JourneyPrerequisites.GetShown(0, {92514, 93461}))

            QuestiePlayer.faction = "Alliance"
            assert.are_same({93461}, JourneyPrerequisites.GetShown(0, {92514, 93461}))
        end)

        it("should go by the player's faction when the quest has no race mask", function()
            requiredRaces = {[92514] = HORDE, [93461] = ALLIANCE}

            assert.are_same({92514}, JourneyPrerequisites.GetShown(nil, {92514, 93461}))
        end)

        it("should show nothing for a quest that requires none", function()
            assert.are_same({}, JourneyPrerequisites.GetShown(HORDE, {}))
        end)

        it("should tell the two Skyborne races apart", function()
            local highOrder, windshaper = 4294967296, 8589934592
            requiredRaces = {[1] = highOrder, [2] = windshaper}
            local preQuestSingle = {1, 2}

            assert.are_same({1}, JourneyPrerequisites.GetShown(highOrder, preQuestSingle))
            assert.are_same({2}, JourneyPrerequisites.GetShown(windshaper, preQuestSingle))
        end)

        it("should keep prerequisites both factions have access to", function()
            local tauren, nightElf = 32, 8
            requiredRaces = {[1] = 0, [2] = ALLIANCE + HORDE, [3] = tauren + nightElf, [4] = ALLIANCE}

            assert.are_same({1, 2, 3}, JourneyPrerequisites.GetShown(HORDE, {1, 2, 3, 4}))
        end)

        it("should show all prerequisites when the faction has access to none of them", function()
            requiredRaces = {[1] = ALLIANCE, [2] = ALLIANCE}

            assert.are_same({1, 2}, JourneyPrerequisites.GetShown(HORDE, {1, 2}))
        end)

        it("should show all prerequisites of a quest for both factions to a player without a faction", function()
            QuestiePlayer.faction = "Neutral"
            requiredRaces = {[1] = ALLIANCE, [2] = HORDE, [3] = 0}

            assert.are_same({1, 2, 3}, JourneyPrerequisites.GetShown(0, {1, 2, 3}))
        end)
    end)

    describe("GetOneOf", function()
        local QUEST, NOT_IN_DATABASE = 1, 404404
        local preQuestSingle

        before_each(function()
            preQuestSingle = {}
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.QuestPointers = {[QUEST] = true, [79366] = true, [96135] = true}
            QuestieDB.QueryQuestSingle = function(questId, field)
                return field == "preQuestSingle" and preQuestSingle[questId] or field == "requiredRaces" and requiredRaces[questId] or nil
            end
        end)

        it("labels both faction routes only when requested for a shared quest", function()
            requiredRaces = {[79366] = HORDE, [96135] = ALLIANCE}
            preQuestSingle[QUEST] = {79366, NOT_IN_DATABASE, 96135}
            assert.are_same({79366}, JourneyPrerequisites.GetOneOf(QUEST))
            local ids, factions = JourneyPrerequisites.GetOneOf(QUEST, true)
            assert.are_same({79366, 96135}, ids)
            assert.are_same({[79366] = "Horde", [96135] = "Alliance"}, factions)

            requiredRaces[QUEST] = ALLIANCE
            ids, factions = JourneyPrerequisites.GetOneOf(QUEST, true)
            assert.are_same({96135}, ids)
            assert.is_nil(factions)
        end)

        it("keeps the unlabelled fallback when every alternative belongs to the other faction", function()
            requiredRaces = {[79366] = ALLIANCE, [96135] = ALLIANCE}
            preQuestSingle[QUEST] = {79366, 96135}
            local ids, factions = JourneyPrerequisites.GetOneOf(QUEST, true)
            assert.are_same({79366, 96135}, ids)
            assert.is_nil(factions)
        end)

        it("includes a shared alternative and an opposite-faction alternative when both factions are requested", function()
            requiredRaces = {[96135] = ALLIANCE}
            preQuestSingle[QUEST] = {79366, 96135}
            assert.are.same({79366}, JourneyPrerequisites.GetOneOf(QUEST))

            local ids, factions = JourneyPrerequisites.GetOneOf(QUEST, true)
            assert.are.same({79366, 96135}, ids)
            assert.is_nil(factions)
        end)

        it("should leave out the quests that aren't in the database", function()
            preQuestSingle[QUEST] = {NOT_IN_DATABASE, 79366}

            assert.are_same({79366}, JourneyPrerequisites.GetOneOf(QUEST))
        end)

        it("checks resolved prerequisite IDs for availability and deduplicates aliases", function()
            preQuestSingle[QUEST] = {NOT_IN_DATABASE, 79366}
            local function ResolveId(id)
                return id == NOT_IN_DATABASE and 79366 or id
            end

            assert.are_same({79366}, JourneyPrerequisites.GetOneOf(QUEST, true, ResolveId))
            preQuestSingle[QUEST] = {NOT_IN_DATABASE}
            assert.are_same({79366}, JourneyPrerequisites.GetOneOf(QUEST, true, ResolveId))
        end)

        -- The race masks would leave out every one, which they are wrong for then
        it("should still show the other faction's quest when the only other one isn't in the database", function()
            requiredRaces = {[QUEST] = HORDE, [96135] = ALLIANCE}
            preQuestSingle[QUEST] = {NOT_IN_DATABASE, 96135}

            assert.are_same({96135}, JourneyPrerequisites.GetOneOf(QUEST))
        end)

        it("should have none for a quest that requires none", function()
            local ids, _, hasRequirement = JourneyPrerequisites.GetOneOf(QUEST)
            assert.are_same({}, ids)
            assert.is_false(hasRequirement)

            preQuestSingle[QUEST] = {NOT_IN_DATABASE}
            ids, _, hasRequirement = JourneyPrerequisites.GetOneOf(QUEST)
            assert.are_same({}, ids)
            assert.is_true(hasRequirement)
        end)
    end)

    describe("GetAllOf", function()
        local QUEST, ALDOR, SCRYERS, NOT_IN_DATABASE = 1, 10551, 10552, 404404
        ---@type table<QuestId, table>
        local fields

        before_each(function()
            fields = {}
            Questie.db.char.complete = {}
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.QuestPointers = {[QUEST] = true, [ALDOR] = true, [SCRYERS] = true, [20] = true, [21] = true}
            QuestieDB.QueryQuestSingle = function(questId, field) return fields[questId] and fields[questId][field] end
        end)

        it("should be every quest of the group, also one with a negative ID, but none that isn't in the database", function()
            fields[QUEST] = {preQuestGroup = {20, -21, NOT_IN_DATABASE}}

            assert.are_same({20, 21}, JourneyPrerequisites.GetAllOf(QUEST))
        end)

        -- QuestieDB:IsPreQuestGroupFulfilled accepts it in place of the quest
        it("should be the exclusive quest the player finished instead of one of the group", function()
            fields[QUEST] = {preQuestGroup = {ALDOR, 20}}
            fields[ALDOR] = {exclusiveTo = {SCRYERS}}
            fields[20] = {exclusiveTo = {21}}
            Questie.db.char.complete[SCRYERS] = true

            assert.are_same({SCRYERS, 20}, JourneyPrerequisites.GetAllOf(QUEST))
        end)

        it("should be the very quest of a negative ID, whatever the player finished instead", function()
            fields[QUEST] = {preQuestGroup = {-ALDOR}}
            fields[ALDOR] = {exclusiveTo = {SCRYERS}}
            Questie.db.char.complete[SCRYERS] = true

            assert.are_same({ALDOR}, JourneyPrerequisites.GetAllOf(QUEST))
        end)

        it("should have none for a quest that requires none", function()
            assert.are_same({}, JourneyPrerequisites.GetAllOf(QUEST))
        end)
    end)

    describe("GetForFaction", function()
        -- Breadcrumbs are optional, so unlike prerequisites none have to be left
        it("should leave out every quest only the other faction has access to, even when none are left", function()
            requiredRaces = {[1] = ALLIANCE, [2] = ALLIANCE}

            assert.are_same({}, JourneyPrerequisites.GetForFaction(HORDE, {1, 2}))
        end)

        it("should keep the quests of both factions for a player without a faction", function()
            QuestiePlayer.faction = "Neutral"
            requiredRaces = {[1] = ALLIANCE, [2] = HORDE}

            assert.are_same({1, 2}, JourneyPrerequisites.GetForFaction(0, {1, 2}))
        end)
    end)
end)
