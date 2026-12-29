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
    local viewport = {GetRect = function() return 0, 0, 300, 300 end}
    local YELLOW, GREEN, GREY = {r = 1, g = 1, b = 0}, {r = 0.25, g = 0.75, b = 0.25}, {r = 0.5, g = 0.5, b = 0.5}

    local function _Texture()
        local texture = {}
        for _, name in ipairs({"SetTexture", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetHeight", "SetSize", "ClearAllPoints", "SetPoint",
            "SetWidth", "SetVertexColor", "SetColorTexture", "SetAlpha", "SetTexCoord"}) do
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
            GetCenter = function() return 100, 100 end,
            GetTop = function() return 200 end,
            SetWidth = spy.new(function() end),
        }
        ---@param _self table
        ---@param _name string?
        ---@param layer string
        line.CreateTexture = function(_self, _name, layer)
            local texture = _Texture()
            texture.layer = layer
            return texture
        end
        line.CreateFontString = function()
            local font = _Texture()
            font.SetFont = spy.new(function() end)
            font.SetTextColor = spy.new(function() end)
            font.SetText = line.label.SetText
            font.GetUnboundedStringWidth = line.label.GetUnboundedStringWidth
            return font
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
    local function _DividerRight(line)
        local rule = line.bar.divider[1]
        return _LastCall(rule.SetPoint)[4] + _LastCall(rule.SetWidth)[1]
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
        dofile("Modules/Tracker/Relevance/Summary/BarAppearance.lua")
        ---@type BarAppearance
        local settings = QuestieLoader:ImportModule("BarAppearance")
        appearance = {}
        for key, value in pairs(settings.Get()) do
            appearance[key] = value
        end
        appearance.barOffset = 0
        settings.Get = function() return appearance end
        Questie.db.profile.trackerFontSizeQuest = 10
        Questie.db.profile.trackerQuestPadding = 2

        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/Relevance/Summary/TrackerBar.lua")
        TrackerBar = QuestieLoader:ImportModule("TrackerBar")
    end)

    after_each(function()
        _G.GetPhysicalScreenSize = originalGetPhysicalScreenSize
    end)

    ---@param quest number Left margin of the quest title in UI units.
    ---@return TrackerMargins
    local function _Margins(quest)
        local margins = QuestieLoader:ImportModule("TrackerLayout").GetMargins()
        margins.quest = quest
        return margins
    end

    ---@param line TrackerLineFrame
    ---@param colors TrackerBarColor[]
    ---@param margin number
    ---@param names? string[]
    ---@return number minimumWidth
    ---@return number height
    local function _DrawSummary(line, colors, margin, names)
        local ids = {}
        for i = 1, #colors do ids[i] = i end
        local width, height = TrackerBar.Draw(line, {
            kind = names and "rows" or "dots", key = "Ironforge", questIds = ids, dividerPosition = appearance.dividerPosition,
            questColors = colors, questNames = names,
        }, _Margins(margin))
        TrackerBar.SetWidth(line, 220)
        TrackerBar.AlignDots(line, viewport)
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
        TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, _Margins(20))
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

    it("switches the same control between plus and minus and releases the displayed quest IDs on reuse", function()
        local line = _Line()
        local ids = {123, 456}
        TrackerBar.Draw(line, {kind = "dots", questIds = ids, questColors = _Colors(2), dividerPosition = "above"}, _Margins(20))
        local toggle = line.bar.toggle
        assert.are.same({"Interface\\Buttons\\UI-PlusButton-Up"}, _LastCall(toggle.SetTexture))
        assert.is_true(ids == line.bar.questIds)
        local point = _LastCall(toggle.SetPoint)
        TrackerBar.Draw(line, {kind = "expanded", questIds = ids, dividerPosition = "above"}, _Margins(20))
        assert.are.equal(0, #_ShownDots(line))
        assert.are.equal("", line.label.text)
        assert.is_true(toggle == line.bar.toggle)
        assert.are.same({"Interface\\Buttons\\UI-MinusButton-Up"}, _LastCall(toggle.SetTexture))
        assert.are.equal(point[4], _LastCall(toggle.SetPoint)[4])
        assert.are.equal(point[5], _LastCall(toggle.SetPoint)[5])

        _DrawSummary(line, _Colors(2), 20)
        assert.are.same({"Interface\\Buttons\\UI-PlusButton-Up"}, _LastCall(toggle.SetTexture))
        assert.are.same({1, 2}, line.bar.questIds)
        TrackerBar.Hide(line)
        assert.is_false(toggle.isShown)
        assert.is_nil(line.bar.questIds)
    end)

    it("labels the whole group even when only some dots or rows fit", function()
        local line = _Line()
        _DrawSummary(line, _Colors(10), 24)
        local caption = line.bar.caption
        assert.are.equal("10 more", caption.text)
        assert.are.equal("|cFFD9D9D9+5|r", line.label.text)
        _DrawSummary(line, _Colors(3), 24, {"First title"})
        assert.are.equal("3 more", caption.text)
        assert.are.equal("|cFFD9D9D9+2|r", line.label.text)
        TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, _Margins(24))
        assert.are.equal("Show fewer", caption.text)
        appearance.dividerPosition = "none"
        _DrawSummary(line, _Colors(1), 24)
        assert.is_false(caption.isShown)
    end)

    it("keeps the collapsed summary visible when its divider is hidden", function()
        local line = _Line()
        _DrawSummary(line, _Colors(2), 20)
        appearance.dividerPosition = "none"
        _DrawSummary(line, _Colors(2), 20)
        for _, row in ipairs(line.bar.divider) do assert.is_false(row.isShown) end
        assert.is_false(line.bar.headerShadow.isShown)
        assert.are.equal(2, #_ShownDots(line))
        _DrawSummary(line, _Colors(1), 20, {"Quest"})
        assert.is_true(line.bar.words[1].isShown)
        for _, row in ipairs(line.bar.divider) do assert.is_false(row.isShown) end
    end)

    describe("header background", function()
        it("remeasures the rows with the current quest title font, independently of the overflow label", function()
            local line = _Line()
            ---@type TrackerLayout
            local layout = QuestieLoader:ImportModule("TrackerLayout")
            layout.GetQuestTitleFont = function() return "quest font", 10, "OUTLINE" end
            _DrawSummary(line, {YELLOW}, 24, {"Two words"})
            assert.are.same({"quest font", 10, "OUTLINE"}, _LastCall(line.bar.measure.SetFont))

            layout.GetQuestTitleFont = function() return "other font", 14, "" end
            _DrawSummary(line, {YELLOW}, 24, {"Two words"})
            assert.are.same({"other font", 14, ""}, _LastCall(line.bar.measure.SetFont))
        end)

        it("moves the first dot and the overflow count with the divider", function()
            local line = _Line()
            appearance.barOffset = -12
            _DrawSummary(line, _Colors(10), 20)

            -- From x = 8, the button needs 13 units and "10 more" takes 35, with a 6-unit gap either side of the text.
            assert.are.equal(68, _LastCall(line.bar.divider[1].SetPoint)[4])
            assert.are.equal(208, _DividerRight(line))
            -- The three-dot reference starts at 10 - 12 - 13.5. Five dots take 47 units, then a gap of 4.
            assert.are.equal(-15.5, _LastCall(line.bar.dots[1].SetPoint)[4])
            assert.are.equal(35.5, _LastCall(line.label.SetPoint)[4])
        end)

        it("keeps the default row and header positions relative to the title when the quest item column changes", function()
            ---@type TrackerLayout
            local layout = QuestieLoader:ImportModule("TrackerLayout")
            local line = _Line()
            line.GetEffectiveScale = function() return 0.6 end
            for _, hasItems in ipairs({true, false}) do
                layout.SetItemColumnShown(hasItems)
                local margin = layout.GetMargins().quest
                _DrawSummary(line, {GREEN}, margin, {"|cFF00FF00[33] Reclaimers' Business in Desolace|r"})

                -- At a title margin of 24 the selected layout starts the level at 25 and the divider at 0.
                assert.are.equal(margin + 1, _LastCall(line.bar.words[1].SetPoint)[4])
                assert.is_near(margin - 24 + 0.7 * (220 - margin), _DividerRight(line), 1e-6)
                local toggle = line.bar.toggle
                local margins = layout.GetMargins()
                local center = _LastCall(toggle.SetPoint)
                assert.are.equal(margins.expandQuestRight - margins.buttonSize / 2, center[4])
                assert.is_true(-center[5] >= _LastCall(toggle.SetSize)[2] / 2)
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
                return {width, span, _DividerRight(line)}
            end

            -- The 20-unit margin and 45-unit title determine the width even when the strokes shorten.
            assert.are.same({65, 45, 136}, _MeasureRow())
            appearance.length = 0.7
            assert.are.same({65, 31.5, 136}, _MeasureRow())
            appearance.dividerLength = 0.5
            assert.are.same({65, 31.5, 96}, _MeasureRow())
            assert.spy(line.SetWidth).was.called_with(match._, 250)
        end)

        it("keeps the expanded button at the left when a later quest widens the tracker", function()
            local line = _Line()
            local originalStyle = Questie.db.profile.trackerDistantQuestStyle
            Questie.db.profile.trackerDistantQuestStyle = "rows"
            appearance.headerOffset = 6
            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, _Margins(20))
            Questie.db.profile.trackerDistantQuestStyle = originalStyle
            local divider = line.bar.divider[1]
            TrackerBar.SetWidth(line, 220)
            assert.are.equal(9 + 140, _DividerRight(line))
            TrackerBar.SetWidth(line, 320)
            assert.are.equal(9 + 210, _DividerRight(line))
            assert.spy(divider.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOPLEFT", 84, -4.5)
            assert.spy(line.bar.toggle.SetPoint).was.called(1)

            appearance.dividerPosition = "none"
            _DrawSummary(line, {YELLOW}, 20, {"Short"})
            assert.spy(divider.SetWidth).was.called(2)
            assert.is_false(line.bar.toggle.isShown)
        end)

        it("keeps word bars aligned with the titles when moving the divider and reuses the line for dots", function()
            local line = _Line()
            local settings = appearance
            settings.offset, settings.headerOffset = 17, 17
            local titles = {"|cFFFFFF00Two words|r", "Four"}
            local _, height = _DrawSummary(line, {YELLOW, GREEN}, 24, titles)
            assert.are.equal(35.5, height)
            assert.are.equal(0, #line.bar.dots)
            local words = line.bar.words
            assert.are.equal(3, #words)
            assert.are.equal(24, _LastCall(words[1].SetPoint)[4])
            assert.spy(line.bar.divider[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOPLEFT", 79, -4.5)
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
            assert.spy(line.bar.divider[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "BOTTOMLEFT", 68, 8.5)

            settings.barOffset = -15
            _DrawSummary(line, {YELLOW}, 24)
            assert.is_false(words[1].isShown)
            assert.are.equal(9 + 196, _DividerRight(line))
            assert.are.equal(-16.5, _LastCall(line.bar.dots[1].SetPoint)[4])
        end)

        it("keeps the overflow count above the bottom divider when the rows are capped", function()
            local line = _Line()
            local settings = appearance
            settings.dividerPosition = "below"
            local _, height = _DrawSummary(line, _Colors(12), 24, {"one", "two"})
            -- The 10-unit count ends at 32. The divider and button need 13 units below it.
            assert.are.equal(45, height)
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
            -- The stroke ends 9 units down, leaving 13 units for the divider and button.
            assert.are.equal(22, height)
        end)

        it("moves the shadow with the divider and spaces horizontal dots independently of the rows", function()
            local line = _Line()
            local settings = appearance
            settings.dotSpacing = 6
            settings.dividerPosition = "below"
            assert.are.equal(24 + 60 + 20, _DrawSummary(line, _Colors(2), 24))
            local bar = line.bar
            assert.spy(bar.headerShadow.SetPoint).was.called_with(match._, "BOTTOMLEFT", match.is_ref(bar.divider[1]), "TOPLEFT")
            assert.spy(bar.headerShadow.SetTexture).was.called_with(match._, SHADOW_TEXTURE)
            assert.are.same({0, 1, 1, 0}, _LastCall(bar.headerShadow.SetTexCoord))
            settings.dividerPosition = "above"
            _DrawSummary(line, _Colors(2), 24)
            assert.spy(bar.headerShadow.SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(bar.divider[4]), "BOTTOMLEFT")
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
            _CheckRows(line.bar.divider, 0, 1, {0.125, 0.375, 0.625, 0.875})

            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "below"}, _Margins(20))
            _CheckRows(line.bar.divider, 0, 1, {0.875, 0.625, 0.375, 0.125})
            assert.is_near(13, _LastCall(line.bar.headerShadow.SetHeight)[1] * scale, 1e-6)
        end)

        it("raises the horizontal divider and dots three pixels without moving the button or resizing the row", function()
            -- Forever at 1440p and UI scale 0.64 gives 1.2 pixels per unit.
            _G.GetPhysicalScreenSize = function() return 2560, 1440 end
            local line = _Line()
            line.GetEffectiveScale = function() return 0.64 end
            local scale = 1.2
            ---@param expectedTop number
            local function _CheckDivider(expectedTop)
                local point = _LastCall(line.bar.divider[1].SetPoint)
                assert.are.equal("TOPLEFT", point[1])
                assert.are.equal("TOPLEFT", point[3])
                assert.is_near(expectedTop, point[5] * scale, 1e-6)
                assert.is_near(-8, _LastCall(line.bar.toggle.SetPoint)[5] * scale, 1e-6)
                for _, row in ipairs(line.bar.divider) do
                    assert.is_near(1, _LastCall(row.SetHeight)[1] * scale, 1e-6)
                end
            end

            _DrawSummary(line, {YELLOW}, 24, {"First"})
            _CheckDivider(-6)
            -- The first stroke starts 9 pixels after the divider's lower edge, at pixel 19.
            assert.is_near(-19, _LastCall(line.bar.words[1].SetPoint)[5] * scale, 1e-6)
            local _, closedHeight = _DrawSummary(line, _Colors(8), 24)
            _CheckDivider(-3)
            -- The count moves from pixel 8 to 5. The 8-pixel dots center in its 12-pixel row.
            assert.is_near(-5, _LastCall(line.label.SetPoint)[5] * scale, 1e-6)
            assert.is_near(-7, _LastCall(line.bar.dots[1].SetPoint)[5] * scale, 1e-6)
            assert.is_near(20 / scale + Questie.db.profile.trackerQuestPadding, closedHeight, 1e-6)

            local originalStyle = Questie.db.profile.trackerDistantQuestStyle
            Questie.db.profile.trackerDistantQuestStyle = "dots"
            local _, height = TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, _Margins(24))
            Questie.db.profile.trackerDistantQuestStyle = originalStyle
            _CheckDivider(-3)
            assert.is_near(18, height * scale, 1e-6)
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
            -- A zero gap still clears the 13-unit button. Larger gaps start at the gold divider's lower edge at 8.5.
            assert.are.equal(-13, _Positions("above", 0)[1])
            local initial = _Positions("above", 5)
            assert.are.equal(-13.5, initial[1])
            assert.are.same({-17.5, -27.5, initial[3] - 4, initial[4] + 4}, _Positions("above", 9))
            assert.are.same(_Positions("below", 0), _Positions("below", 4))
            assert.are.same(_Positions("none", 0), _Positions("none", 4))
        end)

        it("should draw each of the 4 rows of the line as a whole number of pixels, and fill the rest of the bar with the shadow", function()
            local line = _Line()

            _DrawSummary(line, {YELLOW}, 20)

            -- 2 pixels per row are 8 pixels, 4 units; the label 10 + 4 - 4
            for _, row in ipairs(line.bar.divider) do assert.are.same({1}, _LastCall(row.SetHeight)) end
            assert.spy(line.bar.headerShadow.SetHeight).was.called_with(match._, 10)
        end)

        it("should draw each row of the line as at least one pixel on a screen with fewer pixels", function()
            local line = _Line()
            -- 0.8 screen pixels per UI unit
            line.GetEffectiveScale = function() return 0.4 end

            _DrawSummary(line, {YELLOW}, 20)

            -- Four pixels take five units. The remaining nine units round to seven screen pixels.
            for _, row in ipairs(line.bar.divider) do assert.are.same({1.25}, _LastCall(row.SetHeight)) end
            assert.spy(line.bar.headerShadow.SetHeight).was.called_with(match._, 8.75)
        end)
    end)

    describe("dots", function()
        -- A 180-unit tracker leaves 150 for the line. The French count adds 15 units to the English caption.
        ---@return TrackerLineFrame line Its center follows the width set by the tracker.
        ---@return number margin Left edge of the quest title in UI units.
        local function _NarrowLine()
            ---@type TrackerLayout
            local layout = QuestieLoader:ImportModule("TrackerLayout")
            layout.Initialize({}, function() end, function() end, function() return true end, function() return false end)
            layout.SetItemColumnShown(false)
            appearance.barOffset = QuestieLoader:ImportModule("BarAppearance").DEFAULTS.barOffset
            dofile("Localization/Translations/TrackerUI.lua")
            QuestieLoader:ImportModule("l10n"):SetUILocale("frFR")
            local line = _Line()
            line.GetCenter = function() return _LastCall(line.SetWidth)[1] / 2, 0 end
            return line, layout.GetMargins().quest
        end

        it("starts short and long dot rows in the same column clear of the translated caption", function()
            local line, margin = _NarrowLine()
            local first
            for _, total in ipairs({1, 3, 12}) do
                _DrawSummary(line, _Colors(total), margin)
                TrackerBar.SetWidth(line, 150)
                TrackerBar.AlignDots(line, viewport)
                local bar = line.bar
                local x = 75 + _LastCall(bar.dots[1].SetPoint)[4]
                -- With a focus button and no quest item the caption begins at 34.
                assert.is_true(x >= 34 + bar.caption:GetUnboundedStringWidth() + 6)
                if first then assert.are.equal(first, x) end
                first = x
                assert.are.equal(total .. " de plus", bar.caption.text)
            end
        end)

        it("refits dots, overflow and hover text on resize without redrawing the group", function()
            local line, margin = _NarrowLine()
            _DrawSummary(line, _Colors(12), margin)
            TrackerBar.SetHovered(line, true)
            ---@param width number
            local function _Resize(width)
                TrackerBar.SetWidth(line, width)
                TrackerBar.AlignDots(line, viewport)
                assert.are.equal(line.bar.count, #_ShownDots(line))
            end

            -- The fixed start is x = 90. Two dots and '+10' need 17 + 4 + 15 units.
            _Resize(128)
            assert.are.equal(2, line.bar.count)
            assert.are.equal("|cFFFFD100+10|r", line.label.text)
            assert.is_true(64 + _LastCall(line.label.SetPoint)[4] + line.label:GetUnboundedStringWidth() <= 128)

            _Resize(124)
            assert.are.equal(1, line.bar.count)
            assert.are.equal("|cFFFFD100+11|r", line.label.text)

            _Resize(100)
            assert.are.equal("12 de plus", line.bar.caption.text)
            assert.are.equal(0, line.bar.count)
            TrackerBar.SetHovered(line, false)
            assert.are.equal("", line.label.text)

            _Resize(65)
            assert.are.equal("12", line.bar.caption.text)
            assert.is_false(line.bar.divider[1].isShown)
            assert.is_false(line.bar.headerShadow.isShown)
            _Resize(260)
            assert.are.equal("12 de plus", line.bar.caption.text)
            assert.is_true(line.bar.divider[1].isShown)
            assert.is_true(line.bar.headerShadow.isShown)
            assert.are.equal(5, line.bar.count)
            assert.are.equal("|cFFD9D9D9+7|r", line.label.text)
            assert.are.equal(12, #line.bar.questIds)
        end)

        it("keeps the total when a headerless row loses its last dot and restores the dots on widening", function()
            local line = _Line()
            appearance.dividerPosition = "none"
            _DrawSummary(line, _Colors(12), 20)
            TrackerBar.SetHovered(line, true)

            -- The first dot needs 7 units, a 4-unit gap and 15 for +11.
            TrackerBar.SetWidth(line, 22)
            assert.are.equal(0, #_ShownDots(line))
            assert.are.equal("|cFFFFD100+12|r", line.label.text)
            assert.is_false(line.bar.caption.isShown)

            TrackerBar.SetWidth(line, 220)
            assert.are.equal(5, #_ShownDots(line))
            assert.are.equal("|cFFFFD100+7|r", line.label.text)
        end)

        it("fits the count in the objective font after reusing a word row", function()
            local line, margin = _NarrowLine()
            local textWidth = line.label.GetUnboundedStringWidth
            ---@param self table
            line.label.GetUnboundedStringWidth = function(self)
                local font = self == line.label and self:GetFont() or _LastCall(self.SetFont)[1]
                return textWidth(self) * (font == "objective" and 7 / 5 or 1)
            end
            _DrawSummary(line, _Colors(1), margin, {"Two words"})
            line.label.GetFont = function() return "objective", 14, "" end

            -- From x = 90, two dots plus a gap and +10 need 17 + 4 + 21 units in the new font.
            _DrawSummary(line, _Colors(12), margin)
            TrackerBar.SetWidth(line, 131)
            assert.are.equal(1, #_ShownDots(line))
            assert.are.equal("+11", line.bar.text)
            TrackerBar.SetWidth(line, 132)
            assert.are.equal(2, #_ShownDots(line))
            assert.are.equal("+10", line.bar.text)
        end)

        it("requests enough width to draw all the configured dots when the offset pushes them right", function()
            local line = _Line()
            appearance.barOffset, appearance.dotSpacing, appearance.maxDots = 20, 12, 8
            local minimumWidth = _DrawSummary(line, _Colors(12), 24)
            TrackerBar.SetWidth(line, minimumWidth)
            TrackerBar.AlignDots(line, viewport)
            assert.are.equal(8, line.bar.count)
            assert.are.equal("+4", line.bar.text)
        end)

        it("keeps the collapse control available when the expanded caption cannot fit", function()
            local line, margin = _NarrowLine()
            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "above"}, _Margins(margin))
            TrackerBar.SetWidth(line, 55)
            assert.is_true(line.bar.toggle.isShown)
            assert.is_false(line.bar.caption.isShown)
            TrackerBar.SetWidth(line, 210)
            assert.is_true(line.bar.caption.isShown)
            assert.are.equal("Voir moins", line.bar.caption.text)
        end)

        it("leaves room for the bottom divider below the dots and overflow count", function()
            appearance.dividerPosition = "below"
            local line = _Line()
            local _, height = _DrawSummary(line, _Colors(7), 20)
            -- Eight screen pixels are four UI units at this scale.
            assert.are.equal(10 + 13 - 4, height)
            assert.are.equal("|cFFD9D9D9+2|r", line.label.text)
        end)

        it("keeps the raised divider inside the row at small UI scales", function()
            local line = _Line()
            line.GetEffectiveScale = function() return 0.25 end
            _DrawSummary(line, _Colors(8), 20)
            -- Four pixels above the button center leave two for the top half of the divider and two for the lift.
            assert.are.equal(0, _LastCall(line.bar.divider[1].SetPoint)[5])
            assert.are.equal(-4, _LastCall(line.label.SetPoint)[5])
        end)

        it("keeps the count at the raised divider center when the button is less than 16 pixels tall", function()
            local line = _Line()
            line.GetEffectiveScale = function() return 0.5 end
            _DrawSummary(line, _Colors(8), 20)
            assert.are.equal(-7, _LastCall(line.bar.toggle.SetPoint)[5])
            assert.are.equal(-4, _LastCall(line.label.SetPoint)[5])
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

            -- Three screen pixels lift the dots and count by 1.5 units without moving the next group.
            local width = 20 + 60 + 61
            assert.are.same({-9, -7.5, width, 21}, _Positions("above", 0))
            assert.are.same({-14.5, -13, width, 26.5}, _Positions("above", 5.5))
            assert.are.same({-1.5, 0, width, 19}, _Positions("below", 5.5))
            assert.are.same({-1.5, 0, width, 14}, _Positions("none", 5.5))
        end)

        it("tints the dots in quest order without letting the client snap their edges independently", function()
            local line = _Line()

            _DrawSummary(line, {YELLOW, GREEN, GREY}, 20)

            local dots = _ShownDots(line)
            assert.are.equal(3, #dots)
            for i, color in ipairs({YELLOW, GREEN, GREY}) do
                assert.spy(dots[i].SetTexture).was.called_with(match._, DOT_TEXTURE, "CLAMP", "CLAMP", "LINEAR")
                assert.spy(dots[i].SetSnapToPixelGrid).was.called_with(match._, false)
                assert.spy(dots[i].SetTexelSnappingBias).was.called_with(match._, 0)
                assert.are.same({color.r, color.g, color.b, 1}, _LastCall(dots[i].SetVertexColor))
            end
            assert.are.equal("", line.label.text)
        end)

        it("should draw dots of 7 units with gaps of 3 in the middle of the room the quest titles take", function()
            local line = _Line()

            local minimumWidth = _DrawSummary(line, {YELLOW, GREEN, GREY}, 20)

            -- 3 dots and 2 gaps are 27 units, centered 10 units right of the line's middle; the label 10 high
            assert.are.equal(20 + 60 + 27, minimumWidth)
            for i, left in ipairs({-3.5, 6.5, 16.5}) do
                assert.spy(line.bar.dots[i].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), "TOP", left, -9)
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

        it("keeps whole dot diameters and gaps on a scroll before a display change redraws the tracker", function()
            local line = _Line()
            line.GetEffectiveScale = function() return 0.5 end
            _DrawSummary(line, _Colors(3), 20)
            ---@param scale number
            ---@param diameter number
            ---@param gap number
            local function _CheckPixels(scale, diameter, gap)
                TrackerBar.AlignDots(line, viewport)
                local dots = line.bar.dots
                local size = _LastCall(dots[1].SetSize)
                local stride = _LastCall(dots[2].SetPoint)[4] - _LastCall(dots[1].SetPoint)[4]
                assert.is_near(diameter, size[1] * scale, 1e-6)
                assert.is_near(diameter, size[2] * scale, 1e-6)
                assert.is_near(gap, (stride - size[1]) * scale, 1e-6)
            end
            _CheckPixels(1, 7, 3)
            line.GetEffectiveScale = function() return 0.6 end
            _CheckPixels(1.2, 8, 4)
            _G.GetPhysicalScreenSize = function() return 1920, 1280 end
            _CheckPixels(1, 7, 3)
        end)

        it("rounds the screen position after resizing or scrolling without accumulating corrections", function()
            local line = _Line()
            local scale, center, top = 1.2, 120.3, 562.8
            line.GetEffectiveScale = function() return 0.6 end
            line.GetCenter = function() return center / scale, 0 end
            line.GetTop = function() return top / scale end
            appearance.barOffset = -27
            _DrawSummary(line, _Colors(3), 24)

            -- Three 8-pixel dots with two 4-pixel gaps start 34 pixels left of center and 7 below the top.
            ---@param x number
            ---@param y number
            local function _CheckOrigin(x, y)
                local point = _LastCall(line.bar.dots[1].SetPoint)
                assert.is_near(x, center + point[4] * scale, 1e-6)
                assert.is_near(y, top + point[5] * scale, 1e-6)
            end
            _CheckOrigin(86, 556)
            center = 120.7
            TrackerBar.SetWidth(line, 220 + 0.8 / scale)
            TrackerBar.AlignDots(line, viewport)
            _CheckOrigin(87, 556)
            top = 562.4
            TrackerBar.AlignDots(line, viewport)
            _CheckOrigin(87, 555)
            top = 562.8
            TrackerBar.AlignDots(line, viewport)
            _CheckOrigin(87, 556)
        end)

        it("keeps all three dots square when the scroll frame rounds to a different size on each axis", function()
            local line = _Line()
            line.GetEffectiveScale = function() return 0.6 end
            line.GetCenter = function() return 2292 / 1.2 end
            line.GetTop = function() return 714.2 / 1.2 end
            appearance.barOffset = -27
            _DrawSummary(line, _Colors(3), 24)

            -- The live tracker spans pixels 2153 to 2443 horizontally, 267 to 942 vertically.
            local frame = {GetRect = function() return 2152.6 / 1.2, 267.4 / 1.2, 290.8 / 1.2, 674.8 / 1.2 end}
            TrackerBar.AlignDots(line, frame)
            for i, dot in ipairs(line.bar.dots) do
                local point, size = _LastCall(dot.SetPoint), _LastCall(dot.SetSize)
                local x = 2153 + (2292 + point[4] * 1.2 - 2152.6) * 290 / 290.8
                local y = 267 + (714.2 + point[5] * 1.2 - 267.4) * 675 / 674.8
                assert.is_near(2258 + (i - 1) * 12, x, 1e-6)
                assert.is_near(707, y, 1e-6)
                assert.is_near(8, size[1] * 1.2 * 290 / 290.8, 1e-6)
                assert.is_near(8, size[2] * 1.2 * 675 / 674.8, 1e-6)
            end
        end)

        it("keeps the first dot fixed as the row grows, overflows and shrinks again", function()
            local line = _Line()
            -- A centered trio spans 27 units around x = 10, placing its left edge at -3.5.
            for _, total in ipairs({1, 2, 3, 4, 5, 8, 15, 1}) do
                _DrawSummary(line, _Colors(total), 20)
                local dots = _ShownDots(line)
                assert.are.equal(math.min(total, 5), #dots)
                for i, dot in ipairs(dots) do
                    assert.are.equal(-3.5 + (i - 1) * 10, _LastCall(dot.SetPoint)[4])
                end
                if total > 5 then
                    assert.are.equal("+" .. (total - 5), line.bar.text)
                    assert.are.equal(47.5, _LastCall(line.label.SetPoint)[4])
                else
                    assert.are.equal("", line.label.text)
                end
            end
        end)

        it("keeps the first dot fixed when the visible limit changes", function()
            local line = _Line()
            appearance.maxDots = 8
            _DrawSummary(line, _Colors(10), 20)
            assert.are.equal(8, #_ShownDots(line))
            assert.are.equal(-3.5, _LastCall(line.bar.dots[1].SetPoint)[4])
            assert.are.equal("+2", line.bar.text)
            assert.are.equal(77.5, _LastCall(line.label.SetPoint)[4])
            appearance.maxDots = 1
            _DrawSummary(line, _Colors(10), 20)
            assert.are.equal(1, #_ShownDots(line))
            assert.are.equal(-3.5, _LastCall(line.bar.dots[1].SetPoint)[4])
            assert.are.equal(7.5, _LastCall(line.label.SetPoint)[4])
            assert.are.equal("+9", line.bar.text)
            assert.are.equal("10 more", line.bar.caption.text)
        end)

        for _, position in ipairs({"above", "below"}) do
            it("keeps the minus on the divider " .. position .. " the quests", function()
                local line = _Line()
                appearance.barOffset = -27
                local originalStyle = Questie.db.profile.trackerDistantQuestStyle
                Questie.db.profile.trackerDistantQuestStyle = "dots"
                local _, height = TrackerBar.Draw(line, {kind = "expanded", dividerPosition = position}, _Margins(24))
                Questie.db.profile.trackerDistantQuestStyle = originalStyle
                TrackerBar.SetWidth(line, 240)
                assert.are.equal(position == "above" and 15.5 or 14, height)

                local bar = line.bar
                local anchor = position == "above" and "TOPLEFT" or "LEFT"
                local y = position == "above" and -3 or 2
                assert.spy(bar.divider[1].SetPoint).was.called_with(match._, "TOPLEFT", match.is_ref(line), anchor, 80, y)
                assert.are.equal(-3 + 216, _DividerRight(line))
                assert.are.equal(position == "above" and -6.5 or 0, _LastCall(bar.toggle.SetPoint)[5])
                assert.is_true(bar.toggle.isShown)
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
            for _, row in ipairs(bar.divider) do
                assert.are.same({0.4}, _LastCall(row.SetAlpha))
            end
            assert.are.same({0.4}, _LastCall(bar.headerShadow.SetAlpha))
            assert.are.same({0.75}, _LastCall(bar.words[1].SetAlpha))

            appearance.headerAlpha = 0.6
            _DrawSummary(line, {GREEN}, 20)
            assert.are.same({0.6}, _LastCall(bar.divider[1].SetAlpha))
            assert.are.same({0.6}, _LastCall(bar.headerShadow.SetAlpha))
            assert.spy(bar.dots[1].SetAlpha).was.not_called()
        end)

        it("brightens the divider, shadow and minus on hover and restores the chosen opacity on leave", function()
            local line = _Line()
            appearance.headerAlpha = 0.35
            TrackerBar.Draw(line, {kind = "expanded", dividerPosition = "below"}, _Margins(20))
            local bar = line.bar
            ---@param alpha number
            local function _CheckHeader(alpha)
                for i = 1, 4 do
                    assert.are.same({alpha}, _LastCall(bar.divider[i].SetAlpha))
                end
                assert.are.same({alpha}, _LastCall(bar.headerShadow.SetAlpha))
                assert.are.same({alpha}, _LastCall(bar.toggle.SetAlpha))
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
            _DrawSummary(line, _Colors(6), 20)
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

    it("refits only active summaries when the final width changes without another draw", function()
        local a, b = _Line(), _Line()
        _DrawSummary(a, _Colors(12), 20)
        _DrawSummary(b, _Colors(3), 20)
        TrackerBar.Hide(b)

        TrackerBar.UpdateLayout(60, viewport)
        assert.are.equal(0, #_ShownDots(a))
        TrackerBar.UpdateLayout(260, viewport)
        assert.are.equal(5, #_ShownDots(a))
        assert.are.equal(0, #_ShownDots(b))
        assert.spy(b.SetWidth).was.called(1)
    end)

    describe("Hide", function()
        it("should hide the header background and every dot of a former bar", function()
            local line = _Line()
            _DrawSummary(line, _Colors(3), 20)

            TrackerBar.Hide(line)

            for _, row in ipairs(line.bar.divider) do assert.is_false(row.isShown) end
            assert.is_false(line.bar.headerShadow.isShown)
            assert.are.equal(0, #_ShownDots(line))
        end)

        it("should do nothing on a line that was never a bar", function()
            assert.has_no.errors(function() TrackerBar.Hide(_Line()) end)
        end)
    end)
end)
