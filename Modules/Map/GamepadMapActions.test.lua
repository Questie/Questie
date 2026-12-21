dofile("setupTests.lua")

describe("GamepadMapActions", function()
    local Actions, active, key, buttons, style, saved
    local globals = {"CONTEXT_ACTION_LABEL_MORE_ACTIONS", "FRAME_ACTION_BACK", "C_GamePad", "C_QuestLog", "GetCVar", "IsKeyDown", "InCombatLockdown", "GetBindingText",
        "InputDeviceIconSetManager", "InputIconTextureSetUtility", "CreateAtlasMarkup"}

    before_each(function()
        saved = {}
        for _, name in ipairs(globals) do saved[name] = _G[name] end
        _G.CONTEXT_ACTION_LABEL_MORE_ACTIONS, _G.FRAME_ACTION_BACK = "Actions", "Back"
        Questie.db.char = {complete = {}, hidden = {}}
        key, buttons, style = "PADRTRIGGER", {false, false, false}, "Letters"
        _G.GetCVar = function(name)
            assert.are.equal("GamePadEmulateShift", name)
            return key
        end
        _G.IsKeyDown = function() return false end
        _G.C_GamePad = {
            ButtonBindingToIndex = function(button)
                if button == "PADRTRIGGER" then return 2 end
                if button == "PAD3" then return 0 end
            end,
            GetDeviceMappedState = function() return {buttons = buttons} end,
        }
        _G.C_QuestLog = {IsOnQuest = function() return false end}
        _G.InCombatLockdown = function() return false end
        _G.InputDeviceIconSetManager = {GetActiveInputDeviceIconSet = function() return style end}
        _G.InputIconTextureSetUtility = {GetActiveInputIconButtonTextures = function(button) return {style .. "-" .. button} end}
        _G.CreateAtlasMarkup = function(atlas) return "<" .. atlas .. ">" end
        _G.GetBindingText = function(button) return button end

        dofile("Localization/l10n.lua")
        dofile("Localization/Translations/KeyboardShortcuts.lua")
        dofile("Modules/Quest/ActiveQuests.lua")
        active = QuestieLoader:ImportModule("ActiveQuests")
        dofile("Modules/Libs/GamepadButtons.lua")
        dofile("Modules/Map/GamepadMapActions.lua")
        Actions = QuestieLoader:ImportModule("GamepadMapActions")
    end)

    after_each(function()
        for _, name in ipairs(globals) do _G[name] = saved[name] end
    end)

    local available = {Id = 12, Type = "available", QuestData = {}}

    ---@param previous GamepadMapHints?
    ---@param position integer
    ---@param count integer
    local function _Hints(previous, position, count)
        return Actions.GetHints(previous, Actions.GetControls(available, count, function() return false end), position, count)
    end

    it("reads a remapped trigger from the mapped button array when the UI consumes it", function()
        local hints = _Hints(nil, 2, 4)
        assert.are.equal("Hold <Letters-PADRTRIGGER>", hints.detailHint)
        assert.are.equal(hints, _Hints(hints, 2, 4))
        buttons[3] = true
        hints = _Hints(hints, 2, 4)
        assert.is_true(hints.expanded)
        assert.is_nil(hints.actionHint)
        assert.are.equal("<Letters-PAD4> Actions", hints.menuHint)
        assert.are.equal("<Letters-PAD2> Back", hints.backHint)
        assert.are.equal("<Letters-PAD3> Next marker (2/4)", hints.cycleHint)
        style = "Shapes"
        hints = _Hints(hints, 2, 4)
        assert.are.equal("<Shapes-PAD4> Actions", hints.menuHint)
    end)

    it("keeps a dismissed gesture compact until release even over another marker", function()
        buttons[3] = true
        Actions.Dismiss()
        assert.is_false(_Hints(nil, 2, 2).expanded)
        assert.is_false(_Hints(nil, 1, 1).canOpen)
        buttons[3] = false
        _Hints(nil, 1, 1)
        buttons[3] = true
        assert.is_true(_Hints(nil, 1, 1).canOpen)
    end)

    it("uses a readable fallback for a custom modifier without Blizzard artwork", function()
        InputIconTextureSetUtility.GetActiveInputIconButtonTextures = function() end
        assert.are.equal("Hold PADRTRIGGER", _Hints(nil, 1, 1).detailHint)
    end)

    it("shows details without taking over unmodified buttons when Shift emulation is disabled", function()
        key = "NONE"
        local hints = _Hints(nil, 1, 2)
        assert.is_true(hints.expanded)
        assert.is_nil(hints.detailHint)
        assert.is_nil(hints.action)
        assert.is_false(hints.canCycle)
    end)

    it("does not cycle on the modifier itself", function()
        key, buttons[1] = "PAD3", true
        local hints = _Hints(nil, 1, 2)
        assert.is_true(hints.expanded)
        assert.is_false(hints.canCycle)
    end)

    it("ignores manual pins, party-only objectives and stale turn-ins", function()
        local quest = {}
        local data = {Id = 12, Type = "monster", QuestData = quest}
        local function IsFocused() return false end
        buttons[3] = true
        assert.is_nil(Actions.GetControls(data, 1, IsFocused).action)
        active.Add(12, quest)
        _G.C_QuestLog.IsOnQuest = function() return true end
        data.ObjectiveData = {IsPartyObjective = true}
        assert.is_nil(Actions.GetControls(data, 1, IsFocused).action)
        data.ObjectiveData = nil
        data.Type = "manual"
        assert.is_nil(Actions.GetControls(data, 1, IsFocused).action)
        data.Type = "complete"
        assert.are.equal("focus", Actions.GetControls(data, 1, IsFocused).action)
        active.Add(12, {})
        assert.is_nil(Actions.GetControls(data, 1, IsFocused).action)
    end)

    it("does not offer to hide a quest accepted since the marker was drawn", function()
        buttons[3] = true
        assert.is_true(Actions.GetControls(available, 1, function() return false end).canOpen)
        _G.C_QuestLog.IsOnQuest = function() return true end
        assert.is_false(Actions.GetControls(available, 1, function() return false end).canOpen)
    end)
end)
