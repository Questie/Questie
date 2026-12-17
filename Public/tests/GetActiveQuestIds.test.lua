dofile("setupTests.lua")

describe("Questie.API.GetActiveQuestIds", function()
    local active

    before_each(function()
        dofile("Modules/Quest/ActiveQuests.lua")
        active = QuestieLoader:ImportModule("ActiveQuests")
        dofile("Public/GetActiveQuestIds.lua")
        Questie.API.isReady = true
    end)

    it("distinguishes startup from an empty log", function()
        Questie.API.isReady = false
        assert.is_nil(Questie.API.GetActiveQuestIds())
        Questie.API.isReady = true
        assert.are_same({}, Questie.API.GetActiveQuestIds())
    end)

    it("lists sorted IDs including a quest missing from the database", function()
        active.Add(42, {Id = 42})
        active.Add(7)
        active.Add(31, {Id = 31})
        assert.are_same({7, 31, 42}, Questie.API.GetActiveQuestIds())
    end)

    it("isolates caller edits and follows a rebuilt log", function()
        active.Add(7)
        local ids = Questie.API.GetActiveQuestIds()
        ids[1] = 99
        assert.are_same({7}, Questie.API.GetActiveQuestIds())
        active.Reset()
        active.Add(8)
        assert.are_same({8}, Questie.API.GetActiveQuestIds())
        assert.are_same({99}, ids)
    end)
end)
