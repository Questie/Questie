---@class GamepadTrackerSelection
local GamepadTrackerSelection = QuestieLoader:CreateModule("GamepadTrackerSelection")

---@type TrackerLinePool
local TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")

---@class GamepadTrackerRow
---@field quest TrackerQuest
---@field line TrackerLineFrame Valid only for the layout that produced this row.
---@field top number Distance from the top of the scroll child, including skipped lines.
---@field objective table? Display objective, absent on a quest title.
---@field nativeIndex integer? Captured before TrackerData can reuse the display objective.
---@field objectives GamepadTrackerRow[]? Selectable children of a title.

---@type GamepadTrackerRow[]
local titles = {}
-- Zero selects the title. Left and right wrap through the unfinished objectives and back to it.
local titleIndex, objectiveIndex = 1, 0

---Drop pooled line references and start the next session at the first quest.
function GamepadTrackerSelection.Reset()
    titles, titleIndex, objectiveIndex = {}, 1, 0
end

---Read the last layout without scanning the pool. Revalidate before dispatching a press.
---@return GamepadTrackerRow? row Nil when there are no selectable quests.
---@return integer index One-based quest position, also when a child is selected.
---@return integer count
---@return boolean hasObjectives
function GamepadTrackerSelection.Current()
    local title = titles[titleIndex]
    if not title then return nil, 0, 0, false end
    return title.objectives[objectiveIndex] or title, titleIndex, #titles, #title.objectives > 0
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
    if not row.objective then return line.mode == "quest" end
    return line.mode == "objective" and line.Objective == row.objective and row.objective.NativeIndex == row.nativeIndex
        and _Selectable(quest, row.objective)
end

---Read the actual sorted, wrapped and filtered lines. Keep the same quest and native objective
---where possible, falling back to the title or the nearest remaining quest position.
function GamepadTrackerSelection.Refresh()
    local previous = GamepadTrackerSelection.Current()
    titles = {}
    local top, title = 0, nil
    local nextTitle, nextObjective
    for i = 1, TrackerLinePool.GetHighestIndex() do
        local line = TrackerLinePool.GetLine(i)
        local quest = line.Quest
        if line.onClickMode == "quest" and quest and line:IsShown() and TrackerData.GetQuest(quest.Id) == quest then
            if line.mode == "quest" then
                title = {line = line, quest = quest, top = top, objectives = {}}
                titles[#titles + 1] = title
                if previous and previous.quest.Id == quest.Id then nextTitle = #titles end
            elseif line.mode == "objective" and title and title.quest == quest and _Selectable(quest, line.Objective) then
                local objective = line.Objective
                local rows = title.objectives
                rows[#rows + 1] = {line = line, quest = quest, top = top, objective = objective, nativeIndex = objective.NativeIndex}
                if nextTitle == #titles and previous.nativeIndex == objective.NativeIndex then nextObjective = #rows end
            end
        end
        top = top + line:GetHeight()
    end
    titleIndex = nextTitle or math.max(1, math.min(titleIndex, #titles))
    objectiveIndex = nextObjective or 0
end

---Move to a quest title, stopping at the first or last quest.
---@param direction -1|1
function GamepadTrackerSelection.MoveQuest(direction)
    titleIndex = math.max(1, math.min(#titles, titleIndex + direction))
    objectiveIndex = 0
end

---Cycle through the selected quest's title and unfinished native objectives.
---@param direction -1|1
function GamepadTrackerSelection.MoveObjective(direction)
    local count = #titles[titleIndex].objectives
    objectiveIndex = (objectiveIndex + direction) % (count + 1)
end

---Move by a visible page of lines. Wrapped text and headers contribute to the distance.
---@param direction -1|1
---@param height number Viewport height in scroll-frame units.
function GamepadTrackerSelection.Page(direction, height)
    local target = titles[titleIndex].top + direction * height
    while titles[titleIndex + direction] and (titles[titleIndex].top - target) * direction < 0 do
        titleIndex = titleIndex + direction
    end
    objectiveIndex = 0
end
