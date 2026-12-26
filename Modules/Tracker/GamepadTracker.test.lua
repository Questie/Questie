dofile("setupTests.lua")

describe("GamepadTracker", function()
    local globals = {"GamepadActionBarEditFrame", "IsKeyDown", "CreateFrame", "InputUtil", "C_GamePad", "EventUtil", "GamepadMainActionBarFrame", "GamepadSharedUtility",
        "GamepadMode", "WorldMapFrame", "ObjectiveTrackerFrame", "GetCurrentKeyBoardFocus", "InCombatLockdown",
        "TRACK_QUEST", "GetTime"}
    local saved, previousStarted, previousChar, previousProfile
    local driver, input, shortcut, combat, held, map, visible, dialog, display
    local pool, tracker, section, focus, hover, utils, quests, lines, first, second, third, now

    ---@param id QuestId
    local function _Quest(id)
        local quest = {Id = id, name = "Quest " .. id, Objectives = {}, IsComplete = function() return 0 end}
        quests[id] = quest
        return quest
    end

    ---@param quest TrackerQuest?
    ---@param mode string
    ---@param objective? table
    local function _Line(quest, mode, objective)
        return {
            mode = mode, onClickMode = "quest", Quest = quest, Objective = objective,
            IsShown = function() return true end, GetHeight = function() return 15 end,
        }
    end

    local function _Frame()
        local frame = {shown = true}
        ---@param name string
        ---@param fn function
        function frame:SetScript(name, fn) self[name] = fn end
        ---@param event string
        function frame:RegisterEvent(event) self[event] = true end
        function frame:UnregisterAllEvents() end
        function frame:EnableGamePadButton() assert.is_false(combat) end
        function frame:IsShown() return self.shown end
        function frame:Show() self.shown = true end
        function frame:Hide() self.shown = false end
        return frame
    end

    local function _Open()
        shortcut(nil, "LeftButton", true)
        driver:OnUpdate()
    end

    ---@param button string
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
        now = 0
        _G.GetTime = function() return now end
        _G.IsKeyDown = function() return held end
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
        _G.TRACK_QUEST = "Track Quest"
        _G.EventUtil = {}
        ---@param name string
        ---@param fn fun()
        _G.EventUtil.ContinueOnAddOnLoaded = function(name, fn)
            assert.are.equal("Blizzard_GamepadActionBars", name)
            fn()
        end
        local button = {}
        ---@param _ Button
        ---@param script string
        ---@param fn function
        button.HookScript = function(_, script, fn)
            assert.are.equal("PostClick", script)
            shortcut = fn
        end
        _G.GamepadMainActionBarFrame = {PageUnit = {ShortcutsActionBar = {dpadTopButton = button}}}

        quests = {}
        first, second, third = _Quest(93), _Quest(7), _Quest(33)
        local completed = {Index = 1, NativeIndex = 2, Completed = true}
        local objective = {Index = 2, NativeIndex = 4, Description = "Get the item"}
        first.Objectives = {completed, objective}
        lines = {_Line(nil, "zone"), _Line(first, "quest"), _Line(first, "objective"), _Line(first, "objective", completed),
            _Line(first, "objective", objective), _Line(second, "quest"), _Line(third, "quest")}
        ---@type TrackerData
        local data = QuestieLoader:ImportModule("TrackerData")
        ---@param id QuestId
        data.GetQuest = function(id) return quests[id] end
        data.GetQuests = function() return quests end
        ---@param id QuestId
        data.ContainsQuest = function(id) return quests[id] ~= nil end
        data.RefreshQuest = data.GetQuest
        ---@type TrackerLinePool
        pool = QuestieLoader:ImportModule("TrackerLinePool")
        ---@param i integer
        pool.GetLine = function(i) return lines[i] end
        pool.GetHighestIndex = function() return #lines end
        pool.layoutRevision = 1
        ---@type QuestieTracker
        tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.started = true
        tracker.GetNumTrackedQuests = function() return 2 end
        ---@param id QuestId
        tracker.IsTrackedByQuestie = function(id) return id ~= 33 end
        tracker.UntrackQuestId = spy.new(function() end)
        tracker.TrackQuestId = spy.new(function() end)
        tracker.Update = spy.new(function() end)
        tracker.QueueUpdate = spy.new(function() end)
        dofile("Modules/Tracker/Sections/QuestSection.lua")
        ---@type QuestSection
        section = QuestieLoader:ImportModule("QuestSection")
        section.Initialize(tracker.QueueUpdate)
        ---@type QuestFocus
        focus = QuestieLoader:ImportModule("QuestFocus")
        focus.IsFocused = function() return false end
        focus.ToggleFocus = spy.new(function() end)
        local scroll = {GetHeight = function() return 80 end, GetVerticalScrollRange = function() return 25 end}
        QuestieLoader:ImportModule("TrackerQuestFrame").questFrame = {ScrollFrame = scroll, IsVisible = function() return visible end}
        ---@type GamepadTrackerView
        local view = QuestieLoader:ImportModule("GamepadTrackerView")
        ---@param _ ScrollFrame
        ---@param model GamepadTrackerDisplay
        view.Show = function(_, model) display = model end
        view.Hide = function() display = nil end
        ---@type TrackerFadeTicker
        local fade = QuestieLoader:ImportModule("TrackerFadeTicker")
        fade.Fade, fade.Unfade = function() end, function() end
        ---@type QuestMapHover
        hover = QuestieLoader:ImportModule("QuestMapHover")
        hover.SOURCE_GAMEPAD = "Gamepad"
        hover.HighlightQuest, hover.ClearQuest = spy.new(function() end), spy.new(function() end)
        ---@type QuestieCombatQueue
        local queue = QuestieLoader:ImportModule("QuestieCombatQueue")
        ---@param _ QuestieCombatQueue
        ---@param fn fun()
        queue.Queue = function(_, fn) fn() end
        ---@type QuestiePopup
        local popup = QuestieLoader:ImportModule("QuestiePopup")
        popup.Dialogs, popup.GetTopDialog = {}, function() return dialog end
        QuestieLoader:ImportModule("QuestieMenuBuilder").IsOpen = function() return false end
        QuestieLoader:ImportModule("QuestieOptionsEngine").IsShown = function() return false end
        QuestieLoader:ImportModule("QuestieJourney").IsShown = function() return false end
        ---@type TrackerUtils
        utils = QuestieLoader:ImportModule("TrackerUtils")
        utils.CanShareQuest, utils.IsTomTomAvailable = function() return false end, function() return false end
        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/TrackerMapEligibility.lua")
        dofile("Modules/Tracker/LinePool/TrackerMenu.lua")
        dofile("Modules/Tracker/GamepadTrackerSelection.lua")
        dofile("Modules/Tracker/GamepadTrackerActions.lua")
        dofile("Modules/Tracker/GamepadTrackerItem.lua")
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

    it("refreshes before previewing an objective completed between layouts", function()
        local objective = first.Objectives[2]
        objective.enrichment = {Index = 4}
        _Open()
        assert.are.equal(objective, display.right.objective)

        objective.Completed = true
        _Press("PADDRIGHT")

        assert.is_nil(display.row.objective)
        assert.is_nil(display.right)
        assert.spy(hover.HighlightQuest).was.not_called_with(first.Id, "Gamepad", objective.enrichment)
        assert.is_true(input.shown)
    end)

    it("skips a removed quest when moving down before the pool redraws", function()
        _Open()
        quests[second.Id] = nil

        _Press("PADDDOWN")

        assert.are.equal(third, display.row.quest)
        assert.are.equal(2, display.count)
        assert.spy(hover.HighlightQuest).was.not_called_with(second.Id, "Gamepad", nil)
    end)

    it("does not page to a cached quest after it has left the native log", function()
        _Open()
        ---@type TrackerData
        local data = QuestieLoader:ImportModule("TrackerData")
        ---@param id QuestId
        data.ContainsQuest = function(id) return id ~= third.Id end

        _Press("PADRSHOULDER")

        assert.is_nil(display)
        assert.is_false(input.shown)
        assert.spy(hover.HighlightQuest).was.not_called_with(third.Id, "Gamepad", nil)
    end)

    it("jumps between the first titles of displayed groups even when the next group is already visible", function()
        lines = {_Line(nil, "zone"), _Line(first, "quest"), _Line(second, "quest"),
            _Line(nil, "zone"), _Line(third, "quest")}
        _Open()
        _Press("PADDDOWN")
        _Press("PADRSHOULDER")
        assert.are.equal(third, display.row.quest)
        assert.are.same({firstTitle = 3, top = 45, bottom = 75}, display.jumpGroup)
        assert.are.same({kind = "group", previous = true, next = false}, display.jumps)
        _Press("PADLSHOULDER")
        assert.are.equal(first, display.row.quest)
        assert.are.same({firstTitle = 1, top = 0, bottom = 45}, display.jumpGroup)
        _Press("PADDDOWN")
        assert.is_nil(display.jumpGroup)
        assert.spy(focus.ToggleFocus).was.not_called()
    end)

    it("offers paging on the first press when the footer makes a flat list scrollable", function()
        local scroll = QuestieLoader:ImportModule("TrackerQuestFrame").questFrame.ScrollFrame
        scroll.GetVerticalScrollRange = function() return 0 end
        local lastHint
        QuestieLoader:ImportModule("GamepadTrackerView").Show = function(_, model)
            lastHint = model.jumps
            scroll.GetVerticalScrollRange = function() return 20 end
        end
        _Open()
        assert.are.same({kind = "page", previous = false, next = true}, lastHint)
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
        _Press("PAD4")
        _Press("PADDDOWN")
        assert.are.equal("Untrack Quest", display.menu[display.actionIndex].text)
        lines[2].Quest, lines[6].Quest = second, first
        pool.layoutRevision = 2
        _Press("PAD1")
        assert.spy(tracker.UntrackQuestId).was.not_called()
        assert.are.equal("Untrack Quest", display.menu[display.actionIndex].text)
        assert.are.equal(93, display.row.quest.Id)
        assert.are.equal(2, display.index)
    end)

    it("dismisses the menu when Back arrives between a layout change and the next frame", function()
        _Open()
        _Press("PAD4")
        _Press("PADDDOWN")
        pool.layoutRevision = 2

        _Press("PAD2")

        assert.is_true(input.shown)
        assert.is_nil(display.menu)
        assert.spy(tracker.UntrackQuestId).was.not_called()
    end)

    it("keeps a pending confirmation on Untrack through a passive tracker redraw", function()
        _Open()
        _Press("PAD4")
        _Press("PADDDOWN")
        assert.are.equal("Untrack Quest", display.menu[display.actionIndex].text)

        pool.layoutRevision = 2
        driver:OnUpdate()
        _Press("PAD1")

        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 93)
        assert.spy(focus.ToggleFocus).was.not_called()
    end)

    it("exits if Track replaces Untrack before confirmation without a layout change", function()
        _Open()
        _Press("PAD4")
        _Press("PADDDOWN")
        tracker.IsTrackedByQuestie = function() return false end

        _Press("PAD1")

        assert.spy(tracker.TrackQuestId).was.not_called()
        assert.spy(tracker.UntrackQuestId).was.not_called()
        assert.spy(focus.ToggleFocus).was.not_called()
        assert.is_false(input.shown)
    end)

    it("rejects a stale quest when the same ID has a new display record", function()
        _Open()
        _Quest(first.Id)

        _Press("PAD1")

        assert.spy(focus.ToggleFocus).was.not_called()
        assert.is_false(input.shown)
    end)

    it("does not focus the parent of an objective completed before redraw", function()
        _Open()
        _Press("PADDRIGHT")
        assert.are.equal(4, display.row.nativeIndex)
        first.Objectives[2].Completed = true

        _Press("PAD1")

        assert.spy(focus.ToggleFocus).was.not_called()
        assert.is_false(input.shown)
    end)

    it("does not retarget a pending objective command when its row disappears", function()
        _Open()
        _Press("PADDRIGHT")
        _Press("PAD4")
        first.Objectives[2].Completed = true
        pool.layoutRevision = 2
        driver:OnUpdate()

        assert.is_false(input.shown)
        assert.is_nil(display)
        assert.spy(focus.ToggleFocus).was.not_called()
    end)

    it("abandons the shortcut if the opening buttons stay held", function()
        held = true
        _Open()
        now = 4
        driver:OnUpdate()
        assert.is_false(driver.shown)
        assert.is_false(input.shown)
    end)

    it("restores tracked quests if the requested layout never arrives", function()
        _Open()
        _Press("PAD4")
        _Press("PAD1")
        now = 6
        driver:OnUpdate()

        assert.is_false(input.shown)
        assert.is_false(section.IsShowingAll())
    end)

    it("uses the existing objective action and releases control when the map opens", function()
        first.enrichment = {Id = 93}
        local original = {Index = 4, spawnList = {{}}}
        first.Objectives[2].enrichment = original
        utils.ShowObjectiveOnMap = spy.new(function() map = true return true end)
        _Open()
        _Press("PADDRIGHT")
        assert.are.equal("objective", display.preview)
        _Press("PAD3")
        assert.spy(utils.ShowObjectiveOnMap).was.called_with(utils, original)
        assert.is_false(input.shown)
        map = false
        _Open()
        assert.are.equal(4, display.row.nativeIndex)
        _Press("PAD2")
        assert.is_nil(display.row.objective)
        assert.is_true(input.shown)
        _Press("PAD2")
        assert.is_false(input.shown)
    end)

    it("remembers a title without rearming a pending action", function()
        _Open()
        _Press("PADDDOWN")
        _Press("PAD4")
        driver:OnEvent("GAME_PAD_DISCONNECTED")
        _Open()
        assert.are.equal(second, display.row.quest)
        assert.is_nil(display.menu)
        assert.spy(tracker.UntrackQuestId).was.not_called()
    end)

    it("repeats a held direction only on the list and stops on redraw", function()
        _Open()
        held = true
        _Press("PADDDOWN")
        now = 0.3
        driver:OnUpdate()
        assert.are.equal(2, display.index)
        now = 0.5
        driver:OnUpdate()
        assert.are.equal(3, display.index)
        _Press("PADDUP")
        pool.layoutRevision = 2
        driver:OnUpdate()
        now = 2
        driver:OnUpdate()
        assert.are.equal(2, display.index)
        _Press("PAD4")
        _Press("PADDDOWN")
        now = 4
        driver:OnUpdate()
        assert.are.equal(2, display.actionIndex)
    end)

    it("retains the selection with an explanation if the client declines the preview", function()
        first.enrichment = {Id = 93}
        first.Objectives[2].enrichment = {Index = 4, spawnList = {{}}}
        utils.ShowObjectiveOnMap = function() return true end
        _Open()
        _Press("PADDRIGHT")
        _Press("PAD3")
        assert.is_false(input.shown)
        now = 2
        driver:OnUpdate()
        assert.is_true(input.shown)
        assert.are.equal(4, display.row.nativeIndex)
        assert.are.equal("Map location unavailable", display.message)
    end)

    it("keeps X on the selected item without entering Blizzard's protected binding editor", function()
        local button = {itemId = 123, questID = 93, GetParent = function() return lines[2] end, IsShown = function() return true end}
        lines[2].Button = button
        local items = QuestieLoader:ImportModule("GamepadTrackerItem")
        local click
        items.Capture = function(_, _, onButton) click = onButton return true end
        items.Describe = function() return "Mallet" end
        local bind = spy.new(function() end)
        _G.GamepadActionBarEditFrame = {BindItem = bind}
        items.IsOwned = function() return true end
        _Open()
        _Press("PADDLEFT")
        assert.are.equal("Mallet", display.itemName)
        assert.is_false(input.shown)
        click(nil, "PAD3")
        assert.spy(bind).was.not_called()
        assert.spy(focus.ToggleFocus).was.not_called()
        assert.is_true(driver.shown)
        assert.are.equal(123, display.row.itemId)
        click(nil, "PAD2")
        assert.is_nil(display.row.item)
        assert.is_true(input.shown)
    end)

    it("routes both tracking commands through the tracker", function()
        _Open()
        _Press("PAD4")
        _Press("PADDDOWN")
        _Press("PAD1")
        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 93)
        _Press("PADRSHOULDER")
        _Press("PAD4")
        _Press("PADDDOWN")
        _Press("PAD1")
        assert.spy(tracker.TrackQuestId).was.called_with(33)
    end)

    it("keeps actions off stale rows until the temporary all-quests layout arrives and restores the filter on combat", function()
        _Open()
        _Press("PAD4")
        _Press("PAD1")
        assert.is_true(section.IsShowingAll())
        _Press("PAD1")
        assert.spy(focus.ToggleFocus).was.not_called()
        pool.layoutRevision = 2
        driver:OnUpdate()
        assert.is_true(display.showAll)
        combat = true
        assert.is_true(driver.PLAYER_REGEN_DISABLED)
        driver:OnEvent("PLAYER_REGEN_DISABLED")
        assert.is_false(section.IsShowingAll())
        assert.spy(tracker.QueueUpdate).was.called(2)
        assert.is_false(input.shown)
    end)

    it("offers untracked quests when the tracker starts empty", function()
        lines, visible = {}, false
        _Open()
        assert.is_true(section.IsShowingAll())
        lines, visible = {_Line(third, "quest")}, true
        pool.layoutRevision = 2
        driver:OnUpdate()
        assert.are.equal(33, display.row.quest.Id)
        tracker.GetNumTrackedQuests = function() return 0 end
        _Press("PAD4")
        _Press("PAD1")
        assert.are.equal("Track a quest first", display.message)
        assert.is_true(display.showAll)
        _Press("PAD2")
        assert.is_false(section.IsShowingAll())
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
