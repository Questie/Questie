---@class PolygonConnections
local PolygonConnections = QuestieLoader:CreateModule("PolygonConnections")

---@type PolygonConcavity
local PolygonConcavity = QuestieLoader:ImportModule("PolygonConcavity")

local floor = math.floor

-- Remove visited points as we go. The seed is already in the queue.
local function _VisitCell(cell, point, limit, queue, labels, component, check)
    for k = #cell, 1, -1 do
        local other = cell[k]
        local dx, dy = point.worldX - other.worldX, point.worldY - other.worldY
        if dx * dx + dy * dy <= limit then
            cell[k] = cell[#cell]
            cell[#cell] = nil
            if not labels[other] then
                labels[other] = component
                queue[#queue + 1] = other
            end
        end
        if not check(1) then return end
    end
    return true
end

-- Each cell is one link wide. All reachable neighbors are in the surrounding nine cells.
local function _Flood(seed, cells, distance, labels, component, check)
    local queue = {seed}
    labels[seed] = component
    for _, point in ipairs(queue) do
        local x, y = floor(point.worldX / distance), floor(point.worldY / distance)
        for i = x - 1, x + 1 do
            local column = cells[i]
            if column then
                for j = y - 1, y + 1 do
                    local cell = column[j]
                    if cell and not _VisitCell(cell, point, distance * distance, queue, labels, component, check) then return end
                end
            end
        end
        if not check(9) then return end
    end
    return true
end

-- A short link between two blobs isn't enough. Every spawn in both original groups
-- must be reachable, or the join could leave a detached part of a group behind.
local function _Components(groups, areas, distance, check)
    local cells, labels, components = {}, {}, {}
    for i, members in ipairs(groups) do
        if areas[i].outline then
            for _, p in ipairs(members) do
                local x, y = floor(p.worldX / distance), floor(p.worldY / distance)
                local column = cells[x] or {}
                local cell = column[y] or {}
                cells[x], column[y] = column, cell
                cell[#cell + 1] = p
                if not check(1) then return end
            end
        end
    end
    for i, members in ipairs(groups) do
        if areas[i].outline then
            local first
            for _, p in ipairs(members) do
                local component = labels[p]
                if not component then
                    component = {}
                    components[#components + 1] = component
                    if not _Flood(p, cells, distance, labels, component, check) then return end
                end
                first = first or component
                if component ~= first then first.partial, component.partial = true, true end
                if not check(1) then return end
            end
            first[#first + 1] = i
        end
    end
    return components
end

local function _Area(ring)
    local twiceArea, a = 0, ring[#ring]
    for _, b in ipairs(ring) do
        twiceArea = twiceArea + a.x * b.y - a.y * b.x
        a = b
    end
    return math.abs(twiceArea) / 2
end

local function _Bounds(points)
    local left, top, right, bottom = points[1].x, points[1].y, points[1].x, points[1].y
    for _, p in ipairs(points) do
        left, right = math.min(left, p.x), math.max(right, p.x)
        top, bottom = math.min(top, p.y), math.max(bottom, p.y)
    end
    return left, top, right, bottom
end

-- False rejects just this proposal. Nil cancels the entire objective build.
local function _TryJoin(component, areas, groups, removed, build, check)
    local members, sources, area = {}, {}, 0
    for _, index in ipairs(component) do
        sources[index] = true
        area = area + _Area(areas[index].outline)
        for _, point in ipairs(groups[index]) do
            members[#members + 1] = point
            if not check(1) then return end
        end
    end
    local joined = build(members)
    if not joined then return end
    if not joined.mesh or _Area(joined.outline) > 1.5 * area then return false end

    local left, top, right, bottom = _Bounds(joined.outline)
    for i, other in ipairs(areas) do
        if not sources[i] and not removed[i] then
            local x1, y1, x2, y2 = other.x, other.y, other.x, other.y
            if other.outline then x1, y1, x2, y2 = _Bounds(other.outline) end
            if left <= x2 and right >= x1 and top <= y2 and bottom >= y1 then
                local hits = PolygonConcavity.Intersects(joined.outline, other, check)
                if hits == nil then return end
                if hits then return false end
            end
        end
        if not check(1) then return end
    end
    return joined
end

---Join whole areas inside one objective, map, instance and spawn type. Keep the
---original order and first representative. A rejected fit leaves every source intact.
---@param groups PolygonSpawnPoint[][]
---@param areas PolygonCluster[]
---@param distance number Maximum link in yards.
---@param build fun(members: PolygonSpawnPoint[]): PolygonCluster?
---@param check fun(cost: number): boolean
---@return PolygonCluster[]? nil on cancellation
function PolygonConnections.Join(groups, areas, distance, build, check)
    local components = _Components(groups, areas, distance, check)
    if not components then return end
    local removed = {}
    for _, component in ipairs(components) do
        if not component.partial and #component > 1 then
            local joined = _TryJoin(component, areas, groups, removed, build, check)
            if joined == nil then return end
            if joined then
                areas[component[1]] = joined
                for i = 2, #component do removed[component[i]] = true end
            end
        end
        if not check(1) then return end
    end
    local result = {}
    for i, area in ipairs(areas) do
        if not removed[i] then result[#result + 1] = area end
    end
    return result
end
