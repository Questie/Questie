dofile("setupTests.lua")

describe("GamepadTrackerSelection", function()
    ---@type GamepadTrackerSelection
    local Selection
    local first, second, objective, lines

    ---@param quest TrackerQuest
    ---@param child? table
    local function _Line(quest, child)
        return {
            Quest = quest, Objective = child, onClickMode = "quest", mode = child and "objective" or "quest",
            GetHeight = function() return child and 30 or 20 end, IsShown = function() return true end,
        }
    end

    before_each(function()
        objective = {Index = 1, NativeIndex = 4}
        first, second = {Id = 12, Objectives = {objective}}, {Id = 34, Objectives = {}}
        lines = {_Line(first), _Line(first, objective), _Line(second)}
        ---@type TrackerData
        local data = QuestieLoader:ImportModule("TrackerData")
        ---@param id QuestId
        data.GetQuest = function(id) return id == first.Id and first or second end
        data.ContainsQuest = function() return true end
        ---@type TrackerLinePool
        local pool = QuestieLoader:ImportModule("TrackerLinePool")
        pool.GetHighestIndex = function() return #lines end
        ---@param index integer
        pool.GetLine = function(index) return lines[index] end
        dofile("Modules/Tracker/GamepadTrackerSelection.lua")
        Selection = QuestieLoader:ImportModule("GamepadTrackerSelection")
        Selection.Refresh()
    end)

    it("keeps the native objective through a resort and a gap filling in the log", function()
        Selection.MoveObjective(1)
        local old = Selection.Current()
        assert.are.equal(4, old.nativeIndex)

        objective.NativeIndex = 2
        local moved = {Index = 2, NativeIndex = 4}
        first.Objectives[2] = moved
        lines = {_Line(second), _Line(first), _Line(first, objective), _Line(first, moved)}
        assert.is_false(Selection.IsCurrent(old))
        Selection.Refresh()

        local selected, index, count, hasObjectives = Selection.Current()
        assert.are.equal(moved, selected.objective)
        assert.are.equal(2, index)
        assert.are.equal(2, count)
        assert.is_true(hasObjectives)
        assert.is_true(Selection.IsCurrent(selected))
    end)

    it("rejects a detached display objective even while the old line still points to it", function()
        Selection.MoveObjective(-1)
        local row = Selection.Current()
        first.Objectives[1] = {Index = 1, NativeIndex = 4}

        assert.is_false(Selection.IsCurrent(row))
    end)

    it("counts wrapped objective height when paging and resets the cursor between sessions", function()
        Selection.Page(1, 45)
        assert.are.equal(50, Selection.Current().top)
        Selection.MoveQuest(-1)
        assert.are.equal(first, Selection.Current().quest)
        Selection.MoveQuest(1)
        Selection.Reset()
        assert.is_nil(Selection.Current())
        Selection.Refresh()
        assert.are.equal(first, Selection.Current().quest)
    end)
end)
