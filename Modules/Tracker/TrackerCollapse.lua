-- Owns which tracker groups show only their header and which quests show only their title.
-- Everything that draws or toggles one of these states asks here, so a single rule decides it.
-- Achievements are saved by their achievement ID in the same table as quests, and the achievement and recipe
-- groups by their header next to the zones.
-- Code that only clears a saved state still writes the saved tables itself: accepting, removing or retracking a
-- quest, tracking an achievement, resetting the tracker and two tracker options.
---@class TrackerCollapse
local TrackerCollapse = QuestieLoader:CreateModule("TrackerCollapse")

---@param questId QuestId
---@return boolean
function TrackerCollapse.IsQuestCollapsed(questId)
    return Questie.db.char.collapsedQuests[questId] == true
end

---@param groupName string Header of the group: a zone, a category, "Achievements" or "Recipes".
---@return boolean
function TrackerCollapse.IsGroupCollapsed(groupName)
    return Questie.db.char.collapsedZones[groupName] == true
end

---@param questId QuestId
function TrackerCollapse.CollapseQuest(questId)
    Questie.db.char.collapsedQuests[questId] = true
end

---@param questId QuestId
function TrackerCollapse.ExpandQuest(questId)
    Questie.db.char.collapsedQuests[questId] = nil
end

---Collapses an expanded quest and expands a collapsed one.
---@param questId QuestId
---@param groupName string? The group the quest is listed under.
function TrackerCollapse.ToggleQuest(questId, groupName)
    local collapse = not TrackerCollapse.IsQuestCollapsed(questId)
    if collapse then
        TrackerCollapse.CollapseQuest(questId)
    else
        TrackerCollapse.ExpandQuest(questId)
    end

    -- Shift-clicking a header collapses all quests of its group and remembers them, so the next Shift-click expands
    -- the same quests again. That list has to follow the quests collapsed or expanded one by one since.
    local questsCollapsedTogether = Questie.db.char.minAllQuestsInZone[groupName]
    if questsCollapsedTogether then
        questsCollapsedTogether[questId] = collapse or nil
    end
end

---Collapses an expanded group and expands a collapsed one.
---@param groupName string
function TrackerCollapse.ToggleGroup(groupName)
    Questie.db.char.collapsedZones[groupName] = (not TrackerCollapse.IsGroupCollapsed(groupName)) or nil
end
