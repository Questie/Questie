dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("TooltipHandler", function()
    ---@type l10n
    local l10n
    ---@type QuestieTooltips
    local QuestieTooltips
    local _QuestieTooltips

    local PLAYER_ZONE = 440
    local OBJECT_NAME = "Battered Chest"

    ---Installs GameTooltip spies for lines, ID double lines, and Show.
    ---@return nil
    local function _MockGameTooltip()
        _G.GameTooltip = {
            AddLine = spy.new(function() end),
            AddDoubleLine = spy.new(function() end),
            Show = spy.new(function() end),
        }
    end

    before_each(function()
        _G.Questie.db.profile.enableTooltips = true
        _G.Questie.db.profile.showObjectIDs.tooltip = false
        _G.Questie.db.profile.debugEnabled = false
        _G.LibQuestieDB = {Object = {IdsByName = spy.new(function() return nil end)}}
        QuestieLoader:ProvideModule("LibQuestieDB", LibQuestieDB)

        _G.debugstack = function() return "stack line" end
        dofile("Localization/l10n.lua")
        l10n = QuestieLoader:ImportModule("l10n")

        QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
        QuestieTooltips.GetTooltip = spy.new(function() end)

        dofile("Modules/Tooltips/TooltipHandler.lua")
        _QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips").private
        _MockGameTooltip()
    end)

    after_each(function()
        _G.LibQuestieDB = nil
    end)

    describe("Quest and Comms registration through object hover", function()
        local QuestieComms, QuestieDB, mock, objectKeys
        ---@type ZoneDB
        local ZoneDB
        local originalParentZone, originalMappedArea
        local originalIsInGroup, originalUnitName, originalCTimer, originalGetQuestObjectives
        local REMOTE_QUEST_ID = 42
        local PARTY_LINE = "   goldOpen the chest: 1/3 (|cFFFFFFFFBob|rgold)|r"

        before_each(function()
            originalIsInGroup, originalUnitName = _G.IsInGroup, _G.UnitName
            originalCTimer, originalGetQuestObjectives = _G.C_Timer, C_QuestLog.GetQuestObjectives
            _G.IsInGroup = function() return true end
            _G.UnitName = function() return "Local" end
            _G.C_Timer = {After = function() end}
            C_QuestLog.GetQuestObjectives = function() return {} end

            mock = LoadQuestieDBMock()
            objectKeys = mock.lib.Meta.ObjectMeta.objectKeys
            mock.SetBaseRow("Object", 1001, {
                [objectKeys.name] = OBJECT_NAME,
                [objectKeys.spawns] = {[PLAYER_ZONE] = {{10, 10}}},
            })
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.QueryObjectSingle = mock.lib.Object.Get
            QuestieDB.GetQuest = function() return nil end
            -- The tooltip sorts quests by level and type; these have neither.
            QuestieDB.QueryQuestSingle = function() return nil end
            QuestieDB.GetQuestTagInfo = function() end
            dofile("Modules/Libs/QuestieLib.lua")
            local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            QuestieLoader:ImportModule("QuestLogCache").TryGetQuest = function() return nil end
            QuestieLib.GetColoredQuestName = function() return "Party Quest" end
            QuestieLib.GetRGBForObjective = function() return "gold" end
            QuestieLib.GetLoadedQuestObjectives = function()
                return {{text = "Open the chest: 0/3", type = "object"}}
            end
            QuestieLib.GetFullObjectiveText = function() return "Open the chest" end
            QuestieLib.Count = function(_, values)
                local count = 0
                for _ in pairs(values) do count = count + 1 end
                return count
            end
            local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
            dofile("Modules/Quest/ActiveQuests.lua")
            QuestiePlayer.numberOfGroupMembers = 2
            QuestiePlayer.GetPartyMemberByName = function(_, name)
                if name == "Bob" then return {colorHex = "FFFFFFFF"} end
            end
            ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            originalParentZone, originalMappedArea = ZoneDB.GetParentZoneId, ZoneDB.GetMappedAreaId
            ZoneDB.GetParentZoneId = function() return nil end
            ZoneDB.GetMappedAreaId = function(mapId) if mapId == 1414 then return 10073 end end
            QuestieComms = QuestieLoader:ImportModule("QuestieComms")
            QuestieComms.data = {}
            QuestieComms.remotePlayerEnabled = {}
            QuestieComms.remotePlayerClasses = {}
            QuestieComms.remoteQuestLogs = {}

            -- Exercise both registries and the real rendering path, not a stubbed GetTooltip.
            dofile("Modules/Network/QuestieCommsData.lua")
            dofile("Modules/Tooltips/SecretUnitTooltipCache.lua")
            dofile("Modules/Tooltips/Tooltip.lua")
            QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
            dofile("Modules/Tooltips/TooltipHandler.lua")
            _QuestieTooltips = QuestieTooltips.private
            QuestieComms.data:RegisterTooltip(REMOTE_QUEST_ID, "Bob", {
                {type = "o", id = 1001, fulfilled = 1, required = 3},
            })
        end)

        after_each(function()
            ZoneDB.GetParentZoneId, ZoneDB.GetMappedAreaId = originalParentZone, originalMappedArea
            _G.IsInGroup, _G.UnitName = originalIsInGroup, originalUnitName
            _G.C_Timer, C_QuestLog.GetQuestObjectives = originalCTimer, originalGetQuestObjectives
        end)

        it("shows a party-only objective without local registration and removes it when the party quest ends", function()
            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Party Quest")
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, PARTY_LINE)
            assert.spy(GameTooltip.AddLine).was.called(2)
            assert.is_nil(next(QuestieTooltips.lookupByKey))

            QuestieComms.data:RemoveQuestFromPlayer(REMOTE_QUEST_ID, "Bob")
            _MockGameTooltip()
            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)
            assert.spy(GameTooltip.AddLine).was.not_called()
        end)

        it("keeps party lines after local tooltip data is removed", function()
            QuestieTooltips:RegisterObjectiveTooltip(7, "o_1001", {Index = 1})
            QuestieTooltips:RemoveQuest(7)

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.is_nil(next(QuestieTooltips.lookupByKey))
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, PARTY_LINE)
            assert.spy(GameTooltip.AddLine).was.called(2)
        end)

        it("filters party objectives for namesakes by zone, including a dungeon's parent area", function()
            mock.SetBaseRow("Object", 2002, {
                [objectKeys.name] = OBJECT_NAME,
                [objectKeys.spawns] = {[12] = {{20, 20}}},
            })
            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, 12)
            assert.spy(GameTooltip.AddLine).was.not_called()

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, PARTY_LINE)

            _MockGameTooltip()
            ZoneDB.GetParentZoneId = function(_, areaId)
                if areaId == 999 then return PLAYER_ZONE end
            end
            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, 999, 1414)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, PARTY_LINE)
        end)

        describe("Rift Away consoles", function()
            ---@type HBD
            local HBD
            local originalPosition, originalCoordinates

            before_each(function()
                HBD = QuestieLoader:ImportModule("HBD")
                originalPosition, originalCoordinates = HBD.GetPlayerWorldPosition, HBD.GetWorldCoordinatesFromZone
                _G.IsInGroup = function() return false end
                QuestieDB.GetItemDroprate = function() end
                QuestieLoader:ImportModule("ActiveQuests").Add(84213, {})
                mock.SetBaseRow("Object", 461155, {
                    [objectKeys.name] = "Console",
                    [objectKeys.spawns] = {[10073] = {{59.145, 99.66}}},
                })
                mock.SetBaseRow("Object", 456918, {
                    [objectKeys.name] = "Console",
                    [objectKeys.spawns] = {[40] = {{53.45, 40.01}}, [85] = {{53.56, 57.21}}},
                })
                QuestieTooltips:RegisterObjectiveTooltip(84213, "o_461155", {Index = 65, Description = "Teleport"})
                QuestieTooltips:RegisterObjectiveTooltip(84213, "o_456918", {Index = 66, Description = "Summon"})

                ZoneDB.GetParentZoneId = function(_, area) if area == 2317 then return 440 end end
                HBD.GetPlayerWorldPosition = function() return 0, 0, 1 end
                HBD.GetWorldCoordinatesFromZone = function(_, x, y, map)
                    assert.are.equal(1414, map)
                    assert.near(0.59145, x, 0.00001)
                    assert.near(0.9966, y, 0.00001)
                    return 6, 8, 1 -- 10 yards from the player
                end
            end)

            after_each(function()
                HBD.GetPlayerWorldPosition, HBD.GetWorldCoordinatesFromZone = originalPosition, originalCoordinates
            end)

            it("shows only the teleport at the nearby Kalimdor spawn outside Tanaris", function()
                _QuestieTooltips.AddObjectDataToTooltip("Console", 2317, 1414)

                assert.spy(GameTooltip.AddLine).was.called(2)
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "   goldTeleport")
            end)

            it("includes a spawn exactly 200 yards away and excludes one just beyond it", function()
                HBD.GetPlayerWorldPosition = function() return 6 + 200, 8, 1 end
                _QuestieTooltips.AddObjectDataToTooltip("Console", 2317, 1414)
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "   goldTeleport")

                _MockGameTooltip()
                HBD.GetPlayerWorldPosition = function() return 6 + 201, 8, 1 end
                _QuestieTooltips.AddObjectDataToTooltip("Console", 2317, 1414)
                assert.spy(GameTooltip.AddLine).was.not_called()
            end)

            it("rejects a distant continent spawn even if the zone name is unknown", function()
                HBD.GetPlayerWorldPosition = function() return 1006, 8, 1 end

                _QuestieTooltips.AddObjectDataToTooltip("Console", 2317, 1414)
                _QuestieTooltips.AddObjectDataToTooltip("Console", 10073, 1414)

                assert.spy(GameTooltip.AddLine).was.not_called()
            end)

            it("requires a known position on the same continent", function()
                HBD.GetPlayerWorldPosition = function() return nil, nil, 1 end
                _QuestieTooltips.AddObjectDataToTooltip("Console", 2317, 1414)
                HBD.GetPlayerWorldPosition = function() return 6, 8, 0 end
                _QuestieTooltips.AddObjectDataToTooltip("Console", 2317, 1414)

                assert.spy(GameTooltip.AddLine).was.not_called()
            end)

            it("skips the continent distance check when the zone or its parent already matches", function()
                mock.SetBaseRow("Object", 461155, {
                    [objectKeys.name] = "Console",
                    [objectKeys.spawns] = {[440] = {{10, 10}}, [10073] = {{59.145, 99.66}}},
                })
                HBD.GetPlayerWorldPosition = spy.new(function() end)

                for _, areaId in ipairs({440, 2317}) do
                    _MockGameTooltip()
                    _QuestieTooltips.AddObjectDataToTooltip("Console", areaId, 1414)
                    assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "   goldTeleport")
                end
                assert.spy(HBD.GetPlayerWorldPosition).was.not_called()
            end)

            it("skips the position lookup on an unmapped continent", function()
                HBD.GetPlayerWorldPosition = spy.new(function() end)
                _QuestieTooltips.AddObjectDataToTooltip("Console", 3483, 101)

                assert.spy(HBD.GetPlayerWorldPosition).was.not_called()
                assert.spy(GameTooltip.AddLine).was.not_called()
            end)

            it("shows only the summon in both Westfall and Tirisfal Glades", function()
                for _, area in ipairs({40, 85}) do
                    _MockGameTooltip()
                    _QuestieTooltips.AddObjectDataToTooltip("Console", area)

                    assert.spy(GameTooltip.AddLine).was.called(2)
                    assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "   goldSummon")
                end
            end)
        end)

        it("moves local objective lines to a corrected name without re-registering the objective", function()
            _G.IsInGroup = function() return false end
            QuestieLoader:ImportModule("ActiveQuests").Add(7, {})
            QuestieDB.GetItemDroprate = function() return nil end
            local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            QuestieLib.GetColoredQuestName = function() return "Local Quest" end
            QuestieTooltips:RegisterObjectiveTooltip(7, "o_1001", {
                Index = 1, Id = 1001, Type = "object", Description = "Open the chest", Update = function() end,
            })
            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "   goldOpen the chest")

            mock.lib.Corrections.Set("Test", "Object", "rename", {[1001] = {[objectKeys.name] = "Renamed Chest"}})
            _MockGameTooltip()
            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)
            assert.spy(GameTooltip.AddLine).was.not_called()

            _QuestieTooltips.AddObjectDataToTooltip("Renamed Chest", PLAYER_ZONE)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Local Quest")
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "   goldOpen the chest")
            assert.spy(GameTooltip.AddLine).was.called(2)
        end)
    end)

    describe("AddObjectDataToTooltip with same-named quest objects", function()
        local QuestieDB, DistanceUtils, originalQuery, originalNearest

        before_each(function()
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
            originalQuery, originalNearest = QuestieDB.QueryObjectSingle, DistanceUtils.GetNearestSpawn
            QuestieDB.QueryObjectSingle = function(id) return {[PLAYER_ZONE] = {{id, id}}} end
            DistanceUtils.GetNearestSpawn = function(spawns)
                local distance = spawns[PLAYER_ZONE][1][1]
                return {1, 1}, PLAYER_ZONE, distance
            end
            _G.LibQuestieDB.Object.IdsByName = function() return {1, 2} end
        end)

        after_each(function()
            QuestieDB.QueryObjectSingle, DistanceUtils.GetNearestSpawn = originalQuery, originalNearest
        end)

        it("should only show the closest object when several have quest lines", function()
            QuestieTooltips.GetTooltip = function(key) return {key} end
            -- object 2 is closer
            DistanceUtils.GetNearestSpawn = function(spawns)
                return {1, 1}, PLAYER_ZONE, 100 - spawns[PLAYER_ZONE][1][1]
            end

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(GameTooltip.AddLine).was.called(1)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "o_2")
        end)

        it("should keep candidates whose spawn does not resolve", function()
            QuestieTooltips.GetTooltip = function(key) return {key} end
            DistanceUtils.GetNearestSpawn = function(spawns)
                if spawns[PLAYER_ZONE][1][1] == 1 then
                    return nil, nil, 999999999
                end
                return {2, 2}, PLAYER_ZONE, 5
            end

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(GameTooltip.AddLine).was.called(2)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "o_1")
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "o_2")
        end)

        it("should keep all same-named objects with dungeon markers", function()
            QuestieDB.QueryObjectSingle = function() return {[721] = {{-1, -1}}} end
            QuestieTooltips.GetTooltip = function(key) return {key} end
            DistanceUtils.GetNearestSpawn = function() return {1, 1}, 721, 50 end

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(GameTooltip.AddLine).was.called(2)
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "o_1")
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "o_2")
        end)

        it("should keep objects that are equally close", function()
            QuestieTooltips.GetTooltip = function(key) return {key} end
            DistanceUtils.GetNearestSpawn = function() return {1, 1}, PLAYER_ZONE, 50 end

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(GameTooltip.AddLine).was.called(2)
        end)

        it("should show the only quest object without a distance check", function()
            QuestieTooltips.GetTooltip = function(key)
                if key == "o_1" then return {key} end
            end
            DistanceUtils.GetNearestSpawn = spy.new(function() end)

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "o_1")
            assert.spy(DistanceUtils.GetNearestSpawn).was.not_called()
        end)
    end)

    describe("AddUnitDataToTooltip", function()
        local saved

        before_each(function()
            saved = {issecretvalue = _G.issecretvalue, UnitGUID = _G.UnitGUID, GetTooltip = QuestieTooltips.GetTooltip}
            _G.UnitGUID = spy.new(function() return "Creature-0-0-0-0-1125-0" end)
            QuestieTooltips.GetTooltip = spy.new(function() return {"Beer Basted Boar Ribs"} end)
            GameTooltip.IsForbidden = function() return false end
            GameTooltip.NumLines = function() return 0 end
            GameTooltip.GetUnit = function() return "Crag Boar", "mouseover" end
        end)

        after_each(function()
            _G.issecretvalue, _G.UnitGUID = saved.issecretvalue, saved.UnitGUID
            QuestieTooltips.GetTooltip = saved.GetTooltip
        end)

        it("adds quest lines for a readable NPC", function()
            _QuestieTooltips.AddUnitDataToTooltip(GameTooltip)

            assert.spy(QuestieTooltips.GetTooltip).was.called_with("m_1125")
            assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Beer Basted Boar Ribs")
        end)

        it("leaves the tooltip alone when Forever hides the unit name or GUID", function()
            local secretGuid = "Creature-0-0-0-0-9999-0" -- Flagged secret; it would otherwise pass the creature check.
            _G.issecretvalue = function(value) return value == "Secret name" or value == secretGuid end
            GameTooltip.GetUnit = function() return "Secret name", "mouseover" end
            _QuestieTooltips.AddUnitDataToTooltip(GameTooltip)
            assert.spy(_G.UnitGUID).was.not_called()

            GameTooltip.GetUnit = function() return "Crag Boar", "mouseover" end
            _G.UnitGUID = function() return secretGuid end
            _QuestieTooltips.AddUnitDataToTooltip(GameTooltip)

            assert.spy(QuestieTooltips.GetTooltip).was.not_called()
            assert.spy(GameTooltip.AddLine).was.not_called()
            assert.spy(GameTooltip.AddDoubleLine).was.not_called()
        end)
    end)

    describe("AddSpellIdToTooltip", function()
        local tooltip, savedIsSecret

        before_each(function()
            Questie.db.profile.showSpellIDs.tooltip = true
            savedIsSecret = _G.issecretvalue
            tooltip = {AddDoubleLine = spy.new(function() end)}
        end)

        after_each(function()
            Questie.db.profile.showSpellIDs.tooltip = nil
            _G.issecretvalue = savedIsSecret
        end)

        it("adds the Spell ID with a gold label and white value only while Show Spell IDs is enabled", function()
            _QuestieTooltips.AddSpellIdToTooltip(tooltip, 133)
            assert.spy(tooltip.AddDoubleLine).was.called_with(tooltip, "Spell ID", 133, 1, 0.82, 0, 1, 1, 1)

            Questie.db.profile.showSpellIDs.tooltip = false
            _QuestieTooltips.AddSpellIdToTooltip(tooltip, 133)
            assert.spy(tooltip.AddDoubleLine).was.called(1)
        end)

        it("adds nothing without a spell ID", function()
            _QuestieTooltips.AddSpellIdToTooltip(tooltip, nil)

            assert.spy(tooltip.AddDoubleLine).was.not_called()
        end)

        it("hands a secret spell ID to the tooltip untouched", function()
            local function inspected() error("secret spell ID inspected") end
            local secretId = setmetatable({}, {
                __tostring = inspected, __concat = inspected, __eq = inspected, __lt = inspected, __le = inspected,
                __index = inspected, __len = inspected, __add = inspected,
            })
            _G.issecretvalue = function(value) return rawequal(value, secretId) end
            local rendered
            tooltip.AddDoubleLine = function(_, _, right) rendered = right end

            _QuestieTooltips.AddSpellIdToTooltip(tooltip, secretId)

            assert.is_true(rawequal(rendered, secretId))
        end)

        it("leaves the tooltip without an ID line when the client refuses a secret spell ID", function()
            _G.issecretvalue = function(value) return value == 133 end
            tooltip.AddDoubleLine = function() error("secret argument refused") end

            assert.has_no.errors(function() _QuestieTooltips.AddSpellIdToTooltip(tooltip, 133) end)
        end)
    end)

    describe("AddItemDataToTooltip", function()
        local originalTooltip
        local originalGetTooltip
        local originalQueryItem
        local originalItemIDSetting
        local QuestieDB

        before_each(function()
            originalTooltip = _G.GameTooltip
            originalGetTooltip = QuestieTooltips.GetTooltip
            originalItemIDSetting = Questie.db.profile.showItemIDs.tooltip
            Questie.db.profile.showItemIDs.tooltip = false
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            originalQueryItem = QuestieDB.QueryItemSingle
            QuestieDB.QueryItemSingle = function() return nil end
            QuestieTooltips.GetTooltip = spy.new(function() return {"Wolves Across the Border", "0/8 Tough Wolf Meat"} end)
        end)

        after_each(function()
            _G.GameTooltip = originalTooltip
            QuestieTooltips.GetTooltip = originalGetTooltip
            QuestieDB.QueryItemSingle = originalQueryItem
            Questie.db.profile.showItemIDs.tooltip = originalItemIDSetting
        end)

        local links = {
            {name = "Classic hex-colored links", link = "|cffffffff|Hitem:750::::::::1:::::::::|h[Tough Wolf Meat]|h|r"},
            {name = "Forever named-color links", link = "|cnIQ1:|Hitem:750::::::::1:1488:::::::::|h[Tough Wolf Meat]|h|r"},
        }
        for _, case in ipairs(links) do
            it("adds objective text to " .. case.name, function()
                _G.GameTooltip = {
                    GetItem = function() return "Tough Wolf Meat", case.link end,
                    GetName = function() return "GameTooltip" end,
                    NumLines = function() return 0 end,
                    AddLine = spy.new(function() end),
                }

                _QuestieTooltips.AddItemDataToTooltip(GameTooltip)

                assert.spy(QuestieTooltips.GetTooltip).was.called_with("i_750")
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "0/8 Tough Wolf Meat")
            end)
        end

        it("adds the Item ID to the clicked-link tooltip, not the hover tooltip", function()
            Questie.db.profile.showItemIDs.tooltip = true
            local itemRef = {
                GetItem = function() return "Tough Wolf Meat", links[2].link end,
                GetName = function() return "ItemRefTooltip" end,
                AddLine = spy.new(function() end),
                AddDoubleLine = spy.new(function() end),
            }
            GameTooltip.NumLines = function() return 0 end

            _QuestieTooltips.AddItemDataToTooltip(itemRef)

            assert.spy(itemRef.AddDoubleLine).was.called_with(itemRef, "Item ID", "|cFFFFFFFF750|r")
            assert.spy(GameTooltip.AddDoubleLine).was.not_called()
        end)

        it("leaves the tooltip alone when Forever hides the item link", function()
            local originalIsSecret = _G.issecretvalue
            _G.issecretvalue = function(value) return value == "Secret link" end
            _G.GameTooltip = {
                GetItem = function() return "Tough Wolf Meat", "Secret link" end,
                AddLine = spy.new(function() end),
            }

            _QuestieTooltips.AddItemDataToTooltip(GameTooltip)
            _G.issecretvalue = originalIsSecret

            assert.spy(QuestieTooltips.GetTooltip).was.not_called()
            assert.spy(GameTooltip.AddLine).was.not_called()
        end)
    end)

    describe("AddObjectDataToTooltip", function()
        describe("quest lines for provider-matched Objects", function()
            it("should show objectives without a zone filter for a provider-wide unique name", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1001} end)
                QuestieTooltips.GetTooltip = spy.new(function()
                    return {"Quest Name", "0/1 Test Objective", "0/1 Other Objective"}
                end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(GameTooltip.AddLine).was.called(3)
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Quest Name")
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "0/1 Test Objective")
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "0/1 Other Objective")
                assert.spy(GameTooltip.Show).was.not_called()
                assert.spy(QuestieTooltips.GetTooltip).was.called_with("o_1001", 0, nil)
            end)

            it("should deduplicate lines across Objects sharing the hovered name", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1, 2} end)
                QuestieTooltips.GetTooltip = spy.new(function(key)
                    if key == "o_1" then
                        return {"Quest Name"}
                    elseif key == "o_2" then
                        return {"Quest Name", "Quest Name 2"}
                    end
                end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(GameTooltip.AddLine).was.called(2)
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Quest Name")
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Quest Name 2")
                assert.spy(GameTooltip.Show).was.not_called()
                assert.spy(QuestieTooltips.GetTooltip).was.called_with("o_1", PLAYER_ZONE, nil)
                assert.spy(QuestieTooltips.GetTooltip).was.called_with("o_2", PLAYER_ZONE, nil)
            end)

            it("should stop after ten Objects with tooltip data", function()
                local providerIds = {}
                for objectId = 1, 11 do
                    providerIds[objectId] = objectId
                end
                LibQuestieDB.Object.IdsByName = spy.new(function() return providerIds end)
                QuestieTooltips.GetTooltip = spy.new(function() return {"Quest Name"} end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(QuestieTooltips.GetTooltip).was.called(10)
            end)

            it("should show quest lines after ten empty Object tooltip results", function()
                local tooltips = {
                    o_1 = {}, o_2 = {}, o_3 = {}, o_4 = {}, o_5 = {},
                    o_6 = {}, o_7 = {}, o_8 = {}, o_9 = {}, o_10 = {},
                    o_11 = {"Quest Name"},
                }
                LibQuestieDB.Object.IdsByName = spy.new(function()
                    return {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}
                end)
                ---@param key string
                ---@return string[]?
                QuestieTooltips.GetTooltip = spy.new(function(key)
                    return tooltips[key]
                end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(QuestieTooltips.GetTooltip).was.called_with("o_11", PLAYER_ZONE, nil)
                assert.spy(GameTooltip.AddLine).was.called(1)
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Quest Name")
            end)

            it("should add nothing for an unknown name", function()
                _QuestieTooltips.AddObjectDataToTooltip("Unknown Object", PLAYER_ZONE)

                assert.spy(QuestieTooltips.GetTooltip).was.not_called()
                assert.spy(GameTooltip.AddLine).was.not_called()
                assert.spy(GameTooltip.Show).was.not_called()
            end)
        end)

        describe("Object ID line from the provider name index", function()
            before_each(function()
                _G.Questie.db.profile.showObjectIDs.tooltip = true
            end)

            it("should show a single Object ID", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1} end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(LibQuestieDB.Object.IdsByName).was.called_with(OBJECT_NAME)
                assert.spy(GameTooltip.AddDoubleLine).was.called_with(GameTooltip, l10n("Object ID"), "|cFFFFFFFF1|r")
            end)

            it("should show the first ID with the count for several Objects", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1, 2} end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(GameTooltip.AddDoubleLine).was.called_with(GameTooltip, l10n("Object ID"), "|cFFFFFFFF1 (2)|r")
            end)

            it("should cap the count at 10+ outside debug mode", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11} end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(GameTooltip.AddDoubleLine).was.called_with(GameTooltip, l10n("Object ID"), "|cFFFFFFFF1 (10+)|r")
            end)

            it("should show the full count above ten in debug mode", function()
                _G.Questie.db.profile.debugEnabled = true
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11} end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(GameTooltip.AddDoubleLine).was.called_with(GameTooltip, l10n("Object ID"), "|cFFFFFFFF1 (11)|r")
            end)

            it("should add no Object ID line when the provider knows no Object with that name", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return nil end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(GameTooltip.AddDoubleLine).was.not_called()
            end)

            it("should count all matching Objects even when only one has quest lines", function()
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1, 2, 3} end)
                QuestieTooltips.GetTooltip = spy.new(function(key)
                    if key == "o_1" then return {"Quest Name"} end
                end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(LibQuestieDB.Object.IdsByName).was.called(1)
                assert.spy(GameTooltip.AddDoubleLine).was.called_with(GameTooltip, l10n("Object ID"), "|cFFFFFFFF1 (3)|r")
                assert.spy(QuestieTooltips.GetTooltip).was.called(3)
                assert.spy(GameTooltip.AddLine).was.called(1)
                assert.spy(GameTooltip.AddLine).was.called_with(GameTooltip, "Quest Name")
            end)
        end)

        for _, enableObjectID in ipairs({false, true}) do
            it("should hide wrong-zone quest lines with Object IDs " .. tostring(enableObjectID), function()
                Questie.db.profile.showObjectIDs.tooltip = enableObjectID
                LibQuestieDB.Object.IdsByName = spy.new(function() return {1001, 2002} end)
                -- Only the Object in zone 12 has quest lines; its namesake is in the player's zone.
                ---@param key string
                ---@param zoneFilter AreaId
                ---@return string[]?
                QuestieTooltips.GetTooltip = spy.new(function(key, zoneFilter)
                    if key == "o_1001" and (zoneFilter == 0 or zoneFilter == 12) then
                        return {"Wrong-zone quest"}
                    end
                end)

                _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

                assert.spy(LibQuestieDB.Object.IdsByName).was.called(1)
                assert.spy(LibQuestieDB.Object.IdsByName).was.called_with(OBJECT_NAME)
                assert.spy(QuestieTooltips.GetTooltip).was.called(2)
                assert.spy(QuestieTooltips.GetTooltip).was.called_with("o_1001", PLAYER_ZONE, nil)
                assert.spy(QuestieTooltips.GetTooltip).was.called_with("o_2002", PLAYER_ZONE, nil)
                assert.spy(GameTooltip.AddLine).was.not_called()
            end)
        end

        it("should not render Object IDs while the Object ID setting is disabled", function()
            LibQuestieDB.Object.IdsByName = spy.new(function() return {1} end)

            _QuestieTooltips.AddObjectDataToTooltip(OBJECT_NAME, PLAYER_ZONE)

            assert.spy(LibQuestieDB.Object.IdsByName).was.called_with(OBJECT_NAME)
            assert.spy(GameTooltip.AddDoubleLine).was.not_called()
        end)
    end)
end)
