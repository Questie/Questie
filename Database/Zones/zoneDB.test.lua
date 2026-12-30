dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("ZoneDB", function()
    ---@type ZoneDB
    local ZoneDB
    local zoneData, mock

    local originalLoadstring

    after_each(function()
        _G.loadstring = originalLoadstring
    end)

    before_each(function()
        originalLoadstring = _G.loadstring
        mock = LoadQuestieDBMock()
        dofile("Database/SupportValidation.lua")
        QuestieLoader:ImportModule("SupportValidation").ValidateZones = function() return true end
        _G["Questie"] = {db = {profile = {}}}
        _G.Questie.Debug = function() end
        _G.C_Map = {
            GetMapInfo = function() return nil end,
            GetAreaInfo = function() return nil end,
        }

        -- Focused provider-shaped inputs, not a copy of the zone database.
        -- Fresh tables keep dungeon mutations and alternative IDs isolated between tests.
        zoneData = {
            zoneIDs = {
                DUN_MOROGH = 1,
                BURNING_STEPPES = 46,
                SEARING_GORGE = 51,
                FERALAS = 357,
                GNOMEREGAN = 721,
                DIRE_MAUL = 2557,
            },
            instanceIdToAreaId = {},
            private = {
                -- Both named areas must participate in lowest-ID name matching.
                areaIdToUiMapId = "return {[1] = 1426, [721] = 226}",
                areaIdToUiMapIdOverride = "return {[10073] = 1414}",
                uiMapIdToAreaId = "return {[1426] = 1, [226] = 721, [113] = 3979}",
                uiMapIdToAreaIdOverride = "return {[1414] = 10073, [1415] = 10074, [113] = 0, [1945] = 0}",
                subZoneToParentZone = "return {}",
                subZoneToParentZoneOverride = "return {[133] = 1}",
                dungeons = {
                    [2557] = {"Dire Maul", nil, 357, {{357, 59.2, 45.1}}},
                    [1584] = {"Blackrock Depths", {1585}, 51, {{51, 34.8, 85.3}, {46, 29.4, 38.3}}},
                },
            },
        }
        mock.supportModules.ZoneDB = zoneData
        dofile("Database/Zones/zoneDB.lua")
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")

        ZoneDB.Initialize()
    end)

    it("binds shared support at file load without replacing the wrapper or its private functions", function()
        dofile("Database/Zones/zoneDB.lua")
        assert.are_not_equal(zoneData, ZoneDB)
        assert.are_not_equal(zoneData.private, ZoneDB.private)
        assert.are_equal(zoneData.zoneIDs, ZoneDB.zoneIDs)
        assert.are_equal(zoneData.instanceIdToAreaId, ZoneDB.instanceIdToAreaId)
        assert.are_equal(zoneData.private.subZoneToParentZoneOverride, ZoneDB.private.subZoneToParentZoneOverride)
        assert.is_function(ZoneDB.private.RunTests)

        ZoneDB.Initialize()
        assert.are_equal(zoneData.private.dungeons, ZoneDB:GetDungeons())
    end)

    for _, case in ipairs({
        {name = "missing", expected = "nil"},
        {name = "non-table", value = 42, expected = "number"},
    }) do
        it("loads safely and reports " .. case.name .. " ZoneDB support during initialization", function()
            mock.supportModules.ZoneDB = case.value
            dofile("Database/Zones/zoneDB.lua")
            local valid, report = ZoneDB.Initialize()
            assert.is_false(valid)
            assert.matches("ZoneDB: expected table, actual " .. case.expected, report, 1, true)
        end)

        it("loads safely and reports a " .. case.name .. " private support table during initialization", function()
            zoneData.private = case.value
            dofile("Database/Zones/zoneDB.lua")
            local valid, report = ZoneDB.Initialize()
            assert.is_false(valid)
            assert.matches("ZoneDB.private: expected table, actual " .. case.expected, report, 1, true)
            assert.are_equal(zoneData.zoneIDs, ZoneDB.zoneIDs)
        end)
    end

    it("reports missing encoded fields before decoding or merging", function()
        ZoneDB.private.areaIdToUiMapId = nil
        ZoneDB.private.subZoneToParentZoneOverride = 42
        local valid, report = ZoneDB.Initialize()
        assert.is_false(valid)
        assert.matches("areaIdToUiMapId: expected string, actual nil", report, 1, true)
        assert.matches("subZoneToParentZoneOverride: expected string, actual number", report, 1, true)
    end)

    it("reports compile and execution failures before applying overrides", function()
        ZoneDB.private.areaIdToUiMapId = "return {"
        ZoneDB.private.uiMapIdToAreaIdOverride = "error('bad zones')"
        local valid, report = ZoneDB.Initialize()
        assert.is_false(valid)
        assert.matches("areaIdToUiMapId: compilation failed:", report, 1, true)
        assert.matches("uiMapIdToAreaIdOverride: execution failed:", report, 1, true)
    end)

    it("decodes maps and applies overrides without changing the provider sources", function()
        zoneData.private.areaIdToUiMapId = "return {[10] = 20}"
        zoneData.private.areaIdToUiMapIdOverride = "return {[10] = 21}"
        zoneData.private.uiMapIdToAreaId = "return {[21] = 9}"
        zoneData.private.uiMapIdToAreaIdOverride = "return {[21] = 10}"
        zoneData.private.subZoneToParentZone = "return {[11] = 9}"
        zoneData.private.subZoneToParentZoneOverride = "return {[11] = 10}"
        dofile("Database/Zones/zoneDB.lua")
        ZoneDB.Initialize()
        assert.are_equal(21, ZoneDB:GetUiMapIdByAreaId(10))
        assert.are_equal(10, ZoneDB:GetAreaIdByUiMapId(21))
        assert.are_equal(10, ZoneDB:GetParentZoneId(11))
        ZoneDB.Initialize()
        assert.are_equal(21, ZoneDB:GetUiMapIdByAreaId(10))
        assert.are_equal("return {[10] = 20}", zoneData.private.areaIdToUiMapId)
        assert.are_equal("return {[21] = 9}", zoneData.private.uiMapIdToAreaId)
        assert.are_equal("return {[11] = 9}", zoneData.private.subZoneToParentZone)
    end)

    describe("GetZonesWithQuests", function()
        local QuestieDB, quests, l10n

        before_each(function()
            dofile("Database/Constants.lua")
            dofile("Localization/l10n.lua")
            l10n = QuestieLoader:ImportModule("l10n")
            l10n.zoneCategoryLookup = {
                [1] = {[1] = "Dun Morogh", [141] = "Teldrassil", [-676] = "Night Elf"},
            }
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            quests = {
                [100] = {zoneOrSort = -676},
                [101] = {zoneOrSort = 141},
                [102] = {zoneOrSort = 133},
            }
            QuestieDB.QuestPointers = quests
            QuestieDB.QueryQuestSingle = function(questId, field) return quests[questId][field] end
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}
            QuestieLoader:ImportModule("QuestieEvent").IsEventQuest = function() return false end
            local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
            QuestiePlayer.HasRequiredRace = function() return true end
            QuestiePlayer.HasRequiredClass = function() return true end
        end)

        it("keeps sorts and parent-zone grouping when no overrides are supplied", function()
            assert.are_same({
                [-676] = {[100] = true},
                [141] = {[101] = true},
                [1] = {[102] = true},
            }, ZoneDB.GetZonesWithQuests())
        end)

        describe("quests without a zone", function()
            before_each(function()
                quests[200] = {zoneOrSort = 0}
                QuestieDB.QueryNPCSingle = function(npcId, field)
                    local npcs = {[4567] = {spawns = {[12] = {{50, 50}}}}, [4568] = {spawns = {[133] = {{50, 50}}}}}
                    return npcs[npcId] and npcs[npcId][field]
                end
                QuestieDB.QueryObjectSingle = function(objectId, field)
                    local objects = {[2001] = {spawns = {[14] = {{50, 50}}}}}
                    return objects[objectId] and objects[objectId][field]
                end
            end)

            it("groups a quest started by an NPC under the spawn zone using the quest id", function()
                quests[200].startedBy = {{4567}}

                assert.are_same({[200] = true}, ZoneDB.GetZonesWithQuests()[12])
            end)

            it("groups a quest started by an object under the spawn zone using the quest id", function()
                quests[200].startedBy = {nil, {2001}}

                assert.are_same({[200] = true}, ZoneDB.GetZonesWithQuests()[14])
            end)

            it("groups a quest finished by an NPC or object under the spawn zones using the quest id", function()
                quests[200].finishedBy = {{4567}, {2001}}

                local zoneMap = ZoneDB.GetZonesWithQuests()

                assert.are_same({[200] = true}, zoneMap[12])
                assert.are_same({[200] = true}, zoneMap[14])
            end)

            it("groups a quest under the parent zone of the spawn zone", function()
                quests[200].startedBy = {{4568}}

                local zoneMap = ZoneDB.GetZonesWithQuests()

                assert.are_same({[102] = true, [200] = true}, zoneMap[1])
                assert.is_nil(zoneMap[133])
            end)
        end)

        it("merges redirected quests and builds dropdowns from the same map without changing quest data", function()
            local overrides = {[-676] = 141}
            local zoneMap = ZoneDB.GetZonesWithQuests(false, overrides)

            assert.are_same({[141] = {[100] = true, [101] = true}, [1] = {[102] = true}}, zoneMap)
            assert.are_same({[1] = {[1] = "Dun Morogh", [141] = "Teldrassil"}}, ZoneDB.GetRelevantZones(zoneMap))
            assert.are_equal(-676, quests[100].zoneOrSort)
            assert.are_same({[-676] = 141}, overrides)
        end)

        it("requires an explicit map for dropdowns even after generating quest groups", function()
            ZoneDB.GetZonesWithQuests(false, {[-676] = 141})

            assert.has_error(function() ZoneDB.GetRelevantZones() end)
            assert.are_same({[1] = {}}, ZoneDB.GetRelevantZones({}))
        end)

        it("can merge multiple categories into a new negative-sort destination", function()
            local zoneMap = ZoneDB.GetZonesWithQuests(false, {[-676] = -161, [141] = -161})

            assert.are_same({[-161] = {[100] = true, [101] = true}, [1] = {[102] = true}}, zoneMap)
        end)

        it("does not create a destination when the source has no eligible quests", function()
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests[100] = true
            local zoneMap = ZoneDB.GetZonesWithQuests(false, {[-676] = -161})

            assert.are_same({[141] = {[101] = true}, [1] = {[102] = true}}, zoneMap)
        end)

        it("applies each redirect once and preserves self-mapped categories", function()
            local zoneMap = ZoneDB.GetZonesWithQuests(false, {[-676] = 141, [141] = 12, [1] = 1})

            assert.are_same({[141] = {[100] = true}, [12] = {[101] = true}, [1] = {[102] = true}}, zoneMap)
        end)

        it("redirects the final holiday categories after seasonal splitting", function()
            quests[100].zoneOrSort = QuestieDB.sortKeys.SEASONAL
            quests[101].zoneOrSort = QuestieDB.sortKeys.SPECIAL
            QuestieLoader:ImportModule("QuestieEvent").GetEventNameFor = function() return "Winter Veil" end

            local zoneMap = ZoneDB.GetZonesWithQuests(false, {[QuestieDB.sortKeys.WINTER_VEIL] = 141})

            assert.are_same({[141] = {[100] = true, [101] = true}, [1] = {[102] = true}}, zoneMap)
        end)

        it("does not retain redirects across explicit rebuilds or change previously returned maps", function()
            local redirectedMap = ZoneDB.GetZonesWithQuests(false, {[-676] = 141})
            local defaultMap = ZoneDB.GetZonesWithQuests()

            assert.are_same({[141] = {[100] = true, [101] = true}, [1] = {[102] = true}}, redirectedMap)
            assert.are_same({[-676] = {[100] = true}, [141] = {[101] = true}, [1] = {[102] = true}}, defaultMap)
            assert.are_same({[1] = {[1] = "Dun Morogh", [141] = "Teldrassil"}}, ZoneDB.GetRelevantZones(redirectedMap))
        end)
    end)

    describe("GetMappedAreaId", function()
        it("uses the effective map including overrides and suppressed continents", function()
            assert.is_equal(10073, ZoneDB.GetMappedAreaId(1414))
            assert.is_equal(0, ZoneDB.GetMappedAreaId(113))
        end)

        it("skips the area name scan for an unmapped continent", function()
            C_Map.GetAreaInfo = spy.new(function() return "Outland" end)
            C_Map.GetMapInfo = spy.new(function() return {name = "Outland"} end)

            assert.is_nil(ZoneDB.GetMappedAreaId(101))
            assert.spy(C_Map.GetAreaInfo).was.not_called()
            assert.spy(C_Map.GetMapInfo).was.not_called()
        end)
    end)

    describe("GetAreaIdByUiMapId", function()
        it("should correctly handle map ID for Kalimdor and EK", function()
            local areaId = ZoneDB:GetAreaIdByUiMapId(1414)
            assert.is_equal(10073, areaId)

            areaId = ZoneDB:GetAreaIdByUiMapId(1415)
            assert.is_equal(10074, areaId)
        end)

        it("should return 0 for continent-suppressed map IDs", function()
            -- uiMapIdToAreaId contains entries mapped to 0 (e.g. Northrend, Outland)
            -- to suppress icons when the player is on a continent map
            local areaId = ZoneDB:GetAreaIdByUiMapId(113) -- Northrend
            assert.is_equal(0, areaId)

            areaId = ZoneDB:GetAreaIdByUiMapId(1945) -- Outland
            assert.is_equal(0, areaId)
        end)

        it("should fall back to name-based matching when uiMapId is not in the table", function()
            _G.C_Map = {
                GetMapInfo = function(uiMapId)
                    if uiMapId == 99999 then
                        return {name = "Dun Morogh"}
                    end
                end,
                GetAreaInfo = function(areaId)
                    if areaId == ZoneDB.zoneIDs.DUN_MOROGH then
                        return "Dun Morogh"
                    end
                end,
            }

            local areaId = ZoneDB:GetAreaIdByUiMapId(99999)
            assert.is_equal(ZoneDB.zoneIDs.DUN_MOROGH, areaId)
        end)

        it("should error when uiMapId cannot be resolved", function()
            _G.C_Map = {
                GetMapInfo = function(_uiMapId)
                    return {name = "Unknown Zone"}
                end,
                GetAreaInfo = function(_areaId)
                    return "Something Else"
                end,
            }

            assert.has_error(function()
                ZoneDB:GetAreaIdByUiMapId(99999)
            end)
        end)
    end)

    describe("GetAreaIdByName", function()
        it("should resolve a localized zone name to its AreaId", function()
            _G.C_Map.GetAreaInfo = function(areaId)
                if areaId == ZoneDB.zoneIDs.DUN_MOROGH then
                    return "Dun Morogh"
                end
            end

            assert.is_equal(ZoneDB.zoneIDs.DUN_MOROGH, ZoneDB:GetAreaIdByName("Dun Morogh"))
            assert.is_nil(ZoneDB:GetAreaIdByName("Nowhere"))
        end)

        it("should prefer the zone over a sub area sharing its name", function()
            _G.C_Map.GetAreaInfo = function(areaId)
                if areaId == ZoneDB.zoneIDs.DUN_MOROGH or areaId == ZoneDB.zoneIDs.GNOMEREGAN then
                    return "Same Name"
                end
            end

            assert.is_equal(ZoneDB.zoneIDs.DUN_MOROGH, ZoneDB:GetAreaIdByName("Same Name"))
        end)
    end)

    describe("GetUiMapIdByAreaId", function()
        local originalDebugstack

        before_each(function()
            originalDebugstack = _G.debugstack
            _G.debugstack = function() return "stack" end
            Questie.db.profile.debugEnabled = true
            Questie.DEBUG_CRITICAL = 1
            Questie.Debug = spy.new(function() end)
        end)

        after_each(function()
            _G.debugstack = originalDebugstack
        end)

        it("reports an area missing from the data when debug is enabled", function()
            assert.is_nil(ZoneDB:GetUiMapIdByAreaId(3))

            assert.spy(Questie.Debug).was.called_with(Questie.DEBUG_CRITICAL, "No UiMapId found for AreaId: 3")
        end)

        it("does not report a dungeon without a map, which is drawn at its entrance", function()
            -- The fixture maps neither Dire Maul nor Blackrock Depths' alternative area 1585
            assert.is_nil(ZoneDB:GetUiMapIdByAreaId(ZoneDB.zoneIDs.DIRE_MAUL))
            assert.is_nil(ZoneDB:GetUiMapIdByAreaId(1585))

            assert.spy(Questie.Debug).was.not_called()
        end)

        it("should not report the Crafting quest category, which is not a zone", function()
            assert.is_nil(ZoneDB:GetUiMapIdByAreaId(16941))

            assert.spy(Questie.Debug).was.not_called()
        end)

        it("does not build a stack trace for a missing area when debug is disabled", function()
            Questie.db.profile.debugEnabled = false
            _G.debugstack = spy.new(function() return "stack" end)

            assert.is_nil(ZoneDB:GetUiMapIdByAreaId(3))

            assert.spy(_G.debugstack).was.not_called()
        end)
    end)

    describe("IsDungeonZone", function()
        it("should return true for a primary dungeon areaId", function()
            assert.is_true(ZoneDB.IsDungeonZone(ZoneDB.zoneIDs.DIRE_MAUL))
        end)

        it("should return false for a non-dungeon areaId", function()
            assert.is_false(ZoneDB.IsDungeonZone(ZoneDB.zoneIDs.DUN_MOROGH))
        end)

        it("should return true for an alternative dungeon areaId", function()
            -- 1585 is the alternativeAreaId for Blackrock Depths (1584)
            assert.is_true(ZoneDB.IsDungeonZone(1585))
        end)
    end)

    describe("GetDungeonLocation", function()
        it("should return correct values for Dire Maul", function()
            local dungeonLocation = ZoneDB:GetDungeonLocation(ZoneDB.zoneIDs.DIRE_MAUL)
            assert.are_same({{ZoneDB.zoneIDs.FERALAS, 59.2, 45.1}}, dungeonLocation)
        end)

        it("should return correct values for alternative BRD ID", function()
            local dungeonLocation = ZoneDB:GetDungeonLocation(1585)
            assert.are_same({{ZoneDB.zoneIDs.SEARING_GORGE, 34.8, 85.3}, {ZoneDB.zoneIDs.BURNING_STEPPES, 29.4, 38.3}}, dungeonLocation)
        end)

        it("should return nil for non-dungeon areaId", function()
            local dungeonLocation = ZoneDB:GetDungeonLocation(ZoneDB.zoneIDs.DUN_MOROGH)
            assert.is_nil(dungeonLocation)
        end)

        it("should return correct values for all alternativeAreaIds when multiple are given", function()
            zoneData.private.dungeons = {
                [99991] = {"Test Dungeon", {99992, 99993}, 1, {{1, 10.0, 20.0}}},
            }
            dofile("Database/Zones/zoneDB.lua")
            ZoneDB.Initialize()

            assert.are_same({{1, 10.0, 20.0}}, ZoneDB:GetDungeonLocation(99991))
            assert.are_same({{1, 10.0, 20.0}}, ZoneDB:GetDungeonLocation(99992))
            assert.are_same({{1, 10.0, 20.0}}, ZoneDB:GetDungeonLocation(99993))
        end)
    end)

    describe("GetCategoryName", function()
        before_each(function()
            dofile("Localization/l10n.lua")
            local l10n = QuestieLoader:ImportModule("l10n")
            l10n.questCategoryLookup = {[-161] = "Mage"}
            l10n.translations = {["Mage"] = {enUS = true}}
        end)

        it("should return the name of a quest sort", function()
            assert.are_equal("Mage", ZoneDB.GetCategoryName(-161))
        end)

        it("should return Unknown Category for an ID without a name", function()
            assert.are_equal("Unknown Category", ZoneDB.GetCategoryName(-9999))
            assert.are_equal("Unknown Category", ZoneDB.GetCategoryName(12))
        end)
    end)

    describe("GetZoneName", function()
        local l10n

        before_each(function()
            dofile("Localization/l10n.lua")
            l10n = QuestieLoader:ImportModule("l10n")
            l10n.zoneLookup = {[0] = {[1] = "Dun Morogh", [2917] = "Hall of Legends"}}
            l10n.zoneCategoryLookup = {[9] = {[1477] = "Sunken Temple"}}
            l10n.translations = {
                ["Dun Morogh"] = {enUS = true, deDE = "Dun Morogh"},
                ["Sunken Temple"] = {enUS = true},
            }
        end)

        it("should return the client area name when the client knows the area", function()
            _G.C_Map.GetAreaInfo = function(areaId)
                return areaId == 2917 and "Halle der Legenden" or nil
            end

            assert.are_equal("Halle der Legenden", ZoneDB.GetZoneName(2917))
        end)

        it("should return the dungeon name when the client does not know the area", function()
            assert.are_equal("Dire Maul", ZoneDB.GetZoneName(ZoneDB.zoneIDs.DIRE_MAUL))
        end)

        describe("with a non-English UI locale", function()
            before_each(function()
                l10n.translations["Dire Maul"] = {enUS = true, esES = "La Masacre"}
                l10n.translations["Hall of Legends"] = {enUS = true, esES = "Sala de las Leyendas"}
                l10n:SetUILocale("esES")
            end)

            after_each(function()
                l10n:SetUILocale("enUS")
            end)

            it("should translate a zone name found in the zone lookup (control)", function()
                assert.are_equal("Sala de las Leyendas", ZoneDB.GetZoneName(2917))
            end)

            it("should translate the dungeon name when the client does not know the area", function()
                assert.are_equal("La Masacre", ZoneDB.GetZoneName(ZoneDB.zoneIDs.DIRE_MAUL))
            end)

            it("should translate the localized dungeon name when the client does not know the area", function()
                assert.are_equal("La Masacre", ZoneDB:GetLocalizedDungeonName(ZoneDB.zoneIDs.DIRE_MAUL))
            end)

            it("should prefer the client name over the translation for a dungeon", function()
                _G.C_Map.GetAreaInfo = function() return "Maraudon-Client" end

                assert.are_equal("Maraudon-Client", ZoneDB:GetLocalizedDungeonName(ZoneDB.zoneIDs.DIRE_MAUL))
            end)
        end)

        it("should return the dungeon name for an alternative dungeon area", function()
            assert.are_equal("Blackrock Depths", ZoneDB.GetZoneName(1585))
        end)

        it("should return the translated Questie zone name when neither client nor dungeons know the area", function()
            assert.are_equal("Dun Morogh", ZoneDB.GetZoneName(1))
        end)

        it("should return the dungeon category name when the area is only a dungeon category", function()
            assert.are_equal("Sunken Temple", ZoneDB.GetZoneName(1477))
        end)

        it("should return the unknown zone text when no source knows the area", function()
            l10n.translations["Unknown Zone"] = {enUS = true}

            assert.are_equal("Unknown Zone", ZoneDB.GetZoneName(424242))
        end)

        it("should return the unknown zone text for non-positive ids", function()
            l10n.translations["Unknown Zone"] = {enUS = true}

            assert.are_equal("Unknown Zone", ZoneDB.GetZoneName(0))
            assert.are_equal("Unknown Zone", ZoneDB.GetZoneName(-1))
        end)

        it("should only ask the client once per area", function()
            local calls = 0
            _G.C_Map.GetAreaInfo = function()
                calls = calls + 1
                return "Halle der Legenden"
            end

            ZoneDB.GetZoneName(2917)
            ZoneDB.GetZoneName(2917)

            assert.are_equal(1, calls)
        end)
    end)

    it("validates actual decoded and overridden maps with debug disabled before dungeon indexing", function()
        Questie.db.profile.debugEnabled = false
        -- A rejected old scalar row must never reach ipairs in the index builder.
        ZoneDB.private.dungeons = {[206] = {"Utgarde Keep", 10057}}
        local validator = spy.new(function(zones, expansion)
            assert.are_equal(QuestieLoader:ImportModule("Expansions").Current, expansion)
            assert.are_equal(ZoneDB.zoneIDs, zones.zoneIDs)
            assert.are_equal(ZoneDB.instanceIdToAreaId, zones.instanceIdToAreaId)
            assert.are_equal(ZoneDB.private.dungeons, zones.dungeons)
            assert.are_equal(1414, zones.areaIdToUiMapId[10073])
            assert.are_equal(1414, zones.areaIdToUiMapIdOverride[10073])
            assert.are_equal(0, zones.uiMapIdToAreaId[113])
            assert.are_equal(0, zones.uiMapIdToAreaIdOverride[113])
            assert.are_equal(1, zones.subZoneToParentZone[133])
            assert.are_equal(1, zones.subZoneToParentZoneOverride[133])
            return false, "zone report"
        end)
        QuestieLoader:ImportModule("SupportValidation").ValidateZones = validator
        _G.loadstring = spy.new(originalLoadstring)
        local valid, report = ZoneDB.Initialize()
        assert.spy(_G.loadstring).was.called(6)
        assert.is_false(valid)
        assert.are_equal("zone report", report)
        assert.spy(validator).was.called(1)
    end)

    for _, field in ipairs({"areaIdToUiMapId", "areaIdToUiMapIdOverride", "uiMapIdToAreaId",
        "uiMapIdToAreaIdOverride", "subZoneToParentZone", "subZoneToParentZoneOverride"}) do
        for _, value in ipairs({"false", "nil", "42"}) do
            it("reports decoded " .. value .. " in " .. field .. " before merging", function()
                dofile("Database/SupportValidation.lua")
                ZoneDB.private[field] = "return " .. value
                _G.loadstring = spy.new(originalLoadstring)
                local valid, report = ZoneDB.Initialize()
                assert.is_false(valid)
                local expectedType = ({["false"] = "boolean", ["nil"] = "nil", ["42"] = "number"})[value]
                assert.matches(field .. ": expected table, actual " .. expectedType, report, 1, true)
                assert.matches("Dataset: Zones", report, 1, true)
                assert.spy(_G.loadstring).was.called(6)
            end)
        end
    end

    it("aggregates malformed merge inputs before writing any overrides", function()
        ZoneDB.private.areaIdToUiMapId = "return false"
        ZoneDB.private.uiMapIdToAreaIdOverride = "return nil"
        local valid, report = ZoneDB.Initialize()
        assert.is_false(valid)
        assert.matches("areaIdToUiMapId: expected table, actual boolean", report, 1, true)
        assert.matches("uiMapIdToAreaIdOverride: expected table, actual nil", report, 1, true)
    end)

end)
