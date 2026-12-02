dofile("setupTests.lua")

describe("Sorter", function()
    ---@type Sorter
    local Sorter
    ---@type QuestSort
    local QuestSort
    ---@type ZoneSort
    local ZoneSort

    local function _Details(questId, zoneName, level)
        return {quest = {Id = questId, level = level}, zoneName = zoneName}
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

        it("lists the quests that show their objectives before the collapsed ones for a zone sort that asks for it", function()
            questDetails[3].isCollapsed, questDetails[1].isCollapsed = true, false
            questDetails[5] = _Details(5, "Zulu", 30)
            questDetails[5].isCollapsed = true
            local openQuestsFirst = {order = ZoneSort.Get("alphabetical", false).order, listsOpenQuestsFirst = true}

            local groups = Sorter.Sort(questDetails, QuestSort.Get("level", false), openQuestsFirst)

            assert.are.same({
                {name = "Alpha", questIds = {4, 2}, questIdsBehindBar = {}},
                {name = "Zulu", questIds = {1, 3, 5}, questIdsBehindBar = {}},
            }, groups)
        end)

        it("lists the quests behind the bar apart from the others, each side in the order of the quest sort", function()
            questDetails[1].isBehindBar = true
            questDetails[2].isBehindBar, questDetails[4].isBehindBar = true, true
            questDetails[5] = _Details(5, "Zulu", 30)
            questDetails[5].isBehindBar = true
            questDetails[6] = _Details(6, "Zulu", 20)

            local groups = Sorter.Sort(questDetails, QuestSort.Get("level", false), ZoneSort.Get("alphabetical", false))

            assert.are.same({
                {name = "Alpha", questIds = {}, questIdsBehindBar = {4, 2}},
                {name = "Zulu", questIds = {3, 6}, questIdsBehindBar = {1, 5}},
            }, groups)
        end)

        it("lets the quest sort prepare once, with every quest, before the groups are sorted", function()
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
