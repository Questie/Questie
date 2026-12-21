dofile("setupTests.lua")

describe("GamepadMapHover", function()
    ---@type GamepadMapHover
    local GamepadMapHover
    local _GamepadMapHover

    ---@type MapIconTooltip
    local MapIconTooltip
    ---@type QuestieFrame
    local QuestieFrame

    local originalCreateFrame, originalGetCVarBool
    local tooltip
    local tooltipShown
    local tooltipCreations
    local resetData
    local pins
    local cursorX, cursorY
    local gamepadUIEnabled, tooltipsDisabled, mapShown, softCursorShown
    local held, combat, mapID, focused, topDialog, input, toggleFocus, saved
    local tracker, previousProfile
    local globals = {"GameTooltip", "CONTEXT_ACTION_LABEL_MORE_ACTIONS", "FRAME_ACTION_BACK", "ACTION_LABEL_SELECT", "TRACK_QUEST",
        "GamepadMode", "GetCurrentKeyBoardFocus", "GetCVar", "IsKeyDown", "InCombatLockdown", "C_GamePad",
        "InputIconTextureSetUtility", "CreateAtlasMarkup", "InputDeviceIconSetManager", "SmartNavigation", "C_QuestLog", "YES", "NO"}

    local function CreatePin(x, y, alpha, hidden, scale)
        local pin = {}
        pin.icon = {
            GetCenter = function() return x, y end,
            GetEffectiveScale = function() return scale or 1 end,
            hidden = hidden,
            data = {},
            texture = {GetVertexColor = function() return 1, 1, 1, alpha or 1 end},
            IsVisible = function() return true end,
        }
        return pin
    end

    ---@param id QuestId
    local function _IsFocused(id)
        return Questie.db.char.TrackerFocus == id
    end

    before_each(function()
        saved = {}
        for _, name in ipairs(globals) do saved[name] = _G[name] end
        held, combat, mapID, focused, topDialog, input = false, false, 1, true, nil, nil
        Questie.db.char = {hidden = {}, complete = {}}
        previousProfile = Questie.db.profile
        Questie.db.profile = {trackerEnabled = true}
        dofile("Localization/l10n.lua")
        dofile("Modules/Quest/ActiveQuests.lua")
        QuestieLoader:ImportModule("QuestiePopup").GetTopDialog = function() return topDialog end
        _G.GetCVar = function() return "PADLTRIGGER" end
        _G.IsKeyDown = function(key) return held and key == "PADLTRIGGER" end
        _G.C_GamePad = {ButtonBindingToIndex = function() return 0 end, GetDeviceMappedState = function() return {buttons = {false}} end}
        _G.InCombatLockdown = function() return combat end
        _G.GetCurrentKeyBoardFocus = function() end
        _G.InputIconTextureSetUtility = {GetActiveInputIconButtonTextures = function(key) return {"icon-" .. key} end}
        _G.InputDeviceIconSetManager = {GetActiveInputDeviceIconSet = function() return "Letters" end}
        _G.CreateAtlasMarkup = function(atlas) return "<" .. atlas .. ">" end
        _G.SmartNavigation = {GetCurrentButton = function() end}
        _G.GamepadMode = {FrameControlsManager = {
            GetActiveFrame = function() return WorldMapFrame end, IsFrameSuspended = function() return false end, isUIFocused = true,
        }}
        local active = QuestieLoader:ImportModule("ActiveQuests")
        _G.C_QuestLog = {IsOnQuest = function(id) return active.Get(id) ~= nil end}
        dofile("Modules/Libs/GamepadButtons.lua")
        tracker = {started = true, IsTrackedByQuestie = function() return false end, TrackQuestId = spy.new(function() end)}
        _G.CONTEXT_ACTION_LABEL_MORE_ACTIONS, _G.FRAME_ACTION_BACK = "Actions", "Back"
        _G.ACTION_LABEL_SELECT, _G.TRACK_QUEST = "Select", "Track"
        dofile("Modules/Map/MapWaypoint.lua")
        dofile("Modules/Map/GamepadMapActions.lua")
        dofile("Modules/Map/GamepadMapMenu.lua")
        QuestieLoader:ImportModule("QuestieLib").GetColoredQuestName = function(_, id) return "Quest " .. id end
        tooltipShown = true
        tooltipCreations = 0
        _G.GameTooltip = {IsForbidden = function() return false end, IsVisible = function() return false end}
        local anchor
        tooltip = {
            IsShown = function() return tooltipShown end,
            ClearLines = function() end,
            AddLine = spy.new(function() end),
            AddDoubleLine = function() end,
            GetAnchorType = function() return anchor end,
            SetAnchorType = spy.new(function(_, value) anchor = value end),
            Show = spy.new(function() end),
            Hide = spy.new(function() end),
        }
        originalCreateFrame = _G.CreateFrame
        ---@param frameType string
        ---@param _ string?
        ---@param parent? Frame
        _G.CreateFrame = function(frameType, _, parent)
            if frameType == "GameTooltip" then
                tooltipCreations = tooltipCreations + 1
                return tooltip
            end
            local frame = {events = {}, parent = parent}
            ---@param name string
            ---@param callback function?
            function frame:SetScript(name, callback)
                self[name] = callback
                if name == "OnGamePadButtonDown" then input = self end
            end
            ---@param name string
            function frame:RegisterEvent(name) self.events[name] = true end
            function frame:IsVisible() return mapShown end
            ---@param enabled boolean
            function frame:EnableGamePadButton(enabled) self.enabled = enabled end
            function frame:IsShown() return self.shown end
            ---@param shown boolean
            function frame:SetShown(shown) self.shown = shown end
            return frame
        end

        pins = {}
        cursorX, cursorY = 100, 100
        gamepadUIEnabled, tooltipsDisabled, mapShown, softCursorShown = true, false, true, true

        _G.WorldMapFrame = {
            IsShown = function() return mapShown end,
            GetMapID = function() return mapID end,
            IsMapFocused = function() return focused end,
            ScrollContainer = {GetGamepadCursorPosition = function() return cursorX, cursorY end},
        }
        QuestieLoader:ImportModule("HBDPins").EnumerateWorldMapIcons = function()
            local i = 0
            return function()
                i = i + 1
                return pins[i] and pins[i].icon
            end
        end
        _G.SoftCursor = {IsShown = function() return softCursorShown end, GetEffectiveScale = function() return 1 end}
        _G.InputUtil = {IsGamepadUIEnabled = function() return gamepadUIEnabled end}
        originalGetCVarBool = _G.GetCVarBool
        _G.GetCVarBool = function() return tooltipsDisabled end

        MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
        MapIconTooltip.ShowOnTooltip = spy.new(function() end)
        resetData = {}
        QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
        QuestieFrame.ResetHoverHighlights = function(icon)
            table.insert(resetData, icon.data)
        end

        dofile("Modules/Map/GamepadMapSelection.lua")
        dofile("Modules/Map/GamepadMapHover.lua")
        GamepadMapHover = QuestieLoader:ImportModule("GamepadMapHover")
        _GamepadMapHover = GamepadMapHover.private
        -- The loader retains the private module table between test cases.
        _GamepadMapHover.tooltip = nil
        _GamepadMapHover.updateFrame = nil
        ---@param id QuestId
        toggleFocus = spy.new(function(id) Questie.db.char.TrackerFocus = id end)
        GamepadMapHover.Initialize(_IsFocused, toggleFocus, tracker)
    end)

    it("should not poll until gamepad mode is enabled and should stop and clean up when it is disabled", function()
        gamepadUIEnabled = false
        GamepadMapHover.Initialize(_IsFocused, toggleFocus, tracker)
        local frame = _GamepadMapHover.updateFrame
        assert.is_nil(frame.OnUpdate)
        assert.is_true(frame.events.INPUT_DEVICE_INTERFACE_TRANSITION)

        gamepadUIEnabled = true
        frame.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        pins = {CreatePin(100, 100)}
        frame.OnUpdate(frame, 0.05)
        assert.are.equal(pins[1].icon, GamepadMapHover.GetHoveredIcon())

        gamepadUIEnabled = false
        frame.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        assert.is_nil(frame.OnUpdate)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()
        assert.are_same({pins[1].icon.data}, resetData)
    end)

    it("should stop and clear a hovered pin immediately on map closure and resume on reopening", function()
        local frame = _GamepadMapHover.updateFrame
        assert.are.equal(WorldMapFrame, frame.parent)
        pins = {CreatePin(100, 100)}
        frame.OnUpdate(frame, 0.05)

        mapShown = false
        frame.OnHide(frame)
        assert.is_nil(frame.OnUpdate)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()

        gamepadUIEnabled = false
        frame.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        mapShown = true
        frame.OnShow(frame)
        assert.is_nil(frame.OnUpdate)

        gamepadUIEnabled = true
        frame.OnEvent(frame, "INPUT_DEVICE_INTERFACE_TRANSITION")
        frame.OnUpdate(frame, 0.05)
        assert.are.equal(pins[1].icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should not initialize polling on clients without gamepad UI support", function()
        InputUtil.IsGamepadUIEnabled = nil
        _GamepadMapHover.updateFrame = nil
        local createFrame = spy.on(_G, "CreateFrame")

        GamepadMapHover.Initialize(_IsFocused, toggleFocus, tracker)

        assert.spy(createFrame).was.not_called()
        assert.is_nil(_GamepadMapHover.updateFrame)
    end)

    after_each(function()
        Questie.db.profile = previousProfile
        for _, name in ipairs(globals) do _G[name] = saved[name] end
        _G.CreateFrame = originalCreateFrame
        _G.GetCVarBool = originalGetCVarBool
        _G.WorldMapFrame = nil
        _G.SoftCursor = nil
        _G.InputUtil = nil
    end)

    local function QuestPin(id, index, x)
        local pin = CreatePin(x or 100, 100)
        local active = QuestieLoader:ImportModule("ActiveQuests")
        local quest = active.Get(id) and active.Get(id).quest or {Id = id}
        pin.icon.data = {Id = id, Type = index and "monster" or "available", ObjectiveIndex = index, QuestData = quest}
        if index then
            pin.icon.data.ObjectiveData = {Index = index}
            if not active.Get(id) then active.Add(id, quest) end
        end
        return pin
    end

    it("releases input on hide and starts at the nearest marker when the same map reopens", function()
        local frame = _GamepadMapHover.updateFrame
        held, pins = true, {QuestPin(11), QuestPin(12, nil, 102)}
        frame:OnUpdate(0.05)
        input:OnGamePadButtonDown("PAD3")
        assert.are.equal(pins[2].icon, GamepadMapHover.GetHoveredIcon())

        mapShown = false
        frame:OnHide()
        assert.is_false(input:IsShown())
        assert.is_nil(frame.OnUpdate)

        mapShown = true
        frame:OnShow()
        frame:OnUpdate(0.05)
        assert.are.equal(pins[1].icon, GamepadMapHover.GetHoveredIcon())
        assert.is_true(input:IsShown())
    end)

    it("lets townsfolk regain priority over a cycled quest when the cursor moves closer", function()
        local town = CreatePin(110, 100)
        town.icon.data = {Id = 7, Type = "manual"}
        pins, held = {QuestPin(1, 1), QuestPin(2, 1, 102), town}, true
        _GamepadMapHover.Update()
        input:OnGamePadButtonDown("PAD3")
        assert.are.equal(2, GamepadMapHover.GetHoveredIcon().data.Id)

        cursorX = 110
        _GamepadMapHover.Update()

        assert.are.equal(town.icon, GamepadMapHover.GetHoveredIcon())
        assert.is_false(input:IsShown())
    end)

    it("releases Back immediately when a party refresh invalidates the hover", function()
        pins, held = {QuestPin(1, 1)}, true
        _GamepadMapHover.Update()
        assert.is_true(input:IsShown())

        cursorX = 200
        GamepadMapHover.RefreshQuest(1)

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.is_false(input:IsShown())
    end)

    it("expands and collapses the same pin when the configured modifier changes", function()
        pins = {QuestPin(1)}
        _GamepadMapHover.Update()
        assert.is_false(tooltip.questieGamepad.expanded)
        assert.matches("icon%-PADLTRIGGER", tooltip.questieGamepad.detailHint)
        held = true
        _GamepadMapHover.Update()
        assert.is_true(tooltip.questieGamepad.expanded)
        assert.matches("icon%-PAD4", tooltip.questieGamepad.menuHint)
        held = false
        _GamepadMapHover.Update()
        assert.is_false(tooltip.questieGamepad.expanded)
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(3)
    end)

    it("cycles logical objectives once per press, preserving the selection as the cursor moves and frames change", function()
        local first, duplicate, second, third = QuestPin(1, 1), QuestPin(1, 1, 104), QuestPin(1, 2, 102), QuestPin(2, 1, 105)
        pins, held = {third, duplicate, second, first}, true
        _GamepadMapHover.Update()
        assert.are.equal(first.icon, GamepadMapHover.GetHoveredIcon())
        assert.matches("1/3", tooltip.questieGamepad.cycleHint)
        assert.is_false(input:OnGamePadButtonDown("PAD3"))
        assert.are.equal(second.icon, GamepadMapHover.GetHoveredIcon())
        assert.matches("2/3", tooltip.questieGamepad.cycleHint)
        cursorX = 105
        local replacement = QuestPin(1, 2, 103)
        pins = {first, third, replacement}
        _GamepadMapHover.Update()
        assert.are.equal(replacement.icon, GamepadMapHover.GetHoveredIcon())
        input:OnGamePadButtonDown("PAD3")
        assert.are.equal(third.icon, GamepadMapHover.GetHoveredIcon())
        input:OnGamePadButtonDown("PAD3")
        assert.are.equal(first.icon, GamepadMapHover.GetHoveredIcon())
        mapID = 2
        _GamepadMapHover.Update()
        assert.are.equal(third.icon, GamepadMapHover.GetHoveredIcon())
        assert.spy(toggleFocus).was.not_called()
    end)

    it("leaves native Back available over the same quest before and after holding LT", function()
        pins = {QuestPin(8, 1)}
        _GamepadMapHover.Update()
        -- Forever can swallow unmodified B while the input frame is visible, even if OnButton returns true.
        assert.is_falsy(input and input:IsShown())
        held = true
        _GamepadMapHover.Update()
        assert.is_true(input:IsShown())
        held = false
        _GamepadMapHover.Update()
        assert.is_false(input:IsShown())
        assert.are.equal(pins[1].icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("dismisses a held trigger on Back without hiding an available quest or reopening on the next tick", function()
        pins, held = {QuestPin(1)}, true
        _GamepadMapHover.Update()
        assert.is_false(input:OnGamePadButtonDown("PAD2"))
        _GamepadMapHover.Update()
        assert.is_false(input.shown)
        assert.is_false(tooltip.questieGamepad.expanded)
        held = false
        _GamepadMapHover.Update()
        held = true
        _GamepadMapHover.Update()
        assert.is_true(input.shown)
    end)

    it("dismisses focus controls on the first Back and lets Blizzard take the next one", function()
        pins, held = {QuestPin(1, 1)}, true
        _GamepadMapHover.Update()
        assert.is_false(input:OnGamePadButtonDown("PAD2"))
        assert.is_false(input.shown)
        held = false
        _GamepadMapHover.Update()
        assert.is_false(input.shown)
    end)

    it("accepts a fresh gesture after a release off the marker or while the map is closed", function()
        pins, held = {QuestPin(1, 1)}, true
        _GamepadMapHover.Update()
        input:OnGamePadButtonDown("PAD2")
        cursorX, held = 500, false
        _GamepadMapHover.Update()
        cursorX, held = 100, true
        _GamepadMapHover.Update()
        assert.is_true(input.shown)
        input:OnGamePadButtonDown("PAD2")
        mapShown, held = false, false
        _GamepadMapHover.updateFrame:OnHide()
        mapShown, held = true, true
        _GamepadMapHover.updateFrame:OnShow()
        _GamepadMapHover.Update()
        assert.is_true(input.shown)
    end)

    it("cancels the visible controls even when a different marker replaces the target before Back", function()
        pins, held = {QuestPin(1, 1)}, true
        _GamepadMapHover.Update()
        pins[1].icon.data = QuestPin(2, 1).icon.data
        assert.is_false(input:OnGamePadButtonDown("PAD2"))
        _GamepadMapHover.Update()
        assert.is_false(input.shown)
        assert.is_false(tooltip.questieGamepad.expanded)
        assert.spy(toggleFocus).was.not_called()
    end)

    it("keeps focus available without advertising an empty actions menu", function()
        Questie.db.profile.trackerEnabled = false
        pins, held = {QuestPin(1, 1)}, true
        _GamepadMapHover.Update()
        assert.is_nil(tooltip.questieGamepad.menuHint)
        assert.is_false(input:OnGamePadButtonDown("PAD1"))
        assert.spy(toggleFocus).was.called(1)
    end)

    it("tracks the selected quest from a menu after the trigger is released", function()
        pins, held = {QuestPin(7, 1)}, true
        _GamepadMapHover.Update()
        assert.is_false(input:OnGamePadButtonDown("PAD4"))
        held = false
        _GamepadMapHover.Update()
        assert.is_true(input.shown)
        assert.is_false(input:OnGamePadButtonDown("PAD1"))
        assert.spy(tracker.TrackQuestId).was.called_with(7)
        assert.is_false(input.shown)
    end)

    it("drops a pending command when the pin is recycled between ticks", function()
        pins, held = {QuestPin(7, 1)}, true
        _GamepadMapHover.Update()
        input:OnGamePadButtonDown("PAD4")
        pins[1].icon.data = QuestPin(9, 1).icon.data
        input:OnGamePadButtonDown("PAD1")
        assert.spy(tracker.TrackQuestId).was.not_called()
        assert.spy(toggleFocus).was.not_called()
        assert.is_false(input.shown)
    end)

    it("does not claim buttons for details without an available action", function()
        local pin = QuestPin(8, 1)
        pin.icon.data.ObjectiveData.IsPartyObjective = true
        pins, held = {pin}, true
        _GamepadMapHover.Update()
        assert.is_true(tooltip.questieGamepad.expanded)
        assert.is_falsy(input and input:IsShown())
    end)

    it("only focuses the selected active quest while the map owns the modified press", function()
        local pin = QuestPin(8, 1)
        pins, held = {pin}, true
        _GamepadMapHover.Update()
        held = false -- Release between the hover update and the button press.
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        held = true
        assert.is_true(input:OnGamePadButtonDown("PAD3"))
        assert.is_true(input:OnGamePadButtonDown("PADDUP"))
        focused = false
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        focused, combat = true, true
        _GamepadMapHover.Update()
        assert.is_nil(tooltip.questieGamepad.actionHint)
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        combat = false
        _GamepadMapHover.Update()
        assert.is_false(input:OnGamePadButtonDown("PAD1"))
        assert.spy(toggleFocus).was.called(1)
        assert.spy(toggleFocus).was.called_with(8, pin.icon.data.QuestData)
        assert.matches("Unfocus", tooltip.questieGamepad.actionHint)
    end)

    it("does not retarget a press after a frame is recycled or the cursor moved", function()
        local pin = QuestPin(1, 1)
        pins, held = {pin}, true
        _GamepadMapHover.Update()
        pin.icon.data = QuestPin(2, 1).icon.data
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        _GamepadMapHover.Update()
        cursorX = 150
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        assert.spy(toggleFocus).was.not_called()
    end)

    it("keeps a nearby quest from taking over the closest townsfolk marker", function()
        local manual = CreatePin(100, 100)
        manual.icon.data = {Type = "manual", Id = 123}
        held, pins = true, {QuestPin(1, 1, 104), manual, QuestPin(2, 1, 107)}
        _GamepadMapHover.Update()

        assert.are.equal(manual.icon, GamepadMapHover.GetHoveredIcon())
        assert.is_nil(tooltip.questieGamepad.actionHint)
        assert.is_nil(tooltip.questieGamepad.cycleHint)
        assert.is_nil(input)
    end)

    it("keeps the modifier available for details when hovering for the first time in combat", function()
        held, combat, pins = true, true, {QuestPin(1, 1), QuestPin(2, 1)}
        _GamepadMapHover.Update()
        assert.is_true(tooltip.questieGamepad.expanded)
        assert.is_nil(input)
        assert.is_nil(tooltip.questieGamepad.cycleHint)
        combat = false
        _GamepadMapHover.Update()
        assert.is_true(input.enabled)
        assert.matches("1/2", tooltip.questieGamepad.cycleHint)
    end)

    it("yields to another window, a submenu, chat or a Questie popup over the map", function()
        held, pins = true, {QuestPin(1, 1)}
        _GamepadMapHover.Update()
        local manager = GamepadMode.FrameControlsManager
        manager.isUIFocused = false
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        manager.isUIFocused = true
        SmartNavigation.GetCurrentButton = function() return {GetParent = function() return {skipFrameDeactivation = true} end} end
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        SmartNavigation.GetCurrentButton = function() end
        _G.GetCurrentKeyBoardFocus = function() return {} end
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        _G.GetCurrentKeyBoardFocus = function() end
        topDialog = {}
        assert.is_true(input:OnGamePadButtonDown("PAD1"))
        _GamepadMapHover.Update()
        assert.is_false(input.shown)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(toggleFocus).was.not_called()
    end)

    describe("hide confirmation", function()
        local originalForever, originalProfile, popup, quest, errors

        before_each(function()
            originalForever, originalProfile = Questie.IsForever, Questie.db.profile
            Questie.IsForever, Questie.db.profile = true, WithIdSettings({})
            _G.YES, _G.NO = "Yes", "No"
            local fixture = dofile("cli/testData/addonDialog/PopupUIHarness.lua")
            local _, dialogErrors, _, private = fixture.NewEnvironment()
            errors = dialogErrors
            assert(loadfile("Modules/Libs/QuestiePopup.lua"))("Questie", private)
            popup = QuestieLoader:ImportModule("QuestiePopup")
            dofile("Modules/FramePool/QuestieFramePool.lua")
            dofile("Modules/FramePool/QuestieFrame.lua")
            QuestieLoader:ImportModule("QuestieWaypoints").SetHighlighted = function() end
            QuestieLoader:ImportModule("QuestieLib").GetColoredQuestName = function(_, id) return "Quest " .. id end
            quest = QuestieLoader:ImportModule("QuestieQuest")
            quest.HideQuest = spy.new(function() end)
            held, pins = true, {QuestPin(11), QuestPin(12, nil, 102)}
            _GamepadMapHover.Update()
            input:OnGamePadButtonDown("PAD3")
            assert.is_false(input:OnGamePadButtonDown("PAD4"))
            held = false
            _GamepadMapHover.Update()
            assert.is_false(input:OnGamePadButtonDown("PAD1"))
        end)

        after_each(function()
            Questie.IsForever, Questie.db.profile = originalForever, originalProfile
            assert.are.same({}, errors)
        end)

        it("confirms only the cycled quest with A after releasing the trigger", function()
            _GamepadMapHover.Update()
            assert.is_true(input:IsShown())
            local dialog = popup.GetTopDialog()
            assert.are.equal(12, dialog.data)
            assert.matches("Quest 12", dialog.Text:GetText())
            assert.are.equal("<icon-PAD1> Yes", dialog.Button1:GetText())
            assert.are.equal("<icon-PAD2> No", dialog.Button2:GetText())
            assert.spy(quest.HideQuest).was.not_called()
            assert.is_false(input:OnGamePadButtonDown("PAD1"))
            assert.spy(quest.HideQuest).was.called_with(quest, 12)
            assert.is_nil(popup.GetTopDialog())
        end)

        it("leaves B to the dialog's existing cancel action", function()
            local dialog = popup.GetTopDialog()
            assert.is_true(input:OnGamePadButtonDown("PAD2"))
            assert.is_false(dialog:OnGamePadButtonDown("PAD2"))
            assert.is_nil(popup.GetTopDialog())
            assert.spy(quest.HideQuest).was.not_called()
            _GamepadMapHover.Update()
            assert.is_true(input.shown)
            assert.is_false(input:OnGamePadButtonDown("PAD2"))
            assert.is_false(input.shown)
        end)

        it("does not confirm a mouse replacement on the same popup frame", function()
            local replacement = QuestieFrame.ConfirmHideQuest(11)
            assert.is_true(input:OnGamePadButtonDown("PAD1"))
            assert.are.equal(replacement, popup.GetTopDialog())
            assert.are.equal("Yes", replacement.Button1:GetText())
            assert.spy(quest.HideQuest).was.not_called()
        end)

        it("does not accept a covered hide decision or the dialog above it", function()
            local other = spy.new(function() end)
            popup.Dialogs.OTHER = {text = "Other decision", button1 = "OK", OnAccept = other, whileDead = true}
            local top = popup.Show("OTHER")
            assert.is_true(input:OnGamePadButtonDown("PAD1"))
            assert.are.equal(top, popup.GetTopDialog())
            assert.spy(other).was.not_called()
            assert.spy(quest.HideQuest).was.not_called()
        end)

        it("drops the decision immediately on map close without waiting for another tick", function()
            mapShown = false
            _GamepadMapHover.updateFrame:OnHide()
            assert.is_nil(_GamepadMapHover.updateFrame.OnUpdate)
            assert.is_nil(popup.GetTopDialog())
            assert.is_false(input.shown)
            assert.spy(quest.HideQuest).was.not_called()
        end)

        it("drops the decision if the player accepts the quest before confirming", function()
            QuestieLoader:ImportModule("ActiveQuests").Add(12, {})
            assert.is_true(input:OnGamePadButtonDown("PAD1"))
            assert.is_nil(popup.GetTopDialog())
            assert.spy(quest.HideQuest).was.not_called()
        end)

        it("releases the confirmation and its shortcuts on combat entry", function()
            combat = true
            _GamepadMapHover.Update()
            assert.is_nil(popup.GetTopDialog())
            assert.is_false(input.shown)
            assert.spy(quest.HideQuest).was.not_called()
        end)
    end)

    it("should not create a tooltip until a gamepad pin is hovered", function()
        assert.are.equal(0, tooltipCreations)
        assert.is_nil(_GamepadMapHover.tooltip)
        gamepadUIEnabled = false
        pins = {CreatePin(100, 100)}
        _GamepadMapHover.Update()
        GamepadMapHover.RefreshQuest(5)
        assert.are.equal(0, tooltipCreations)
        gamepadUIEnabled = true
        _GamepadMapHover.Update()
        assert.are.equal(1, tooltipCreations)
        assert.are.equal(tooltip, _GamepadMapHover.tooltip)
        cursorX = 200
        _GamepadMapHover.Update()
        cursorX = 100
        _GamepadMapHover.Update()
        assert.are.equal(1, tooltipCreations)
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
    end)

    it("should show the Questie tooltip on the private tooltip for the icon under the cursor", function()
        local pin = CreatePin(105, 100)
        pins = {pin}

        _GamepadMapHover.Update()

        assert.are.equal(pin.icon, GamepadMapHover.GetHoveredIcon())
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called_with(pin.icon, tooltip)
        assert.spy(tooltip.SetAnchorType).was.called_with(tooltip, "ANCHOR_RIGHT")
    end)

    it("should not re-anchor when the tooltip was not shown", function()
        tooltipShown = false
        pins = {CreatePin(100, 100)}

        _GamepadMapHover.Update()

        assert.spy(tooltip.SetAnchorType).was.not_called()
    end)

    it("moves only the private tooltip when a native pin appears and clears over a stationary marker", function()
        pins = {QuestPin(93, 1)}
        local icon, canvas = pins[1].icon, {}
        WorldMapFrame.GetCanvas = function() return canvas end
        local native = {GetParent = function() return canvas end, IsForbidden = function() return false end}
        GameTooltip.GetOwner = function() return native end
        GameTooltip.GetAnchorType = function() return "ANCHOR_RIGHT" end
        icon.GetBottom = function() return 500 end
        tooltip.GetHeight = function() return 100 end
        tooltip.GetEffectiveScale = function() return 1 end
        _GamepadMapHover.Update()
        assert.are.equal("ANCHOR_RIGHT", tooltip:GetAnchorType())
        GameTooltip.IsVisible = function() return true end
        _GamepadMapHover.Update()
        assert.are.equal("ANCHOR_BOTTOMRIGHT", tooltip:GetAnchorType())
        _GamepadMapHover.Update()
        assert.spy(tooltip.SetAnchorType).was.called(2)
        -- Near the lower edge the tall expanded tooltip would be clamped back on top of the native one.
        tooltip.GetHeight = function() return 600 end
        _GamepadMapHover.Update()
        assert.are.equal("ANCHOR_LEFT", tooltip:GetAnchorType())
        GameTooltip.IsVisible = function() return false end
        _GamepadMapHover.Update()
        assert.are.equal("ANCHOR_RIGHT", tooltip:GetAnchorType())
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
    end)

    it("leaves an unrelated tooltip alone and avoids reading a forbidden one", function()
        pins = {QuestPin(93, 1)}
        local owner = {GetParent = function() return {} end, IsForbidden = function() return false end}
        WorldMapFrame.GetCanvas = function() return {} end
        GameTooltip.GetOwner = function() return owner end
        GameTooltip.GetAnchorType = function() return "ANCHOR_RIGHT" end
        GameTooltip.IsVisible = function() return true end
        _GamepadMapHover.Update()
        assert.are.equal("ANCHOR_RIGHT", tooltip:GetAnchorType())
        GameTooltip.IsForbidden = function() return true end
        GameTooltip.IsVisible = function() error("read a forbidden tooltip") end
        _GamepadMapHover.Update()
        assert.spy(tooltip.SetAnchorType).was.called(1)
    end)

    it("compares icon centers in the cursor's coordinate system at non-default zoom", function()
        SoftCursor.GetEffectiveScale = function() return 2 end
        local scaled = CreatePin(200, 200, 1, false, 1)
        pins = {CreatePin(100, 100, 1, false, 3), scaled}

        _GamepadMapHover.Update()

        assert.are.equal(scaled.icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should pick the closest icon", function()
        local far = CreatePin(110, 100)
        local near = CreatePin(102, 100)
        pins = {far, near}

        _GamepadMapHover.Update()

        assert.are.equal(near.icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should ignore icons out of range, hidden, faded out or without data", function()
        local noData = CreatePin(100, 100)
        noData.icon.data = nil
        pins = {CreatePin(150, 100), CreatePin(100, 100, 1, true), CreatePin(100, 100, 0), noData}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(MapIconTooltip.ShowOnTooltip).was.not_called()
    end)

    it("should hide the tooltip and reset highlights when the cursor leaves the icon", function()
        local pin = CreatePin(100, 100)
        local data = pin.icon.data
        pins = {pin}
        _GamepadMapHover.Update()

        cursorX = 200
        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.are_same({data}, resetData)
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should reset the highlighted data when the hovered icon is reused for other data", function()
        local pin = CreatePin(100, 100)
        local oldData = pin.icon.data
        pins = {pin}
        _GamepadMapHover.Update()

        pin.icon.data = {}
        _GamepadMapHover.Update()

        assert.are.equal(oldData, resetData[1])
        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
    end)

    it("should rebuild the tooltip of the hovered icon when its quest is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
        assert.are.equal(pin.icon, GamepadMapHover.GetHoveredIcon())
        assert.are_same({pin.icon.data}, resetData)
    end)

    it("should rebuild the tooltip of the hovered icon when another quest it lists is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        MapIconTooltip.ShowOnTooltip = spy.new(function(_, shownOn) shownOn.questOrder = {[5] = {}, [7] = {}} end)
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(7)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(2)
        assert.are.equal(pin.icon, GamepadMapHover.GetHoveredIcon())
    end)

    it("should keep the tooltip when a quest it does not list is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        MapIconTooltip.ShowOnTooltip = spy.new(function(_, shownOn) shownOn.questOrder = {[5] = {}} end)
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(7)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
    end)

    it("should only hide the tooltip when the cursor moved off the icon since the last update", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        cursorX = 200
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should only hide the tooltip when the map closed since the last update", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        mapShown = false
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should only hide the tooltip when tooltips were turned off since the last update", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        tooltipsDisabled = true
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should only hide the tooltip when the hovered icon was reused for other data", function()
        local pin = CreatePin(100, 100)
        local oldData = {Id = 5}
        pin.icon.data = oldData
        pins = {pin}
        _GamepadMapHover.Update()

        pin.icon.data = {Id = 5}
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.are_same({oldData}, resetData)
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should only hide the tooltip when the hovered icon was unloaded", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        pin.icon.data = nil
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should keep the tooltip of the hovered icon when another quest is refreshed", function()
        local pin = CreatePin(100, 100)
        pin.icon.data = {Id = 5}
        pins = {pin}
        _GamepadMapHover.Update()

        GamepadMapHover.RefreshQuest(6)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.called(1)
        assert.spy(tooltip.Hide).was.not_called()
    end)

    it("should not show a tooltip when a quest is refreshed without a hovered icon", function()
        GamepadMapHover.RefreshQuest(5)

        assert.spy(MapIconTooltip.ShowOnTooltip).was.not_called()
    end)

    it("should hide the tooltip when the map closes", function()
        pins = {CreatePin(100, 100)}
        _GamepadMapHover.Update()

        mapShown = false
        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
        assert.spy(tooltip.Hide).was.called()
    end)

    it("should respect Blizzard's gamepad tooltip toggle", function()
        tooltipsDisabled = true
        pins = {CreatePin(100, 100)}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should do nothing while the soft cursor is hidden", function()
        softCursorShown = false
        cursorX, cursorY = 0, 0
        pins = {CreatePin(0, 0)}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)

    it("should do nothing without the gamepad UI", function()
        gamepadUIEnabled = false
        pins = {CreatePin(100, 100)}

        _GamepadMapHover.Update()

        assert.is_nil(GamepadMapHover.GetHoveredIcon())
    end)
end)
