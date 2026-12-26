dofile("setupTests.lua")
local match = require("luassert.match")

describe("Sorter", function()
    ---@type Sorter
    local Sorter
    ---@type QuestSort
    local QuestSort
    ---@type ZoneSort
    local ZoneSort

    local function _Details(questId, zoneName, level)
        return {quest = {Id = questId, level = level}, zoneName = zoneName, isShown = true}
    end

    before_each(function()
        QuestieLoader:ImportModule("QuestieLib").GetQuestTypeSuffixPriority = function() return 0 end

        dofile("Modules/Tracker/Sorter/Sorter.lua")
        dofile("Modules/Tracker/Sorter/QuestSort.lua")
        dofile("Modules/Tracker/Sorter/ZoneSort.lua")
        Sorter = QuestieLoader:ImportModule("Sorter")
        QuestSort = QuestieLoader:ImportModule("QuestSort")
        ZoneSort = QuestieLoader:ImportModule("ZoneSort")
    end)

    describe("Sort", function()
        local questDetails

        before_each(function()
            questDetails = {
                [1] = _Details(1, "Zulu", 10),
                [2] = _Details(2, "Alpha", 5),
                [3] = _Details(3, "Zulu", 2),
                [4] = _Details(4, "Alpha", 1),
            }
        end)

        it("orders the groups by the zone sort and the quests of each group by the quest sort", function()
            local groups = Sorter.Sort(questDetails, QuestSort.Get("level", false), ZoneSort.Get("alphabetical", false))

            assert.are.same({
                {name = "Alpha", questIds = {4, 2}, questIdsBehindBar = {}},
                {name = "Zulu", questIds = {3, 1}, questIdsBehindBar = {}},
            }, groups)
        end)

        it("orders the groups and the quests of each group independently", function()
            questDetails[1].distance = 5
            questDetails[2].distance = 50

            local groups = Sorter.Sort(questDetails, QuestSort.Get("level", true), ZoneSort.Get("proximity", false))

            assert.are.same({
                {name = "Zulu", questIds = {1, 3}, questIdsBehindBar = {}},
                {name = "Alpha", questIds = {2, 4}, questIdsBehindBar = {}},
            }, groups)
        end)

        it("lets the quest sort prepare the details it compares before sorting", function()
            local questSort = {
                prepare = function(details)
                    for questId, entry in pairs(details) do
                        entry.rank = -questId
                    end
                end,
                compare = function(a, b)
                    return a.rank < b.rank
                end,
            }

            local groups = Sorter.Sort(questDetails, questSort, ZoneSort.Get("alphabetical", false))

            assert.are.same({
                {name = "Alpha", questIds = {4, 2}, questIdsBehindBar = {}},
                {name = "Zulu", questIds = {3, 1}, questIdsBehindBar = {}},
            }, groups)
        end)

        it("only groups shown quests but lets a custom arrangement observe the whole log", function()
            questDetails[5] = _Details(5, "Hidden", 1)
            questDetails[5].isShown = false
            local questSort = {prepare = spy.new(function() end)}
            local arrange = spy.new(function() end)

            local groups = Sorter.Sort(questDetails, questSort, {arrange = arrange})

            assert.are.equal(2, #groups)
            assert.spy(questSort.prepare).was.called(1)
            assert.is_nil(questSort.prepare.calls[1].vals[1][5])
            assert.spy(arrange).was.called_with(match.is_ref(groups), match.is_ref(questDetails), match.is_ref(questSort))
        end)

        it("lets the quest sort prepare once, with every quest it sorts", function()
            local prepared = {}
            local questSort = {
                compare = QuestSort.Get("level", false).compare,
                prepare = spy.new(function(all)
                    for questId in pairs(all) do
                        prepared[#prepared + 1] = questId
                    end
                end),
            }

            Sorter.Sort(questDetails, questSort, ZoneSort.Get("alphabetical", false))

            assert.spy(questSort.prepare).was.called(1)
            table.sort(prepared)
            assert.are.same({1, 2, 3, 4}, prepared)
        end)

        it("keeps quests that share a group name in one group when there is no zone sort to order", function()
            for _, details in pairs(questDetails) do
                details.zoneName = "Quests"
            end

            local groups = Sorter.Sort(questDetails, QuestSort.Get("level", false), nil)

            assert.are.same({{name = "Quests", questIds = {4, 3, 2, 1}, questIdsBehindBar = {}}}, groups)
        end)
    end)
end)
