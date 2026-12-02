-- Owns which tracker groups show only their header, which quests show only their title, and which groups show the
-- quests behind their bar. Everything that draws or toggles one of these states asks here, so a single rule decides it.
-- Achievements are saved by their achievement ID in the same table as quests, and the achievement and recipe
-- groups by their header next to the zones.
-- Code that only clears a saved state still writes the saved tables itself: accepting, removing or retracking a
-- quest, tracking an achievement, resetting the tracker and two tracker options.
---@class TrackerCollapse
local TrackerCollapse = QuestieLoader:CreateModule("TrackerCollapse")

---@type TrackerLazyMode
local TrackerLazyMode = QuestieLoader:ImportModule("TrackerLazyMode")

---A quest is collapsed when the player collapsed it for good, or when the lazy mode folds it away.
---@param questId QuestId
---@return boolean
function TrackerCollapse.IsQuestCollapsed(questId)
    if Questie.db.char.collapsedQuests[questId] == true then
        return true
    end
    return TrackerLazyMode.Folds() and TrackerLazyMode.IsQuestCollapsed(questId)
end

---Achievements share the saved table of the quests, but the lazy mode never folds them away.
---@param achievementId number
---@return boolean
function TrackerCollapse.IsAchievementCollapsed(achievementId)
    return Questie.db.char.collapsedQuests[achievementId] == true
end

---@param groupName string Header of the group: a zone, a category, "Achievements" or "Recipes".
---@return boolean
function TrackerCollapse.IsGroupCollapsed(groupName)
    if Questie.db.char.collapsedZones[groupName] == true then
        return true
    end
    return TrackerLazyMode.Folds() and TrackerLazyMode.IsGroupCollapsed(groupName)
end

---Collapses a quest for good, until the player expands it again. For collapses that are not a click of the player.
---@param questId QuestId
function TrackerCollapse.CollapseQuest(questId)
    Questie.db.char.collapsedQuests[questId] = true
end

---Keeps the list of quests a Shift-click on the header collapsed together in step with a single click.
---The next Shift-click expands the quests on that list again.
---@param questId QuestId
---@param groupName string? The group the quest is listed under.
---@param collapse boolean
local function _UpdateQuestsCollapsedTogether(questId, groupName, collapse)
    local questsCollapsedTogether = Questie.db.char.minAllQuestsInZone[groupName]
    if questsCollapsedTogether then
        questsCollapsedTogether[questId] = collapse or nil
    end
end

---Collapses or expands a quest as a click of the player does. A quest that already shows the wanted state is left
---as it is, also when the lazy mode is what shows it that way.
---@param questId QuestId
---@param collapse boolean
function TrackerCollapse.SetQuestCollapsed(questId, collapse)
    if TrackerCollapse.IsQuestCollapsed(questId) == collapse then
        return
    end

    -- The lazy mode keeps the clicks that only differ from what it shows by itself, and forgets them in time.
    local savePermanently = collapse
    if TrackerLazyMode.Folds() then
        savePermanently = TrackerLazyMode.SetQuestCollapsed(questId, collapse)
    end
    Questie.db.char.collapsedQuests[questId] = savePermanently or nil
end

---Collapses an expanded quest and expands a collapsed one.
---@param questId QuestId
---@param groupName string? The group the quest is listed under.
function TrackerCollapse.ToggleQuest(questId, groupName)
    local collapse = not TrackerCollapse.IsQuestCollapsed(questId)
    TrackerCollapse.SetQuestCollapsed(questId, collapse)
    _UpdateQuestsCollapsedTogether(questId, groupName, collapse)
end

---Collapses an expanded achievement and expands a collapsed one.
---@param achievementId number
---@param groupName string? The group the achievement is listed under.
function TrackerCollapse.ToggleAchievement(achievementId, groupName)
    local collapse = not TrackerCollapse.IsAchievementCollapsed(achievementId)
    Questie.db.char.collapsedQuests[achievementId] = collapse or nil
    _UpdateQuestsCollapsedTogether(achievementId, groupName, collapse)
end

---Collapses an expanded group and expands a collapsed one.
---@param groupName string
function TrackerCollapse.ToggleGroup(groupName)
    local collapse = not TrackerCollapse.IsGroupCollapsed(groupName)
    local savePermanently = collapse
    if TrackerLazyMode.Folds() then
        savePermanently = TrackerLazyMode.SetGroupCollapsed(groupName, collapse)
    end

    Questie.db.char.collapsedZones[groupName] = savePermanently or nil
end

---Only the lazy mode puts quests behind a bar, and it closes the bars when the player enters another zone.
---@param groupName string
---@return boolean open The quests behind the bar of the group are shown.
function TrackerCollapse.IsBarOpen(groupName)
    return TrackerLazyMode.IsBarOpen(groupName)
end

---Shows the quests behind the bar of a group, or hides them again.
---@param groupName string
function TrackerCollapse.ToggleBar(groupName)
    TrackerLazyMode.SetBarOpen(groupName, not TrackerLazyMode.IsBarOpen(groupName))
end
