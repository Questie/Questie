dofile("setupTests.lua")

describe("GamepadTrackerLayout", function()
    local Layout, pool, lines, env, originalColor, originalPixelUtil
    local quest = {}

    local function _Button(line, height)
        local button = env.CreateFrame("Button", nil, line)
        button:SetHeight(height)
        button:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 1)
        function button:GetPoint() return unpack(self.points[1]) end
        return button
    end

    local function _Line(mode, height)
        local line = env.CreateFrame("Button", nil, env.UIParent)
        line.mode, line.onClickMode, line.Quest = mode, "quest", quest
        line.label = line:CreateFontString()
        line.label:SetHeight(height)
        function line.label:GetUnboundedStringWidth() return 130 end
        local create = line.CreateTexture
        function line:CreateTexture(_, layer, _, sublevel)
            local texture = create(self)
            texture.layer, texture.sublevel = layer, sublevel or 0
            function texture:SetGradient(...) self.gradient = {...} end
            function texture:SetSnapToPixelGrid(snap) self.snap = snap end
            function texture:SetTexelSnappingBias(bias) self.bias = bias end
            return texture
        end
        line.expandQuest, line.questFocus, line.playButton = _Button(line, 13), _Button(line, 13), _Button(line, 15)
        return line
    end

    before_each(function()
        env = dofile("cli/testData/addonDialog/PopupUIHarness.lua").NewEnvironment()
        originalColor = _G.CreateColor
        originalPixelUtil = _G.PixelUtil
        _G.CreateColor = function(...) return {...} end
        _G.PixelUtil = {
            GetPixelToUIUnitFactor = function() return 768 / 1440 end,
            GetNearestPixelSize = function(size, scale, minimum)
                local pixelsPerUnit = scale * 1440 / 768
                return math.max(minimum, math.floor(size * pixelsPerUnit + 0.5)) / pixelsPerUnit
            end,
        }
        Questie.db.profile.trackerQuestPadding = 4
        QuestieLoader:ImportModule("TrackerLayout").GetMargins = function() return {quest = 24, itemButtonSize = 22} end
        lines = {_Line("zone", 12), _Line("quest", 10), _Line("objective", 10)}
        pool = {
            GetFirstLine = function() return lines[1] end,
            GetHighestIndex = function() return #lines end,
            GetLine = function(i) return lines[i] end,
        }
        dofile("Modules/Tracker/GamepadTrackerLayout.lua")
        Layout = QuestieLoader:ImportModule("GamepadTrackerLayout")
    end)

    after_each(function()
        _G.CreateColor, _G.PixelUtil = originalColor, originalPixelUtil
    end)

    it("keeps a reused rule a whole number of physical pixels high without snapping its edges again", function()
        -- At 1440p and scale 0.64 one UI unit spans 1.2 pixels. Forever drew
        -- that as one pixel in Arathi Highlands and two in Duskwood.
        lines[1].scale = 0.64
        Layout.Format(pool, 300)
        local rule = lines[1].headingRule
        assert.is_false(rule.snap)
        assert.are.equal(0, rule.bias)
        assert.is_near(1, rule:GetHeight() * 1.2, 1e-6)
        assert.is_near(-1, rule.points[1][5] * 1.2, 1e-6)

        lines[1].scale = 0.96
        Layout.Format(pool, 300)
        assert.are.equal(rule, lines[1].headingRule)
        assert.is_near(2, rule:GetHeight() * 1.8, 1e-6)
        assert.is_near(-1, rule.points[1][5] * 1.8, 1e-6)
    end)

    it("keeps the fading shadow one physical pixel down and right even when the rule is two pixels thick", function()
        lines[1].scale = 0.64
        Layout.Format(pool, 300)
        local rule, shadow = lines[1].headingRule, lines[1].headingShadow
        assert.is_not_nil(shadow)
        assert.are.equal(rule.layer, shadow.layer)
        assert.is_true(shadow.sublevel < rule.sublevel)
        assert.are.same({0, 0, 0, 0.5}, shadow.color)
        assert.are.same(rule.gradient, shadow.gradient)
        assert.is_false(shadow.snap)
        assert.are.equal(0, shadow.bias)

        local function CheckOffset(scale)
            assert.are.equal(1, #shadow.points)
            local point, parent, relative, x, y = unpack(shadow.points[1])
            assert.are.equal(rule, parent)
            assert.are.equal(point, relative)
            assert.is_near(1, x * scale, 1e-6)
            assert.is_near(-1, y * scale, 1e-6)
            assert.are.equal(rule:GetWidth(), shadow:GetWidth())
            assert.are.equal(rule:GetHeight(), shadow:GetHeight())
        end
        CheckOffset(1.2)

        lines[1].scale = 0.96
        Layout.Format(pool, 240)
        assert.are.equal(shadow, lines[1].headingShadow)
        CheckOffset(1.8)
    end)

    it("centres items alongside the first objective and preserves the gap on repeated formatting", function()
        local title = lines[2]
        title.Button, title.altButton = _Button(title, 22), _Button(title, 22)
        title.altButton.points[1][4] = 24
        lines[4] = _Line("objective", 36)
        for _ = 1, 2 do
            Layout.Format(pool, 300)
            assert.are.equal(30, title:GetHeight() + lines[3]:GetHeight())
            assert.are.equal(-4, title.Button.points[1][5])
            assert.are.equal(-4, title.altButton.points[1][5])
            assert.is_true(title.label.points[1][4] - 24 - 22 >= 3)
        end
    end)

    it("clears room even for an item on a title with no objective", function()
        local title = lines[2]
        title.Button = _Button(title, 22)
        lines[3] = nil
        Layout.Format(pool, 300)
        assert.are.equal(30, title:GetHeight())
        title.Button:Hide()
        Layout.Format(pool, 300)
        assert.are.equal(16, title:GetHeight())
    end)

    it("underlines the full row even when the heading fills it and hides both strokes on reuse", function()
        Layout.Format(pool, 300)
        local rule, shadow = lines[1].headingRule, lines[1].headingShadow
        assert.are.equal(272, rule:GetWidth())
        Layout.Format(pool, 150)
        local point, parent, relative, x = unpack(rule.points[1])
        assert.are.equal("TOPLEFT", point)
        assert.are.equal(lines[1].label, parent)
        assert.are.equal("BOTTOMLEFT", relative)
        assert.are.equal(0, x)
        assert.are.equal(122, rule:GetWidth())
        assert.are.equal(122, shadow:GetWidth())
        assert.is_true(rule:IsShown())
        assert.is_true(shadow:IsShown())
        lines[1].mode = "quest"
        Layout.Format(pool, 300)
        assert.is_false(rule:IsShown())
        assert.is_false(shadow:IsShown())
    end)
end)
