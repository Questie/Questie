-- Saved quest, achievement and header collapse choices persist on the character.
-- Achievements are saved by their achievement ID in the same table as quests, and the achievement and recipe
-- groups by their header next to the zones.
-- Code that only clears a saved state still writes the saved tables itself: accepting, removing or retracking a
-- quest, tracking an achievement, resetting the tracker and two tracker options.
---@class TrackerCollapse
local TrackerCollapse = QuestieLoader:CreateModule("TrackerCollapse")

---The saved state. Automatic minimization is saved only when QuestSection draws the title.
---@param questId QuestId
---@return boolean
function TrackerCollapse.IsQuestCollapsed(questId)
    return Questie.db.char.collapsedQuests[questId] == true
end

---Completed and failed quests can show their state in the title, even when a timer must stay visible.
---@param quest TrackerQuest
---@return boolean
function TrackerCollapse.IsMinimizable(quest)
    local complete = quest:IsComplete()
    return complete == 1 or complete == -1 or (#quest.Objectives == 0 and quest.isComplete == true)
end

---Predict the collapse before sorting and sizing, without changing quests that may never be drawn.
---@param quest TrackerQuest
---@return boolean
function TrackerCollapse.ShouldAutoCollapse(quest)
    return Questie.db.profile.collapseCompletedQuests == true and not quest.trackTimedQuest and TrackerCollapse.IsMinimizable(quest)
end

---Achievements share the saved table of the quests.
---@param achievementId number
---@return boolean
function TrackerCollapse.IsAchievementCollapsed(achievementId)
    return Questie.db.char.collapsedQuests[achievementId] == true
end

---@param groupName string Header of the group: a zone, a category, "Achievements" or "Recipes".
---@return boolean
function TrackerCollapse.IsGroupCollapsed(groupName)
    return Questie.db.char.collapsedZones[groupName] == true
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

---Collapses or expands a quest as a click of the player does.
---@param questId QuestId
---@param collapse boolean
function TrackerCollapse.SetQuestCollapsed(questId, collapse)
    Questie.db.char.collapsedQuests[questId] = collapse or nil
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
    Questie.db.char.collapsedZones[groupName] = collapse or nil
end
