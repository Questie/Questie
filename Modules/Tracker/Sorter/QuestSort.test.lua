dofile("setupTests.lua")

describe("QuestSort", function()
    ---@type QuestSort
    local QuestSort

    local typePriorities

    ---@param fields table? Sort details besides the quest itself.
    local function _Details(questId, level, fields)
        local details = fields or {}
        details.quest = {Id = questId, level = level}
        return details
    end

    ---@return QuestId[] questIds In the order the named quest sort lists the given quests, prepared as Sorter does.
    local function _SortedIds(sortName, reversed, detailsList)
        local questSort = QuestSort.Get(sortName, reversed)
        if questSort.prepare then
            local questDetails = {}
            for _, details in ipairs(detailsList) do
                questDetails[details.quest.Id] = details
            end
            questSort.prepare(questDetails)
        end
        table.sort(detailsList, questSort.compare)

        local questIds = {}
        for index, details in ipairs(detailsList) do
            questIds[index] = details.quest.Id
        end
        return questIds
    end

    local acceptOrder

    before_each(function()
        acceptOrder = {}
        QuestieLoader:ImportModule("QuestAcceptOrder").Get = function()
            return acceptOrder
        end
        typePriorities = {}
        QuestieLoader:ImportModule("QuestieLib").GetQuestTypeSuffixPriority = function(questId)
            return typePriorities[questId] or 0
        end

        dofile("Modules/Tracker/Sorter/QuestSort.lua")
        QuestSort = QuestieLoader:ImportModule("QuestSort")
    end)

    it("has no sort for a name it does not know", function()
        assert.is_nil(QuestSort.Get("somethingNewer", false))
        assert.is_false(QuestSort.IsReversible("somethingNewer"))
    end)

    it("offers to reverse every sort, since each has a reversed order", function()
        for _, sortName in ipairs(QuestSort.GetNames()) do
            assert.is_true(QuestSort.IsReversible(sortName), sortName)
        end
    end)

    describe("level", function()
        it("can order distant quests without preparing a second sort", function()
            local sort = QuestSort.Get("level", false)
            assert.is_nil(sort.prepare)
            assert.is_true(sort.compare(_Details(1, 10), _Details(2, 20)))
        end)

        local function _Quests()
            typePriorities[2] = 7
            return {_Details(5, 10), _Details(2, 10), _Details(9, 3), _Details(4, 10)}
        end

        it("lists lower levels first, then by quest type priority, then by quest ID", function()
            assert.are.same({9, 4, 5, 2}, _SortedIds("level", false, _Quests()))
        end)

        it("lists higher levels first when reversed, keeping type and ID order within a level", function()
            assert.are.same({4, 5, 2, 9}, _SortedIds("level", true, _Quests()))
        end)
    end)

    describe("complete", function()
        local function _Quests()
            return {
                _Details(1, 20, {questCompletePercent = 1}),
                _Details(2, 10, {questCompletePercent = 0.5}),
                _Details(3, 5, {questCompletePercent = 0.5}),
                _Details(4, 1, {questCompletePercent = 0}),
            }
        end

        it("lists the most complete quests first, lowest level first among equals", function()
            assert.are.same({1, 3, 2, 4}, _SortedIds("complete", false, _Quests()))
        end)

        it("lists the least complete quests first when reversed, still lowest level first among equals", function()
            assert.are.same({4, 3, 2, 1}, _SortedIds("complete", true, _Quests()))
        end)
    end)

    describe("latest", function()
        local function _SortedByLatest(reversed)
            -- Quests 3 and 4 were accepted before the journey recorded them
            acceptOrder = {[1] = 7, [2] = 2, [5] = 4}
            return _SortedIds("latest", reversed, {_Details(1, 10), _Details(2, 10), _Details(3, 20), _Details(4, 5), _Details(5, 10)})
        end

        it("lists the most recently accepted quests first, with quests the journey has no accept for last by level", function()
            assert.are.same({1, 5, 2, 4, 3}, _SortedByLatest(false))
        end)

        it("lists the earliest accepted quests first when reversed, starting with those the journey has no accept for", function()
            assert.are.same({4, 3, 2, 5, 1}, _SortedByLatest(true))
        end)
    end)

    describe("proximity", function()
        local function _Quests()
            return {
                _Details(1, 10, {distance = 30, isOnPlayerContinent = true}),
                _Details(2, 10, {distance = 10, isOnPlayerContinent = true}),
                _Details(3, 10, {isOnPlayerContinent = false}),
                _Details(4, 10, {distance = 1, isOnPlayerContinent = false}),
                _Details(5, 5, {distance = 30, isOnPlayerContinent = true}),
                _Details(6, 10, {distance = 30, isOnPlayerContinent = true}),
            }
        end

        it("lists the player's continent first, nearest first, with unknown locations last and level order among equals", function()
            assert.are.same({2, 5, 1, 6, 4, 3}, _SortedIds("proximity", false, _Quests()))
        end)

        it("lists the exact opposite order when reversed", function()
            assert.are.same({3, 4, 6, 1, 5, 2}, _SortedIds("proximity", true, _Quests()))
        end)
    end)
    describe("proximitySteady", function()
        ---@type HBD
        local HBD
        local originalGetPlayerWorldPosition, originalCMap, originalUnitOnTaxi
        local playerX, playerY, playerMap, isOnTaxi
        ---@type table<QuestId, QuestSortDetails>
        local details

        ---@param reversed boolean
        ---@return QuestId[] ids Visible order after this tracker update.
        local function _Steady(reversed)
            local sort = QuestSort.Get("proximitySteady", reversed)
            sort.prepare(details)
            local list = {}
            for _, d in pairs(details) do
                list[#list + 1] = d
            end
            table.sort(list, sort.compare)
            local questIds = {}
            for index, d in ipairs(list) do
                questIds[index] = d.quest.Id
            end
            return questIds
        end

        ---@param distances table<QuestId, number> Distance in yards for each quest to add or update.
        local function _At(distances)
            for questId, distance in pairs(distances) do
                details[questId] = details[questId] or _Details(questId, 10, {isOnPlayerContinent = true})
                details[questId].distance = distance
            end
        end

        before_each(function()
            HBD = QuestieLoader:ImportModule("HBD")
            originalGetPlayerWorldPosition, originalCMap, originalUnitOnTaxi = HBD.GetPlayerWorldPosition, _G.C_Map, _G.UnitOnTaxi
            playerX, playerY, playerMap, isOnTaxi = 0, 0, 1437, false
            HBD.GetPlayerWorldPosition = function() return playerX, playerY, 0 end
            _G.C_Map = {GetBestMapForUnit = function() return playerMap end}
            _G.UnitOnTaxi = function() return isOnTaxi end
            details = {}
            dofile("Modules/Tracker/Sorter/QuestSort.lua")
            QuestSort = QuestieLoader:ImportModule("QuestSort")
        end)

        after_each(function()
            HBD.GetPlayerWorldPosition, _G.C_Map, _G.UnitOnTaxi = originalGetPlayerWorldPosition, originalCMap, originalUnitOnTaxi
        end)

        it("lists the nearest quest first when it first sorts", function()
            _At({[1] = 300, [2] = 100, [3] = 200})

            assert.are.same({2, 3, 1}, _Steady(false))
        end)

        it("keeps its order while the player moves less than 200 yards, also when distances change", function()
            _At({[1] = 300, [2] = 100, [3] = 200})
            _Steady(false)

            -- Walking 150 yards on the line between two quests swaps their distances.
            playerX = 150
            _At({[1] = 50, [2] = 250, [3] = 200})

            assert.are.same({2, 3, 1}, _Steady(false))
        end)

        it("sorts again once the player has moved 200 yards from where it last sorted", function()
            _At({[1] = 300, [2] = 100, [3] = 200})
            _Steady(false)

            playerX, playerY = 120, 160
            _At({[1] = 50, [2] = 250, [3] = 200})

            assert.are.same({1, 3, 2}, _Steady(false))
        end)

        it("sorts again on another map", function()
            _At({[1] = 300, [2] = 100})
            _Steady(false)

            playerMap = 1417
            _At({[1] = 50, [2] = 250})

            assert.are.same({1, 2}, _Steady(false))
        end)

        it("keeps its order during a flight, however far it goes and across maps, and sorts again after landing", function()
            _At({[1] = 300, [2] = 100, [3] = 200})
            _Steady(false)

            isOnTaxi = true
            playerX, playerMap = 2000, 1417
            _At({[1] = 50, [2] = 900, [3] = 400})

            assert.are.same({2, 3, 1}, _Steady(false))

            isOnTaxi = false

            assert.are.same({1, 3, 2}, _Steady(false))
        end)

        it("sorts once during a flight when it has no order yet, as after a reload, and then keeps that order", function()
            isOnTaxi = true
            _At({[1] = 300, [2] = 100, [3] = 200})

            assert.are.same({2, 3, 1}, _Steady(false))

            playerX = 2000
            _At({[1] = 50, [2] = 900, [3] = 400})

            assert.are.same({2, 3, 1}, _Steady(false))
        end)

        it("puts a new quest in by its distance without moving the others", function()
            _At({[1] = 300, [2] = 100, [3] = 200})
            _Steady(false)

            _At({[4] = 150})

            assert.are.same({2, 4, 3, 1}, _Steady(false))
        end)

        it("keeps consecutive insertions before the same quest in order until the next sort", function()
            _At({[1] = 300})
            _Steady(false)
            _At({[2] = 100})
            _Steady(false)
            _At({[3] = 150})
            assert.are.same({2, 3, 1}, _Steady(false))

            playerX = 50
            _At({[1] = 250, [2] = 150, [3] = 100})
            assert.are.same({2, 3, 1}, _Steady(false))
            assert.are.same({1, 3, 2}, _Steady(true))

            playerX = 200
            _At({[1] = 100, [2] = 300, [3] = 50})
            assert.are.same({3, 1, 2}, _Steady(false))
        end)

        it("holds the order of multiple quests inserted in the same gap during a flight", function()
            _At({[1] = 50, [4] = 350})
            _Steady(false)
            _At({[2] = 200, [3] = 100})
            assert.are.same({1, 3, 2, 4}, _Steady(false))

            isOnTaxi = true
            playerX = 500
            _At({[1] = 450, [2] = 300, [3] = 400, [4] = 150})
            assert.are.same({1, 3, 2, 4}, _Steady(false))
        end)

        it("keeps a hidden quest's place as new quests arrive before and after it", function()
            _At({[1] = 100, [2] = 200})
            assert.are.same({1, 2}, _Steady(false))

            details[2] = nil
            _At({[3] = 50, [4] = 300})
            assert.are.same({3, 1, 4}, _Steady(false))

            -- The returning quest is now closest. Only a full sort should move it ahead of quest 1.
            _At({[2] = 25})
            assert.are.same({3, 1, 2, 4}, _Steady(false))
            playerX = 200
            assert.are.same({2, 3, 1, 4}, _Steady(false))
        end)

        it("lists the kept order backwards when reversed", function()
            _At({[1] = 300, [2] = 100, [3] = 200})

            assert.are.same({1, 3, 2}, _Steady(true))
        end)

        it("sorts every time while the player's position is unknown", function()
            _At({[1] = 300, [2] = 100})
            _Steady(false)

            playerX = nil
            _At({[1] = 50, [2] = 250})

            assert.are.same({1, 2}, _Steady(false))
        end)
    end)
end)
