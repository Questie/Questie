dofile("setupTests.lua")

describe("ZoneBorderCorrections", function()
    ---@type ZoneBorderCorrections
    local ZoneBorderCorrections

    local WETLANDS, IRONFORGE, ELWYNN_FOREST, WESTFALL, STORMWIND_CITY, DARKSHORE = 11, 1537, 12, 40, 1519, 148
    local BLASTED_LANDS, THE_JADE_FOREST, DEEPRUN_TRAM = 4, 5785, 2257
    local MODULE = "Modules\\Tracker\\Relevance\\ZoneBorderCorrections.lua"
    local DATA_FOLDER = "Modules\\Tracker\\Relevance\\ZoneBorders\\"

    -- The data files each client's TOC file lists, in their order: two chains that add up.
    local DATA_FILES_BY_TOC = {
        ["Questie_Vanilla.toc"] = {"classicZoneBorders.lua"},
        ["Questie_TBC.toc"] = {"classicZoneBorders.lua", "tbcZoneBorders.lua"},
        ["Questie_Wrath.toc"] = {"classicZoneBorders.lua", "tbcZoneBorders.lua", "wrathZoneBorders.lua"},
        ["Questie_Forever.toc"] = {"classicZoneBorders.lua", "foreverZoneBorders.lua"},
        ["Questie_Cata.toc"] = {"cataZoneBorders.lua"},
        ["Questie_Mists.toc"] = {"cataZoneBorders.lua", "mistsZoneBorders.lua"},
    }

    ---@param tocPath string A file as a TOC file lists it, with backslashes.
    local function _Load(tocPath)
        dofile((tocPath:gsub("\\", "/")))
    end

    ---Loads the module afresh with the data files of a client, as its TOC file does.
    local function _LoadClient(tocPath)
        _Load(MODULE)
        ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")
        for _, dataFile in ipairs(DATA_FILES_BY_TOC[tocPath]) do
            _Load(DATA_FOLDER .. dataFile)
        end
    end

    before_each(function()
        _Load(MODULE)
        ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")
    end)

    describe("the module", function()
        it("corrects nothing until a data file adds to it", function()
            assert.is_false(ZoneBorderCorrections.IsImpassable(WETLANDS, IRONFORGE))
            assert.is_false(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, IRONFORGE))
        end)

        it("knows an added impassable border from either side, and links nothing by it", function()
            ZoneBorderCorrections.AddImpassableBorders({{1, 2}})

            assert.is_true(ZoneBorderCorrections.IsImpassable(1, 2))
            assert.is_true(ZoneBorderCorrections.IsImpassable(2, 1))
            assert.is_false(ZoneBorderCorrections.AreLinked(1, 2))
            assert.is_false(ZoneBorderCorrections.IsImpassable(1, 3))
        end)

        it("links added zones from either side, and leaves them passable", function()
            ZoneBorderCorrections.AddTravelLinks({{1, 2}})

            assert.is_true(ZoneBorderCorrections.AreLinked(1, 2))
            assert.is_true(ZoneBorderCorrections.AreLinked(2, 1))
            assert.is_false(ZoneBorderCorrections.IsImpassable(1, 2))
        end)

        it("links a portal that leads one way only from where it starts", function()
            ZoneBorderCorrections.AddOneWayLinks({{1, 2}})

            assert.is_true(ZoneBorderCorrections.AreLinked(1, 2))
            assert.is_false(ZoneBorderCorrections.AreLinked(2, 1))
        end)

        it("takes back a route both ways, and keeps the others", function()
            ZoneBorderCorrections.AddTravelLinks({{1, 2}, {1, 3}})

            ZoneBorderCorrections.RemoveTravelLinks({{2, 1}})

            assert.is_false(ZoneBorderCorrections.AreLinked(1, 2))
            assert.is_false(ZoneBorderCorrections.AreLinked(2, 1))
            assert.is_true(ZoneBorderCorrections.AreLinked(1, 3))
        end)
    end)

    describe("the data files", function()
        it("drop Classic's ridges and link its routes", function()
            _LoadClient("Questie_Vanilla.toc")

            assert.is_true(ZoneBorderCorrections.IsImpassable(WETLANDS, IRONFORGE))
            assert.is_true(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, IRONFORGE))
            -- Into the tram from either city; out of it, its entrances lead (ZoneAdjacency)
            assert.is_true(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, DEEPRUN_TRAM))
            assert.is_true(ZoneBorderCorrections.AreLinked(IRONFORGE, DEEPRUN_TRAM))
            assert.is_false(ZoneBorderCorrections.AreLinked(DEEPRUN_TRAM, STORMWIND_CITY))
            assert.is_true(ZoneBorderCorrections.AreLinked(WETLANDS, DARKSHORE))
            assert.is_false(ZoneBorderCorrections.IsImpassable(ELWYNN_FOREST, WESTFALL))
            assert.is_false(ZoneBorderCorrections.AreLinked(ELWYNN_FOREST, WESTFALL))
        end)

        it("link Forever's own boats only on Forever", function()
            _LoadClient("Questie_Vanilla.toc")
            assert.is_false(ZoneBorderCorrections.AreLinked(DARKSHORE, STORMWIND_CITY))

            _LoadClient("Questie_Forever.toc")
            assert.is_true(ZoneBorderCorrections.AreLinked(DARKSHORE, STORMWIND_CITY))
        end)

        it("move Darkshore's boat from Menethil Harbor to Stormwind Harbor on Wrath", function()
            _LoadClient("Questie_Wrath.toc")

            assert.is_false(ZoneBorderCorrections.AreLinked(WETLANDS, DARKSHORE))
            assert.is_true(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, DARKSHORE))
        end)

        it("give Cataclysm its own world, where a capital's portal leads to the Blasted Lands but not back", function()
            _LoadClient("Questie_Cata.toc")

            assert.is_false(ZoneBorderCorrections.IsImpassable(WETLANDS, IRONFORGE))
            assert.is_true(ZoneBorderCorrections.AreLinked(IRONFORGE, DEEPRUN_TRAM))
            assert.is_true(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, BLASTED_LANDS))
            assert.is_false(ZoneBorderCorrections.AreLinked(BLASTED_LANDS, STORMWIND_CITY))
        end)

        it("add Pandaria to Cataclysm's world on Mists", function()
            _LoadClient("Questie_Mists.toc")

            assert.is_true(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, THE_JADE_FOREST))
            assert.is_true(ZoneBorderCorrections.AreLinked(STORMWIND_CITY, BLASTED_LANDS))
        end)

        it("list every pair once per client, of two different zones, and take back only routes added before", function()
            for tocPath in pairs(DATA_FILES_BY_TOC) do
                local seen, twoWay = {}, {}
                local function _Key(zoneIdA, zoneIdB)
                    return math.min(zoneIdA, zoneIdB) .. ":" .. math.max(zoneIdA, zoneIdB)
                end
                local function _Record(isTwoWay)
                    return function(zonePairs)
                        for _, zonePair in ipairs(zonePairs) do
                            local zoneIdA, zoneIdB = zonePair[1], zonePair[2]
                            assert.are_not.equal(zoneIdA, zoneIdB, tocPath)
                            local key = _Key(zoneIdA, zoneIdB)
                            assert.is_nil(seen[key], tocPath .. " lists twice: " .. key)
                            seen[key] = true
                            twoWay[key] = isTwoWay or nil
                        end
                    end
                end
                _Load(MODULE)
                ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")
                ZoneBorderCorrections.AddImpassableBorders = _Record(false)
                ZoneBorderCorrections.AddTravelLinks = _Record(true)
                ZoneBorderCorrections.AddOneWayLinks = _Record(false)
                ZoneBorderCorrections.RemoveTravelLinks = function(zonePairs)
                    for _, zonePair in ipairs(zonePairs) do
                        local key = _Key(zonePair[1], zonePair[2])
                        assert.is_true(twoWay[key], tocPath .. " takes back a route no file before added: " .. key)
                        seen[key], twoWay[key] = nil, nil
                    end
                end

                for _, dataFile in ipairs(DATA_FILES_BY_TOC[tocPath]) do
                    _Load(DATA_FOLDER .. dataFile)
                end

                assert.is_not_nil(next(seen), tocPath)
            end
        end)
    end)

    describe("the TOC files", function()
        it("loads the route and the relevance sort once on every client", function()
            for tocPath in pairs(DATA_FILES_BY_TOC) do
                local modules = {}
                for line in io.lines(tocPath) do
                    local name = line:match("^Modules\\Tracker\\Relevance\\([%w]+)%.lua$")
                    if name then
                        assert.is_nil(modules[name], tocPath .. " lists " .. name .. " twice")
                        modules[name] = true
                    end
                end
                assert.is_true(modules.ZoneHistory, tocPath)
                assert.is_true(modules.RelevanceSort, tocPath)
            end
        end)

        it("list each client's data files after the module they add to, in their order", function()
            for tocPath, dataFiles in pairs(DATA_FILES_BY_TOC) do
                local listed, moduleLine, lineNumber = {}, nil, 0
                for line in io.lines(tocPath) do
                    lineNumber = lineNumber + 1
                    if line == MODULE then
                        moduleLine = lineNumber
                    elseif line:sub(1, #DATA_FOLDER) == DATA_FOLDER then
                        assert.is_not_nil(moduleLine, tocPath .. " lists a data file before the module")
                        listed[#listed + 1] = line:sub(#DATA_FOLDER + 1)
                    end
                end

                assert.are.same(dataFiles, listed, tocPath)
            end
        end)
    end)
end)
