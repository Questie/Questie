dofile("setupTests.lua")

describe("GamepadTrackerPanel", function()
    local Panel, panel, scroll, parent, header, display, queued, combat, glyphSizes
    local saved = {}
    local globals = {"CreateFrame", "UIParent", "CONTEXT_ACTION_LABEL_USE", "ACTION_LABEL_SELECT", "FRAME_ACTION_BACK", "InCombatLockdown"}

    local function _Text()
        local result = {}
        for _, region in ipairs(panel.children) do
            if region:IsVisible() and region:GetText() ~= "" then result[#result + 1] = region:GetText() end
        end
        return table.concat(result, "\n")
    end

    before_each(function()
        for _, key in ipairs(globals) do saved[key] = _G[key] end
        local env = dofile("cli/testData/addonDialog/PopupUIHarness.lua").NewEnvironment()
        _G.UIParent = env.UIParent
        _G.CONTEXT_ACTION_LABEL_USE, _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK = "Use", "Select", "Back"
        combat, queued = false, nil
        _G.InCombatLockdown = function() return combat end
        QuestieLoader:ImportModule("QuestieCombatQueue").Queue = function(_, callback) queued = callback end
        _G.CreateFrame = function(...)
            panel = env.CreateFrame(...)
            function panel:SetScale(scale) self.scale = scale end
            local create = panel.CreateFontString
            function panel:CreateFontString()
                local label = create(self)
                function label:GetUnboundedStringWidth()
                    local width = 0
                    local text = self.text:gsub("<(%w+)>", function(key)
                        width = width + glyphSizes[key]
                        return ""
                    end)
                    return width + #text * 5
                end
                function label:GetStringHeight() return 12 * math.ceil(self:GetUnboundedStringWidth() / self:GetWidth()) end
                return label
            end
            return panel
        end
        local base = env.CreateFrame("Frame", nil, UIParent)
        function base:GetBottom() return 250 end
        parent = env.CreateFrame("Frame", nil, base)
        parent:SetSize(320, 460)
        header = env.CreateFrame("Frame", nil, base)
        header:SetWidth(140)
        QuestieLoader:ImportModule("TrackerHeaderFrame").headerFrame = header
        scroll = env.CreateFrame("ScrollFrame", nil, parent)
        scroll:SetWidth(320)
        function scroll:GetVerticalScrollRange() return 0 end
        function scroll:GetVerticalScroll() return 0 end
        function scroll:SetAllPoints(target)
            assert.is_false(combat)
            self.allPoints = target
        end
        dofile("Localization/l10n.lua")
        glyphSizes = {}
        QuestieLoader:ImportModule("GamepadButtons").Glyph = function(key, size)
            glyphSizes[key] = size
            return "<" .. key .. ">"
        end
        dofile("Modules/Tracker/GamepadTrackerPanel.lua")
        Panel = QuestieLoader:ImportModule("GamepadTrackerPanel")
        display = {
            row = {quest = {name = "Dry Times"}}, index = 3, count = 6, primary = "Focus Quest", preview = "quest",
            left = {item = {}}, right = {objective = {}}, jumps = {kind = "group", previous = true, next = true},
        }
    end)

    after_each(function()
        for _, key in ipairs(globals) do _G[key] = saved[key] end
    end)

    it("fits larger controller glyphs into the existing 92-unit shortcut panel", function()
        scroll:SetWidth(286.5)
        display.left = nil
        Panel.Show(scroll, display)
        assert.are.equal(92, panel:GetHeight())
        assert.are.same({
            PAD1 = 26, PAD2 = 26, PAD3 = 26, PAD4 = 26,
            PADDRIGHT = 21, PADLSHOULDER = 23, PADRSHOULDER = 23,
        }, glyphSizes)
        display.right = nil
        Panel.Show(scroll, display)
        assert.are.equal(21, glyphSizes.DIRPADVERTICAL)
    end)

    it("reserves only the bottom of the list and keeps both action columns reachable", function()
        Panel.Show(scroll, display)
        assert.are.equal(460, parent:GetHeight())
        assert.are.equal("BOTTOM", panel.points[1][1])
        assert.is_true(scroll.points[2][5] > panel:GetHeight())
        local text = _Text()
        for _, hint in ipairs({"Tracked", "3/6", "<PADDLEFT> Item", "<PADDRIGHT> Objective", "<PAD1> Focus Quest",
            "<PAD3> Show on Map", "<PAD4> Actions", "<PAD2> Exit", "<PADLSHOULDER><PADRSHOULDER> Quest group"}) do
            assert.is_truthy(text:find(hint, 1, true), hint)
        end
        display.jumps = {kind = "page", previous = false, next = true}
        Panel.Show(scroll, display)
        assert.matches("<PADRSHOULDER> Change page", _Text())
        assert.is_nil(_Text():find("PADLSHOULDER"))
        Panel.Hide()
        assert.are.equal(parent, scroll.allPoints)
    end)

    it("shows a real item restriction and removes X and stale labels when selection changes", function()
        display.row.item = {}
        display.itemName, display.message = "Bait Cage ×1", "Ready in 9s"
        display.canUse, display.restricted = true, true
        display.left, display.right, display.preview = nil, {}, nil
        Panel.Show(scroll, display)
        assert.matches("Bait Cage ×1", _Text())
        assert.matches("Ready in 9s", _Text())
        assert.matches("Bind from bags", _Text())
        assert.matches("<PAD1> Use", _Text())
        assert.matches("<PAD2> Back", _Text())
        assert.is_nil(_Text():find("PAD3"))
        display.canUse, display.message = false, nil
        Panel.Show(scroll, display)
        assert.matches("Use from bags", _Text())
        assert.is_nil(_Text():find("PAD1"))
        assert.is_nil(_Text():find("Ready in"))
    end)

    it("keeps the active action in the menu window and restores the normal footer on Back", function()
        Panel.Show(scroll, display)
        local height = panel:GetHeight()
        display.menu, display.actionIndex = {}, 7
        for i = 1, 7 do display.menu[i] = {text = "Action " .. i} end
        Panel.Show(scroll, display)
        assert.is_true(panel:GetHeight() > height)
        assert.matches("Action 7", _Text())
        assert.matches("7/7", _Text())
        assert.is_nil(_Text():find("Action 1"))
        assert.is_nil(_Text():find("PAD3"))
        display.menu, display.actionIndex = nil, nil
        Panel.Show(scroll, display)
        assert.are.equal(height, panel:GetHeight())
        assert.is_nil(_Text():find("Action 7"))
    end)

    it("keeps a short tracker usable and moves the position into the panel when the header is hidden", function()
        parent:SetHeight(40)
        header:Hide()
        display.showAll = true
        Panel.Show(scroll, display)
        assert.are.equal(0, #scroll.points)
        assert.are.equal("BOTTOM", panel.points[1][3])
        assert.matches("All  ·  3/6", _Text())
    end)

    it("hides in combat and defers the protected anchors without undoing a later reopen", function()
        Panel.Show(scroll, display)
        combat = true
        Panel.Hide()
        assert.is_false(panel:IsShown())
        assert.is_nil(scroll.allPoints)
        combat = false
        Panel.Show(scroll, display)
        queued()
        assert.is_nil(scroll.allPoints)
        combat = true
        Panel.Hide()
        combat = false
        queued()
        assert.are.equal(parent, scroll.allPoints)
    end)
end)
