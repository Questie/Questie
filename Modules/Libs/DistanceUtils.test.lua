dofile("setupTests.lua")

describe("DistanceUtils", function()
    ---@type ZoneDB
    local ZoneDB
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieLib
    local QuestieLib

    ---@type DistanceUtils
    local DistanceUtils

    ---@type HBD
    local HBDMock

    local match = require("luassert.match")
    local _ = match._ -- any match

    before_each(function()
        HBDMock = QuestieLoader:ImportModule("HBD")
        HBDMock.GetPlayerWorldPosition = function() end
        HBDMock.GetWorldCoordinatesFromZone = function() end

        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")

        dofile("Modules/Libs/DistanceUtils.lua")
        DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
    end)

    describe("GetNearestSpawn", function()
        it("should return the nearest spawn", function()
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return 50, 50, 1
            end)
            HBDMock.GetWorldCoordinatesFromZone = spy.new(function(_, _, _, uiMapId)
                if uiMapId == 200 then
                    return 123, 456, 1
                end
                return 0, 0, 2
            end)
            QuestieLib.Euclid = spy.new(function(_, _, dX)
                return dX == 123 and 0 or 100
            end)
            ZoneDB.GetUiMapIdByAreaId = spy.new(function(_, zoneId)
                return zoneId == 1 and 200 or 300
            end)
            local spawns = {
                [1] = {{50,50}},
                [2] = {{60,60}},
            }

            local bestSpawn, bestSpawnZone, bestDistance = DistanceUtils.GetNearestSpawn(spawns)

            assert.same({50,50}, bestSpawn)
            assert.is_equal(1, bestSpawnZone)
            assert.is_equal(0, bestDistance)

            assert.spy(HBDMock.GetPlayerWorldPosition).was.called()
            assert.spy(ZoneDB.GetUiMapIdByAreaId).was.called_with(_, 1)
            assert.spy(HBDMock.GetWorldCoordinatesFromZone).was.called_with(HBDMock, 0.5, 0.5, 200)
            assert.spy(QuestieLib.Euclid).was.called_with(50, 50, 123, 456)
        end)

        it("measures from a given position instead of where the player stands", function()
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return 50, 50, 1
            end)
            HBDMock.GetWorldCoordinatesFromZone = function()
                return 123, 456, 1
            end
            QuestieLib.Euclid = spy.new(function() return 10 end)
            ZoneDB.GetUiMapIdByAreaId = function() return 200 end

            local _, _, distance = DistanceUtils.GetNearestSpawn({[1] = {{50, 50}}}, {x = 7, y = 8, instance = 1})

            assert.is_equal(10, distance)
            assert.spy(QuestieLib.Euclid).was.called_with(7, 8, 123, 456)
            assert.spy(HBDMock.GetPlayerWorldPosition).was.not_called()
        end)

        it("should compare dungeon location when spawn is in dungeon", function()
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return 60, 60, 3
            end)
            HBDMock.GetWorldCoordinatesFromZone = spy.new(function(_, _, _, uiMapId)
                if uiMapId == 200 then
                    return 123, 456, 3
                end
                return 0, 0, 1
            end)
            QuestieLib.Euclid = spy.new(function(_, _, dX)
                return dX == 123 and 0 or 100
            end)
            ZoneDB.GetDungeonLocation = spy.new(function()
                return {{3,60,60}}
            end)
            ZoneDB.GetUiMapIdByAreaId = spy.new(function(_, zoneId)
                return zoneId == 3 and 200 or 300
            end)
            local spawns = {
                [1] = {{50,50}},
                [2] = {{-1,-1}},
            }

            local bestSpawn, bestSpawnZone, bestDistance = DistanceUtils.GetNearestSpawn(spawns)

            assert.same({60,60}, bestSpawn)
            assert.is_equal(3, bestSpawnZone)
            assert.is_equal(0, bestDistance)

            assert.spy(ZoneDB.GetDungeonLocation).was.called_with(_, 2)
        end)

        it("should use 0 values when player position can not be determined", function()
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return nil, nil, 2
            end)
            HBDMock.GetWorldCoordinatesFromZone = spy.new(function(_, _, _, uiMapId)
                if uiMapId == 200 then
                    return 123, 456, 2
                end
                return 0, 0, 1
            end)
            QuestieLib.Euclid = spy.new(function(_, _, dX)
                return dX == 123 and 0 or 100
            end)
            ZoneDB.GetUiMapIdByAreaId = spy.new(function(_, zoneId)
                return zoneId == 2 and 200 or 300
            end)
            local spawns = {
                [1] = {{50,50}},
                [2] = {{60,60}},
            }

            local bestSpawn, bestSpawnZone, bestDistance = DistanceUtils.GetNearestSpawn(spawns)

            assert.same({60,60}, bestSpawn)
            assert.is_equal(2, bestSpawnZone)
            assert.is_equal(0, bestDistance)

            assert.spy(QuestieLib.Euclid).was.called_with(0, 0, 123, 456)
        end)

        it("should error once when dungeon location is not found", function()
            _G.Questie.Error = spy.new(function() end)
            ZoneDB.GetDungeonLocation = spy.new(function()
                return nil
            end)
            local spawns = {
                [2] = {{-1,-1}},
            }

            DistanceUtils.GetNearestSpawn(spawns)
            DistanceUtils.GetNearestSpawn(spawns)

            assert.spy(_G.Questie.Error).was.called(1)
            assert.spy(_G.Questie.Error).was.called_with("No dungeon location found for zoneId:", 2, "Please report this on Github or Discord!")
        end)
    end)

    describe("GetNearestObjective", function()
        it("should return the nearest objective", function()
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return 60, 60, 2
            end)
            ZoneDB.GetUiMapIdByAreaId = spy.new(function(_, zoneId)
                return zoneId == 1 and 200 or 300
            end)
            HBDMock.GetWorldCoordinatesFromZone = spy.new(function(_, _, _, uiMapId)
                if uiMapId == 300 then
                    return 123, 456, 2
                end
                return 0, 0, 1
            end)
            QuestieLib.Euclid = spy.new(function(_, _, dX)
                return dX == 123 and 0 or 100
            end)
            local objectiveSpawnList = {{
                Name = "Objective 1",
                Spawns = {
                    [1] = {{50,50}},
                }
            }, {
                Name = "Objective 2",
                Spawns = {
                    [2] = {{60,60}},
                }
            }}

            local bestSpawn, bestSpawnZone, bestSpawnName, bestDistance = DistanceUtils.GetNearestObjective(objectiveSpawnList)

            assert.same({60,60}, bestSpawn)
            assert.is_equal(2, bestSpawnZone)
            assert.is_equal("Objective 2", bestSpawnName)
            assert.is_equal(0, bestDistance)
        end)

        it("measures each spawn list from a given position", function()
            local from = {x = 7, y = 8, instance = 1}
            DistanceUtils.GetNearestSpawn = spy.new(function() return {50, 50}, 1, 10 end)

            DistanceUtils.GetNearestObjective({{Name = "Wolf", Spawns = {[1] = {{50, 50}}}}}, from)

            assert.spy(DistanceUtils.GetNearestSpawn).was.called_with({[1] = {{50, 50}}}, from)
        end)

        it("should handle nil objectiveSpawnList", function()
            local bestSpawn, bestSpawnZone, bestSpawnName, bestDistance = DistanceUtils.GetNearestObjective(nil)

            assert.is_nil(bestSpawn)
            assert.is_nil(bestSpawnZone)
            assert.is_nil(bestSpawnName)
            assert.is_equal(999999999, bestDistance)
        end)
    end)

    describe("GetNearestFinisherOrStarter", function()
        it("should return the nearest NPC location", function()
            QuestieDB.GetNPC = spy.new(function(_, id)
                if id == 123 then
                    return { id = 123, name = "Finisher 1", spawns = {[1]={{50,50}}}, friendly = true }
                else
                    return { id = 456, name = "Finisher 2", spawns = {[2]={{60,60}}}, friendly = true }
                end
            end)
            QuestieDB.GetObject = spy.new(function() end)
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return 60, 60, 2
            end)
            ZoneDB.GetUiMapIdByAreaId = spy.new(function(_, zoneId)
                return zoneId == 1 and 200 or 300
            end)
            HBDMock.GetWorldCoordinatesFromZone = spy.new(function(_, _, _, uiMapId)
                if uiMapId == 300 then
                    return 123, 456, 2
                end
                return 0, 0, 1
            end)
            QuestieLib.Euclid = spy.new(function(_, _, dX)
                return dX == 123 and 0 or 100
            end)
            local finisher = {NPC = {123,456}}

            local bestSpawn, bestSpawnZone, bestSpawnName, bestDistance = DistanceUtils.GetNearestFinisherOrStarter(finisher)

            assert.same({60,60}, bestSpawn)
            assert.is_equal(2, bestSpawnZone)
            assert.is_equal("Finisher 2", bestSpawnName)
            assert.is_equal(0, bestDistance)

            assert.spy(QuestieDB.GetObject).was.not_called()
        end)

        it("should return the nearest object location", function()
            QuestieDB.GetNPC = spy.new(function() end)
            QuestieDB.GetObject = spy.new(function(_, id)
                if id == 123 then
                    return { id = 123, name = "Finisher 1", spawns = {[1]={{50,50}}} }
                else
                    return { id = 456, name = "Finisher 2", spawns = {[2]={{60,60}}} }
                end
            end)
            HBDMock.GetPlayerWorldPosition = spy.new(function()
                return 60, 60, 2
            end)
            ZoneDB.GetUiMapIdByAreaId = spy.new(function(_, zoneId)
                return zoneId == 1 and 200 or 300
            end)
            HBDMock.GetWorldCoordinatesFromZone = spy.new(function(_, _, _, uiMapId)
                if uiMapId == 300 then
                    return 123, 456, 2
                end
                return 0, 0, 1
            end)
            QuestieLib.Euclid = spy.new(function(_, _, dX)
                return dX == 123 and 0 or 100
            end)
            local finisher = {GameObject = {123,456}}

            local bestSpawn, bestSpawnZone, bestSpawnName, bestDistance = DistanceUtils.GetNearestFinisherOrStarter(finisher)

            assert.same({60,60}, bestSpawn)
            assert.is_equal(2, bestSpawnZone)
            assert.is_equal("Finisher 2", bestSpawnName)
            assert.is_equal(0, bestDistance)

            assert.spy(QuestieDB.GetNPC).was.not_called()
        end)

        it("should return the nearest location", function()
            QuestieDB.GetNPC = function(_, id)
                if id == 123 then
                    return { id = 123, name = "Finisher NPC 1", spawns = {[1]={{50,50}}}, friendly = true }
                else
                    return { id = 456, name = "Finisher NPC 2", spawns = {[2]={{60,60}}}, friendly = true }
                end
            end
            QuestieDB.GetObject = function(_, id)
                if id == 123 then
                    return { id = 123, name = "Finisher Object 1", spawns = {[3]={{70,70}}} }
                else
                    return { id = 456, name = "Finisher Object 2", spawns = {[4]={{80,80}}} }
                end
            end
            HBDMock.GetPlayerWorldPosition = function()
                return 60, 60, 4
            end
            ZoneDB.GetUiMapIdByAreaId = function(_, zoneId)
                if zoneId == 1 then
                    return 100
                elseif zoneId == 2 then
                    return 200
                elseif zoneId == 3 then
                    return 300
                end
                return 400
            end
            HBDMock.GetWorldCoordinatesFromZone = function(_, _, _, uiMapId)
                if uiMapId == 400 then
                    return 123, 456, 4
                end
                return 0, 0, 1
            end
            QuestieLib.Euclid = function(_, _, dX)
                return dX == 123 and 0 or 100
            end
            local finisher = {NPC = {123,456}, GameObject = {123,456}}

            local bestSpawn, bestSpawnZone, bestSpawnName, bestDistance = DistanceUtils.GetNearestFinisherOrStarter(finisher)

            assert.same({80,80}, bestSpawn)
            assert.is_equal(4, bestSpawnZone)
            assert.is_equal("Finisher Object 2", bestSpawnName)
            assert.is_equal(0, bestDistance)
        end)

        it("measures the NPCs and objects from a given position", function()
            local from = {x = 7, y = 8, instance = 1}
            QuestieDB.GetNPC = function() return {name = "Finisher", friendly = true, spawns = {[1] = {{10, 10}}}} end
            QuestieDB.GetObject = function() return {name = "Chest", spawns = {[2] = {{20, 20}}}} end
            DistanceUtils.GetNearestSpawn = spy.new(function() return {50, 50}, 1, 10 end)

            DistanceUtils.GetNearestFinisherOrStarter({NPC = {123}, GameObject = {456}}, from)

            assert.spy(DistanceUtils.GetNearestSpawn).was.called_with({[1] = {{10, 10}}}, from)
            assert.spy(DistanceUtils.GetNearestSpawn).was.called_with({[2] = {{20, 20}}}, from)
        end)

        it("should skip unfriendly NPCs", function()
            QuestieDB.GetNPC = function(_, id)
                if id == 123 then
                    return { id = 123, name = "Finisher NPC 1", spawns = {[1]={{50,50}}}, friendly = true }
                else
                    return { id = 456, name = "Finisher NPC 2", spawns = {[2]={{60,60}}}, friendly = false }
                end
            end
            HBDMock.GetPlayerWorldPosition = function()
                return 60, 60, 2
            end
            ZoneDB.GetUiMapIdByAreaId = function()
                return 100
            end
            HBDMock.GetWorldCoordinatesFromZone = function()
                return 123, 456, 1
            end
            QuestieLib.Euclid = function()
                return 0
            end
            local finisher = {NPC = {123,456}}

            local bestSpawn, bestSpawnZone, bestSpawnName, bestDistance = DistanceUtils.GetNearestFinisherOrStarter(finisher)

            assert.same({50,50}, bestSpawn)
            assert.is_equal(1, bestSpawnZone)
            assert.is_equal("Finisher NPC 1", bestSpawnName)
            assert.is_equal(500000, bestDistance)
        end)
    end)

    describe("GetNearestSpawnForQuest", function()
        it("uses the finisher for additional Questie completion", function()
            local quest = {
                IsComplete = function() return 0 end,
                isComplete = true,
                Finisher = {NPC = {123}},
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function()
                return {60, 60}, 2, "Finisher", 100
            end)

            local spawn = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.same({60, 60}, spawn)
            assert.spy(DistanceUtils.GetNearestFinisherOrStarter).was.called_with(quest.Finisher, nil)
        end)

        it("does not route a failed quest to its finisher from a stale completion flag", function()
            local quest = {
                IsComplete = function() return -1 end,
                isComplete = true,
                Finisher = {}, Objectives = {}, SpecialObjectives = {},
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function() end)

            assert.is_nil(DistanceUtils.GetNearestSpawnForQuest(quest))
            assert.spy(DistanceUtils.GetNearestFinisherOrStarter).was.not_called()
        end)

        it("passes a given position on to the finisher and to every objective", function()
            local from = {x = 7, y = 8, instance = 1}
            local complete = {IsComplete = function() return 1 end, Finisher = {NPC = {123}}}
            local open = {
                IsComplete = function() return 0 end,
                Objectives = {{spawnList = {123}, Needed = 1, Collected = 0}},
                SpecialObjectives = {{spawnList = {456}, Needed = 1, Collected = 0}},
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function() end)
            DistanceUtils.GetNearestObjective = spy.new(function() return {60, 60}, 2, "Objective", 100 end)

            DistanceUtils.GetNearestSpawnForQuest(complete, from)
            DistanceUtils.GetNearestSpawnForQuest(open, from)

            assert.spy(DistanceUtils.GetNearestFinisherOrStarter).was.called_with(complete.Finisher, from)
            assert.spy(DistanceUtils.GetNearestObjective).was.called_with({123}, from)
            assert.spy(DistanceUtils.GetNearestObjective).was.called_with({456}, from)
        end)

        it("should return finisher when quest is complete", function()
            local quest = {
                IsComplete = function() return 1 end,
                Finisher = {123}
            }
            DistanceUtils.GetNearestFinisherOrStarter = function()
                return {60,60}, 2, "Finisher", 100
            end
            DistanceUtils.GetNearestObjective = spy.new(function() end)

            local spawn, zone, name, distance = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.same({60,60}, spawn)
            assert.is_equal(2, zone)
            assert.is_equal("Finisher", name)
            assert.is_equal(100, distance)

            assert.spy(DistanceUtils.GetNearestObjective).was.not_called()
        end)

        it("should return nearest objective when quest is not complete", function()
            local quest = {
                IsComplete = function() return 0 end,
                Finisher = {123},
                Objectives = {
                    {spawnList = {123}, Needed = 1, Collected = 0}
                },
                SpecialObjectives = {}
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function() end)
            DistanceUtils.GetNearestObjective = spy.new(function()
                return {60,60}, 2, "Objective", 100
            end)

            local spawn, zone, name, distance = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.same({60,60}, spawn)
            assert.is_equal(2, zone)
            assert.is_equal("Objective", name)
            assert.is_equal(100, distance)

            assert.spy(DistanceUtils.GetNearestObjective).was.called_with({123}, nil)
            assert.spy(DistanceUtils.GetNearestFinisherOrStarter).was.not_called()
        end)

        it("should return nearest specialObjective when quest is not complete", function()
            local quest = {
                IsComplete = function() return 0 end,
                Finisher = {123},
                Objectives = {},
                SpecialObjectives = {
                    {spawnList = {123}, Needed = 1, Collected = 0}
                }
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function() end)
            DistanceUtils.GetNearestObjective = spy.new(function()
                return {60,60}, 2, "Objective", 100
            end)

            local spawn, zone, name, distance = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.same({60,60}, spawn)
            assert.is_equal(2, zone)
            assert.is_equal("Objective", name)
            assert.is_equal(100, distance)

            assert.spy(DistanceUtils.GetNearestObjective).was.called_with({123}, nil)
            assert.spy(DistanceUtils.GetNearestFinisherOrStarter).was.not_called()
        end)

        it("should skip complete objectives", function()
            local quest = {
                IsComplete = function() return 0 end,
                Finisher = {123},
                Objectives = {
                    {spawnList = {123}, Needed = 1, Collected = 1},
                    {spawnList = {456}, Needed = 1, Collected = 0},
                },
                SpecialObjectives = {}
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function() end)
            DistanceUtils.GetNearestObjective = spy.new(function()
                return {60,60}, 2, "Objective", 100
            end)

            local spawn, zone, name, distance = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.same({60,60}, spawn)
            assert.is_equal(2, zone)
            assert.is_equal("Objective", name)
            assert.is_equal(100, distance)

            assert.spy(DistanceUtils.GetNearestObjective).was.called_with({456}, nil)
            assert.spy(DistanceUtils.GetNearestObjective).was.not_called_with({123}, nil)
        end)

        it("should skip complete specialObjectives", function()
            local quest = {
                IsComplete = function() return 0 end,
                Finisher = {123},
                Objectives = {},
                SpecialObjectives = {
                    {spawnList = {123}, Needed = 1, Collected = 1},
                    {spawnList = {456}, Needed = 1, Collected = 0},
                }
            }
            DistanceUtils.GetNearestFinisherOrStarter = spy.new(function() end)
            DistanceUtils.GetNearestObjective = spy.new(function()
                return {60,60}, 2, "Objective", 100
            end)

            local spawn, zone, name, distance = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.same({60,60}, spawn)
            assert.is_equal(2, zone)
            assert.is_equal("Objective", name)
            assert.is_equal(100, distance)

            assert.spy(DistanceUtils.GetNearestObjective).was.called_with({456}, nil)
            assert.spy(DistanceUtils.GetNearestObjective).was.not_called_with({123}, nil)
        end)

        it("should skip special objectives that do not have a spawnList yet", function()
            local quest = {
                IsComplete = function() return 0 end,
                Finisher = {123},
                Objectives = {},
                SpecialObjectives = {
                    {Id = 1}
                }
            }
            DistanceUtils.GetNearestObjective = spy.new(function() end)

            local spawn, zone, name, distance = DistanceUtils.GetNearestSpawnForQuest(quest)

            assert.is_nil(spawn)
            assert.is_nil(zone)
            assert.is_nil(name)
            assert.is_equal(999999999, distance)

            assert.spy(DistanceUtils.GetNearestObjective).was.not_called()
        end)
    end)
end)
