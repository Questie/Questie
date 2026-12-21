dofile("setupTests.lua")

describe("GamepadTrackerView", function()
    local View, scroll, model, highlight, tooltip, offset, lines
    local outline
    local previous = {}
    local globals = {"CONTEXT_ACTION_LABEL_USE", "CreateFrame", "UIParent", "ACTION_LABEL_SELECT", "FRAME_ACTION_BACK",
        "CONTEXT_ACTION_LABEL_MORE_ACTIONS", "CLOSE"}

    before_each(function()
        for _, key in ipairs(globals) do previous[key] = _G[key] end
        local fixture = dofile("cli/testData/addonDialog/PopupUIHarness.lua")
        local env = fixture.NewEnvironment()
        _G.UIParent = env.UIParent
        _G.CONTEXT_ACTION_LABEL_USE = "Use"
        _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK, _G.CONTEXT_ACTION_LABEL_MORE_ACTIONS, _G.CLOSE = "Select", "Back", "Actions", "Close"
        ---@param kind string
        ---@param name string?
        ---@param parent Frame?
        _G.CreateFrame = function(kind, name, parent)
            local frame = env.CreateFrame(kind, name, parent)
            if kind == "GameTooltip" then
                tooltip = frame
                function frame:ClearLines() lines = {} end
                ---@param owner Frame
                function frame:SetOwner(owner) self.owner = owner end
                ---@param text string
                function frame:AddLine(text) lines[#lines + 1] = text end
                ---@param left string
                ---@param right string
                function frame:AddDoubleLine(left, right) self:AddLine(left .. " " .. right) end
            else
                highlight = frame
                local create = frame.CreateTexture
                function frame:CreateTexture(_, layer)
                    local tex = create(self)
                    if layer == "OVERLAY" then
                        outline = tex
                        function tex:SetVertexColor() end
                        function tex:SetBlendMode() end
                    end
                    return tex
                end
            end
            return frame
        end
        offset = 0
        scroll = {
            GetHeight = function() return 100 end,
            GetWidth = function() return 320 end,
            GetLeft = function() return 1200 end,
            GetTop = function() return 600 end,
            GetEffectiveScale = function() return 0.5 end,
            GetVerticalScroll = function() return offset end,
            GetVerticalScrollRange = function() return 200 end,
            ---@param _ ScrollFrame
            ---@param value number
            SetVerticalScroll = function(_, value) offset = value end,
        }
        local line = {GetHeight = function() return 20 end}
        model = {row = {quest = {name = "Dry Times"}, line = line, top = 140}, index = 3, count = 6, primary = "Focus Quest"}
        dofile("Localization/l10n.lua")
        ---@param key string
        QuestieLoader:ImportModule("GamepadButtons").Glyph = function(key) return "<" .. key .. ">" end
        dofile("Modules/Tracker/GamepadTrackerView.lua")
        View = QuestieLoader:ImportModule("GamepadTrackerView")
    end)

    after_each(function()
        for _, key in ipairs(globals) do _G[key] = previous[key] end
    end)

    it("scrolls just enough and positions a scaled highlight independently of the protected row", function()
        View.Show(scroll, model)
        assert.are.equal(60, offset)
        assert.are.equal(UIParent, highlight:GetParent())
        assert.are.same({"TOPLEFT", UIParent, "BOTTOMLEFT", 600, 260}, highlight.points[1])
        assert.are.equal(160, highlight:GetWidth())
        assert.are.equal(10, highlight:GetHeight())
        assert.are.equal("TOPRIGHT", tooltip.points[1][1])
        assert.are.equal(highlight, tooltip.owner)
        model.row.top = 20
        View.Show(scroll, model)
        assert.are.equal(20, offset)
        assert.are.equal(300, highlight.points[1][5])
        View.Hide()
        assert.is_false(tooltip:IsShown())
        assert.is_false(highlight:IsShown())
    end)

    it("outlines the actual selected item and hides unavailable binding prompts", function()
        model.row.item = {
            GetHeight = function() return 28 end,
            GetWidth = function() return 28 end,
            -- The tracker line starts 10 units inside the scroll frame.
            GetCenter = function() return 1200 + 10 + 18 + 14, 0 end,
            GetPoint = function() return "TOPLEFT", model.row.line, "TOPLEFT", 18, 1 end,
        }
        model.itemName = "Mallet"
        View.Show(scroll, model)
        assert.is_true(outline:IsShown())
        assert.are.equal(21, outline.points[1][4])
        assert.are.equal(-6.5, outline.points[1][5])
        assert.are.equal(10, highlight:GetHeight())
        assert.are.equal(67, offset)
        assert.are.equal("Mallet", lines[2])
        assert.matches("Use from bags", table.concat(lines))
        model.row.item, model.itemName = nil, nil
        View.Show(scroll, model)
        assert.is_false(outline:IsShown())
    end)

    it("keeps the top of an item visible when scrolling up to its title", function()
        offset = 180
        model.row.item = {
            GetHeight = function() return 22 end,
            GetWidth = function() return 22 end,
            GetCenter = function() return 1221, 0 end,
            GetPoint = function() return "TOPLEFT", model.row.line, "TOPLEFT", 0, 1 end,
        }
        View.Show(scroll, model)
        assert.are.equal(139, offset)
        assert.are.equal(10.5, outline.points[1][4])
        assert.are.equal(-5, outline.points[1][5])
    end)

    it("directs item binding to bags even when the item itself is usable", function()
        model.row.item = {
            GetHeight = function() return 22 end,
            GetWidth = function() return 22 end,
            GetCenter = function() return 1221, 0 end,
            GetPoint = function() return "TOPLEFT", model.row.line, "TOPLEFT", 0, 1 end,
        }
        model.itemName, model.canUse = "Mallet", true
        View.Show(scroll, model)
        assert.matches("Bind from bags", table.concat(lines))
        assert.matches("<PAD1> Use", table.concat(lines))
        assert.is_nil(table.concat(lines):find("<PAD3>", 1, true))
    end)

    it("shows navigation prompts until the actions menu takes over", function()
        model.right, model.preview = {objective = {}}, "quest"
        View.Show(scroll, model)
        assert.are.equal("Dry Times 3/6", lines[1])
        assert.are.equal("<DIRPADVERTICAL> Quests Tracked Quests", lines[2])
        assert.are.equal("<PADDRIGHT> Objectives", lines[3])
        assert.are.equal("<PAD1> Focus Quest <PAD3> Show on Map", lines[5])
        assert.are.equal("<PAD4> Actions <PAD2> Close", lines[6])
        model.showAll = true
        model.left = {item = {}}
        View.Show(scroll, model)
        assert.are.equal("<DIRPADVERTICAL> Quests All Quests", lines[2])
        assert.are.equal("<PADDLEFT> Items <PADDRIGHT> Objectives", lines[3])
        model.row.objective = {Description = "Cask of Merlot"}
        model.menu, model.actionIndex = {{text = "Show on Map"}, {text = "Hide Icons"}}, 2
        View.Show(scroll, model)
        assert.are.same({"Dry Times 3/6", "Cask of Merlot", "   Show on Map", "> Hide Icons", "<PAD1> Select <PAD2> Back"}, lines)
    end)
end)
