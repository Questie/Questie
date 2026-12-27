dofile("setupTests.lua")

describe("GamepadMapHover", function()
    ---@type GamepadMapHover
    local GamepadMapHover
    local _GamepadMapHover

    ---@type MapIconTooltip
    local MapIconTooltip
    ---@type QuestieFrame
    local QuestieFrame

    local originalCreateFrame, originalGetCVarBool
    local tooltip
    local tooltipShown
    local tooltipCreations
    local resetData
    local pins
    local cursorX, cursorY
    local gamepadUIEnabled, tooltipsDisabled, mapShown, softCursorShown

    local function CreatePin(x, y, alpha, hidden, scale)
        local pin = {}
        pin.icon = {
            GetCenter = function() return x, y end,
            GetEffectiveScale = function() return scale or 1 end,
            hidden = hidden,
            data = {},
            texture = {GetVertexColor = function() return 1, 1, 1, alpha or 1 end},
            IsVisible = function() return true end,
        }
        return pin
    end

    before_each(function()
        tooltipShown = true
        tooltipCreations = 0
        tooltip = {
            IsShown = function() return tooltipShown end,
            SetAnchorType = spy.new(function() end),
            Show = spy.new(function() end),
            Hide = spy.new(function() end),
        }
        originalCreateFrame = _G.CreateFrame
        ---@param frameType string
        ---@param _ string?
        ---@param parent Frame
        _G.CreateFrame = function(frameType, _, parent)
            if frameType == "GameTooltip" then
                tooltipCreations = tooltipCreations + 1
                return tooltip
            end
            local frame = {scripts = {}, events = {}, parent = parent}
            ---@param name string
            ---@param callback function?
            function frame:SetScript(name, callback) self.scripts[name] = callback end
            ---@param name string
            function frame:RegisterEvent(name) self.events[name] = true end
            function frame:IsVisible() return mapShown end
            return frame
        end

        pins = {}
        cursorX, cursorY = 100, 100
        gamepadUIEnabled, tooltipsDisabled, mapShown, softCursorShown = true, false, true, true

        _G.WorldMapFrame = {
            IsShown = function() return mapShown end,
            ScrollContainer = {GetGamepadCursorPosition = function() return cursorX, cursorY end},
        }
        QuestieLoader:ImportModule("HBDPins").EnumerateWorldMapIcons = function()
            local i = 0
            return function()
                i = i + 1
                return pins[i] and pins[i].icon
            end
        end
        _G.SoftCursor = {IsShown = function() return softCursorShown end, GetEffectiveScale = function() return 1 end}
        _G.InputUtil = {IsGamepadUIEnabled = function() return gamepadUIEnabled end}
        originalGetCVarBool = _G.GetCVarBool
        _G.GetCVarBool = function() return tooltipsDisabled end

        MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
        MapIconTooltip.ShowOnTooltip = spy.new(function() end)
        resetData = {}
        QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
        -- Records whether the hover started before the tooltip showed.
        QuestieFrame.ApplyHoverHighlights = spy.new(function(icon)
            icon.hoverStartedBeforeTooltip = #MapIconTooltip.ShowOnTooltip.calls == 0
        end)
        QuestieFrame.ResetHoverHighlights = function(icon, data)
            table.insert(resetData, {icon = icon, data = data})
        end

        dofile("Modules/Map/GamepadMapHover.lua")
        GamepadMapHover = QuestieLoader:ImportModule("GamepadMapHover")
        _GamepadMapHover = GamepadMapHover.private
        -- The loader retains the private module table between test cases.
        _GamepadMapHover.tooltip = nil
        _GamepadMapHover.updateFrame = nil
        GamepadMapHover.Initialize()
    end)

    it("should not poll until gamepad mode is enabled and should stop and clean up when it is disabled", function()
        gamepadUIEnabled = false
        GamepadMapHover.Initialize()
        local frame = _GamepadMapHover.updateFrame
        assert.is_nil(frame.scripts.OnUpdate)
        assert.is_true(frame.events.INPUT_DEVICE_INTERFACE_TRANSITION)

        gamepadUIEnabled = true
        frame.scripts.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        pins = {CreatePin(100, 100)}
        frame.scripts.OnUpdate(frame, 0.05)
        assert.are.equal(pins[1].icon, GamepadMapHover.GetHoveredIcon())

        gamepadUIEnabled = false
        frame.scripts.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        assert.is_nil(frame.scripts.OnUpdate)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()
        assert.are_same({{icon = pins[1].icon, data = pins[1].icon.data}}, resetData)
    end)

    it("should stop and clear a hovered pin immediately on map closure and resume on reopening", function()
        local frame = _GamepadMapHover.updateFrame
        assert.are.equal(WorldMapFrame, frame.parent)
        pins = {CreatePin(100, 100)}
        frame.scripts.OnUpdate(frame, 0.05)

        mapShown = false
        frame.scripts.OnHide(frame)
        assert.is_nil(frame.scripts.OnUpdate)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()

        gamepadUIEnabled = false
        frame.scripts.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        mapShown = true
        frame.scripts.OnShow(frame)
        assert.is_nil(frame.scripts.OnUpdate)

        gamepadUIEnabled = true
        frame.scripts.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        frame.scripts.OnUpdate(frame, 0.05)
        assert.are.equal(pins[1].icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should not initialize polling on clients without gamepad UI support", function()
        InputUtil.IsGamepadUIEnabled = nil
        _GamepadMapHover.updateFrame = nil
        local createFrame = spy.on(_G, "CreateFrame")

        GamepadMapHover.Initialize()

        assert.spy(createFrame).was.not_called()
        assert.is_nil(_GamepadMapHover.updateFrame)
    end)

    after_each(function()
        _G.CreateFrame = originalCreateFrame
        _G.GetCVarBool = originalGetCVarBool
        _G.WorldMapFrame = nil
        _G.SoftCursor = nil
        _G.InputUtil = nil
    end)

    it("should not create a tooltip until a gamepad pin is hovered", function()
        assert.are.equal(0, tooltipCreations)
        assert.is_nil(_GamepadMapHover.tooltip)
        gamepadUIEnabled = false
        pins = {CreatePin(100, 100)}
        _GamepadMapHover.Update()
        GamepadMapHover.RefreshQuest(5)
        assert.are.equal(0, tooltipCreations)
        gamepadUIEnabled = true
        _GamepadMapHover.Update()
        assert.are.equal(1, tooltipCreations)
        assert.are.equal(tooltip, _GamepadMapHover.tooltip)
        cursorX = 200
        _GamepadMapHover.Update()
        cursorX = 100
        _GamepadMapHover.Update()
        assert.are.equal(1, tooltipCreations)
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
    end)

    it("should show the Questie tooltip on the private tooltip for the icon under the cursor", function()
        local pin = CreatePin(105, 100)
        pins = {pin}

        _GamepadMapHover.Update()

        assert.are.equal(pin.icon, GamepadMapHover.GetHoveredIcon())
        assert.spy(QuestieFrame.ApplyHoverHighlights).was.called(1)
        assert.is_true(pin.icon.hoverStartedBeforeTooltip)
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called_with(pin.icon, tooltip)
        assert.spy(tooltip.SetAnchorType).was.called_with(tooltip, "ANCHOR_RIGHT")
    end)

    it("should not re-anchor when the tooltip was not shown", function()
        tooltipShown = false
        pins = {CreatePin(100, 100)}

        _GamepadMapHover.Update()

        assert.spy(tooltip.SetAnchorType).was.not_called()
    end)

    it("compares icon centers in the cursor's coordinate system at non-default zoom", function()
        SoftCursor.GetEffectiveScale = function() return 2 end
        local scaled = CreatePin(200, 200, 1, false, 1)
        pins = {CreatePin(100, 100, 1, false, 3), scaled}

        _GamepadMapHover.Update()

        assert.are.equal(scaled.icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should pick the closest icon", function()
        local far = CreatePin(110, 100)
        local near = CreatePin(102, 100)
        pins = {far, near}

        _GamepadMapHover.Update()

        assert.are.equal(near.icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should ignore icons out of range, hidden, faded out or without data", function()
        local noData = CreatePin(100, 100)
        noData.icon.data = nil
        pins = {CreatePin(150, 100), CreatePin(100, 100, 1, true), CreatePin(100, 100, 0), noData}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(MapIconTooltip.ShowOnTooltip).was.not_called()
    end)

    it("should hide the tooltip and reset highlights when the cursor leaves the icon", function()
        local pin = CreatePin(100, 100)
        local data = pin.icon.data
        pins = {pin}
        _GamepadMapHover.Update()

        cursorX = 200
        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.are.equal(1, #resetData)
        assert.are.equal(pin.icon, resetData[1].icon)
        assert.are.equal(data, resetData[1].data)
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should reset the highlighted data when the hovered icon is reused for other data", function()
        local pin = CreatePin(100, 100)
        local oldData = pin.icon.data
        pins = {pin}
        _GamepadMapHover.Update()

        pin.icon.data = {}
        _GamepadMapHover.Update()

        assert.are.equal(oldData, resetData[1].data)
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
    end)

    it("should rebuild the tooltip of the hovered icon when its quest is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
        assert.are.equal(pin.icon, GamepadMapHover.GetHoveredIcon())
        assert.are_same({{icon = pin.icon, data = pin.icon.data}}, resetData)
    end)

    it("should rebuild the tooltip of the hovered icon when another quest it lists is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        MapIconTooltip.ShowOnTooltip = spy.new(function(_, shownOn) shownOn.questOrder = {[5] = {}, [7] = {}} end)
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(7)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
        assert.are.equal(pin.icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should keep the tooltip when a quest it does not list is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        MapIconTooltip.ShowOnTooltip = spy.new(function(_, shownOn) shownOn.questOrder = {[5] = {}} end)
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(7)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
    end)

    it("should only hide the tooltip when the cursor moved off the icon since the last update", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        cursorX = 200
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should only hide the tooltip when the map closed since the last update", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        mapShown = false
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should only hide the tooltip when tooltips were turned off since the last update", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        tooltipsDisabled = true
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should only hide the tooltip when the hovered icon was reused for other data", function()
        local pin = CreatePin(100, 100)
        local oldData = {Id = 5}
        pin.icon.data = oldData
        pins = {pin}
        _GamepadMapHover.Update()

        pin.icon.data = {Id = 5}
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.are_same({{icon = pin.icon, data = oldData}}, resetData)
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should only hide the tooltip when the hovered icon was unloaded", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        pin.icon.data = nil
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should keep the tooltip of the hovered icon when another quest is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(6)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.spy(tooltip.Hide).was.not_called()
    end)

    it("should not show a tooltip when a quest is refreshed without a hovered icon", function()
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.not_called()
    end)

    it("should hide the tooltip when the map closes", function()
        pins = {CreatePin(100, 100)}
        _GamepadMapHover.Update()

        mapShown = false
        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should respect Blizzard's gamepad tooltip toggle", function()
        tooltipsDisabled = true
        pins = {CreatePin(100, 100)}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should do nothing while the soft cursor is hidden", function()
        softCursorShown = false
        cursorX, cursorY = 0, 0
        pins = {CreatePin(0, 0)}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should do nothing without the gamepad UI", function()
        gamepadUIEnabled = false
        pins = {CreatePin(100, 100)}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)
end)
