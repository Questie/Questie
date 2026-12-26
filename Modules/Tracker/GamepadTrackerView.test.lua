dofile("setupTests.lua")

describe("GamepadTrackerView", function()
    local View, panel, scroll, child, model, cursor, band, outline, offset
    local base, backdrop
    local oldFrame, oldColor

    before_each(function()
        oldFrame, oldColor = _G.CreateFrame, _G.CreateColor
        local env = dofile("cli/testData/addonDialog/PopupUIHarness.lua").NewEnvironment()
        _G.CreateColor = function() return {} end
        _G.CreateFrame = function(kind, name, parent, template)
            local frame = env.CreateFrame(kind, name, parent, template)
            function frame:SetFrameLevel(level) self.level = level end
            if template == "BackdropTemplate" then
                backdrop = frame
                function frame:SetBackdropColor(...) self.fill = {...} end
                function frame:SetBackdropBorderColor(...) self.edge = {...} end
                return frame
            end
            if name then cursor = frame else band = frame end
            local create = frame.CreateTexture
            function frame:CreateTexture(_, layer)
                local tex = create(self)
                function tex:SetGradient() end
                if layer == "OVERLAY" then outline = tex end
                return tex
            end
            return frame
        end
        offset = 0
        backdrop = nil
        base = env.CreateFrame("Frame", nil, env.UIParent)
        function base:GetFrameLevel() return 0 end
        QuestieLoader:ImportModule("TrackerLayout").GetBaseFrame = function() return base end
        child = env.CreateFrame("Frame", nil, env.UIParent)
        function child:GetFrameLevel() return 3 end
        scroll = {
            GetHeight = function() return 100 end,
            GetScrollChild = function() return child end,
            GetVerticalScroll = function() return offset end,
            GetVerticalScrollRange = function() return 200 end,
            SetVerticalScroll = function(_, value) offset = value end,
        }
        local line = {GetHeight = function() return 20 end, label = {}}
        model = {row = {line = line, top = 140, bottom = 180}}
        panel = QuestieLoader:ImportModule("GamepadTrackerPanel")
        panel.Show, panel.Hide = function() end, spy.new(function() end)
        dofile("Modules/Tracker/GamepadTrackerView.lua")
        View = QuestieLoader:ImportModule("GamepadTrackerView")
    end)

    after_each(function()
        _G.CreateFrame, _G.CreateColor = oldFrame, oldColor
    end)

    it("shows a separate backdrop only during navigation, including the actions menu", function()
        View.Show(scroll, model)
        assert.is_not_nil(backdrop)
        assert.is_true(backdrop:IsShown())
        assert.are.equal(base, backdrop:GetParent())
        assert.are.equal(base, backdrop.allPoints)
        assert.are.equal(base:GetFrameLevel(), backdrop.level)
        assert.are.equal(0.7, backdrop.fill[4])
        assert.is_true(backdrop.edge[1] > backdrop.edge[3])

        local original = backdrop
        model.menu = {{text = "Track quest"}}
        View.Show(scroll, model)
        assert.are.equal(original, backdrop)
        View.Hide()
        assert.is_false(backdrop:IsShown())
        assert.is_true(base:IsShown())
        View.Show(scroll, model)
        assert.is_true(original:IsShown())
    end)

    it("fits the full quest into the space left by the footer and keeps the band behind the text", function()
        panel.Show = function() scroll.GetHeight = function() return 80 end end
        View.Show(scroll, model)
        assert.are.equal(100, offset)
        assert.are.equal(child, cursor:GetParent())
        assert.are.equal(child:GetFrameLevel(), band.level)
        assert.are.same({"TOPLEFT", child, "TOPLEFT", 9, -140}, cursor.points[1])
        assert.are.same({"BOTTOMRIGHT", child, "TOPRIGHT", -8, -180}, cursor.points[2])
        View.Hide()
        assert.is_false(cursor:IsShown())
        assert.spy(panel.Hide).was.called(1)
    end)

    it("keeps a fully visible group stationary", function()
        offset = 100
        scroll.SetVerticalScroll = spy.new(scroll.SetVerticalScroll)
        model.jumpGroup = {top = 125, bottom = 200}
        View.Show(scroll, model)
        assert.spy(scroll.SetVerticalScroll).was.not_called()
    end)

    it("reveals just the clipped part even when the selected title is already visible", function()
        model.jumpGroup = {top = 125, bottom = 205}
        offset = 90
        View.Show(scroll, model)
        assert.are.equal(105, offset)
        offset = 135
        View.Show(scroll, model)
        assert.are.equal(125, offset)
    end)

    it("shows a distant group at the bottom of the viewport when it fits", function()
        model.row.top, model.row.bottom, model.jumpGroup = 250, 300, {top = 235, bottom = 300}
        View.Show(scroll, model)
        assert.are.equal(200, offset)
    end)

    it("clamps the scroll when Back gives the list more space", function()
        offset = 240
        model.row.top, model.row.bottom = 260, 290
        View.Show(scroll, model)
        assert.are.equal(200, offset)
    end)

    it("starts at the heading when one quest is taller than the viewport", function()
        model.row.bottom = 260
        model.jumpGroup = {top = 125, bottom = 260}
        View.Show(scroll, model)
        assert.are.equal(125, offset)
    end)

    it("keeps the first title visible when its heading and title cannot fit together", function()
        scroll.GetHeight = function() return 30 end
        model.jumpGroup = {top = 125, bottom = 215}
        View.Show(scroll, model)
        assert.are.equal(130, offset)
    end)

    it("keeps the same highlight on a single-line objective with or without trailing quest spacing", function()
        model.row.objective = {}
        local label = model.row.line.label
        function label:GetHeight() return 10 end
        for _, height in ipairs({12, 16}) do
            model.row.bottom = model.row.top + height
            View.Show(scroll, model)
            assert.are.same({"TOPLEFT", label, "TOPLEFT", -4, 1}, cursor.points[1])
            assert.are.same({"BOTTOMRIGHT", child, "TOPRIGHT", -8, -151}, cursor.points[2])
        end
    end)

    it("includes the full wrapped label with one unit below it", function()
        model.row.objective = {}
        function model.row.line.label:GetHeight() return 34 end
        View.Show(scroll, model)
        assert.are.equal(-175, cursor.points[2][5])
    end)

    it("follows the exact item button and restores the quest band on Back", function()
        local item = {
            GetHeight = function() return 22 end,
            GetWidth = function() return 22 end,
            GetPoint = function() return "TOPLEFT", model.row.line, "TOPLEFT", 42, -4 end,
        }
        model.row.item = item
        View.Show(scroll, model)
        assert.are.equal(69, offset)
        assert.is_false(band:IsShown())
        assert.is_true(outline:IsShown())
        assert.are.same({"TOPLEFT", item, "TOPLEFT", -2, 2}, cursor.points[1])
        assert.are.same({"BOTTOMRIGHT", item, "BOTTOMRIGHT", 2, -2}, cursor.points[2])
        offset = 180
        View.Show(scroll, model)
        assert.are.equal(141, offset)
        model.row.item = nil
        View.Show(scroll, model)
        assert.is_true(band:IsShown())
        assert.is_false(outline:IsShown())
    end)
end)
