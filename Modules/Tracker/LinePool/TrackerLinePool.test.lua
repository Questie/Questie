dofile("setupTests.lua")
local match = require("luassert.match")
local stub = require("luassert.stub")

describe("TrackerLinePool", function()
    local TrackerLinePool
    local TrackerData
    local TrackerQuestTooltip
    local QuestMapHover
    local originalObjectiveColor

    before_each(function()
        originalObjectiveColor = Questie.db.profile.trackerColorObjectives
        TrackerData = QuestieLoader:ImportModule("TrackerData")
        TrackerData.GetObjectiveText = spy.new(function() return "Updated objective text" end)
        TrackerQuestTooltip = QuestieLoader:ImportModule("TrackerQuestTooltip")
        TrackerQuestTooltip.Show, TrackerQuestTooltip.Hide = spy.new(function() end), spy.new(function() end)
        QuestMapHover = QuestieLoader:ImportModule("QuestMapHover")
        QuestMapHover.HighlightQuest, QuestMapHover.ClearQuest = spy.new(function() end), spy.new(function() end)
        QuestMapHover.SOURCE_TRACKER, QuestMapHover.SOURCE_MAP_QUEST_LOG = "Tracker", "MapQuestLog"
        Questie.db.profile.trackerDisableHoverFade = false
        dofile("Modules/Tracker/LinePool/TrackerQuestLogButton.lua")
        dofile("Modules/Tracker/LinePool/TrackerLinePool.lua")
        TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
    end)

    after_each(function()
        Questie.db.profile.trackerColorObjectives = originalObjectiveColor
    end)

    describe("UpdateQuestLines", function()
        it("uses the refreshed objective instead of the row's old snapshot", function()
            local line = {
                label = {SetText = spy.new(function() end)},
                Objective = {Index = 1, Collected = 0, Needed = 10},
            }
            local objective = {Index = 1, Collected = 5, Needed = 10}
            TrackerLinePool.AddQuestLine(123, line)

            TrackerLinePool.UpdateQuestLines(123, {Objectives = {objective}})

            assert.are.equal(objective, line.Objective)
            assert.spy(TrackerData.GetObjectiveText).was.called_with(objective)
            assert.spy(line.label.SetText).was.called_with(line.label, "Updated objective text")
        end)

        it("keeps unfamiliar objective types text-only during incremental updates", function()
            dofile("Modules/Libs/QuestieLib.lua")
            dofile("Modules/Tracker/TrackerData.lua")
            Questie.db.profile.trackerColorObjectives = "minimal"
            local objective = {
                Index = 1, Type = "future-objective", Description = "Read the book.",
                Collected = 1, Needed = 1, Completed = true,
            }
            local line = {label = {SetText = spy.new(function() end)}, Objective = objective}
            TrackerLinePool.AddQuestLine(91741, line)

            TrackerLinePool.UpdateQuestLines(91741, {Objectives = {objective}})

            assert.spy(line.label.SetText).was.called_with(line.label, "|cFFEEEEEERead the book.")
        end)

        it("clears a removed objective's text until the next layout", function()
            local line = {
                label = {SetText = spy.new(function() end)},
                Objective = {Index = 2},
            }
            TrackerLinePool.AddQuestLine(123, line)

            TrackerLinePool.UpdateQuestLines(123, {Objectives = {}})

            assert.spy(line.label.SetText).was.called_with(line.label, "")
            assert.spy(TrackerData.GetObjectiveText).was.not_called()
        end)

        it("does not change title or timer rows without an objective", function()
            local line = {label = {SetText = spy.new(function() end)}}
            TrackerLinePool.AddQuestLine(123, line)

            TrackerLinePool.UpdateQuestLines(123, {Objectives = {}})

            assert.spy(line.label.SetText).was.not_called()
        end)

        it("does nothing when the quest has no rendered rows", function()
            local line = {
                label = {SetText = spy.new(function() end)},
                Objective = {Index = 1},
            }
            TrackerLinePool.AddQuestLine(123, line)

            TrackerLinePool.UpdateQuestLines(456, {Objectives = {}})

            assert.spy(line.label.SetText).was.not_called()
        end)
    end)

    local function _InitializePool()
        local co = coroutine.create(TrackerLinePool.Initialize)
        while coroutine.status(co) ~= "dead" do
            assert(coroutine.resume(co, {}))
        end
    end

    describe("quest item buttons", function()
        local TrackerLine, TrackerItemButton
        local originalLineNew, originalButtonNew, originalQuestLog, originalInCombatLockdown, originalTrackerEnabled

        before_each(function()
            TrackerLine = QuestieLoader:ImportModule("TrackerLine")
            TrackerItemButton = QuestieLoader:ImportModule("TrackerItemButton")
            originalLineNew, originalButtonNew = TrackerLine.New, TrackerItemButton.New
            originalQuestLog, originalInCombatLockdown = _G.C_QuestLog, _G.InCombatLockdown
            originalTrackerEnabled = Questie.db.profile.trackerEnabled
            Questie.db.profile.trackerEnabled = true
            TrackerLine.New = function() return {HookScript = function() end} end
            TrackerItemButton.New = spy.new(function() return {Hide = function() end} end)
            _G.C_QuestLog = {GetMaxNumQuestsCanAccept = function() return 2 end}
        end)

        after_each(function()
            TrackerLine.New, TrackerItemButton.New = originalLineNew, originalButtonNew
            _G.C_QuestLog, _G.InCombatLockdown = originalQuestLog, originalInCombatLockdown
            Questie.db.profile.trackerEnabled = originalTrackerEnabled
        end)

        it("defers secure buttons until the first layout after combat and reuses them", function()
            local inCombat = true
            _G.InCombatLockdown = function() return inCombat end
            _InitializePool()
            TrackerLinePool.ResetButtonsForChange()
            assert.spy(TrackerItemButton.New).was.not_called()

            inCombat = false
            TrackerLinePool.ResetButtonsForChange()
            local first = TrackerLinePool.GetNextItemButton()
            assert.is_not_nil(first)
            assert.is_not_nil(TrackerLinePool.GetNextItemButton())
            TrackerLinePool.ResetButtonsForChange()
            assert.are.equal(first, TrackerLinePool.GetNextItemButton())
            assert.spy(TrackerItemButton.New).was.called(2)
        end)
    end)

    describe("RefreshHighlight", function()
        local lines, originalTrackerLineNew, originalItemButtonNew, originalQuestLog

        local function _Hoverable(object)
            object.mouseOver = false
            object.visible = true
            function object:IsVisible() return self.visible end
            function object:IsMouseOver() return self.mouseOver end
            return object
        end

        local function _Line()
            local line = _Hoverable({alpha = 1})
            function line:SetAlpha(alpha) self.alpha = alpha end
            function line:HookScript(_, OnHide) line.onHide = OnHide end
            line.questFocus = _Hoverable({})
            line.playButton = _Hoverable({})
            line.expandQuest = _Hoverable({})
            -- Only zone headers show their expand zone button
            line.expandZone = _Hoverable({})
            line.expandZone.visible = false
            function line.expandZone:GetParent() return line end
            -- Lines belong to the scroll child, which has no expand zone button
            function line:GetParent() return {} end
            return line
        end

        before_each(function()
            Questie.db.profile.trackerDisableHoverFade = false
            lines = {}
            local TrackerLine = QuestieLoader:ImportModule("TrackerLine")
            local TrackerItemButton = QuestieLoader:ImportModule("TrackerItemButton")
            originalTrackerLineNew, originalItemButtonNew, originalQuestLog = TrackerLine.New, TrackerItemButton.New, _G.C_QuestLog
            TrackerLine.New = function()
                local line = _Line()
                lines[#lines + 1] = line
                return line
            end
            TrackerItemButton.New = function()
                local button = _Hoverable({Hide = function() end})
                function button:GetParent() return self.parent end
                return button
            end
            _G.C_QuestLog = {GetMaxNumQuestsCanAccept = function() return 1 end}

            dofile("Modules/Tracker/LinePool/TrackerQuestLogButton.lua")
            dofile("Modules/Tracker/LinePool/TrackerLinePool.lua")
            TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
            _InitializePool()
            local enabled = Questie.db.profile.trackerEnabled
            Questie.db.profile.trackerEnabled = true
            TrackerLinePool.ResetButtonsForChange()
            Questie.db.profile.trackerEnabled = enabled
            for _ = 1, 3 do
                TrackerLinePool.GetNextLine()
            end
        end)

        after_each(function()
            QuestieLoader:ImportModule("TrackerLine").New = originalTrackerLineNew
            QuestieLoader:ImportModule("TrackerItemButton").New = originalItemButtonNew
            _G.C_QuestLog = originalQuestLog
        end)

        it("should highlight the quest of the line now under the mouse after a redraw", function()
            local quest, otherQuest = {Id = 1}, {Id = 2}
            lines[1].Quest, lines[2].Quest, lines[3].Quest = quest, otherQuest, quest
            lines[2].alpha = 1
            lines[3].alpha = 0.5
            lines[3].mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.are_same({1, 0.5, 1}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
            assert.spy(TrackerQuestTooltip.Hide).was.called(1)
            assert.spy(TrackerQuestTooltip.Show).was.called_with(lines[3])
        end)

        it("should move the quest log button over the line now under the mouse after a redraw", function()
            local questLogButton = QuestieLoader:ImportModule("TrackerQuestLogButton")
            local originalAttach = questLogButton.Attach
            questLogButton.Attach = spy.new(function() end)
            lines[2].mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.spy(questLogButton.Attach).was.called_with(lines[2])
            questLogButton.Attach = originalAttach
        end)

        it("should clear the icon highlight when the tracker hides under the mouse", function()
            lines[1].onHide()

            assert.spy(QuestMapHover.ClearQuest).was.called_with("Tracker")
        end)

        it("should highlight the icons of the quest under the mouse after a redraw", function()
            lines[1].Quest = {Id = 123}
            lines[1].mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.spy(QuestMapHover.HighlightQuest).was.called_with(123, "Tracker")
        end)

        it("should highlight the quest of a line whose button is hovered outside the line frame", function()
            local quest, otherQuest = {Id = 1}, {Id = 2}
            lines[1].Quest, lines[2].Quest, lines[3].Quest = otherQuest, quest, otherQuest
            lines[2].expandQuest.mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.are_same({0.5, 1, 0.5}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
            assert.spy(TrackerQuestTooltip.Show).was.not_called()
        end)

        it("should highlight the quest of a line whose quest item button reaches into the next line", function()
            local quest, otherQuest = {Id = 1}, {Id = 2}
            lines[1].Quest, lines[2].Quest, lines[3].Quest = otherQuest, quest, otherQuest
            local button = TrackerLinePool.GetNextItemButton()
            button.parent = lines[2]
            button.mouseOver = true
            lines[3].mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.are_same({0.5, 1, 0.5}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
            assert.spy(TrackerQuestTooltip.Show).was.not_called()
        end)

        local function _ZoneLines()
            lines[1].expandZone.visible = true
            lines[1].expandZone.zoneId = "Elwynn Forest"
            lines[2].expandZone.zoneId = "Elwynn Forest"
            lines[3].expandZone.zoneId = "Westfall"
        end

        it("should highlight the zone of a hovered zone header after a redraw", function()
            _ZoneLines()
            lines[1].mouseOver = true
            lines[1].expandZone.mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.are_same({1, 1, 0.5}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
        end)

        it("should highlight the zone when only the zone header line below its button is hovered", function()
            _ZoneLines()
            lines[1].mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.are_same({1, 1, 0.5}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
        end)

        it("restores the tint of a bar under the stationary pointer even with hover fading disabled", function()
            local bar = QuestieLoader:ImportModule("TrackerBar")
            local original = bar.SetHovered
            local tint = spy.new(function() end)
            bar.SetHovered = tint
            Questie.db.profile.trackerDisableHoverFade = true
            lines[2].mode = "bar"
            lines[2].mouseOver = true
            TrackerLinePool.RefreshHighlight()
            bar.SetHovered = original

            assert.spy(tint).was.called_with(lines[2], true)
            assert.spy(tint).was.called(1)
        end)

        it("should keep a hovered line without a quest, like the bar of a group, bright and dim the others", function()
            lines[1].Quest, lines[3].Quest = {Id = 1}, {Id = 2}
            lines[2].mouseOver = true

            TrackerLinePool.RefreshHighlight()

            assert.are_same({0.5, 1, 0.5}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
        end)

        it("should remove a stale highlight when the mouse is over no line", function()
            lines[1].alpha, lines[2].alpha, lines[3].alpha = 0.5, 1, 0.5

            TrackerLinePool.RefreshHighlight()

            assert.are_same({1, 1, 1}, {lines[1].alpha, lines[2].alpha, lines[3].alpha})
            assert.spy(TrackerQuestTooltip.Hide).was.called(1)
            assert.spy(TrackerQuestTooltip.Show).was.not_called()
        end)
    end)

    describe("quest hover highlight", function()
        it("should highlight the hovered quest's icons even when hover fading is disabled", function()
            Questie.db.profile.trackerDisableHoverFade = true

            TrackerLinePool.OnHighlightEnter({Quest = {Id = 7}})

            assert.spy(QuestMapHover.HighlightQuest).was.called_with(7, "Tracker")
        end)

        it("should clear the icon highlight for a line without a quest", function()
            TrackerLinePool.OnHighlightEnter({Recipe = {}})

            assert.spy(QuestMapHover.HighlightQuest).was.not_called()
            assert.spy(QuestMapHover.ClearQuest).was.called_with("Tracker")
        end)

        it("should clear the icon highlight when the pointer leaves the line", function()
            TrackerLinePool.OnHighlightLeave()

            assert.spy(QuestMapHover.ClearQuest).was.called_with("Tracker")
        end)
    end)

    describe("bar lines", function()
        local lines, originalTrackerLineNew, originalItemButtonNew, originalQuestLog, originalTrackerEnabled

        before_each(function()
            lines = {}
            local TrackerLine = QuestieLoader:ImportModule("TrackerLine")
            local TrackerItemButton = QuestieLoader:ImportModule("TrackerItemButton")
            originalTrackerLineNew, originalItemButtonNew, originalQuestLog = TrackerLine.New, TrackerItemButton.New, _G.C_QuestLog
            originalTrackerEnabled = Questie.db.profile.trackerEnabled
            TrackerLine.New = function()
                local line = {
                    label = {}, HookScript = function() end, Hide = function() end,
                    expandZone = {}, expandQuest = {}, playButton = {Hide = function() end},
                    criteriaMark = {SetCriteria = function() end, Hide = function() end},
                }
                lines[#lines + 1] = line
                return line
            end
            TrackerItemButton.New = function() return {Hide = function() end} end
            _G.C_QuestLog = {GetMaxNumQuestsCanAccept = function() return 1 end}
            Questie.db.profile.trackerEnabled = true

            dofile("Modules/Tracker/LinePool/TrackerLinePool.lua")
            TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
            local co = coroutine.create(TrackerLinePool.Initialize)
            while coroutine.status(co) ~= "dead" do
                assert(coroutine.resume(co, {}))
            end
        end)

        after_each(function()
            QuestieLoader:ImportModule("TrackerLine").New = originalTrackerLineNew
            QuestieLoader:ImportModule("TrackerItemButton").New = originalItemButtonNew
            _G.C_QuestLog = originalQuestLog
            Questie.db.profile.trackerEnabled = originalTrackerEnabled
        end)

        it("releases a summary when hiding unused lines without a new layout", function()
            ---@type TrackerBar
            local bar = QuestieLoader:ImportModule("TrackerBar")
            local hide = stub(bar, "Hide", function() end)
            lines[1].mode, lines[1].barGroupName = "bar", "Duskwood"

            TrackerLinePool.HideUnusedLines()

            assert.spy(hide).was.called_with(match.is_ref(lines[1]))
            assert.is_nil(lines[1].barGroupName)
            hide:revert()
        end)

        it("releases only the active bars before their lines are reused", function()
            ---@type TrackerBar
            local bar = QuestieLoader:ImportModule("TrackerBar")
            local hide = stub(bar, "Hide", function() end)
            lines[1].mode, lines[2].mode = "quest", "bar"
            lines[2].barGroupName = "Duskwood"

            TrackerLinePool.ResetLinesForChange()
            TrackerLinePool.ResetLinesForChange()

            assert.spy(hide).was.called(1)
            assert.spy(hide).was.called_with(match.is_ref(lines[2]))
            assert.is_nil(lines[2].barGroupName)
            hide:revert()
        end)
    end)

    it("dismisses a hover before resetting the line pool", function()
        local enabled = Questie.db.profile.trackerEnabled
        Questie.db.profile.trackerEnabled = true
        TrackerLinePool.ResetLinesForChange()
        Questie.db.profile.trackerEnabled = enabled
        assert.spy(TrackerQuestTooltip.Hide).was.called(1)
    end)

    it("should move the quest log button away before resetting the line pool", function()
        local questLogButton = QuestieLoader:ImportModule("TrackerQuestLogButton")
        local originalDetach = questLogButton.Detach
        questLogButton.Detach = spy.new(function() end)
        local enabled = Questie.db.profile.trackerEnabled
        Questie.db.profile.trackerEnabled = true

        TrackerLinePool.ResetLinesForChange()

        Questie.db.profile.trackerEnabled = enabled
        assert.spy(questLogButton.Detach).was.called(1)
        questLogButton.Detach = originalDetach
    end)

    it("should not expose UpdateQuestTitleLines, which Spoken uses to inject its own tracker play buttons", function()
        assert.is_nil(TrackerLinePool.UpdateQuestTitleLines)
    end)
end)
