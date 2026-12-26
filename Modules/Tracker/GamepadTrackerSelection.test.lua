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
        Selection.MoveHorizontal(1)
        local old = Selection.Current()
        assert.are.equal(4, old.nativeIndex)

        objective.NativeIndex = 2
        local moved = {Index = 2, NativeIndex = 4}
        first.Objectives[2] = moved
        lines = {_Line(second), _Line(first), _Line(first, objective), _Line(first, moved)}
        assert.is_false(Selection.IsCurrent(old))
        Selection.Refresh()

        local selected, index, count, left, right = Selection.Current()
        assert.are.equal(moved, selected.objective)
        assert.are.equal(2, index)
        assert.are.equal(2, count)
        assert.are.equal(objective, left.objective)
        assert.is_nil(right)
        assert.is_true(Selection.IsCurrent(selected))
    end)

    it("rejects a detached display objective even while the old line still points to it", function()
        Selection.MoveHorizontal(1)
        local row = Selection.Current()
        first.Objectives[1] = {Index = 1, NativeIndex = 4}

        assert.is_false(Selection.IsCurrent(row))
    end)

    it("puts the nearest visible item one step left and never wraps past an edge", function()
        local function Item(id)
            return {itemId = id, questID = first.Id, IsShown = function() return true end, GetParent = function() return lines[1] end}
        end
        lines[1].Button, lines[1].altButton = Item(17), Item(42)
        Selection.Refresh()
        Selection.MoveHorizontal(-1)
        assert.are.equal(42, Selection.Current().itemId)
        Selection.MoveHorizontal(-1)
        Selection.MoveHorizontal(-1)
        local old = Selection.Current()
        assert.are.equal(17, old.itemId)
        assert.is_true(Selection.IsCurrent(old))
        lines[1].Button.itemId = 18
        assert.is_false(Selection.IsCurrent(old))
        Selection.Refresh()
        assert.is_nil(Selection.Current().item)
        Selection.MoveHorizontal(1)
        Selection.MoveHorizontal(1)
        assert.are.equal(objective, Selection.Current().objective)
        Selection.ReturnToTitle()
        assert.are.equal(lines[1], Selection.Current().line)
    end)

    it("skips a hidden button and restores only a still-visible objective", function()
        lines[1].Button = {itemId = 17, questID = first.Id, IsShown = function() return false end}
        Selection.Reset()
        Selection.Refresh(first.Id, 4)
        assert.are.equal(objective, Selection.Current().objective)
        Selection.ReturnToTitle()
        Selection.MoveHorizontal(-1)
        assert.is_nil(Selection.Current().item)
        Selection.Reset()
        objective.Completed = true
        Selection.Refresh(first.Id, 4)
        assert.are.equal(lines[1], Selection.Current().line)
    end)

    it("skips empty headings, lands on titles and keeps a child selected at the boundary", function()
        local function Header()
            return {mode = "zone", IsShown = function() return true end, GetHeight = function() return 12 end}
        end
        local scroll = {GetVerticalScrollRange = function() return 0 end}
        local completed = {Completed = true}
        lines = {Header(), _Line(first), _Line(first, objective), Header(), Header(), _Line(second), _Line(second, completed)}
        Selection.Refresh()
        Selection.MoveHorizontal(1)
        assert.is_nil(Selection.Jump(-1, scroll))
        assert.are.equal(objective, Selection.Current().objective)
        assert.are.same({kind = "group", previous = false, next = true}, Selection.JumpOptions(scroll))

        -- The completed objective takes 30 units even though the cursor skips it.
        assert.are.same({firstTitle = 2, top = 74, bottom = 136}, Selection.Jump(1, scroll))
        assert.are.equal(second, Selection.Current().quest)
        assert.are.equal(136, Selection.Current().bottom)
        assert.are.same({kind = "group", previous = true, next = false}, Selection.JumpOptions(scroll))
        assert.are.same({firstTitle = 1, top = 0, bottom = 62}, Selection.Jump(-1, scroll))
        assert.are.equal(lines[2], Selection.Current().line)
        assert.are.equal(62, Selection.Current().bottom)

        -- A redraw collapses the second group. Its header stays in the pool.
        lines[6], lines[7] = nil, nil
        Selection.Refresh()
        assert.is_nil(Selection.JumpOptions(scroll))
    end)

    it("leaves a short, ungrouped list alone when there is no page to show", function()
        local scroll = {GetVerticalScrollRange = function() return 0 end}
        assert.is_nil(Selection.JumpOptions(scroll))
        Selection.Jump(1, scroll)
        assert.are.equal(first, Selection.Current().quest)
    end)

    it("counts wrapped objective height when paging a single group and resets the cursor between sessions", function()
        local scroll = {GetHeight = function() return 45 end, GetVerticalScrollRange = function() return 25 end}
        assert.are.same({kind = "page", previous = false, next = true}, Selection.JumpOptions(scroll))
        Selection.Jump(1, scroll)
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
