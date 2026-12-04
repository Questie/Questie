dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")

describe("JourneyThread", function()
    ---@type JourneyThread
    local JourneyThread
    local ui
    local originalQuestie, originalUnitAffectingCombat, errors

    before_each(function()
        ui = FakeUI.Install()
        originalQuestie, originalUnitAffectingCombat, errors = _G.Questie, _G.UnitAffectingCombat, {}
        _G.Questie = {Error = function(message) table.insert(errors, message) end}

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Modules/Libs/ThreadLib.lua")
        dofile("Modules/Journey/Data/JourneyThread.lua")
        JourneyThread = QuestieLoader:ImportModule("JourneyThread")
    end)

    after_each(function()
        _G.Questie, _G.UnitAffectingCombat = originalQuestie, originalUnitAffectingCombat
        ui.Restore()
    end)

    it("should spread slow work over several frames", function()
        ui.clockStep = 0.003
        local done = 0
        JourneyThread.Start("JourneyTest", function()
            for _ = 1, 20 do
                JourneyThread.YieldIfNeeded()
                done = done + 1
            end
        end)

        ui.RunFrame()
        assert.is_true(done > 0 and done < 10)

        ui.RunUntilIdle()
        assert.are.equal(20, done)
    end)

    it("should count what work does before it first checks, also for work that is started after it", function()
        local done = {}
        JourneyThread.Start("JourneyTest", function()
            ui.clock = ui.clock + 0.01 -- More than a frame may take
            JourneyThread.YieldIfNeeded()
            table.insert(done, "first")
        end)
        JourneyThread.Start("JourneyTest", function() table.insert(done, "second") end)

        ui.RunFrame()
        assert.are_same({}, done)

        ui.RunUntilIdle()
        assert.are_same({"first", "second"}, done)
    end)

    -- Work that started first spends the budget of a frame first
    it("should do work in the background next to other work, without either waiting for the other", function()
        ui.clockStep = 0.0001
        local inBackground, shown = 0, 0
        JourneyThread.StartInBackground("JourneyTest", function(yieldIfNeeded)
            for _ = 1, 100 do
                yieldIfNeeded()
                inBackground = inBackground + 1
            end
        end)
        JourneyThread.Start("JourneyTest", function()
            for _ = 1, 100 do
                JourneyThread.YieldIfNeeded()
                shown = shown + 1
            end
        end)

        ui.RunFrame()

        assert.is_true(shown > 0, "the work that is shown waits")
        assert.is_true(inBackground > 0, "the work in the background waits")
        assert.is_true(inBackground * 3 < shown, "the work in the background takes as much of the frame as the other")
    end)

    -- Combat closes the Journey, and its frames are worth more. The player's own combat state counts too, see IsInCombat.
    it("should wait with work in the background while the player is in combat", function()
        local isInCombat = true
        _G.UnitAffectingCombat = function(unit) return unit == "player" and isInCombat end
        local inBackground, shown = 0, 0
        JourneyThread.StartInBackground("JourneyTest", function(yieldIfNeeded)
            yieldIfNeeded()
            inBackground = inBackground + 1
        end)
        JourneyThread.Start("JourneyTest", function() shown = shown + 1 end)

        ui.RunFrame()
        ui.RunFrame()
        assert.are_same({0, 1}, {inBackground, shown})

        isInCombat = false
        ui.RunUntilIdle()
        assert.are.equal(1, inBackground)
    end)

    it("should be possible to stop", function()
        local hasRun = false
        local timer = JourneyThread.Start("JourneyTest", function() hasRun = true end)

        timer:Cancel()
        ui.RunUntilIdle()

        assert.is_false(hasRun)
    end)

    it("should say what went wrong where", function()
        JourneyThread.Start("JourneyTest", function() error("no such quest") end)

        ui.RunUntilIdle()

        assert.are_same({"Error in JourneyTest:"}, errors)
    end)
end)
