-- Knows which zones share a border, so the tracker can tell quests in the next zone from quests far away.
-- The client has no such list. It is built by asking which zone lies at each point of a grid over the continent map,
-- then corrected to how players travel (ZoneBorderCorrections).
---@class ZoneAdjacency
local ZoneAdjacency = QuestieLoader:CreateModule("ZoneAdjacency")

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

-- Grid points per continent edge. Measured on Forever (1.60.1): together with comparing diagonal points, 100 finds
-- every border a grid of 400 finds, including zones that only touch at a corner like Duskwood and Redridge Mountains.
local GRID_SIZE = 100
-- One continent takes about 25 ms in total, so this spreads it over about ten frames.
local ROWS_PER_FRAME = 10

---@type table<AreaId, table<AreaId, true>>
local neighboursByZoneId = {}
-- Zones of the continents that are built to the end. Only for these is "no border" known rather than not found yet.
---@type table<AreaId, true>
local builtZoneIds = {}
-- Continents whose build has started. A build that failed is not started again in the same session.
---@type table<UiMapId, true>
local startedContinents = {}

---@param zoneIdA AreaId?
---@param zoneIdB AreaId?
local function _AddBorder(zoneIdA, zoneIdB)
    if (not zoneIdA) or (not zoneIdB) or zoneIdA == zoneIdB or ZoneBorderCorrections.IsImpassable(zoneIdA, zoneIdB) then
        return
    end

    neighboursByZoneId[zoneIdA] = neighboursByZoneId[zoneIdA] or {}
    neighboursByZoneId[zoneIdB] = neighboursByZoneId[zoneIdB] or {}
    neighboursByZoneId[zoneIdA][zoneIdB] = true
    neighboursByZoneId[zoneIdB][zoneIdA] = true
end

---@param uiMapId UiMapId
---@return AreaId? zoneId Nil for a map that ZoneDB cannot match to an area.
local function _GetAreaId(uiMapId)
    -- GetAreaIdByUiMapId raises an error for a map it does not know. One unknown zone must not lose the whole continent.
    local found, areaIdOrError = pcall(ZoneDB.GetAreaIdByUiMapId, ZoneDB, uiMapId)
    if not found then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[ZoneAdjacency] No area for zone map", uiMapId, areaIdOrError)
        return nil
    end
    return areaIdOrError
end

---The continent a map belongs to.
---@param uiMapId UiMapId?
---@return UiMapId? continentUiMapId Nil when the map is not below a continent, like the world map.
local function _GetContinent(uiMapId)
    local mapInfo = uiMapId and C_Map.GetMapInfo(uiMapId)
    while mapInfo and mapInfo.mapType > Enum.UIMapType.Continent do
        uiMapId = mapInfo.parentMapID
        mapInfo = C_Map.GetMapInfo(uiMapId)
    end

    if mapInfo and mapInfo.mapType == Enum.UIMapType.Continent then
        return uiMapId
    end
    return nil
end

---Whether a zone holds an entrance of a dungeon, which ZoneDB knows for every dungeon.
---@param dungeonZoneId AreaId?
---@param zoneId AreaId?
---@return boolean
local function _HasEntranceOf(zoneId, dungeonZoneId)
    local entrances = ZoneDB:GetDungeonLocation(dungeonZoneId)
    if not entrances then
        return false
    end
    for _, entrance in ipairs(entrances) do
        if entrance[1] == zoneId then
            return true
        end
    end
    return false
end

---Whether a zone is next door to another: they share a border on the map that players walk across, or a boat,
---zeppelin, tram or portal leads from the one to the other, also across continents. A portal that leads one way makes
---its destination next door to where it starts, not the other way round. A dungeon has no border on the map: from
---inside it, the zones of its entrances are next door, as Westfall to The Deadmines and Stormwind City and Ironforge
---to the Deeprun Tram, which ZoneDB lists among the dungeons. Not the other way round: from those zones the dungeon is
---a place of its own. A border on the map is not known while its continent is not built, which KnowsNeighboursOf
---tells apart.
---@param fromZoneId AreaId? Where the player is.
---@param toZoneId AreaId?
---@return boolean
function ZoneAdjacency.AreNeighbours(fromZoneId, toZoneId)
    local neighbours = neighboursByZoneId[fromZoneId]
    return (neighbours ~= nil and neighbours[toZoneId] == true) or ZoneBorderCorrections.AreLinked(fromZoneId, toZoneId)
        or _HasEntranceOf(toZoneId, fromZoneId)
end

---Whether the borders of the zone are known: its continent is built to the end.
---@param zoneId AreaId?
---@return boolean
function ZoneAdjacency.KnowsNeighboursOf(zoneId)
    return builtZoneIds[zoneId] == true
end

---Finds the borders of every zone on one continent.
---This yields between rows of the grid, so it has to run inside a ThreadLib thread.
---@param continentUiMapId UiMapId
function ZoneAdjacency.BuildContinent(continentUiMapId)
    -- Checked in a running Forever client (1.60.1). The other Classic clients ship C_Map.GetMapInfoAtPosition
    -- in their shared FrameXML, but have not been run with this yet.
    ---@type table<UiMapId, AreaId|false>
    local zoneIdByUiMapId = {}

    ---@type table<number, AreaId|false>?
    local rowAbove
    for rowIndex = 0, GRID_SIZE do
        ---@type table<number, AreaId|false>
        local row = {}
        for columnIndex = 0, GRID_SIZE do
            -- Open sea and unmapped land belong to the continent map itself, which is not a zone.
            local mapInfo = C_Map.GetMapInfoAtPosition(continentUiMapId, columnIndex / GRID_SIZE, rowIndex / GRID_SIZE)
            local zoneId = false
            if mapInfo and mapInfo.mapType == Enum.UIMapType.Zone then
                zoneId = zoneIdByUiMapId[mapInfo.mapID]
                if zoneId == nil then
                    zoneId = _GetAreaId(mapInfo.mapID) or false
                    zoneIdByUiMapId[mapInfo.mapID] = zoneId
                end
            end
            row[columnIndex] = zoneId

            -- Compare with the points already visited: left, and the three above. The diagonals catch corner contacts.
            if zoneId then
                _AddBorder(zoneId, row[columnIndex - 1])
                if rowAbove then
                    _AddBorder(zoneId, rowAbove[columnIndex - 1])
                    _AddBorder(zoneId, rowAbove[columnIndex])
                    _AddBorder(zoneId, rowAbove[columnIndex + 1])
                end
            end
        end
        rowAbove = row

        if rowIndex % ROWS_PER_FRAME == ROWS_PER_FRAME - 1 then
            coroutine.yield()
        end
    end

    for _, zoneId in pairs(zoneIdByUiMapId) do
        if zoneId then
            builtZoneIds[zoneId] = true
        end
    end
end

---Builds the borders of the player's continent in the background, once per continent and session.
---@param onBuilt fun()? Runs when this call started a build and it finished. It does not run when the build of
---that continent was started earlier, failed, or when the player's continent cannot be determined, as in a dungeon.
function ZoneAdjacency.BuildPlayerContinent(onBuilt)
    local continentUiMapId = _GetContinent(C_Map.GetBestMapForUnit("player"))
    if (not continentUiMapId) or startedContinents[continentUiMapId] then
        return
    end

    startedContinents[continentUiMapId] = true
    ThreadLib.Thread(function()
        ZoneAdjacency.BuildContinent(continentUiMapId)
    end, 0, "Error building the zone borders of continent " .. continentUiMapId, onBuilt, nil, "ZoneAdjacency.BuildContinent")
end
