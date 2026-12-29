dofile("setupTests.lua")

describe("TrackerQuestTimers", function()

    ---@type TrackerQuestTimers
    local TrackerQuestTimers
    local savedGlobals
    local globalNames = {
        "C_QuestLog", "GetQuestLogIndexByID", "GetQuestTimers", "GetQuestLogSelection",
        "SelectQuestLogEntry", "GetQuestLogTimeLeft", "SecondsToTime",
    }

    before_each(function()
        savedGlobals = {}
        for _, name in ipairs(globalNames) do
            savedGlobals[name] = _G[name]
        end
        _G.C_QuestLog = {}
        dofile("Modules/Tracker/TrackerQuestTimers.lua")
        TrackerQuestTimers = QuestieLoader:ImportModule("TrackerQuestTimers")
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do
            _G[name] = savedGlobals[name]
        end
    end)

    describe("GetRemainingTimeByQuestId", function()
        it("matches modern timer records by quest ID without changing quest-log selection", function()
            C_QuestLog.GetQuestTimers = function()
                return {{questID = 999, questTimer = 12}, {questID = 33, questTimer = 81}}
            end
            _G.SecondsToTime = spy.new(function() return "1 Min 21 Sec" end)
            _G.SelectQuestLogEntry = spy.new(function() end)

            local text, seconds = TrackerQuestTimers:GetRemainingTimeByQuestId(33)

            assert.are.equal("1 Min 21 Sec", text)
            assert.are.equal(81, seconds)
            assert.spy(SecondsToTime).was.called_with(81, false, false)
            assert.spy(SelectQuestLogEntry).was.not_called()
            assert.is_nil(TrackerQuestTimers:GetRemainingTimeByQuestId(783))
        end)

        it("should return nil if questLogIndex is nil", function()
            _G.GetQuestLogIndexByID = function()
                return nil
            end

            local result = TrackerQuestTimers:GetRemainingTimeByQuestId(1)

            assert.is_nil(result)
        end)

        it("should return nil if questTimers is nil", function()
            _G.GetQuestLogIndexByID = function()
                return 1
            end
            _G.GetQuestTimers = function()
                return nil
            end

            local result = TrackerQuestTimers:GetRemainingTimeByQuestId(1)

            assert.is_nil(result)
        end)

        it("should return nil if GetQuestLogTimeLeft returns nil", function()
            _G.GetQuestLogIndexByID = function()
                return 1
            end
            _G.GetQuestTimers = function()
                return 1
            end
            _G.GetQuestLogSelection = function()
                return 2
            end
            _G.SelectQuestLogEntry = function()end
            _G.GetQuestLogTimeLeft = function()
                return nil
            end

            local result = TrackerQuestTimers:GetRemainingTimeByQuestId(1)

            assert.is_nil(result)
        end)

        it("should return timeRemainingString and timeRemaining", function()
            _G.GetQuestLogIndexByID = function()
                return 123
            end
            _G.GetQuestTimers = function()
                return 1
            end
            _G.GetQuestLogSelection = function()
                return 456
            end
            _G.SelectQuestLogEntry = spy.new(function() end)
            _G.GetQuestLogTimeLeft = function()
                return 81
            end
            _G.SecondsToTime = function()
                return "2 |4Min:Mins; 21 |4Sec:Secs;"
            end

            local timeRemainingString, timeRemaining = TrackerQuestTimers:GetRemainingTimeByQuestId(1)

            assert.is_equal("2 |4Min:Mins; 21 |4Sec:Secs;", timeRemainingString)
            assert.is_equal(81, timeRemaining)

            assert.spy(_G.SelectQuestLogEntry).was.called_with(123)
            assert.spy(_G.SelectQuestLogEntry).was.called_with(456)
        end)
    end)

    describe("RefreshForLayout", function()
        it("matches the current log, including a zero-second timer, and forgets expired timers", function()
            local quests = {[1] = {Id = 1}, [2] = {Id = 2, trackTimedQuest = true}}
            local timers = {{questID = 1, questTimer = 0}, {questID = 3, questTimer = 90}}
            C_QuestLog.GetQuestTimers = function() return timers end

            TrackerQuestTimers.RefreshForLayout(quests)
            assert.is_true(quests[1].trackTimedQuest)
            assert.is_false(quests[2].trackTimedQuest)

            timers = {}
            TrackerQuestTimers.RefreshForLayout(quests)
            assert.is_false(quests[1].trackTimedQuest)
        end)

        it("still checks quests individually and restores the log selection for timers without IDs", function()
            local quests = {[1] = {Id = 1}, [2] = {Id = 2}}
            ---@param id QuestId
            _G.GetQuestLogIndexByID = function(id) return id end
            _G.GetQuestTimers = function() return 30 end
            _G.GetQuestLogSelection = function() return 9 end
            _G.SelectQuestLogEntry = spy.new(function() end)
            ---@param index number
            _G.GetQuestLogTimeLeft = function(index) if index == 1 then return 30 end end
            _G.SecondsToTime = tostring

            TrackerQuestTimers.RefreshForLayout(quests)

            assert.is_true(quests[1].trackTimedQuest)
            assert.is_false(quests[2].trackTimedQuest)
            assert.spy(_G.SelectQuestLogEntry).was.called_with(9)
        end)
    end)

    describe("UpdateTimerFrame", function()
        local frame

        before_each(function()
            local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
            QuestieTracker.disableHooks = nil
            Questie.db.profile.trackerEnabled = true
            Questie.db.char.isTrackerExpanded = true
            local timers = {{questID = 1, questTimer = 1}}
            _G.C_QuestLog = {GetQuestTimers = function() return timers end}
            _G.SecondsToTime = function() return "1 Sec" end
            frame = {label = {activeTimer = true, SetText = spy.new(function() end), SetFont = function() end}}
            TrackerQuestTimers:UpdateAndGetRemainingTime({Id = 1}, frame, false)
            timers[1] = nil
        end)

        it("should clear the label and retire the timer when it expired", function()
            TrackerQuestTimers:UpdateTimerFrame()
            TrackerQuestTimers:UpdateTimerFrame()

            assert.spy(frame.label.SetText).was.called(1)
            assert.spy(frame.label.SetText).was.called_with(frame.label, "")
        end)

        it("should not touch a label whose line was reused", function()
            frame.label.activeTimer = nil

            TrackerQuestTimers:UpdateTimerFrame()

            assert.spy(frame.label.SetText).was_not.called()
        end)
    end)
end)
