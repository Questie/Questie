-- Load before ThreadLib. The real scheduler captures C_Timer.NewTicker when its file loads.
-- One Advance call is one rendered frame, even when it jumps over a long debounce.
---@class AsyncClock
---@field now number Simulated seconds since installation.
---@field private timers AsyncTimer[]
---@field private restore fun()[]
local Clock = {}
Clock.__index = Clock

---@class AsyncTimer
---@field due number
---@field interval number
---@field remaining? integer Nil repeats until cancelled.
---@field callback fun(timer: AsyncTimer)
---@field cancelled boolean
local Timer = {}
Timer.__index = Timer

---Cancellation also applies to a timer waiting its turn in the current frame.
function Timer:Cancel()
    self.cancelled = true
end

---@return boolean
function Timer:IsCancelled()
    return self.cancelled
end

---Replace a dependency for this test. Restore unwinds replacements in reverse order.
---@param owner table
---@param key string
---@param value any
function Clock:Replace(owner, key, value)
    local previous = rawget(owner, key)
    self.restore[#self.restore + 1] = function() owner[key] = previous end
    owner[key] = value
end

---Fail exactly one call, restoring the real function before the caller's error handler runs.
---@param owner table
---@param key string
---@param message string
function Clock:FailNext(owner, key, message)
    local previous = assert(owner[key], key .. " is missing")
    self:Replace(owner, key, function()
        owner[key] = previous
        error(message, 0)
    end)
end

---Install a fresh clock. Call Restore from after_each even if a callback fails.
---@return AsyncClock
function Clock.Install()
    local clock = setmetatable({ now = 0, timers = {}, restore = {} }, Clock)
    ---@param seconds number
    ---@param callback fun(timer: AsyncTimer)
    ---@param iterations? integer
    local function NewTicker(seconds, callback, iterations)
        assert(seconds >= 0 and seconds < math.huge, "expected a finite nonnegative delay")
        assert(not iterations or (iterations > 0 and iterations % 1 == 0), "invalid ticker count")
        local timer = setmetatable({
            due = clock.now + seconds, interval = seconds, remaining = iterations, callback = callback, cancelled = false,
        }, Timer)
        clock.timers[#clock.timers + 1] = timer
        return timer
    end

    local function Now() return clock.now end
    clock:Replace(_G, "GetTime", Now)
    clock:Replace(_G, "GetTimePreciseSec", Now)
    clock:Replace(_G, "C_Timer", {
        NewTicker = NewTicker,
        ---@param seconds number
        ---@param callback fun(timer: AsyncTimer)
        NewTimer = function(seconds, callback) return NewTicker(seconds, callback, 1) end,
        ---@param seconds number
        ---@param callback fun()
        After = function(seconds, callback)
            NewTicker(seconds, function() callback() end, 1)
        end,
    })
    return clock
end

---Run due timers in deadline order, breaking ties by registration order. A timer created by a
---callback waits until the next frame. Exceptions propagate with the remaining work still queued.
---@param seconds? number Elapsed time in seconds. Defaults to one frame at 60 FPS.
function Clock:Advance(seconds)
    seconds = seconds or 1 / 60
    assert(seconds >= 0 and seconds < math.huge, "invalid frame duration")
    self.now = self.now + seconds
    ---@type AsyncTimer[]
    local ready = {}
    for _, timer in ipairs(self.timers) do
        if not timer.cancelled and timer.due <= self.now + 1e-9 then
            local index = #ready + 1
            while index > 1 and ready[index - 1].due > timer.due do
                ready[index] = ready[index - 1]
                index = index - 1
            end
            ready[index] = timer
        end
    end
    for _, timer in ipairs(ready) do
        if not timer.cancelled then
            if timer.remaining then timer.remaining = timer.remaining - 1 end
            if timer.remaining == 0 then timer:Cancel() end
            timer.due = self.now + timer.interval
            timer.callback(timer)
        end
    end
    for i = #self.timers, 1, -1 do
        if self.timers[i].cancelled then table.remove(self.timers, i) end
    end
end

---Jump to each next deadline. A recurring callback or a stuck retry must fail the test instead of hanging it.
---@param maxFrames? integer Defaults to 100. Drive permanent tickers explicitly with Advance.
function Clock:Drain(maxFrames)
    local remaining = maxFrames or 100
    while true do
        local due
        for _, timer in ipairs(self.timers) do
            if not timer.cancelled and (not due or timer.due < due) then due = timer.due end
        end
        if not due then return end
        assert(remaining > 0, "timer queue did not drain")
        self:Advance(due > self.now and due - self.now or nil)
        remaining = remaining - 1
    end
end

---Discard pending work and restore all globals and dependencies replaced by this clock.
function Clock:Restore()
    self.timers = {}
    for i = #self.restore, 1, -1 do self.restore[i]() end
    self.restore = {}
end

return Clock
