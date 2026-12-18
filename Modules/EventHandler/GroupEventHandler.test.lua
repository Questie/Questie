dofile("setupTests.lua")

describe("GroupEventHandler", function()
    ---@type GroupEventHandler
    local GroupEventHandler
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type QuestieComms
    local QuestieComms
    ---@type CommsVisibility
    local CommsVisibility
    ---@type QuestiePartyObjectives
    local QuestiePartyObjectives
    ---@type SecretUnitTooltipCache
    local SecretUnitTooltipCache

    before_each(function()
        _G.GetNumGroupMembers = function() return 2 end

        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestiePlayer.numberOfGroupMembers = 2

        QuestieComms = QuestieLoader:ImportModule("QuestieComms")
        QuestieComms.remoteQuestLogs = {}
        QuestieComms.PruneRemotePlayers = spy.new(function() return false end)
        QuestieComms.RemoveAllRemoteGroupPlayers = spy.new(function() end)
        QuestieComms.ResetAll = spy.new(function() end)

        CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
        CommsVisibility.PruneRemotePlayers = spy.new(function() end)
        CommsVisibility.ScheduleSnapshot = spy.new(function() end)
        CommsVisibility.ResetAll = spy.new(function() end)

        QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
        QuestiePartyObjectives.ScheduleUpdate = spy.new(function() end)
        QuestiePartyObjectives.Clear = spy.new(function() end)

        SecretUnitTooltipCache = QuestieLoader:ImportModule("SecretUnitTooltipCache")
        SecretUnitTooltipCache.Invalidate = spy.new(function() end)

        dofile("Modules/EventHandler/GroupEventHandler.lua")
        GroupEventHandler = QuestieLoader:ImportModule("GroupEventHandler")
    end)

    it("requests party logs directly once another member is present", function()
        local tick
        local timer = {Cancel = spy.new(function() end)}
        _G.C_Timer = {NewTicker = function(_, callback)
            tick = callback
            return timer
        end}
        _G.UnitInRaid = function() return false end
        _G.UnitInParty = function(unit) return unit == "player" end
        QuestieComms.RequestQuestLog = spy.new(function() end)
        QuestieLoader:ImportModule("DailyQuestComms").RequestUnavailableDailyQuests = function() end

        GroupEventHandler.GroupJoined()
        tick()
        assert.spy(QuestieComms.RequestQuestLog).was.not_called()
        assert.spy(timer.Cancel).was.not_called()

        _G.UnitInParty = function() return true end
        tick()
        assert.spy(QuestieComms.RequestQuestLog).was.called(1)
        assert.spy(timer.Cancel).was.called(1)
    end)

    it("should redraw after a same-size roster replacement prunes a former member", function()
        QuestieComms.PruneRemotePlayers = spy.new(function() return true end)

        GroupEventHandler.GroupRosterUpdate()

        assert.spy(QuestieComms.PruneRemotePlayers).was.called_with(QuestieComms)
        assert.spy(CommsVisibility.ScheduleSnapshot).was.called_with(CommsVisibility, "GROUP_ROSTER_UPDATE")
        assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.called_with(QuestiePartyObjectives)
    end)

    it("should invalidate the secret unit candidates when the group size changes", function()
        _G.GetNumGroupMembers = function() return 3 end

        GroupEventHandler.GroupRosterUpdate()

        assert.spy(SecretUnitTooltipCache.Invalidate).was.called(1)
    end)

    it("should not redraw for an unchanged roster", function()
        GroupEventHandler.GroupRosterUpdate()

        assert.spy(QuestieComms.PruneRemotePlayers).was.called_with(QuestieComms)
        assert.spy(CommsVisibility.ScheduleSnapshot).was.not_called()
        assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.not_called()
        assert.spy(SecretUnitTooltipCache.Invalidate).was.not_called()
    end)

    it("should remove only group quest data when the local player leaves", function()
        GroupEventHandler.GroupLeft()

        assert.spy(QuestieComms.RemoveAllRemoteGroupPlayers).was.called_with(QuestieComms)
        assert.spy(QuestieComms.ResetAll).was.not_called()
        assert.spy(CommsVisibility.ResetAll).was.called_with(CommsVisibility)
        assert.spy(QuestiePartyObjectives.Clear).was.called_with(QuestiePartyObjectives)
    end)
end)
