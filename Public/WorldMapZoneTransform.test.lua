dofile("setupTests.lua")

describe("World map zone transforms", function()
    local api, setTransform

    before_each(function()
        api = Questie.API
        api.isReady = true
        setTransform = spy.new(function() return true end)
        QuestieLoader:ImportModule("HBDPins").SetWorldMapZoneTransform = setTransform
        dofile("Public/WorldMapZoneTransform.lua")
    end)

    it("does nothing before Questie is ready, even for invalid input", function()
        api.isReady = false
        assert.is_false(api.SetWorldMapZoneTransform())
        assert.is_false(api.ClearWorldMapZoneTransform())
        assert.spy(setTransform).was.not_called()
    end)

    it("passes the source and destination in the same order when setting and clearing", function()
        assert.is_true(api.SetWorldMapZoneTransform(1436, 1429, -0.5, 0, 2, 1))
        assert.spy(setTransform).was.called_with(1436, 1429, -0.5, 0, 2, 1)
        assert.is_true(api.ClearWorldMapZoneTransform(1436, 1429))
        assert.spy(setTransform).was.called_with(1436, 1429)
    end)

    it("rejects malformed or non-finite rectangles before changing a placement", function()
        for _, invalid in ipairs({"1", false, math.huge, -math.huge, 0 / 0}) do
            assert.has_error(function() api.SetWorldMapZoneTransform(1, 2, invalid, 0, 1, 1) end)
            assert.has_error(function() api.SetWorldMapZoneTransform(1, 2, 0, 0, 1, invalid) end)
        end
        assert.has_error(function() api.SetWorldMapZoneTransform(1, 2, 0, 0, 0, 1) end)
        assert.has_error(function() api.SetWorldMapZoneTransform(1, 2, 0, 0, 1, -1) end)
        assert.has_error(function() api.SetWorldMapZoneTransform(1, 2) end)
        assert.has_error(function() api.SetWorldMapZoneTransform(-1, 2, 0, 0, 1, 1) end)
        assert.has_error(function() api.ClearWorldMapZoneTransform(1, 2.5) end)
        assert.spy(setTransform).was.not_called()
    end)
end)
