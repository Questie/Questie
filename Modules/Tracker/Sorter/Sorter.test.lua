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

        it("keeps every quest in front of the bar for a zone sort that doesn't arrange its groups", function()
            questDetails[1].isBehindBar = true

            local groups = Sorter.Sort(questDetails, QuestSort.Get("level", false), ZoneSort.Get("alphabetical", false))

            assert.are.same({3, 1}, groups[2].questIds)
            assert.are.same({}, groups[2].questIdsBehindBar)
        end)

        it("lets a zone sort arrange the quests of its groups itself, once they are ordered and the quest sort prepared", function()
            local questSort = {
                compare = QuestSort.Get("level", false).compare,
                prepare = function(all)
                    for _, details in pairs(all) do
                        details.isPrepared = true
                    end
                end,
            }
            local arranged
            local zoneSort = {
                order = ZoneSort.Get("alphabetical", false).order,
                arrangeQuests = function(groups, details, handedQuestSort)
                    arranged = {
                        groupNames = {groups[1].name, groups[2].name},
                        isPrepared = details[1].isPrepared,
                        questSort = handedQuestSort,
                    }
                    -- What the zone sort arranges is what Sort returns
                    groups[2].questIds, groups[2].questIdsBehindBar = {1}, {3}
                end,
            }

            local groups = Sorter.Sort(questDetails, questSort, zoneSort)

            assert.are.same({groupNames = {"Alpha", "Zulu"}, isPrepared = true, questSort = questSort}, arranged)
            assert.are.same({name = "Zulu", questIds = {1}, questIdsBehindBar = {3}}, groups[2])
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
