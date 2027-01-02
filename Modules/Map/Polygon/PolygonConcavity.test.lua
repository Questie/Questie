dofile("setupTests.lua")

describe("PolygonConcavity", function()
    local PolygonConcavity

    before_each(function()
        dofile("Modules/Map/MapGeometry.lua")
        dofile("Modules/Map/Polygon/PolygonConcavity.lua")
        PolygonConcavity = QuestieLoader:ImportModule("PolygonConcavity")
    end)

    -- Three sides of a square, with all the points on the convex hull's edges.
    local function Fit(check, xScale)
        local unique = {}
        for x = 0, 6 do
            for y = 0, 6 do
                if x == 0 or y == 0 or y == 6 then unique[#unique + 1] = {x = x * (xScale or 1), y = y} end
            end
        end
        local cluster = {worldBounds = {minX = 0, minY = 0, maxX = 120, maxY = 120}}
        local hull = {unique[1], unique[7], unique[#unique], unique[#unique - 1]}
        PolygonConcavity.Fit(cluster, unique, hull, 0.9, 50, check or function() return true end)
        return cluster
    end

    local function Cross(a, b, p)
        return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
    end

    it("tiles the outline once with the client's two triangles per texture", function()
        local cluster = Fit()
        local ring, mesh = cluster.outline, cluster.mesh
        local area, filled, triangles = 0, 0, 0
        for i, p in ipairs(ring) do
            area = area + Cross(ring[1], p, ring[i % #ring + 1])
        end
        for _, piece in ipairs(mesh) do
            local a, b, c, d = ring[piece[1]], ring[piece[2]], ring[piece[3]], ring[piece[4]]
            local first, second = Cross(a, b, d), Cross(b, c, d)
            assert.is_true(first > 0)
            assert.is_true(second > 0 or c == d)
            filled = filled + first + second
            triangles = triangles + (c == d and 1 or 2)
        end
        assert.are.equal(#ring - 2, triangles)
        assert.are.near(area, filled, 1e-8)
        assert.is_true(#mesh < triangles)

        -- Sample the arms and the empty opening independently of the outline's shape.
        local function Covers(x, y)
            local p, count = {x = x, y = y}, 0
            local function Check(a, b, c)
                if Cross(a, b, p) > 0 and Cross(b, c, p) > 0 and Cross(c, a, p) > 0 then count = count + 1 end
            end
            for _, piece in ipairs(mesh) do
                local a, b, c, d = ring[piece[1]], ring[piece[2]], ring[piece[3]], ring[piece[4]]
                Check(a, b, d)
                Check(b, c, d)
            end
            return count
        end
        for x = 1, 5 do
            assert.are.equal(1, Covers(x + 0.17, 0.09))
            assert.are.equal(1, Covers(x + 0.17, 5.91))
            assert.are.equal(0, Covers(x + 0.17, 3.09))
        end
    end)

    it("chooses the same physical marker when the map stretches one axis", function()
        -- Both inputs cover 120 by 120 yards. Only the map percentage scale changes.
        local original, stretched = Fit(), Fit(nil, 2)
        assert.are.near(original.x * 2, stretched.x, 1e-8)
        assert.are.near(original.y, stretched.y, 1e-8)
    end)

    it("leaves no partial mesh or marker when cancelled at any checkpoint", function()
        local count = 0
        assert.is_table(Fit(function() count = count + 1; return true end).mesh)
        assert.is_true(count > 0)
        for limit = 1, count do
            local seen = 0
            local cluster = Fit(function() seen = seen + 1; return seen < limit end)
            assert.are.equal(limit, seen)
            assert.is_nil(cluster.outline)
            assert.is_nil(cluster.mesh)
            assert.is_nil(cluster.x)
            assert.is_nil(cluster.alternate)
        end
    end)

    it("declines a disconnected contour instead of dropping the other group of spawns", function()
        local points = {{x = 0, y = 0}, {x = 0, y = 1}, {x = 1, y = 1}, {x = 9, y = 9}, {x = 10, y = 9}, {x = 10, y = 10}}
        local hull = {points[1], points[2], points[6], points[5]}
        local cluster = {worldBounds = {minX = 0, minY = 0, maxX = 100, maxY = 100}}
        PolygonConcavity.Fit(cluster, points, hull, 0, 100, function() return true end)
        assert.is_nil(cluster.outline)
        assert.is_nil(cluster.mesh)
    end)

    it("detects neighboring areas crossing or containing a new outline, and allows a marker in its bay", function()
        local ring = Fit().outline
        local function Hits(other)
            return PolygonConcavity.Intersects(ring, other, function() return true end)
        end
        assert.is_false(Hits({x = 3, y = 3}))
        assert.is_true(Hits({x = 0, y = 3}))
        assert.is_true(Hits({x = 3, y = 3, outline = {{x = -2, y = -2}, {x = 8, y = -2}, {x = 8, y = 8}, {x = -2, y = 8}}}))
        assert.is_true(Hits({x = 1, y = 3, outline = {{x = -1, y = 2}, {x = 3, y = 2}, {x = 3, y = 4}, {x = -1, y = 4}}}))
    end)
end)
