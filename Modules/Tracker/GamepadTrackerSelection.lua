---@class GamepadTrackerSelection
local GamepadTrackerSelection = QuestieLoader:CreateModule("GamepadTrackerSelection")

---@type TrackerLinePool
local TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")

---@class GamepadTrackerGroup
---@field firstTitle integer Index in the list of selectable titles.
---@field top number Start of the heading in the scroll child.
---@field bottom number End of the last displayed line, including nonselectable objectives.

---@class GamepadTrackerRow
---@field quest TrackerQuest
---@field line TrackerLineFrame Valid only for the layout that produced this row.
---@field top number Distance from the top of the scroll child, including skipped lines.
---@field bottom number Bottom of the displayed quest block for titles, or of this line for an objective.
---@field groupIndex integer? Group in display order, on titles only.
---@field objective table? Display objective, absent on a quest title.
---@field nativeIndex integer? Captured before TrackerData can reuse the display objective.
---@field objectives GamepadTrackerRow[]? Selectable children of a title.
---@field items GamepadTrackerRow[]? Visible item buttons, starting with the one beside the title.
---@field item Button?
---@field itemId ItemId? Snapshot before the pool reuses the button.

---@type GamepadTrackerRow[]
local titles = {}
---@type GamepadTrackerGroup[]
local groups = {}
-- Negative positions are item icons to the left of the title. Positive positions
-- are unfinished objectives. Never wrap from an objective into a usable item.
local titleIndex, column = 1, 0

---Drop pooled frame references. The session owner only remembers IDs between visits.
function GamepadTrackerSelection.Reset()
    titles, groups, titleIndex, column = {}, {}, 1, 0
end

---@param title GamepadTrackerRow
---@param index integer
local function _At(title, index)
    if index == 0 then return title end
    if index < 0 then return title.items[-index] end
    return title.objectives[index]
end

---Read the last layout without scanning the pool. Revalidate before dispatching a press.
---@return GamepadTrackerRow? row Nil when there are no selectable quests.
---@return integer index One-based quest position, also when a child is selected.
---@return integer count
---@return GamepadTrackerRow? left
---@return GamepadTrackerRow? right
function GamepadTrackerSelection.Current()
    local title = titles[titleIndex]
    if not title then return nil, 0, 0 end
    return _At(title, column), titleIndex, #titles, _At(title, column - 1), _At(title, column + 1)
end

---@param title GamepadTrackerRow
---@param button Button?
local function _AddItem(title, button)
    if button and button.itemId and button.questID == title.quest.Id and button:IsShown() and button:GetParent() == title.line then
        title.items[#title.items + 1] = {
            quest = title.quest, line = title.line, top = title.top, bottom = title.bottom, item = button, itemId = button.itemId,
        }
    end
end

-- TrackerData compacts gaps in the native quest log. Index is the current display slot,
-- while NativeIndex identifies the same objective when a later layout fills a gap.
---@param quest TrackerQuest
---@param objective table?
local function _Selectable(quest, objective)
    return objective and objective.NativeIndex and not objective.Completed and quest.Objectives[objective.Index] == objective
end

---A quest can leave and return with the same ID before its old line is redrawn.
---An incremental update can also complete or replace an objective in place.
---@param row GamepadTrackerRow
---@return boolean
function GamepadTrackerSelection.IsCurrent(row)
    local quest, line = row.quest, row.line
    if line.Quest ~= quest or not line:IsShown() or TrackerData.GetQuest(quest.Id) ~= quest or not TrackerData.ContainsQuest(quest.Id) then
        return false
    end
    if row.item then
        return line.mode == "quest" and (line.Button == row.item or line.altButton == row.item)
            and row.item:GetParent() == line and row.item:IsShown() and row.item.questID == quest.Id and row.item.itemId == row.itemId
    end
    if not row.objective then return line.mode == "quest" end
    return line.mode == "objective" and line.Objective == row.objective and row.objective.NativeIndex == row.nativeIndex
        and _Selectable(quest, row.objective)
end

