dofile("setupTests.lua")

describe("GamepadTracker", function()
    local globals = {"CreateFrame", "InputUtil", "C_GamePad", "EventUtil", "GamepadMainActionBarFrame", "GamepadSharedUtility",
        "GamepadMode", "WorldMapFrame", "ObjectiveTrackerFrame", "GetCurrentKeyBoardFocus", "InCombatLockdown", "C_QuestLog",
        "TRACK_QUEST", "Constants"}
    local saved, previousStarted, previousChar, previousProfile
    local driver, input, shortcut, combat, held, map, visible, dialog, display
    local pool, tracker, section, focus, hover, utils, quests, lines, first, second, third

    local function _Quest(id)
        local quest = {Id = id, name = "Quest " .. id, Objectives = {}, IsComplete = function() return 0 end}
        quests[id] = quest
        return quest
    end

    local function _Line(quest, mode, objective)
        return {
            mode = mode, onClickMode = "quest", Quest = quest, Objective = objective,
            IsShown = function() return true end, GetHeight = function() return 15 end,
        }
    end

    local function _Frame()
        local frame = {shown = true}
        function frame:SetScript(name, fn) self[name] = fn end
        function frame:RegisterEvent(event) self[event] = true end
        function frame:UnregisterAllEvents() end
        function frame:EnableGamePadButton() assert.is_false(combat) end
        function frame:Show() self.shown = true end
        function frame:Hide() self.shown = false end
        return frame
    end

    local function _Open()
        shortcut(nil, "LeftButton", true)
        driver:OnUpdate()
    end

    local function _Press(button)
        assert.is_true(input.shown)
        input:OnGamePadButtonDown(button)
    end

    before_each(function()
        saved = {}
        for _, name in ipairs(globals) do saved[name] = _G[name] end
        previousStarted, previousChar, previousProfile = Questie.started, Questie.db.char, Questie.db.profile
        Questie.started = true
        Questie.db.char = {isTrackerExpanded = true, collapsedQuests = {}}
        Questie.db.profile = {trackerEnabled = true}

        driver, input, shortcut, display, dialog = nil, nil, nil, nil, nil
        combat, held, map, visible = false, false, false, true
        _G.CreateFrame = function()
            if not driver then driver = _Frame() return driver end
            input = _Frame()
            return input
        end
        _G.InputUtil = {IsGamepadUIEnabled = function() return true end}
        _G.GetCurrentKeyBoardFocus = function() end
        _G.GamepadMode = {FrameControlsManager = {isUIFocused = false}}
        _G.GamepadSharedUtility = {InputBindingManager = {IsOnlyCoreBindingSetActive = function() return true end}}
        _G.InCombatLockdown = function() return combat end
        _G.WorldMapFrame = {IsShown = function() return map end}
        _G.ObjectiveTrackerFrame = {IsShown = function() return false end}
        _G.C_GamePad = {GetDeviceMappedState = function() return {buttons = {false, held}} end}
        _G.C_QuestLog = {
            AddQuestWatch = spy.new(function() end), GetNumQuestWatches = function() return 1 end,
            GetLogIndexForQuestID = function(id) if id == 33 then return 6 end end,
        }
        _G.Constants = {QuestWatchConsts = {MAX_QUEST_WATCHES = 10}}
        _G.TRACK_QUEST = "Track Quest"
        _G.EventUtil = {ContinueOnAddOnLoaded = function(name, fn)
            assert.are.equal("Blizzard_GamepadActionBars", name)
            fn()
        end}
        local button = {HookScript = function(_, script, fn)
            assert.are.equal("PostClick", script)
            shortcut = fn
        end}
        _G.GamepadMainActionBarFrame = {PageUnit = {ShortcutsActionBar = {dpadTopButton = button}}}

        quests = {}
        first, second, third = _Quest(93), _Quest(7), _Quest(33)
        local completed = {NativeIndex = 2, Completed = true}
        local objective = {NativeIndex = 4, Description = "Get the item"}
        first.Objectives = {completed, objective}
        lines = {_Line(nil, "zone"), _Line(first, "quest"), _Line(first, "objective"), _Line(first, "objective", completed),
            _Line(first, "objective", objective), _Line(second, "quest"), _Line(third, "quest")}
        local data = QuestieLoader:ImportModule("TrackerData")
        data.GetQuest = function(id) return quests[id] end
        data.GetQuests = function() return quests end
        data.ContainsQuest = function(id) return quests[id] ~= nil end
        data.RefreshQuest = data.GetQuest
        pool = QuestieLoader:ImportModule("TrackerLinePool")
        pool.GetLine = function(i) return lines[i] end
        pool.GetHighestIndex = function() return #lines end
        pool.layoutRevision = 1
        tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.started = true
        tracker.IsTrackedByQuestie = function(id) return id ~= 33 end
        tracker.UntrackQuestId = spy.new(function() end)
        tracker.AQW_Insert = spy.new(function() end)
        tracker.Update = spy.new(function() end)
        tracker.QueueUpdate = spy.new(function() end)
        section = QuestieLoader:ImportModule("QuestSection")
        section.showAll = false
        focus = QuestieLoader:ImportModule("QuestFocus")
        focus.IsFocused = function() return false end
        focus.ToggleFocus = spy.new(function() end)
        local scroll = {GetHeight = function() return 80 end}
        QuestieLoader:ImportModule("TrackerQuestFrame").questFrame = {ScrollFrame = scroll, IsVisible = function() return visible end}
        local view = QuestieLoader:ImportModule("GamepadTrackerView")
        view.Show = function(_, model) display = model end
        view.Hide = function() display = nil end
        local fade = QuestieLoader:ImportModule("TrackerFadeTicker")
        fade.Fade, fade.Unfade = function() end, function() end
        hover = QuestieLoader:ImportModule("QuestMapHover")
        hover.SOURCE_GAMEPAD = "Gamepad"
        hover.HighlightQuest, hover.ClearQuest = spy.new(function() end), spy.new(function() end)
        QuestieLoader:ImportModule("QuestieCombatQueue").Queue = function(_, fn) fn() end
        local popup = QuestieLoader:ImportModule("QuestiePopup")
        popup.Dialogs, popup.GetTopDialog = {}, function() return dialog end
        QuestieLoader:ImportModule("QuestieMenuBuilder").IsOpen = function() return false end
        QuestieLoader:ImportModule("QuestieOptionsEngine").IsShown = function() return false end
        QuestieLoader:ImportModule("QuestieJourney").IsShown = function() return false end
        utils = QuestieLoader:ImportModule("TrackerUtils")
        utils.CanShareQuest, utils.IsTomTomAvailable = function() return false end, function() return false end
        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/TrackerMapEligibility.lua")
        dofile("Modules/Tracker/LinePool/TrackerMenu.lua")
        dofile("Modules/Tracker/GamepadTracker.lua")
        QuestieLoader:ImportModule("GamepadTracker").Initialize()
    end)

    after_each(function()
        Questie.started, Questie.db.char, Questie.db.profile = previousStarted, previousChar, previousProfile
        for _, name in ipairs(globals) do _G[name] = saved[name] end
    end)

    it("waits for the opening buttons to be released, then exits without leaving a listener or highlight", function()
        held = true
        _Open()
        assert.is_false(input.shown)
        held = false
        driver:OnUpdate()
        assert.are.equal(93, display.row.quest.Id)
        assert.are.equal(3, display.count)
        _Press("PAD2")
        assert.is_nil(display)
        assert.is_false(driver.shown)
        assert.is_false(input.shown)
        assert.spy(hover.ClearQuest).was.called_with("Gamepad")
        shortcut(nil, "LeftButton", false)
        assert.is_false(driver.shown)
    end)

    it("uses display order, skips timer and completed rows, and previews only the selected objective", function()
        first.Objectives[2].enrichment = {Index = 4, spawnList = {{}}}
        first.enrichment = {Id = 93}
        _Open()
        _Press("PADDRIGHT")
        assert.are.equal(4, display.row.nativeIndex)
        assert.spy(hover.HighlightQuest).was.called_with(93, "Gamepad", first.Objectives[2].enrichment)
        _Press("PADDLEFT")
        assert.is_nil(display.row.objective)
        _Press("PADDDOWN")
        assert.are.equal(7, display.row.quest.Id)
        assert.spy(focus.ToggleFocus).was.not_called()
        _Press("PAD1")
        assert.spy(focus.ToggleFocus).was.called_with(7, nil)
    end)

    it("pages by the visible height and stops at the ends", function()
        _Open()
        _Press("PADRSHOULDER")
        assert.are.equal(33, display.row.quest.Id)
        _Press("PADDDOWN")
        assert.are.equal(33, display.row.quest.Id)
        _Press("PADLSHOULDER")
        assert.are.equal(93, display.row.quest.Id)
    end)

    it("retains the selected quest across redraws and never commits an action to a recycled line", function()
        _Open()
        _Press("PAD3")
        _Press("PADDDOWN")
        assert.are.equal("Untrack Quest", display.menu[display.actionIndex].text)
        lines[2].Quest, lines[6].Quest = second, first
        pool.layoutRevision = 2
        _Press("PAD1")
        assert.spy(tracker.UntrackQuestId).was.not_called()
        assert.is_nil(display.menu)
        assert.are.equal(93, display.row.quest.Id)
        assert.are.equal(2, display.index)
    end)

    it("uses the existing objective action and releases control when the map opens", function()
        first.enrichment = {Id = 93}
        local original = {Index = 4, spawnList = {{}}}
        first.Objectives[2].enrichment = original
        utils.ShowObjectiveOnMap = spy.new(function() map = true end)
        _Open()
        _Press("PADDRIGHT")
        _Press("PAD3")
        assert.are.equal("Show on Map", display.menu[1].text)
        _Press("PAD1")
        assert.spy(utils.ShowObjectiveOnMap).was.called_with(utils, original)
        assert.is_false(input.shown)
    end)

    it("uses the tracker for untracking and the native watch hook to add a quest", function()
        _Open()
        _Press("PAD3")
        _Press("PADDDOWN")
        _Press("PAD1")
        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 93)
        _Press("PADRSHOULDER")
        _Press("PAD3")
        _Press("PADDDOWN")
        _Press("PAD1")
        assert.spy(C_QuestLog.AddQuestWatch).was.called_with(33)
        assert.spy(tracker.AQW_Insert).was.not_called()
    end)

    it("can restore a Questie-only row when the native watch list is full", function()
        C_QuestLog.GetNumQuestWatches = function() return 10 end
        _Open()
        _Press("PADRSHOULDER")
        _Press("PAD3")
        _Press("PADDDOWN")
        _Press("PAD1")
        assert.spy(C_QuestLog.AddQuestWatch).was.not_called()
        assert.spy(tracker.AQW_Insert).was.called_with(tracker, 6, QUEST_WATCH_NO_EXPIRE)
    end)

    it("keeps actions off stale rows until the temporary all-quests layout arrives and restores the filter on combat", function()
        _Open()
        _Press("PAD4")
        assert.is_true(section.showAll)
        _Press("PAD1")
        assert.spy(focus.ToggleFocus).was.not_called()
        pool.layoutRevision = 2
        driver:OnUpdate()
        assert.is_true(display.showAll)
        combat = true
        assert.is_true(driver.PLAYER_REGEN_DISABLED)
        driver:OnEvent("PLAYER_REGEN_DISABLED")
        assert.is_false(section.showAll)
        assert.spy(tracker.QueueUpdate).was.called(1)
        assert.is_false(input.shown)
    end)

    it("offers untracked quests when the tracker starts empty", function()
        lines, visible = {}, false
        _Open()
        assert.is_true(section.showAll)
        lines, visible = {_Line(third, "quest")}, true
        pool.layoutRevision = 2
        driver:OnUpdate()
        assert.are.equal(33, display.row.quest.Id)
        _Press("PAD2")
        assert.is_false(section.showAll)
    end)

    it("yields to other windows, chat, combat and the native tracker", function()
        combat = true
        shortcut(nil, "LeftButton", true)
        combat, map = false, true
        shortcut(nil, "LeftButton", true)
        map, dialog = false, {}
        shortcut(nil, "LeftButton", true)
        dialog = nil
        ObjectiveTrackerFrame.IsShown = function() return true end
        shortcut(nil, "LeftButton", true)
        assert.is_nil(driver)
        ObjectiveTrackerFrame.IsShown = function() return false end
        _Open()
        _G.GetCurrentKeyBoardFocus = function() return {} end
        _Press("PAD1")
        assert.spy(focus.ToggleFocus).was.not_called()
        assert.is_false(input.shown)
    end)
end)
