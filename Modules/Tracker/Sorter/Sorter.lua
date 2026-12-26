-- Form the visible groups once, then apply the chosen zone and quest sorts.
-- A zone sort that arranges both levels receives the prepared quest sort.
---@class Sorter
local Sorter = QuestieLoader:CreateModule("Sorter")

---@type QuestSort
local QuestSort = QuestieLoader:ImportModule("QuestSort")
---@type ZoneSort
local ZoneSort = QuestieLoader:ImportModule("ZoneSort")

---A tracker header and the quests listed under it.
---@class QuestGroup
---@field name string Header text, which is also the name TrackerCollapse knows the group by.
---@field questIds QuestId[]
---@field questIdsBehindBar QuestId[] Listed after a bar that counts them, and shown only while the player opens it.

---What the sorts know about one quest in the log.
---@class QuestSortDetails
---@field quest TrackerQuest
---@field zoneName string Name of the group the quest is listed under.
---@field questCompletePercent number Finished share of the objectives, from 0 to 1.
---@field distance number? World distance to the nearest unfinished objective, or to the finisher of a complete quest.
---Nil when no location is known. Only set for sorts with `usesPlayerPosition`.
---@field isOnPlayerContinent boolean? Only set for sorts with `usesPlayerPosition`.
---@field isShown boolean Whether the tracker shows the quest, by QuestSection.IsQuestShown. Only shown quests join a group.
---@field acceptOrder number? Journey position of the quest's latest accept; 0 when the journey has none.
---Only set by the quest sorts by when a quest was accepted.

---The sorts chosen in the tracker options.
---@return QuestSortDefinition? questSort Nil when this version does not know the saved quest sort.
---@return ZoneSortDefinition? zoneSort Nil when all quests are listed under one group.
function Sorter.GetSorts()
    local profile = Questie.db.profile
    return QuestSort.Get(profile.trackerQuestSort, profile.trackerQuestSortReversed),
        ZoneSort.Get(profile.trackerZoneSort, profile.trackerZoneSortReversed)
end

---Group the visible quests once. Only an arrangement that tracks changes to the log receives the hidden quests.
---@param questDetails table<QuestId, QuestSortDetails> All quests, with isShown set by the tracker.
---@param questSort QuestSortDefinition? Nil leaves the quests of each group in no particular order.
---@param zoneSort ZoneSortDefinition? Nil leaves the groups in no particular order. TrackerUtils then lists all quests under
---one group, so there is nothing to order.
---@return QuestGroup[] groups In tracker order, each with its quests in tracker order before and behind its bar.
function Sorter.Sort(questDetails, questSort, zoneSort)
    ---@type table<QuestId, QuestSortDetails>
    local shown = {}
    for questId, details in pairs(questDetails) do
        if details.isShown then
            shown[questId] = details
        end
    end

    -- Group membership is independent of the selected order.
    ---@type QuestGroup[]
    local groups = {}
    ---@type table<string, QuestGroup>
    local groupsByName = {}
    for questId, details in pairs(shown) do
        local group = groupsByName[details.zoneName]
        if not group then
            group = {name = details.zoneName, questIds = {}, questIdsBehindBar = {}}
            groupsByName[details.zoneName] = group
            groups[#groups + 1] = group
        end
        group.questIds[#group.questIds + 1] = questId
    end

    -- Order the groups. Without a zone sort all quests share one group, so there is nothing to order.
    if zoneSort and zoneSort.order then
        zoneSort.order(groups, shown)
    end

    -- Let the quest sort add what it compares, once per update
    if questSort and questSort.prepare then
        questSort.prepare(shown)
    end

    -- A custom arrangement receives the prepared quest sort, including its direction.
    if zoneSort and zoneSort.arrange then
        zoneSort.arrange(groups, questDetails, questSort)
    elseif questSort then
        ---@param questIdA QuestId
        ---@param questIdB QuestId
        local function _CompareQuestIds(questIdA, questIdB)
            return questSort.compare(questDetails[questIdA], questDetails[questIdB])
        end
        for _, group in ipairs(groups) do
            table.sort(group.questIds, _CompareQuestIds)
        end
    end

    return groups
end
