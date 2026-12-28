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
            "SetWidth", "SetVertexColor", "SetColorTexture", "SetAlpha", "SetTexCoord", "Show", "Hide"}) do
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
            SetWidth = spy.new(function() end),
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
        local width, height = TrackerBar.Draw(line, {
            kind = names and "rows" or "dots", dividerPosition = appearance.dividerPosition,
            questColors = colors, questNames = names,
        }, margin)
        TrackerBar.SetWidth(line, 220)
        return width, height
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
            assert.are.same({200}, _LastCall(header.SetWidth))
            -- The 91-unit strip is centered at 10 - 12. The count follows 77 units of dots and a gap of 4.
            assert.are.equal(-47.5, _LastCall(line.bar.dots[1].SetPoint)[4])
            assert.are.equal(33.5, _LastCall(line.label.SetPoint)[4])
        end)

        it("keeps the default row and header positions relative to the title when the quest item column changes", function()
            local layout = QuestieLoader:ImportModule("TrackerLayout")
            local line = _Line()
            line.GetEffectiveScale = function() return 0.6 end
            for _, hasItems in ipairs({true, false}) do
                layout.SetItemColumnShown(hasItems)
                local margin = layout.GetMargins().quest
                _DrawSummary(line, {GREEN}, margin, {"|cFF00FF00[33] Reclaimers' Business in Desolace|r"})

                -- At a title margin of 24 the selected layout starts the level at 25 and the divider at 0.
                assert.are.equal(margin + 1, _LastCall(line.bar.words[1].SetPoint)[4])
                assert.are.equal(margin - 24, _LastCall(line.bar.dividerLeft[1].SetPoint)[4])
            end
        end)

        it("does not include the font's end padding in every stroke", function()
            local line = _Line()
            appearance.offset = 17
            -- The font reserves one extra unit at the end of each measured string.
            ---@param self table
            line.label.GetUnboundedStringWidth = function(self) return 5 * #self.text + 1 end
            _DrawSummary(line, {GREEN}, 24, {"[33] Desolace"})

            local level, name = line.bar.words[1], line.bar.words[2]
            assert.are.equal(20, _LastCall(level.SetSize)[1])
            assert.are.equal(49, _LastCall(name.SetPoint)[4])
            assert.are.equal(41, _LastCall(name.SetSize)[1])
        end)

        it("rounds each word boundary relative to the title so earlier rounding cannot move later words", function()
            local line = _Line()
            line.GetEffectiveScale = function() return 0.625 end
            _DrawSummary(line, {GREEN}, 24, {"|cFF00FF00[33] Reclaimers' Business in Desolace|r"})

            -- At 6.25 pixels per character the word 'in' starts at character 26, or 162.5 pixels.
            local expected = {{0, 25}, {31, 100}, {106, 156}, {163, 175}, {181, 231}}
            local first = _LastCall(line.bar.words[1].SetPoint)[4]
            assert.are.equal(#expected, line.bar.count)
            for i, bounds in ipairs(expected) do
                local mark = line.bar.words[i]
                local x = _LastCall(mark.SetPoint)[4] - first
                assert.is_near(bounds[1], x * 1.25, 1e-6)
                assert.is_near(bounds[2], (x + _LastCall(mark.SetSize)[1]) * 1.25, 1e-6)
            end
        end)

        it("sizes the divider and the compact strokes independently on the same clickable line", function()
            local line = _Line()
            local titles = {"Short", "|cFFFFFF00Two words|r"}
            local function _MeasureRow()
                local width = _DrawSummary(line, {YELLOW, GREEN}, 20, titles)
                local first, last = line.bar.words[2], line.bar.words[3]
                local span = _LastCall(last.SetPoint)[4] + _LastCall(last.SetSize)[1] - _LastCall(first.SetPoint)[4]
                return {width, span, _LastCall(line.bar.dividerLeft[1].SetWidth)[1]}
            end

            -- Nine characters at five units each. The divider has 200 units available after the title margin.
            assert.are.same({45, 45, 140}, _MeasureRow())
            appearance.length = 0.7
            assert.are.same({45, 31.5, 140}, _MeasureRow())
            appearance.dividerLength = 0.5
            assert.are.same({45, 31.5, 100}, _MeasureRow())
            assert.spy(line.SetWidth).was.called_with(match._, 250)
        end)

        it("keeps the expanded minus centered when a later quest widens the tracker", function()
            local line = _Line()
            local originalStyle = Questie.db.profile.trackerDistantQuestStyle
            Questie.db.profile.trackerDistantQuestStyle = "rows"
            appearance.headerOffset = 6
            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, 20)
            Questie.db.profile.trackerDistantQuestStyle = originalStyle
            TrackerBar.SetWidth(line, 220)
            local left, right = line.bar.dividerLeft[1], line.bar.dividerRight[1]
            -- The minus and its two gaps take 16 of the 140 units.
            assert.are.same({62}, _LastCall(left.SetWidth))
            assert.are.same({62}, _LastCall(right.SetWidth))
            TrackerBar.SetWidth(line, 320)
            assert.are.same({97}, _LastCall(left.SetWidth))
            assert.are.same({97}, _LastCall(right.SetWidth))
            -- Setting 6 shifts the header 11 units left of the title at 20.
            assert.spy(left.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOPLEFT", 9, -1)
            assert.spy(line.bar.minus.SetPoint).was.called_with(match._, "LEFT", match.is_ref(left), "TOPRIGHT", 4, -2)

            appearance.dividerPosition = "none"
            _DrawSummary(line, {YELLOW}, 20, {"Short"})
            assert.spy(left.SetWidth).was.called(2)
            assert.spy(right.SetWidth).was.called(2)
        end)

        it("keeps word bars aligned with the titles when moving the divider and reuses the line for dots", function()
            local line = _Line()
            local settings = appearance
            settings.offset, settings.headerOffset = 17, 17
            local titles = {"|cFFFFFF00Two words|r", "Four"}
            local _, height = _DrawSummary(line, {YELLOW, GREEN}, 24, titles)
            assert.are.equal(32, height)
            assert.are.equal(0, #line.bar.dots)
            local words = line.bar.words
            assert.are.equal(3, #words)
            assert.are.equal(24, _LastCall(words[1].SetPoint)[4])
            assert.spy(line.bar.dividerLeft[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOPLEFT", 24, -1)
            assert.are.equal(44, _LastCall(words[2].SetPoint)[4])
            assert.are.equal(10, _LastCall(words[1].SetPoint)[5] - _LastCall(words[3].SetPoint)[5])
            assert.are.same({0.25, 0.75, 0.25, 1}, _LastCall(words[3].SetVertexColor))
            assert.are.same({appearance.alpha}, _LastCall(words[3].SetAlpha))

            settings.headerOffset = 6
            settings.dividerLength = 0.4
            settings.dividerPosition = "below"
            _DrawSummary(line, {YELLOW}, 24, {"Two"})
            assert.are.equal(24, _LastCall(words[1].SetPoint)[4])
            assert.is_false(words[2].isShown)
            assert.spy(line.bar.dividerLeft[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "BOTTOMLEFT", 13, 6)

            settings.barOffset = -15
            _DrawSummary(line, {YELLOW}, 24)
            assert.is_false(words[1].isShown)
            assert.are.same({196}, _LastCall(line.bar.dividerLeft[1].SetWidth))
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
            assert.is_near(5, _LastCall(line.bar.minus.SetPoint)[4] * scale, 1e-6)
            assert.is_near(13, _LastCall(line.bar.headerShadow.SetHeight)[1] * scale, 1e-6)
        end)

        it("keeps the top divider on the same pixel in both summaries and the expanded group", function()
            -- Forever at 1440p and UI scale 0.64 gives 1.2 pixels per unit.
            _G.GetPhysicalScreenSize = function() return 2560, 1440 end
            local line = _Line()
            line.GetEffectiveScale = function() return 0.64 end
            local scale = 1.2
            local function _CheckDivider()
                local point = _LastCall(line.bar.dividerLeft[1].SetPoint)
                assert.are.equal("TOPLEFT", point[1])
                assert.are.equal("TOPLEFT", point[3])
                assert.is_near(-2, point[5] * scale, 1e-6)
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
            local dividerTop = _LastCall(line.bar.dividerLeft[1].SetPoint)[5]
            assert.is_near(-4, (dividerTop + _LastCall(line.bar.minus.SetPoint)[5]) * scale, 1e-6)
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
                TrackerBar.SetWidth(line, 240)
                -- The top control includes the gap to the title. The bottom one keeps the normal 10 + 2 + 2 height.
                assert.are.equal(position == "above" and 12 or 14, height)

                -- The 216-unit divider starts at 24 - 27 and has two 100-unit halves around the 16-unit gap.
                local bar = line.bar
                local anchor = position == "above" and "TOPLEFT" or "LEFT"
                local y = position == "above" and -1 or 2
                assert.spy(bar.dividerLeft[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), anchor, -3, y)
                assert.spy(bar.minus.SetPoint).was.called_with(match._, "LEFT", match.is_ref(bar.dividerLeft[1]), "TOPRIGHT", 4, -2)
                assert.spy(bar.dividerRight[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(bar.minus), "RIGHT", 4, 2)
                assert.are.same({100}, _LastCall(bar.dividerLeft[1].SetWidth))
                assert.are.same({100}, _LastCall(bar.dividerRight[1].SetWidth))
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
        it("fades the entire header independently of the rows and dots on a reused line", function()
            local line = _Line()
            appearance.headerAlpha, appearance.alpha = 0.4, 0.75
            _DrawSummary(line, {YELLOW}, 20, {"Quest"})
            local bar = line.bar
            for _, row in ipairs(bar.dividerLeft) do
                assert.are.same({0.4}, _LastCall(row.SetAlpha))
            end
            assert.are.same({0.4}, _LastCall(bar.headerShadow.SetAlpha))
            assert.are.same({0.75}, _LastCall(bar.words[1].SetAlpha))

            appearance.headerAlpha = 0.6
            _DrawSummary(line, {GREEN}, 20)
            assert.are.same({0.6}, _LastCall(bar.dividerLeft[1].SetAlpha))
            assert.are.same({0.6}, _LastCall(bar.headerShadow.SetAlpha))
            assert.spy(bar.dots[1].SetAlpha).was.not_called()
        end)

        it("brightens both halves, shadow and minus on hover and restores the chosen opacity on leave", function()
            local line = _Line()
            appearance.headerAlpha = 0.35
            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "below"}, 20)
            local bar = line.bar
            ---@param alpha number
            local function _CheckHeader(alpha)
                for i = 1, 4 do
                    assert.are.same({alpha}, _LastCall(bar.dividerLeft[i].SetAlpha))
                    assert.are.same({alpha}, _LastCall(bar.dividerRight[i].SetAlpha))
                end
                assert.are.same({alpha}, _LastCall(bar.headerShadow.SetAlpha))
                assert.are.same({alpha}, _LastCall(bar.minus.SetAlpha))
                assert.are.same({alpha}, _LastCall(bar.minusOutline.SetAlpha))
            end

            _CheckHeader(0.35)
            TrackerBar.SetHovered(line, true)
            _CheckHeader(1)
            TrackerBar.SetHovered(line, false)
            _CheckHeader(0.35)
        end)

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
