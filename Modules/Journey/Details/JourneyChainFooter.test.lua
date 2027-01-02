dofile("setupTests.lua")

describe("JourneyChainFooter", function()
    ---@type JourneyChainFooter
    local JourneyChainFooter
    local statuses

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        statuses = {}
        QuestieLoader:ImportModule("JourneyChainStatus").Get = function(id) return statuses[id] end

        dofile("Modules/Journey/Details/JourneyChainFooter.lua")
        JourneyChainFooter = QuestieLoader:ImportModule("JourneyChainFooter")
    end)

    ---@param names JourneyChainStatus.Name[] One quest for each
    ---@return JourneyChainFooter.Progress
    ---@return table[] units
    local function GetProgress(names)
        local units = {}
        for id, name in ipairs(names) do
            statuses[id], units[id] = name, {lead = id, ids = {id}}
        end
        return JourneyChainFooter.GetProgress(units), units
    end

    it("should count how many quests are done, and find those the player can do something with", function()
        local progress, units = GetProgress({"completed", "available", "locked", "ready", "missing", "active", "completed", "available"})

        assert.are.equal(2, progress.done)
        assert.are.equal(8, progress.total)
        assert.are_same({units[2], units[8]}, progress.available)
        assert.are_same({units[4], units[6]}, progress.inLog)
    end)

    it("should not count quests that the player can't do, or a chain could never be complete", function()
        local progress = GetProgress({"completed", "unobtainable", "completed"})

        assert.are.equal(2, progress.done)
        assert.are.equal(2, progress.total)
    end)

    it("should count a quest with several versions once, by the one that matters to the player", function()
        statuses[1], statuses[2] = "completed", "unobtainable"

        local progress = JourneyChainFooter.GetProgress({{lead = 1, ids = {1, 2}}})

        assert.are.equal(1, progress.done)
        assert.are.equal(1, progress.total)
    end)
end)
