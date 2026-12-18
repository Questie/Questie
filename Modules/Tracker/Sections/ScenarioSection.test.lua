dofile("setupTests.lua")

describe("ScenarioSection", function()
    ---@type ScenarioSection
    local ScenarioSection
    local TrackerLinePool, TrackerLayout, ChallengeModeTimer

    local texts, criteria, availableLines, originals, lines, baseFrame
    local updateWidth, updateHeight, widthLimit

    local function _FakeLine(textWidth)
        local label = {
            SetText = function(_, text) texts[#texts + 1] = text end,
            GetUnboundedStringWidth = function() return textWidth end,
            SetWidth = function(self, width) self.width = width end,
            GetWidth = function(self) return self.width end,
            GetHeight = function() return 10 end,
        }
        setmetatable(label, {__index = function() return function() end end})
        local button = {}
        setmetatable(button, {__index = function() return function() end end})
        local line = {label = label, expandZone = button, expandQuest = button, criteriaMark = button, playButton = button}
        line.SetWidth = function(self, width) self.width = width end
        line.SetScenarioCriteria = spy.new(function() end)
        setmetatable(line, {__index = function() return function() end end})
        return line
    end

    before_each(function()
        texts = {}
        criteria = {}
        availableLines = 100
        lines = {}
        originals = {
            GetInstanceInfo = _G.GetInstanceInfo,
            C_Scenario = _G.C_Scenario,
            C_ScenarioInfo = _G.C_ScenarioInfo,
        }
        _G.GetInstanceInfo = function() return "Temple of the Jade Serpent" end
        _G.C_Scenario = {GetStepInfo = function() return nil, nil, #criteria end}
        _G.C_ScenarioInfo = {GetCriteriaInfo = function(index) return criteria[index] end}
        Questie.db.profile.trackerColorObjectives = "white"
        Questie.db.profile.trackerFontSizeZone = 12
        Questie.db.profile.trackerFontSizeQuest = 12
        Questie.db.profile.trackerFontSizeObjective = 12

        dofile("Modules/Tracker/TrackerLayout.lua")
        TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
        baseFrame = CreateFrame("Frame")
        baseFrame:SetWidth(180)
        widthLimit = math.huge
        updateWidth = spy.new(function(width) baseFrame:SetWidth(math.min(width, widthLimit)) end)
        updateHeight = spy.new(function() end)
        TrackerLayout.Initialize(baseFrame, updateWidth, updateHeight, function() return false end, function() return false end)

        TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
        local index = 0
        TrackerLinePool.GetNextLine = spy.new(function()
            if index >= availableLines then
                return nil
            end
            index = index + 1
            lines[index] = lines[index] or _FakeLine(100)
            return lines[index]
        end)
        TrackerLinePool.GetHighestIndex = function() return index end
        TrackerLinePool.GetLine = function(i) return lines[i] end

        ChallengeModeTimer = QuestieLoader:ImportModule("ChallengeModeTimer")
        ChallengeModeTimer.GetTimerString = function() return "12:34" end
        ChallengeModeTimer.SetTimerLabel = spy.new(function() end)

        dofile("Localization/l10n.lua")
        dofile("Modules/Libs/QuestieLib.lua")
        dofile("Modules/Tracker/Sections/ScenarioSection.lua")
        ScenarioSection = QuestieLoader:ImportModule("ScenarioSection")
    end)

    after_each(function()
        _G.GetInstanceInfo = originals.GetInstanceInfo
        _G.C_Scenario = originals.C_Scenario
        _G.C_ScenarioInfo = originals.C_ScenarioInfo
    end)

    it("should draw the dungeon name and the scenario criteria", function()
        criteria = {{criteriaID = 1, description = "Defeat the boss", quantity = 0, totalQuantity = 1, completed = false}}

        ScenarioSection.Draw(false)

        assert.are_same("|cFFC0C0C0Temple of the Jade Serpent|r", texts[1])
        assert.is_truthy(texts[2]:find("Defeat the boss: 0/1", 1, true))
        assert.are_same(2, #texts)
        assert.spy(ChallengeModeTimer.SetTimerLabel).was.not_called()
        assert.spy(updateWidth).was.called_with(130)
        assert.spy(updateHeight).was.called(1)
    end)

    it("fits the header, timer and criteria to a wider last criterion in one draw", function()
        criteria = {
            {criteriaID = 1, description = "Enemies", quantity = 5, totalQuantity = 10},
            {criteriaID = 2, description = "Defeat the last boss before time runs out", quantity = 0, totalQuantity = 1},
        }
        lines[4] = _FakeLine(320)

        ScenarioSection.Draw(true)

        -- Scenario rows use the full frame width, including the 30 units added by UpdateFormatting.
        assert.are.equal(350, baseFrame:GetWidth())
        for i = 1, 4 do
            assert.are.equal(350, lines[i].width)
            assert.are.equal(350, lines[i].label:GetWidth())
        end
    end)

    it("sizes scenario rows to the actual frame width when the requested width is capped", function()
        widthLimit = 250
        criteria = {{criteriaID = 1, description = "Defeat the last boss before time runs out", quantity = 0, totalQuantity = 1}}
        lines[2] = _FakeLine(320)

        ScenarioSection.Draw(false)

        assert.are.equal(250, lines[1].label:GetWidth())
        assert.are.equal(250, lines[2].width)
        assert.are.equal(250, lines[2].label:GetWidth())
    end)

    it("should draw the Challenge Mode header and timer", function()
        criteria = {{criteriaID = 1, description = "Enemies", quantity = 5, totalQuantity = 10, completed = false}}

        ScenarioSection.Draw(true)

        assert.are_same("|cFFC0C0C0Temple of the Jade Serpent (Challenge Mode)|r", texts[1])
        assert.are_same("12:34", texts[2])
        assert.is_truthy(texts[3]:find("Enemies: 5/10", 1, true))
        assert.spy(ChallengeModeTimer.SetTimerLabel).was.called(1)
    end)

    it("should stop drawing when the line pool is exhausted", function()
        criteria = {
            {criteriaID = 1, description = "First", quantity = 0, totalQuantity = 1, completed = false},
            {criteriaID = 2, description = "Second", quantity = 0, totalQuantity = 1, completed = false},
        }
        availableLines = 2

        ScenarioSection.Draw(false)

        assert.are_same(2, #texts)
        assert.spy(updateWidth).was.called(1)
    end)

    it("should draw nothing when no line is available", function()
        availableLines = 0

        ScenarioSection.Draw(true)

        assert.are_same({}, texts)
        assert.spy(updateWidth).was.not_called()
    end)
end)
