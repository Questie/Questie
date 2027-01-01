dofile("setupTests.lua")

describe("GamepadMapMenu", function()
    local previousProfile
    local Menu, icon, tracker, waypoint, current, tracked, oldQuest, oldSelect, oldBack, oldTrack

    before_each(function()
        previousProfile = Questie.db.profile
        Questie.db.profile = {trackerEnabled = true}
        oldQuest, oldSelect, oldBack, oldTrack = _G.YES, _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK, _G.TRACK_QUEST
        _G.YES, _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK, _G.TRACK_QUEST = "Yes", "Select", "Back", "Track Quest"
        dofile("Localization/l10n.lua")
        QuestieLoader:ImportModule("GamepadMapActions").GetTarget = function() return current end
        QuestieLoader:ImportModule("GamepadButtons").Glyph = function(key) return key end
        QuestieLoader:ImportModule("QuestieLib").GetColoredQuestName = function() return "The quest" end
        waypoint = QuestieLoader:ImportModule("MapWaypoint")
        waypoint.Offer = function() return {action = "replace"} end
        waypoint.Apply = spy.new(function() return true end)
        tracked, current = false, "accepted"
        tracker = {started = true, IsTrackedByQuestie = function() return tracked end,
            TrackQuestId = spy.new(function() end), UntrackQuestId = spy.new(function() end)}
        icon = {data = {Id = 93, QuestData = {}, ObjectiveData = {}}, UiMapID = 1433, x = 26, y = 55.5}
        dofile("Modules/Map/GamepadMapMenu.lua")
        Menu = QuestieLoader:ImportModule("GamepadMapMenu")
    end)

    after_each(function()
        Questie.db.profile = previousProfile
        _G.YES, _G.ACTION_LABEL_SELECT, _G.FRAME_ACTION_BACK, _G.TRACK_QUEST = oldQuest, oldSelect, oldBack, oldTrack
    end)

    it("names the location, backs out one level and requires confirmation before replacing a waypoint", function()
        local tip = {ClearLines = function() end, AddLine = spy.new(function() end), AddDoubleLine = function() end, Show = function() end}
        local menu = Menu.Open(icon, tracker)
        assert.are.equal("stay", Menu.Press(menu, "PAD1", tracker))
        Menu.Show(menu, tip)
        assert.spy(tip.AddLine).was.called_with(tip, "Replace waypoint?", 1, 1, 1)
        assert.spy(tip.AddLine).was.called_with(tip, "Set waypoint here (26.0, 55.5)", 1, 0.82, 0)
        assert.are.equal("stay", Menu.Press(menu, "PAD2", tracker))
        assert.spy(waypoint.Apply).was.not_called()
        assert.are.equal("stay", Menu.Press(menu, "PAD1", tracker))
        assert.are.equal("close", Menu.Press(menu, "PAD1", tracker))
        assert.spy(waypoint.Apply).was.called_with(menu.waypoint, icon)
    end)

    it("invalidates the original spawn when a frame is reused for the same objective", function()
        local menu = Menu.Open(icon, tracker)
        assert.is_true(Menu.IsCurrent(menu, icon))
        icon.x = 28
        assert.is_false(Menu.IsCurrent(menu, icon))
        icon.x = 26
        icon.data.ObjectiveData = {}
        assert.is_false(Menu.IsCurrent(menu, icon))
    end)

    it("does not turn a pending Track into Untrack after an external change", function()
        local menu = Menu.Open(icon, tracker)
        Menu.Press(menu, "PADDDOWN", tracker)
        tracked = true
        assert.are.equal("close", Menu.Press(menu, "PAD1", tracker))
        assert.spy(tracker.TrackQuestId).was.not_called()
        assert.spy(tracker.UntrackQuestId).was.not_called()
        menu = Menu.Open(icon, tracker)
        Menu.Press(menu, "PADDDOWN", tracker)
        Menu.Press(menu, "PAD1", tracker)
        assert.spy(tracker.UntrackQuestId).was.called_with(tracker, 93)
    end)

    it("checks tracker eligibility when opening and confirming alongside a user-owned marker", function()
        waypoint.Offer = function() return nil end
        local menu = Menu.Open(icon, tracker)
        Questie.db.profile.trackerEnabled = false
        assert.is_false(Menu.CanManage(icon, tracker))
        assert.is_nil(Menu.Open(icon, tracker))
        assert.are.equal("close", Menu.Press(menu, "PAD1", tracker))
        assert.spy(tracker.TrackQuestId).was.not_called()
    end)

    it("retains Hide after the player backs out of the selected waypoint action", function()
        current = "available"
        local menu = Menu.Open(icon, tracker)
        Menu.Press(menu, "PADDDOWN", tracker)
        assert.are.equal("hide", Menu.Press(menu, "PAD1", tracker))
        current = "accepted"
        assert.is_false(Menu.IsCurrent(menu, icon))
    end)
end)
