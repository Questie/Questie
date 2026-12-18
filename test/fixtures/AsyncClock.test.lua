dofile("setupTests.lua")
local Clock = dofile("test/fixtures/AsyncClock.lua")

describe("AsyncClock", function()
    ---@type AsyncClock
    local clock
    before_each(function() clock = Clock.Install() end)
    after_each(function() clock:Restore() end)

    it("orders deadlines and defers nested zero-delay callbacks", function()
        ---@type string[]
        local seen = {}
        C_Timer.After(1.5, function() seen[#seen + 1] = "debounce" end)
        C_Timer.After(0.5, function()
            seen[#seen + 1] = "first"
            C_Timer.After(0, function() seen[#seen + 1] = "next" end)
        end)
        C_Timer.After(0.5, function() seen[#seen + 1] = "second" end)
        clock:Advance(1.5)
        assert.are.same({"first", "second", "debounce"}, seen)
        assert.are.equal(1.5, GetTime())
        clock:Advance()
        assert.are.equal("next", seen[4])
    end)

    it("honors cancellation within a frame and fires finite tickers once per frame", function()
        local calls, later = 0, nil
        C_Timer.After(0, function() later:Cancel() end)
        later = C_Timer.NewTimer(0, function() error("cancelled") end)
        C_Timer.NewTicker(0.1, function() calls = calls + 1 end, 2)
        clock:Advance(1)
        assert.are.equal(1, calls)
        clock:Drain()
        assert.are.equal(2, calls)
        assert.is_true(later:IsCancelled())
    end)

    it("runs real ThreadLib yields and its separate completion tick", function()
        dofile("Modules/Libs/ThreadLib.lua")
        ---@type ThreadLib
        local threads = QuestieLoader:ImportModule("ThreadLib")
        local phase
        threads.ThreadCallbackInstant(function()
            phase = "drawing"
            coroutine.yield()
            phase = "drawn"
        end, function() phase = "finished" end)
        clock:Advance()
        assert.are.equal("drawing", phase)
        clock:Advance()
        assert.are.equal("drawn", phase)
        clock:Advance()
        assert.are.equal("finished", phase)
        clock:Drain(0)
    end)

    it("allows recovery during error handling and keeps later callbacks runnable", function()
        local service = { Load = function() return "loaded" end }
        clock:FailNext(service, "Load", "injected failure")
        local result
        C_Timer.After(0, function() service.Load() end)
        C_Timer.After(0, function() result = service.Load() end)
        assert.has_error(function() clock:Advance() end, "injected failure")
        clock:Drain()
        assert.are.equal("loaded", result)
    end)

    it("bounds retries and restores even an unused injection", function()
        local service = { Load = function() return true end }
        clock:FailNext(service, "Load", "unused")
        C_Timer.NewTicker(0, function() end)
        assert.has_error(function() clock:Drain(3) end, "timer queue did not drain")
        clock:Restore()
        assert.is_true(service.Load())
        clock:Drain(0)
    end)
end)
