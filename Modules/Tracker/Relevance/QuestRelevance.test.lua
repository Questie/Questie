dofile("setupTests.lua")

describe("QuestRelevance", function()
    ---@type QuestRelevance
    local QuestRelevance
    local QuestieDB, ZoneDB, ZoneAdjacency
    local originals

    local DUN_MOROGH, DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI, STORMWIND = 1, 10, 11, 38, 45, 1519
    local GNOMEREGAN, GNOMEREGAN_SECOND_ID = 721, 133
    -- A map of its own that ZoneDB lists among the dungeons, linked to the two cities it runs between
    local DEEPRUN_TRAM = 2257
    -- ZoneDB lists this area with the map ID 0, so it is no zone the player can be in.
    local AREA_WITHOUT_MAP = 2917
    local PROFESSION_CATEGORY = -181

    local npcZoneIds, objectZoneIds, items, neighbours, zonesWithKnownBorders

    ---An item that comes from one NPC in each of the given zones.
    local function _ItemFromZones(zoneIds)
        local sources = {}
        for index, zoneId in ipairs(zoneIds) do
            local npcId = 9000 + index
            npcZoneIds[npcId] = zoneId
            sources[index] = {Id = npcId, Type = "monster"}
        end
        return {Sources = sources}
    end

    ---@param fields table Overrides: complete, isComplete, zoneOrSort, objectivesLoaded, Finisher, SpecialObjectives.
    ---@param databaseObjectives table[]? Database data per objective; `Completed = true` marks one as finished.
    local function _Quest(fields, databaseObjectives)
        local quest = {
            objectivesLoaded = true,
            Objectives = {},
            Finisher = {},
            SpecialObjectives = {},
            enrichment = {ObjectiveData = {}},
            IsComplete = function() return fields.complete or 0 end,
        }
        for index, databaseObjective in ipairs(databaseObjectives or {}) do
            quest.Objectives[index] = {NativeIndex = index, Type = "monster", Completed = databaseObjective.Completed or false}
            quest.enrichment.ObjectiveData[index] = databaseObjective
        end
        for key, value in pairs(fields) do
            if key ~= "complete" then
                quest[key] = value
            end
        end
        return quest
    end

    before_each(function()
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
        originals = {
            QueryNPCSingle = QuestieDB.QueryNPCSingle, QueryObjectSingle = QuestieDB.QueryObjectSingle, GetItem = QuestieDB.GetItem,
            GetParentZoneId = ZoneDB.GetParentZoneId, IsDungeonZone = ZoneDB.IsDungeonZone, GetUiMapIdByAreaId = ZoneDB.GetUiMapIdByAreaId,
            AreNeighbours = ZoneAdjacency.AreNeighbours, KnowsNeighboursOf = ZoneAdjacency.KnowsNeighboursOf,
        }

        npcZoneIds, objectZoneIds, items = {}, {}, {}
        neighbours = {[WETLANDS] = {[ARATHI] = true, [LOCH_MODAN] = true, [DUN_MOROGH] = true}}
        QuestieDB.QueryNPCSingle = function(npcId, key)
            assert.are.equal("zoneID", key)
            return npcZoneIds[npcId]
        end
        QuestieDB.QueryObjectSingle = function(objectId, key)
            assert.are.equal("zoneID", key)
            return objectZoneIds[objectId]
        end
        QuestieDB.GetItem = function(_, itemId) return items[itemId] end
        ZoneDB.GetParentZoneId = function(_, areaId) return areaId == GNOMEREGAN_SECOND_ID and GNOMEREGAN or nil end
        ZoneDB.IsDungeonZone = function(areaId) return areaId == GNOMEREGAN end
        ZoneDB.GetUiMapIdByAreaId = function(_, areaId)
            local uiMapIds = {
                [DUN_MOROGH] = 1426, [DUSKWOOD] = 1431, [WETLANDS] = 1437, [LOCH_MODAN] = 1432, [ARATHI] = 1417, [STORMWIND] = 1453,
                [0] = 0, [AREA_WITHOUT_MAP] = 0,
            }
            return uiMapIds[areaId]
        end
        zonesWithKnownBorders = {[DUN_MOROGH] = true, [DUSKWOOD] = true, [WETLANDS] = true, [LOCH_MODAN] = true, [ARATHI] = true}
        ZoneAdjacency.KnowsNeighboursOf = function(zoneId) return zonesWithKnownBorders[zoneId] == true end
        ZoneAdjacency.AreNeighbours = function(zoneIdA, zoneIdB)
            return (neighbours[zoneIdA] and neighbours[zoneIdA][zoneIdB]) or (neighbours[zoneIdB] and neighbours[zoneIdB][zoneIdA]) or false
        end

        dofile("Modules/Tracker/Relevance/QuestRelevance.lua")
        QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
    end)

    after_each(function()
        QuestieDB.QueryNPCSingle, QuestieDB.QueryObjectSingle, QuestieDB.GetItem = originals.QueryNPCSingle, originals.QueryObjectSingle, originals.GetItem
        ZoneDB.GetParentZoneId, ZoneDB.IsDungeonZone = originals.GetParentZoneId, originals.IsDungeonZone
        ZoneDB.GetUiMapIdByAreaId = originals.GetUiMapIdByAreaId
        ZoneAdjacency.AreNeighbours, ZoneAdjacency.KnowsNeighboursOf = originals.AreNeighbours, originals.KnowsNeighboursOf
    end)

    -- These cases care about which zones can be used, independent of how objectives divide them into places.
    ---@param quest TrackerQuest
    local function _ZoneIds(quest)
        ---@type table<AreaId, true>
        local seen = {}
        ---@type AreaId[]
        local zones = {}
        for _, place in ipairs(QuestRelevance.GetPlaces(quest)) do
            for _, zoneId in ipairs(place) do
                if not seen[zoneId] then
                    seen[zoneId] = true
                    zones[#zones + 1] = zoneId
                end
            end
        end
        table.sort(zones)
        return zones
    end

    describe("zones of the remaining work", function()
        describe("for an unfinished quest", function()
            it("is where the target of its objective is, not where its header says", function()
                -- The Thandol Span: listed under Wetlands, the explosives are in Arathi.
                objectZoneIds[2704] = ARATHI
                local quest = _Quest({zoneOrSort = WETLANDS}, {{Type = "object", Id = 2704}})

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("leaves out the targets of finished objectives", function()
                npcZoneIds[1051], npcZoneIds[1053] = WETLANDS, LOCH_MODAN
                local quest = _Quest({}, {{Type = "monster", Id = 1051, Completed = true}, {Type = "monster", Id = 1053}})

                assert.are.same({LOCH_MODAN}, _ZoneIds(quest))
            end)

            it("is in every zone of its targets, each zone once and lowest ID first", function()
                npcZoneIds[1], npcZoneIds[2], npcZoneIds[3] = WETLANDS, DUSKWOOD, WETLANDS
                local quest = _Quest({}, {{Type = "monster", Id = 1}, {Type = "killcredit", IdList = {2, 3}}})

                assert.are.same({DUSKWOOD, WETLANDS}, _ZoneIds(quest))
            end)

            it("uses the database target of an objective the client lists differently", function()
                npcZoneIds[7] = ARATHI
                local quest = _Quest({}, {{Type = "killcredit", IdList = {7}}})
                quest.Objectives[1].Type = "monster"
                quest.Objectives[1].Id = 999

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("is where an item comes from when that is at most three zones", function()
                items[2702] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN})
                local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "item", Id = 2702}})

                assert.are.same({WETLANDS, LOCH_MODAN, ARATHI}, _ZoneIds(quest))
            end)

            it("counts the objects and vendors an item comes from as well", function()
                objectZoneIds[50] = DUSKWOOD
                npcZoneIds[60] = STORMWIND
                items[1] = {Sources = {{Id = 50, Type = "object"}, {Id = 60, Type = "monster", Vendor = true}}}
                local quest = _Quest({}, {{Type = "item", Id = 1}})

                assert.are.same({DUSKWOOD, STORMWIND}, _ZoneIds(quest))
            end)

            it("includes every source of a widespread item alongside the other objectives", function()
                items[2251] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
                npcZoneIds[1] = DUSKWOOD
                local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "monster", Id = 1}, {Type = "item", Id = 2251}})

                assert.are.same({DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI}, _ZoneIds(quest))
            end)

            it("is where the item of a spell objective comes from", function()
                items[5] = _ItemFromZones({ARATHI})
                local quest = _Quest({}, {{Type = "spell", Id = 123, ItemSourceId = 5}})

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("is in the zones of an event objective's coordinates", function()
                local quest = _Quest({}, {{Type = "event", Coordinates = {[LOCH_MODAN] = {{50, 50}}}}})

                assert.are.same({LOCH_MODAN}, _ZoneIds(quest))
            end)

            it("counts the second area ID of a dungeon as the dungeon", function()
                npcZoneIds[1] = GNOMEREGAN_SECOND_ID
                local quest = _Quest({}, {{Type = "monster", Id = 1}})

                assert.are.same({GNOMEREGAN}, _ZoneIds(quest))
            end)

            it("is placed by one known target of an objective, whatever its other targets are", function()
                npcZoneIds[1], npcZoneIds[2], npcZoneIds[3] = 0, AREA_WITHOUT_MAP, WETLANDS
                local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "killcredit", IdList = {1, 2, 3}}})

                assert.are.same({WETLANDS}, _ZoneIds(quest))
            end)

            it("lets the header zone stand in for an objective without a known target", function()
                npcZoneIds[1], npcZoneIds[2] = ARATHI, 0
                local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "monster", Id = 1}, {Type = "monster", Id = 2}})

                assert.are.same({DUSKWOOD, ARATHI}, _ZoneIds(quest))
            end)

            it("lets the header zone stand in for an objective without a target, like reputation", function()
                npcZoneIds[1] = ARATHI
                local quest = _Quest({zoneOrSort = WETLANDS}, {{Type = "monster", Id = 1}, {Type = "reputation", Id = 72}})

                assert.are.same({WETLANDS, ARATHI}, _ZoneIds(quest))
            end)

            it("lets the header zone stand in for an item without a source in a known zone", function()
                items[1] = _ItemFromZones({0})
                local quest = _Quest({zoneOrSort = WETLANDS}, {{Type = "item", Id = 1}, {Type = "item", Id = 404}})

                assert.are.same({WETLANDS}, _ZoneIds(quest))
            end)

            it("has no location when an objective has no known target and the header is no zone", function()
                npcZoneIds[1], npcZoneIds[2] = ARATHI, 0
                local objectives = {{Type = "monster", Id = 1}, {Type = "monster", Id = 2}}

                assert.are.same({}, _ZoneIds(_Quest({zoneOrSort = PROFESSION_CATEGORY}, objectives)))
                assert.are.same({}, _ZoneIds(_Quest({zoneOrSort = AREA_WITHOUT_MAP}, objectives)))
                assert.are.same({}, _ZoneIds(_Quest({}, objectives)))
            end)

            it("includes every known zone for the item used to cast a spell", function()
                items[5] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
                local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "spell", Id = 123, ItemSourceId = 5}})

                assert.are.same({DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI}, _ZoneIds(quest))
            end)

            it("reads the database objective by the native index, not by the position in the tracker", function()
                -- The client left out its first objective row, so the tracker lists native row 2 first.
                npcZoneIds[1], npcZoneIds[2] = DUSKWOOD, ARATHI
                local quest = _Quest({}, {{Type = "monster", Id = 1}, {Type = "monster", Id = 2}})
                quest.Objectives = {{NativeIndex = 2, Type = "monster", Completed = false}}

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("uses the item of an objective the tracker added itself", function()
                -- A missing source item is listed without a native row and carries its own type and ID.
                items[9] = _ItemFromZones({LOCH_MODAN})
                local quest = _Quest({})
                quest.Objectives = {{Type = "item", Id = 9, Completed = false}}

                assert.are.same({LOCH_MODAN}, _ZoneIds(quest))
            end)

            it("adds the spawns of an extra objective that only Questie lists, unless it is finished", function()
                npcZoneIds[1] = WETLANDS
                local quest = _Quest({
                    SpecialObjectives = {
                        {spawnList = {{Spawns = {[ARATHI] = {{10, 10}}}}}},
                        {spawnList = {{Spawns = {[DUSKWOOD] = {{10, 10}}}}}, Completed = true},
                    },
                }, {{Type = "monster", Id = 1}})

                assert.are.same({WETLANDS, ARATHI}, _ZoneIds(quest))
            end)

            it("adds where a required item comes from, also after its map icons gave it a spawn list", function()
                npcZoneIds[1] = WETLANDS
                items[77] = _ItemFromZones({LOCH_MODAN})
                local requiredItem = {Type = "item", Id = 77}
                local quest = _Quest({SpecialObjectives = {[77] = requiredItem}}, {{Type = "monster", Id = 1}})

                assert.are.same({WETLANDS, LOCH_MODAN}, _ZoneIds(quest))

                requiredItem.spawnList = {{Spawns = {[DUSKWOOD] = {{10, 10}}}}}

                assert.are.same({WETLANDS, LOCH_MODAN}, _ZoneIds(quest))
            end)

            it("adds all known sources of a required item and ignores a missing one", function()
                npcZoneIds[1] = WETLANDS
                items[77] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
                local quest = _Quest({
                    zoneOrSort = STORMWIND,
                    SpecialObjectives = {[77] = {Type = "item", Id = 77}, [78] = {Type = "item", Id = 404}},
                }, {{Type = "monster", Id = 1}})

                assert.are.same({DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI}, _ZoneIds(quest))
            end)

            it("falls back to the header zone when no objective has a known target", function()
                local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "monster", Id = 404}, {Type = "reputation", Id = 1}})

                assert.are.same({DUSKWOOD}, _ZoneIds(quest))
            end)

            it("has no location for a quest that is not in the database", function()
                local quest = _Quest({}, {{Type = "monster", Id = 1}})
                quest.enrichment = nil

                assert.are.same({}, _ZoneIds(quest))
            end)
        end)

        describe("for a finished quest", function()
            it("is where it is turned in, not where its objectives were", function()
                -- Malin's Request: listed under Stormwind City, turned in in Arathi.
                npcZoneIds[2789], npcZoneIds[1] = ARATHI, WETLANDS
                local quest = _Quest({complete = 1, zoneOrSort = STORMWIND, Finisher = {NPC = {2789}}}, {{Type = "monster", Id = 1, Completed = true}})

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("is where it is turned in when the tracker marks it complete without the client", function()
                objectZoneIds[30] = LOCH_MODAN
                local quest = _Quest({isComplete = true, Finisher = {GameObject = {30}}}, {{Type = "monster", Id = 1}})

                assert.are.same({LOCH_MODAN}, _ZoneIds(quest))
            end)

            it("treats a quest without objectives as finished", function()
                npcZoneIds[5638] = ARATHI
                local quest = _Quest({zoneOrSort = STORMWIND, Finisher = {NPC = {5638}}})

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("is placed by one known finisher, whatever the others are", function()
                npcZoneIds[1], npcZoneIds[2] = 0, ARATHI
                local quest = _Quest({complete = 1, zoneOrSort = WETLANDS, Finisher = {NPC = {1, 2}}})

                assert.are.same({ARATHI}, _ZoneIds(quest))
            end)

            it("falls back to the header zone when no finisher has a known zone", function()
                npcZoneIds[1] = 0
                local quest = _Quest({complete = 1, zoneOrSort = WETLANDS, Finisher = {NPC = {1, 404}}})

                assert.are.same({WETLANDS}, _ZoneIds(quest))
            end)

            it("has no location when no finisher has a known zone and the header is no zone", function()
                local quest = _Quest({complete = 1, zoneOrSort = PROFESSION_CATEGORY, Finisher = {NPC = {404}}})

                assert.are.same({}, _ZoneIds(quest))
            end)
        end)

        it("has no location while the objectives are still loading", function()
            npcZoneIds[1] = ARATHI
            local quest = _Quest({objectivesLoaded = false, zoneOrSort = WETLANDS, Finisher = {NPC = {1}}})

            assert.are.same({}, _ZoneIds(quest))
        end)

        it("has no location for a failed quest", function()
            npcZoneIds[1] = ARATHI
            local quest = _Quest({complete = -1, zoneOrSort = WETLANDS, Finisher = {NPC = {1}}}, {{Type = "monster", Id = 1}})

            assert.are.same({}, _ZoneIds(quest))
        end)
    end)

    describe("the tier from Rate", function()
        ---@param quest TrackerQuest
        ---@param zone AreaId?
        local function _Tier(quest, zone)
            return (QuestRelevance.Rate(quest, zone))
        end

        local function _QuestIn(...)
            local databaseObjectives = {}
            for index, zoneId in ipairs({...}) do
                npcZoneIds[index] = zoneId
                databaseObjectives[index] = {Type = "monster", Id = index}
            end
            return _Quest({}, databaseObjectives)
        end

        it("is current for work in the player's zone", function()
            assert.are.equal("current", _Tier(_QuestIn(WETLANDS), WETLANDS))
        end)

        it("is neighbour for work in a bordering zone", function()
            assert.are.equal("neighbour", _Tier(_QuestIn(ARATHI), WETLANDS))
            assert.are.equal("neighbour", _Tier(_QuestIn(WETLANDS), ARATHI))
        end)

        it("is neighbour for work a portal leads to from the player's zone, but not for work where it starts", function()
            ZoneAdjacency.AreNeighbours = function(fromZoneId, toZoneId)
                return fromZoneId == WETLANDS and toZoneId == DUSKWOOD
            end

            assert.are.equal("neighbour", _Tier(_QuestIn(DUSKWOOD), WETLANDS))
            assert.are.equal("far", _Tier(_QuestIn(WETLANDS), DUSKWOOD))
        end)

        it("is far for work that is neither in the player's zone nor in a bordering one", function()
            assert.are.equal("far", _Tier(_QuestIn(DUSKWOOD), WETLANDS))
        end)

        it("takes the nearest of several zones", function()
            assert.are.equal("current", _Tier(_QuestIn(DUSKWOOD, ARATHI, WETLANDS), WETLANDS))
            assert.are.equal("neighbour", _Tier(_QuestIn(DUSKWOOD, ARATHI), WETLANDS))
        end)

        it("is far for a dungeon quest until the player is inside the dungeon", function()
            assert.are.equal("far", _Tier(_QuestIn(GNOMEREGAN), DUN_MOROGH))
            assert.are.equal("current", _Tier(_QuestIn(GNOMEREGAN), GNOMEREGAN))
            assert.are.equal("current", _Tier(_QuestIn(GNOMEREGAN), GNOMEREGAN_SECOND_ID))
        end)

        it("is far for a quest away from the dungeon the player is in, without needing its borders", function()
            assert.is_false(ZoneAdjacency.KnowsNeighboursOf(GNOMEREGAN))

            assert.are.equal("far", _Tier(_QuestIn(DUSKWOOD), GNOMEREGAN))
        end)

        it("is neighbour for work in a zone next door to the dungeon the player is in, as one with its entrance", function()
            ZoneDB.IsDungeonZone = function(areaId) return areaId == GNOMEREGAN or areaId == DEEPRUN_TRAM end
            neighbours[DEEPRUN_TRAM] = {[STORMWIND] = true}

            assert.are.equal("neighbour", _Tier(_QuestIn(STORMWIND), DEEPRUN_TRAM))
            assert.are.equal("far", _Tier(_QuestIn(DUN_MOROGH), DEEPRUN_TRAM))
        end)

        it("does not call a quest far while the borders of the player's zone are not built", function()
            zonesWithKnownBorders[WETLANDS] = nil

            assert.are.equal("noLocation", _Tier(_QuestIn(DUSKWOOD), WETLANDS))
            assert.are.equal("noLocation", _Tier(_QuestIn(ARATHI), WETLANDS))
            assert.are.equal("current", _Tier(_QuestIn(WETLANDS), WETLANDS))
        end)

        it("has no location when nothing says where the work is", function()
            assert.are.equal("noLocation", _Tier(_Quest({}, {{Type = "reputation", Id = 1}}), WETLANDS))
        end)

        it("has no location while the player's zone is unknown", function()
            assert.are.equal("noLocation", _Tier(_QuestIn(WETLANDS), nil))
        end)
    end)
    describe("GetPlaces", function()
        it("has one place per unfinished objective, with the zones any of its targets is in", function()
            npcZoneIds[1], npcZoneIds[2], npcZoneIds[3] = WETLANDS, ARATHI, LOCH_MODAN
            items[9] = _ItemFromZones({DUSKWOOD, STORMWIND})
            local quest = _Quest({}, {{Type = "killcredit", IdList = {1, 2}}, {Type = "monster", Id = 3}, {Type = "item", Id = 9}})

            assert.are.same({{WETLANDS, ARATHI}, {LOCH_MODAN}, {DUSKWOOD, STORMWIND}}, QuestRelevance.GetPlaces(quest))
        end)

        it("has the finisher's zones as the one place of a finished quest", function()
            npcZoneIds[1], npcZoneIds[2] = ARATHI, WETLANDS
            local quest = _Quest({complete = 1, Finisher = {NPC = {1, 2}}}, {{Type = "monster", Id = 404}})

            local places, source = QuestRelevance.GetPlaces(quest)
            assert.are.same({{WETLANDS, ARATHI}}, places)
            assert.are.equal("turnIn", source)
        end)

        it("places an item from more than three zones in all of them, next to the other objectives", function()
            items[2251] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
            npcZoneIds[1] = DUSKWOOD
            local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "monster", Id = 1}, {Type = "item", Id = 2251}})

            assert.are.same({{DUSKWOOD}, {DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI}}, QuestRelevance.GetPlaces(quest))
        end)

        it("places the item of a spell objective from more than three zones", function()
            items[5] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
            local quest = _Quest({}, {{Type = "spell", Id = 123, ItemSourceId = 5}})

            assert.are.same({{DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI}}, QuestRelevance.GetPlaces(quest))
        end)

        it("places a required item from more than three zones", function()
            npcZoneIds[1] = WETLANDS
            items[77] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
            local quest = _Quest({SpecialObjectives = {[77] = {Type = "item", Id = 77}}}, {{Type = "monster", Id = 1}})

            assert.are.same({{WETLANDS}, {DUSKWOOD, WETLANDS, LOCH_MODAN, ARATHI}}, QuestRelevance.GetPlaces(quest))
        end)

        it("adds the header zone as a place for what the database cannot place", function()
            npcZoneIds[1] = ARATHI
            local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "monster", Id = 1}, {Type = "monster", Id = 404}})

            local places, source = QuestRelevance.GetPlaces(quest)
            assert.are.same({{ARATHI}, {DUSKWOOD}}, places)
            assert.are.equal("fallback", source)
        end)

        it("distinguishes a quest without objectives from a missing turn-in in the same zone", function()
            local quest = _Quest({zoneOrSort = ARATHI, Finisher = {NPC = {1}}}, {})
            local _, source = QuestRelevance.GetPlaces(quest)
            assert.are.equal("fallback", source)
            npcZoneIds[1] = ARATHI
            _, source = QuestRelevance.GetPlaces(quest)
            assert.are.equal("turnIn", source)
        end)
    end)

    describe("Rate", function()
        ---@param quest TrackerQuest
        ---@param zone AreaId?
        ---@param recent? AreaId[]
        local function _Rate(quest, zone, recent)
            return {QuestRelevance.Rate(quest, zone, recent)}
        end

        it("scores a quest by its best place: how near, divided by how many zones it can be done in", function()
            npcZoneIds[1] = ARATHI
            items[9] = _ItemFromZones({WETLANDS, DUSKWOOD, STORMWIND})
            -- Next door in one zone (0.5) beats here, but in one of three zones (1/3). The 1/3 is the specific work here.
            local quest = _Quest({}, {{Type = "monster", Id = 1}, {Type = "item", Id = 9}})

            assert.are.same({"current", 0.5, 1 / 3, 0}, _Rate(quest, WETLANDS))
        end)

        it("takes the best place, not the sum of its places", function()
            npcZoneIds[1], npcZoneIds[2] = WETLANDS, WETLANDS
            local quest = _Quest({}, {{Type = "monster", Id = 1}, {Type = "monster", Id = 2}})

            assert.are.same({"current", 1, 1, 0}, _Rate(quest, WETLANDS))
        end)

        it("scores work in the player's zone 1 and next door a half", function()
            npcZoneIds[1] = WETLANDS

            assert.are.same({"current", 1, 1, 0}, _Rate(_Quest({}, {{Type = "monster", Id = 1}}), WETLANDS))
            assert.are.same({"neighbour", 0.5, 0, 0}, _Rate(_Quest({}, {{Type = "monster", Id = 1}}), ARATHI))
        end)

        it("counts work in the zones the player was in before as recent, the last one a half, the one before a quarter", function()
            npcZoneIds[1], npcZoneIds[2], npcZoneIds[3] = DUSKWOOD, STORMWIND, ARATHI
            local recent = {DUSKWOOD, STORMWIND, ARATHI}

            assert.are.same({"recent", 0.5, 0, 1}, _Rate(_Quest({}, {{Type = "monster", Id = 1}}), LOCH_MODAN, recent))
            assert.are.same({"recent", 0.25, 0, 0}, _Rate(_Quest({}, {{Type = "monster", Id = 2}}), LOCH_MODAN, recent))
            -- Only the last two zones count.
            assert.are.same({"far", 0, 0, 0}, _Rate(_Quest({}, {{Type = "monster", Id = 3}}), LOCH_MODAN, recent))
        end)

        it("prefers next door to recent for the tier", function()
            npcZoneIds[1], npcZoneIds[2] = ARATHI, DUSKWOOD
            local quest = _Quest({}, {{Type = "monster", Id = 1}, {Type = "monster", Id = 2}})

            assert.are.same({"neighbour", 0.5, 0, 1}, _Rate(quest, WETLANDS, {DUSKWOOD}))
        end)

        it("has no recent work without the recent zones", function()
            npcZoneIds[1] = DUSKWOOD

            assert.are.same({"far", 0, 0, 0}, _Rate(_Quest({}, {{Type = "monster", Id = 1}}), LOCH_MODAN))
        end)

        it("counts no recent zones inside the dungeon the player is in", function()
            npcZoneIds[1] = DUSKWOOD

            assert.are.same({"far", 0, 0, 0}, _Rate(_Quest({}, {{Type = "monster", Id = 1}}), GNOMEREGAN, {DUSKWOOD}))
        end)

        it("scores nothing for a quest without a location", function()
            assert.are.same({"noLocation", 0, 0, 0}, _Rate(_Quest({}, {{Type = "reputation", Id = 1}}), WETLANDS))
        end)

        it("counts work that can be done here and almost anywhere as local without giving it priority over specific work", function()
            -- Dusky Crab Cakes in Wetlands: Gooey Spider Legs drop in four zones of this test, one of them Wetlands.
            items[2251] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
            local quest = _Quest({zoneOrSort = DUSKWOOD}, {{Type = "item", Id = 2251}})

            assert.are.same({"current", 0.25, 0, 0}, _Rate(quest, WETLANDS))
        end)

        it("counts specific work in the zone the player just left, also when that zone borders theirs", function()
            npcZoneIds[1] = ARATHI

            assert.are.same({"neighbour", 0.5, 0, 1}, _Rate(_Quest({}, {{Type = "monster", Id = 1}}), WETLANDS, {ARATHI}))
        end)

        it("does not count work in the zone the player just left that can be done almost anywhere", function()
            items[2251] = _ItemFromZones({WETLANDS, ARATHI, LOCH_MODAN, DUSKWOOD})
            local quest = _Quest({}, {{Type = "item", Id = 2251}})

            -- Wetlands borders Dun Morogh and Loch Modan was the last zone, both ½, over four zones.
            assert.are.same({"neighbour", 0.125, 0, 0}, _Rate(quest, DUN_MOROGH, {LOCH_MODAN}))
        end)
    end)
end)
