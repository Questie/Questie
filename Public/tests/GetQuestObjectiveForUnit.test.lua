dofile("setupTests.lua")

describe("Questie.API.GetQuestObjectiveForUnit", function()
    local guid = "Creature-0-0-0-0-123-00000001"
    local api = Questie.API

    before_each(function()
        api.isReady = true
        dofile("Modules/QuestieNameplate.lua")
        dofile("Public/GetQuestObjectiveIconForUnit.lua")
        dofile("Public/GetQuestObjectiveForUnit.lua")
        Questie.ICON_TYPE_SLAY = 1
        Questie.icons.slay = "slay.blp"
        QuestieLoader:ImportModule("QuestieTooltips").lookupByKey = {
            m_123 = {{objective = {Icon = 1, Collected = 3, Needed = 8, Update = function() end}}},
        }
    end)

    it("checks readiness before validating the GUID", function()
        api.isReady = false
        assert.is_nil(api.GetQuestObjectiveForUnit(guid))
        assert.is_nil(api.GetQuestObjectiveForUnit())
        api.isReady = true
        assert.has_error(function() api.GetQuestObjectiveForUnit(123) end,
            "Questie.API.GetQuestObjectiveForUnit: guid must be a string")
    end)

    it("returns progress alongside the same marker without changing the icon-only result count", function()
        assert.are_same({"slay.blp", 3, 8}, {api.GetQuestObjectiveForUnit(guid)})
        assert.are_equal(1, select("#", api.GetQuestObjectiveIconForUnit(guid)))
        assert.are_equal("slay.blp", api.GetQuestObjectiveIconForUnit(guid))
    end)

    it("ignores missing targets and world objects sharing the NPC's ID", function()
        assert.is_nil(api.GetQuestObjectiveForUnit("Creature-0-0-0-0-456-00000001"))
        assert.is_nil(api.GetQuestObjectiveForUnit("GameObject-0-0-0-0-123-00000001"))
    end)
end)
