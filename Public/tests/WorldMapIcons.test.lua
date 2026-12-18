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

    describe("HighlightQuestOnMap", function()
        local layer, placed, first, second, tick, oldTimer

        local function _Icon()
            local frame = CreateFrame("Button")
            frame.IsShown = frame.IsVisible
            frame:SetWidth(16)
            frame:Show()
            return frame
        end

        before_each(function()
            oldTimer, tick = _G.C_Timer, nil
            _G.C_Timer = {NewTicker = function(_, callback)
                tick = callback
                return {Cancel = function() end}
            end}
            layer = CreateFrame("Frame")
            layer:Show()
            first, second = _Icon(), _Icon()
            placed = {[first] = layer, [second] = layer}
            _G.QuestieTestFirst, _G.QuestieTestSecond = first, second
            local map = QuestieLoader:ImportModule("QuestieMap")
            map.questIdFrames = {[54] = {"QuestieTestFirst"}, [55] = {"QuestieTestSecond"}}
            map.GetFramesForQuest = function(_, id)
                if id == 54 then return {first} end
                if id == 55 then return {second} end
                return {}
            end
            QuestieLoader:ImportModule("HBDPins").EnumerateWorldMapIcons = function() return pairs(placed) end
            QuestieLoader:ImportModule("QuestieWaypoints").SetSolo = function() end
            dofile("Modules/Map/MapIconFlash.lua")
        end)

        after_each(function()
            _G.C_Timer = oldTimer
            _G.QuestieTestFirst, _G.QuestieTestSecond = nil, nil
        end)

        it("leaves other icons alone for a missing quest, closed map, hidden quest or off-map pin", function()
            assert.is_false(api.HighlightQuestOnMap(99))
            layer:Hide()
            assert.is_false(api.HighlightQuestOnMap(54))
            layer:Show()
            first.hidden = true
            assert.is_false(api.HighlightQuestOnMap(54))
            first.hidden = false
            first:Hide()
            assert.is_false(api.HighlightQuestOnMap(54))
            first:Show()
            placed[first] = nil
            assert.is_false(api.HighlightQuestOnMap(54))
            assert.is_nil(tick)
            assert.is_true(second:IsVisible())
        end)

        it("can switch directly to a quest temporarily hidden by the running flash", function()
            assert.is_true(api.HighlightQuestOnMap(54))
            tick()
            assert.are_equal(17, first:GetWidth())
            assert.is_false(second:IsVisible())
            assert.is_true(api.HighlightQuestOnMap(55))
            assert.is_true(second:IsVisible())
            assert.are_equal(16, first:GetWidth())
            tick()
            assert.are_equal(17, second:GetWidth())
        end)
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