---Read the actual sorted, wrapped and filtered lines. Keep the same quest and native objective
---where possible, falling back to the title or the nearest remaining quest position.
---@param resumeId QuestId? Last title when explicitly reopening the tracker.
---@param resumeIndex integer? Only restored after a successful objective lookup.
function GamepadTrackerSelection.Refresh(resumeId, resumeIndex)
    local previous = GamepadTrackerSelection.Current()
    if previous then resumeId, resumeIndex = previous.quest.Id, previous.nativeIndex end
    titles, groups = {}, {}
    local top = 0
    local headerTop, title
    local nextTitle, nextColumn
    for i = 1, TrackerLinePool.GetHighestIndex() do
        local line = TrackerLinePool.GetLine(i)
        local bottom = top + line:GetHeight()
        local quest = line.Quest
        if line.mode == "zone" and line:IsShown() then
            -- The layout already accounts for the active sort and filter. A collapsed
            -- heading has no titles, so only start its group when we see the first one.
            headerTop, title = top, nil
        elseif line.onClickMode == "quest" and quest and line:IsShown() and TrackerData.GetQuest(quest.Id) == quest then
            if line.mode == "quest" then
                if not title then
                    groups[#groups + 1] = {firstTitle = #titles + 1, top = headerTop or top, bottom = bottom}
                end
                title = {
                    line = line, quest = quest, top = top, bottom = bottom, objectives = {}, items = {},
                    groupIndex = #groups,
                }
                _AddItem(title, line.altButton)
                _AddItem(title, line.Button)
                titles[#titles + 1] = title
                if resumeId == quest.Id then
                    nextTitle = #titles
                    if previous and previous.itemId then
                        for index, row in ipairs(title.items) do
                            if row.itemId == previous.itemId then nextColumn = -index end
                        end
                    end
                end
            elseif line.mode == "objective" and title and title.quest == quest and _Selectable(quest, line.Objective) then
                local objective = line.Objective
                local rows = title.objectives
                rows[#rows + 1] = {line = line, quest = quest, top = top, bottom = bottom, objective = objective, nativeIndex = objective.NativeIndex}
                if nextTitle == #titles and resumeIndex == objective.NativeIndex then nextColumn = #rows end
            end
            -- Timers and completed objectives still need space when jumping to this group.
            if title then
                title.bottom = bottom
                groups[#groups].bottom = bottom
            end
        end
        top = bottom
    end
    titleIndex = nextTitle or math.max(1, math.min(titleIndex, #titles))
    column = nextColumn or 0
end

---Move to a quest title, stopping at the first or last quest.
---@param direction -1|1
function GamepadTrackerSelection.MoveQuest(direction)
    titleIndex = math.max(1, math.min(#titles, titleIndex + direction))
    column = 0
end

function GamepadTrackerSelection.ReturnToTitle()
    column = 0
end

---@param direction -1|1
function GamepadTrackerSelection.MoveHorizontal(direction)
    if _At(titles[titleIndex], column + direction) then column = column + direction end
end

---@class GamepadTrackerJumps
---@field kind "group"|"page"
---@field previous boolean
---@field next boolean

---Use the same destinations for the prompts and the press, including when
---several groups fit on one screen or a filter leaves just one short group.
---@param scroll ScrollFrame
---@return GamepadTrackerJumps?
function GamepadTrackerSelection.JumpOptions(scroll)
    if #groups > 1 then
        local group = titles[titleIndex].groupIndex
        return {kind = "group", previous = group > 1, next = group < #groups}
    end
    if #titles > 1 and scroll:GetVerticalScrollRange() > 0 then
        return {kind = "page", previous = titleIndex > 1, next = titleIndex < #titles}
    end
end

---Jump to the first quest in the adjacent group. In a single group, page by
---the visible height, including wrapped text and headers.
---@param direction -1|1
---@param scroll ScrollFrame
---@return GamepadTrackerGroup? destination Only a group jump should scroll the whole group into view.
function GamepadTrackerSelection.Jump(direction, scroll)
    local options = GamepadTrackerSelection.JumpOptions(scroll)
    if not options or (direction == -1 and not options.previous) or (direction == 1 and not options.next) then return end
    column = 0
    if options.kind == "group" then
        local destination = groups[titles[titleIndex].groupIndex + direction]
        titleIndex = destination.firstTitle
        return destination
    end

    local target = titles[titleIndex].top + direction * scroll:GetHeight()
    while titles[titleIndex + direction] and (titles[titleIndex].top - target) * direction < 0 do
        titleIndex = titleIndex + direction
    end
end
