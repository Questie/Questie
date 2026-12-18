dofile("setupTests.lua")

describe("Questie.API.GetTooltip", function()
    local getTooltip

    before_each(function()
        Questie.API.isReady = true
        getTooltip = spy.new(function(key, areaId)
            if key == "o_31" and areaId == 12 then return {"Elwynn Forest", "   1/2 Crates"} end
        end)
        QuestieLoader:ImportModule("QuestieTooltips").GetTooltip = getTooltip
        dofile("Public/GetTooltip.lua")
    end)

    it("skips validation and the lookup before Questie is ready", function()
        Questie.API.isReady = false
        assert.is_nil(Questie.API.GetTooltip())
        assert.spy(getTooltip).was.not_called()
    end)

    it("rejects a non-string key or a non-numeric area ID", function()
        assert.has_error(function() Questie.API.GetTooltip(31) end, "Questie.API.GetTooltip: key must be a string")
        assert.has_error(function() Questie.API.GetTooltip("o_31", "12") end, "Questie.API.GetTooltip: areaId must be a number")
        assert.spy(getTooltip).was.not_called()
    end)

    it("passes the object area filter through and preserves a missing result", function()
        assert.are_same({"Elwynn Forest", "   1/2 Crates"}, Questie.API.GetTooltip("o_31", 12))
        assert.is_nil(Questie.API.GetTooltip("o_31", 14))
        assert.is_nil(Questie.API.GetTooltip("i_99"))
        assert.spy(getTooltip).was.called_with("i_99", nil)
    end)

    it("keeps returning Questie's lines if a legacy addon replaces the module function", function()
        QuestieLoader:ImportModule("QuestieTooltips").GetTooltip = function() return nil end
        assert.are_same({"Elwynn Forest", "   1/2 Crates"}, Questie.API.GetTooltip("o_31", 12))
    end)
end)
