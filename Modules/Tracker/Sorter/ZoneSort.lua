-- The orders available for the tracker's groups: zones, dungeons and categories such as a class or profession.
--
-- A zone sort orders the groups but does not form them: whenever a zone sort is chosen, TrackerUtils.GetQuestGroupName
-- groups the quests by zone or category, and without one all quests share one group. Groups only hold the quests the
-- tracker shows. The player's position is shared with the quest sorts, so a sort asks for it with `usesPlayerPosition`;
-- anything else it needs, it can work out in its order function, which runs once per tracker update.
--
-- A sort that needs more can give two functions. `evaluateQuests` runs before anything is sorted, with every quest the
-- tracker knows, also hidden ones; unlike the `prepare` of a quest sort, which only sees the shown quests. `arrangeQuests`
-- runs after the groups are ordered and arranges the quests inside them instead of the quest sort, which it is handed. The lazy mode uses both: TrackerLazyMode rates every quest, then puts the
-- quests with nothing left to do near the player behind a bar at the end of their group.
--
-- Settings of a sort go in its pane in NativeOptionsTracker.lua, shown while the sort is chosen. A saved name this
-- version does not know lists all quests under one group, so a new sort needs no migration.
--
-- To add a zone sort:
-- 1. Add an entry to `sorts` below with a `forward` and a `reversed` order function. Break ties by group name, so equal
--    groups keep their places between tracker updates. A sort with only one order gives the same function for both;
--    the options then offer no "Reverse" for it.
-- 2. Add its label to `_GetZoneSortOptions` and its name to the zone sort `sortOrder` in NativeOptionsTracker.lua,
--    and translate the label in Localization/Translations/Options/Tracker.lua.
-- 3. Test both directions in ZoneSort.test.lua and update the expected dropdown in NativeOptionsTracker.test.lua.
---@class ZoneSort
local ZoneSort = QuestieLoader:CreateModule("ZoneSort")

---@type TrackerLazyMode
local TrackerLazyMode = QuestieLoader:ImportModule("TrackerLazyMode")

---A tracker header and the quests listed under it.
---@class QuestGroup
---@field name string Header text, which is also the name TrackerCollapse knows the group by.
---@field questIds QuestId[]
---@field questIdsBehindBar QuestId[] Listed after a bar that counts them, and shown only while the player opens it.

---@alias GroupOrder fun(groups: QuestGroup[], questDetails: table<QuestId, QuestSortDetails>) Sorts the groups in place.

---One zone sort in one direction, as the tracker uses it.
---@class ZoneSortDefinition
---@field order GroupOrder
---@field usesPlayerPosition boolean? The sort reads `distance`. TrackerUtils sets it only when the zone sort or the
---quest sort asks for the player's position.
---@field evaluateQuests fun(questDetails: table<QuestId, QuestSortDetails>)? Runs once per tracker update before
---anything is sorted, with every quest the tracker knows, also hidden ones.
---@field arrangeQuests fun(groups: QuestGroup[], questDetails: table<QuestId, QuestSortDetails>, questSort: QuestSortDefinition?)?
---Arranges the quests inside the ordered groups instead of the quest sort, which it is handed already prepared.

---A group is as near as its nearest quest.
---@param groups QuestGroup[]
---@param questDetails table<QuestId, QuestSortDetails>
---@return table<string, number> nearestDistances By group name. Groups without a quest at a known location have no entry.
local function _GetNearestDistances(groups, questDetails)
    local nearestDistances = {}
    for _, group in ipairs(groups) do
        for _, questId in ipairs(group.questIds) do
            local details = questDetails[questId]
            if details.distance then
                nearestDistances[group.name] = math.min(nearestDistances[group.name] or math.huge, details.distance)
            end
        end
    end
    return nearestDistances
end

---@param groups QuestGroup[]
---@param questDetails table<QuestId, QuestSortDetails>
---@param farthestFirst boolean
local function _OrderByProximity(groups, questDetails, farthestFirst)
    local nearestDistances = _GetNearestDistances(groups, questDetails)

    table.sort(groups, function(a, b)
        local distanceA, distanceB = nearestDistances[a.name], nearestDistances[b.name]
        if distanceA == distanceB then
            return a.name < b.name
        end

        -- Groups without a known location come last in both directions.
        if not distanceA then
            return false
        elseif not distanceB then
            return true
        end

        if farthestFirst then
            return distanceA > distanceB
        end
        return distanceA < distanceB
    end)
end

---Each group's level, picked from the levels of its quests: its lowest with math.min, its highest with math.max.
---@param groups QuestGroup[]
---@param questDetails table<QuestId, QuestSortDetails>
---@param pick fun(a: number, b: number): number
---@return table<string, number> groupLevels By group name.
local function _GetGroupLevels(groups, questDetails, pick)
    local groupLevels = {}
    for _, group in ipairs(groups) do
        for _, questId in ipairs(group.questIds) do
            local level = questDetails[questId].quest.level
            groupLevels[group.name] = groupLevels[group.name] and pick(groupLevels[group.name], level) or level
        end
    end
    return groupLevels
