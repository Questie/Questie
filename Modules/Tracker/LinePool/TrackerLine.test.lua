dofile("setupTests.lua")

describe("TrackerLine untrack click", function()
    local originals
    local tracker, compat, TrackerLine

    local function _HookableButton()
        local button = {hooks = {}}
        function button:HookScript(name, callback)
            self.hooks[name] = callback
        end
        return button
    end

    before_each(function()
        originals = {
            CreateFrame = _G.CreateFrame,
            QuestLogExFrame = _G.QuestLogExFrame,
            ClassicQuestLog = _G.ClassicQuestLog,
            QuestLogFrame = _G.QuestLogFrame,
            QuestMapFrame = _G.QuestMapFrame,
            ChatEdit_GetActiveWindow = _G.ChatEdit_GetActiveWindow,
            ChatEdit_InsertLink = _G.ChatEdit_InsertLink,
            IsShiftKeyDown = _G.IsShiftKeyDown,
            IsControlKeyDown = _G.IsControlKeyDown,
            IsAltKeyDown = _G.IsAltKeyDown,
        }
        _G.QuestLogExFrame = nil
        _G.ClassicQuestLog = nil
        _G.QuestLogFrame = nil
        _G.QuestMapFrame = {IsShown = function() return true end}
        _G.ChatEdit_GetActiveWindow = function() return nil end
        _G.CreateFrame = function(...)
            local frame = originals.CreateFrame(...)
            frame.EnableMouse = function() end
            frame.RegisterForDrag = function() end
            local createFontString = frame.CreateFontString
            frame.CreateFontString = function(...)
                local font = createFontString(...)
                font.SetJustifyH = function() end
                font.SetJustifyV = function() end
                return font
            end
            return frame
        end
        Questie.db = {profile = {trackerbindUntrack = "left"}}
        QuestieLoader:ImportModule("QuestieMenuBuilder").IsOpen = function() return false end
        QuestieLoader:ImportModule("AchievementCriteriaCheckmark").New = function() return {} end
        QuestieLoader:ImportModule("ExpandZoneButton").New = function() return {} end
        QuestieLoader:ImportModule("VoiceOverPlayButton").New = _HookableButton
        QuestieLoader:ImportModule("SpokenPlayButton").New = _HookableButton
        QuestieLoader:ImportModule("TrackerUtils").IsSpokenLoaded = function() return false end
        QuestieLoader:ImportModule("ExpandQuestButton").New = _HookableButton
        QuestieLoader:ImportModule("QuestFocusButton").New = _HookableButton
        local tooltip = QuestieLoader:ImportModule("TrackerQuestTooltip")
        tooltip.Show, tooltip.Hide = spy.new(function() end), spy.new(function() end)
        local fade = QuestieLoader:ImportModule("TrackerFadeTicker")
        fade.Unfade, fade.Fade = spy.new(function() end), spy.new(function() end)
        tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.UntrackQuestId = spy.new(function() end)
        compat = QuestieLoader:ImportModule("QuestieCompat")
        compat.QuestLog_Update = spy.new(function() end)
        QuestieLoader:ImportModule("TrackerUtils").IsTomTomAvailable = function() return false end
        dofile("Modules/Tracker/TrackerShortcuts.lua")
        dofile("Modules/Tracker/LinePool/TrackerQuestLogButton.lua")
        dofile("Modules/Tracker/LinePool/TrackerLine.lua")
        TrackerLine = QuestieLoader:ImportModule("TrackerLine")
    end)

    after_each(function()
        _G.CreateFrame = originals.CreateFrame
        _G.QuestLogExFrame = originals.QuestLogExFrame
        _G.ClassicQuestLog = originals.ClassicQuestLog
        _G.QuestLogFrame = originals.QuestLogFrame
        _G.QuestMapFrame = originals.QuestMapFrame
        _G.ChatEdit_GetActiveWindow = originals.ChatEdit_GetActiveWindow
        _G.ChatEdit_InsertLink = originals.ChatEdit_InsertLink
        _G.IsShiftKeyDown = originals.IsShiftKeyDown
        _G.IsControlKeyDown = originals.IsControlKeyDown
        _G.IsAltKeyDown = originals.IsAltKeyDown
    end)

    local function _HoldControl()
        _G.IsControlKeyDown = function() return true end
    end

    local function _HoldShift()
        _G.IsShiftKeyDown = function() return true end
    end

    it("uses the same font for quest titles as for the compact rows", function()
        local layout = QuestieLoader:ImportModule("TrackerLayout")
        layout.GetQuestTitleFont = function() return "quest font", 14, "OUTLINE" end
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line.label.SetFont = spy.new(function() end)
        line.label.SetHeight = spy.new(function() end)

        line:SetMode("quest")

        assert.spy(line.label.SetFont).was.called_with(line.label, "quest font", 14, "OUTLINE")
        assert.spy(line.label.SetHeight).was.called_with(line.label, 14)
    end)

    it("opens the clicked quest's diagram with the configured shortcut", function()
        local open = spy.new(function() end)
        TrackerLine.Initialize(open)
        Questie.db.profile.trackerbindShowChainDiagram = "altleft"
        Questie.db.profile.trackerbindSetTomTom = "ctrlleft"
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line.Quest = {Id = 783}
        line:SetOnClick("quest")
        _HoldControl()

        line.scripts.OnClick(line, "LeftButton")
        assert.spy(open).was.not_called()
        _G.IsControlKeyDown = function() return false end
        _G.IsAltKeyDown = function() return true end
        line.scripts.OnClick(line, "LeftButton")
        assert.spy(open).was.called_with(783)
    end)

    it("should highlight the quest while hovering a button in front of the title", function()
        local onEnter, onLeave = spy.new(function() end), spy.new(function() end)
        local line = TrackerLine.New(1, {}, nil, onEnter, onLeave, function() end)

        for count, button in ipairs({line.questFocus, line.playButton, line.expandQuest}) do
            button.hooks.OnEnter()
            button.hooks.OnLeave()

            assert.spy(onEnter).was.called(count)
            assert.spy(onLeave).was.called(count)
        end
        assert.spy(onEnter).was.called_with(line)
        assert.spy(onLeave).was.called_with(line)
        assert.spy(QuestieLoader:ImportModule("TrackerQuestTooltip").Show).was.not_called()
    end)

    it("shows and hides the quest tooltip without replacing hover or fade callbacks", function()
        local onEnter, onLeave = spy.new(function() end), spy.new(function() end)
        local line = TrackerLine.New(1, {}, nil, onEnter, onLeave, function() end)
        local tooltip = QuestieLoader:ImportModule("TrackerQuestTooltip")
        local fade = QuestieLoader:ImportModule("TrackerFadeTicker")

        line.scripts.OnEnter(line)
        assert.spy(onEnter).was.called_with(line)
        assert.spy(fade.Unfade).was.called(1)
        assert.spy(tooltip.Show).was.called_with(line)
        line.scripts.OnLeave(line)
        assert.spy(onLeave).was.called_with(line)
        assert.spy(fade.Fade).was.called(1)
        assert.spy(tooltip.Hide).was.called_with(line)
        line.scripts.OnHide(line)
        assert.spy(tooltip.Hide).was.called(2)
    end)

    it("should move the quest log button over the line on enter and keep the hover while the mouse is on the button", function()
        local questLogButton = QuestieLoader:ImportModule("TrackerQuestLogButton")
        local originalAttach, originalIsHovering = questLogButton.Attach, questLogButton.IsHovering
        local hovering = false
        questLogButton.Attach = spy.new(function() end)
        questLogButton.IsHovering = function() return hovering end
        local onEnter, onLeave = spy.new(function() end), spy.new(function() end)
        local line = TrackerLine.New(1, {}, nil, onEnter, onLeave, function() end)

        line.scripts.OnEnter(line)
        hovering = true
        line.scripts.OnLeave(line)

        assert.spy(questLogButton.Attach).was.called_with(line)
        assert.spy(onLeave).was_not.called()

        hovering = false
        line.scripts.OnLeave(line)
        assert.spy(onLeave).was.called_with(line)
        questLogButton.Attach, questLogButton.IsHovering = originalAttach, originalIsHovering
    end)

    describe("map preview", function()
        local MapPreview, FadeTicker, saved, line, started, ended

        before_each(function()
            MapPreview, FadeTicker = QuestieLoader:ImportModule("MapPreview"), QuestieLoader:ImportModule("TrackerFadeTicker")
            saved = {start = MapPreview.Start, finish = MapPreview.End, unfade = FadeTicker.Unfade, fade = FadeTicker.Fade}
            started, ended = {}, {}
            MapPreview.Start = function(questId, objectiveIndex)
                local preview = {questId = questId, objectiveIndex = objectiveIndex}
                started[#started + 1] = preview
                return preview
            end
            MapPreview.End = function(preview) ended[#ended + 1] = preview end
            FadeTicker.Unfade, FadeTicker.Fade = function() end, function() end
            line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line.mode = "objective"
        end)

        after_each(function()
            MapPreview.Start, MapPreview.End = saved.start, saved.finish
            FadeTicker.Unfade, FadeTicker.Fade = saved.unfade, saved.fade
        end)

        it("previews a hovered quest objective until the cursor leaves, even after the line is reused", function()
            line:SetQuest({Id = 42})
            line:SetObjective({Index = 1, NativeIndex = 3, questId = 42})
            line.scripts.OnEnter(line)
            assert.are.same({{questId = 42, objectiveIndex = 3}}, started)

            -- A tracker rebuild reassigns the pooled line before the cursor leaves.
            line:SetQuest({Id = 99})
            line:SetObjective({Index = 1, NativeIndex = 1, questId = 99})
            line.scripts.OnLeave(line)
            assert.are.same({started[1]}, ended)
            line.scripts.OnLeave(line)
            assert.are.equal(1, #ended)
        end)

        it("previews a hovered quest title's every objective until the cursor leaves", function()
            line.mode = "quest"
            line:SetQuest({Id = 42})
            line.scripts.OnEnter(line)
            assert.are.same({{questId = 42}}, started)

            line:SetQuest({Id = 99})
            line.scripts.OnLeave(line)
            assert.are.same({started[1]}, ended)
        end)

        it("previews what a line shows now when the tracker starts it after a redraw, until the cursor leaves", function()
            line:SetQuest({Id = 42})
            line:SetObjective({Index = 1, NativeIndex = 3, questId = 42})
            line.scripts.OnEnter(line)

            line:SetQuest({Id = 99})
            line:SetObjective({Index = 1, NativeIndex = 1, questId = 99})
            TrackerLine.StartPreview(line)
            assert.are.same({{questId = 42, objectiveIndex = 3}, {questId = 99, objectiveIndex = 1}}, started)
            assert.are.same({started[1]}, ended)

            line.scripts.OnLeave(line)
            assert.are.same({started[1], started[2]}, ended)
        end)

        it("ends its preview when the tracker ends it, which the cursor leaving then does not end again", function()
            line:SetQuest({Id = 42})
            line:SetObjective({Index = 1, NativeIndex = 3, questId = 42})
            line.scripts.OnEnter(line)

            TrackerLine.EndPreview(line)
            TrackerLine.EndPreview(line)
            line.scripts.OnLeave(line)

            assert.are.same({started[1]}, ended)
        end)

        it("ends an earlier preview a missed OnLeave left before starting the next", function()
            line:SetQuest({Id = 42})
            line:SetObjective({Index = 1, NativeIndex = 3, questId = 42})
            line.scripts.OnEnter(line)
            line.scripts.OnEnter(line)
            assert.are.equal(2, #started)
            assert.are.same({started[1]}, ended)
        end)

        it("ends its preview as the line hides under the cursor, which gets no OnLeave", function()
            line:SetQuest({Id = 42})
            line:SetObjective({Index = 1, NativeIndex = 3, questId = 42})
            line.scripts.OnEnter(line)
            line.scripts.OnHide(line)
            assert.are.same({started[1]}, ended)
            line.scripts.OnLeave(line)
            assert.are.equal(1, #ended)
        end)

        it("previews the whole quest from its line without an objective, such as its Quest Complete!", function()
            line:SetOnClick("quest")
            line:SetQuest({Id = 42})
            line:SetObjective(nil)
            line.scripts.OnEnter(line)
            assert.are.same({{questId = 42}}, started)

            line.scripts.OnLeave(line)
            assert.are.same({started[1]}, ended)
        end)

        it("does not preview achievement or scenario lines", function()
            line:SetOnClick("achieve")
            line:SetQuest({Id = 42}) -- An achievement line's Quest is its achievement.
            line:SetObjective(nil)
            line.scripts.OnEnter(line)
            line:SetOnClick("quest")
            line:SetObjective({Index = 1}) -- Scenario criteria belong to no quest.
            line.scripts.OnEnter(line)
            line.scripts.OnLeave(line)
            assert.are.same({}, started)
        end)
    end)

    it("links a Blizzard-only quest through its display data on Shift + Left Click while the chat input is open, over that click's shortcut", function()
        Questie.db.profile.trackerbindUntrack = "shiftleft"
        local quest = {Id = 91741, name = "Nibbled-On Book"}
        local data = QuestieLoader:ImportModule("TrackerData")
        data.GetQuestLink = spy.new(function() return "[Nibbled-On Book]" end)
        _G.ChatEdit_GetActiveWindow = function() return {} end
        _G.ChatEdit_InsertLink = spy.new(function() end)
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line:SetQuest(quest)
        line:SetOnClick("quest")
        _HoldShift()
        line.scripts.OnClick(line, "LeftButton")
        assert.spy(data.GetQuestLink).was.called_with(quest)
        assert.spy(ChatEdit_InsertLink).was.called_with("[Nibbled-On Book]")
        assert.spy(tracker.UntrackQuestId).was.not_called()
    end)

    it("untracks with the untrack shortcut instead of linking while the chat input is open", function()
        _G.ChatEdit_GetActiveWindow = function() return {} end
        _G.ChatEdit_InsertLink = spy.new(function() end)
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line:SetQuest({Id = 783})
        line:SetOnClick("quest")

        line.scripts.OnClick(line, "LeftButton")

        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 783)
        assert.spy(ChatEdit_InsertLink).was.not_called()
    end)

    it("routes ctrl-click navigation through the current-eligibility command", function()
        local utils = QuestieLoader:ImportModule("TrackerUtils")
        utils.IsTomTomAvailable = function() return true end
        Questie.db.profile.trackerbindSetTomTom = "ctrlleft"
        utils.SetQuestTomTomTarget = spy.new(function() return false end)
        local original = {Id = 100}
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line:SetQuest({Id = 100, enrichment = original})
        line:SetOnClick("quest")

        _HoldControl()
        line.scripts.OnClick(line, "LeftButton")

        assert.spy(utils.SetQuestTomTomTarget).was.called_with(100, original)
        assert.spy(tracker.UntrackQuestId).was.not_called()
    end)

    it("lets another shortcut on the TomTom click run while TomTom is not loaded", function()
        local utils = QuestieLoader:ImportModule("TrackerUtils")
        Questie.db.profile.trackerbindSetTomTom = "ctrlleft"
        Questie.db.profile.trackerbindUntrack = "ctrlleft"
        utils.SetQuestTomTomTarget = spy.new(function() return false end)
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line:SetQuest({Id = 783})
        line:SetOnClick("quest")

        _HoldControl()
        line.scripts.OnClick(line, "LeftButton")

        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 783)
        assert.spy(utils.SetQuestTomTomTarget).was.not_called()
    end)

    describe("plain and modified clicks", function()
        local utils

        before_each(function()
            utils = QuestieLoader:ImportModule("TrackerUtils")
            utils.ShowQuestLog = spy.new(function() end)
            Questie.db.profile.trackerbindUntrack = "left"
            Questie.db.profile.trackerbindOpenQuestLog = "ctrlleft"
        end)

        it("should run only the Left Click shortcut on a Left Click", function()
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 783})
            line:SetOnClick("quest")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 783)
            assert.spy(utils.ShowQuestLog).was.not_called()
        end)

        it("should run only the Ctrl + Left Click shortcut on a Ctrl + Left Click, although Left Click is checked first", function()
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 783})
            line:SetOnClick("quest")

            _HoldControl()
            line.scripts.OnClick(line, "LeftButton")

            assert.spy(utils.ShowQuestLog).was.called(1)
            assert.spy(tracker.UntrackQuestId).was.not_called()
        end)
    end)

    it("untracks without a legacy quest-log frame", function()
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line:SetQuest({Id = 783})
        line:SetOnClick("quest")
        line.scripts.OnClick(line, "LeftButton")
        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 783)
        assert.spy(compat.QuestLog_Update).was.not_called()
    end)

    describe("share click", function()
        local utils

        before_each(function()
            Questie.db.profile.trackerbindShareQuest = "shiftleft"
            _G.IsShiftKeyDown = function() return true end
            utils = QuestieLoader:ImportModule("TrackerUtils")
            utils.CanShareQuest = function() return true end
            utils.ShareQuest = spy.new(function() end)
            _G.ChatEdit_GetActiveWindow = function() return nil end
        end)

        it("should share the quest", function()
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 783})
            line:SetOnClick("quest")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(utils.ShareQuest).was.called_with(783)
            assert.spy(tracker.UntrackQuestId).was.not_called()
        end)

        it("should do nothing when the quest can not be shared", function()
            utils.CanShareQuest = function() return false end
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 783})
            line:SetOnClick("quest")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(utils.ShareQuest).was.not_called()
            assert.spy(tracker.UntrackQuestId).was.not_called()
        end)

        it("should link the quest to chat while the chat input is open", function()
            local data = QuestieLoader:ImportModule("TrackerData")
            data.GetQuestLink = function() return "[A Threat Within]" end
            _G.ChatEdit_GetActiveWindow = function() return {} end
            _G.ChatEdit_InsertLink = spy.new(function() end)
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 783})
            line:SetOnClick("quest")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(ChatEdit_InsertLink).was.called_with("[A Threat Within]")
            assert.spy(utils.ShareQuest).was.not_called()
        end)
    end)

    it("should share the quest with a share shortcut without Shift, even while the chat input is open", function()
        Questie.db.profile.trackerbindShareQuest = "altleft"
        _G.IsAltKeyDown = function() return true end
        local utils = QuestieLoader:ImportModule("TrackerUtils")
        utils.CanShareQuest = function() return true end
        utils.ShareQuest = spy.new(function() end)
        _G.ChatEdit_GetActiveWindow = function() return {} end
        _G.ChatEdit_InsertLink = spy.new(function() end)
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
        line:SetQuest({Id = 783})
        line:SetOnClick("quest")

        line.scripts.OnClick(line, "LeftButton")

        assert.spy(utils.ShareQuest).was.called_with(783)
        assert.spy(ChatEdit_InsertLink).was.not_called()
    end)

    describe("achievement click", function()
        local achievements, originalGetAchievementLink

        before_each(function()
            achievements = QuestieLoader:ImportModule("AchievementTracking")
            achievements.IsTracked = function() return true end
            achievements.Untrack = spy.new(function() end)
            originals.AchievementFrame = _G.AchievementFrame
            _G.AchievementFrame = {}
            originalGetAchievementLink = _G.GetAchievementLink
            _G.GetAchievementLink = function(id) return "[Achievement " .. id .. "]" end
        end)

        after_each(function()
            _G.AchievementFrame = originals.AchievementFrame
            _G.GetAchievementLink = originalGetAchievementLink
        end)

        it("redraws the tracker when the untrack shortcut removes an achievement", function()
            tracker.QueueUpdate = spy.new(function() end)
            compat.AchievementFrameAchievements_ForceUpdate = function() end
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 42})
            line:SetOnClick("achieve")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(achievements.Untrack).was.called_with(42)
            assert.spy(tracker.QueueUpdate).was.called_with()
        end)

        it("should link the achievement on Shift + Left Click while the chat input is open, although no shortcut has that click", function()
            _G.ChatEdit_GetActiveWindow = function() return {} end
            _G.ChatEdit_InsertLink = spy.new(function() end)
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 42})
            line:SetOnClick("achieve")

            _HoldShift()
            line.scripts.OnClick(line, "LeftButton")

            assert.spy(ChatEdit_InsertLink).was.called_with("[Achievement 42]")
            assert.spy(achievements.Untrack).was.not_called()
        end)
    end)

    it("should light a bar up while the mouse is over it, and only a bar", function()
        local bar = QuestieLoader:ImportModule("TrackerBar")
        local originalSetHovered = bar.SetHovered
        local hovered = {}
        bar.SetHovered = function(line, isHovered) hovered[#hovered + 1] = {line, isHovered} end
        local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)

        line.mode = "bar"
        line.scripts.OnEnter(line)
        line.scripts.OnLeave(line)
        line.mode = "quest"
        line.scripts.OnEnter(line)
        line.scripts.OnLeave(line)

        assert.are.same({{line, true}, {line, false}}, hovered)
        bar.SetHovered = originalSetHovered
    end)

    describe("bar click", function()
        local summary, originalToggle, originalQueueUpdate

        before_each(function()
            summary = QuestieLoader:ImportModule("DistantQuestSummary")
            originalToggle, originalQueueUpdate = summary.Toggle, tracker.QueueUpdate
            summary.Toggle = spy.new(function() end)
            tracker.QueueUpdate = spy.new(function() end)
        end)

        after_each(function()
            summary.Toggle, tracker.QueueUpdate = originalToggle, originalQueueUpdate
        end)

        local function _BarLine(groupName)
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line.mode = "bar"
            line.barGroupName = groupName
            line:SetOnClick("bar")
            return line
        end

        it("should show or hide the quests behind the bar of its group and redraw the tracker", function()
            local line = _BarLine("Duskwood")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(summary.Toggle).was.called_with("Duskwood")
            assert.spy(tracker.QueueUpdate).was.called_with()
        end)

        it("should do nothing on a right click", function()
            local line = _BarLine("Duskwood")

            line.scripts.OnClick(line, "RightButton")

            assert.spy(summary.Toggle).was.not_called()
        end)

        it("should do nothing on a former bar line that became a header, which keeps the click handler", function()
            local line = _BarLine("Duskwood")
            line.mode = "zone"

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(summary.Toggle).was.not_called()
        end)
    end)

    describe("recipe click", function()
        local recipes

        before_each(function()
            recipes = QuestieLoader:ImportModule("TrackerRecipes")
            recipes.Untrack = spy.new(function() end)
            recipes.OpenRecipe = spy.new(function() end)
            recipes.GetLink = spy.new(function() return "[Charred Wolf Meat]" end)
        end)

        it("should untrack the recipe", function()
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetRecipe({Id = 2538})
            line:SetOnClick("recipe")

            line.scripts.OnClick(line, "LeftButton")

            assert.spy(recipes.Untrack).was.called_with(2538)
            assert.spy(tracker.UntrackQuestId).was.not_called()
        end)

        it("should insert the recipe link into the chat on Shift + Left Click while the chat input is open", function()
            _G.ChatEdit_GetActiveWindow = function() return {} end
            _G.ChatEdit_InsertLink = spy.new(function() end)
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetRecipe({Id = 2538})
            line:SetOnClick("recipe")

            _HoldShift()
            line.scripts.OnClick(line, "LeftButton")

            assert.spy(ChatEdit_InsertLink).was.called_with("[Charred Wolf Meat]")
            assert.spy(recipes.Untrack).was.not_called()
        end)

        it("should open the recipe", function()
            Questie.db.profile.trackerbindOpenQuestLog = "ctrlleft"
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetRecipe({Id = 2538})
            line:SetOnClick("recipe")

            _HoldControl()
            line.scripts.OnClick(line, "LeftButton")

            assert.spy(recipes.OpenRecipe).was.called_with(2538)
            assert.spy(recipes.Untrack).was.not_called()
        end)

        it("should clear quest data when a recipe is set", function()
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetQuest({Id = 783})

            line:SetRecipe({Id = 2538})

            assert.is_nil(line.Quest)
            assert.are_same({Id = 2538}, line.Recipe)
        end)

        it("should clear recipe data when a quest is set", function()
            local line = TrackerLine.New(1, {}, nil, function() end, function() end, function() end)
            line:SetRecipe({Id = 2538})

            line:SetQuest({Id = 783})

            assert.is_nil(line.Recipe)
        end)
    end)
end)
