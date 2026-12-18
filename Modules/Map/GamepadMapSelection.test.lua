dofile("setupTests.lua")

describe("GamepadMapSelection", function()
    ---@type GamepadMapSelection
    local Selection
    local worldMap, cursor
    local pins

    ---@param index integer
    ---@param x number
    local function _SpecialObjective(index, x)
        return {
            data = {Id = 2930, Type = "object", ObjectiveIndex = 0, ObjectiveData = {Index = index, RealObjectiveIndex = 0}},
            GetCenter = function() return x, 100 end,
            GetEffectiveScale = function() return 1 end,
            IsVisible = function() return true end,
            texture = {GetVertexColor = function() return 1, 1, 1, 1 end},
        }
    end

    before_each(function()
        worldMap, cursor = _G.WorldMapFrame, _G.SoftCursor
        _G.WorldMapFrame = {ScrollContainer = {GetGamepadCursorPosition = function() return 100, 100 end}}
        _G.SoftCursor = {GetEffectiveScale = function() return 1 end}
        pins = {}
        QuestieLoader:ImportModule("HBDPins").EnumerateWorldMapIcons = function() return pairs(pins) end
        dofile("Modules/Map/GamepadMapSelection.lua")
        Selection = QuestieLoader:ImportModule("GamepadMapSelection")
    end)

    after_each(function()
        _G.WorldMapFrame, _G.SoftCursor = worldMap, cursor
    end)

    it("cycles Data Rescue's three special steps separately and groups repeated spawns", function()
        local first, second, third = _SpecialObjective(66, 100), _SpecialObjective(67, 102), _SpecialObjective(68, 104)
        pins = {[first] = true, [second] = true, [third] = true, [_SpecialObjective(66, 109)] = true}

        local icon, position, count = Selection.Find()
        assert.are.equal(first, icon)
        assert.are.equal(3, count)
        assert.are.equal(second, Selection.Cycle(position))
        assert.are.equal(second, Selection.Find())
        assert.are.equal(third, Selection.Cycle(2))

        Selection.Reset()
        assert.are.equal(first, Selection.Find())
    end)
end)
