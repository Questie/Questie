dofile("setupTests.lua")

local match = require("luassert.match")

describe("TrackerBar", function()
    ---@type TrackerBar
    local TrackerBar
    local originalGetPhysicalScreenSize

    local LINE_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-line.png"
    local SHADOW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-shadow.png"
    local DOT_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-dot.png"
    local YELLOW, GREEN, GREY = {r = 1, g = 1, b = 0}, {r = 0.25, g = 0.75, b = 0.25}, {r = 0.5, g = 0.5, b = 0.5}

    local function _Texture()
        local texture = {}
        for _, name in ipairs({"SetTexture", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetHeight", "SetSize", "ClearAllPoints", "SetPoint",
            "SetVertexColor", "Show", "Hide"}) do
            texture[name] = spy.new(function() end)
        end
        texture.Show = spy.new(function(self) self.isShown = true end)
        texture.Hide = spy.new(function(self) self.isShown = false end)
        return texture
    end

    local function _Line()
        local line = {
            label = {
                SetText = function(self, text) self.text = text end,
                ClearAllPoints = spy.new(function() end),
                SetPoint = spy.new(function() end),
                SetWidth = spy.new(function() end),
                GetHeight = function() return 10 end,
                -- 5 units for each character of the text it shows, colors left out
                GetUnboundedStringWidth = function(self)
                    local plain = self.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                    return 5 * #plain
                end,
            },
            GetEffectiveScale = function() return 1 end,
        }
        line.CreateTexture = function() return _Texture() end
        return line
    end

    ---The last arguments a spy was called with, without the object it was called on.
    local function _LastCall(spyFunction)
        local args = spyFunction.calls[#spyFunction.calls].vals
        return {select(2, unpack(args))}
    end

    local function _ShownDots(line)
        local shown = {}
        for _, dot in ipairs(line.bar.dots) do
            if dot.isShown then
                shown[#shown + 1] = dot
            end
        end
        return shown
    end

    local function _Colors(count)
        local colors = {}
        for i = 1, count do
            colors[i] = ({YELLOW, GREEN, GREY})[(i - 1) % 3 + 1]
        end
        return colors
    end

    before_each(function()
        originalGetPhysicalScreenSize = _G.GetPhysicalScreenSize
        -- 2 screen pixels per UI unit: a screen 1536 pixels high, at a scale of 1
        _G.GetPhysicalScreenSize = function() return 2732, 1536 end

        dofile("Modules/Tracker/LinePool/TrackerBar.lua")
        TrackerBar = QuestieLoader:ImportModule("TrackerBar")
    end)

    after_each(function()
        _G.GetPhysicalScreenSize = originalGetPhysicalScreenSize
    end)

    describe("header background", function()
        it("should snap its textures fully to the pixel grid, which keeps its thin line crisp in the tracker's scroll frame", function()
            local line = _Line()

            TrackerBar.Draw(line, {YELLOW}, false, 20)

            assert.spy(line.bar.headerLine.SetTexture).was.called_with(match._, LINE_TEXTURE)
            assert.spy(line.bar.headerShadow.SetTexture).was.called_with(match._, SHADOW_TEXTURE)
            for _, texture in ipairs({line.bar.headerLine, line.bar.headerShadow}) do
                assert.spy(texture.SetSnapToPixelGrid).was.called_with(match._, true)
                assert.spy(texture.SetTexelSnappingBias).was.called_with(match._, 1)
                assert.is_true(texture.isShown)
            end
        end)

        it("should draw the line 2 units above the bar, from where the quest titles start", function()
            local line = _Line()

            TrackerBar.Draw(line, {YELLOW}, false, 20)

            assert.spy(line.bar.headerLine.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOPLEFT", 20, 2)
        end)

        it("should draw each of the 4 rows of the line as a whole number of pixels, and fill the rest of the bar with the shadow", function()
            local line = _Line()

            TrackerBar.Draw(line, {YELLOW}, false, 20)

            -- 2 pixels per row are 8 pixels, 4 units; the label 10 + 4 - 4
            assert.spy(line.bar.headerLine.SetHeight).was.called_with(match._, 4)
            assert.spy(line.bar.headerShadow.SetHeight).was.called_with(match._, 10)
        end)

        it("should draw each row of the line as at least one pixel on a screen with fewer pixels", function()
            local line = _Line()
            -- 0.8 screen pixels per UI unit
            line.GetEffectiveScale = function() return 0.4 end

            TrackerBar.Draw(line, {YELLOW}, false, 20)

            -- 4 pixels are 5 units; the label 10 + 4 - 5
            assert.spy(line.bar.headerLine.SetHeight).was.called_with(match._, 5)
            assert.spy(line.bar.headerShadow.SetHeight).was.called_with(match._, 9)
        end)
    end)

    describe("dots", function()
        it("should draw a dot in the color of each quest behind the bar, in their order, snapped fully to the pixel grid", function()
            local line = _Line()

            TrackerBar.Draw(line, {YELLOW, GREEN, GREY}, false, 20)

            local dots = _ShownDots(line)
            assert.are.equal(3, #dots)
            for i, color in ipairs({YELLOW, GREEN, GREY}) do
                assert.spy(dots[i].SetTexture).was.called_with(match._, DOT_TEXTURE)
                assert.spy(dots[i].SetTexelSnappingBias).was.called_with(match._, 1)
                assert.are.same({color.r, color.g, color.b}, _LastCall(dots[i].SetVertexColor))
            end
            assert.are.equal("", line.label.text)
        end)

        it("should draw dots of 7 units with gaps of 3 in the middle of the room the quest titles take", function()
            local line = _Line()

            local contentWidth = TrackerBar.Draw(line, {YELLOW, GREEN, GREY}, false, 20)

            -- 3 dots and 2 gaps are 27 units, centered 10 units right of the line's middle; the label 10 high
            assert.are.equal(27, contentWidth)
            for i, left in ipairs({-3.5, 6.5, 16.5}) do
                assert.spy(line.bar.dots[i].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOP", left, -1.5)
                assert.spy(line.bar.dots[i].SetSize).was.called_with(match._, 7, 7)
            end
        end)

        it("should make a dot and a gap whole pixels on a screen where 7 and 3 units are not", function()
            local line = _Line()
            -- 1.25 screen pixels per UI unit: a dot of 8.75 pixels and a gap of 3.75
            _G.GetPhysicalScreenSize = function() return 1707, 960 end

            TrackerBar.Draw(line, {YELLOW, GREEN}, false, 20)

            -- 9 pixels are 7.2 units, and 4 are 3.2
            local dotSize = _LastCall(line.bar.dots[1].SetSize)
            assert.is_near(7.2, dotSize[1], 1e-9)
            local firstLeft, secondLeft = _LastCall(line.bar.dots[1].SetPoint)[4], _LastCall(line.bar.dots[2].SetPoint)[4]
            assert.is_near(10.4, secondLeft - firstLeft, 1e-9)
        end)

        it("should draw at most 8 dots, with the number of the other quests after them", function()
            local line = _Line()

            local contentWidth = TrackerBar.Draw(line, _Colors(10), false, 20)

            assert.are.equal(8, #_ShownDots(line))
            assert.are.equal("|cFFD9D9D9+2|r", line.label.text)
            -- 8 dots and 7 gaps are 77 units, then 4 to the number, which is 10 wide
            assert.are.equal(91, contentWidth)
            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOP", 10 - 91 / 2 + 77 + 4, 0)
        end)

        it("should draw a minus in the middle instead of the dots while the quests are shown", function()
            local line = _Line()

            local contentWidth = TrackerBar.Draw(line, {YELLOW, GREEN}, true, 20)

            assert.are.equal(0, #_ShownDots(line))
            assert.are.equal("|cFFD9D9D9-|r", line.label.text)
            assert.are.equal(5, contentWidth)
            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOP", 10 - 5 / 2, 0)
        end)

        it("should hide the dots that a line of the pool drew as a bar with more quests before", function()
            local line = _Line()
            TrackerBar.Draw(line, _Colors(5), false, 20)

            TrackerBar.Draw(line, _Colors(2), false, 20)

            assert.are.equal(2, #_ShownDots(line))
            assert.are.equal(5, #line.bar.dots)
        end)
    end)

    describe("SetHovered", function()
        it("should make the dots lighter and the number gold while the mouse is over the bar, and turn them back after", function()
            local line = _Line()
            TrackerBar.Draw(line, _Colors(9), false, 20)

            TrackerBar.SetHovered(line, true)

            -- 40% of the way to white
            assert.are.same({1, 1, 0.4}, _LastCall(line.bar.dots[1].SetVertexColor))
            local green = _LastCall(line.bar.dots[2].SetVertexColor)
            assert.is_near(0.55, green[1], 1e-9)
            assert.is_near(0.85, green[2], 1e-9)
            assert.are.equal("|cFFFFD100+1|r", line.label.text)

            TrackerBar.SetHovered(line, false)

            assert.are.same({1, 1, 0}, _LastCall(line.bar.dots[1].SetVertexColor))
            assert.are.equal("|cFFD9D9D9+1|r", line.label.text)
        end)
    end)

    describe("Hide", function()
        it("should hide the header background and every dot of a former bar", function()
            local line = _Line()
            TrackerBar.Draw(line, _Colors(3), false, 20)

            TrackerBar.Hide(line)

            assert.is_false(line.bar.headerLine.isShown)
            assert.is_false(line.bar.headerShadow.isShown)
            assert.are.equal(0, #_ShownDots(line))
        end)

        it("should do nothing on a line that was never a bar", function()
            assert.has_no.errors(function() TrackerBar.Hide(_Line()) end)
        end)
    end)
end)
