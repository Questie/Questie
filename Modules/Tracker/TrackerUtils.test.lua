dofile("setupTests.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
dofile("Modules/Quest/ActiveQuests.lua")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
local stub = require("luassert.stub")

local _GetMockedLine

describe("TrackerUtils", function()
    ---@type ZoneIDs
    local ZoneIDs
    ---@type QuestieLib
    local QuestieLib
    ---@type TrackerLinePool
    local TrackerLinePool
    ---@type TrackerUtils
    local TrackerUtils
    ---@type Expansions
    local Expansions
    ---@type QuestieTracker
    local QuestieTracker

    local TrackerData, trackerQuests
    local originalSpecialItemInfo
    local originalGlobals, originalExpansion, originalIsCata, originalIsWotlk
    local globalNames = {"C_Map", "GetNumQuestWatches", "GetQuestLogIndexByID",
        "IsQuestWatched", "GetQuestLogCompletionText"}
    local rePositionLineMock
    local match = require("luassert.match")
    local _ = match._ -- any match

    local getItemSpellMock, isEquippableItemMock, isItemLootableMock, isAddOnLoadedMock
    local getItemCountMock

    before_each(function()
        originalGlobals = {}
        for _, name in ipairs(globalNames) do originalGlobals[name] = _G[name] end
        originalExpansion = QuestieLoader:ImportModule("Expansions").Current
        originalIsCata, originalIsWotlk = Questie.IsCata, Questie.IsWotlk
        Questie.db.profile = {
            trackerShowCompleteQuests = true,
            trackerZoneSort = "alphabetical",
            trackerQuestSort = "level",
        }
        Questie.db.char = {
            collapsedQuests = {},
            collapsedZones = {},
            trackerLazyZones = {},
        }
        CreateFrame.resetMockedFrames()
        local compat = QuestieLoader:ImportModule("QuestieCompat")
        getItemSpellMock = stub(compat, "GetItemSpell")
        isEquippableItemMock = stub(compat, "IsEquippableItem", function() return false end)
        isItemLootableMock = stub(compat, "IsItemLootable", function() return false end)
        isAddOnLoadedMock = stub(compat, "IsAddOnLoaded", function() return false end)
        getItemCountMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetItemCount", function() return 0 end)

        Expansions = QuestieLoader:ImportModule("Expansions")
        ZoneIDs = QuestieLoader:ImportModule("ZoneDB").zoneIDs
        dofile("Modules/Libs/QuestieLib.lua")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        ActiveQuests.Reset()
        local Polygon = QuestieLoader:ImportModule("QuestiePolygon")
        Polygon.GetObjectiveMarkers = function() return {} end
        Polygon.ScheduleRefresh = function() end
        QuestieLoader:ImportModule("QuestieWaypoints").SetSolo = spy.new(function() end)
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        QuestieTracker.GetNumTrackedQuests = function() return 0 end
        QuestieTracker.IsTrackedByQuestie = function() return false end
        QuestieLoader:ImportModule("TrackerLayout").GetMargins = function() return {quest = 43, itemButtonLeft = 17} end
        trackerQuests = {}
        TrackerData = QuestieLoader:ImportModule("TrackerData")
        TrackerData.Refresh = spy.new(function() return trackerQuests end)
        TrackerData.GetQuests = function() return trackerQuests end
        TrackerData.GetQuest = function(id) return trackerQuests[id] end
        TrackerData.RefreshQuest = spy.new(function(id) return trackerQuests[id] end)
        QuestieLoader:ImportModule("TrackerRecipes").HasShownRecipes = function() return false end
        dofile("Modules/Tracker/TrackerMapEligibility.lua")
        originalSpecialItemInfo = _G.GetQuestLogSpecialItemInfo
        _G.GetQuestLogSpecialItemInfo = nil
        TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
        QuestieLoader:ImportModule("TrackerItemButton")

        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/Sorter/Sorter.lua")
        dofile("Modules/Tracker/Sorter/QuestSort.lua")
        dofile("Modules/Tracker/Sorter/ZoneSort.lua")
        dofile("Modules/Tracker/TrackerUtils.lua")
        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")

        rePositionLineMock = spy.new(function() end)
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do _G[name] = originalGlobals[name] end
        Expansions.Current = originalExpansion
        Questie.IsCata, Questie.IsWotlk = originalIsCata, originalIsWotlk
        _G.GetQuestLogSpecialItemInfo = originalSpecialItemInfo
        getItemCountMock:revert()
        getItemSpellMock:revert()
        isEquippableItemMock:revert()
        isItemLootableMock:revert()
        isAddOnLoadedMock:revert()
    end)

    describe("FlashFinisher", function()
        local flashMock, QuestieMap, originalQuestIdFrames

        before_each(function()
            flashMock = spy.new(function() end)
            QuestieLoader:ImportModule("MapIconFlash").Flash = flashMock
            QuestieMap = QuestieLoader:ImportModule("QuestieMap")
            originalQuestIdFrames = QuestieMap.questIdFrames
        end)

        after_each(function()
            _G.QuestieFlashTestIcon, _G.QuestieFlashTestMinimapIcon = nil, nil
            QuestieMap.questIdFrames = originalQuestIdFrames
        end)

        it("should flash the world map icons of the quest", function()
            local icon = {}
            _G.QuestieFlashTestIcon = icon
            QuestieMap.questIdFrames = {[54] = {"QuestieFlashTestIcon"}}

            TrackerUtils:FlashFinisher({Id = 54})

            assert.spy(flashMock).was.called_with({icon})
        end)

        it("should not flash minimap icons", function()
            local icon = {}
            _G.QuestieFlashTestIcon = icon
            _G.QuestieFlashTestMinimapIcon = {miniMapIcon = true}
            QuestieMap.questIdFrames = {[54] = {"QuestieFlashTestIcon", "QuestieFlashTestMinimapIcon"}}

            TrackerUtils:FlashFinisher({Id = 54})

            assert.spy(flashMock).was.called_with({icon})
        end)
    end)

    describe("show on map", function()
        local openMock, nearestObjectiveMock, nearestFinisherMock, uiMapIdMock, originalWorldMapFrame, nearestSpawnMock

        local flash, map, originalFrames
        before_each(function()
            flash = QuestieLoader:ImportModule("MapIconFlash")
            flash.Flash = spy.new(function() end)
            flash.Pulse = spy.new(function() end)
            map = QuestieLoader:ImportModule("QuestieMap")
            originalFrames = map.questIdFrames
            _G.QuestieFlashTestIcon = {}
            map.questIdFrames = {[100] = {"QuestieFlashTestIcon"}}
            local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
            openMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "OpenWorldMap", function() return true end)
            nearestObjectiveMock = stub(DistanceUtils, "GetNearestObjective", function() return {50, 50}, 12 end)
            nearestFinisherMock = stub(DistanceUtils, "GetNearestFinisherOrStarter", function() return {50, 50}, 12 end)
            uiMapIdMock = stub(QuestieLoader:ImportModule("ZoneDB"), "GetUiMapIdByAreaId", function() return 1429 end)
            originalWorldMapFrame = _G.WorldMapFrame
            _G.WorldMapFrame = {Show = spy.new(function() end), SetMapID = spy.new(function() end)}
            TrackerUtils.FlashObjective = function() end
        end)

        after_each(function()
            _G.QuestieFlashTestIcon = nil
            map.questIdFrames = originalFrames
            openMock:revert()
            nearestObjectiveMock:revert()
            nearestFinisherMock:revert()
            uiMapIdMock:revert()
            if nearestSpawnMock then
                nearestSpawnMock:revert()
                nearestSpawnMock = nil
            end
            _G.WorldMapFrame = originalWorldMapFrame
        end)

        it("should let the client open the map for an objective", function()
            TrackerUtils:ShowObjectiveOnMap({spawnList = {}})

            assert.stub(openMock).was.called_with(1429)
            assert.spy(WorldMapFrame.Show).was_not.called()
            assert.spy(WorldMapFrame.SetMapID).was_not.called()
        end)

        it("isolates an explicitly selected finisher even when the quest is focused", function()
            Questie.db.char.TrackerFocus = 100
            TrackerUtils:ShowFinisherOnMap({Id = 100, Finisher = {}})

            assert.spy(flash.Flash).was.called_with({_G.QuestieFlashTestIcon})
            assert.spy(flash.Pulse).was.not_called()

            assert.stub(openMock).was.called_with(1429)
            assert.spy(WorldMapFrame.Show).was_not.called()
            assert.spy(WorldMapFrame.SetMapID).was_not.called()
        end)

        it("pulses the nearest quest selection without hiding other icons on focus", function()
            local original = {Id = 100}
            local quest = {
                Id = 100, enrichment = original, Objectives = {{enrichment = {Index = 3, spawnList = {{}}}}},
                SpecialObjectives = {}, IsComplete = function() return 0 end,
            }
            trackerQuests[100] = quest
            nearestSpawnMock = stub(QuestieLoader:ImportModule("DistanceUtils"), "GetNearestSpawnForQuest", function() return {50, 60}, 40 end)

            local icons = {QuestieFlashTestIcon = _G.QuestieFlashTestIcon}
            local getFrames = stub(map, "GetFramesForQuest",
                ---@param _ QuestieMap
                ---@param id QuestId
                function(_, id) return id == 100 and icons or {} end)
            assert.is_true(TrackerUtils.ShowQuestOnMap(100, original))
            getFrames:revert()

            assert.stub(nearestSpawnMock).was.called_with(quest)
            assert.stub(uiMapIdMock).was.called_with(match.is_ref(QuestieLoader:ImportModule("ZoneDB")), 40)
            assert.stub(openMock).was.called_with(1429)
            assert.spy(flash.Pulse).was.called_with(icons)
            assert.spy(flash.Flash).was.not_called()
        end)

        it("should not flash the quest when the client blocks opening the map", function()
            local original = {Id = 100}
            trackerQuests[100] = {
                Id = 100, enrichment = original, Objectives = {{enrichment = {Index = 3, spawnList = {{}}}}},
                SpecialObjectives = {}, IsComplete = function() return 0 end,
            }
            nearestSpawnMock = stub(QuestieLoader:ImportModule("DistanceUtils"), "GetNearestSpawnForQuest", function() return {50, 60}, 40 end)
            openMock.invokes(function() return false end)

            assert.is_false(TrackerUtils.ShowQuestOnMap(100, original))

            assert.spy(flash.Pulse).was.not_called()
            assert.spy(flash.Flash).was.not_called()
        end)

        it("should not flash an objective, quest objectives or a finisher when the client blocks opening the map", function()
            openMock.invokes(function() return false end)
            TrackerUtils.FlashObjective = spy.new(function() end)
            TrackerUtils.FlashObjectives = spy.new(function() end)

            TrackerUtils:ShowObjectiveOnMap({spawnList = {}})
            TrackerUtils:ShowQuestObjectivesOnMap({{spawnList = {}}})
            TrackerUtils:ShowFinisherOnMap({Finisher = {}})

            assert.spy(TrackerUtils.FlashObjective).was.not_called()
            assert.spy(TrackerUtils.FlashObjectives).was.not_called()
            assert.spy(flash.Pulse).was.not_called()
            assert.spy(flash.Flash).was.not_called()
        end)

        it("should not open the map for a quest without spawns", function()
            local original = {Id = 100}
            trackerQuests[100] = {
                Id = 100, enrichment = original, Objectives = {{enrichment = {Index = 3, spawnList = {{}}}}},
                SpecialObjectives = {}, IsComplete = function() return 0 end,
            }
            nearestSpawnMock = stub(QuestieLoader:ImportModule("DistanceUtils"), "GetNearestSpawnForQuest", function() end)

            assert.is_false(TrackerUtils.ShowQuestOnMap(100, original))

            assert.stub(openMock).was.not_called()
            assert.spy(flash.Pulse).was.not_called()
            assert.spy(flash.Flash).was.not_called()
        end)

        it("should not open the map for a quest that can not be navigated", function()
            trackerQuests[91741] = {Id = 91741, Objectives = {}, SpecialObjectives = {}}

            assert.is_false(TrackerUtils.ShowQuestOnMap(91741))

            assert.stub(openMock).was.not_called()
            assert.spy(flash.Pulse).was.not_called()
            assert.spy(flash.Flash).was.not_called()
        end)

        describe("all quest objectives", function()
            local flashed, originalFlashObjectives

            before_each(function()
                originalFlashObjectives = TrackerUtils.FlashObjectives
                -- Each fake spawn list names its own zone and distance.
                QuestieLoader:ImportModule("DistanceUtils").GetNearestObjective = function(spawnList)
                    return spawnList.spawn, spawnList.zone, "Name", spawnList.distance
                end
                QuestieLoader:ImportModule("ZoneDB").GetUiMapIdByAreaId = function(_, zone) return zone + 1000 end
                flashed = nil
                TrackerUtils.FlashObjectives = function(_, objectives) flashed = objectives end
            end)

            after_each(function()
                TrackerUtils.FlashObjectives = originalFlashObjectives
            end)

            it("should open the map at the nearest objective and flash every objective", function()
                local far = {spawnList = {spawn = {2, 2}, zone = 2, distance = 50}}
                local near = {spawnList = {spawn = {3, 3}, zone = 3, distance = 20}}
                local objectives = {far, near}

                TrackerUtils:ShowQuestObjectivesOnMap(objectives)

                assert.stub(openMock).was.called_with(1003)
                assert.are.equal(objectives, flashed)
            end)

            it("does nothing when no objective has a spawn", function()
                TrackerUtils:ShowQuestObjectivesOnMap({{spawnList = {}}})

                assert.stub(openMock).was_not.called()
                assert.is_nil(flashed)
            end)
        end)
    end)

    describe("FlashObjectives", function()
        local flashMock

        before_each(function()
            flashMock = spy.new(function() end)
            QuestieLoader:ImportModule("MapIconFlash").Flash = flashMock
        end)

        it("should flash the icons of every objective together", function()
            local wolfIcon, bearIcon = {name = "wolf"}, {name = "bear"}
            local wolves = {AlreadySpawned = {{mapRefs = {wolfIcon}}}}
            local bears = {AlreadySpawned = {{mapRefs = {bearIcon}}}}

            TrackerUtils:FlashObjectives({wolves, bears})

            assert.spy(flashMock).was.called(1)
            local flashed = flashMock.calls[1].vals[1]
            table.sort(flashed, function(a, b) return a.name < b.name end)
            assert.are_same({bearIcon, wolfIcon}, flashed)
        end)

        it("should still flash a single objective", function()
            local icon = {}

            TrackerUtils:FlashObjective({AlreadySpawned = {{mapRefs = {icon}}}})

            assert.spy(flashMock).was.called_with({icon})
        end)

        it("should do nothing when no objective has spawned icons", function()
            TrackerUtils:FlashObjectives({{AlreadySpawned = {}}, {}})

            assert.spy(flashMock).was_not.called()
        end)
    end)

    describe("ShowQuestLog", function()
        local originals, legacyFrame, scrollBar
        local getIndexMock, selectMock, detailsMock, updateMock, printMock
        local originalIsForever
        local globalNames = {
            "QuestLogFrame", "QuestLogExFrame", "ClassicQuestLog", "QuestLogEx", "QuestLogListScrollFrame",
            "QuestLogListScrollFrameScrollBar", "QuestMapFrame_OpenToQuestDetails", "ShowUIPanel", "InCombatLockdown",
            "InputUtil", "C_QuestLog", "C_Map",
        }

        before_each(function()
            originals = {}
            for _, name in ipairs(globalNames) do
                originals[name] = _G[name]
                _G[name] = nil
            end
            legacyFrame = {IsShown = function() return false end}
            scrollBar = {GetValueStep = function() return 10 end, SetValue = spy.new(function() end)}
            _G.QuestLogFrame = legacyFrame
            _G.QuestLogListScrollFrame = {ScrollBar = scrollBar}
            _G.QuestMapFrame_OpenToQuestDetails = spy.new(function() end)
            _G.ShowUIPanel = spy.new(function() end)
            _G.InCombatLockdown = function() return false end
            local compat = QuestieLoader:ImportModule("QuestieCompat")
            getIndexMock = stub(compat, "GetQuestLogIndexByID", function() return 5 end)
            selectMock = stub(compat, "SelectQuestLogEntry")
            detailsMock = stub(compat, "QuestLog_UpdateQuestDetails")
            updateMock = stub(compat, "QuestLog_Update")
            printMock = stub(Questie, "Print")
            originalIsForever = Questie.IsForever
            dofile("Localization/l10n.lua")
            dofile("Modules/Tracker/TrackerUtils.lua")
        end)

        after_each(function()
            getIndexMock:revert()
            selectMock:revert()
            detailsMock:revert()
            updateMock:revert()
            printMock:revert()
            Questie.IsForever = originalIsForever
            for _, name in ipairs(globalNames) do _G[name] = originals[name] end
        end)

        it("opens and selects the Classic quest log when the map-details helper also exists", function()
            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(getIndexMock).was.called_with(783)
            assert.spy(selectMock).was.called_with(5)
            assert.spy(scrollBar.SetValue).was.called_with(scrollBar, 20)
            assert.spy(ShowUIPanel).was.called_with(legacyFrame)
            assert.spy(detailsMock).was.called(1)
            assert.spy(updateMock).was.called(1)
            assert.spy(_G.QuestMapFrame_OpenToQuestDetails).was.not_called()
        end)

        it("uses the modern quest ID route when no standalone quest log exists", function()
            _G.QuestLogFrame = nil
            _G.QuestLogListScrollFrame = nil
            dofile("Modules/Tracker/TrackerUtils.lua")

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(_G.QuestMapFrame_OpenToQuestDetails).was.called_with(783)
            assert.spy(getIndexMock).was.not_called()
            assert.spy(selectMock).was.not_called()
            assert.spy(scrollBar.SetValue).was.not_called()
            assert.spy(ShowUIPanel).was.not_called()
            assert.spy(detailsMock).was.not_called()
            assert.spy(updateMock).was.not_called()
        end)

        it("opens nothing and prints a hint on Forever with the gamepad UI", function()
            Questie.IsForever = true
            _G.InputUtil = {IsGamepadUIEnabled = function() return true end}
            _G.QuestLogFrame = nil
            _G.QuestLogListScrollFrame = nil
            dofile("Modules/Tracker/TrackerUtils.lua")

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(_G.QuestMapFrame_OpenToQuestDetails).was.not_called()
            assert.spy(ShowUIPanel).was.not_called()
            assert.spy(selectMock).was.not_called()
            assert.spy(printMock).was.called(1)
        end)

        it("should select the quest and open its map on Forever without the gamepad UI", function()
            Questie.IsForever = true
            _G.InputUtil = {IsGamepadUIEnabled = function() return false end}
            _G.C_QuestLog = {SetSelectedQuest = spy.new(function() end)}
            local compat = QuestieLoader:ImportModule("QuestieCompat")
            local mapStub = stub(compat, "GetQuestUiMapID", function() return 1429 end)
            local openStub = stub(compat, "OpenWorldMap")
            dofile("Modules/Tracker/TrackerUtils.lua")

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(_G.C_QuestLog.SetSelectedQuest).was.called_with(783)
            assert.stub(openStub).was.called_with(1429)
            assert.spy(_G.QuestMapFrame_OpenToQuestDetails).was.not_called()
            assert.spy(printMock).was.not_called()
            mapStub:revert()
            openStub:revert()
        end)

        it("should open the map on the player's zone on Forever when Blizzard knows no map for the quest", function()
            Questie.IsForever = true
            _G.InputUtil = {IsGamepadUIEnabled = function() return false end}
            _G.C_QuestLog = {SetSelectedQuest = spy.new(function() end)}
            _G.C_Map = {GetBestMapForUnit = function() return 1411 end}
            local compat = QuestieLoader:ImportModule("QuestieCompat")
            local mapStub = stub(compat, "GetQuestUiMapID", function() return nil end)
            local openStub = stub(compat, "OpenWorldMap")
            dofile("Modules/Tracker/TrackerUtils.lua")

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(_G.C_QuestLog.SetSelectedQuest).was.called_with(783)
            assert.stub(openStub).was.called_with(1411)
            mapStub:revert()
            openStub:revert()
        end)

        it("should only select the quest on Forever when neither the quest nor the player has a map", function()
            Questie.IsForever = true
            _G.InputUtil = {IsGamepadUIEnabled = function() return false end}
            _G.C_QuestLog = {SetSelectedQuest = spy.new(function() end)}
            _G.C_Map = {GetBestMapForUnit = function() return nil end}
            local compat = QuestieLoader:ImportModule("QuestieCompat")
            local mapStub = stub(compat, "GetQuestUiMapID", function() return nil end)
            local openStub = stub(compat, "OpenWorldMap")
            dofile("Modules/Tracker/TrackerUtils.lua")

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(_G.C_QuestLog.SetSelectedQuest).was.called_with(783)
            assert.stub(openStub).was.not_called()
            mapStub:revert()
            openStub:revert()
        end)

        it("should not select a quest or open the map on Forever in combat", function()
            Questie.IsForever = true
            _G.InputUtil = {IsGamepadUIEnabled = function() return false end}
            _G.InCombatLockdown = function() return true end
            _G.C_QuestLog = {SetSelectedQuest = spy.new(function() end)}
            local compat = QuestieLoader:ImportModule("QuestieCompat")
            local openStub = stub(compat, "OpenWorldMap")
            dofile("Modules/Tracker/TrackerUtils.lua")

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(_G.C_QuestLog.SetSelectedQuest).was.not_called()
            assert.stub(openStub).was.not_called()
            assert.spy(printMock).was.called(1)
            openStub:revert()
        end)

        it("ignores the gamepad UI on other flavors", function()
            Questie.IsForever = false
            _G.InputUtil = {IsGamepadUIEnabled = function() return true end}

            TrackerUtils:ShowQuestLog({Id = 783})

            assert.spy(ShowUIPanel).was.called_with(legacyFrame)
            assert.spy(printMock).was.not_called()
        end)
    end)

    describe("polygon objective map highlighting", function()
        local Polygon, objective, marker, unrelated, originalGlobals, flashTick, quest, originalGetWorldCoordinatesFromZone
        local QuestieMap, FramePool, QuestieCompat, originalDraw, originalUnload, originalOpenWorldMap
        local originalRendererNew, originalCacheNew

        before_each(function()
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            originalOpenWorldMap = QuestieCompat.OpenWorldMap
            QuestieCompat.OpenWorldMap = spy.new(function() return true end)
            originalGlobals = {WorldMapFrame = _G.WorldMapFrame, C_Timer = _G.C_Timer,
                CreateFromMixins = _G.CreateFromMixins, MapCanvasDataProviderMixin = _G.MapCanvasDataProviderMixin,
                PolygonTrackerMarker = _G.PolygonTrackerMarker, PolygonTrackerOther = _G.PolygonTrackerOther}
            local HBD = QuestieLoader:ImportModule("HBD")
            originalGetWorldCoordinatesFromZone = HBD.GetWorldCoordinatesFromZone
            HBD.GetWorldCoordinatesFromZone = function(_, x, y) return x * 1000, y * 1000, 1 end
            _G.MapCanvasDataProviderMixin = {}
            _G.CreateFromMixins = function(base, methods)
                local result = {}
                for key, value in pairs(base) do result[key] = value end
                for key, value in pairs(methods) do result[key] = value end
                return result
            end
            _G.C_Timer = {After = function() end, NewTicker = function(_, callback)
                flashTick = callback
                return {Cancel = function() end}
            end}
            _G.WorldMapFrame = {GetCanvas = function() return {} end, IsShown = function() return false end,
                AddDataProvider = function(self, provider) provider:OnAdded(self) end,
                RemoveDataProvider = function(_, provider) provider:OnRemoved() end,
                Show = spy.new(function() end), SetMapID = spy.new(function() end)}
            local Renderer = QuestieLoader:ImportModule("PolygonRenderer")
            local RenderCache = QuestieLoader:ImportModule("PolygonRenderCache")
            originalRendererNew, originalCacheNew = Renderer.New, RenderCache.New
            local renderer = {}
            Renderer.New = function() return renderer end
            -- Tracker highlighting borrows marker frames, not rendered polygon views.
            RenderCache.New = function(renderDependency)
                assert.are.equal(renderer, renderDependency)
                return {Present = function() return true end, Hide = function() end,
                    Clear = function() end, Release = function() end}
            end
            QuestieLoader:ImportModule("PolygonNudging").New = function()
                return {Update = function() end, Remove = function() end, Clear = function() end,
                    SetEnabled = function() end, Reapply = function() end}
            end
            QuestieLoader:ImportModule("PolygonMinimap").New = function()
                return {Invalidate = function() end, Clear = function() end}
            end
            local WorldMapLayers = QuestieLoader:ImportModule("WorldMapLayers")
            WorldMapLayers.AddLayer, WorldMapLayers.Invalidate = function() end, function() end
            WorldMapLayers.FrameLevels = function() return 10, 10 end
            QuestieLoader:ImportModule("QuestieFrame").Subscribe = function() end
            QuestieLoader:ImportModule("MapPreview").Subscribe = function() end
            -- Show on Map flashes through the real MapIconFlash, which earlier tests replaced.
            dofile("Modules/Map/MapIconFlash.lua")
            dofile("Modules/Map/Polygon/PolygonGeometry.lua")
            QuestieLoader:ImportModule("PolygonGeometry").Build = function(points)
                return {{uiMapId = 10, x = 10, y = 20, representative = points[1]}}
            end
            Questie.db.profile.enableQuestiePolygons = true
            Questie.db.profile.enableObjectives = true
            QuestieLoader:ImportModule("ZoneDB").GetUiMapIdByAreaId = function() return 10 end
            QuestieLoader:ImportModule("Phasing").IsSpawnVisible = function() return true end
            QuestieLoader:ImportModule("DistanceUtils").GetNearestObjective = function() return {10, 20}, 1 end
            objective = {Index = 1, questId = 42, Type = "monster", AlreadySpawned = {[123] = {mapRefs = {}, minimapRefs = {{}}}},
                spawnList = {[123] = {Id = 123, Name = "Wolf", Icon = 1, GetIconScale = function() return 1 end,
                    Spawns = {[1] = {{10, 20}}}}}}
            quest = {Id = 42, Color = {1, 1, 1}}
            ActiveQuests.Add(42, quest)
            QuestieMap = QuestieLoader:ImportModule("QuestieMap")
            originalDraw = QuestieMap.DrawWorldIcon
            QuestieMap.DrawWorldIcon = function(_, data, _areaId, _x, _y, _phase, _showFlag, destination)
                -- Tracker highlighting uses world-map markers only.
                if destination == "minimap" then return nil, nil end
                marker = CreateFrame("Button", "PolygonTrackerMarker")
                marker:SetSize(12, 12)
                marker.IsShown = marker.IsVisible
                marker.data = data
                marker.texture = {a = 1}
                _G.PolygonTrackerMarker = marker
                return marker
            end
            FramePool = QuestieLoader:ImportModule("QuestieFramePool")
            originalUnload = FramePool.UnloadFrame
            -- QuestieFrame.Unload discards the flash size before the pool reuses this button.
            FramePool.UnloadFrame = function(_, frame)
                frame.data, frame._size = nil, nil
                frame:Hide()
            end
            unrelated = CreateFrame("Button", "PolygonTrackerOther")
            unrelated:SetSize(12, 12)
            unrelated.IsShown = unrelated.IsVisible
            unrelated.data = {}
            _G.PolygonTrackerOther = unrelated
            QuestieMap.questIdFrames = {[42] = {"PolygonTrackerMarker"}, [99] = {"PolygonTrackerOther"}}
            dofile("Modules/Map/Polygon/QuestiePolygon.lua")
            Polygon = QuestieLoader:ImportModule("QuestiePolygon")
            local thread = coroutine.create(function() Polygon.UpdateObjective(quest, objective, 1) end)
            while coroutine.status(thread) ~= "dead" do
                local ok, err = coroutine.resume(thread)
                assert.is_true(ok, err)
            end
        end)

        after_each(function()
            Polygon.Reset()
            QuestieCompat.OpenWorldMap = originalOpenWorldMap
            QuestieLoader:ImportModule("PolygonRenderer").New = originalRendererNew
            QuestieLoader:ImportModule("PolygonRenderCache").New = originalCacheNew
            QuestieMap.DrawWorldIcon = originalDraw
            FramePool.UnloadFrame = originalUnload
            for name, value in pairs(originalGlobals) do _G[name] = value end
            _G.WorldMapFrame, _G.C_Timer = originalGlobals.WorldMapFrame, originalGlobals.C_Timer
            QuestieLoader:ImportModule("HBD").GetWorldCoordinatesFromZone = originalGetWorldCoordinatesFromZone
            _G.CreateFromMixins = originalGlobals.CreateFromMixins
            _G.MapCanvasDataProviderMixin = originalGlobals.MapCanvasDataProviderMixin
            _G.PolygonTrackerMarker, _G.PolygonTrackerOther = originalGlobals.PolygonTrackerMarker, originalGlobals.PolygonTrackerOther
        end)

        it("restores and flashes the polygon-owned marker for the actual Show on Map action", function()
            TrackerUtils:ShowObjectiveOnMap(objective)
            assert.spy(QuestieCompat.OpenWorldMap).was.called_with(10)
            assert.is_true(marker:IsShown())
            assert.is_false(unrelated:IsShown())
            assert.is_nil(marker._hidden_by_flash)
            assert.are.same({}, objective.AlreadySpawned[123].mapRefs)
            -- The marker's routes stay while the flash shows only this objective's paths.
            local SetSolo = QuestieLoader:ImportModule("QuestieWaypoints").SetSolo
            assert.spy(SetSolo).was.called(1)
            assert.is_true(SetSolo.calls[1].refs[1][marker.data])
            flashTick()
            assert.are.equal(13, marker:GetWidth())
            assert.are.equal(12, unrelated:GetWidth())
        end)

        it("does not animate a removed polygon marker recycled for another objective", function()
            TrackerUtils:ShowObjectiveOnMap(objective)
            Polygon.RemoveQuest(42)
            marker.data = {ObjectiveData = {Index = 2}}
            marker:SetSize(24, 24)
            flashTick()
            assert.are.equal(24, marker:GetWidth())
            assert.are.equal(24, marker:GetHeight())
        end)
    end)

    describe("IsQuestItemUsable", function()
        it("accepts equippable quest items without an associated spell", function()
            isEquippableItemMock.returns(true)

            assert.is_true(TrackerUtils:IsQuestItemUsable(123))
            assert.spy(getItemSpellMock).was.called_with(123)
            assert.spy(isEquippableItemMock).was.called_with(123)
        end)

        it("should accept lootable quest items without a spell or equipment slot", function()
            isItemLootableMock.returns(true)

            assert.is_true(TrackerUtils:IsQuestItemUsable(11617))
            assert.spy(isItemLootableMock).was.called_with(11617)
        end)

        it("rejects items without either a spell or an equipment slot", function()
            assert.is_false(TrackerUtils:IsQuestItemUsable(123))
        end)
    end)

    describe("IsTomTomAvailable", function()
        local originalTomTom

        before_each(function()
            originalTomTom = _G.TomTom
        end)

        after_each(function()
            _G.TomTom = originalTomTom
        end)

        it("requires TomTom's waypoint API, not only its global", function()
            _G.TomTom = nil
            assert.is_false(TrackerUtils.IsTomTomAvailable())

            _G.TomTom = {}
            assert.is_false(TrackerUtils.IsTomTomAvailable())

            _G.TomTom = {AddWaypoint = function() end}
            assert.is_true(TrackerUtils.IsTomTomAvailable())
        end)
    end)

    describe("IsVoiceOverLoaded", function()
        it("requires both the addon and its Vanilla data", function()
            local loaded = {AI_VoiceOver = true}
            isAddOnLoadedMock:revert()
            isAddOnLoadedMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "IsAddOnLoaded", function(addon)
                return loaded[addon] == true
            end)
            dofile("Modules/Tracker/TrackerUtils.lua")

            assert.is_false(TrackerUtils:IsVoiceOverLoaded())
            loaded.AI_VoiceOverData_Vanilla = true
            assert.is_true(TrackerUtils:IsVoiceOverLoaded())
            assert.spy(isAddOnLoadedMock).was.called_with("AI_VoiceOver")
            assert.spy(isAddOnLoadedMock).was.called_with("AI_VoiceOverData_Vanilla")
        end)

        it("should be false when Spoken is loaded as well", function()
            local loaded = {AI_VoiceOver = true, AI_VoiceOverData_Vanilla = true, Spoken = true, Spoken_Quests = true}
            isAddOnLoadedMock:revert()
            isAddOnLoadedMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "IsAddOnLoaded", function(addon)
                return loaded[addon] == true
            end)
            dofile("Modules/Tracker/TrackerUtils.lua")

            assert.is_false(TrackerUtils:IsVoiceOverLoaded())
        end)
    end)

    describe("IsSpokenLoaded", function()
        it("should require Spoken and Spoken_Quests", function()
            local loaded = {Spoken = true}
            isAddOnLoadedMock:revert()
            isAddOnLoadedMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "IsAddOnLoaded", function(addon)
                return loaded[addon] == true
            end)
            dofile("Modules/Tracker/TrackerUtils.lua")

            assert.is_false(TrackerUtils:IsSpokenLoaded())
            loaded.Spoken_Quests = true
            assert.is_true(TrackerUtils:IsSpokenLoaded())
        end)
    end)

    describe("GetQuestItemIds", function()
        it("returns owned, usable candidates in button order without touching frames", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.invokes(function(itemId) return itemId == 789 and 0 or 1 end)
            TrackerLinePool.GetNextItemButton = spy.new(function() end)
            local quest = {
                Id = 1,
                sourceItemId = 123,
                requiredSourceItems = {456, 789},
                Objectives = {},
                ObjectiveData = {{Type = "item", Id = 123}},
            }

            local itemIds, nativeItemId = TrackerUtils.GetQuestItemIds(quest, 0)

            assert.are.same({123, 456}, itemIds)
            assert.is_nil(nativeItemId)
            assert.spy(TrackerLinePool.GetNextItemButton).was.not_called()
        end)
    end)

    describe("AddQuestItemButtons", function()
        it("should add sourceItemId as primary button", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local button = CreateFrame("Button")
            TrackerLinePool.GetNextItemButton = function()
                button.SetItem = spy.new(function()
                    return true
                end)
                button:Hide() -- initially item buttons are hidden
                return button
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(button.SetItem).was.called_with(_, 123, 1, 12, false)
            assert.is_true(button:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.not_called()
        end)

        it("should add single requiredSourceItems entry as primary button", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local button = CreateFrame("Button")
            TrackerLinePool.GetNextItemButton = function()
                button.SetItem = spy.new(function()
                    return true
                end)
                button:Hide() -- initially item buttons are hidden
                return button
            end
            local quest = {
                Id = 1,
                requiredSourceItems = {456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(button.SetItem).was.called_with(_, 456, 1, 12, false)
            assert.is_true(button:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.not_called()
        end)

        it("should add single objective item entry as primary button", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local button = CreateFrame("Button")
            TrackerLinePool.GetNextItemButton = function()
                button.SetItem = spy.new(function()
                    return true
                end)
                button:Hide() -- initially item buttons are hidden
                return button
            end
            local quest = {
                Id = 1,
                Objectives = {},
                ObjectiveData = {
                    [1] = {
                        Id = 123,
                        Type = "item",
                    },
                },
            }
            local line = _GetMockedLine()

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(button.SetItem).was.called_with(_, 123, 1, 12, false)
            assert.is_true(button:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.not_called()
        end)

        it("should add sourceItemId as primary button and single requiredSourceItems as secondary button", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton, secondaryButton = CreateFrame("Button"), CreateFrame("Button")
            local buttonIndex = 0

            TrackerLinePool.GetNextItemButton = function()
                if buttonIndex == 0 then
                    primaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    primaryButton:Hide() -- initially item buttons are hidden
                    buttonIndex = buttonIndex + 1
                    return primaryButton
                else
                    secondaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    secondaryButton:Hide() -- initially item buttons are hidden
                    return secondaryButton
                end
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                requiredSourceItems = {456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(primaryButton.SetItem).was.called_with(_, 123, 1, 12, false)
            assert.spy(secondaryButton.SetItem).was.called_with(_, 456, 1, 12, false)
            assert.is_true(primaryButton:IsVisible())
            assert.is_true(secondaryButton:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.called()
        end)

        it("should add sourceItemId as primary button and single objective item as secondary button", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton, secondaryButton = CreateFrame("Button"), CreateFrame("Button")
            local buttonIndex = 0

            TrackerLinePool.GetNextItemButton = function()
                if buttonIndex == 0 then
                    primaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    primaryButton:Hide() -- initially item buttons are hidden
                    buttonIndex = buttonIndex + 1
                    return primaryButton
                else
                    secondaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    secondaryButton:Hide() -- initially item buttons are hidden
                    return secondaryButton
                end
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                Objectives = {},
                ObjectiveData = {
                    [1] = {
                        Id = 456,
                        Type = "item",
                    },
                },
            }
            local line = _GetMockedLine()
            primaryButton.SetPoint = spy.new(function() end)
            secondaryButton.SetPoint = spy.new(function() end)

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(primaryButton.SetPoint).was.called_with(_, "TOPLEFT", _, "TOPLEFT", 17, 1)
            assert.spy(secondaryButton.SetPoint).was.called_with(_, "TOPLEFT", _, "TOPLEFT", 43, 1)
            assert.spy(primaryButton.SetItem).was.called_with(_, 123, 1, 12, false)
            assert.spy(secondaryButton.SetItem).was.called_with(_, 456, 1, 12, false)
            assert.is_true(primaryButton:IsVisible())
            assert.is_true(secondaryButton:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.called()
        end)

        it("should add multiple requiredSourceItems entries as primary and secondary buttons", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton, secondaryButton = CreateFrame("Button"), CreateFrame("Button")
            local buttonIndex = 0

            TrackerLinePool.GetNextItemButton = function()
                if buttonIndex == 0 then
                    primaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    primaryButton:Hide() -- initially item buttons are hidden
                    buttonIndex = buttonIndex + 1
                    return primaryButton
                else
                    secondaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    secondaryButton:Hide() -- initially item buttons are hidden
                    return secondaryButton
                end
            end
            local quest = {
                Id = 1,
                requiredSourceItems = {123,456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(primaryButton.SetItem).was.called_with(_, 123, 1, 12, false)
            assert.spy(secondaryButton.SetItem).was.called_with(_, 456, 1, 12, false)
            assert.is_true(primaryButton:IsVisible())
            assert.is_true(secondaryButton:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.called()
        end)

        it("should add second item of requiredSourceItems as primary button if first is not in the inventory", function()
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock:revert()
            getItemCountMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetItemCount", function(itemId)
                return itemId == 456 and 1 or 0
            end)
            dofile("Modules/Tracker/TrackerUtils.lua")
            local primaryButton = CreateFrame("Button")

            TrackerLinePool.GetNextItemButton = function()
                primaryButton.SetItem = spy.new(function()
                    return true
                end)
                primaryButton:Hide() -- initially item buttons are hidden
                return primaryButton
            end
            local quest = {
                Id = 1,
                requiredSourceItems = {123,456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(shouldContinue)
            assert.spy(primaryButton.SetItem).was.called_with(_, 456, 1, 12, false)
            assert.is_true(primaryButton:IsVisible())

            assert.is_false(line.expandQuest:IsVisible())
        end)

        it("should show expandQuest button without quest item", function()
            local quest = {
                Id = 1,
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_true(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.not_called()
        end)

        it("should hide expandQuest button for complete quests without quest item and collapseCompletedQuests is true", function()
            Questie.db.profile.collapseCompletedQuests = true
            local quest = {
                Id = 1,
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            TrackerUtils.AddQuestItemButtons(quest, 1, line, 12, {}, true, rePositionLineMock)

            assert.is_false(line.expandQuest:IsVisible())

            assert.spy(rePositionLineMock).was.not_called()
        end)

        it("should show expandQuest button and hide item buttons when quest is collapsed", function()
            Questie.db.char.collapsedQuests[1] = true
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton, secondaryButton = CreateFrame("Button"), CreateFrame("Button")
            local buttonIndex = 0

            TrackerLinePool.GetNextItemButton = function()
                if buttonIndex == 0 then
                    primaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    primaryButton:Hide() -- initially item buttons are hidden
                    buttonIndex = buttonIndex + 1
                    return primaryButton
                else
                    secondaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    secondaryButton:Hide() -- initially item buttons are hidden
                    return secondaryButton
                end
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                requiredSourceItems = {456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_false(primaryButton:IsVisible())
            assert.is_false(secondaryButton:IsVisible())
            assert.is_true(line.expandQuest:IsVisible())
        end)

        it("should show expandQuest button when no primary button is added", function()
            Questie.db.char.collapsedQuests[1] = true
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton = CreateFrame("Button")

            TrackerLinePool.GetNextItemButton = function()
                primaryButton.SetItem = spy.new(function()
                    return false
                end)
                primaryButton:Hide() -- initially item buttons are hidden
                return primaryButton
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                requiredSourceItems = {456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_false(primaryButton:IsVisible())
            assert.is_true(line.expandQuest:IsVisible())
        end)

        it("should hide expandQuest button and hide item buttons when quest is collapsed and collapseCompletedQuests is true", function()
            Questie.db.char.collapsedQuests[1] = true
            Questie.db.profile.collapseCompletedQuests = true
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton, secondaryButton = CreateFrame("Button"), CreateFrame("Button")
            local buttonIndex = 0

            TrackerLinePool.GetNextItemButton = function()
                if buttonIndex == 0 then
                    primaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    primaryButton:Hide() -- initially item buttons are hidden
                    buttonIndex = buttonIndex + 1
                    return primaryButton
                else
                    secondaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    secondaryButton:Hide() -- initially item buttons are hidden
                    return secondaryButton
                end
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                requiredSourceItems = {456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, true, rePositionLineMock)

            assert.is_false(primaryButton:IsVisible())
            assert.is_false(secondaryButton:IsVisible())
            assert.is_false(line.expandQuest:IsVisible())
        end)

        it("should hide item buttons when zone is collapsed", function()
            Questie.db.char.collapsedZones["Durotar"] = true
            getItemSpellMock.returns("Use Quest Item", 111)
            getItemCountMock.returns(1)
            local primaryButton, secondaryButton = CreateFrame("Button"), CreateFrame("Button")
            local buttonIndex = 0

            TrackerLinePool.GetNextItemButton = function()
                if buttonIndex == 0 then
                    primaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    primaryButton:Hide() -- initially item buttons are hidden
                    buttonIndex = buttonIndex + 1
                    return primaryButton
                else
                    secondaryButton.SetItem = spy.new(function()
                        return true
                    end)
                    secondaryButton:Hide() -- initially item buttons are hidden
                    return secondaryButton
                end
            end
            local quest = {
                Id = 1,
                sourceItemId = 123,
                requiredSourceItems = {456},
                Objectives = {},
                ObjectiveData = {},
            }
            local line = _GetMockedLine()

            TrackerUtils.AddQuestItemButtons(quest, 0, line, 12, {}, false, rePositionLineMock)

            assert.is_false(primaryButton:IsVisible())
            assert.is_false(secondaryButton:IsVisible())
            assert.is_false(line.expandQuest:IsVisible())
        end)

        describe("native quest items", function()
            local indexMock, button, quest

            before_each(function()
                indexMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetQuestLogIndexByID", function() return 2 end)
                button = CreateFrame("Button")
                button.SetItem = spy.new(function() return true end)
                TrackerLinePool.GetNextItemButton = spy.new(function() return button end)
                quest = {Id = 91741, Objectives = {}, ObjectiveData = {}}
                _G.GetQuestLogSpecialItemInfo = spy.new(function() return "|Hitem:90001|h[Book]|h", nil, 1, false end)
                getItemCountMock.returns(1)
            end)

            after_each(function()
                indexMock:revert()
            end)

            it("uses Blizzard's quest item without database metadata", function()
                TrackerUtils.AddQuestItemButtons(quest, 0, _GetMockedLine(), 12, {}, false, rePositionLineMock)

                assert.spy(_G.GetQuestLogSpecialItemInfo).was.called_with(2)
                assert.spy(button.SetItem).was.called_with(button, 90001, 91741, 12, true)
                assert.spy(getItemSpellMock).was.not_called()
            end)

            it("should use a known quest log index instead of looking it up", function()
                local _, nativeItemId = TrackerUtils.GetQuestItemIds(quest, 0, 5)

                assert.are.equal(90001, nativeItemId)
                assert.spy(_G.GetQuestLogSpecialItemInfo).was.called_with(5)
                assert.stub(indexMock).was.not_called()
            end)

            it("falls back to an owned database item when the native item is not in the inventory", function()
                getItemCountMock.invokes(function(itemId) return itemId == 456 and 1 or 0 end)
                getItemSpellMock.returns("Use Item")
                quest.sourceItemId = 456

                TrackerUtils.AddQuestItemButtons(quest, 0, _GetMockedLine(), 12, {}, false, rePositionLineMock)

                assert.spy(button.SetItem).was.called(1)
                assert.spy(button.SetItem).was.called_with(button, 456, 91741, 12, false)
            end)

            it("deduplicates a native item also listed as a source and objective item", function()
                getItemSpellMock.returns("Use Book")
                quest.sourceItemId = 90001
                quest.requiredSourceItems = {90001}
                quest.ObjectiveData = {{Type = "item", Id = 90001}}

                TrackerUtils.AddQuestItemButtons(quest, 0, _GetMockedLine(), 12, {}, false, rePositionLineMock)

                assert.spy(TrackerLinePool.GetNextItemButton).was.called(1)
                assert.spy(button.SetItem).was.called_with(button, 90001, 91741, 12, true)
            end)

            it("keeps a native action explicitly allowed after completion", function()
                _G.GetQuestLogSpecialItemInfo = function() return "|Hitem:90001|h[Book]|h", nil, 1, true end

                TrackerUtils.AddQuestItemButtons(quest, 1, _GetMockedLine(), 12, {}, true, rePositionLineMock)

                assert.spy(button.SetItem).was.called_with(button, 90001, 91741, 12, true)
            end)

            it("hides a native action on additional Questie completion unless Blizzard allows it", function()
                quest.isComplete = true

                TrackerUtils.AddQuestItemButtons(quest, 0, _GetMockedLine(), 12, {}, true, rePositionLineMock)

                assert.spy(TrackerLinePool.GetNextItemButton).was.not_called()
            end)
        end)

        _GetMockedLine = function()
            local line = CreateFrame("Frame")
            line:SetPoint("TOPLEFT", 0, 0)
            line:SetSize(1, 1)
            line.label = CreateFrame("Button")
            line.expandQuest = CreateFrame("Button")
            line.expandQuest:Hide()
            line.expandZone = {zoneId = "Durotar"}
            return line
        end
    end)

    describe("HasQuest", function()
        local achievementIds, originalGetTrackedIds

        before_each(function()
            Questie.IsCata = false
            Questie.IsWotlk = false
            achievementIds = {}
            local AchievementTracking = QuestieLoader:ImportModule("AchievementTracking")
            originalGetTrackedIds = AchievementTracking.GetTrackedIds
            AchievementTracking.GetTrackedIds = function() return achievementIds end
        end)

        after_each(function()
            QuestieLoader:ImportModule("AchievementTracking").GetTrackedIds = originalGetTrackedIds
        end)

        it("should return true when a quest is tracked", function()
            QuestieTracker.GetNumTrackedQuests = function() return 1 end

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_true(hasQuest)
        end)

        it("should return true when no quest is tracked but an achievement for Cata", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end
            achievementIds = {1}
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_true(hasQuest)
        end)

        it("should return true when no quest is tracked but an achievement for WotLK", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end
            achievementIds = {1}
            Questie.IsWotlk = true
            Expansions.Current = Expansions.Wotlk

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_true(hasQuest)
        end)

        it("should return false when no quest and achievement is tracked for Cata", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end
            achievementIds = {}
            Questie.IsCata = true
            Expansions.Current = Expansions.Cata

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_false(hasQuest)
        end)

        it("should return false when no quest and achievement is tracked for WotLK", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end
            achievementIds = {}
            Questie.IsWotlk = true
            Expansions.Current = Expansions.Wotlk

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_false(hasQuest)
        end)

        it("should return false when no quest is tracked", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_false(hasQuest)
        end)

        it("should return true when no quest is tracked but a recipe", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end
            QuestieLoader:ImportModule("TrackerRecipes").HasShownRecipes = function() return true end

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_true(hasQuest)
        end)

        it("should return false when no quest is tracked and no tracked recipe can be shown yet", function()
            QuestieTracker.GetNumTrackedQuests = function() return 0 end
            local TrackerRecipes = QuestieLoader:ImportModule("TrackerRecipes")
            TrackerRecipes.HasTrackedRecipes = function() return true end
            TrackerRecipes.HasShownRecipes = function() return false end

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_false(hasQuest)
        end)

        it("should return true when a single quest is tracked and it is not complete and complete quests should not show", function()
            QuestieTracker.GetNumTrackedQuests = function() return 1 end
            QuestieTracker.IsTrackedByQuestie = function() return true end
            Questie.db.profile.trackerShowCompleteQuests = false
            trackerQuests = {
                [1] = {
                    IsComplete = function() return 0 end
                }
            }

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_true(hasQuest)
        end)

        it("should return true when a single quest is tracked and it is not complete but another is and complete quests should not show", function()
            QuestieTracker.GetNumTrackedQuests = function() return 1 end
            QuestieTracker.IsTrackedByQuestie = function(questId)
                return questId == 1
            end
            Questie.db.profile.trackerShowCompleteQuests = false
            trackerQuests = {
                [1] = {
                    Id = 1,
                    IsComplete = function() return 0 end
                },
                [2] = {
                    Id = 2,
                    IsComplete = function() return 1 end
                }
            }

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_true(hasQuest)
        end)

        it("should return false when a quest is tracked and it is complete and complete quests should not show", function()
            QuestieTracker.GetNumTrackedQuests = function() return 1 end
            QuestieTracker.IsTrackedByQuestie = function() return true end
            Questie.db.profile.trackerShowCompleteQuests = false
            trackerQuests = {
                [1] = {
                    IsComplete = function() return 1 end
                }
            }

            local hasQuest = TrackerUtils.HasQuest()

            assert.is_false(hasQuest)
        end)
    end)

    describe("focus without verified enrichment", function()
        it("does not change existing focus when an unknown quest is selected", function()
            Questie.db.char.TrackerFocus = 11
            trackerQuests[91741] = {Id = 91741, Objectives = {}, SpecialObjectives = {}}

            assert.is_false(TrackerUtils:FocusQuest(91741))
            assert.are.equal(11, Questie.db.char.TrackerFocus)
        end)

        it("can focus a known finisher even when the completed quest has a new log objective", function()
            local original = {Id = 54, Objectives = {}, Finisher = {NPC = {240}}}
            ActiveQuests.Add(54, original)
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.GetQuest = function() return original end
            trackerQuests[54] = {
                Id = 54, enrichment = original, Finisher = original.Finisher,
                Objectives = {{Index = 1, Type = "log"}}, IsComplete = function() return 1 end,
            }

            assert.is_true(TrackerUtils:FocusQuest(54))
            assert.are.equal(54, Questie.db.char.TrackerFocus)
            assert.is_nil(original.FadeIcons)
        end)
    end)

    describe("map commands recheck current eligibility", function()

        it("rejects whole-quest focus when only some live objectives are verified", function()
            trackerQuests[100] = {
                Id = 100, enrichment = {Id = 100},
                Objectives = {{enrichment = {Index = 3, spawnList = {{}}}}, {Description = "Unknown step"}},
                SpecialObjectives = {}, IsComplete = function() return 0 end,
            }
            Questie.db.char.TrackerFocus = 11

            assert.is_false(TrackerUtils:FocusQuest(100))
            assert.are.equal(11, Questie.db.char.TrackerFocus)
        end)

        it("navigates using the refreshed display quest and its verified locations", function()
            local original = {Id = 100}
            local quest = {
                Id = 100, enrichment = original, Objectives = {{enrichment = {Index = 3, spawnList = {{}}}}},
                SpecialObjectives = {}, IsComplete = function() return 0 end,
            }
            trackerQuests[100] = quest
            local distance = QuestieLoader:ImportModule("DistanceUtils")
            distance.GetNearestSpawnForQuest = spy.new(function() return {50, 60}, 12, "Wolf" end)
            TrackerUtils.SetTomTomTarget = spy.new(function() end)

            assert.is_true(TrackerUtils.SetQuestTomTomTarget(100, original))
            assert.spy(TrackerData.RefreshQuest).was.called_with(100)
            assert.spy(distance.GetNearestSpawnForQuest).was.called_with(quest)
            assert.spy(TrackerUtils.SetTomTomTarget).was.called_with(TrackerUtils, "Wolf", 12, 50, 60)
        end)

        it("does not navigate a quest whose original enrichment was replaced", function()
            trackerQuests[100] = {
                Id = 100, enrichment = {Id = 100}, Objectives = {{enrichment = {Index = 3, spawnList = {{}}}}},
                SpecialObjectives = {}, IsComplete = function() return 0 end,
            }
            local distance = QuestieLoader:ImportModule("DistanceUtils")
            distance.GetNearestSpawnForQuest = spy.new(function() end)

            assert.is_false(TrackerUtils.SetQuestTomTomTarget(100, {Id = 100}))
            assert.spy(distance.GetNearestSpawnForQuest).was.not_called()
        end)
    end)

    describe("Blizzard super tracking", function()
        local compat
        local superTrackedQuestId
        local original

        before_each(function()
            compat = QuestieLoader:ImportModule("QuestieCompat")
            superTrackedQuestId = nil
            compat.GetSuperTrackedQuestID = function() return superTrackedQuestId end
            compat.SetSuperTrackedQuestID = spy.new(function(questId) superTrackedQuestId = questId end)
            compat.ClearSuperTrackedQuest = spy.new(function() superTrackedQuestId = nil end)

            original = {Id = 54, Objectives = {}, Finisher = {NPC = {240}}}
            ActiveQuests.Add(54, original)
            QuestieLoader:ImportModule("QuestieDB").GetQuest = function() return original end
            trackerQuests[54] = {
                Id = 54, enrichment = original, Finisher = original.Finisher,
                Objectives = {}, IsComplete = function() return 1 end,
            }
        end)

        it("should super track a focused quest", function()
            TrackerUtils:FocusQuest(54)

            assert.spy(compat.SetSuperTrackedQuestID).was.called_with(54)
        end)

        it("should not super track a quest that can not be focused", function()
            trackerQuests[91741] = {Id = 91741, Objectives = {}, SpecialObjectives = {}}

            TrackerUtils:FocusQuest(91741)

            assert.spy(compat.SetSuperTrackedQuestID).was.not_called()
        end)

        it("should clear super tracking when unfocusing the super tracked quest", function()
            Questie.db.char.TrackerFocus = 54
            superTrackedQuestId = 54

            TrackerUtils:UnFocus()

            assert.spy(compat.ClearSuperTrackedQuest).was.called()
        end)

        it("should have cleared the focus when super tracking changes notify right away", function()
            Questie.db.char.TrackerFocus = 54
            superTrackedQuestId = 54
            local focusSeenOnClear
            compat.ClearSuperTrackedQuest = function() focusSeenOnClear = Questie.db.char.TrackerFocus or false end

            TrackerUtils:UnFocus()

            assert.is_false(focusSeenOnClear)
        end)

        it("should keep super tracking of another quest when unfocusing", function()
            Questie.db.char.TrackerFocus = 54
            superTrackedQuestId = 99

            TrackerUtils:UnFocus()

            assert.spy(compat.ClearSuperTrackedQuest).was.not_called()
        end)
    end)

    describe("GetCompletionText", function()
        it("should return API completion text", function()
            _G.GetQuestLogCompletionText = function() return "Return to that NPC" end
            _G.GetQuestLogIndexByID = function() return 1 end
            local quest = {Id = 1}

            local text = TrackerUtils:GetCompletionText(quest)

            assert.is_equal("Return to that NPC", text)
        end)

        it("should use a known quest log index instead of looking it up", function()
            _G.GetQuestLogCompletionText = spy.new(function() return "Return to that NPC" end)
            local indexMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetQuestLogIndexByID")

            local text = TrackerUtils:GetCompletionText({Id = 1}, 4)
            indexMock:revert()

            assert.is_equal("Return to that NPC", text)
            assert.spy(_G.GetQuestLogCompletionText).was.called_with(4)
            assert.stub(indexMock).was.not_called()
        end)

        it("should return quest description when GetQuestLogCompletionText API is not available", function()
            _G.GetQuestLogCompletionText = nil
            local quest = {Id = 1, Description = {"Return to that other NPC"}}

            local text = TrackerUtils:GetCompletionText(quest)

            assert.is_equal("Return to that other NPC", text)
        end)

        it("should return quest description when API does not return a completion text", function()
            _G.GetQuestLogCompletionText = function() return nil end
            _G.GetQuestLogIndexByID = function() return 1 end
            local quest = {Id = 1, Description = {"Return to that other NPC"}}

            local text = TrackerUtils:GetCompletionText(quest)

            assert.is_equal("Return to that other NPC", text)
        end)

        it("should return nil when API does not return a completion text and quest also has no description", function()
            _G.GetQuestLogCompletionText = nil
            local quest = {Id = 1}

            local text = TrackerUtils:GetCompletionText(quest)

            assert.is_equal(nil, text)
        end)
    end)

    describe("ShareQuest", function()
        local originalInCombat, pushMock, printMock

        before_each(function()
            originalInCombat = _G.InCombatLockdown
            pushMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "PushQuest")
            printMock = stub(Questie, "Print")
        end)

        after_each(function()
            _G.InCombatLockdown = originalInCombat
            pushMock:revert()
            printMock:revert()
        end)

        it("should share the quest", function()
            _G.InCombatLockdown = function() return false end

            TrackerUtils.ShareQuest(783)

            assert.stub(pushMock).was.called_with(783)
            assert.stub(printMock).was.not_called()
        end)

        it("should print a message and not share the quest in combat", function()
            _G.InCombatLockdown = function() return true end

            TrackerUtils.ShareQuest(783)

            assert.stub(pushMock).was.not_called()
            assert.stub(printMock).was.called_with(Questie, "Can't share a Quest while in combat.")
        end)
    end)

    describe("CanShareQuest", function()
        local originalIsInGroup, pushableMock

        before_each(function()
            originalIsInGroup = _G.IsInGroup
            pushableMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "IsQuestPushable", function() return true end)
        end)

        after_each(function()
            _G.IsInGroup = originalIsInGroup
            pushableMock:revert()
        end)

        it("should allow sharing a pushable quest in a group", function()
            _G.IsInGroup = function() return true end

            assert.is_true(TrackerUtils.CanShareQuest(783))
            assert.stub(pushableMock).was.called_with(783)
        end)

        it("should not allow sharing outside of a group", function()
            _G.IsInGroup = function() return false end

            assert.is_false(TrackerUtils.CanShareQuest(783))
        end)

        it("should not allow sharing a quest that is not pushable", function()
            _G.IsInGroup = function() return true end
            pushableMock:revert()
            pushableMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "IsQuestPushable", function() return false end)

            assert.is_false(TrackerUtils.CanShareQuest(783))
        end)
    end)

    describe("GetQuestGroupName", function()
        it("uses the native header while a zone sort is chosen", function()
            Questie.db.profile.trackerZoneSort = "alphabetical"

            assert.are.equal("Northshire Abbey", TrackerUtils.GetQuestGroupName({Id = 1, zoneName = "Northshire Abbey", zoneOrSort = 12}))
        end)

        it("lists every quest under one group without a zone sort", function()
            Questie.db.profile.trackerZoneSort = "none"

            assert.are.equal("Quests", TrackerUtils.GetQuestGroupName({Id = 1, zoneName = "Northshire Abbey", zoneOrSort = 12}))
        end)
    end)

    describe("GetShownQuestGroups", function()
        ---The quests in the order the tracker draws them: group after group, the ones behind a bar last in their group.
        local function _QuestIdsInTrackerOrder()
            local groups, questDetails = TrackerUtils.GetShownQuestGroups()
            local questIds = {}
            for _, group in ipairs(groups) do
                for _, questId in ipairs(group.questIds) do
                    questIds[#questIds + 1] = questId
                end
                for _, questId in ipairs(group.questIdsBehindBar) do
                    questIds[#questIds + 1] = questId
                end
            end
            return questIds, questDetails
        end

        before_each(function()
            trackerQuests = {}
            QuestieLib.GetQuestTypeSuffix = function() return "" end
            -- Only the quests the tracker shows are sorted and listed, by the rule QuestSection draws with
            Questie.db.profile.autoTrackQuests = true
            Questie.db.char.AutoUntrackedQuests = {}
            dofile("Modules/Tracker/Sections/QuestSection.lua")
            -- Without a running quest timer; the zone proximity tests load the real timers
            QuestieLoader:ImportModule("TrackerQuestTimers").UpdateAndGetRemainingTime = function() end

            dofile("Modules/Tracker/QuestAcceptOrder.lua")

            local zoneNames = {
                [ZoneIDs.DUN_MOROGH] = "Dun Morogh",
                [ZoneIDs.DUROTAR] = "Durotar",
                [ZoneIDs.ELWYNN_FOREST] = "Elwynn Forest",
                [ZoneIDs.ZUL_DRAK] = "Zul'Drak",
            }
            QuestieLoader:ImportModule("ZoneDB").GetZoneName = function(zoneId)
                return zoneNames[zoneId]
            end
        end)

        it("uses native headers for quests absent from the database", function()
            trackerQuests = {
                [91741] = {Id = 91741, level = 2, zoneName = "Northshire Abbey", Objectives = {}, IsComplete = function() return 1 end},
            }

            local ids, details = _QuestIdsInTrackerOrder()

            assert.are.same({91741}, ids)
            assert.spy(TrackerData.Refresh).was.not_called()
            assert.are.equal("Northshire Abbey", details[91741].zoneName)
            assert.are.equal(trackerQuests[91741], details[91741].quest)
            assert.is_nil(next(ActiveQuests.GetAll()))
        end)

        it("groups only the quests the tracker shows, and still describes the others", function()
            Questie.db.profile.trackerShowCompleteQuests = false
            trackerQuests = {
                [1] = {Id = 1, level = 1, zoneName = "Elwynn Forest", Objectives = {}, IsComplete = function() return 0 end},
                [2] = {Id = 2, level = 2, zoneName = "Elwynn Forest", Objectives = {}, IsComplete = function() return 0 end},
                [3] = {Id = 3, level = 3, zoneName = "Westfall", Objectives = {}, IsComplete = function() return 1 end},
            }
            Questie.db.char.AutoUntrackedQuests[2] = true

            local groups, details = TrackerUtils.GetShownQuestGroups()

            assert.are.same({{name = "Elwynn Forest", questIds = {1}, questIdsBehindBar = {}}}, groups)
            assert.is_false(details[2].isShown)
            assert.is_false(details[3].isShown)
        end)

        it("does not treat pending or zero-total objectives as completed", function()
            trackerQuests = {
                [1] = {Id = 1, level = 2, zoneName = "Northshire Abbey", Objectives = {}, objectivesLoaded = false,
                    IsComplete = function() return 0 end},
                [2] = {Id = 2, level = 2, zoneName = "Northshire Abbey", Objectives = {{Collected = 0, Needed = 0, Completed = false}},
                    IsComplete = function() return 0 end},
                [3] = {Id = 3, level = 2, zoneName = "Northshire Abbey", Objectives = {{Collected = 0, Needed = 0, Completed = true}},
                    IsComplete = function() return 0 end},
            }

            local _, details = _QuestIdsInTrackerOrder()

            assert.are.equal(0, details[1].questCompletePercent)
            assert.are.equal(0, details[2].questCompletePercent)
            assert.are.equal(1, details[3].questCompletePercent)
        end)

        it("orders zones by name and their quests by level", function()
            trackerQuests = {
                -- Incomplete: completion does not affect this sort.
                [1] = {Id = 1, level = 10, zoneOrSort = ZoneIDs.DUROTAR, Objectives = {}, IsComplete = function() return 0 end},
                [2] = {Id = 2, level = 5, zoneOrSort = ZoneIDs.ELWYNN_FOREST, IsComplete = function() return 1 end},
                [3] = {Id = 3, level = 80, zoneOrSort = ZoneIDs.ZUL_DRAK, IsComplete = function() return 1 end},
                [4] = {Id = 4, level = 15, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
                [5] = {Id = 5, level = 6, zoneOrSort = ZoneIDs.ELWYNN_FOREST, IsComplete = function() return 1 end},
                [6] = {Id = 6, level = 5, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
                [7] = {Id = 7, level = 79, zoneOrSort = ZoneIDs.ZUL_DRAK, IsComplete = function() return 1 end},
                [8] = {Id = 8, level = 10, zoneOrSort = ZoneIDs.DUN_MOROGH, IsComplete = function() return 1 end},
                [9] = {Id = 9, level = 12, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
                [10] = {Id = 10, level = 12, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
                [11] = {Id = 11, level = 12, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
                [12] = {Id = 12, level = 12, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
                [13] = {Id = 13, level = 12, zoneOrSort = ZoneIDs.DUROTAR, IsComplete = function() return 1 end},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [11] = "D",
                    [12] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({8, 6, 1, 9, 10, 13, 12, 11, 4, 2, 5, 7, 3}, sortedIds)
        end)

        describe("zone proximity", function()
            local DistanceUtils, ZoneDB, QuestiePlayer
            local originalDistanceQuery, originalMapLookup, originalAreaByName, originalCurrentZone, originalIsInInstance, originalCTimer
            local originalQuestLog, originalSecondsToTime, questTimers

            local function _NewQuest(id, zoneName, distance, complete)
                return {
                    Id = id,
                    level = 10,
                    zoneName = zoneName,
                    Objectives = {},
                    distance = distance,
                    IsComplete = function() return complete or 0 end,
                }
            end

            before_each(function()
                DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
                ZoneDB = QuestieLoader:ImportModule("ZoneDB")
                QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
                originalDistanceQuery = DistanceUtils.GetNearestSpawnForQuest
                originalMapLookup = ZoneDB.GetUiMapIdByAreaId
                originalAreaByName, originalCurrentZone = ZoneDB.GetAreaIdByName, QuestiePlayer.GetCurrentZoneId
                originalIsInInstance, originalCTimer = _G.IsInInstance, _G.C_Timer
                originalQuestLog, originalSecondsToTime = _G.C_QuestLog, _G.SecondsToTime
                questTimers = {}
                _G.C_QuestLog = {GetQuestTimers = function() return questTimers end}
                _G.SecondsToTime = function(seconds) return tostring(seconds) end
                dofile("Modules/Tracker/TrackerQuestTimers.lua")

                Questie.db.profile.trackerZoneSort = "proximity"
                Questie.db.profile.trackerQuestSort = "proximity"
                _G.IsInInstance = function() return false end
                _G.C_Timer = setmetatable({NewTicker = function() return {Cancel = function() end} end}, {__index = originalCTimer})
                _G.C_Map.GetBestMapForUnit = function() return 1 end
                _G.C_Map.GetMapInfo = function() return {name = "Kalimdor", mapType = 2} end
                ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
                DistanceUtils.GetNearestSpawnForQuest = function(quest)
                    if quest.distance then
                        return {50, 50}, 1, "Quest location", quest.distance
                    end
                    return nil, nil, nil, 999999999
                end

                trackerQuests = {
                    [1] = _NewQuest(1, "Zulu", 30),
                    [2] = _NewQuest(2, "Alpha", 100),
                    [3] = _NewQuest(3, "Zulu", 10),
                    [4] = _NewQuest(4, "Alpha", 200),
                }
            end)

            after_each(function()
                DistanceUtils.GetNearestSpawnForQuest = originalDistanceQuery
                ZoneDB.GetUiMapIdByAreaId = originalMapLookup
                ZoneDB.GetAreaIdByName, QuestiePlayer.GetCurrentZoneId = originalAreaByName, originalCurrentZone
                _G.IsInInstance, _G.C_Timer = originalIsInInstance, originalCTimer
                _G.C_QuestLog, _G.SecondsToTime = originalQuestLog, originalSecondsToTime
            end)

            it("orders groups by their nearest quest and keeps each group's quests together", function()
                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4}, sortedIds)
            end)

            it("reverses both group proximity and quest proximity within each group", function()
                Questie.db.profile.trackerZoneSortReversed = true
                Questie.db.profile.trackerQuestSortReversed = true

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({4, 2, 1, 3}, sortedIds)
            end)

            it("places groups without coordinates after groups with known locations", function()
                trackerQuests[5] = _NewQuest(5, "Aardvark")

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4, 5}, sortedIds)
            end)

            it("keeps groups without coordinates last when proximity is reversed", function()
                Questie.db.profile.trackerZoneSortReversed = true
                Questie.db.profile.trackerQuestSortReversed = true
                trackerQuests[5] = _NewQuest(5, "Aardvark")

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({4, 2, 1, 3, 5}, sortedIds)
            end)

            it("breaks equal group distances by the group name", function()
                trackerQuests[2].distance = 10

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 4, 3, 1}, sortedIds)
            end)

            it("orders groups by name when every group lacks coordinates", function()
                trackerQuests = {
                    [1] = _NewQuest(1, "Zulu"),
                    [2] = _NewQuest(2, "Alpha"),
                }

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 1}, sortedIds)
            end)

            it("leaves untracked quests out without letting them move their group", function()
                trackerQuests[5] = _NewQuest(5, "Alpha", 1)
                Questie.db.char.AutoUntrackedQuests[5] = true

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4}, sortedIds)
            end)

            it("leaves hidden completed quests out without letting them move their group", function()
                Questie.db.profile.trackerShowCompleteQuests = false
                trackerQuests[5] = _NewQuest(5, "Alpha", 1, 1)

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4}, sortedIds)
            end)

            it("leaves hidden quests marked complete by native quest data out", function()
                Questie.db.profile.trackerShowCompleteQuests = false
                trackerQuests[5] = _NewQuest(5, "Alpha", 1)
                trackerQuests[5].isComplete = true

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4}, sortedIds)
            end)

            it("leaves quests of another zone out when only the current zone is shown", function()
                Questie.db.profile.trackerShowOnlyCurrentZoneQuests = true
                QuestiePlayer.GetCurrentZoneId = function() return 12 end
                -- The other quests have no zone or location, so they are shown in every zone
                ZoneDB.GetAreaIdByName = function() return nil end
                trackerQuests[5] = _NewQuest(5, "Alpha", 1)
                trackerQuests[5].zoneOrSort = 40

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4}, sortedIds)
            end)

            it("includes visible completed quests when ranking their group", function()
                trackerQuests[5] = _NewQuest(5, "Alpha", 1, 1)

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({5, 2, 4, 3, 1}, sortedIds)
            end)

            it("includes an active completed timed quest on its first layout", function()
                Questie.db.profile.trackerShowCompleteQuests = false
                trackerQuests[5] = _NewQuest(5, "Alpha", 1, 1)
                questTimers = {{questID = 5, questTimer = 60}}

                assert.is_nil(trackerQuests[5].trackTimedQuest)

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.is_true(trackerQuests[5].trackTimedQuest)
                assert.are.same({5, 2, 4, 3, 1}, sortedIds)
            end)

            it("clears an expired timer before leaving a hidden completed quest out", function()
                Questie.db.profile.trackerShowCompleteQuests = false
                trackerQuests[5] = _NewQuest(5, "Alpha", 1, 1)
                trackerQuests[5].trackTimedQuest = true

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.is_false(trackerQuests[5].trackTimedQuest)
                assert.are.same({3, 1, 2, 4}, sortedIds)
            end)

            -- QuestSection.HasVisibleQuestItems reads trackTimedQuest before the tracker draws
            it("clears an expired timer of a complete quest that is shown anyway", function()
                trackerQuests[5] = _NewQuest(5, "Alpha", 1, 1)
                trackerQuests[5].trackTimedQuest = true

                TrackerUtils.GetShownQuestGroups()

                assert.is_false(trackerQuests[5].trackTimedQuest)
            end)

            it("uses fresh quest distances on each tracker sort", function()
                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2, 4}, sortedIds)

                trackerQuests[2].distance = 0
                sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 4, 3, 1}, sortedIds)
            end)
        end)

        it("still orders the zones when this version does not know the saved quest sort", function()
            Questie.db.profile.trackerQuestSort = "somethingNewer"
            trackerQuests = {
                [7] = {Id = 7, level = 2, zoneName = "Northshire Abbey", Objectives = {}, IsComplete = function() return 0 end},
                [8] = {Id = 8, level = 1, zoneName = "Durotar", Objectives = {}, IsComplete = function() return 0 end},
                [9] = {Id = 9, level = 3, zoneName = "Durotar", Objectives = {}, IsComplete = function() return 0 end},
            }

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are.equal(7, sortedIds[3])
            table.sort(sortedIds)
            assert.are.same({7, 8, 9}, sortedIds)
        end)

        it("lists every quest under one group when this version does not know the saved zone sort", function()
            Questie.db.profile.trackerZoneSort = "somethingNewer"
            trackerQuests = {
                [7] = {Id = 7, level = 2, zoneName = "Northshire Abbey", Objectives = {}, IsComplete = function() return 0 end},
                [8] = {Id = 8, level = 1, zoneName = "Durotar", Objectives = {}, IsComplete = function() return 0 end},
            }

            local sortedIds, details = _QuestIdsInTrackerOrder()

            assert.are.same({8, 7}, sortedIds)
            assert.are.equal("Quests", details[7].zoneName)
            assert.are.equal("Quests", details[8].zoneName)
        end)

        it("combines a reversed zone sort with a quest sort that follows its own direction", function()
            Questie.db.profile.trackerZoneSortReversed = true
            Questie.db.profile.trackerQuestSort = "complete"
            trackerQuests = {
                [1] = {Id = 1, level = 1, zoneName = "Alpha", IsComplete = function() return 0 end, Objectives = {{Collected = 1, Needed = 4}}},
                [2] = {Id = 2, level = 1, zoneName = "Zulu", IsComplete = function() return 0 end, Objectives = {{Collected = 1, Needed = 2}}},
                [3] = {Id = 3, level = 1, zoneName = "Alpha", IsComplete = function() return 1 end},
                [4] = {Id = 4, level = 1, zoneName = "Zulu", IsComplete = function() return 0 end, Objectives = {{Collected = 0, Needed = 2}}},
            }

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are.same({2, 4, 3, 1}, sortedIds)
        end)

        describe("lazy zone sort", function()
            local QuestRelevance, QuestiePlayer, ZoneAdjacency, ZoneDB
            local originalGetTier, originalGetCurrentZoneId, originalBuildPlayerContinent, originalGetParentZoneId, originalIsDungeonZone
            local originalUnitOnTaxi, originalUnitIsDeadOrGhost, originalQuestLog, originalSecondsToTime
            local HBD, originalGetPlayerWorldPosition
            local tiers

            local function _NewQuest(id, zoneName, level, tier)
                tiers[id] = tier
                return {Id = id, level = level, zoneName = zoneName, zoneOrSort = 1, Objectives = {}, IsComplete = function() return 0 end}
            end

            before_each(function()
                QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
                QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
                ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
                originalGetTier, originalGetCurrentZoneId = QuestRelevance.Rate, QuestiePlayer.GetCurrentZoneId
                originalBuildPlayerContinent = ZoneAdjacency.BuildPlayerContinent
                ZoneDB = QuestieLoader:ImportModule("ZoneDB")
                originalGetParentZoneId, originalIsDungeonZone = ZoneDB.GetParentZoneId, ZoneDB.IsDungeonZone
                ZoneDB.GetParentZoneId = function() return nil end
                ZoneDB.IsDungeonZone = function() return false end
                -- The player's position is unknown, so far groups keep the order of their names.
                HBD = QuestieLoader:ImportModule("HBD")
                originalGetPlayerWorldPosition = HBD.GetPlayerWorldPosition
                HBD.GetPlayerWorldPosition = function() return nil end
                originalUnitOnTaxi, originalUnitIsDeadOrGhost = _G.UnitOnTaxi, _G.UnitIsDeadOrGhost
                originalQuestLog, originalSecondsToTime = _G.C_QuestLog, _G.SecondsToTime
                _G.C_QuestLog = {GetQuestTimers = function() return {} end}
                _G.SecondsToTime = function(seconds) return tostring(seconds) end
                dofile("Modules/Tracker/TrackerQuestTimers.lua")

                tiers = {}
                -- Work here counts in full and as specific work here, work next door by half: enough for the order
                QuestRelevance.Rate = function(quest)
                    local tier = tiers[quest.Id]
                    local score = ({current = 1, neighbour = 0.5})[tier] or 0
                    return tier, score, tier == "current" and score or 0, 0
                end
                QuestiePlayer.GetCurrentZoneId = function() return ZoneIDs.ELWYNN_FOREST end
                ZoneAdjacency.BuildPlayerContinent = function() end
                _G.UnitOnTaxi = function() return false end
                _G.UnitIsDeadOrGhost = function() return false end
                Questie.db.profile.trackerZoneSort = "lazyScoreOpen"
                -- Module state of an earlier test must not carry over
                dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
            end)

            after_each(function()
                QuestRelevance.Rate, QuestiePlayer.GetCurrentZoneId = originalGetTier, originalGetCurrentZoneId
                ZoneAdjacency.BuildPlayerContinent = originalBuildPlayerContinent
                ZoneDB.GetParentZoneId, ZoneDB.IsDungeonZone = originalGetParentZoneId, originalIsDungeonZone
                HBD.GetPlayerWorldPosition = originalGetPlayerWorldPosition
                _G.UnitOnTaxi, _G.UnitIsDeadOrGhost = originalUnitOnTaxi, originalUnitIsDeadOrGhost
                _G.C_QuestLog, _G.SecondsToTime = originalQuestLog, originalSecondsToTime
            end)

            it("lists the player's zone first, far zones last, and open quests before the ones the player collapsed by level", function()
                trackerQuests = {
                    -- Its name sorts before Durotar's, so only being far puts it last
                    [1] = _NewQuest(1, "Ashenvale", 80, "far"),
                    [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
                    [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
                    [4] = _NewQuest(4, "Elwynn Forest", 7, "current"),
                    [5] = _NewQuest(5, "Durotar", 3, "neighbour"),
                    [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
                }
                Questie.db.char.collapsedQuests[3] = true
                -- Timed, the far quest is kept in view like the one next door, so only the work nearby puts Durotar first
                trackerQuests[1].trackTimedQuest = true

                local sortedIds, details = _QuestIdsInTrackerOrder()

                assert.are.same({6, 4, 2, 3, 5, 1}, sortedIds)
                assert.are.equal("far", details[1].tier)
                assert.is_true(details[3].isCollapsed)
                -- The mode folds nothing away, also not far quests
                assert.is_false(details[6].isCollapsed)
            end)

            it("lists the far quests behind the bar of their group in the mode with a bar", function()
                Questie.db.profile.trackerZoneSort = "lazyScoreBar"
                trackerQuests = {
                    [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
                    [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
                    [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
                }

                local groups = TrackerUtils.GetShownQuestGroups()

                assert.are.same({{name = "Elwynn Forest", questIds = {2}, questIdsBehindBar = {6, 3}}}, groups)
            end)

            it("keeps a far quest behind the bar after it was untracked and tracked again, not taking it for a new one", function()
                Questie.db.profile.trackerZoneSort = "lazyScoreBar"
                trackerQuests = {
                    [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
                    [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
                }
                TrackerUtils.GetShownQuestGroups()
                Questie.db.char.AutoUntrackedQuests[3] = true
                TrackerUtils.GetShownQuestGroups()
                Questie.db.char.AutoUntrackedQuests[3] = nil

                local groups = TrackerUtils.GetShownQuestGroups()

                assert.are.same({{name = "Elwynn Forest", questIds = {2}, questIdsBehindBar = {3}}}, groups)
            end)

            describe("with a quest sort other than by level", function()
                before_each(function()
                    Questie.db.profile.trackerZoneSort = "lazyScoreBar"
                    Questie.db.profile.trackerQuestSort = "latest"
                    trackerQuests = {
                        [2] = _NewQuest(2, "Elwynn Forest", 7, "current"),
                        [4] = _NewQuest(4, "Elwynn Forest", 9, "current"),
                        [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
                        [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
                        [7] = _NewQuest(7, "Elwynn Forest", 3, "far"),
                    }
                    -- Accepted in the order 6, 3, 2, 7, 4. On both sides of the bar, by latest gives another order than by
                    -- level: in front 4, 2 against 2, 4, and behind it 7, 3, 6 against 6, 7, 3.
                    Questie.db.char.journey = {}
                    for _, questId in ipairs({6, 3, 2, 7, 4}) do
                        table.insert(Questie.db.char.journey, {Event = "Quest", SubType = "Accept", Quest = questId})
                    end
                end)

                it("orders the quests in front of the bar by the quest sort and the ones behind it by level", function()
                    local groups = TrackerUtils.GetShownQuestGroups()

                    assert.are.same({{name = "Elwynn Forest", questIds = {4, 2}, questIdsBehindBar = {6, 7, 3}}}, groups)
                end)

                it("orders the quests behind the bar by the quest sort too when the player chose so", function()
                    Questie.db.profile.trackerLazyBehindBarOrder = "questSort"

                    local groups = TrackerUtils.GetShownQuestGroups()

                    assert.are.same({{name = "Elwynn Forest", questIds = {4, 2}, questIdsBehindBar = {7, 3, 6}}}, groups)
                end)
            end)

            -- Rules every combination of the tracker's sort settings keeps, whatever order it gives. Each sort is tested
            -- for its order on its own; this catches a combination that breaks, also one with a sort added later.
            describe("every combination of sorts", function()
                local DistanceUtils, originalDistanceQuery, originalMapLookup, originalIsInInstance

                -- Ties in level and distance, quests without a location or an accept in the journey, and two hidden ones
                local QUESTS = {
                    {id = 1, group = "Elwynn Forest", level = 10, tier = "current", accepted = 3, distance = 40, progress = 2},
                    {id = 2, group = "Elwynn Forest", level = 10, tier = "far", distance = 900},
                    {id = 3, group = "Elwynn Forest", level = 5, tier = "far", accepted = 1, progress = 1},
                    {id = 4, group = "Westfall", level = 12, tier = "neighbour", accepted = 4, distance = 120},
                    {id = 5, group = "Westfall", level = 12, tier = "far", accepted = 2, distance = 120, progress = 3},
                    {id = 6, group = "Duskwood", level = 25, tier = "far", distance = 2000},
                    {id = 7, group = "Warrior", level = 10, tier = "noLocation", accepted = 5},
                    {id = 8, group = "Elwynn Forest", level = 8, tier = "current", accepted = 6, distance = 15, isUntracked = true},
                    {id = 9, group = "Duskwood", level = 20, tier = "far", accepted = 7, distance = 1500, isComplete = true},
                }
                -- Not tracked, and complete while the options hide complete quests
                local HIDDEN = {[8] = true, [9] = true}

                before_each(function()
                    DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
                    originalDistanceQuery, originalMapLookup = DistanceUtils.GetNearestSpawnForQuest, ZoneDB.GetUiMapIdByAreaId
                    originalIsInInstance = _G.IsInInstance
                    DistanceUtils.GetNearestSpawnForQuest = function(quest)
                        if quest.distance then
                            return {50, 50}, 1, "Target", quest.distance
                        end
                        return nil, nil, nil, 999999999
                    end
                    ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
                    -- No movement ticker
                    _G.IsInInstance = function() return true end
                    _G.C_Map.GetBestMapForUnit = function() return 1 end
                    _G.C_Map.GetMapInfo = function() return {name = "Eastern Kingdoms", mapType = 2} end

                    Questie.db.profile.trackerShowCompleteQuests = false
                    Questie.db.char.journey = {}
                    trackerQuests = {}
                    for _, entry in ipairs(QUESTS) do
                        local quest = _NewQuest(entry.id, entry.group, entry.level, entry.tier)
                        quest.distance = entry.distance
                        quest.isComplete = entry.isComplete
                        quest.IsComplete = function() return entry.isComplete and 1 or 0 end
                        if entry.progress then
                            quest.Objectives = {{Collected = entry.progress, Needed = 4}}
                        end
                        trackerQuests[entry.id] = quest
                        Questie.db.char.AutoUntrackedQuests[entry.id] = entry.isUntracked
                        if entry.accepted then
                            Questie.db.char.journey[entry.accepted] = {Event = "Quest", SubType = "Accept", Quest = entry.id}
                        end
                    end
                    -- The journey holds other entries between the accepts
                    for position = 1, 7 do
                        Questie.db.char.journey[position] = Questie.db.char.journey[position] or {Event = "Level", NewLevel = 10}
                    end
                end)

                after_each(function()
                    DistanceUtils.GetNearestSpawnForQuest, ZoneDB.GetUiMapIdByAreaId = originalDistanceQuery, originalMapLookup
                    _G.IsInInstance = originalIsInInstance
                end)

                ---Groups the quests with every combination, each from freshly loaded sorts and lazy mode.
                ---@param check fun(groups: QuestGroup[], details: table<QuestId, QuestSortDetails>, combination: string)
                local function _ForEveryCombination(check)
                    local zoneSorts = QuestieLoader:ImportModule("ZoneSort").GetNames()
                    zoneSorts[#zoneSorts + 1] = "none"
                    for _, zoneSort in ipairs(zoneSorts) do
                        for _, questSort in ipairs(QuestieLoader:ImportModule("QuestSort").GetNames()) do
                            for _, zoneReversed in ipairs({false, true}) do
                                for _, questReversed in ipairs({false, true}) do
                                    for _, behindBarOrder in ipairs({"level", "questSort"}) do
                                        -- Steady ranks, recent zones and the cached accept order would carry over
                                        dofile("Modules/Tracker/Sorter/QuestSort.lua")
                                        dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
                                        dofile("Modules/Tracker/QuestAcceptOrder.lua")
                                        local profile = Questie.db.profile
                                        profile.trackerZoneSort, profile.trackerQuestSort = zoneSort, questSort
                                        profile.trackerZoneSortReversed, profile.trackerQuestSortReversed = zoneReversed, questReversed
                                        profile.trackerLazyBehindBarOrder = behindBarOrder
                                        local combination = string.format("%s%s, %s%s, behind the bar %s", zoneSort,
                                            zoneReversed and " reversed" or "", questSort, questReversed and " reversed" or "", behindBarOrder)

                                        local isGrouped, groups, details = pcall(TrackerUtils.GetShownQuestGroups)

                                        assert.is_true(isGrouped, combination .. ": " .. tostring(groups))
                                        check(groups, details, combination)
                                    end
                                end
                            end
                        end
                    end
                end

                it("lists every shown quest exactly once and no hidden quest", function()
                    _ForEveryCombination(function(groups, _, combination)
                        local listed = {}
                        for _, group in ipairs(groups) do
                            for _, questIds in ipairs({group.questIds, group.questIdsBehindBar}) do
                                for _, questId in ipairs(questIds) do
                                    assert.is_nil(listed[questId], combination .. ": quest " .. questId .. " listed twice")
                                    listed[questId] = true
                                end
                            end
                        end
                        for _, entry in ipairs(QUESTS) do
                            assert.are.equal(not HIDDEN[entry.id], listed[entry.id] == true, combination .. ": quest " .. entry.id)
                        end
                    end)
                end)

                it("puts only quests with nothing left to do near the player behind a bar, and only in the mode with a bar", function()
                    local behindBarCount = 0
                    _ForEveryCombination(function(groups, details, combination)
                        for _, group in ipairs(groups) do
                            for _, questId in ipairs(group.questIdsBehindBar) do
                                assert.are.equal("lazyScoreBar", Questie.db.profile.trackerZoneSort, combination .. ": quest " .. questId)
                                assert.are.equal("far", details[questId].tier, combination .. ": quest " .. questId)
                                behindBarCount = behindBarCount + 1
                            end
                        end
                    end)

                    -- The mode with a bar did use it, so the rule was really checked
                    assert.is_true(behindBarCount > 0)
                end)
            end)

            it("keeps every quest open and in level order in the mode that folds nothing", function()
                Questie.db.profile.trackerZoneSort = "lazyScoreOpen"
                trackerQuests = {
                    [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
                    [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
                    [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
                }

                local sortedIds, details = _QuestIdsInTrackerOrder()

                assert.are.same({6, 3, 2}, sortedIds)
                assert.is_false(details[3].isCollapsed)
            end)
        end)

        describe("quest proximity", function()
            local DistanceUtils, ZoneDB
            local originalDistanceQuery, originalMapLookup, originalIsInInstance, originalCTimer

            local KALIMDOR_ZONE, EASTERN_KINGDOMS_ZONE = 1, 2

            local function _NewQuest(id, distance, zoneId)
                return {
                    Id = id,
                    level = 10,
                    Objectives = {},
                    distance = distance,
                    zoneId = zoneId or KALIMDOR_ZONE,
                    IsComplete = function() return 0 end,
                }
            end

            before_each(function()
                DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
                ZoneDB = QuestieLoader:ImportModule("ZoneDB")
                originalDistanceQuery = DistanceUtils.GetNearestSpawnForQuest
                originalMapLookup = ZoneDB.GetUiMapIdByAreaId
                originalIsInInstance, originalCTimer = _G.IsInInstance, _G.C_Timer

                Questie.db.profile.trackerZoneSort = "none"
                Questie.db.profile.trackerQuestSort = "proximity"
                _G.IsInInstance = function() return false end
                _G.C_Timer = setmetatable({NewTicker = function() return {Cancel = function() end} end}, {__index = originalCTimer})
                _G.C_Map.GetBestMapForUnit = function() return KALIMDOR_ZONE end
                _G.C_Map.GetMapInfo = function(uiMapId)
                    return {name = uiMapId == EASTERN_KINGDOMS_ZONE and "Eastern Kingdoms" or "Kalimdor", mapType = 2}
                end
                ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
                DistanceUtils.GetNearestSpawnForQuest = function(quest)
                    if quest.distance then
                        return {50, 50}, quest.zoneId, "Quest location", quest.distance
                    end
                    return nil, nil, nil, 999999999
                end
            end)

            after_each(function()
                DistanceUtils.GetNearestSpawnForQuest = originalDistanceQuery
                ZoneDB.GetUiMapIdByAreaId = originalMapLookup
                _G.IsInInstance, _G.C_Timer = originalIsInInstance, originalCTimer
            end)

            it("lists every quest under one group, nearest first", function()
                trackerQuests = {
                    [1] = _NewQuest(1, 30),
                    [2] = _NewQuest(2, 100),
                    [3] = _NewQuest(3, 10),
                }

                local sortedIds, details = _QuestIdsInTrackerOrder()

                assert.are.same({3, 1, 2}, sortedIds)
                assert.are.equal("Quests", details[1].zoneName)
                assert.are.equal("Quests", details[2].zoneName)
            end)

            it("places quests on another continent after every quest on the player's continent", function()
                trackerQuests = {
                    [1] = _NewQuest(1, 5, EASTERN_KINGDOMS_ZONE),
                    [2] = _NewQuest(2, 500),
                    [3] = _NewQuest(3, 1, EASTERN_KINGDOMS_ZONE),
                }

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 3, 1}, sortedIds)
            end)

            it("places quests without a known location last also when the player's continent is unknown", function()
                _G.C_Map.GetBestMapForUnit = function() return nil end
                trackerQuests = {
                    [1] = _NewQuest(1),
                    [2] = _NewQuest(2, 500),
                }

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 1}, sortedIds)
            end)

            it("places quests without a known location last", function()
                trackerQuests = {
                    [1] = _NewQuest(1),
                    [2] = _NewQuest(2, 500),
                    [3] = _NewQuest(3, 5, EASTERN_KINGDOMS_ZONE),
                }

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 3, 1}, sortedIds)
            end)

            it("should not measure distances and order by level inside an instance", function()
                _G.IsInInstance = function() return true end
                DistanceUtils.GetNearestSpawnForQuest = spy.new(function() end)
                trackerQuests = {
                    [1] = _NewQuest(1, 10),
                    [2] = _NewQuest(2, 30),
                }
                trackerQuests[1].level = 20
                trackerQuests[2].level = 5

                local sortedIds, details = _QuestIdsInTrackerOrder()

                assert.spy(DistanceUtils.GetNearestSpawnForQuest).was.not_called()
                assert.are.same({2, 1}, sortedIds)
                assert.is_nil(details[1].distance)
            end)

            it("breaks equal distances by quest level", function()
                trackerQuests = {
                    [1] = _NewQuest(1, 30),
                    [2] = _NewQuest(2, 30),
                    [3] = _NewQuest(3, 30),
                }
                trackerQuests[1].level = 20
                trackerQuests[2].level = 5
                trackerQuests[3].level = 12

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({2, 3, 1}, sortedIds)
            end)

            it("reverses distance, continent and level order when reversed", function()
                Questie.db.profile.trackerQuestSortReversed = true
                trackerQuests = {
                    [1] = _NewQuest(1, 30),
                    [2] = _NewQuest(2, 100),
                    [3] = _NewQuest(3, 10),
                    [4] = _NewQuest(4, 5, EASTERN_KINGDOMS_ZONE),
                    [5] = _NewQuest(5),
                    [6] = _NewQuest(6, 30),
                }
                trackerQuests[6].level = 5

                local sortedIds = _QuestIdsInTrackerOrder()

                assert.are.same({5, 4, 2, 1, 6, 3}, sortedIds)
            end)
        end)

        describe("movement ticker", function()
            local QuestieCoords, QuestieCombatQueue, DistanceUtils, ZoneDB, TrackerQuestTimers
            local originalCTimer, originalIsInInstance, originalPetBattles, originalDistanceQuery, originalMapLookup, originalUpdate
            local originalPlayerMapPosition, originalQueue, originalTimerUpdate
            local tickers, isInInstance, playerMapPosition

            before_each(function()
                QuestieCoords = QuestieLoader:ImportModule("QuestieCoords")
                QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
                DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
                ZoneDB = QuestieLoader:ImportModule("ZoneDB")
                TrackerQuestTimers = QuestieLoader:ImportModule("TrackerQuestTimers")
                originalCTimer, originalIsInInstance, originalPetBattles = _G.C_Timer, _G.IsInInstance, _G.C_PetBattles
                originalDistanceQuery = DistanceUtils.GetNearestSpawnForQuest
                originalMapLookup = ZoneDB.GetUiMapIdByAreaId
                originalUpdate = QuestieTracker.Update
                originalPlayerMapPosition = QuestieCoords.GetPlayerMapPosition
                originalQueue = QuestieCombatQueue.Queue
                originalTimerUpdate = TrackerQuestTimers.UpdateAndGetRemainingTime
                TrackerQuestTimers.UpdateAndGetRemainingTime = function() end

                tickers = {}
                _G.C_Timer = {
                    NewTicker = function(interval, callback)
                        local ticker = {Cancel = spy.new(function() end), callback = callback, interval = interval}
                        table.insert(tickers, ticker)
                        return ticker
                    end,
                }
                isInInstance = false
                _G.IsInInstance = function() return isInInstance end
                _G.C_Map.GetBestMapForUnit = function() return 1 end
                _G.C_Map.GetMapInfo = function() return {name = "Kalimdor", mapType = 2} end
                -- World position equals map position, so tests move the player by changing playerMapPosition.
                _G.C_Map.GetWorldPosFromMapPos = function(_, mapPosition) return 1, mapPosition end
                playerMapPosition = {x = 10, y = 10}
                QuestieCoords.GetPlayerMapPosition = function() return playerMapPosition, 1 end
                QuestieCombatQueue.Queue = function(_, callback) callback() end
                QuestieTracker.Update = spy.new(function() end)
                QuestieTracker.IsTrackedByQuestie = function() return true end
                ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
                DistanceUtils.GetNearestSpawnForQuest = function() return {50, 50}, 1, "Quest location", 10 end
                Expansions.Current = Expansions.Era

                Questie.db.char.isTrackerExpanded = true
                Questie.db.profile.trackerZoneSort = "none"
                Questie.db.profile.trackerQuestSort = "proximity"
                trackerQuests = {
                    [1] = {Id = 1, level = 10, zoneName = "Durotar", Objectives = {}, IsComplete = function() return 0 end},
                }
            end)

            after_each(function()
                _G.C_Timer, _G.IsInInstance, _G.C_PetBattles = originalCTimer, originalIsInInstance, originalPetBattles
                DistanceUtils.GetNearestSpawnForQuest = originalDistanceQuery
                ZoneDB.GetUiMapIdByAreaId = originalMapLookup
                QuestieTracker.Update = originalUpdate
                QuestieCoords.GetPlayerMapPosition = originalPlayerMapPosition
                QuestieCombatQueue.Queue = originalQueue
                TrackerQuestTimers.UpdateAndGetRemainingTime = originalTimerUpdate
            end)

            local positionSorts = {
                {zoneSort = "none", questSort = "proximity"},
                {zoneSort = "proximity", questSort = "level"},
                {zoneSort = "proximity", questSort = "proximity"},
            }
            for _, sorts in ipairs(positionSorts) do
                it("runs one five-second ticker for zone sort " .. sorts.zoneSort .. " with quest sort " .. sorts.questSort, function()
                    Questie.db.profile.trackerZoneSort = sorts.zoneSort
                    Questie.db.profile.trackerQuestSort = sorts.questSort

                    _QuestIdsInTrackerOrder()
                    _QuestIdsInTrackerOrder()

                    assert.are.equal(1, #tickers)
                    assert.are.equal(5.0, tickers[1].interval)
                end)
            end

            it("does not run for sorts that ignore the player's position", function()
                Questie.db.profile.trackerZoneSort = "alphabetical"
                Questie.db.profile.trackerQuestSort = "level"

                _QuestIdsInTrackerOrder()

                assert.are.equal(0, #tickers)
            end)

            it("does not start inside an instance", function()
                isInInstance = true

                _QuestIdsInTrackerOrder()

                assert.are.equal(0, #tickers)
            end)

            it("should not start while the tracker is collapsed", function()
                Questie.db.char.isTrackerExpanded = false

                _QuestIdsInTrackerOrder()

                assert.are.equal(0, #tickers)
            end)

            it("should stop without an update once the tracker is collapsed and start again when expanded", function()
                _QuestIdsInTrackerOrder()
                Questie.db.char.isTrackerExpanded = false

                tickers[1].callback()

                assert.spy(tickers[1].Cancel).was.called(1)
                assert.spy(QuestieTracker.Update).was.not_called()

                Questie.db.char.isTrackerExpanded = true
                _QuestIdsInTrackerOrder()

                assert.are.equal(2, #tickers)
            end)

            it("updates the tracker only on ticks where the player has moved", function()
                _QuestIdsInTrackerOrder()

                tickers[1].callback()
                assert.spy(QuestieTracker.Update).was.called(1)
                assert.is_true(TrackerUtils.FilterProximityTimer)

                tickers[1].callback()
                assert.spy(QuestieTracker.Update).was.called(1)

                playerMapPosition = {x = 20, y = 10}
                tickers[1].callback()
                assert.spy(QuestieTracker.Update).was.called(2)
            end)

            it("does not update the tracker while the player's position is unknown", function()
                _QuestIdsInTrackerOrder()
                playerMapPosition = nil

                tickers[1].callback()

                assert.spy(QuestieTracker.Update).was.not_called()
            end)

            it("does not update the tracker during a pet battle", function()
                Expansions.Current = Expansions.MoP
                Questie.db.profile.hideTrackerInPetBattles = true
                _G.C_PetBattles = {IsInBattle = function() return true end}
                _QuestIdsInTrackerOrder()

                tickers[1].callback()

                assert.spy(QuestieTracker.Update).was.not_called()
            end)

            it("stops when the sort no longer uses the player's position and starts again when it does", function()
                _QuestIdsInTrackerOrder()
                TrackerUtils.FilterProximityTimer = true

                Questie.db.profile.trackerQuestSort = "level"
                _QuestIdsInTrackerOrder()

                assert.spy(tickers[1].Cancel).was.called(1)
                assert.is_nil(TrackerUtils.FilterProximityTimer)

                Questie.db.profile.trackerQuestSort = "proximity"
                _QuestIdsInTrackerOrder()

                assert.are.equal(2, #tickers)
            end)

            it("stops on the first tick inside an instance and restarts on the next sort outside", function()
                _QuestIdsInTrackerOrder()

                isInInstance = true
                tickers[1].callback()

                assert.spy(tickers[1].Cancel).was.called(1)
                assert.spy(QuestieTracker.Update).was.not_called()

                isInInstance = false
                _QuestIdsInTrackerOrder()

                assert.are.equal(2, #tickers)
            end)
        end)

        it("lists the most complete quests first without a zone sort", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSort = "complete"
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 0, Needed = 1}}},
                [2] = {Id = 2, level = 5, IsComplete = function() return 1 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 5, Needed = 10}}},
                [4] = {Id = 4, level = 15, IsComplete = function() return 0 end, Objectives = {{Collected = 5, Needed = 10}}},
                [5] = {Id = 5, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 5, Needed = 10}}},
                [6] = {Id = 6, level = 5, IsComplete = function() return 1 end},
                [7] = {Id = 7, level = 10, IsComplete = function() return 1 end},
                [8] = {Id = 8, level = 5, IsComplete = function() return 1 end},
                [9] = {Id = 9, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 9, Needed = 10}}},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [6] = "D",
                    [8] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({2, 8, 6, 7, 9, 3, 5, 4, 1}, sortedIds)
        end)

        it("lists the least complete quests first when the completion sort is reversed", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSort = "complete"
            Questie.db.profile.trackerQuestSortReversed = true
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 0, Needed = 1}}},
                [2] = {Id = 2, level = 5, IsComplete = function() return 1 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 5, Needed = 10}}},
                [4] = {Id = 4, level = 15, IsComplete = function() return 0 end, Objectives = {{Collected = 5, Needed = 10}}},
                [5] = {Id = 5, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 5, Needed = 10}}},
                [6] = {Id = 6, level = 5, IsComplete = function() return 1 end},
                [7] = {Id = 7, level = 10, IsComplete = function() return 1 end},
                [8] = {Id = 8, level = 5, IsComplete = function() return 1 end},
                [9] = {Id = 9, level = 10, IsComplete = function() return 0 end, Objectives = {{Collected = 9, Needed = 10}}},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [6] = "D",
                    [8] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({1, 3, 5, 4, 9, 2, 8, 6, 7}, sortedIds)
        end)

        it("lists the lowest quest levels first without a zone sort", function()
            Questie.db.profile.trackerZoneSort = "none"
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 1 end},
                -- Incomplete: completion does not affect this sort.
                [2] = {Id = 2, level = 5, Objectives = {}, IsComplete = function() return 0 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 1 end},
                [4] = {Id = 4, level = 15, IsComplete = function() return 1 end},
                [5] = {Id = 5, level = 10, IsComplete = function() return 1 end},
                [6] = {Id = 6, level = 5, IsComplete = function() return 1 end},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [3] = "D",
                    [5] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({2, 6, 1, 5, 3, 4}, sortedIds)
        end)

        it("lists the highest quest levels first when the level sort is reversed", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSortReversed = true
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 1 end},
                -- Incomplete: completion does not affect this sort.
                [2] = {Id = 2, level = 5, Objectives = {}, IsComplete = function() return 0 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 1 end},
                [4] = {Id = 4, level = 15, IsComplete = function() return 1 end},
                [5] = {Id = 5, level = 10, IsComplete = function() return 1 end},
                [6] = {Id = 6, level = 5, IsComplete = function() return 1 end},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [3] = "D",
                    [5] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({4, 1, 5, 3, 2, 6}, sortedIds)
        end)

        it("lists the most recently accepted quests first by the latest sort without a zone sort", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSort = "latest"
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 1 end},
                [2] = {Id = 2, level = 5, IsComplete = function() return 1 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 1 end},
                [4] = {Id = 4, level = 15, IsComplete = function() return 1 end},
                [5] = {Id = 5, level = 10, IsComplete = function() return 1 end},
                [6] = {Id = 6, level = 10, IsComplete = function() return 1 end},
                [7] = {Id = 7, level = 10, IsComplete = function() return 1 end},
                [8] = {Id = 8, level = 10, IsComplete = function() return 1 end},
                [9] = {Id = 9, level = 5, IsComplete = function() return 1 end},
            }
            -- Quests 5 to 9 were accepted before the journey recorded them
            Questie.db.char.journey = {
                {Event = "Quest", SubType = "Accept", Quest = 3, Timestamp = 1},
                {Event = "Quest", SubType = "Accept", Quest = 1, Timestamp = 2},
                {Event = "Level", NewLevel = 11, Timestamp = 3},
                {Event = "Quest", SubType = "Accept", Quest = 4, Timestamp = 4},
                {Event = "Quest", SubType = "Abandon", Quest = 3, Timestamp = 5},
                {Event = "Quest", SubType = "Accept", Quest = 2, Timestamp = 5},
                {Event = "Quest", SubType = "Accept", Quest = 3, Timestamp = 6},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [6] = "D",
                    [7] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({3, 2, 4, 1, 9, 5, 8, 7, 6}, sortedIds)
        end)

        it("lists the earliest accepted quests first when the latest sort is reversed", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSort = "latest"
            Questie.db.profile.trackerQuestSortReversed = true
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 1 end},
                [2] = {Id = 2, level = 5, IsComplete = function() return 1 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 1 end},
                [4] = {Id = 4, level = 15, IsComplete = function() return 1 end},
                [5] = {Id = 5, level = 10, IsComplete = function() return 1 end},
                [6] = {Id = 6, level = 10, IsComplete = function() return 1 end},
                [7] = {Id = 7, level = 10, IsComplete = function() return 1 end},
                [8] = {Id = 8, level = 10, IsComplete = function() return 1 end},
                [9] = {Id = 9, level = 5, IsComplete = function() return 1 end},
            }
            -- Quests 5 to 9 were accepted before the journey recorded them
            Questie.db.char.journey = {
                {Event = "Quest", SubType = "Accept", Quest = 3, Timestamp = 1},
                {Event = "Quest", SubType = "Accept", Quest = 1, Timestamp = 2},
                {Event = "Level", NewLevel = 11, Timestamp = 3},
                {Event = "Quest", SubType = "Accept", Quest = 4, Timestamp = 4},
                {Event = "Quest", SubType = "Abandon", Quest = 3, Timestamp = 5},
                {Event = "Quest", SubType = "Accept", Quest = 2, Timestamp = 5},
                {Event = "Quest", SubType = "Accept", Quest = 3, Timestamp = 6},
            }

            QuestieLib.GetQuestTypeSuffix = function(_, questId)
                local suffixes = {
                    [6] = "D",
                    [7] = "+", -- Elite has higher prio than dungeon
                }
                return suffixes[questId] or ""
            end

            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({9, 5, 8, 7, 6, 1, 4, 2, 3}, sortedIds)
        end)

        it("moves a newly accepted quest to the top by the latest sort", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSort = "latest"
            trackerQuests = {
                [1] = {Id = 1, level = 10, IsComplete = function() return 1 end},
                [2] = {Id = 2, level = 10, IsComplete = function() return 1 end},
                [3] = {Id = 3, level = 10, IsComplete = function() return 1 end},
            }
            Questie.db.char.journey = {
                {Event = "Quest", SubType = "Accept", Quest = 1, Timestamp = 1},
                {Event = "Quest", SubType = "Accept", Quest = 2, Timestamp = 2},
            }
            assert.are_same({2, 1, 3}, (_QuestIdsInTrackerOrder()))

            table.insert(Questie.db.char.journey, {Event = "Quest", SubType = "Accept", Quest = 3, Timestamp = 3})
            local sortedIds = _QuestIdsInTrackerOrder()

            assert.are_same({3, 2, 1}, sortedIds)
        end)
    end)
end)
