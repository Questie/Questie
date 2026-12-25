dofile("setupTests.lua")

local match = require("luassert.match")

describe("TrackerBar", function()
    ---@type TrackerBar
    local TrackerBar
    local originalGetPhysicalScreenSize
    ---@type TrackerBarAppearance
    local appearance

    local LINE_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-line.png"
    local SHADOW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-shadow.png"
    local DOT_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-dot.png"
    local YELLOW, GREEN, GREY = {r = 1, g = 1, b = 0}, {r = 0.25, g = 0.75, b = 0.25}, {r = 0.5, g = 0.5, b = 0.5}

    local function _Texture()
        local texture = {}
        for _, name in ipairs({"SetTexture", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetHeight", "SetSize", "ClearAllPoints", "SetPoint",
            "SetVertexColor", "SetColorTexture", "SetAlpha", "SetTexCoord", "Show", "Hide"}) do
            texture[name] = spy.new(function() end)
        end
        ---@param self table
        texture.Show = spy.new(function(self) self.isShown = true end)
        ---@param self table
        texture.Hide = spy.new(function(self) self.isShown = false end)
        return texture
    end

    local function _Line()
        local line = {
            label = {
                ---@param self table
                ---@param text string
                SetText = function(self, text) self.text = text end,
                ClearAllPoints = spy.new(function() end),
                SetPoint = spy.new(function() end),
                SetWidth = spy.new(function() end),
                GetHeight = function() return 10 end,
                GetFont = function() return "font", 12, "" end,
                -- 5 units for each character of the text it shows, colors left out
                ---@param self table
                GetUnboundedStringWidth = function(self)
                    local plain = self.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                    return 5 * #plain
                end,
            },
            GetEffectiveScale = function() return 1 end,
        }
        line.CreateTexture = function(_, _, layer)
            local texture = _Texture()
            texture.layer = layer
            return texture
        end
        line.CreateFontString = function()
            return {Hide = function() end, SetFont = spy.new(function() end), SetText = line.label.SetText,
                GetUnboundedStringWidth = line.label.GetUnboundedStringWidth}
        end
        return line
    end

    ---The last arguments a spy was called with, without the object it was called on.
    ---@param spyFunction table
    local function _LastCall(spyFunction)
        local args = spyFunction.calls[#spyFunction.calls].vals
        return {select(2, unpack(args))}
    end

    ---@param line TrackerLineFrame
    local function _ShownDots(line)
        local shown = {}
        for _, dot in ipairs(line.bar.dots) do
            if dot.isShown then
                shown[#shown + 1] = dot
            end
        end
        return shown
    end

    ---@param count number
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
        dofile("Modules/Tracker/TrackerLayout.lua")
        local layout = QuestieLoader:ImportModule("TrackerLayout")
        appearance = {}
        for key, value in pairs(layout.GetBarAppearance()) do
            appearance[key] = value
        end
        appearance.barOffset = 0
        layout.GetBarAppearance = function() return appearance end
        Questie.db.profile.trackerFontSizeQuest = 10
        Questie.db.profile.trackerQuestPadding = 2
        layout.GetMargins = function() return {expandQuestRight = 18} end

        dofile("Modules/Tracker/LinePool/TrackerBar.lua")
        TrackerBar = QuestieLoader:ImportModule("TrackerBar")
    end)

    after_each(function()
        _G.GetPhysicalScreenSize = originalGetPhysicalScreenSize
    end)

    ---@param line TrackerLineFrame
    ---@param colors TrackerBarColor[]
    ---@param margin number
    ---@param names? string[]
    local function _DrawSummary(line, colors, margin, names)
        return TrackerBar.Draw(line, {
            kind = names and "rows" or "dots", dividerPosition = appearance.dividerPosition,
            questColors = colors, questNames = names,
        }, margin)
    end

    it("keeps each word's black shadow one screen pixel down and right when the scale changes", function()
        local line = _Line()
        _DrawSummary(line, {YELLOW}, 20, {"Two words"})
        local shadow = line.bar.wordShadows[2]
        assert.are.equal("BORDER", shadow.layer)
        assert.are.same({0, 0, 0, 1}, _LastCall(shadow.SetColorTexture))
        assert.spy(shadow.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line.bar.words[2]), "TOPLEFT", 0.5, -0.5)

        -- At 1.2 pixels per unit the offset must change, even on a reused texture.
        line.GetEffectiveScale = function() return 0.6 end
        _DrawSummary(line, {GREEN}, 20, {"The Stormwind Library"})
        assert.is_true(shadow == line.bar.wordShadows[2])
        for i, word in ipairs(line.bar.words) do
            local shade = line.bar.wordShadows[i]
            local point = _LastCall(shade.SetPoint)
            assert.spy(shade.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(word), "TOPLEFT", point[4], point[5])
            assert.is_near(1, point[4] * 1.2, 1e-6)
            assert.is_near(-1, point[5] * 1.2, 1e-6)
            assert.are.same(_LastCall(word.SetSize), _LastCall(shade.SetSize))
            assert.is_true(shade.isShown)
        end
    end)

    it("reuses each style's textures and restores only the current quest colors after hover", function()
        local line = _Line()
        _DrawSummary(line, {YELLOW, GREEN}, 20, {"Two words", "Three"})
        local word = line.bar.words[1]
        TrackerBar.SetHovered(line, true)
        TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, 20)
        assert.is_false(word.isShown)
        assert.is_false(line.bar.wordShadows[1].isShown)

        _DrawSummary(line, {GREEN}, 20)
        local dot = line.bar.dots[1]
        TrackerBar.SetHovered(line, true)
        TrackerBar.SetHovered(line, false)
        assert.are.same({0.25, 0.75, 0.25, 1}, _LastCall(dot.SetVertexColor))

        appearance.alpha = 0.4
        _DrawSummary(line, {GREY}, 20, {"One"})
        TrackerBar.SetHovered(line, true)
        TrackerBar.SetHovered(line, false)
        assert.is_true(word == line.bar.words[1])
        assert.is_true(word.isShown)
        assert.is_false(line.bar.words[2].isShown)
        assert.is_false(line.bar.wordShadows[2].isShown)
        assert.is_false(dot.isShown)
        assert.are.same({0.5, 0.5, 0.5, 1}, _LastCall(word.SetVertexColor))
        assert.are.same({0.4}, _LastCall(word.SetAlpha))
        _DrawSummary(line, {YELLOW}, 20)
        assert.is_true(dot == line.bar.dots[1])
        assert.is_false(line.bar.wordShadows[1].isShown)
        assert.are.same({1, 1, 0, 1}, _LastCall(dot.SetVertexColor))
    end)

    it("removes the entire expanded control when the pool reuses its line", function()
        local line = _Line()
        _DrawSummary(line, _Colors(10), 20)
        TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, 20)
        assert.are.equal(0, #_ShownDots(line))
        assert.are.equal("", line.label.text)
        assert.is_true(line.bar.minus.isShown)
        TrackerBar.SetHovered(line, true)
        assert.are.same({1, 0.82, 0, 1}, _LastCall(line.bar.minus.SetVertexColor))

        _DrawSummary(line, _Colors(2), 20)
        assert.is_false(line.bar.minus.isShown)
        for _, row in ipairs(line.bar.dividerRight) do assert.is_false(row.isShown) end
        assert.are.same({0, 1, 0.625, 0.625}, _LastCall(line.bar.dividerLeft[3].SetTexCoord))
        TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "below"}, 20)
        TrackerBar.Hide(line)
        assert.is_false(line.bar.minus.isShown)
        for _, row in ipairs(line.bar.dividerRight) do assert.is_false(row.isShown) end
    end)

    it("keeps the collapsed summary visible when its divider is hidden", function()
        local line = _Line()
        _DrawSummary(line, _Colors(2), 20)
        appearance.dividerPosition = "none"
        _DrawSummary(line, _Colors(2), 20)
        for _, row in ipairs(line.bar.dividerLeft) do assert.is_false(row.isShown) end
        assert.is_false(line.bar.headerShadow.isShown)
        assert.are.equal(2, #_ShownDots(line))
        _DrawSummary(line, _Colors(1), 20, {"Quest"})
        assert.is_true(line.bar.words[1].isShown)
        for _, row in ipairs(line.bar.dividerLeft) do assert.is_false(row.isShown) end
    end)

    describe("header background", function()
        it("remeasures the rows with the current quest title font, independently of the overflow label", function()
            local line = _Line()
            local layout = QuestieLoader:ImportModule("TrackerLayout")
            layout.GetQuestTitleFont = function() return "quest font", 10, "OUTLINE" end
            _DrawSummary(line, {YELLOW}, 24, {"Two words"})
            assert.are.same({"quest font", 10, "OUTLINE"}, _LastCall(line.bar.measure.SetFont))

            layout.GetQuestTitleFont = function() return "other font", 14, "" end
            _DrawSummary(line, {YELLOW}, 24, {"Two words"})
            assert.are.same({"other font", 14, ""}, _LastCall(line.bar.measure.SetFont))
        end)

        it("moves both ends of the divider, the dots and the overflow count by the same amount", function()
            local line = _Line()
            appearance.barOffset = -12
            _DrawSummary(line, _Colors(10), 20)

            local header = line.bar.dividerLeft[1]
            assert.spy(header.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOPLEFT", 8, -1)
            assert.spy(header.SetPoint).was.called_with(match._, "TOPRIGHT", match.is_ref(line), "TOPRIGHT", -12, -1)
            -- The 91-unit strip is centered at 10 - 12. The count follows 77 units of dots and a gap of 4.
            assert.are.equal(-47.5, _LastCall(line.bar.dots[1].SetPoint)[4])
            assert.are.equal(33.5, _LastCall(line.label.SetPoint)[4])
        end)

        it("keeps word bars aligned with the titles when moving the divider and reuses the line for dots", function()
            local line = _Line()
            local settings = appearance
            local titles = {"|cFFFFFF00Two words|r", "Four"}
            local width, height = _DrawSummary(line, {YELLOW, GREEN}, 24, titles)
            -- Two words at 70% of 5 units per character, separated by a scaled space.
            assert.are.equal(31.5, width)
            assert.are.equal(32, height)
            assert.are.equal(0, #line.bar.dots)
            local words = line.bar.words
            assert.are.equal(3, #words)
            assert.are.equal(26.5, _LastCall(words[1].SetPoint)[4])
            assert.are.equal(40.5, _LastCall(words[2].SetPoint)[4])
            assert.are.equal(10, _LastCall(words[1].SetPoint)[5] - _LastCall(words[3].SetPoint)[5])
            assert.are.same({0.25, 0.75, 0.25, 1}, _LastCall(words[3].SetVertexColor))
            assert.are.same({appearance.alpha}, _LastCall(words[3].SetAlpha))

            settings.barOffset = -15
            settings.dividerPosition = "below"
            _DrawSummary(line, {YELLOW}, 24, {"Two"})
            assert.are.equal(26.5, _LastCall(words[1].SetPoint)[4])
            assert.is_false(words[2].isShown)
            assert.spy(line.bar.dividerLeft[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "BOTTOMLEFT", 9, 6)

            _DrawSummary(line, {YELLOW}, 24)
            assert.is_false(words[1].isShown)
            assert.are.equal(-6.5, _LastCall(line.bar.dots[1].SetPoint)[4])
        end)

        it("keeps the overflow count above the bottom divider when the rows are capped", function()
            local line = _Line()
            local settings = appearance
            settings.dividerPosition = "below"
            local _, height = _DrawSummary(line, _Colors(12), 24, {"one", "two"})
            -- The count needs 10 units and the divider needs another 4 below it.
            assert.are.equal(38, height)
            assert.are.equal("|cFFD9D9D9+10|r", line.label.text)
            assert.are.equal(-22, _LastCall(line.label.SetPoint)[5])
            TrackerBar.Hide(line)
            assert.is_false(line.bar.words[1].isShown)
        end)

        it("keeps a bottom divider clear of thick strokes even at zero row spacing", function()
            local line = _Line()
            local settings = appearance
            settings.dividerPosition = "below"
            settings.thickness = 7
            settings.gap = 0
            local _, height = _DrawSummary(line, {YELLOW}, 24, {"One"})
            -- The stroke ends 9 units down, followed by the 4-unit divider and 2 units of padding.
            assert.are.equal(15, height)
        end)

        it("moves the shadow with the divider and spaces horizontal dots independently of the rows", function()
            local line = _Line()
            local settings = appearance
            settings.dotSpacing = 6
            settings.dividerPosition = "below"
            assert.are.equal(20, _DrawSummary(line, _Colors(2), 24))
            local bar = line.bar
            assert.spy(bar.headerShadow.SetPoint).was.called_with(match._, "BOTTOMLEFT", match.is_ref(bar.dividerLeft[1]), "TOPLEFT")
            assert.spy(bar.headerShadow.SetTexture).was.called_with(match._, SHADOW_TEXTURE)
            assert.are.same({0, 1, 1, 0}, _LastCall(bar.headerShadow.SetTexCoord))
            settings.dividerPosition = "above"
            _DrawSummary(line, _Colors(2), 24)
            assert.spy(bar.headerShadow.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(bar.dividerLeft[4]), "BOTTOMLEFT")
            assert.are.same({0, 1, 0, 1}, _LastCall(bar.headerShadow.SetTexCoord))
        end)

        it("samples each divider row separately so scrolling cannot skip or double the gold row", function()
            local line = _Line()
            line.GetEffectiveScale = function() return 0.6 end
            local scale = 1.2
            local function _CheckRows(rows, left, right, centers)
                assert.are.equal(4, #rows)
                for i, row in ipairs(rows) do
                    assert.is_true(row.isShown)
                    assert.spy(row.SetTexture).was.called_with(match._, LINE_TEXTURE)
                    assert.are.same({left, right, centers[i], centers[i]}, _LastCall(row.SetTexCoord))
                    assert.is_near(1, _LastCall(row.SetHeight)[1] * scale, 1e-6)
                    assert.are.same({false}, _LastCall(row.SetSnapToPixelGrid))
                    assert.are.same({0}, _LastCall(row.SetTexelSnappingBias))
                    if i > 1 then
                        assert.spy(row.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(rows[i - 1]), "BOTTOMLEFT")
                        assert.spy(row.SetPoint).was.called_with(match._, "TOPRIGHT", match.is_ref(rows[i - 1]), "BOTTOMRIGHT")
                    end
                end
            end

            _DrawSummary(line, {YELLOW}, 20)
            _CheckRows(line.bar.dividerLeft, 0, 1, {0.125, 0.375, 0.625, 0.875})
            assert.are.equal(0, #line.bar.dividerRight)

            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "below"}, 20)
            local flipped = {0.875, 0.625, 0.375, 0.125}
            _CheckRows(line.bar.dividerLeft, 0, 0.5, flipped)
            _CheckRows(line.bar.dividerRight, 0.5, 1, flipped)
            assert.is_near(-5, _LastCall(line.bar.dividerLeft[1].SetPoint)[4] * scale, 1e-6)
            assert.is_near(13, _LastCall(line.bar.headerShadow.SetHeight)[1] * scale, 1e-6)
        end)

        it("keeps the top divider on the same pixel in both summaries and the expanded group", function()
            -- Forever at 1440p and UI scale 0.64 gives 1.2 pixels per unit.
            _G.GetPhysicalScreenSize = function() return 2560, 1440 end
            local line = _Line()
            line.GetEffectiveScale = function() return 0.64 end
            local scale = 1.2
            local function _CheckDivider()
                local points = line.bar.dividerLeft[1].SetPoint.calls
                local point = points[#points - 1].vals
                assert.are.equal("TOPLEFT", point[2])
                assert.are.equal("TOPLEFT", point[4])
                assert.is_near(-2, point[6] * scale, 1e-6)
                for _, row in ipairs(line.bar.dividerLeft) do
                    assert.is_near(1, _LastCall(row.SetHeight)[1] * scale, 1e-6)
                end
            end

            _DrawSummary(line, {YELLOW}, 24, {"First"})
            _CheckDivider()
            -- The first stroke starts 9 pixels after the divider's lower edge, at pixel 15.
            assert.is_near(-15, _LastCall(line.bar.words[1].SetPoint)[5] * scale, 1e-6)
            _DrawSummary(line, {YELLOW}, 24)
            _CheckDivider()
            -- The original 8-pixel dots sit centered in the 12-pixel label, 2 pixels below the divider.
            assert.is_near(-8, _LastCall(line.bar.dots[1].SetPoint)[5] * scale, 1e-6)
            local _, height = TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, 24)
            _CheckDivider()
            assert.is_near(-4, _LastCall(line.bar.minus.SetPoint)[5] * scale, 1e-6)
            assert.is_near(14, height * scale, 1e-6)
        end)

        it("shifts all rows, count and following content together only under a top divider", function()
            local line = _Line()
            local settings = appearance
            ---@param position string
            ---@param gap number
            local function _Positions(position, gap)
                settings.dividerPosition, settings.firstRowGap = position, gap
                local _, height = _DrawSummary(line, _Colors(3), 24, {"One", "Two"})
                local words = line.bar.words
                return {_LastCall(words[1].SetPoint)[5], _LastCall(words[2].SetPoint)[5], _LastCall(line.label.SetPoint)[5], height}
            end
            -- At two pixels per unit the divider ends 5 units down. The first stroke starts exactly one gap after it.
            local initial = _Positions("above", 0)
            assert.are.equal(-5, initial[1])
            assert.are.same({-9, -19, initial[3] - 4, initial[4] + 4}, _Positions("above", 4))
            assert.are.same(_Positions("below", 0), _Positions("below", 4))
            assert.are.same(_Positions("none", 0), _Positions("none", 4))
        end)

        it("should draw each of the 4 rows of the line as a whole number of pixels, and fill the rest of the bar with the shadow", function()
            local line = _Line()

            _DrawSummary(line, {YELLOW}, 20)

            -- 2 pixels per row are 8 pixels, 4 units; the label 10 + 4 - 4
            for _, row in ipairs(line.bar.dividerLeft) do assert.are.same({1}, _LastCall(row.SetHeight)) end
            assert.spy(line.bar.headerShadow.SetHeight).was.called_with(match._, 10)
        end)

        it("should draw each row of the line as at least one pixel on a screen with fewer pixels", function()
            local line = _Line()
            -- 0.8 screen pixels per UI unit
            line.GetEffectiveScale = function() return 0.4 end

            _DrawSummary(line, {YELLOW}, 20)

            -- Four pixels take five units. The remaining nine units round to seven screen pixels.
            for _, row in ipairs(line.bar.dividerLeft) do assert.are.same({1.25}, _LastCall(row.SetHeight)) end
            assert.spy(line.bar.headerShadow.SetHeight).was.called_with(match._, 8.75)
        end)
    end)

    describe("dots", function()
        it("reserves the whole bottom divider below the dots and overflow count", function()
            appearance.dividerPosition = "below"
            local line = _Line()
            local _, height = _DrawSummary(line, _Colors(10), 20)
            -- 10 units for the count, 4 for the divider and 2 for quest padding.
            assert.are.equal(16, height)
            assert.are.equal("|cFFD9D9D9+2|r", line.label.text)
        end)

        it("moves the dots, overflow count and following content together only under a top divider", function()
            local line = _Line()
            local settings = appearance
            ---@param position string
            ---@param gap number
            local function _Positions(position, gap)
                settings.dividerPosition, settings.dotRowGap = position, gap
                local width, height = _DrawSummary(line, _Colors(10), 20)
                return {_LastCall(line.bar.dots[1].SetPoint)[5], _LastCall(line.label.SetPoint)[5], width, height}
            end

            -- The divider ends at 5. The 10-unit label centers the 7-unit dots and has 2 units of padding below.
            assert.are.same({-6.5, -5, 91, 17}, _Positions("above", 0))
            assert.are.same({-12, -10.5, 91, 22.5}, _Positions("above", 5.5))
            assert.are.same(_Positions("below", 0), _Positions("below", 5.5))
            assert.are.same({-1.5, 0, 91, 14}, _Positions("none", 5.5))
        end)

        it("should draw a dot in the color of each quest behind the bar, in their order, snapped fully to the pixel grid", function()
            local line = _Line()

            _DrawSummary(line, {YELLOW, GREEN, GREY}, 20)

            local dots = _ShownDots(line)
            assert.are.equal(3, #dots)
            for i, color in ipairs({YELLOW, GREEN, GREY}) do
                assert.spy(dots[i].SetTexture).was.called_with(match._, DOT_TEXTURE)
                assert.spy(dots[i].SetTexelSnappingBias).was.called_with(match._, 1)
                assert.are.same({color.r, color.g, color.b, 1}, _LastCall(dots[i].SetVertexColor))
            end
            assert.are.equal("", line.label.text)
        end)

        it("should draw dots of 7 units with gaps of 3 in the middle of the room the quest titles take", function()
            local line = _Line()

            local contentWidth = _DrawSummary(line, {YELLOW, GREEN, GREY}, 20)

            -- 3 dots and 2 gaps are 27 units, centered 10 units right of the line's middle; the label 10 high
            assert.are.equal(27, contentWidth)
            for i, left in ipairs({-3.5, 6.5, 16.5}) do
                assert.spy(line.bar.dots[i].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOP", left, -6.5)
                assert.spy(line.bar.dots[i].SetSize).was.called_with(match._, 7, 7)
            end
        end)

        it("should make a dot and a gap whole pixels on a screen where 7 and 3 units are not", function()
            local line = _Line()
            -- 1.25 screen pixels per UI unit: a dot of 8.75 pixels and a gap of 3.75
            _G.GetPhysicalScreenSize = function() return 1707, 960 end

            _DrawSummary(line, {YELLOW, GREEN}, 20)

            -- 9 pixels are 7.2 units, and 4 are 3.2
            local dotSize = _LastCall(line.bar.dots[1].SetSize)
            assert.is_near(7.2, dotSize[1], 1e-9)
            local firstLeft, secondLeft = _LastCall(line.bar.dots[1].SetPoint)[4], _LastCall(line.bar.dots[2].SetPoint)[4]
            assert.is_near(10.4, secondLeft - firstLeft, 1e-9)
        end)

        it("should draw at most 8 dots, with the number of the other quests after them", function()
            local line = _Line()

            local contentWidth = _DrawSummary(line, _Colors(10), 20)

            assert.are.equal(8, #_ShownDots(line))
            assert.are.equal("|cFFD9D9D9+2|r", line.label.text)
            -- 8 dots and 7 gaps are 77 units, then 4 to the number, which is 10 wide
            assert.are.equal(91, contentWidth)
            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOP", 10 - 91 / 2 + 77 + 4, -5)
        end)

        for _, position in ipairs({"above", "below"}) do
            it("centers the minus in the divider " .. position .. " the quests, including the divider offset", function()
                local line = _Line()
                appearance.barOffset = -27
                local _, height = TrackerBar.Draw(line, {kind = "expanded", dividerPosition = position}, 24)
                -- The top control includes the gap to the title. The bottom one keeps the normal 10 + 2 + 2 height.
                assert.are.equal(position == "above" and 12 or 14, height)

                -- The divider extends from 24 - 27 on the left to -27 on the right, with its midpoint at -15.
                local bar = line.bar
                local anchor = position == "above" and "TOP" or "CENTER"
                local y = position == "above" and -3 or 0
                assert.spy(bar.minus.SetPoint).was.called_with(match._, "CENTER", match.is_ref(line), anchor, -15, y)
                assert.spy(bar.dividerLeft[1].SetPoint).was.called_with(match._, "TOPRIGHT", match.is_ref(bar.minus), "LEFT", -4, 2)
                assert.spy(bar.dividerRight[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(bar.minus), "RIGHT", 4, 2)
                assert.is_true(bar.dividerLeft[1].isShown)
                assert.is_true(bar.dividerRight[1].isShown)
                assert.is_true(bar.minus.isShown)
            end)
        end

        it("should hide the dots that a line of the pool drew as a bar with more quests before", function()
            local line = _Line()
            _DrawSummary(line, _Colors(5), 20)

            _DrawSummary(line, _Colors(2), 20)

            assert.are.equal(2, #_ShownDots(line))
            assert.are.equal(5, #line.bar.dots)
        end)
    end)

    describe("SetHovered", function()
        it("shows the original quest colors at full opacity on hover and restores the chosen row opacity on leave", function()
            local line = _Line()
            appearance.alpha = 0.45
            _DrawSummary(line, {YELLOW, GREEN, GREY}, 20, {"Two words", "Three"})
            local words = line.bar.words

            TrackerBar.SetHovered(line, true)
            assert.are.equal("|cFFFFD100+1|r", line.label.text)
            assert.are.same({1}, _LastCall(words[2].SetAlpha))
            assert.are.same({1}, _LastCall(words[3].SetAlpha))
            assert.are.same({1}, _LastCall(line.bar.wordShadows[3].SetAlpha))
            assert.are.same({1, 1, 0, 1}, _LastCall(words[2].SetVertexColor))
            assert.are.same({0.25, 0.75, 0.25, 1}, _LastCall(words[3].SetVertexColor))

            TrackerBar.SetHovered(line, false)
            assert.are.equal("|cFFD9D9D9+1|r", line.label.text)
            assert.are.same({0.45}, _LastCall(words[3].SetAlpha))
            assert.are.same({0.45}, _LastCall(line.bar.wordShadows[3].SetAlpha))
            assert.spy(words[3].SetVertexColor).was.called(1)
        end)

        it("leaves dots at full quest color while the overflow count turns gold on hover", function()
            local line = _Line()
            _DrawSummary(line, _Colors(9), 20)
            local dot = line.bar.dots[2]

            TrackerBar.SetHovered(line, true)
            assert.are.same({0.25, 0.75, 0.25, 1}, _LastCall(dot.SetVertexColor))
            assert.are.equal("|cFFFFD100+1|r", line.label.text)

            TrackerBar.SetHovered(line, false)
            assert.spy(dot.SetVertexColor).was.called(1)
            assert.spy(dot.SetAlpha).was.not_called()
            assert.are.equal("|cFFD9D9D9+1|r", line.label.text)
        end)
    end)

    describe("Hide", function()
        it("should hide the header background and every dot of a former bar", function()
            local line = _Line()
            _DrawSummary(line, _Colors(3), 20)

            TrackerBar.Hide(line)

            for _, row in ipairs(line.bar.dividerLeft) do assert.is_false(row.isShown) end
            assert.is_false(line.bar.headerShadow.isShown)
            assert.are.equal(0, #_ShownDots(line))
        end)

        it("should do nothing on a line that was never a bar", function()
            assert.has_no.errors(function() TrackerBar.Hide(_Line()) end)
        end)
    end)
end)
