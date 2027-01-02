dofile("setupTests.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
local match = require("luassert.match")

describe("LineBuilder", function()
    ---@type LineBuilder
    local LineBuilder
    local TrackerLinePool, TrackerLayout

    local nextLine, trackedWidths, updatedWidths

    local function _Button()
        return {
            SetMode = spy.new(function() end),
            Hide = spy.new(function() end),
            Show = spy.new(function() end),
            ClearAllPoints = spy.new(function() end),
            SetPoint = spy.new(function() end),
            SetWidth = spy.new(function() end),
            SetHeight = spy.new(function() end),
            SetSize = spy.new(function() end),
            SetAlpha = spy.new(function() end),
            SetCriteria = spy.new(function() end),
        }
    end

    local function _Line()
        local label = {
            SetText = spy.new(function() end),
            ClearAllPoints = spy.new(function() end),
            SetPoint = spy.new(function() end),
            SetWidth = spy.new(function(self, width) self.width = width end),
            Show = spy.new(function() end),
            GetUnboundedStringWidth = function() return 100 end,
            GetWidth = function(self) return self.width end,
            GetHeight = function() return 12 end,
        }
        return {
            label = label,
            expandZone = _Button(),
            expandQuest = _Button(),
            criteriaMark = _Button(),
            playButton = _Button(),
            questFocus = _Button(),
            SetMode = spy.new(function() end),
            SetZone = spy.new(function() end),
            SetOnClick = spy.new(function() end),
            SetQuest = spy.new(function() end),
            SetRecipe = spy.new(function() end),
            SetObjective = spy.new(function() end),
            SetWidth = spy.new(function() end),
            SetHeight = spy.new(function() end),
            Show = spy.new(function() end),
        }
    end

    before_each(function()
        nextLine = _Line()
        trackedWidths = {}
        updatedWidths = {}

        Questie.db.char.collapsedZones = {}
        Questie.db.char.collapsedQuests = {}
        Questie.db.char.minAllQuestsInZone = {}
        Questie.db.profile.trackerQuestPadding = 2

        TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
        TrackerLayout.GetMargins = function() return {left = 14, right = 30, quest = 20, objective = 30, itemButtonSize = 24, expandQuestRight = 15, buttonSize = 15, playButtonRight = 13, playButtonSize = 17, focusButtonRight = 9} end
        TrackerLayout.GetBaseFrameWidth = function() return 400 end
        TrackerLayout.UpdateWidth = function(width) updatedWidths[#updatedWidths + 1] = width end
        TrackerLayout.TrackLineWidth = function(width) trackedWidths[#trackedWidths + 1] = width end
        TrackerLayout.UpdateLineWidth = spy.new(function() end)

        TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
        TrackerLinePool.GetNextLine = spy.new(function() return nextLine end)

        dofile("Modules/Tracker/LinePool/LineBuilder.lua")
        LineBuilder = QuestieLoader:ImportModule("LineBuilder")
    end)

    describe("AddBar", function()
        local QUEST_COLORS = {{r = 1, g = 1, b = 0}, {r = 0.25, g = 0.75, b = 0.25}}
        local TrackerBar

        before_each(function()
            TrackerBar = QuestieLoader:ImportModule("TrackerBar")
            -- The renderer includes the title margin in the requested width.
            TrackerBar.Draw = spy.new(function() return 25, 16 end)
            TrackerBar.SetWidth = spy.new(function() end)
        end)

        it("should return nil when the line pool is exhausted", function()
            TrackerLinePool.GetNextLine = function() return nil end

            assert.is_nil(LineBuilder.AddBar({key = "Duskwood", questIds = {7, 9}, questColors = QUEST_COLORS, kind = "dots", dividerPosition = "above"}))
            assert.spy(TrackerBar.Draw).was.not_called()
        end)

        it("should make the line the bar of the group and draw it in the colors of the quests behind it", function()
            -- A line from the pool still holds what it showed before
            nextLine.Quest, nextLine.Objective, nextLine.Recipe = {Id = 1}, {}, {Id = 2}

            local names = {"The Night Watch", "The Hermit"}
            local options = {key = "Duskwood", questIds = {7, 9}, questColors = QUEST_COLORS, questNames = names, kind = "rows",
                dividerPosition = "above"}
            local line = LineBuilder.AddBar(options)

            assert.spy(line.SetMode).was.called_with(match._, "bar")
            assert.spy(line.SetOnClick).was.called_with(match._, "bar")
            assert.are.equal("Duskwood", line.barGroupName)
            assert.is_nil(line.Quest)
            assert.is_nil(line.Objective)
            assert.is_nil(line.Recipe)
            assert.spy(TrackerBar.Draw).was.called_with(match.is_ref(line), match.is_ref(options), match.same(TrackerLayout.GetMargins()))
        end)

        it("makes the whole expanded divider collapse the current group on a reused line", function()
            nextLine.barGroupName = "Old group"
            local options = {key = "Duskwood", kind = "expanded", questIds = {7, 9}, dividerPosition = "above"}
            local line = LineBuilder.AddBar(options)
            assert.spy(line.SetOnClick).was.called_with(match._, "bar")
            assert.are.equal("Duskwood", line.barGroupName)
            assert.spy(TrackerBar.Draw).was.called_with(match.is_ref(line), match.is_ref(options), match.same(TrackerLayout.GetMargins()))
        end)

        it("uses the renderer's new height when a line changes from rows to dots", function()
            local options = {key = "Duskwood", questIds = {7, 9}, questColors = QUEST_COLORS, questNames = {"A", "B"},
                kind = "rows", dividerPosition = "above"}
            TrackerBar.Draw = function() return 25, 30 end
            local line = LineBuilder.AddBar(options)
            assert.are.equal(30, line.SetHeight.calls[#line.SetHeight.calls].vals[2])

            TrackerBar.Draw = function() return 25, 19 end
            LineBuilder.AddBar({key = "Duskwood", questIds = {7, 9}, questColors = QUEST_COLORS, kind = "dots", dividerPosition = "below"})
            assert.are.equal(19, line.SetHeight.calls[#line.SetHeight.calls].vals[2])
        end)

        it("keeps the whole line clickable even when the compact divider only fills part of it", function()
            TrackerBar.Draw = function() return 100, 16 end
            local line = LineBuilder.AddBar({
                key = "Duskwood", questIds = {7, 9}, questColors = QUEST_COLORS, questNames = {"A", "B"}, kind = "rows", dividerPosition = "above",
            })

            assert.are.same({100}, trackedWidths)
            assert.are.same({130}, updatedWidths)
            assert.spy(TrackerBar.SetWidth).was.called_with(match.is_ref(line), 370)
        end)

        it("adds only the right margin to the width requested by the dot layout", function()
            LineBuilder.AddBar({key = "Duskwood", questIds = {7, 9}, questColors = QUEST_COLORS, kind = "dots", dividerPosition = "above"})

            assert.are.same({25}, trackedWidths)
            assert.are.same({55}, updatedWidths)
        end)
    end)

    describe("AddHeader", function()
        it("should return nil when the line pool is exhausted", function()
            TrackerLinePool.GetNextLine = function() return nil end

            local line, collapsed = LineBuilder.AddHeader({key = "Elwynn Forest", text = "Elwynn Forest"})

            assert.is_nil(line)
            assert.is_false(collapsed)
        end)

        it("should set up the zone line", function()
            local line, collapsed = LineBuilder.AddHeader({key = "Elwynn Forest", text = "Elwynn Forest"})

            assert.are.equal(nextLine, line)
            assert.is_false(collapsed)
            assert.spy(line.SetMode).was.called_with(match._, "zone")
            assert.spy(line.SetZone).was.called_with(match._, "Elwynn Forest")
            assert.spy(line.expandQuest.Hide).was.called()
            assert.spy(line.criteriaMark.Hide).was.called()
            assert.spy(line.playButton.Hide).was.called()
            assert.spy(line.expandZone.SetMode).was.called_with(match._, 1)
            assert.spy(line.label.SetText).was.called_with(match._, "|cFFC0C0C0Elwynn Forest|r")
        end)

        it("should show the collapsed text of a collapsed zone", function()
            Questie.db.char.collapsedZones = {Achievements = true}

            local line, collapsed = LineBuilder.AddHeader({key = "Achievements", text = "Achievements: 3/10", collapsedText = "Achievements +"})

            assert.is_true(collapsed)
            assert.spy(line.expandZone.SetMode).was.called_with(match._, 0)
            assert.spy(line.label.SetText).was.called_with(match._, "|cFFC0C0C0Achievements +|r")
        end)

        it("should default the collapsed text to the text with a plus", function()
            Questie.db.char.collapsedZones = {Recipes = true}

            local line = LineBuilder.AddHeader({key = "Recipes", text = "Recipes"})

            assert.spy(line.label.SetText).was.called_with(match._, "|cFFC0C0C0Recipes +|r")
        end)

        it("should size the line and the tracker to the text", function()
            local line = LineBuilder.AddHeader({key = "Recipes", text = "Recipes"})

            assert.are_same({144}, updatedWidths)
            assert.are_same({114}, trackedWidths)
            assert.spy(line.label.SetWidth).was.called_with(match._, 356)
            assert.spy(line.SetWidth).was.called_with(match._, 356)
            assert.spy(line.expandZone.SetWidth).was.called_with(match._, 100)
            assert.spy(line.expandZone.SetHeight).was.called_with(match._, 12)
            assert.spy(line.expandZone.Show).was.called()
        end)

        it("should add 4 pixels below the header", function()
            local line = LineBuilder.AddHeader({key = "Recipes", text = "Recipes"})

            assert.spy(line.SetHeight).was.called_with(match._, 16)
            assert.spy(line.Show).was.called()
            assert.spy(line.label.Show).was.called()
        end)

        it("should clear the targets of the line", function()
            nextLine.Quest = {}
            nextLine.Objective = {}
            nextLine.Recipe = {}

            local line = LineBuilder.AddHeader({key = "Recipes", text = "Recipes"})

            assert.is_nil(line.Quest)
            assert.is_nil(line.Objective)
            assert.is_nil(line.Recipe)
        end)

        it("should zero out minAllQuestsInZone when it holds no quest ids", function()
            Questie.db.char.minAllQuestsInZone = {Westfall = {isTrue = false}}

            LineBuilder.AddHeader({key = "Westfall", text = "Westfall"})

            assert.is_nil(Questie.db.char.minAllQuestsInZone.Westfall)
        end)

        it("should keep minAllQuestsInZone when it holds quest ids", function()
            Questie.db.char.minAllQuestsInZone = {Westfall = {[123] = true}}

            LineBuilder.AddHeader({key = "Westfall", text = "Westfall"})

            assert.is_not_nil(Questie.db.char.minAllQuestsInZone.Westfall)
        end)

        it("should keep minAllQuestsInZone while all quests of the zone are minimized", function()
            Questie.db.char.minAllQuestsInZone = {Westfall = {isTrue = true}}

            LineBuilder.AddHeader({key = "Westfall", text = "Westfall"})

            assert.is_not_nil(Questie.db.char.minAllQuestsInZone.Westfall)
        end)
    end)

    describe("AddTitle", function()
        local achievement

        before_each(function()
            achievement = {Id = 4}
        end)

        it("should return nil when the line pool is exhausted", function()
            TrackerLinePool.GetNextLine = function() return nil end

            local line, collapsed = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement})

            assert.is_nil(line)
            assert.is_false(collapsed)
        end)

        it("should set up an achievement title", function()
            local line = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement, collapseId = 4, zoneKey = "Achievements"})

            assert.spy(line.SetMode).was.called_with(match._, "achieve")
            assert.spy(line.SetOnClick).was.called_with(match._, "achieve")
            assert.spy(line.SetQuest).was.called_with(match._, achievement)
            assert.spy(line.SetObjective).was.called()
            assert.spy(line.SetRecipe).was.not_called()
            assert.spy(line.expandZone.Hide).was.called()
            assert.spy(line.criteriaMark.Hide).was.called()
            assert.spy(line.playButton.Hide).was.called()
            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match._, "TOPLEFT", 20, 0)
            assert.spy(line.label.SetText).was.called_with(match._, "|cFFFFFF00Title|r")
        end)

        it("should set up a recipe title without an expand button", function()
            local recipe = {Id = 2538}

            local line = LineBuilder.AddTitle({text = "Recipe", clickMode = "recipe", target = recipe})

            assert.spy(line.SetMode).was.called_with(match._, "quest")
            assert.spy(line.SetOnClick).was.called_with(match._, "recipe")
            assert.spy(line.SetRecipe).was.called_with(match._, recipe)
            assert.spy(line.SetQuest).was.not_called()
            assert.spy(line.expandQuest.Hide).was.called()
            assert.spy(line.expandQuest.Show).was.not_called()
        end)

        it("should place the focus and play buttons in their slots", function()
            local line = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement})

            assert.spy(line.questFocus.ClearAllPoints).was.called()
            assert.spy(line.questFocus.SetPoint).was.called_with(match._, "TOPRIGHT", match._, "TOPLEFT", 9, 1)
            assert.spy(line.playButton.SetSize).was.called_with(match._, 17, 17)
            assert.spy(line.playButton.ClearAllPoints).was.called()
            assert.spy(line.playButton.SetPoint).was.called_with(match._, "CENTER", match._, "TOPLEFT", 4.5, -6.5)
        end)

        it("should show the expand button of an expanded title", function()
            local line, collapsed = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement, collapseId = 4, zoneKey = "Achievements"})

            assert.is_false(collapsed)
            assert.spy(line.expandQuest.Show).was.called()
            assert.spy(line.expandQuest.ClearAllPoints).was.called()
            assert.spy(line.expandQuest.SetPoint).was.called_with(match._, "TOPRIGHT", match._, "TOPLEFT", 15, 1)
            assert.are.equal("Achievements", line.expandQuest.zoneId)
            assert.spy(line.expandQuest.SetMode).was.called_with(match._, 1)
        end)

        it("should show the expand button of a collapsed title as collapsed", function()
            Questie.db.char.collapsedQuests = {[4] = true}

            local line, collapsed = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement, collapseId = 4, zoneKey = "Achievements"})

            assert.is_true(collapsed)
            assert.spy(line.expandQuest.SetMode).was.called_with(match._, 0)
        end)

        it("should add the id to minAllQuestsInZone while all titles of the zone are minimized", function()
            Questie.db.char.minAllQuestsInZone = {Achievements = {isTrue = true}}

            LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement, collapseId = 4, zoneKey = "Achievements"})

            assert.is_true(Questie.db.char.minAllQuestsInZone.Achievements[4])
        end)

        it("should not touch minAllQuestsInZone when it is not set for the zone", function()
            LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement, collapseId = 4, zoneKey = "Achievements"})

            assert.is_nil(Questie.db.char.minAllQuestsInZone.Achievements)
        end)

        it("should not hide the play button of a quest title", function()
            local line = LineBuilder.AddTitle({text = "Quest", clickMode = "quest", target = {Id = 1}})

            assert.spy(line.playButton.Hide).was.not_called()
        end)

        it("should keep the color of a colored text", function()
            local line = LineBuilder.AddTitle({text = "|cFF00FF00Quest|r", colored = true, clickMode = "quest", target = {Id = 1}})

            assert.spy(line.label.SetText).was.called_with(match._, "|cFF00FF00Quest|r")
        end)

        it("should size the line and the tracker to the text", function()
            local line = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement})

            assert.are_same({150}, updatedWidths)
            assert.are_same({120}, trackedWidths)
            assert.spy(line.label.SetWidth).was.called_with(match._, 350)
            assert.spy(line.SetWidth).was.called_with(match._, 370)
        end)

        it("should add 4 pixels below the title", function()
            local line = LineBuilder.AddTitle({text = "Title", clickMode = "achieve", target = achievement})

            assert.spy(line.SetHeight).was.called_with(match._, 16)
            assert.spy(line.Show).was.called()
            assert.spy(line.label.Show).was.called()
        end)
    end)

    describe("IndentTitle", function()
        it("should move the title behind the indent with a gap of 2 pixels", function()
            local line = _Line()

            LineBuilder.IndentTitle(line, 24)

            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match._, "TOPLEFT", 46, 0)
        end)

        it("should size the line and the tracker to the indented text", function()
            local line = _Line()

            LineBuilder.IndentTitle(line, 24)

            assert.are_same({174}, updatedWidths)
            assert.are_same({144}, trackedWidths)
            assert.spy(line.label.SetWidth).was.called_with(match._, 326)
            assert.spy(line.SetWidth).was.called_with(match._, 370)
        end)
    end)

    describe("AddObjective", function()
        local recipe

        before_each(function()
            recipe = {Id = 2538}
        end)

        it("should return nil when the line pool is exhausted", function()
            TrackerLinePool.GetNextLine = function() return nil end

            assert.is_nil(LineBuilder.AddObjective({text = "Text", clickMode = "recipe", target = recipe}))
        end)

        it("should set up a recipe objective", function()
            local line = LineBuilder.AddObjective({text = "Text", clickMode = "recipe", target = recipe})

            assert.spy(line.SetMode).was.called_with(match._, "objective")
            assert.spy(line.SetOnClick).was.called_with(match._, "recipe")
            assert.spy(line.SetRecipe).was.called_with(match._, recipe)
            assert.spy(line.SetQuest).was.not_called()
            assert.spy(line.expandZone.Hide).was.called()
            assert.spy(line.expandQuest.Hide).was.called()
            assert.spy(line.criteriaMark.Hide).was.called()
            assert.spy(line.playButton.Hide).was.called()
            assert.spy(line.label.SetText).was.called_with(match._, "Text")
        end)

        it("should store the quest and its objective", function()
            local quest = {Id = 1}
            local objective = {Index = 1}

            local line = LineBuilder.AddObjective({text = "Text", clickMode = "quest", target = quest, objective = objective})

            assert.spy(line.SetOnClick).was.called_with(match._, "quest")
            assert.spy(line.SetQuest).was.called_with(match._, quest)
            assert.spy(line.SetObjective).was.called_with(match._, objective)
        end)

        it("should use the objective margin by default", function()
            local line = LineBuilder.AddObjective({text = "Text", clickMode = "recipe", target = recipe})

            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match._, "TOPLEFT", 30, 0)
            assert.spy(TrackerLayout.UpdateLineWidth).was.called_with(match._, 30)
        end)

        it("should use the given margin", function()
            local line = LineBuilder.AddObjective({text = "Text", clickMode = "recipe", target = recipe, marginLeft = 54})

            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match._, "TOPLEFT", 54, 0)
            assert.spy(TrackerLayout.UpdateLineWidth).was.called_with(match._, 54)
        end)

        it("should add 1 pixel below the objective", function()
            local line = LineBuilder.AddObjective({text = "Text", clickMode = "recipe", target = recipe})

            assert.spy(line.SetHeight).was.called_with(match._, 13)
            assert.spy(line.Show).was.called()
            assert.spy(line.label.Show).was.called()
        end)
    end)

    describe("AddTimer", function()
        local quest

        before_each(function()
            quest = {Id = 1}
        end)

        it("should return nil when the line pool is exhausted", function()
            TrackerLinePool.GetNextLine = function() return nil end

            assert.is_nil(LineBuilder.AddTimer({text = "15 Minutes", target = quest, activeTimer = true}))
        end)

        it("should set up a timer line of the quest", function()
            local line = LineBuilder.AddTimer({text = "15 Minutes", target = quest, activeTimer = true})

            assert.spy(line.SetMode).was.called_with(match._, "objective")
            assert.spy(line.SetOnClick).was.called_with(match._, "quest")
            assert.spy(line.SetQuest).was.called_with(match._, quest)
            assert.spy(line.expandQuest.Hide).was.called()
            assert.spy(line.label.SetText).was.called_with(match._, "15 Minutes")
            assert.is_true(line.label.activeTimer)
        end)

        it("should reserve 40 pixels for the ticking text instead of wrapping", function()
            local line = LineBuilder.AddTimer({text = "15 Minutes", target = quest, activeTimer = true, marginLeft = 54})

            assert.spy(TrackerLayout.UpdateLineWidth).was.not_called()
            assert.spy(line.label.SetPoint).was.called_with(match._, "TOPLEFT", match._, "TOPLEFT", 54, 0)
            assert.are_same({184}, updatedWidths)
            assert.are_same({154}, trackedWidths)
            assert.spy(line.label.SetWidth).was.called_with(match._, 356)
            assert.spy(line.SetWidth).was.called_with(match._, 410)
        end)

        it("should add 1 pixel below the timer", function()
            local line = LineBuilder.AddTimer({text = "15 Minutes", target = quest, activeTimer = false})

            assert.spy(line.SetHeight).was.called_with(match._, 13)
            assert.is_false(line.label.activeTimer)
        end)
    end)

    describe("FinishEntry", function()
        it("should add the padding between quests below the last line", function()
            Questie.db.profile.trackerQuestPadding = 5
            local line = _Line()

            LineBuilder.FinishEntry(line)

            assert.spy(line.SetHeight).was.called_with(match._, 19)
        end)

        it("should use the last line of the pool when no line is given", function()
            local lastLine = _Line()
            TrackerLinePool.GetLastLine = function() return lastLine end

            LineBuilder.FinishEntry(nil)

            assert.spy(lastLine.SetHeight).was.called_with(match._, 16)
        end)
    end)
end)
