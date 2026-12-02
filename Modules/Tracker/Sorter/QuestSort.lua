-- The orders available for the quests inside one tracker group.
--
-- A quest sort only sees the quests the tracker shows. The player's position is shared with the zone sorts, so a sort
-- asks for it with `usesPlayerPosition`; anything else it needs, it adds in its own `prepare`. A lazy zone sort can split
-- a group at its bar and, with `listsOpenQuestsFirst`, list its open quests first; the comparison then orders the
-- quests within each of those parts. A saved name this version does not know leaves the quests unordered, so a new
-- sort needs no migration.
--
-- To add a quest sort:
-- 1. Add an entry to `sorts` below with a `forward` and a `reversed` comparison. Reversing a sort rarely reverses its
--    tie-breaks too, so `reversed` is seldom the exact mirror of `forward`. Each comparison must return false for
--    equal quests and end in a tie-break that tells any two quests apart, as `_CompareByLevel` does by quest ID:
--    Lua's table.sort can fail with "invalid order function" otherwise. A sort with only one order gives the same
--    function for both; the options then offer no "Reverse" for it.
-- 2. Add its label to `_GetQuestSortOptions` and its name to the quest sort `sortOrder` in NativeOptionsTracker.lua,
--    and translate the label in Localization/Translations/Options/Tracker.lua.
-- 3. Test both directions in QuestSort.test.lua and update the expected dropdown in NativeOptionsTracker.test.lua.
---@class QuestSort
local QuestSort = QuestieLoader:CreateModule("QuestSort")

---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestAcceptOrder
local QuestAcceptOrder = QuestieLoader:ImportModule("QuestAcceptOrder")
---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")

---@alias QuestCompare fun(a: QuestSortDetails, b: QuestSortDetails): boolean Whether quest a is listed above quest b.

---One quest sort in one direction, as the tracker uses it.
---@class QuestSortDefinition
---@field compare QuestCompare
---@field usesPlayerPosition boolean? The sort reads `distance` and `isOnPlayerContinent`. TrackerUtils sets them only
---when the quest sort or the zone sort asks for the player's position.
---@field prepare fun(questDetails: table<QuestId, QuestSortDetails>)? Adds what the sort reads beyond the quest itself.
---Runs once per tracker update, before the groups are sorted.

-- "By Proximity (Steady)" sorts again only after the player moved this far, in yards, from where it last sorted.
-- Plain proximity re-sorts every few seconds and flips two quests when the player walks along the line between them.
-- Measured on recorded play (LAZY_TRACKER.md, "Order inside your zone"): at 200 yards it re-sorts about every 2.4
-- minutes of moving, never right after quest progress, and lists the quest being worked on first 73% of the time.
local STEADY_RESORT_YARDS = 200

---Quest type, then quest ID: the order of quests that share a level.
---@param a QuestSortDetails
---@param b QuestSortDetails
---@return boolean
local function _CompareByTypeAndId(a, b)
    local typePriorityA = QuestieLib.GetQuestTypeSuffixPriority(a.quest.Id)
    local typePriorityB = QuestieLib.GetQuestTypeSuffixPriority(b.quest.Id)
    if typePriorityA == typePriorityB then
        return a.quest.Id < b.quest.Id
    end
    return typePriorityA < typePriorityB
end

---Lowest level first. Most sorts fall back to this order for quests they rank equal.
---@param a QuestSortDetails
---@param b QuestSortDetails
---@return boolean
local function _CompareByLevel(a, b)
    if a.quest.level == b.quest.level then
        return _CompareByTypeAndId(a, b)
    end
    return a.quest.level < b.quest.level
end

---Quests on the player's continent first. On either side the nearest quest first, and quests without a known location last.
---@param a QuestSortDetails
---@param b QuestSortDetails
---@return boolean
local function _CompareByProximity(a, b)
    if a.isOnPlayerContinent ~= b.isOnPlayerContinent then
        return a.isOnPlayerContinent
    end
    if a.distance == b.distance then
        return _CompareByLevel(a, b)
    end
    if not a.distance then
        return false
    elseif not b.distance then
        return true
    end
    return a.distance < b.distance
end

---Sets `acceptOrder` for the sorts by when a quest was accepted.
---@param questDetails table<QuestId, QuestSortDetails>
local function _AddAcceptOrder(questDetails)
    local acceptOrder = QuestAcceptOrder.Get()
    for questId, details in pairs(questDetails) do
        details.acceptOrder = acceptOrder[questId] or 0
    end
end

-- The order "By Proximity (Steady)" keeps between two sorts: a rank per quest, and where and on which map it sorted.
---@type table<QuestId, number>
local steadyRanks = {}
local steadyX, steadyY, steadyInstance, steadyMap

