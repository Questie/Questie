---@class PolygonConcavity
local PolygonConcavity = QuestieLoader:CreateModule("PolygonConcavity")

---@type MapGeometry
local MapGeometry = QuestieLoader:ImportModule("MapGeometry")

-- Local experiment. Walk the outside of overlapping circles around spawns. The circle radius
-- determines which gaps a probe fits into. A smaller radius for drawing leaves a margin around
-- the spawns, including when both sides of a narrow arm follow the same row of points.
PolygonConcavity.MAX_SPAWNS = 96
local MAX_VERTICES = 40
local MAX_COVERAGE_DEPTH = 10
local MIN_ALTERNATE_CLEARANCE = 0.8 -- Fraction of the primary marker's room to the edge.
local TWO_PI = 2 * math.pi
local sqrt, atan2, acos = math.sqrt, math.atan2, math.acos
local min, max = math.min, math.max

local function _Cross(a, b, c)
    return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
end

-- HereBeDragons uses one linear scale per axis. Work in yards increasing right and down,
-- then project only the final outline back into map percentages.
local function _Scales(points, bounds)
    local low, high = points[1].y, points[1].y
    for _, point in ipairs(points) do
        low, high = min(low, point.y), max(high, point.y)
    end
    local width, height = bounds.maxX - bounds.minX, bounds.maxY - bounds.minY
    return width / (points[#points].x - points[1].x), height / (high - low), max(width, height)
end

-- At a spawn, turn from the incoming radius to the first intersection with any other circle.
-- Enter that circle at the same intersection. The previous neighbor is a valid next neighbor:
-- the walk goes around both sides of an isolated tip.
local function _NextCircle(points, current, angle, diameter)
    local best, nextPoint, nextAngle = TWO_PI
    for _, point in ipairs(points) do
        local dx, dy = point.x - current.x, point.y - current.y
        local distance = dx * dx + dy * dy
        if distance > 0 and distance < diameter * diameter then
            local bearing = atan2(dy, dx)
            local offset = acos(sqrt(distance) / diameter)
            local turn = (bearing - offset - angle) % TWO_PI
            if turn < best then
                best, nextPoint, nextAngle = turn, point, bearing + math.pi + offset
            end
        end
    end
    return best, nextPoint, nextAngle
end

-- Round the arc ends towards their neighbors, then remove sub-pixel bends.
local function _Round(ring, padding)
    ring[#ring] = nil
    local smooth, prev = {}, ring[#ring]
    for i, p in ipairs(ring) do
        local nextPoint = ring[i % #ring + 1]
        smooth[i] = {x = p.x + (prev.x + nextPoint.x - 2 * p.x) * 0.23,
            y = p.y + (prev.y + nextPoint.y - 2 * p.y) * 0.23}
        prev = p
    end
    smooth[#smooth + 1] = smooth[1]
    local reduced = MapGeometry.Simplify(smooth, 0.30 * padding)
    reduced[#reduced] = nil
    return reduced
end

local function _Trace(points, radius, padding, check)
    local current, angle, ring = points[1], math.pi, {}
    -- The leftmost point's west radius is always exposed. Returning to it closes the outer
    -- ring. Bound the walk in case coincident intersections leave no unique continuation.
    for step = 1, 2 * #points + 1 do
        local turn, nextPoint, nextAngle = _NextCircle(points, current, angle, 2 * radius)
        if not check(#points * 2) or not nextPoint then return end
        local closing = current == points[1] and step > 1 and (math.pi - angle) % TWO_PI <= turn
        if closing then turn = (math.pi - angle) % TWO_PI end
        local count = max(1, math.ceil(turn / (math.pi / 3)))
        for i = 0, count do
            local t = angle + turn * i / count
            ring[#ring + 1] = {x = current.x + padding * math.cos(t), y = current.y + padding * math.sin(t)}
        end
        if closing then
            if not check(#ring * 5) then return end
            return _Round(ring, padding)
        end
        current, angle = nextPoint, nextAngle
    end
end

-- Odd/even containment works for either side of a bay. A disconnected group, a lost spawn,
-- or a crossed outline makes the experiment fall back to the original hull.
local function _Contains(ring, x, y)
    local inside, a = false, ring[#ring]
    for _, b in ipairs(ring) do
        if (a.y > y) ~= (b.y > y) and x < a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y) then
            inside = not inside
        end
        a = b
    end
    return inside
end

local function _EdgesMeet(a, b, c, d)
    return min(a.x, b.x) <= max(c.x, d.x) and min(c.x, d.x) <= max(a.x, b.x)
        and min(a.y, b.y) <= max(c.y, d.y) and min(c.y, d.y) <= max(a.y, b.y)
        and _Cross(a, b, c) * _Cross(a, b, d) <= 0 and _Cross(c, d, a) * _Cross(c, d, b) <= 0
end

local function _Simple(ring, check)
    local n = #ring
    for i, a in ipairs(ring) do
        local b = ring[i % n + 1]
        for j = i + 2, i == 1 and n - 1 or n do
            local c, d = ring[j], ring[j % n + 1]
            if _EdgesMeet(a, b, c, d) then return false end
        end
        if not check(n - i + 1) then return false end
    end
    return true
end

---Would a new outline cover another marker, contain or cross another area, or sit inside it?
---@param ring table[]
---@param other PolygonCluster
---@param check fun(cost: number): boolean
---@return boolean? nil on cancellation
function PolygonConcavity.Intersects(ring, other, check)
    if not check(#ring) then return end
    if _Contains(ring, other.x, other.y) then return true end
    local outline = other.outline
    if not outline then return false end
    if _Contains(outline, ring[1].x, ring[1].y) then return true end
    local a = ring[#ring]
    for _, b in ipairs(ring) do
        local c = outline[#outline]
        for _, d in ipairs(outline) do
            if _EdgesMeet(a, b, c, d) then return true end
            c = d
        end
        if not check(#outline) then return end
        a = b
    end
    return false
end

-- An ear is a convex corner whose triangle contains no other remaining vertex.
local function _IsEar(points, indices, i)
    local count = #indices
    local a, b, c = indices[(i - 2) % count + 1], indices[i], indices[i % count + 1]
    local p, q, r = points[a], points[b], points[c]
    if _Cross(p, q, r) <= 0 then return false end
    for _, index in ipairs(indices) do
        if index ~= a and index ~= b and index ~= c then
            local test = points[index]
            if _Cross(p, q, test) >= 0 and _Cross(q, r, test) >= 0 and _Cross(r, p, test) >= 0 then return false end
        end
    end
    return true
end

-- One texture draws a,b,c,d around the boundary, split along b-d. Clip adjacent ears together
-- when they form a convex quad. A single triangle repeats its final corner. Indices survive
-- every affine projection of the ring, including minimap rotation.
local function _Mesh(points, check)
    local indices, mesh = {}, {}
    for i = 1, #points do indices[i] = i end
    local i, skipped = 1, 0
    while #indices >= 3 do
        local n = #indices
        if not check(2 * n) then return end
        if not _IsEar(points, indices, i) then
            skipped = skipped + 1
            if skipped == n then return end
            i = i % n + 1
        else
            local a, b, c = indices[(i - 2) % n + 1], indices[i], indices[i % n + 1]
            table.remove(indices, i)
            i, skipped = (i - 1) % #indices + 1, 0
            local d = indices[i % #indices + 1]
            if n > 3 and _Cross(points[b], points[c], points[d]) > 0 and _Cross(points[d], points[a], points[b]) > 0
                and _IsEar(points, indices, i) then
                mesh[#mesh + 1] = {b, c, d, a}
                table.remove(indices, i)
                i = (i - 1) % #indices + 1
            else
                mesh[#mesh + 1] = {a, b, c, c}
            end
        end
    end
    return mesh
end

-- Only explore an edge when there is actually empty ground along it. Gift wrapping
-- also skips intermediate spawns on a straight, fully occupied edge.
local function _HasGap(unique, hull, sx, sy, radius)
    local limit = (radius * 0.80)^2
    local prev = hull[#hull]
    for _, point in ipairs(hull) do
        local dx, dy = (point.x - prev.x) * sx, (point.y - prev.y) * sy
        if dx * dx + dy * dy > 4 * radius * radius then
            local x, y = (point.x + prev.x) / 2, (point.y + prev.y) / 2
            local empty = true
            for _, p in ipairs(unique) do
                local px, py = (p.x - x) * sx, (p.y - y) * sy
                if px * px + py * py < limit then empty = false; break end
            end
            if empty then return true end
        end
        prev = point
    end
    return false
end

-- Square of the distance to the nearest outline segment. A single close edge can rule
-- out a candidate. The diagonal between two fill pieces is never part of the boundary.
local function _ClearanceSquared(ring, x, y, minimum)
    local nearest, a = math.huge, ring[#ring]
    for _, b in ipairs(ring) do
        local dx, dy = b.x - a.x, b.y - a.y
        local px, py = x - a.x, y - a.y
        local t = (px * dx + py * dy) / (dx * dx + dy * dy)
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local ex, ey = px - t * dx, py - t * dy
        local distance = ex * ex + ey * ey
        if distance <= minimum then return 0 end
        if distance < nearest then nearest = distance end
        a = b
    end
    return nearest
end

-- Approximate the largest inscribed circle in yards, once per accepted outline.
local function _PlaceMarker(ring, mesh, cx, cy, span, check)
    local function _Score(x, y, minimum)
        -- Half a span from the centroid, a candidate needs about 1% more clearance to win.
        local weight = 1 + ((x - cx)^2 + (y - cy)^2) / (10 * span * span)
        local distance = _ClearanceSquared(ring, x, y, minimum * weight)
        if distance > 0 and _Contains(ring, x, y) then return distance / weight end
        return 0
    end

    -- The centroid may be in a bay. Each convex fill piece gives us an interior sample,
    -- including on narrow arms that a coarse grid could miss.
    local bestX, bestY, bestScore = cx, cy, _Score(cx, cy, 0)
    local nextX, nextY, nextScore = nil, nil, 0
    for _, piece in ipairs(mesh) do
        local a, b, c, d = ring[piece[1]], ring[piece[2]], ring[piece[3]], ring[piece[4]]
        local x, y
        if c == d then
            x, y = (a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3
        else
            x, y = (a.x + b.x + c.x + d.x) / 4, (a.y + b.y + c.y + d.y) / 4
        end
        local score = _Score(x, y, nextScore)
        if score > bestScore then
            nextX, nextY, nextScore = bestX, bestY, bestScore
            bestX, bestY, bestScore = x, y, score
        elseif score > nextScore then
            nextX, nextY, nextScore = x, y, score
        end
        if not check(#ring) then return end
    end
    if bestScore == 0 then return end

    -- Refine only the winner. Nearby samples in the same bend would crowd out the alternative.
    local step = span / 12
    for _ = 1, 4 do
        local x, y = bestX, bestY
        for i = -1, 1 do
            for j = -1, 1 do
                if i ~= 0 or j ~= 0 then
                    local px, py = x + i * step, y + j * step
                    local score = _Score(px, py, bestScore)
                    if score > bestScore then bestX, bestY, bestScore = px, py, score end
                end
            end
        end
        if not check(#ring * 8) then return end
        step = step / 2
    end
    -- Skip near-duplicates inside the primary spot's own clearance radius.
    if nextScore >= bestScore * MIN_ALTERNATE_CLEARANCE^2 and (nextX - bestX)^2 + (nextY - bestY)^2 >= bestScore then
        return bestX, bestY, nextX, nextY
    end
    return bestX, bestY
end

local function _DistanceSquared(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return dx * dx + dy * dy
end

-- A circle covering all three corners covers the whole triangle. Bisect its longest
-- side when several spawns share coverage. If the limit is reached, decline the join.
local function _Covered(a, b, c, points, radius, depth, check)
    if not check(#points) then return false end
    -- Points are sorted by x. A covering circle must reach both extreme vertices.
    local left, right = max(a.x, b.x, c.x) - radius, min(a.x, b.x, c.x) + radius
    if left <= right then
        local limit = radius * radius
        for _, p in ipairs(points) do
            if p.x > right then break end
            if p.x >= left and _DistanceSquared(p, a) <= limit and _DistanceSquared(p, b) <= limit and _DistanceSquared(p, c) <= limit then
                return true
            end
        end
    end
    if depth == 0 then return false end
    local ab, bc, ca = _DistanceSquared(a, b), _DistanceSquared(b, c), _DistanceSquared(c, a)
    if bc > ab and bc >= ca then
        a, c = c, a
    elseif ca > ab then
        b, c = c, b
    end
    local mid = {x = (a.x + b.x) / 2, y = (a.y + b.y) / 2}
    return _Covered(a, mid, c, points, radius, depth - 1, check) and _Covered(mid, b, c, points, radius, depth - 1, check)
end

local function _CoveredMesh(ring, mesh, points, distance, check)
    for _, piece in ipairs(mesh) do
        local a, b, c, d = ring[piece[1]], ring[piece[2]], ring[piece[3]], ring[piece[4]]
        if not _Covered(a, b, d, points, distance, MAX_COVERAGE_DEPTH, check) then return false end
        if c ~= d and not _Covered(b, c, d, points, distance, MAX_COVERAGE_DEPTH, check) then return false end
    end
    return true
end

---Try a tighter single ring. Set the outline, fill and marker together only on success.
---The caller uses its ordinary convex pipeline for all other clusters.
---@param cluster PolygonCluster
---@param unique PolygonSpawnPoint[] Distinct positions in map x,y order.
---@param hull PolygonSpawnPoint[]
---@param areaCutoff number Squared map percentages.
---@param concavity number Strength above 0 and up to 100.
---@param check fun(cost: number): boolean
---@param connectionDistance? number Present only when trying a join, in yards.
function PolygonConcavity.Fit(cluster, unique, hull, areaCutoff, concavity, check, connectionDistance)
    local n = #unique
    if n < 6 or n > PolygonConcavity.MAX_SPAWNS then return end
    local sx, sy, span = _Scales(unique, cluster.worldBounds)
    if sx <= 0 or sy <= 0 then return end
    -- Estimate spacing from the number of distinct spawns across the cluster. Sparse clusters
    -- need larger circles to stay connected. Ignore small gaps even in dense clusters.
    local radius = span * max(0.17, 0.82 / sqrt(n))
    -- A long shoreline needs a narrower trace than an isolated patch of the same extent.
    if connectionDistance then radius = max(40, min(90, span / 10)) end
    local hullArea2, previous = 0, hull[#hull]
    for _, point in ipairs(hull) do
        hullArea2 = hullArea2 + _Cross(hull[1], previous, point)
        previous = point
    end
    -- A gap needs at least one uncovered hull edge. Leave small and borderline areas to the
    -- existing spline and its area cutoff. Gift wrapping and the outer walk wind oppositely.
    hullArea2 = math.abs(hullArea2)
    if hullArea2 <= 3 * areaCutoff or not _HasGap(unique, hull, sx, sy, radius) then return end

    local points, origin = {}, unique[1]
    for i, p in ipairs(unique) do
        points[i] = {x = (p.x - origin.x) * sx, y = (p.y - origin.y) * sy}
    end
    -- Narrow the drawn margin without shrinking the circles that keep the arms connected.
    -- At 50 the margin is the original 39% of the radius. At 100 it is 26%.
    local padding = radius * (0.26 * (2 - concavity / 100))
    local ring = _Trace(points, radius, padding, check)
    if not ring or #ring < 4 or #ring > MAX_VERTICES then return end
    local twiceArea, sumX, sumY = 0, 0, 0
    previous = ring[#ring]
    for _, p in ipairs(ring) do
        local cross = previous.x * p.y - p.x * previous.y
        twiceArea = twiceArea + cross
        sumX, sumY = sumX + (previous.x + p.x) * cross, sumY + (previous.y + p.y) * cross
        previous = p
    end
    -- Only pay for a mesh when it removes a meaningful amount of empty ground.
    if twiceArea <= 0 or twiceArea >= 0.96 * hullArea2 * sx * sy then return end
    if not _Simple(ring, check) then return end
    for _, p in ipairs(points) do
        if not check(#ring) or not _Contains(ring, p.x, p.y) then return end
    end
    local mesh = _Mesh(ring, check)
    if not mesh then return end
    if connectionDistance and not _CoveredMesh(ring, mesh, points, connectionDistance, check) then return end

    local x, y, altX, altY = _PlaceMarker(ring, mesh, sumX / (3 * twiceArea), sumY / (3 * twiceArea), span, check)
    if not x then return end
    for _, p in ipairs(ring) do
        p.x, p.y = origin.x + p.x / sx, origin.y + p.y / sy
    end
    cluster.x, cluster.y = origin.x + x / sx, origin.y + y / sy
    if altX then cluster.alternate = {x = origin.x + altX / sx, y = origin.y + altY / sy} end
    cluster.outline, cluster.mesh = ring, mesh
end
