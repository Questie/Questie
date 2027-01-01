dofile("setupTests.lua")

describe("World map icons", function()
    local api, setTransform, setCanvas, setCanvasScale, clearCanvas

    before_each(function()
        api = Questie.API
        api.isReady = true
        setTransform = spy.new(function() return true end)
        setCanvas = spy.new(function() return true end)
        setCanvasScale = spy.new(function() return true end)
        clearCanvas = spy.new(function() return true end)
        local hbdPins = QuestieLoader:ImportModule("HBDPins")
        hbdPins.SetWorldMapZoneTransform = setTransform
        hbdPins.SetWorldMapCanvas = setCanvas
        hbdPins.SetWorldMapCanvasScale = setCanvasScale
        hbdPins.ClearWorldMapCanvas = clearCanvas
        QuestieLoader:ImportModule("QuestieMap").utils = {MAX_ICON_BASE_FRAME_LEVEL = 8992}
        dofile("Public/WorldMapIcons.lua")
    end)

    it("does nothing before Questie is ready, even for invalid input", function()
        api.isReady = false
        assert.is_false(api.SetWorldMapZoneTransform())
        assert.is_false(api.ClearWorldMapZoneTransform())
        assert.is_false(api.SetWorldMapViewport())
        assert.is_false(api.ClearWorldMapViewport())
        assert.is_false(api.SetWorldMapIconBaseFrameLevel("invalid"))
        assert.is_false(api.ClearWorldMapIconBaseFrameLevel())
        assert.is_false(api.SetWorldMapCanvas("invalid", -1, math.huge))
        assert.is_false(api.SetWorldMapCanvasScale(-1, math.huge))
        assert.is_false(api.ClearWorldMapCanvas())
        assert.spy(setTransform).was.not_called()
        assert.spy(setCanvas).was.not_called()
        assert.spy(setCanvasScale).was.not_called()
        assert.spy(clearCanvas).was.not_called()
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

    describe("custom world map canvas", function()
        local savedIsSecretValue, savedCWidget

        local function CreateCanvasFrame(overrides)
            local frame = {
                IsObjectType = function(_, objectType) return objectType == "Frame" end,
                GetSize = function() return 800, 600 end,
                GetScale = function() return 1 end,
                IsForbidden = function() return false end,
                IsProtected = function() return false end,
            }
            if overrides then
                for k, v in pairs(overrides) do
                    frame[k] = v
                end
            end
            return frame
        end

        before_each(function()
            savedIsSecretValue = _G.issecretvalue
            savedCWidget = _G.C_Widget
            _G.issecretvalue = nil
            _G.C_Widget = nil
        end)

        after_each(function()
            _G.issecretvalue = savedIsSecretValue
            _G.C_Widget = savedCWidget
        end)

        it("rejects invalid, secret, forbidden and protected frames in SetWorldMapCanvas", function()
            assert.has_error(function() api.SetWorldMapCanvas(nil) end)
            for _, invalid in ipairs({"frame", 123, true, false}) do
                assert.has_error(function() api.SetWorldMapCanvas(invalid) end)
            end
            assert.has_error(function() api.SetWorldMapCanvas({}) end)
            assert.has_error(function()
                api.SetWorldMapCanvas({GetSize = function() return 100, 100 end, GetScale = function() return 1 end})
            end)
            assert.has_error(function()
                api.SetWorldMapCanvas(CreateCanvasFrame({
                    IsObjectType = function(_, objectType) return objectType == "Texture" end,
                }))
            end)
            assert.has_error(function() api.SetWorldMapCanvas(CreateCanvasFrame({GetSize = false})) end)
            assert.has_error(function() api.SetWorldMapCanvas(CreateCanvasFrame({GetScale = false})) end)
            assert.has_error(function() api.SetWorldMapCanvas(CreateCanvasFrame({GetSize = true})) end)
            assert.has_error(function() api.SetWorldMapCanvas(CreateCanvasFrame({GetScale = 1})) end)
            assert.has_error(function()
                api.SetWorldMapCanvas(CreateCanvasFrame({IsForbidden = function() return true end}))
            end)
            local okForbidden, errForbidden = pcall(api.SetWorldMapCanvas, {
                IsForbidden = function() return true end,
            })
            assert.is_false(okForbidden)
            assert.is_true(tostring(errForbidden):find("must not be forbidden", 1, true) ~= nil)
            assert.has_error(function()
                api.SetWorldMapCanvas(CreateCanvasFrame({IsProtected = function() return true end}))
            end)

            local secretFrame = CreateCanvasFrame()
            _G.issecretvalue = function(v) return v == secretFrame end
            assert.has_error(function() api.SetWorldMapCanvas(secretFrame) end)
            assert.spy(setCanvas).was.not_called()
        end)

        it("rejects stubbed non-widget tables when C_Widget.IsFrameWidget is available", function()
            local realFrame = CreateCanvasFrame()
            local stubTable = CreateCanvasFrame()
            _G.C_Widget = {
                IsFrameWidget = function(frame) return frame == realFrame end,
            }
            assert.has_error(function() api.SetWorldMapCanvas(stubTable) end)
            assert.spy(setCanvas).was.not_called()

            assert.is_true(api.SetWorldMapCanvas(realFrame, 1.5, 0.25))
            assert.spy(setCanvas).was.called_with(realFrame, 1.5, 0.25)
        end)

        it("validates scale and zoom and forwards valid arguments in SetWorldMapCanvas", function()
            local frame = CreateCanvasFrame()
            for _, invalidScale in ipairs({0, -1, math.huge, -math.huge, 0 / 0, "1", false}) do
                assert.has_error(function() api.SetWorldMapCanvas(frame, invalidScale, 0.5) end)
            end
            for _, invalidZoom in ipairs({math.huge, -math.huge, 0 / 0, "0.5", true}) do
                assert.has_error(function() api.SetWorldMapCanvas(frame, 1, invalidZoom) end)
            end
            assert.spy(setCanvas).was.not_called()

            assert.is_true(api.SetWorldMapCanvas(frame))
            assert.spy(setCanvas).was.called_with(frame, nil, nil)
            assert.is_true(api.SetWorldMapCanvas(frame, 2, -0.5))
            assert.spy(setCanvas).was.called_with(frame, 2, -0.5)
            assert.is_true(api.SetWorldMapCanvas(frame, 0.5, 2.5))
            assert.spy(setCanvas).was.called_with(frame, 0.5, 2.5)
        end)

        it("validates scale and zoom and forwards valid arguments in SetWorldMapCanvasScale", function()
            for _, invalidScale in ipairs({0, -1, math.huge, -math.huge, 0 / 0, "1", false}) do
                assert.has_error(function() api.SetWorldMapCanvasScale(invalidScale, 0.5) end)
            end
            for _, invalidZoom in ipairs({math.huge, -math.huge, 0 / 0, "0.5", true}) do
                assert.has_error(function() api.SetWorldMapCanvasScale(1, invalidZoom) end)
            end
            assert.spy(setCanvasScale).was.not_called()

            assert.is_true(api.SetWorldMapCanvasScale())
            assert.spy(setCanvasScale).was.called_with(nil, nil)
            assert.is_true(api.SetWorldMapCanvasScale(1.5, nil))
            assert.spy(setCanvasScale).was.called_with(1.5, nil)
            assert.is_true(api.SetWorldMapCanvasScale(nil, 0.75))
            assert.spy(setCanvasScale).was.called_with(nil, 0.75)
            assert.is_true(api.SetWorldMapCanvasScale(2, 1.5))
            assert.spy(setCanvasScale).was.called_with(2, 1.5)
        end)

        it("forwards ClearWorldMapCanvas to HBDPins", function()
            assert.is_true(api.ClearWorldMapCanvas())
            assert.spy(clearCanvas).was.called(1)
        end)
    end)
end)
