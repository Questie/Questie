dofile("setupTests.lua")

describe("JourneyChainPlaces", function()
    ---@type JourneyChainPlaces
    local JourneyChainPlaces
    local quests, npcs, status, shownOnMap

    local ELWYNN, TELDRASSIL, TANARIS = 12, 141, 440

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        quests, npcs, status, shownOnMap = {}, {}, "available", {}
        QuestieLoader:ImportModule("JourneyChainStatus").Get = function() return status end
        local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.QueryQuestSingle = function(id, field) return quests[id][field] end
        QuestieDB.GetNPC = function(_, id) return npcs[id] end
        QuestieDB.GetObject = function(_, id) return id == 50 and {id = 50, name = "Wanted Poster", spawns = ELWYNN} or nil end
        QuestieDB.QueryItemSingle = function(id) return id == 60 and "Torn Letter" or nil end
        QuestieDB.IsFriendlyToPlayer = function(faction) return faction ~= "H" end
        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetColoredQuestName = function(_, id) return "[" .. quests[id].level .. "] The Great Outdoors" end
        QuestieLib.GetClassString = function(_, classes) return classes == 1 and "Warrior" or "Mage" end
        QuestieLib.GetRaceString = function(_, races) return races == 1 and "Human" or "Gnome" end
        local JourneyEntityDetails = QuestieLoader:ImportModule("JourneyEntityDetails")
        JourneyEntityDetails.GetZoneId = function(spawns) return spawns end
        JourneyEntityDetails.GetPlace = function(_, entity)
            if not entity.spawns then return end
            return "zone " .. entity.spawns, function() shownOnMap[#shownOnMap + 1] = entity.name end
        end
        local names = {[ELWYNN] = "Elwynn Forest", [TELDRASSIL] = "Teldrassil", [TANARIS] = "Tanaris"}
        QuestieLoader:ImportModule("ZoneDB").GetZoneName = function(id) return names[id] end
        local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
        JourneyNameColors.Npc = function(_, name) return name end
        JourneyNameColors.Object = function(name) return name end
        JourneyNameColors.Item = function(_, name) return name end

        dofile("Modules/Journey/Details/JourneyChainPlaces.lua")
        JourneyChainPlaces = QuestieLoader:ImportModule("JourneyChainPlaces")
    end)

    ---@param id number Of the quest, and of the NPC that starts it
    local function AddQuest(id, name, zoneId, fields)
        npcs[id] = {id = id, name = name, spawns = zoneId}
        quests[id] = {startedBy = {{id}}, level = 6}
        for field, value in pairs(fields or {}) do quests[id][field] = value end
    end

    describe("GetVersionNames", function()
        it("should tell versions apart by the zone they start in", function()
            AddQuest(1, "Sam", ELWYNN)
            AddQuest(2, "Lyreena", TELDRASSIL)

            assert.are_same({[1] = "Elwynn Forest", [2] = "Teldrassil"}, JourneyChainPlaces.GetVersionNames({1, 2}))
        end)

        it("should name who starts them if two are in the same zone", function()
            AddQuest(1, "Sam", ELWYNN)
            AddQuest(2, "Lyreena", TELDRASSIL)
            AddQuest(3, "Eric", ELWYNN)

            assert.are_same({[1] = "Sam", [2] = "Lyreena", [3] = "Eric"}, JourneyChainPlaces.GetVersionNames({1, 2, 3}))
        end)

        it("should say for whom they are if the same NPC starts them", function()
            AddQuest(1, "Sam", ELWYNN, {requiredClasses = 1})
            AddQuest(2, "Sam", ELWYNN, {requiredClasses = 128})
            assert.are_same({[1] = "Warrior", [2] = "Mage"}, JourneyChainPlaces.GetVersionNames({1, 2}))

            AddQuest(1, "Sam", ELWYNN, {requiredRaces = 1})
            AddQuest(2, "Sam", ELWYNN, {requiredRaces = 64})
            assert.are_same({[1] = "Human", [2] = "Gnome"}, JourneyChainPlaces.GetVersionNames({1, 2}))
        end)

        it("should have none if nothing tells all of them apart, or if their level already does", function()
            AddQuest(1, "Sam", ELWYNN)
            AddQuest(2, "Sam", ELWYNN)
            assert.is_nil(JourneyChainPlaces.GetVersionNames({1, 2}))

            AddQuest(3, "Lyreena", TELDRASSIL, {level = 20})
            assert.is_nil(JourneyChainPlaces.GetVersionNames({1, 3}))
        end)
    end)

    describe("GetTarget", function()
        ---@return table Name, place, and "start" or "end"
        local function GetTarget(id)
            local target = JourneyChainPlaces.GetTarget(id)
            return target and {target.name, target.place or "nowhere", target.isEnd and "end" or "start"}
        end

        it("should be who starts a quest, or who ends one in the quest log", function()
            AddQuest(1, "Sam", ELWYNN, {finishedBy = {{2}}})
            npcs[2] = {id = 2, name = "Lyreena", spawns = TELDRASSIL}

            for _, name in ipairs({"available", "locked", "missing", "unobtainable"}) do
                status = name
                assert.are_same({"Sam", "zone 12", "start"}, GetTarget(1))
            end
            for _, name in ipairs({"active", "ready"}) do
                status = name
                assert.are_same({"Lyreena", "zone 141", "end"}, GetTarget(1))
            end
            status = "completed"
            assert.is_nil(GetTarget(1))
        end)

        it("should show on the map who it names", function()
            AddQuest(1, "Sam", ELWYNN)

            JourneyChainPlaces.GetTarget(1).showOnMap()

            assert.are_same({"Sam"}, shownOnMap)
        end)

        it("should prefer an NPC that is friendly to the player, but name another one before nobody", function()
            AddQuest(1, "Thrall's Guard", TANARIS)
            npcs[1].friendlyToFaction = "H"
            assert.are_same({"Thrall's Guard", "zone 440", "start"}, GetTarget(1))

            npcs[2] = {id = 2, name = "Sam", spawns = ELWYNN, friendlyToFaction = "A"}
            quests[1].startedBy = {{1, 2}}
            assert.are_same({"Sam", "zone 12", "start"}, GetTarget(1))
        end)

        it("should be an object, or an item, which is nowhere on the map", function()
            quests[1], quests[2], quests[3] = {startedBy = {nil, {50}}}, {startedBy = {nil, nil, {60}}}, {}

            assert.are_same({"Wanted Poster", "zone 12", "start"}, GetTarget(1))
            assert.are_same({"Torn Letter", "nowhere", "start"}, GetTarget(2))
            assert.is_nil(JourneyChainPlaces.GetTarget(2).showOnMap)
            assert.is_nil(GetTarget(3))
        end)
    end)
end)