---Sorts by proximity when the player has moved far enough or changed map since the last time, and otherwise
---keeps the ranks. A quest that is new since then goes in before the first ranked quest that is farther away,
---without moving the others.
---@param questDetails table<QuestId, QuestSortDetails>
local function _PrepareSteadyRanks(questDetails)
    local x, y, instance = HBD:GetPlayerWorldPosition()
    local map = C_Map.GetBestMapForUnit("player")
    local moved = (not steadyX) or (not x) or instance ~= steadyInstance or map ~= steadyMap
        or (x - steadyX) ^ 2 + (y - steadyY) ^ 2 >= STEADY_RESORT_YARDS ^ 2
    -- A flight passes quests the player cannot stop for, and the tracker is read on the way, so the order holds
    -- until landing, when the player has moved far enough anyway. Without an order yet, as after a reload during
    -- a flight, it sorts once.
    local holdsOrder = UnitOnTaxi("player") and next(steadyRanks) ~= nil

    if moved and (not holdsOrder) then
        local questIds = {}
        for questId in pairs(questDetails) do
            questIds[#questIds + 1] = questId
        end
        table.sort(questIds, function(a, b)
            return _CompareByProximity(questDetails[a], questDetails[b])
        end)
        steadyRanks = {}
        for rank, questId in ipairs(questIds) do
            steadyRanks[questId] = rank
        end
        steadyX, steadyY, steadyInstance, steadyMap = x, y, instance, map
        return
    end

    local lastRank = 0
    for _, rank in pairs(steadyRanks) do
        lastRank = math.max(lastRank, rank)
    end
    for questId, details in pairs(questDetails) do
        if not steadyRanks[questId] then
            local rank = lastRank + 1
            for otherId, otherRank in pairs(steadyRanks) do
                local other = questDetails[otherId]
                if other and otherRank % 1 == 0 and _CompareByProximity(details, other) then
                    rank = math.min(rank, otherRank - 0.5)
                end
            end
            steadyRanks[questId] = rank
        end
    end
end

---By the kept ranks; quests that share one by proximity.
---@param a QuestSortDetails
---@param b QuestSortDetails
---@return boolean
local function _CompareBySteadyRank(a, b)
    local rankA, rankB = steadyRanks[a.quest.Id], steadyRanks[b.quest.Id]
    if rankA and rankB and rankA ~= rankB then
        return rankA < rankB
    end
    return _CompareByProximity(a, b)
end

---A sort in both directions. Every field besides `forward` and `reversed` is set once for the sort and reaches both
---directions; a new one also belongs on QuestSortDefinition.
---@class QuestSortEntry
---@field forward QuestCompare
---@field reversed QuestCompare
---@field usesPlayerPosition boolean?
---@field prepare fun(questDetails: table<QuestId, QuestSortDetails>)?

-- By the value of the trackerQuestSort setting.
---@type table<string, QuestSortEntry>
local sorts = {
    level = {
        forward = _CompareByLevel,

        -- Only the level is reversed: quests that share a level keep the order by type and ID.
        reversed = function(a, b)
            if a.quest.level == b.quest.level then
                return _CompareByTypeAndId(a, b)
            end
            return a.quest.level > b.quest.level
        end,
    },

    complete = {
        -- Most complete first.
        forward = function(a, b)
            if a.questCompletePercent == b.questCompletePercent then
                return _CompareByLevel(a, b)
            end
            return a.questCompletePercent > b.questCompletePercent
        end,

        -- Least complete first. Equally complete quests are still listed lowest level first.
        reversed = function(a, b)
            if a.questCompletePercent == b.questCompletePercent then
                return _CompareByLevel(a, b)
            end
            return a.questCompletePercent < b.questCompletePercent
        end,
    },

    latest = {
        prepare = _AddAcceptOrder,

        -- Most recently accepted first. Quests the journey has no accept for count as the oldest.
        forward = function(a, b)
            if a.acceptOrder == b.acceptOrder then
                return _CompareByLevel(a, b)
            end
            return a.acceptOrder > b.acceptOrder
        end,

        -- Earliest accepted first. Quests with the same accept order are still listed lowest level first.
        reversed = function(a, b)
            if a.acceptOrder == b.acceptOrder then
                return _CompareByLevel(a, b)
            end
            return a.acceptOrder < b.acceptOrder
        end,
    },

    proximity = {
        usesPlayerPosition = true,

        forward = _CompareByProximity,

        -- The exact mirror of forward: quests without a known location come first.
        reversed = function(a, b)
            return _CompareByProximity(b, a)
        end,
    },

    proximitySteady = {
        usesPlayerPosition = true,
        prepare = _PrepareSteadyRanks,

        forward = _CompareBySteadyRank,
        reversed = function(a, b)
            return _CompareBySteadyRank(b, a)
        end,
    },
}

---Everything a sort sets applies to both directions; only the comparison differs.
---@param sort QuestSortEntry
---@param compare QuestCompare
---@return QuestSortDefinition
local function _Definition(sort, compare)
    local definition = {}
    for key, value in pairs(sort) do
        if key ~= "forward" and key ~= "reversed" then
            definition[key] = value
        end
    end
    -- The direction decides the order, whatever else the sort sets
    definition.compare = compare
    return definition
end

-- The definitions Get hands out, built once so a tracker update does not create tables.
---@type table<string, {forward: QuestSortDefinition, reversed: QuestSortDefinition}>
local definitions = {}
for sortName, sort in pairs(sorts) do
    definitions[sortName] = {forward = _Definition(sort, sort.forward), reversed = _Definition(sort, sort.reversed)}
end

---@param sortName string Value of the trackerQuestSort setting.
---@param reversed boolean? Value of the trackerQuestSortReversed setting.
---@return QuestSortDefinition? questSort Nil when this version does not know the name, for example one saved by a newer Questie.
function QuestSort.Get(sortName, reversed)
    local definition = definitions[sortName]
    if not definition then
        return nil
    end

    return reversed and definition.reversed or definition.forward
end

---Whether the sort has a reversed order of its own. The options only offer to reverse such a sort.
---@param sortName string Value of the trackerQuestSort setting.
---@return boolean
function QuestSort.IsReversible(sortName)
    local sort = sorts[sortName]
    return sort ~= nil and sort.forward ~= sort.reversed
end

---@return string[] sortNames Every value the trackerQuestSort setting can take, in no particular order.
function QuestSort.GetNames()
    local sortNames = {}
    for sortName in pairs(sorts) do
        sortNames[#sortNames + 1] = sortName
    end
    return sortNames
end
