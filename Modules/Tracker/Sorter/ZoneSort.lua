-- The orders available for the tracker's groups: zones, dungeons and categories such as a class or profession.
--
-- A zone sort orders the groups but does not form them: whenever a zone sort is chosen, TrackerUtils.GetQuestGroupName
-- groups the quests by zone or category, and without one all quests share one group. Groups only hold the quests the
-- tracker shows. The player's position is shared with the quest sorts, so a sort asks for it with `usesPlayerPosition`;
-- anything else it needs, it can work out in its order function, which runs once per tracker update.
--
-- By Relevance uses arrange to rank the groups and separate their distant quests together.
-- Only this path observes hidden quests. They carry progress between updates but never join a group.
--
-- Settings of a sort go in its pane in NativeOptionsTracker.lua, shown while the sort is chosen. A saved name this
-- version does not know lists all quests under one group, so a new sort needs no migration.
--
-- To add a zone sort:
-- 1. Add an entry to `sorts` below with a `forward` and a `reversed` order function. Break ties by group name, so equal
--    groups keep their places between updates. Use arrange instead when the sort controls both groups and quests.
--    Only sorts with two different order functions offer "Reverse".
-- 2. Add its label to `_GetZoneSortOptions` and its name to the zone sort `sortOrder` in NativeOptionsTracker.lua,
--    and translate the label in Localization/Translations/Options/Tracker.lua.
-- 3. Test both directions in ZoneSort.test.lua and update the expected dropdown in NativeOptionsTracker.test.lua.
---@class ZoneSort
local ZoneSort = QuestieLoader:CreateModule("ZoneSort")

---@type RelevanceSort
local RelevanceSort = QuestieLoader:ImportModule("RelevanceSort")

---@alias GroupOrder fun(groups: QuestGroup[], questDetails: table<QuestId, QuestSortDetails>) Sorts the groups in place.

---One zone sort in one direction, as the tracker uses it.
---@class ZoneSortDefinition
---@field order GroupOrder? Orders the shown groups unless arrange handles both steps.
---@field usesPlayerPosition boolean? The sort reads `distance`. TrackerUtils sets it only when the zone sort or the
---quest sort asks for the player's position.
---@field arrange GroupArrangement? Takes over both the group and the quest order.
---@alias GroupArrangement fun(groups: QuestGroup[], allQuests: table<QuestId, QuestSortDetails>, questSort: QuestSortDefinition?)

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

---An ordinary sort supplies both directions. A sort that also arranges the quests supplies arrange instead.
---@class ZoneSortEntry
---@field forward GroupOrder?
---@field reversed GroupOrder?
---@field usesPlayerPosition boolean?
---@field arrange GroupArrangement?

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

    -- The TOCs load RelevanceSort later, so resolve its function at sort time.
    relevance = {
        ---@param groups QuestGroup[]
        ---@param allQuests table<QuestId, QuestSortDetails>
        ---@param questSort QuestSortDefinition?
        arrange = function(groups, allQuests, questSort)
            RelevanceSort.Arrange(groups, allQuests, questSort)
        end,
    },
}

-- The definitions Get hands out, built once so a tracker update does not create tables.
---@type table<string, {forward: ZoneSortDefinition, reversed: ZoneSortDefinition}>
local definitions = {}
for sortName, sort in pairs(sorts) do
    definitions[sortName] = {
        forward = {order = sort.forward, usesPlayerPosition = sort.usesPlayerPosition, arrange = sort.arrange},
        reversed = {order = sort.reversed, usesPlayerPosition = sort.usesPlayerPosition, arrange = sort.arrange},
    }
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
