-- Orders the tracker in two independent steps: a zone sort orders the groups, a quest sort orders the quests inside each group.
-- ZoneSort and QuestSort define the available sorts; this module combines one of each.
---@class Sorter
local Sorter = QuestieLoader:CreateModule("Sorter")

---@type QuestSort
local QuestSort = QuestieLoader:ImportModule("QuestSort")
---@type ZoneSort
local ZoneSort = QuestieLoader:ImportModule("ZoneSort")

---What the sorts know about one tracked quest.
---@class QuestSortDetails
---@field quest TrackerQuest
---@field zoneName string Name of the group the quest is listed under.
---@field questCompletePercent number Finished share of the objectives, from 0 to 1.
---@field distance number? World distance to the nearest unfinished objective, or to the finisher of a complete quest.
---Nil when no location is known. Only set for sorts with `usesPlayerPosition`.
---@field isOnPlayerContinent boolean? Only set for sorts with `usesPlayerPosition`.
---@field isShown boolean Whether the tracker shows the quest, by QuestSection.IsQuestShown. Only shown quests reach the sorts.
---@field acceptOrder number? Journey position of the quest's latest accept; 0 when the journey has none.
---Only set by the quest sorts by when a quest was accepted.
---@field tier QuestTier? How near the quest's remaining work is. Only set by the lazy zone sorts.
---@field isCollapsed boolean? Whether the quest shows only its title. Only set by the lazy zone sorts.
---@field isBehindBar boolean? Listed behind the bar of its group. Only set by the lazy zone sorts.
---@field score number? How much the quest pulls its group up. Only set by the lazy zone sorts.
---@field hereScore number? Its specific work in the player's zone. Only set by the lazy zone sorts.
---@field justLeftScore number? The same for the zone the player just left. Only set by the lazy zone sorts.

---The sorts chosen in the tracker options.
---@return QuestSortDefinition? questSort Nil when this version does not know the saved quest sort.
---@return ZoneSortDefinition? zoneSort Nil when all quests are listed under one group.
function Sorter.GetSorts()
    local profile = Questie.db.profile
    return QuestSort.Get(profile.trackerQuestSort, profile.trackerQuestSortReversed),
        ZoneSort.Get(profile.trackerZoneSort, profile.trackerZoneSortReversed)
end

---@param questDetails table<QuestId, QuestSortDetails> The quests the tracker shows.
---@param questSort QuestSortDefinition? Nil leaves the quests of each group in no particular order.
---@param zoneSort ZoneSortDefinition? Nil leaves the groups in no particular order. TrackerUtils then lists all quests under
---one group, so there is nothing to order.
---@return QuestGroup[] groups In tracker order, each with its quests in tracker order before and behind its bar.
function Sorter.Sort(questDetails, questSort, zoneSort)
    -- Collect the quests of each group. Every quest starts in front of the bar; only a zone sort arranging its groups
    -- itself can put quests behind one.
    ---@type QuestGroup[]
    local groups = {}
    ---@type table<string, QuestGroup>
    local groupsByName = {}
    for questId, details in pairs(questDetails) do
        local group = groupsByName[details.zoneName]
        if not group then
            group = {name = details.zoneName, questIds = {}, questIdsBehindBar = {}}
            groupsByName[details.zoneName] = group
            groups[#groups + 1] = group
        end
        group.questIds[#group.questIds + 1] = questId
    end

    -- Order the groups. Without a zone sort all quests share one group, so there is nothing to order.
    if zoneSort then
        zoneSort.order(groups, questDetails)
    end

    -- Let the quest sort add what it compares, once per update
    if questSort and questSort.prepare then
        questSort.prepare(questDetails)
    end

    -- Order the quests of each group: by the quest sort, unless the zone sort arranges its groups itself
    if zoneSort and zoneSort.arrangeQuests then
        zoneSort.arrangeQuests(groups, questDetails, questSort)
    elseif questSort then
        local function _CompareQuestIds(questIdA, questIdB)
            return questSort.compare(questDetails[questIdA], questDetails[questIdB])
        end
        for _, group in ipairs(groups) do
            table.sort(group.questIds, _CompareQuestIds)
        end
    end

    return groups
end
