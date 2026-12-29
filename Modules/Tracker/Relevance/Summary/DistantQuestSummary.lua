---@class DistantQuestSummary
local DistantQuestSummary = QuestieLoader:CreateModule("DistantQuestSummary")

---@type BarAppearance
local BarAppearance = QuestieLoader:ImportModule("BarAppearance")

-- A click lasts until the player changes zones, independently of saved quest and header collapse choices.
---@type table<string, true>
local expandedGroups = {}

---@class QuestGroupSummary
---@field questIds QuestId[] Distant quests in display order, including overflow.
---@field expanded boolean Snapshot shared by item-column sizing, drawing and the tooltip for this layout.

---Capture the expansion state once. A click in combat can change the next layout while the current one is still visible.
---@param groupName string
---@return QuestGroupSummary
function DistantQuestSummary.Create(groupName)
    return {questIds = {}, expanded = expandedGroups[groupName] == true}
end

---Toggle just this group's summary for the next layout.
---@param groupName string
function DistantQuestSummary.Toggle(groupName)
    expandedGroups[groupName] = not expandedGroups[groupName] or nil
end

---Forget all clicks on entry to a different zone.
function DistantQuestSummary.CloseAll()
    expandedGroups = {}
end

---Render the summary at the end of a group. QuestSection supplies the normal quest rendering and formatting.
---@param group QuestGroup A group with a summary.
---@param questDetails table<QuestId, QuestSortDetails>
---@param drawQuest fun(quest: TrackerQuest, groupName: string): boolean
---@param getMark fun(quest: TrackerQuest, includeTitle: boolean): TrackerBarColor, string?
---@param addBar fun(options: BarLineOptions): TrackerLineFrame?
---@return boolean drawn False if the tracker ran out of lines or item buttons.
function DistantQuestSummary.Draw(group, questDetails, drawQuest, getMark, addBar)
    local summary = group.summary
    local ids = summary.questIds
    local appearance = BarAppearance.Get()
    if summary.expanded then
        local position = appearance.expandedDividerPosition
        local divider = {kind = "expanded", key = group.name, questIds = ids, dividerPosition = position}
        if position == "above" and not addBar(divider) then return false end
        for _, questId in ipairs(ids) do
            if not drawQuest(questDetails[questId].quest, group.name) then return false end
        end
        if position == "below" and not addBar(divider) then return false end
        return true
    end

    -- The tooltip needs every ID. Only visible rows need a formatted title.
    local kind = Questie.db.profile.trackerDistantQuestStyle
    ---@type TrackerBarColor[]
    local colors = {}
    ---@type string[]?
    local titles = kind == "rows" and {} or nil
    for i, questId in ipairs(ids) do
        local includeTitle = kind == "rows" and i <= appearance.maxRows
        local color, title = getMark(questDetails[questId].quest, includeTitle)
        colors[i] = color
        if titles and title then titles[i] = title end
    end
    return addBar({
        kind = kind, key = group.name, questIds = ids, dividerPosition = appearance.dividerPosition,
        questColors = colors, questNames = titles,
    }) ~= nil
end
