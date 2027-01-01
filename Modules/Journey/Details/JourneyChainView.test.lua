dofile("setupTests.lua")

describe("JourneyChainView", function()
    ---@type JourneyChainView
    local JourneyChainView
    local statuses

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        statuses = {}
        local JourneyChainLine = QuestieLoader:ImportModule("JourneyChainLine")
        JourneyChainLine.GREEN, JourneyChainLine.GOLD, JourneyChainLine.GRAY = "green", "gold", "gray"
        QuestieLoader:ImportModule("JourneyChainStatus").Get = function(id) return statuses[id] or "locked" end

        dofile("Modules/Journey/Details/JourneyChainView.lua")
        JourneyChainView = QuestieLoader:ImportModule("JourneyChainView")
    end)

    describe("GetLabelText", function()
        it("should say how many quests are needed", function()
            assert.are.equal("Requires both", JourneyChainView.GetLabelText({isJoin = true, needed = 2, optional = 0}))
            assert.are.equal("Requires all 3", JourneyChainView.GetLabelText({isJoin = true, needed = 3, optional = 1}))
            assert.are.equal("Any", JourneyChainView.GetLabelText({isJoin = true, isChoice = true, needed = 1, optional = 0}))
        end)

        it("should say how many quests aren't needed if at most one is", function()
            assert.are.equal("2 optional", JourneyChainView.GetLabelText({isJoin = true, needed = 0, optional = 2}))
            assert.are.equal("1 optional", JourneyChainView.GetLabelText({isJoin = true, needed = 1, optional = 1}))
            assert.are.equal("Optional", JourneyChainView.GetLabelText({isOptional = true}))
        end)

        it("should say what has to be done with the quest above", function()
            assert.are.equal("While in quest log", JourneyChainView.GetLabelText({need = "active"}))
            assert.are.equal("Only one", JourneyChainView.GetLabelText({isSplit = true}))
            assert.are.equal("Only one, once accepted", JourneyChainView.GetLabelText({isSplit = true, need = "accepted"}))
        end)
    end)

    describe("GetProgressColor", function()
        it("should be green once all quests are done that are needed", function()
            local links = {{from = 1, to = 9}, {from = 2, to = 9}}
            statuses[1] = "completed"
            assert.are.equal("gray", JourneyChainView.GetProgressColor(links))

            statuses[2] = "completed"
            assert.are.equal("green", JourneyChainView.GetProgressColor(links))
        end)

        it("should need one quest of each choice", function()
            local links = {{from = 1, to = 9}, {from = 2, to = 9, choice = "2,3"}, {from = 3, to = 9, choice = "2,3"}, {from = 4, to = 9, choice = "4,5"}}
            statuses[1], statuses[3] = "completed", "completed"
            assert.are.equal("gray", JourneyChainView.GetProgressColor(links))

            statuses[4] = "completed"
            assert.are.equal("green", JourneyChainView.GetProgressColor(links))
        end)

        it("should be gold while a parent quest is in the quest log, but not for a quest that has to be finished", function()
            statuses[1] = "active"

            assert.are.equal("gold", JourneyChainView.GetProgressColor({{from = 1, to = 9, need = "active"}}))
            assert.are.equal("gray", JourneyChainView.GetProgressColor({{from = 1, to = 9}}))
        end)

        it("should not wait for quests that aren't needed", function()
            statuses[1] = "completed"
            local optional = {from = 2, to = 9, isOptional = true}

            assert.are.equal("green", JourneyChainView.GetProgressColor({{from = 1, to = 9}, optional}))
            assert.are.equal("gray", JourneyChainView.GetProgressColor({optional}))
            assert.are.equal("green", JourneyChainView.GetProgressColor({optional, {from = 1, to = 9, isOptional = true}}))
        end)
    end)
end)
