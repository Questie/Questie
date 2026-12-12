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

    local function CreatePin(x, y, alpha, hidden)
        local frameMethods = {
            GetCenter = function() return x, y end,
        }
        local pin = setmetatable({
            GetCenter = function() return nil end, -- overridden like HBDHooks does
        }, {__index = frameMethods})
        pin.icon = {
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
        _G.CreateFrame = function(frameType)
            if frameType == "GameTooltip" then
                tooltipCreations = tooltipCreations + 1
                return tooltip
            end
            return {SetScript = function() end}
        end

        pins = {}
        cursorX, cursorY = 100, 100
        gamepadUIEnabled, tooltipsDisabled, mapShown, softCursorShown = true, false, true, true

        _G.WorldMapFrame = {
            IsShown = function() return mapShown end,
            ScrollContainer = {GetGamepadCursorPosition = function() return cursorX, cursorY end},
            EnumeratePinsByTemplate = function()
                local i = 0
                return function()
                    i = i + 1
                    return pins[i]
                end
            end,
        }
        _G.SoftCursor = {IsShown = function() return softCursorShown end}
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
        GamepadMapHover.Initialize()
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
