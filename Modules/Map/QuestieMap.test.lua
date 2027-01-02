dofile("setupTests.lua")
local stub = require("luassert.stub")
local match = require("luassert.match")
local _ = match._

describe("QuestieMap", function()

    ---@type QuestieMap
    local QuestieMap
    ---@type QuestieFramePool
    local QuestieFramePool

    before_each(function()
        QuestieFramePool = QuestieLoader:ImportModule("QuestieFramePool")
        QuestieFramePool.UnloadFrame = spy.new(function() end)
        QuestieLoader:ImportModule("QuestiePolygon").RemoveQuest = spy.new(function() end)
        dofile("Modules/Map/QuestieMap.lua")
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestieMap.questIdFrames = {}
    end)

    describe("DrawWorldIcon", function()
        local originalCMap
        local warning
        local getUiMapId
        local getParentZoneId
        local isSpawnVisible
        local originalQueueDraw, originalGetFrame, originalIcons, originalHudEnabled, registerHud

        before_each(function()
            originalCMap = _G.C_Map
            originalQueueDraw, originalGetFrame, originalIcons = QuestieMap.QueueDraw, QuestieFramePool.GetFrame, Questie.usedIcons
            originalHudEnabled = QuestieLoader:ImportModule("QuestieDBMIntegration").private.hudEnabled
            _G.C_Map = {GetMapInfo = function() return nil end}
            ---@type ZoneDB
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            ---@type Phasing
            local Phasing = QuestieLoader:ImportModule("Phasing")
            warning = stub(Questie, "Warning")
            getUiMapId = stub(ZoneDB, "GetUiMapIdByAreaId", function() return nil end)
            getParentZoneId = stub(ZoneDB, "GetParentZoneId", function() return nil end)
            isSpawnVisible = stub(Phasing, "IsSpawnVisible", function() return true end)
        end)

        after_each(function()
            _G.C_Map = originalCMap
            warning:revert()
            getUiMapId:revert()
            getParentZoneId:revert()
            isSpawnVisible:revert()
            QuestieMap.QueueDraw, QuestieFramePool.GetFrame, Questie.usedIcons = originalQueueDraw, originalGetFrame, originalIcons
            QuestieLoader:ImportModule("QuestieDBMIntegration").private.hudEnabled = originalHudEnabled
            if registerHud then registerHud:revert() end
            registerHud = nil
        end)

        local function CreateIconFrame(name)
            return {GetName = function() return name end, UpdateTexture = function() end,
                ShouldBeHidden = function() return false end,
                texture = {GetVertexColor = function() return 1, 1, 1, 1 end}}
        end

        it("draws only a world-map marker when requested without allocating a minimap icon", function()
            getUiMapId:revert()
            QuestieLoader:ImportModule("ZoneDB").GetUiMapIdByAreaId = function() return 10 end
            local frame = CreateIconFrame("MapOnly")
            QuestieFramePool.GetFrame = spy.new(function() return frame end)
            QuestieMap.QueueDraw = spy.new(function() end)
            Questie.usedIcons = {[1] = "texture"}

            local worldIcon, minimapIcon = QuestieMap:DrawWorldIcon({Id = 42, Icon = 1}, 1, 50, 60, nil, nil, "map")

            assert.are.equal(frame, worldIcon)
            assert.is_nil(minimapIcon)
            assert.spy(QuestieFramePool.GetFrame).was.called(1)
            assert.spy(QuestieMap.QueueDraw).was.called_with(_, "MAP", _, _, 10, 0.5, 0.6, nil)
            assert.are.same({MapOnly = "MapOnly"}, QuestieMap.questIdFrames[42])
        end)

        it("draws only the ordinary minimap icon when requested, floating on the minimap's edge as the player chose", function()
            local floatSetting = Questie.db.profile.floatIconsOnMinimapEdge
            Questie.db.profile.floatIconsOnMinimapEdge = false
            getUiMapId:revert()
            QuestieLoader:ImportModule("ZoneDB").GetUiMapIdByAreaId = function() return 10 end
            local frame = CreateIconFrame("MinimapOnly")
            QuestieFramePool.GetFrame = spy.new(function() return frame end)
            QuestieMap.QueueDraw = spy.new(function() end)
            Questie.usedIcons = {[1] = "texture"}

            local dbm = QuestieLoader:ImportModule("QuestieDBMIntegration")
            dbm.private.hudEnabled = true
            registerHud = stub(dbm, "RegisterMapIcon", function() end)
            local worldIcon, minimapIcon = QuestieMap:DrawWorldIcon({Id = 42, Icon = 1}, 1, 50, 60, nil, nil, "minimap")
            Questie.db.profile.floatIconsOnMinimapEdge = floatSetting

            assert.is_nil(worldIcon)
            assert.are.equal(frame, minimapIcon)
            assert.spy(registerHud).was.called_with(frame, frame)
            assert.is_true(frame.miniMapIcon)
            assert.spy(QuestieFramePool.GetFrame).was.called(1)
            assert.spy(QuestieMap.QueueDraw).was.called_with(_, "MINIMAP", _, _, 10, 0.5, 0.6, true, false)
            assert.are.same({MinimapOnly = "MinimapOnly"}, QuestieMap.questIdFrames[42])
        end)

        it("preserves paired icon drawing by default", function()
            getUiMapId:revert()
            QuestieLoader:ImportModule("ZoneDB").GetUiMapIdByAreaId = function() return 10 end
            local frameMap, frameMini = CreateIconFrame("World"), CreateIconFrame("Mini")
            local frames = {frameMap, frameMini}
            QuestieFramePool.GetFrame = spy.new(function() return table.remove(frames, 1) end)
            QuestieMap.QueueDraw = spy.new(function() end)
            Questie.usedIcons = {[1] = "texture"}

            local worldIcon, minimapIcon = QuestieMap:DrawWorldIcon({Id = 42, Icon = 1}, 1, 50, 60)

            assert.are.equal(frameMap, worldIcon)
            assert.are.equal(frameMini, minimapIcon)
            assert.are.equal(frameMini, frameMap.minimapTwin)
            assert.spy(QuestieMap.QueueDraw).was.called(2)
            assert.are.same({World = "World", Mini = "Mini"}, QuestieMap.questIdFrames[42])
        end)

        it("should warn and skip the icon when no map or parent area exists", function()
            local worldIcon, minimapIcon = QuestieMap:DrawWorldIcon({Name = "Missing location"}, 123, 50, 50)

            assert.is_nil(worldIcon)
            assert.is_nil(minimapIcon)
            assert.spy(Questie.Warning).was.called_with("No UiMapID or fitting parentAreaId for areaId : 123 - Missing location")
        end)

        ---@param hiddenQuestId? QuestId
        local function mockWorldIcons(hiddenQuestId)
            getUiMapId.returns(1429)
            local getColor = spy.new(function() return 0.1, 0.2, 0.3 end)
            Questie.usedIcons, QuestieMap.QueueDraw = {[1] = "texture"}, function() end
            QuestieFramePool.GetFrame = function()
                return {
                    texture = {GetVertexColor = getColor},
                    UpdateTexture = function() end,
                    GetName = tostring,
                    ---@param self IconFrame
                    ShouldBeHidden = function(self) return self.data.Id == hiddenQuestId end,
                    ---@param self IconFrame
                    FakeHide = function(self) self.hidden = true end,
                }
            end
            return getColor
        end

        it("should hide an icon that is drawn while its quest is hidden", function()
            mockWorldIcons(8)
            local shownIcon, shownMinimapIcon = QuestieMap:DrawWorldIcon({Id = 7}, 12, 50, 50)
            local hiddenIcon, hiddenMinimapIcon = QuestieMap:DrawWorldIcon({Id = 8}, 12, 50, 50)

            assert.are_same({nil, nil, true, true}, {shownIcon.hidden, shownMinimapIcon.hidden, hiddenIcon.hidden, hiddenMinimapIcon.hidden})
        end)

        it("defers party HUD registration while registering other icons immediately", function()
            local getColor = mockWorldIcons()
            local dbm = QuestieLoader:ImportModule("QuestieDBMIntegration")
            registerHud = stub(dbm, "RegisterMapIcon", function() end)

            dbm.private.hudEnabled = false
            QuestieMap:DrawWorldIcon({Id = 3, Icon = 1}, 123, 10, 20)
            assert.spy(registerHud).was.not_called()
            assert.spy(getColor).was.not_called()

            dbm.private.hudEnabled = true
            local normal, twin = QuestieMap:DrawWorldIcon({Id = 1, Icon = 1}, 123, 50, 60)
            assert.spy(registerHud).was.called_with(normal, twin)
            QuestieMap:DrawWorldIcon({Id = 2, Icon = 1, ObjectiveData = {IsPartyObjective = true}}, 123, 30, 40)
            assert.spy(registerHud).was.called(1)
        end)
    end)

    describe("ShowObject", function()
        local waypoints = {{{62, 60}, {65, 63}}}
        local getObject
        local getDungeonLocation
        local originalProfile

        before_each(function()
            originalProfile = Questie.db.profile
            Questie.db.profile = WithIdSettings({})
            dofile("Localization/l10n.lua")
            ---@type QuestieDB
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            ---@type ZoneDB
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            getObject = stub(QuestieDB, "GetObject", function(_, id)
                return {id = id, name = "Mailbox", spawns = {[1519] = {{61, 76}}}, waypoints = {[1519] = waypoints, [12] = waypoints}}
            end)
            getDungeonLocation = stub(ZoneDB, "GetDungeonLocation", function() return nil end)
            QuestieMap.DrawManualIcon = spy.new(function(_, _, zone) return {zone = zone} end)
            QuestieMap.DrawWaypoints = spy.new(function() end)
        end)

        after_each(function()
            Questie.db.profile = originalProfile
            getObject:revert()
            getDungeonLocation:revert()
        end)

        it("should draw waypoints on the spawn icon in their zone, and on a new icon at the first waypoint elsewhere", function()
            QuestieMap:ShowObject(5)

            assert.spy(QuestieMap.DrawManualIcon).was.called(2)
            assert.spy(QuestieMap.DrawManualIcon).was.called_with(QuestieMap, match._, 1519, 61, 76, nil)
            assert.spy(QuestieMap.DrawManualIcon).was.called_with(QuestieMap, match._, 12, 62, 60, nil)
            assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, {zone = 1519}, "o_5", waypoints, 1519)
            assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, {zone = 12}, "o_5", waypoints, 12)
        end)

        -- What is shown on the map like this comes from the Journey, which has a setting of its own for the IDs
        it("should only name its ID in its tooltip while the Journey shows the IDs of objects", function()
            local body
            QuestieMap.DrawManualIcon = function(_, data) body = data.ManualTooltipData.Body end

            Questie.db.profile.showObjectIDs.tooltip = true
            QuestieMap:ShowObject(5)
            local bodyWithoutId = body
            Questie.db.profile.showObjectIDs.journey = true
            QuestieMap:ShowObject(5)

            assert.are_same({{}, {{"ID:", "5"}}}, {bodyWithoutId, body})
        end)

        it("should keep the tooltip it is given as it is", function()
            local body
            QuestieMap.DrawManualIcon = function(_, data) body = data.ManualTooltipData.Body end
            Questie.db.profile.showObjectIDs.journey = true

            QuestieMap:ShowObject(5, nil, nil, "Mailbox", {{"Given", "1"}})

            assert.are_same({{"Given", "1"}}, body)
        end)
    end)

    describe("ShowNPC", function()
        local getNPC, getDungeonLocation, appendSkills
        local body
        local originalProfile

        before_each(function()
            originalProfile = Questie.db.profile
            Questie.db.profile = WithIdSettings({})
            dofile("Localization/l10n.lua")
            getNPC = stub(QuestieLoader:ImportModule("QuestieDB"), "GetNPC", function(_, id)
                -- Health is no longer in the database, which gives these instead
                return {id = id, name = "Innkeeper", minLevel = 30, maxLevel = 30, minLevelHealth = 0, maxLevelHealth = 1,
                    spawns = {[1519] = {{61, 76}}}}
            end)
            getDungeonLocation = stub(QuestieLoader:ImportModule("ZoneDB"), "GetDungeonLocation", function() return nil end)
            appendSkills = stub(QuestieLoader:ImportModule("WeaponMasterSkills"), "AppendSkillsToTitle", function(title) return title end)
            QuestieMap.DrawManualIcon = function(_, data) body = data.ManualTooltipData.Body end
        end)

        after_each(function()
            Questie.db.profile = originalProfile
            getNPC:revert()
            getDungeonLocation:revert()
            appendSkills:revert()
        end)

        it("should only name its ID in its tooltip while the Journey shows the IDs of NPCs", function()
            Questie.db.profile.showNPCIDs.tooltip = true
            QuestieMap:ShowNPC(6740)
            local bodyWithoutId = body
            Questie.db.profile.showNPCIDs.journey = true
            QuestieMap:ShowNPC(6740)

            assert.are_same({{"Level: ", "30"}}, bodyWithoutId)
            assert.are_same({{"ID: ", "6740"}, {"Level: ", "30"}}, body)
        end)

        it("should keep the tooltip it is given as it is", function()
            local given = {{"Given", "1"}}
            Questie.db.profile.showNPCIDs.journey = true

            QuestieMap:ShowNPC(6740, nil, nil, "Innkeeper", given)

            assert.are_same({{"Given", "1"}}, body)
        end)
    end)

    describe("ShowNPC and ShowObject inside a dungeon", function()
        local SHADOWFANG_KEEP = 209
        local SILVERPINE_ENTRANCE = {130, 44.8, 67.8}
        local spawns
        local getNpc, getObject, getDungeonLocation, appendSkills

        before_each(function()
            dofile("Localization/l10n.lua")
            ---@type QuestieDB
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            ---@type ZoneDB
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            spawns = {}
            getNpc = stub(QuestieDB, "GetNPC", function(_, id)
                return {id = id, name = "Rethilgore", minLevel = 20, maxLevel = 20, spawns = spawns}
            end)
            getObject = stub(QuestieDB, "GetObject", function(_, id)
                return {id = id, name = "Enchanted Silver Ingot", spawns = spawns}
            end)
            getDungeonLocation = stub(ZoneDB, "GetDungeonLocation", function(_, areaId)
                if areaId == SHADOWFANG_KEEP then return {SILVERPINE_ENTRANCE} end
            end)
            appendSkills = stub(QuestieLoader:ImportModule("WeaponMasterSkills"), "AppendSkillsToTitle", function(title) return title end)
            QuestieMap.DrawManualIcon = spy.new(function() return {} end)
        end)

        after_each(function()
            getNpc:revert()
            getObject:revert()
            getDungeonLocation:revert()
            appendSkills:revert()
        end)

        for _, show in ipairs({"ShowNPC", "ShowObject"}) do
            it(show .. " draws a spawn marked {-1, -1} only at the entrance", function()
                spawns[SHADOWFANG_KEEP] = {{-1, -1}}

                QuestieMap[show](QuestieMap, 5)

                assert.spy(QuestieMap.DrawManualIcon).was.called(1)
                assert.spy(QuestieMap.DrawManualIcon).was.called_with(QuestieMap, match._, 130, 44.8, 67.8, nil)
            end)

            it(show .. " draws a spawn with coordinates inside at the entrance and at its position", function()
                spawns[SHADOWFANG_KEEP] = {{40, 50}}

                QuestieMap[show](QuestieMap, 5)

                assert.spy(QuestieMap.DrawManualIcon).was.called(2)
                assert.spy(QuestieMap.DrawManualIcon).was.called_with(QuestieMap, match._, 130, 44.8, 67.8, nil)
                assert.spy(QuestieMap.DrawManualIcon).was.called_with(QuestieMap, match._, SHADOWFANG_KEEP, 40, 50, nil)
            end)
        end
    end)

    describe("DrawManualIcon", function()
        local originalProfile, originalUtils, originalQueueDraw
        local ZoneDB, getUiMapId
        local mapIcon, minimapIcon
        local isExplored

        local function _CreateIcon()
            return {
                texture = {SetTexture = function() end, SetVertexColor = function() end},
                SetWidth = function() end,
                SetHeight = function() end,
                GetName = function() return "QuestieManualTestIcon" end,
                FakeHide = spy.new(function() end),
            }
        end

        local data = {id = 1, Name = "Innkeeper", GetIconScale = function() return 1 end}

        before_each(function()
            originalProfile = Questie.db.profile
            originalUtils = QuestieMap.utils
            originalQueueDraw = QuestieMap.QueueDraw
            Questie.db.profile = WithIdSettings({enabled = true, enableMapIcons = true, enableMiniMapIcons = true, hideUnexploredMapIcons = true})
            isExplored = true
            QuestieMap.utils = {
                IsExplored = spy.new(function() return isExplored end),
                RescaleIcon = function() end,
            }
            QuestieMap.QueueDraw = function() end
            QuestieMap.manualFrames = {}
            ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            getUiMapId = stub(ZoneDB, "GetUiMapIdByAreaId", function() return 1429 end)
            mapIcon = _CreateIcon()
            minimapIcon = _CreateIcon()
            local frames = {mapIcon, minimapIcon}
            QuestieFramePool.GetFrame = function() return table.remove(frames, 1) end
        end)

        after_each(function()
            Questie.db.profile = originalProfile
            QuestieMap.utils = originalUtils
            QuestieMap.QueueDraw = originalQueueDraw
            getUiMapId:revert()
        end)

        it("should hide the map and minimap icon when the area is unexplored", function()
            isExplored = false

            QuestieMap:DrawManualIcon(data, 12, 50, 60, "Inn")

            assert.spy(QuestieMap.utils.IsExplored).was.called_with(1429, 50, 60)
            assert.spy(mapIcon.FakeHide).was.called(1)
            assert.spy(minimapIcon.FakeHide).was.called(1)
        end)

        it("should show the icons when the area is explored", function()
            QuestieMap:DrawManualIcon(data, 12, 50, 60, "Inn")

            assert.spy(mapIcon.FakeHide).was.not_called()
            assert.spy(minimapIcon.FakeHide).was.not_called()
        end)

        it("should show the icons in an unexplored area when the option is off", function()
            isExplored = false
            Questie.db.profile.hideUnexploredMapIcons = false

            QuestieMap:DrawManualIcon(data, 12, 50, 60, "Inn")

            assert.spy(mapIcon.FakeHide).was.not_called()
            assert.spy(minimapIcon.FakeHide).was.not_called()
        end)

        it("should show icons the user explicitly shows from search in an unexplored area", function()
            isExplored = false

            QuestieMap:DrawManualIcon(data, 12, 50, 60)

            assert.spy(mapIcon.FakeHide).was.not_called()
            assert.spy(minimapIcon.FakeHide).was.not_called()
        end)
    end)

    describe("UnloadQuestFrames", function()
        local QuestiePartyObjectives, originalScheduleUpdate

        before_each(function()
            QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
            originalScheduleUpdate = QuestiePartyObjectives.ScheduleUpdate
            QuestiePartyObjectives.ScheduleUpdate = spy.new(function() end)
        end)

        after_each(function()
            QuestiePartyObjectives.ScheduleUpdate = originalScheduleUpdate
        end)

        ---@param objective QuestObjective
        ---@param key number|string
        local function registerSpawn(objective, key)
            local data = {Id = 42, ObjectiveData = objective, AlreadySpawnedId = key}
            objective.AlreadySpawned[key] = {data = data, mapRefs = {}, minimapRefs = {}}
            return data
        end

        it("preserves a replacement spawn when a completion unload resumes on the same special objective", function()
            local special = {AlreadySpawned = {}}
            local old = registerSpawn(special, "o_123")
            local names = {}
            QuestieMap.questIdFrames[42] = names
            for i = 1, 31 do
                local name = "TestSpecial" .. i
                _G[name] = {poolGeneration = 1, data = old}
                names[name] = name
            end

            local task = coroutine.create(function() QuestieMap.UnloadLocalQuestFrames(42) end)
            assert(coroutine.resume(task))
            assert.are.equal("suspended", coroutine.status(task))
            assert.is_nil(special.AlreadySpawned["o_123"])

            -- A redraw reserves this target before its first buttons exist.
            local replacement = registerSpawn(special, "o_123")
            assert(coroutine.resume(task))
            for i = 1, 31 do _G["TestSpecial" .. i] = nil end

            assert.spy(QuestieFramePool.UnloadFrame).was.called(31)
            assert.are.equal(replacement, special.AlreadySpawned["o_123"] and special.AlreadySpawned["o_123"].data)
        end)

        it("leaves party-owned frames in place while unloading completed local objectives", function()
            local party = {IsPartyObjective = true, AlreadySpawned = {}}
            local localObj = {AlreadySpawned = {}}
            local partyData = registerSpawn(party, 1)
            local localData = registerSpawn(localObj, 1)
            local names = {}
            QuestieMap.questIdFrames[42] = names
            for i = 1, 34 do
                local name = "TestOwner" .. i
                _G[name] = {poolGeneration = 1, data = i > 32 and partyData or localData}
                names[name] = name
            end
            local task = coroutine.create(function() QuestieMap.UnloadLocalQuestFrames(42) end)
            assert(coroutine.resume(task))
            assert.are.equal("suspended", coroutine.status(task))
            assert(coroutine.resume(task))
            assert.are.same({TestOwner33 = "TestOwner33", TestOwner34 = "TestOwner34"}, names)
            assert.are.equal(partyData, party.AlreadySpawned[1].data)
            assert.are.same({}, localObj.AlreadySpawned)
            assert.spy(QuestieFramePool.UnloadFrame).was.called(32)
            assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.not_called()
            for i = 1, 34 do _G["TestOwner" .. i] = nil end
        end)

        it("rechecks retained party pins after turn-in clears tracking without overriding other filters", function()
            local party = {IsPartyObjective = true, AlreadySpawned = {}}
            local data = registerSpawn(party, 1)
            local map = {data = data, hidden = true, ShouldBeHidden = function() return false end, FakeShow = spy.new(function() end)}
            local mini = {data = data, ShouldBeHidden = function() return true end, FakeHide = spy.new(function() end)}
            local oldSetting = Questie.db.profile.hideUntrackedQuestsMapIcons
            Questie.db.profile.hideUntrackedQuestsMapIcons = true
            _G.TestPartyMap, _G.TestPartyMini = map, mini
            QuestieMap.questIdFrames[42] = {TestPartyMap = "TestPartyMap", TestPartyMini = "TestPartyMini"}

            coroutine.wrap(function() QuestieMap:UnloadQuestFrames(42) end)()
            _G.TestPartyMap, _G.TestPartyMini = nil, nil
            Questie.db.profile.hideUntrackedQuestsMapIcons = oldSetting

            assert.spy(map.FakeShow).was.called(1)
            assert.spy(mini.FakeHide).was.called(1)
            assert.spy(QuestieFramePool.UnloadFrame).was.not_called()
        end)

        it("lets the party renderer recheck its own buttons after a local quest leaves the log", function()
            local party = {IsPartyObjective = true, AlreadySpawned = {}}
            local data = registerSpawn(party, 1)
            _G.TestParty = {poolGeneration = 1, data = data}
            _G.TestLocal = {poolGeneration = 1, data = {Id = 42}}
            QuestieMap.questIdFrames[42] = {TestParty = "TestParty", TestLocal = "TestLocal"}

            coroutine.wrap(function() QuestieMap:UnloadQuestFrames(42) end)()
            _G.TestParty, _G.TestLocal = nil, nil

            assert.are.same({TestParty = "TestParty"}, QuestieMap.questIdFrames[42])
            assert.spy(QuestieFramePool.UnloadFrame).was.called(1)
            assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.called_with(QuestiePartyObjectives, 42)
        end)

        it("removes polygon ownership even when no ordinary quest frames remain", function()
            local thread = coroutine.create(function() QuestieMap:UnloadQuestFrames(42) end)
            assert.is_true(coroutine.resume(thread))
            assert.spy(QuestieLoader:ImportModule("QuestiePolygon").RemoveQuest).was.called_with(42)
        end)

        it("keeps polygon ownership when unloading only a specific icon type", function()
            local thread = coroutine.create(function() QuestieMap:UnloadQuestFrames(42, 1) end)
            assert.is_true(coroutine.resume(thread))
            assert.spy(QuestieLoader:ImportModule("QuestiePolygon").RemoveQuest).was.not_called()
        end)

        it("should clear AlreadySpawned for objective frames on full unload", function()
            local objective = {AlreadySpawned = {}}
            local data = registerSpawn(objective, 123)
            _G.QuestieFrame1 = {poolGeneration = 1, data = data}
            _G.QuestieFrame2 = {poolGeneration = 1, data = data}
            QuestieMap.questIdFrames[42] = {
                QuestieFrame1 = "QuestieFrame1",
                QuestieFrame2 = "QuestieFrame2",
            }

            local thread = coroutine.create(function()
                QuestieMap:UnloadQuestFrames(42)
            end)
            coroutine.resume(thread)

            assert.are_same({}, objective.AlreadySpawned)
            assert.is_nil(QuestieMap.questIdFrames[42])
            assert.spy(QuestieFramePool.UnloadFrame).was.called_with(QuestieFramePool, _G.QuestieFrame1)
            assert.spy(QuestieFramePool.UnloadFrame).was.called_with(QuestieFramePool, _G.QuestieFrame2)

            _G.QuestieFrame1 = nil
            _G.QuestieFrame2 = nil
        end)

        it("should keep the registrations of frames drawn while it yields, and drop the stale ones", function()
            local processed = {}
            QuestieFramePool.UnloadFrame = function(_, frame) processed[#processed + 1] = frame.name end
            QuestieMap.questIdFrames[1] = {QuestieStale = "QuestieStale"}
            for i = 1, 31 do
                local name = "QuestieFrame" .. i
                _G[name] = {name = name, poolGeneration = 1, data = {Id = 1}}
                QuestieMap.questIdFrames[1][name] = name
            end

            local thread = coroutine.create(function()
                QuestieMap:UnloadQuestFrames(1)
            end)
            coroutine.resume(thread)
            assert.are.equal("suspended", coroutine.status(thread))
            -- It yielded after 30 frames. A frame it unloaded is drawn again, and so is a new one.
            QuestieMap.questIdFrames[1][processed[1]] = processed[1]
            QuestieMap.questIdFrames[1].QuestieNew = "QuestieNew"
            coroutine.resume(thread)

            assert.are.equal(31, #processed)
            local registered = {}
            for name in pairs(QuestieMap.questIdFrames[1] or {}) do
                registered[#registered + 1] = name
            end
            table.sort(registered)
            local expected = {processed[1], "QuestieNew"}
            table.sort(expected)
            assert.are_same(expected, registered)

            for i = 1, 31 do
                _G["QuestieFrame" .. i] = nil
            end
        end)

        for _, mode in ipairs({"full", "filtered"}) do
            it("leaves a reused button and its new registration alone during a " .. mode .. " unload", function()
                local names = {}
                QuestieMap.questIdFrames[1] = names
                local data = {Id = 1, Icon = 6}
                for i = 1, 31 do
                    local name = "QuestieFrame" .. i
                    names[name] = name
                    _G[name] = {poolGeneration = 1, data = data}
                end

                local thread = coroutine.create(function()
                    QuestieMap:UnloadQuestFrames(1, mode == "filtered" and 6 or nil)
                end)
                assert.is_true(coroutine.resume(thread))
                assert.are.equal("suspended", coroutine.status(thread))
                -- A second cleanup released the last button and a new draw reused it for the same spawn.
                local remaining = next(names)
                _G[remaining].poolGeneration = 2
                local ok, err = coroutine.resume(thread)
                assert.is_true(ok, err)
                assert.are.equal("dead", coroutine.status(thread))
                assert.spy(QuestieFramePool.UnloadFrame).was.called(30)
                assert.are.equal(remaining, QuestieMap.questIdFrames[1][remaining])
                for i = 1, 31 do _G["QuestieFrame" .. i] = nil end
            end)
        end

        it("should finish when all registrations were cleared while it yields", function()
            QuestieFramePool.UnloadFrame = function() end
            QuestieMap.questIdFrames[1] = {}
            for i = 1, 31 do
                local name = "QuestieFrame" .. i
                _G[name] = {name = name, poolGeneration = 1, data = {Id = 1}}
                QuestieMap.questIdFrames[1][name] = name
            end

            local thread = coroutine.create(function()
                QuestieMap:UnloadQuestFrames(1)
            end)
            coroutine.resume(thread)
            assert.are.equal("suspended", coroutine.status(thread))
            QuestieMap.questIdFrames = {}
            local finished, err = coroutine.resume(thread)

            assert.is_true(finished, err)
            assert.are.equal("dead", coroutine.status(thread))
            assert.is_nil(QuestieMap.questIdFrames[1])

            for i = 1, 31 do
                _G["QuestieFrame" .. i] = nil
            end
        end)

        it("should schedule a party objectives update once all frames of the quest are unloaded", function()
            local unloadedWhenScheduled
            QuestiePartyObjectives.ScheduleUpdate = spy.new(function() unloadedWhenScheduled = QuestieMap.questIdFrames[1] == nil end)
            QuestieMap.questIdFrames[1] = {QuestieFrame1 = "QuestieFrame1"}

            coroutine.resume(coroutine.create(function()
                QuestieMap:UnloadQuestFrames(1)
            end))

            -- The party renderer can now check which objectives the local player still needs.
            assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.called_with(QuestiePartyObjectives, 1)
            assert.is_true(unloadedWhenScheduled)
        end)

        it("should not schedule a party objectives update when only the frames of one icon type are unloaded", function()
            QuestieMap.questIdFrames[1] = {}

            coroutine.resume(coroutine.create(function()
                QuestieMap:UnloadQuestFrames(1, "available")
            end))

            assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.not_called()
        end)

        it("skips a frame that another quest reused while the unload was under way", function()
            -- Unloading either frame makes the other look recycled: its deferred unload finished
            -- and the pool handed it to another quest before this loop reached it.
            local first, second = {poolGeneration = 1, data = {Id = 1}}, {poolGeneration = 1, data = {Id = 1}}
            _G.QuestieFrame1, _G.QuestieFrame2 = first, second
            QuestieMap.questIdFrames[1] = {QuestieFrame1 = "QuestieFrame1", QuestieFrame2 = "QuestieFrame2"}
            local unloaded = {}
            QuestieFramePool.UnloadFrame = spy.new(function(_, frame)
                unloaded[frame] = true
                local other = frame == first and second or first
                other.poolGeneration, other.data = 2, {Id = 99}
            end)

            assert.is_true(coroutine.resume(coroutine.create(function() QuestieMap:UnloadQuestFrames(1) end)))

            assert.spy(QuestieFramePool.UnloadFrame).was.called(1)
            local recycled = first.data.Id == 99 and first or second
            assert.is_nil(unloaded[recycled])
            _G.QuestieFrame1, _G.QuestieFrame2 = nil, nil
        end)

        it("should not throw an error when called from a coroutine", function()
            QuestieMap.questIdFrames[1] = {QuestieFrame1 = "QuestieFrame1"}

            local co = coroutine.create(function()
                QuestieMap:UnloadQuestFrames(1)
            end)

            assert.is_true(coroutine.resume(co))
        end)

        it("should throw an error when not called from a coroutine", function()
            assert.has_error(function()
                QuestieMap:UnloadQuestFrames(1)
            end, "UnloadQuestFrames must be called from a coroutine")
        end)
    end)

    describe("queued draw", function()
        local originalProfile, originalGetScaleValue, originalSetDrawOrder, originalAddWorldMapIconMap
        local originalTimerAPI, originalIsInInstance
        local HBDPins
        local tickers

        -- Fires the draw queue's ticker, as the client would once its interval elapses. Found by its rate
        -- because InitializeQueue also starts the minimap fade ticker.
        local function RunDrawCycle()
            local tickRate = QuestieLoader:ImportModule("MapDrawQueue").GetTickRate()
            for _, ticker in ipairs(tickers) do
                if ticker.interval == tickRate then
                    ticker.callback()
                    return
                end
            end
            error("the draw queue ticker was never started")
        end

        before_each(function()
            originalProfile = Questie.db.profile
            Questie.db.profile = WithIdSettings({globalScale = 0.7, globalTownsfolkScale = 0.6})
            originalGetScaleValue = QuestieMap.GetScaleValue
            QuestieMap.GetScaleValue = function() return 1 end
            originalSetDrawOrder = QuestieMap.utils.SetDrawOrder
            QuestieMap.utils.SetDrawOrder = function() end
            HBDPins = QuestieLoader:ImportModule("HBDPins")
            originalAddWorldMapIconMap = HBDPins.AddWorldMapIconMap
            HBDPins.AddWorldMapIconMap = function() end

            originalTimerAPI = _G.C_Timer
            originalIsInInstance = _G.IsInInstance
            tickers = {}
            _G.C_Timer = {
                NewTicker = function(interval, callback)
                    tickers[#tickers + 1] = {interval = interval, callback = callback}
                    return {Cancel = function() end}
                end,
            }
            _G.IsInInstance = function() return false, "none" end
            -- The real queue rather than a stub: what is under test is what one of its cycles does to a frame.
            dofile("Modules/Map/MapDrawQueue.lua")
            QuestieMap:InitializeQueue()
        end)

        after_each(function()
            Questie.db.profile = originalProfile
            QuestieMap.GetScaleValue = originalGetScaleValue
            QuestieMap.utils.SetDrawOrder = originalSetDrawOrder
            HBDPins.AddWorldMapIconMap = originalAddWorldMapIconMap
            _G.C_Timer = originalTimerAPI
            _G.IsInInstance = originalIsInInstance
        end)

        it("keeps the registered world marker and its queued minimap twin at the same chosen position", function()
            local world = {data = {IconScale = 1}, UiMapID = 1416, SetSize = function() end, GlowUpdate = function() end}
            local mini = {data = world.data, UiMapID = 1416, miniMapIcon = true}
            HBDPins.AddWorldMapIconMap = spy.new(function() end)
            local addMini = stub(HBDPins, "AddMinimapIconMap")
            QuestieMap:QueueDraw(QuestieMap.ICON_MAP_TYPE, Questie, world, 1416, 0.39, 0.9, HBD_PINS_WORLDMAP_SHOW_WORLD)
            RunDrawCycle()
            QuestieMap:QueueDraw(QuestieMap.ICON_MINIMAP_TYPE, Questie, mini, 1416, 0.39, 0.9, true, false)
            QuestieMap.PlaceObjectiveMarker(world, mini, 33, 81)
            assert.spy(addMini).was.not_called()
            RunDrawCycle()
            assert.are.same({33, 81, 33, 81}, {world.x, world.y, mini.x, mini.y})
            assert.spy(HBDPins.AddWorldMapIconMap).was.called_with(_, _, match.is_ref(world), 1416, 0.33, 0.81, HBD_PINS_WORLDMAP_SHOW_WORLD)
            assert.spy(addMini).was.called_with(_, _, match.is_ref(mini), 1416, 0.33, 0.81, true, false)
            assert.is_nil(world.pendingDraw)
            assert.is_nil(mini.pendingDraw)
            addMini:revert()
        end)

        it("refreshes the minimap registration and cached fade location without moving a recycled twin", function()
            local world = {data = {}, UiMapID = 1416}
            local mini = {data = world.data, UiMapID = 1416, miniMapIcon = true, worldX = 12, worldY = 13}
            local addMini = stub(HBDPins, "AddMinimapIconMap")
            Questie.db.profile.floatIconsOnMinimapEdge = true
            QuestieMap.PlaceObjectiveMarker(world, mini, 33, 81)
            assert.spy(addMini).was.called_with(_, _, match.is_ref(mini), 1416, 0.33, 0.81, true, true)
            assert.is_nil(mini.worldX)
            assert.is_nil(mini.worldY)
            mini.data = {}
            QuestieMap.PlaceObjectiveMarker(world, mini, 10, 20)
            assert.spy(addMini).was.called(1)
            assert.are.same({33, 81}, {mini.x, mini.y})
            addMini:revert()
        end)

        it("uses the latest base when drawing queued world icons and leaves minimap draws alone", function()
            local arriving = {data = {IconScale = 1}, SetSize = function() end, GlowUpdate = function() end}
            local manual = {isManualIcon = true, data = {IconScale = 1}, SetSize = function() end, GlowUpdate = function() end}
            local mini = {miniMapIcon = true}
            local registered = stub(HBDPins, "EnumerateRegisteredWorldMapIcons", function() return pairs({}) end)
            local addMini = stub(HBDPins, "AddMinimapIconMap")
            QuestieMap.utils.SetDrawOrder = spy.new(function() end)
            QuestieMap:QueueDraw(QuestieMap.ICON_MAP_TYPE, Questie, arriving, 1, 0.5, 0.5, 1)
            QuestieMap:QueueDraw(QuestieMap.ICON_MAP_TYPE, Questie, manual, 1, 0.5, 0.5, 1)
            QuestieMap:QueueDraw(QuestieMap.ICON_MINIMAP_TYPE, Questie, mini, 1, 0.5, 0.5, 1)

            QuestieMap.SetWorldMapIconBaseFrameLevel(2100)
            QuestieMap.SetWorldMapIconBaseFrameLevel(2200, 2050)
            RunDrawCycle()
            registered:revert()
            addMini:revert()

            assert.spy(QuestieMap.utils.SetDrawOrder).was.called_with(match.is_ref(arriving), 2200, 2050)
            assert.spy(QuestieMap.utils.SetDrawOrder).was.called_with(match.is_ref(manual), 2200, 2050)
            assert.spy(QuestieMap.utils.SetDrawOrder).was.called_with(match.is_ref(mini))
        end)

        it("should rebuild the glow after applying a queued icon's final size", function()
            local calls = {}
            local frame = {
                data = {IconScale = 1},
                isManualIcon = false,
                SetSize = function(_, width) calls[#calls + 1] = {kind = "size", width = width} end,
                GlowUpdate = function() calls[#calls + 1] = {kind = "glow"} end,
            }

            QuestieMap:QueueDraw(QuestieMap.ICON_MAP_TYPE, Questie, frame, 1, 0.5, 0.5, 1)
            RunDrawCycle()

            assert.are.equal(2, #calls)
            assert.are.equal("size", calls[1].kind)
            assert.are.equal(16 * 0.7, calls[1].width)
            assert.are.equal("glow", calls[2].kind)
        end)
    end)

end)