end

---Lowest level first ranks each group by its lowest-level quest, highest level first by its highest-level quest, so the
---first group holds the lowest or the highest quest the tracker shows.
---@param groups QuestGroup[]
---@param questDetails table<QuestId, QuestSortDetails>
---@param highestFirst boolean
local function _OrderByLevel(groups, questDetails, highestFirst)
    local groupLevels = _GetGroupLevels(groups, questDetails, highestFirst and math.max or math.min)

    table.sort(groups, function(a, b)
        local levelA, levelB = groupLevels[a.name], groupLevels[b.name]
        if levelA == levelB then
            return a.name < b.name
        end

        if highestFirst then
            return levelA > levelB
        end
        return levelA < levelB
    end)
end

---A sort in both directions. Every field besides `forward` and `reversed` is set once for the sort and reaches both
---directions; a new one also belongs on ZoneSortDefinition.
---@class ZoneSortEntry
---@field forward GroupOrder
---@field reversed GroupOrder
---@field usesPlayerPosition boolean?
---@field evaluateQuests fun(questDetails: table<QuestId, QuestSortDetails>)?
---@field arrangeQuests fun(groups: QuestGroup[], questDetails: table<QuestId, QuestSortDetails>, questSort: QuestSortDefinition?)?

-- By the value of the trackerZoneSort setting.
---@type table<string, ZoneSortEntry>
local sorts = {
    alphabetical = {
        forward = function(groups)
            table.sort(groups, function(a, b)
                return a.name < b.name
            end)
        end,
        reversed = function(groups)
            table.sort(groups, function(a, b)
                return a.name > b.name
            end)
        end,
    },

    level = {
        -- The group with the lowest-level quest first
        forward = function(groups, questDetails)
            _OrderByLevel(groups, questDetails, false)
        end,
        -- The group with the highest-level quest first. Not the mirror of forward: a group with quests of levels 12
        -- and 20 comes before a level 15 group in both directions.
        reversed = function(groups, questDetails)
            _OrderByLevel(groups, questDetails, true)
        end,
    },

    proximity = {
        usesPlayerPosition = true,

        forward = function(groups, questDetails)
            _OrderByProximity(groups, questDetails, false)
        end,
        reversed = function(groups, questDetails)
            _OrderByProximity(groups, questDetails, true)
        end,
    },
}

-- The lazy mode has one order, the nearest groups first, so both directions are the same.
local function _OrderLazily(groups)
    TrackerLazyMode.OrderGroups(groups)
end
---@type ZoneSortEntry
local lazySort = {
    -- TrackerLazyMode rates every quest and arranges the quests inside the groups, with the bar
    evaluateQuests = function(questDetails)
        TrackerLazyMode.Evaluate(questDetails)
    end,
    arrangeQuests = function(groups, questDetails, questSort)
        TrackerLazyMode.ArrangeQuests(groups, questDetails, questSort)
    end,

    forward = _OrderLazily,
    reversed = _OrderLazily,
}
-- The lazy variants share the order function; TrackerLazyMode reads which one is chosen.
sorts.lazy = lazySort
sorts.lazyNearOnly = lazySort
sorts.lazyScore = lazySort
sorts.lazyScoreOpen = lazySort
sorts.lazyScoreBar = lazySort

---Everything a sort sets applies to both directions; only the order function differs.
---@param sort ZoneSortEntry
---@param order GroupOrder
---@return ZoneSortDefinition
local function _Definition(sort, order)
    local definition = {}
    for key, value in pairs(sort) do
        if key ~= "forward" and key ~= "reversed" then
            definition[key] = value
        end
    end
    -- The direction decides the order, whatever else the sort sets
    definition.order = order
    return definition
end

-- The definitions Get hands out, built once so a tracker update does not create tables.
---@type table<string, {forward: ZoneSortDefinition, reversed: ZoneSortDefinition}>
local definitions = {}
for sortName, sort in pairs(sorts) do
    definitions[sortName] = {forward = _Definition(sort, sort.forward), reversed = _Definition(sort, sort.reversed)}
end

---@param sortName string Value of the trackerZoneSort setting.
---@param reversed boolean? Value of the trackerZoneSortReversed setting.
---@return ZoneSortDefinition? zoneSort Nil for "none", which lists all quests under one group, and for a name this version does not know.
function ZoneSort.Get(sortName, reversed)
    local definition = definitions[sortName]
    if not definition then
        return nil
    end

    return reversed and definition.reversed or definition.forward
end

---Whether the sort has a reversed order of its own. The options only offer to reverse such a sort.
---@param sortName string Value of the trackerZoneSort setting.
---@return boolean
function ZoneSort.IsReversible(sortName)
    local sort = sorts[sortName]
    return sort ~= nil and sort.forward ~= sort.reversed
end

---@return string[] sortNames Every value the trackerZoneSort setting can take besides "none", in no particular order.
function ZoneSort.GetNames()
    local sortNames = {}
    for sortName in pairs(sorts) do
        sortNames[#sortNames + 1] = sortName
    end
    return sortNames
end
