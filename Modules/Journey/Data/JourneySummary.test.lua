dofile("setupTests.lua")

describe("JourneySummary", function()
    ---@type JourneySummary
    local JourneySummary
    local function NoYield() end
    local originalUnitLevel, originalQuestie
    ---@type string Of Questie
    local version
    ---@type table<QuestId, JourneyQuestCategory> What the quests are, tested with JourneyQuestCategories
    local categories
    local unlisted, completeQuests, levels, repeatable

    before_each(function()
        originalUnitLevel, originalQuestie = _G.UnitLevel, _G.Questie
        _G.UnitLevel = function() return 10 end
        _G.Questie = {db = {char = {}}}
        version = "v11.1.0"
        categories, unlisted, completeQuests, levels, repeatable = {}, {}, {}, {}, {}

        -- Its rule of which categories count towards the total is used as it is
        dofile("Modules/Journey/Data/JourneyQuestCategories.lua")
        local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
        JourneyQuestCategories.IsListed = function(questId) return not unlisted[questId] end
        JourneyQuestCategories.Get = function(questId) return categories[questId] end
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.IsComplete = function(questId) return completeQuests[questId] and 1 or 0 end
        QuestieDB.IsRepeatable = function(questId) return repeatable[questId] == true end
        QuestieDB.IsTrivial = function(level) return level < 6 end -- Too low for the player
        QuestieLoader:ImportModule("QuestieLib").GetEffectiveQuestLevel = function(questId) return levels[questId] or 10 end
        QuestieLoader:ImportModule("QuestieLib").GetAddonVersionString = function() return version end

        dofile("Modules/Journey/Data/JourneySummary.lua")
        JourneySummary = QuestieLoader:ImportModule("JourneySummary")
    end)

    after_each(function()
        _G.UnitLevel, _G.Questie = originalUnitLevel, originalQuestie
    end)

    ---@return table<QuestId, boolean> questIds All quests that have a category, or are unlisted
    local function AllQuests()
        local questIds = {}
        for questId in pairs(categories) do questIds[questId] = true end
        for questId in pairs(unlisted) do questIds[questId] = true end
        return questIds
    end

    it("should count the quests of each category, and those in the log that are complete", function()
        categories = {"log", "log", "available", "repeatable", "later", "completed", "completed", "unobtainable"}
        completeQuests[2] = true
        -- Neither counts: one isn't listed, the other has no category, like one for another race
        unlisted[9], categories[9] = true, "available"
        local questIds = AllQuests()
        questIds[10] = true

        local summary = JourneySummary.Count("zone:12", questIds, NoYield)

        assert.are_same(
            {log = 2, complete = 1, available = 1, later = 1, completed = 2, total = 6},
            {
                log = summary.log, complete = summary.complete, available = summary.available, later = summary.later,
                completed = summary.completed, total = summary.total,
            }
        )
    end)

    it("should leave repeatable quests out of the total, but count them in their category like the lists do", function()
        -- A daily in the log, one done today, and one that can't be done yet. Only the last quest can be done once.
        categories = {"log", "completed", "later", "completed"}
        repeatable[1], repeatable[2], repeatable[3] = true, true, true

        local summary = JourneySummary.Count("zone:12", AllQuests(), NoYield)

        assert.are_same({log = 1, later = 1, completed = 2, total = 1, completedOfTotal = 1}, {
            log = summary.log, later = summary.later, completed = summary.completed, total = summary.total,
            completedOfTotal = summary.completedOfTotal,
        })
        assert.is_true(JourneySummary.IsFinished(summary))
    end)

    it("should count the quests in the log or available that are right for the player's level", function()
        categories = {"available", "available", "available", "log", "later"}
        levels[1] = 13 -- Three levels higher than the player is still fine
        levels[2] = 14
        levels[3] = 5 -- Too low
        levels[4] = 10
        levels[5] = 10 -- Can't be done yet

        assert.are.equal(2, JourneySummary.Count("zone:12", AllQuests(), NoYield).suited)
    end)

    it("should keep the last count of each source until it is counted again", function()
        assert.is_nil(JourneySummary.Get("zone:12"))
        categories = {"available"}
        JourneySummary.Count("zone:12", AllQuests(), NoYield)
        categories = {"completed", "completed"}
        JourneySummary.Count("faction:72", AllQuests(), NoYield)

        assert.are.equal(1, JourneySummary.Get("zone:12").available)
        assert.are.equal(2, JourneySummary.Get("faction:72").completed)

        categories = {"completed"}
        JourneySummary.Count("zone:12", AllQuests(), NoYield)

        assert.are_same({0, 1}, {JourneySummary.Get("zone:12").available, JourneySummary.Get("zone:12").completed})
    end)

    -- So that the overview shows them right away, while they are counted again
    it("should keep what was counted, and that all zones were, for the next session of the character", function()
        categories = {"completed"}
        JourneySummary.Count("zone:12", AllQuests(), NoYield)
        assert.is_false(JourneySummary.AreZonesCounted())
        JourneySummary.SetZonesCounted()

        dofile("Modules/Journey/Data/JourneySummary.lua") -- Like the next session, with what the character kept

        assert.are.equal(1, JourneySummary.Get("zone:12").completed)
        assert.is_true(JourneySummary.AreZonesCounted())
    end)

    -- Its quests can be others then
    it("should forget what was counted once Questie is updated", function()
        categories = {"completed"}
        JourneySummary.Count("zone:12", AllQuests(), NoYield)
        JourneySummary.SetZonesCounted()

        version = "v11.2.0"
        dofile("Modules/Journey/Data/JourneySummary.lua")

        assert.is_nil(JourneySummary.Get("zone:12"))
        assert.is_false(JourneySummary.AreZonesCounted())
    end)

    describe("IsFinished", function()
        it("should be finished when the quests that aren't completed can't be done any more, or again", function()
            categories = {"completed", "completed", "unobtainable", "repeatable"}

            assert.is_true(JourneySummary.IsFinished(JourneySummary.Count("zone:12", AllQuests(), NoYield)))
        end)

        it("should not be finished while a quest can still be done once", function()
            for _, category in ipairs({"log", "available", "later"}) do
                categories = {"completed", category}

                assert.is_false(JourneySummary.IsFinished(JourneySummary.Count("zone:12", AllQuests(), NoYield)), category)
            end
        end)

        it("should not be finished without anything to do, or before it is counted", function()
            categories = {"repeatable", "unobtainable"}

            assert.is_false(JourneySummary.IsFinished(JourneySummary.Count("zone:12", AllQuests(), NoYield)))
            assert.is_false(JourneySummary.IsFinished(JourneySummary.EMPTY))
        end)
    end)
end)
