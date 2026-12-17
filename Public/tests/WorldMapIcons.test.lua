dofile("setupTests.lua")

describe("World map icons", function()
    local api, setTransform

    before_each(function()
        api = Questie.API
        api.isReady = true
        setTransform = spy.new(function() return true end)
        QuestieLoader:ImportModule("HBDPins").SetWorldMapZoneTransform = setTransform
        QuestieLoader:ImportModule("QuestieMap").utils = {MAX_ICON_BASE_FRAME_LEVEL = 8992}
        dofile("Public/WorldMapIcons.lua")
    end)

    it("does nothing before Questie is ready, even for invalid input", function()
        api.isReady = false
        assert.is_false(api.SetWorldMapZoneTransform())
        assert.is_false(api.ClearWorldMapZoneTransform())
        assert.is_false(api.SetWorldMapViewport())
        assert.is_false(api.HighlightQuestOnMap())
        assert.is_false(api.ClearWorldMapViewport())
        assert.is_false(api.SetWorldMapIconBaseFrameLevel("invalid"))
        assert.is_false(api.ClearWorldMapIconBaseFrameLevel())
        assert.spy(setTransform).was.not_called()
    end)

    it("requires a positive integer quest ID to highlight", function()
        for _, invalid in ipairs({"42", 0, -1, 1.5, math.huge, 0 / 0}) do
            assert.has_error(function() api.HighlightQuestOnMap(invalid) end,
                "Questie.API.HighlightQuestOnMap: questId must be a positive integer")
        end
    end)

    it("reports whether the requested quest could be flashed", function()
        local flash = QuestieLoader:ImportModule("MapIconFlash")
        flash.FlashVisibleQuest = function(questId) return questId == 42 end
        assert.is_true(api.HighlightQuestOnMap(42))
        assert.is_false(api.HighlightQuestOnMap(43))
    end)

    it("rejects empty, reversed and non-finite viewports", function()
        assert.has_error(function() api.SetWorldMapViewport(1, 0, 0, 0, 1) end)
        assert.has_error(function() api.SetWorldMapViewport(1, 0, 1, 1, 0) end)
        assert.has_error(function() api.SetWorldMapViewport(1, 0, 0, 1, math.huge) end)
        assert.has_error(function() api.SetWorldMapViewport(1, 0 / 0, 0, 1, 1) end)
        assert.has_error(function() api.SetWorldMapViewport(0, 0, 0, 1, 1) end)
        assert.has_error(function() api.ClearWorldMapViewport("1") end)
    end)

    it("rejects invalid frame levels and reserves space for the highest quest finisher", function()
        local map = QuestieLoader:ImportModule("QuestieMap")
        map.SetWorldMapIconBaseFrameLevel = spy.new(function() return true end)
        for _, invalid in ipairs({-1, 0.1, "2100", math.huge, 0 / 0, 8993}) do
            assert.has_error(function() api.SetWorldMapIconBaseFrameLevel(invalid) end)
        end
        assert.spy(map.SetWorldMapIconBaseFrameLevel).was.not_called()
        assert.is_true(api.SetWorldMapIconBaseFrameLevel(8992))
        assert.spy(map.SetWorldMapIconBaseFrameLevel).was.called_with(8992, nil)
    end)

    it("validates the manual base before changing either icon range", function()
        local map = QuestieLoader:ImportModule("QuestieMap")
        map.SetWorldMapIconBaseFrameLevel = spy.new(function() return true end)
        for _, invalid in ipairs({-1, 0.1, "2050", math.huge, 0 / 0, 2101}) do
            assert.has_error(function() api.SetWorldMapIconBaseFrameLevel(2100, invalid) end)
        end
        assert.has_error(function() api.SetWorldMapIconBaseFrameLevel(nil, 2050) end)
        assert.spy(map.SetWorldMapIconBaseFrameLevel).was.not_called()
        assert.is_true(api.SetWorldMapIconBaseFrameLevel(2100, 0))
        assert.spy(map.SetWorldMapIconBaseFrameLevel).was.called_with(2100, 0)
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
