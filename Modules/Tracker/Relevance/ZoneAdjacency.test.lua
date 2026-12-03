dofile("setupTests.lua")

describe("ZoneAdjacency", function()
    ---@type ZoneAdjacency
    local ZoneAdjacency
    local ZoneDB, ThreadLib, ZoneBorderCorrections
    local originalCMap, originalGetAreaId, originalThread, originalGetDungeonLocation
    -- The entrances ZoneDB lists for two dungeons: The Deadmines in Westfall, and the Deeprun Tram, whose stations are in
    -- Stormwind City and Ironforge.
    local dungeonEntrances = {
        [1581] = {{40, 42.5, 71.7}},
        [2257] = {{1519, 67.6, 4.1}, {1537, 84.1, 53.1}},
    }

    local CONTINENT = 1
    -- Zone maps of the test continent and the areas ZoneDB knows them as.
    local WEST, EAST, SOUTH, SOUTH_WEST, ISLAND, UNKNOWN_TO_ZONE_DB = 101, 102, 103, 104, 105, 106
    -- ZoneDB knows continents as areas too, so only the map type keeps the sea from bordering every coast.
    local areaIds = {[WEST] = 11, [EAST] = 12, [SOUTH] = 13, [SOUTH_WEST] = 14, [ISLAND] = 15, [CONTINENT] = 10074}

    -- WEST and EAST share a side, and so do EAST and SOUTH. WEST and SOUTH touch only at a corner, SOUTH and
    -- SOUTH_WEST only at the opposite kind of corner. ISLAND is surrounded by sea. "???" is missing from ZoneDB.
    --
    --   0    0.4   0.8  0.9  1
    --   +-----+-----+--------+ 0
    --   |WEST |EAST |  sea   |
    --   +-----+-----+        | 0.4
    --   | ??? |SOUTH|        |
    --   +-----+-----+        | 0.6
    --   |SOUTH|              |
    --   |WEST |    sea       |
    --   +-----+          +---+ 0.8 / 0.9
    --   |      sea       |ISL|
    --   +----------------+---+ 1
    local function _GetMapInfoAtPosition(_, x, y)
        local zone
        if x >= 0.9 and y >= 0.9 then
            zone = ISLAND
        elseif y < 0.4 and x < 0.4 then
            zone = WEST
        elseif y < 0.4 and x < 0.8 then
            zone = EAST
        elseif y < 0.6 and x < 0.4 then
            zone = UNKNOWN_TO_ZONE_DB
        elseif y < 0.6 and x < 0.8 then
            zone = SOUTH
        elseif y < 0.8 and x < 0.4 then
            zone = SOUTH_WEST
        end

        if zone then
            return {mapID = zone, mapType = Enum.UIMapType.Zone}
        end
        return {mapID = CONTINENT, mapType = Enum.UIMapType.Continent}
    end

    ---Runs the build to its end like ThreadLib does, one resume per frame.
    ---@return number resumeCount
    local function _BuildContinent()
        local thread = coroutine.create(function()
            ZoneAdjacency.BuildContinent(CONTINENT)
        end)
        local resumeCount = 0
        while coroutine.status(thread) ~= "dead" do
            assert(coroutine.resume(thread))
            resumeCount = resumeCount + 1
        end
        return resumeCount
    end

    before_each(function()
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        ThreadLib = QuestieLoader:ImportModule("ThreadLib")
        ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")
        ZoneBorderCorrections.IsImpassable = function() return false end
        ZoneBorderCorrections.AreLinked = function() return false end
        originalCMap, originalGetAreaId, originalThread = _G.C_Map, ZoneDB.GetAreaIdByUiMapId, ThreadLib.Thread
        originalGetDungeonLocation = ZoneDB.GetDungeonLocation
        ZoneDB.GetDungeonLocation = function(_, areaId) return dungeonEntrances[areaId] end

        _G.C_Map = {
            GetMapInfoAtPosition = _GetMapInfoAtPosition,
            GetBestMapForUnit = function() return WEST end,
            GetMapInfo = function(uiMapId)
                if uiMapId == CONTINENT then
                    return {mapType = Enum.UIMapType.Continent, parentMapID = 0}
                elseif uiMapId == 0 then
                    return {mapType = Enum.UIMapType.World, parentMapID = 0}
                end
                return {mapType = Enum.UIMapType.Zone, parentMapID = CONTINENT}
            end,
        }
        ZoneDB.GetAreaIdByUiMapId = function(_, uiMapId)
            return areaIds[uiMapId] or error("No AreaId found for UiMapId: " .. uiMapId)
        end
        -- Runs the thread to its end at once, then reports it done.
        ThreadLib.Thread = spy.new(function(threadFunction, _, _, callbackFunction)
            local thread = coroutine.create(threadFunction)
            while coroutine.status(thread) ~= "dead" do
                assert(coroutine.resume(thread))
            end
            if callbackFunction then
                callbackFunction()
            end
        end)

        dofile("Modules/Tracker/Relevance/ZoneAdjacency.lua")
        ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
    end)

    after_each(function()
        _G.C_Map = originalCMap
        ZoneDB.GetAreaIdByUiMapId = originalGetAreaId
        ZoneDB.GetDungeonLocation = originalGetDungeonLocation
        ThreadLib.Thread = originalThread
    end)

    describe("BuildContinent", function()
        it("knows no borders before a continent is built", function()
            assert.is_false(ZoneAdjacency.AreNeighbours(11, 12))
            assert.is_false(ZoneAdjacency.KnowsNeighboursOf(11))
        end)

        it("makes zones that share a side neighbours of each other", function()
            _BuildContinent()

            assert.is_true(ZoneAdjacency.AreNeighbours(11, 12))
            assert.is_true(ZoneAdjacency.AreNeighbours(12, 11))
            assert.is_true(ZoneAdjacency.AreNeighbours(12, 13))
            assert.is_true(ZoneAdjacency.AreNeighbours(13, 12))
        end)

        it("makes zones that only touch at a corner neighbours, in both diagonal directions", function()
            _BuildContinent()

            assert.is_true(ZoneAdjacency.AreNeighbours(11, 13))
            assert.is_true(ZoneAdjacency.AreNeighbours(13, 14))
        end)

        it("does not make zones neighbours that do not touch", function()
            _BuildContinent()

            assert.is_false(ZoneAdjacency.AreNeighbours(11, 14))
            assert.is_false(ZoneAdjacency.AreNeighbours(12, 14))
            assert.is_false(ZoneAdjacency.AreNeighbours(11, 11))
        end)

        it("does not make zones neighbours across the sea, or neighbours of the continent itself", function()
            _BuildContinent()

            for _, zoneId in ipairs({11, 12, 13, 14}) do
                assert.is_false(ZoneAdjacency.AreNeighbours(15, zoneId))
                assert.is_false(ZoneAdjacency.AreNeighbours(zoneId, 10074))
            end
        end)

        it("leaves out a border nobody walks across, and keeps the other borders of both zones", function()
            ZoneBorderCorrections.IsImpassable = function(zoneIdA, zoneIdB)
                return (zoneIdA == 11 and zoneIdB == 12) or (zoneIdA == 12 and zoneIdB == 11)
            end

            _BuildContinent()

            assert.is_false(ZoneAdjacency.AreNeighbours(11, 12))
            assert.is_false(ZoneAdjacency.AreNeighbours(12, 11))
            assert.is_true(ZoneAdjacency.AreNeighbours(11, 13))
            assert.is_true(ZoneAdjacency.AreNeighbours(12, 13))
        end)

        it("makes zones a boat links neighbours across the sea, also before their continent is built", function()
            ZoneBorderCorrections.AreLinked = function(zoneIdA, zoneIdB)
                return (zoneIdA == 11 and zoneIdB == 15) or (zoneIdA == 15 and zoneIdB == 11)
            end

            assert.is_true(ZoneAdjacency.AreNeighbours(11, 15))
            assert.is_true(ZoneAdjacency.AreNeighbours(15, 11))
            assert.is_false(ZoneAdjacency.KnowsNeighboursOf(11))
        end)

        it("makes the destination of a portal that leads one way next door to where it starts only", function()
            ZoneBorderCorrections.AreLinked = function(fromZoneId, toZoneId)
                return fromZoneId == 11 and toZoneId == 15
            end

            assert.is_true(ZoneAdjacency.AreNeighbours(11, 15))
            assert.is_false(ZoneAdjacency.AreNeighbours(15, 11))
        end)

        it("makes the zones of a dungeon's entrances next door from inside the dungeon, not the other way round", function()
            local DEADMINES, WESTFALL, ELWYNN = 1581, 40, 12

            assert.is_true(ZoneAdjacency.AreNeighbours(DEADMINES, WESTFALL))
            assert.is_false(ZoneAdjacency.AreNeighbours(WESTFALL, DEADMINES))
            assert.is_false(ZoneAdjacency.AreNeighbours(DEADMINES, ELWYNN))
        end)

        it("makes every zone with an entrance of a dungeon next door, as both stations of the Deeprun Tram", function()
            local DEEPRUN_TRAM, STORMWIND_CITY, IRONFORGE = 2257, 1519, 1537

            assert.is_true(ZoneAdjacency.AreNeighbours(DEEPRUN_TRAM, STORMWIND_CITY))
            assert.is_true(ZoneAdjacency.AreNeighbours(DEEPRUN_TRAM, IRONFORGE))
        end)

        it("knows the borders of every zone it found, also of one without neighbours", function()
            _BuildContinent()

            for _, zoneId in ipairs({11, 12, 13, 14, 15}) do
                assert.is_true(ZoneAdjacency.KnowsNeighboursOf(zoneId))
            end
            assert.is_false(ZoneAdjacency.KnowsNeighboursOf(99))
        end)

        it("spreads the work over several frames and knows no borders until the last one", function()
            local thread = coroutine.create(function()
                ZoneAdjacency.BuildContinent(CONTINENT)
            end)

            assert(coroutine.resume(thread))

            assert.are.equal("suspended", coroutine.status(thread))
            assert.is_false(ZoneAdjacency.KnowsNeighboursOf(11))
        end)
    end)

    describe("BuildPlayerContinent", function()
        it("builds the continent of the player's zone and reports when it is done", function()
            local onBuilt = spy.new(function() end)

            ZoneAdjacency.BuildPlayerContinent(onBuilt)

            assert.is_true(ZoneAdjacency.AreNeighbours(11, 12))
            assert.spy(onBuilt).was.called(1)
        end)

        it("knows no borders and reports nothing when the build fails", function()
            ThreadLib.Thread = spy.new(function(threadFunction)
                -- ThreadLib reports the error and drops the thread without calling back.
                local thread = coroutine.create(threadFunction)
                coroutine.resume(thread)
            end)
            local onBuilt = spy.new(function() end)

            ZoneAdjacency.BuildPlayerContinent(onBuilt)

            assert.is_false(ZoneAdjacency.KnowsNeighboursOf(11))
            assert.spy(onBuilt).was.not_called()
        end)

        it("builds a continent only once", function()
            local onBuilt = spy.new(function() end)
            ZoneAdjacency.BuildPlayerContinent()

            ZoneAdjacency.BuildPlayerContinent(onBuilt)

            assert.spy(ThreadLib.Thread).was.called(1)
            assert.spy(onBuilt).was.not_called()
        end)

        it("builds nothing while the player's map is unknown", function()
            _G.C_Map.GetBestMapForUnit = function() return nil end

            ZoneAdjacency.BuildPlayerContinent()

            assert.spy(ThreadLib.Thread).was.not_called()
        end)

        it("builds nothing for a map that is not below a continent", function()
            _G.C_Map.GetBestMapForUnit = function() return 0 end

            ZoneAdjacency.BuildPlayerContinent()

            assert.spy(ThreadLib.Thread).was.not_called()
        end)
    end)
end)
