local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---Work that goes through whole databases, like searching for a name or sorting quests into categories.
---@class JourneyThread
local JourneyThread = QuestieLoader:CreateModule("JourneyThread")

---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")

local budget = ThreadLib.CreateFrameBudget(0.008)
-- Of each frame, for each work in the background
local BACKGROUND_SECONDS = 0.002

---Has to be called often enough for the steps in between to be short.
JourneyThread.YieldIfNeeded = budget.YieldIfSpent

---Nothing of the Journey happens in combat. The player's own combat state counts too: in a combat the player logged in
---to, the lockdown only starts after the login.
---@return boolean
function JourneyThread.IsInCombat()
    return InCombatLockdown() or UnitAffectingCombat("player")
end

---@param name string What the profiler calls it
---@param yieldIfNeeded async fun() Of the budget the work runs in
---@param work async fun(yieldIfNeeded: async fun())
---@return Ticker timer Cancelling it stops the work
local function _Start(name, yieldIfNeeded, work)
    return (ThreadLib.Thread(function()
        -- So that what the work does before it first checks counts as well, and waits when other work spent the frame already
        yieldIfNeeded()
        work(yieldIfNeeded)
    end, 0, "Error in " .. name .. ":", nil, nil, name))
end

---Starts work that can yield. It runs from the next frame on.
---@param name string What the profiler calls it
---@param work async fun(yieldIfNeeded: async fun()) Is given JourneyThread.YieldIfNeeded
---@return Ticker timer Cancelling it stops the work
function JourneyThread.Start(name, work)
    return _Start(name, JourneyThread.YieldIfNeeded, work)
end

---Starts work that is done before it is asked for, in a small share of each frame of its own. Next to the budget of the other
---work instead of from it: otherwise what is shown waits for it, as the work that started first spends the budget of each
---frame first. It waits while the player is in combat, which closes the Journey: the frames of a fight are worth more.
---@param name string What the profiler calls it
---@param work async fun(yieldIfNeeded: async fun()) Has to yield with what it is given
---@return Ticker timer Cancelling it stops the work
function JourneyThread.StartInBackground(name, work)
    local budget = ThreadLib.CreateFrameBudget(BACKGROUND_SECONDS)
    ---@async
    local function YieldIfNeeded()
        budget.YieldIfSpent()
        while JourneyThread.IsInCombat() do
            coroutine.yield()
        end
    end
    return _Start(name, YieldIfNeeded, work)
end

return JourneyThread
