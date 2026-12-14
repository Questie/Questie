---@diagnostic disable: param-type-mismatch
dofile("setupTests.lua")

describe("FocusQuest", function()
    ---@type TrackerUtils
    local TrackerUtils
    ---@type MapIconVisibility
    local MapIconVisibility
    ---@type QuestieTracker
    local QuestieTracker

    local canFocus

    before_each(function()
        _G.Questie.API.isReady = true
        Questie.db.char.TrackerFocus = nil
        canFocus = true

        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        TrackerUtils.FocusQuest = spy.new(function() return canFocus end)
        TrackerUtils.UnFocus = spy.new(function() end)
        MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
        MapIconVisibility.ToggleQuestNotes = spy.new(function() end)
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        QuestieTracker.Update = spy.new(function() end)
        QuestieLoader:ImportModule("QuestieCombatQueue").Queue = function(_, callback) callback() end

        dofile("Public/FocusQuest.lua")
    end)

    describe("SetFocusQuest", function()
        it("should focus the quest, hide the other quest icons and update the tracker", function()
            local result = _G.Questie.API.SetFocusQuest(123)

            assert.is_true(result)
            assert.spy(TrackerUtils.FocusQuest).was.called_with(TrackerUtils, 123)
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(false)
            assert.spy(QuestieTracker.Update).was.called()
        end)

        it("should return false and change nothing else when the quest can not be focused", function()
            canFocus = false

            local result = _G.Questie.API.SetFocusQuest(123)

            assert.is_false(result)
            assert.spy(TrackerUtils.FocusQuest).was.called_with(TrackerUtils, 123)
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("should return false without focusing when Questie is not ready", function()
            _G.Questie.API.isReady = false

            local result = _G.Questie.API.SetFocusQuest(123)

            assert.is_false(result)
            assert.spy(TrackerUtils.FocusQuest).was.not_called()
        end)

        it("should return true without focusing again when the quest is already focused", function()
            Questie.db.char.TrackerFocus = 123

            local result = _G.Questie.API.SetFocusQuest(123)

            assert.is_true(result)
            assert.spy(TrackerUtils.FocusQuest).was.not_called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("should focus the new quest when another quest is focused", function()
            Questie.db.char.TrackerFocus = 456

            local result = _G.Questie.API.SetFocusQuest(123)

            assert.is_true(result)
            assert.spy(TrackerUtils.FocusQuest).was.called_with(TrackerUtils, 123)
        end)

        it("should error when questId is not a positive number", function()
            assert.has_error(function()
                _G.Questie.API.SetFocusQuest(0)
            end, "Questie.API.SetFocusQuest: questId must be a positive number")
            assert.has_error(function()
                _G.Questie.API.SetFocusQuest(-5)
            end)
            assert.spy(TrackerUtils.FocusQuest).was.not_called()
        end)

        it("should blame the caller for an invalid questId", function()
            local ok, err = pcall(function()
                _G.Questie.API.SetFocusQuest("123")
            end)

            assert.is_false(ok)
            assert.matches("^FocusQuest%.test%.lua:%d+: ", err:match("[^/\\]+$"))
        end)

        it("should error when questId is not a number", function()
            assert.has_error(function()
                _G.Questie.API.SetFocusQuest(nil)
            end)
            assert.has_error(function()
                _G.Questie.API.SetFocusQuest("123")
            end)
            assert.has_error(function()
                _G.Questie.API.SetFocusQuest({})
            end)
            assert.spy(TrackerUtils.FocusQuest).was.not_called()
        end)
    end)

    describe("ClearFocusQuest", function()
        it("should unfocus the quest, show the quest icons and update the tracker", function()
            Questie.db.char.TrackerFocus = 123

            local result = _G.Questie.API.ClearFocusQuest()

            assert.is_true(result)
            assert.spy(TrackerUtils.UnFocus).was.called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(true)
            assert.spy(QuestieTracker.Update).was.called()
        end)

        it("should return false and do nothing when no quest is focused", function()
            local result = _G.Questie.API.ClearFocusQuest()

            assert.is_false(result)
            assert.spy(TrackerUtils.UnFocus).was.not_called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("should return false and do nothing when Questie is not ready", function()
            _G.Questie.API.isReady = false
            Questie.db.char.TrackerFocus = 123

            local result = _G.Questie.API.ClearFocusQuest()

            assert.is_false(result)
            assert.spy(TrackerUtils.UnFocus).was.not_called()
        end)
    end)
end)
