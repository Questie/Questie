-- Corrects the map borders that lazy mode treats as next door (ZoneAdjacency) to how players travel. Some borders run
-- over mountains nobody crosses, and boats, zeppelins and the tram link zones that share no border.
-- The corrections come from data files that the TOC file of each client lists (ZoneBorders/), so a client gets those
-- of its own world. They add up in two chains: Classic, then TBC, then Wrath (and Forever's own on top of Classic),
-- and, as Cataclysm reshaped the world, Cataclysm on its own, then Mists. A later file can take back a route.
---@class ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:CreateModule("ZoneBorderCorrections")

-- Each pair in both directions.
---@type table<AreaId, table<AreaId, true>>
local impassable = {}
-- The zones one step of travel away from a zone: by a route both ways, or a portal that leads from it.
---@type table<AreaId, table<AreaId, true>>
local reachable = {}

---@param zoneIdsByZoneId table<AreaId, table<AreaId, true>>
---@param fromZoneId AreaId
---@param toZoneId AreaId
---@param isSet true?
local function _Set(zoneIdsByZoneId, fromZoneId, toZoneId, isSet)
    zoneIdsByZoneId[fromZoneId] = zoneIdsByZoneId[fromZoneId] or {}
    zoneIdsByZoneId[fromZoneId][toZoneId] = isSet
end

---@param zoneIdsByZoneId table<AreaId, table<AreaId, true>>
---@param zoneIdA AreaId?
---@param zoneIdB AreaId?
---@return boolean
local function _Contains(zoneIdsByZoneId, zoneIdA, zoneIdB)
    local zoneIds = zoneIdsByZoneId[zoneIdA]
    return zoneIds ~= nil and zoneIds[zoneIdB] == true
end

---Adds map borders nobody walks across, like a mountain ridge. For the data files in ZoneBorders/.
---@param zonePairs AreaId[][]
function ZoneBorderCorrections.AddImpassableBorders(zonePairs)
    for _, zonePair in ipairs(zonePairs) do
        _Set(impassable, zonePair[1], zonePair[2], true)
        _Set(impassable, zonePair[2], zonePair[1], true)
    end
end

---Adds zones one step of travel apart both ways: a boat, zeppelin, tram or portal in each direction, or a walk where
---the map shows no border. For the data files in ZoneBorders/.
---@param zonePairs AreaId[][]
function ZoneBorderCorrections.AddTravelLinks(zonePairs)
    for _, zonePair in ipairs(zonePairs) do
        _Set(reachable, zonePair[1], zonePair[2], true)
        _Set(reachable, zonePair[2], zonePair[1], true)
    end
end

---Adds portals that lead one way: the second zone is one step from the first, not the first from the second. For the
---data files in ZoneBorders/.
---@param zonePairs AreaId[][] Each as {from, to}.
function ZoneBorderCorrections.AddOneWayLinks(zonePairs)
    for _, zonePair in ipairs(zonePairs) do
        _Set(reachable, zonePair[1], zonePair[2], true)
    end
end

---Takes back routes a client before this one had, both ways. For the data files in ZoneBorders/ that follow the file
---which added them.
---@param zonePairs AreaId[][]
function ZoneBorderCorrections.RemoveTravelLinks(zonePairs)
    for _, zonePair in ipairs(zonePairs) do
        _Set(reachable, zonePair[1], zonePair[2], nil)
        _Set(reachable, zonePair[2], zonePair[1], nil)
    end
end

---Whether two zones share a border on the map that nobody walks across.
---@param zoneIdA AreaId?
---@param zoneIdB AreaId?
---@return boolean
function ZoneBorderCorrections.IsImpassable(zoneIdA, zoneIdB)
    return _Contains(impassable, zoneIdA, zoneIdB)
end

---Whether a route leads from one zone to the other in one step: a boat, zeppelin, tram or portal, or a walk where the
---map shows no border.
---@param fromZoneId AreaId?
---@param toZoneId AreaId?
---@return boolean
function ZoneBorderCorrections.AreLinked(fromZoneId, toZoneId)
    return _Contains(reachable, fromZoneId, toZoneId)
end
