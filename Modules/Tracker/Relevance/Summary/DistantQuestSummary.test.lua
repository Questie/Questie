dofile("setupTests.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
dofile("Modules/Tracker/Relevance/Summary/DistantQuestSummary.lua")

---@type DistantQuestSummary
local DistantQuestSummary = QuestieLoader:ImportModule("DistantQuestSummary")
---@type TrackerCollapse
local TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")

describe("DistantQuestSummary", function()
    local originalChar
    before_each(function()
        originalChar = Questie.db.char
        Questie.db.char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}}
        DistantQuestSummary.CloseAll()
    end)

    after_each(function()
        Questie.db.char = originalChar
    end)

    describe("bars", function()
        it("closes every bar without expanding saved quests or headers", function()
            TrackerCollapse.ToggleQuest(1, "Duskwood")
            TrackerCollapse.ToggleGroup("Elwynn")
            DistantQuestSummary.Toggle("Duskwood")
            DistantQuestSummary.Toggle("Westfall")

            DistantQuestSummary.CloseAll()

            assert.is_false(DistantQuestSummary.Create("Duskwood").expanded)
            assert.is_false(DistantQuestSummary.Create("Westfall").expanded)
            assert.is_true(TrackerCollapse.IsQuestCollapsed(1))
            assert.is_true(TrackerCollapse.IsGroupCollapsed("Elwynn"))
        end)

        it("open on a click and close on the next, each group on its own, without saving anything", function()
            DistantQuestSummary.Toggle("Duskwood")
            DistantQuestSummary.Toggle("Westfall")
            DistantQuestSummary.Toggle("Westfall")

            assert.is_true(DistantQuestSummary.Create("Duskwood").expanded)
            assert.is_false(DistantQuestSummary.Create("Westfall").expanded)
            assert.are.same({collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}}, Questie.db.char)
        end)
    end)

    it("keeps the displayed layout intact when the next click is waiting for combat to end", function()
        local displayed = DistantQuestSummary.Create("Duskwood")
        DistantQuestSummary.Toggle("Duskwood")
        assert.is_false(displayed.expanded)
        assert.is_true(DistantQuestSummary.Create("Duskwood").expanded)
    end)
end)
