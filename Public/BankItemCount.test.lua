dofile("setupTests.lua")

describe("SetBankItemCountProvider", function()
    local data, tracker, errorHandler

    before_each(function()
        data = QuestieLoader:ImportModule("TrackerData")
        tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.QueueUpdate = spy.new(function() end)
        Questie.API.isReady = true
        Questie.db.profile.trackerShowBankCounts = true
        errorHandler = _G.CallErrorHandler
        _G.CallErrorHandler = function() end
        dofile("Public/BankItemCount.lua")
    end)

    after_each(function()
        _G.CallErrorHandler = errorHandler
        data.bankItemCountProvider = nil
    end)

    it("accepts a provider after startup and allows a reset", function()
        Questie.API.isReady = false
        Questie.API.SetBankItemCountProvider(false)
        assert.spy(tracker.QueueUpdate).was.not_called()
        Questie.API.isReady = true
        assert.has_error(function() Questie.API.SetBankItemCountProvider(false) end)
        Questie.API.SetBankItemCountProvider(function(id) return id == 7974 and 5 or 0 end)
        assert.are.equal(5, data.bankItemCountProvider(7974))
        assert.are.equal(0, data.bankItemCountProvider(123))
        Questie.API.SetBankItemCountProvider(nil)
        assert.is_nil(data.bankItemCountProvider)
        assert.spy(tracker.QueueUpdate).was.called(2)
    end)

    it("ignores invalid counts and isolates provider errors", function()
        Questie.db.profile.trackerShowBankCounts = false
        for _, invalid in ipairs({-1, 0.5, "3", false}) do
            Questie.API.SetBankItemCountProvider(function() return invalid end)
            assert.is_nil(data.bankItemCountProvider(7974))
        end
        Questie.API.SetBankItemCountProvider(function() error("unavailable") end)
        assert.is_nil(data.bankItemCountProvider(7974))
        assert.spy(tracker.QueueUpdate).was.not_called()
    end)
end)
