dofile("setupTests.lua")

describe("PolygonConnections", function()
    local PolygonConnections

    before_each(function()
        dofile("Modules/Map/Polygon/PolygonConcavity.lua")
        dofile("Modules/Map/Polygon/PolygonConnections.lua")
        PolygonConnections = QuestieLoader:ImportModule("PolygonConnections")
    end)

    local function Point(x, y)
        return {x = x, y = y, worldX = x * 10, worldY = y * 10}
    end

    local function Area(x, width)
        return {
            x = x + width / 2, y = 1,
            outline = {Point(x, 0), Point(x + width, 0), Point(x + width, 2), Point(x, 2)},
        }
    end

    local function Check() return true end

    local function Join(areas, result)
        local groups = {}
        for i, area in ipairs(areas) do groups[i] = area.outline or {Point(area.x, area.y)} end
        local build = spy.new(function() return result end)
        return PolygonConnections.Join(groups, areas, 20, build, Check), build
    end

    it("follows a chain through multiple areas and preserves unrelated markers in order", function()
        local stray, far = {x = 3, y = 8}, Area(15, 2)
        local joined = Area(-4, 9)
        joined.mesh = {{1, 2, 3, 4}}
        local result, build = Join({Area(-4, 2), stray, Area(0, 2), Area(3, 2), far}, joined)
        assert.spy(build).was.called(1)
        assert.are.equal(12, #build.calls[1].vals[1])
        assert.are.same({joined, stray, far}, result)
    end)

    it("declines the entire chain when one original area has disconnected spawns", function()
        local areas = {Area(0, 2), Area(4, 5), Area(10, 2)}
        local result, build = Join(areas, nil)
        assert.spy(build).was.not_called()
        assert.are.same(areas, result)
    end)

    it("preserves separate areas if a join would cover an isolated marker", function()
        local a, b, point = Area(0, 2), Area(4, 2), {x = 3, y = 1}
        local candidate = Area(0, 6)
        candidate.mesh = {{1, 2, 3, 4}}
        assert.are.same({a, b, point}, Join({a, b, point}, candidate))
    end)

    it("allows the outline to extend past a quarter of the map even when the spawns do not", function()
        -- The spawns span 24 percentage points. Rounding adds one on each end.
        local areas = {}
        for i = 0, 8 do areas[#areas + 1] = Area(10 + i * 2.75, 2) end
        local joined = Area(9, 26)
        joined.mesh = {{1, 2, 3, 4}}
        local result = Join(areas, joined)
        assert.are.same({joined}, result)
    end)

    it("rejects convex fallback and excessive growth", function()
        local a, b = Area(0, 2), Area(4, 2)
        assert.are.same({a, b}, Join({a, b}, Area(0, 6)))
        local wide = Area(0, 7)
        wide.mesh = {{1, 2, 3, 4}}
        assert.are.same({a, b}, Join({a, b}, wide))
    end)
end)
