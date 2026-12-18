dofile("setupTests.lua")

describe("QuestFocus", function()
    ---@type QuestFocus
    local QuestFocus
    ---@type TrackerUtils
    local TrackerUtils
    ---@type QuestieCompat
    local QuestieCompat
    ---@type MapIconVisibility
    local visibility
    local superTracked

    before_each(function()
        Questie.db.profile.trackerFollowSuperTracking = false
        Questie.db.char.TrackerFocus, superTracked = nil, nil
        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        TrackerUtils.ShowQuestOnMap = spy.new(function() end)
        TrackerUtils.UnFocus = function() Questie.db.char.TrackerFocus = nil end
        visibility = QuestieLoader:ImportModule("MapIconVisibility")
        visibility.ToggleQuestNotes = spy.new(function() end)
        QuestieLoader:ImportModule("QuestieTracker").QueueUpdate = spy.new(function() end)
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        QuestieCompat.GetSuperTrackedQuestID = function() return superTracked end
        ---@param id QuestId
        QuestieCompat.SetSuperTrackedQuestID = function(id) superTracked = id end
        QuestieCompat.OpenWorldMap = spy.new(function() end)

        dofile("Modules/Tracker/QuestFocus.lua")
        QuestFocus = QuestieLoader:ImportModule("QuestFocus")
    end)

    it("toggles the selected quest and its map notes without navigating", function()
        local quest = {Id = 123}
        ---@param _ TrackerUtils
        ---@param id QuestId
        ---@param expected Quest
        TrackerUtils.FocusQuest = function(_, id, expected)
            assert.are.equal(quest, expected)
            Questie.db.char.TrackerFocus = id
            return true
        end

        assert.is_false(QuestFocus.IsFocused(123))
        assert.are.equal("questie", QuestFocus.ToggleFocus(123, quest))
        assert.is_true(QuestFocus.IsFocused(123))
        assert.is_nil(QuestFocus.ToggleFocus(123, quest))
        assert.is_false(QuestFocus.IsFocused(123))
        assert.spy(visibility.ToggleQuestNotes).was.called_with(false)
        assert.spy(visibility.ToggleQuestNotes).was.called_with(true)
        assert.spy(TrackerUtils.ShowQuestOnMap).was.not_called()
        assert.spy(QuestieCompat.OpenWorldMap).was.not_called()
    end)

    it("remembers a Blizzard-only choice until something else changes super tracking", function()
        TrackerUtils.FocusQuest = function() return false end

        assert.are.equal("blizzard", QuestFocus.ToggleFocus(123, nil))
        assert.is_true(QuestFocus.IsFocused(123))
        superTracked = 456
        assert.is_false(QuestFocus.IsFocused(456))
        superTracked = 123
        assert.is_false(QuestFocus.IsFocused(123))
        assert.spy(QuestieCompat.OpenWorldMap).was.not_called()
    end)
end)
