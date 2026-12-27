dofile("setupTests.lua")

describe("HereBeDragons-Pins world map", function()
    local globalNames = {"CreateFrame", "CreateFromMixins", "MapCanvasDataProviderMixin", "MapCanvasPinMixin",
        "CreateUnsecuredRegionPoolInstance", "CreateFramePool", "Minimap", "GetCVar", "WorldMapFrame", "C_Minimap",
        "WOW_PROJECT_ID", "C_AddOns", "C_Map"}
    local savedGlobals
    local pins
    local map

    local function CreateMapIcon()
        return {
            SetParent = function(self, parent) self.parent = parent end,
            SetScale = function(self, scale) self.scale = scale end,
            ClearAllPoints = function() end,
            SetPoint = function(self, _, _, _, x, y)
                self.offsetX, self.offsetY = x, y
                self.placements = (self.placements or 0) + 1
            end,
            Show = function() end,
            Hide = function() end,
        }
    end

    before_each(function()
        savedGlobals = {}
        for _, name in ipairs(globalNames) do
            savedGlobals[name] = _G[name]
        end

        map = {
            activePins = {},
            enumerateCount = 0,
        }
        function map:AcquirePin(template)
            assert.are.equal(pins.worldmapPinTemplate, template)
            local pin = setmetatable({
                UseFrameLevelType = function() end,
                SetScalingLimits = function() end,
                SetParent = function(self, parent) self.parent = parent end,
                ClearAllPoints = function(self) self.canvas = nil end,
                SetAllPoints = function(self, canvas) self.canvas = canvas end,
                GetMap = function() return map end,
            }, {__index = pins.worldmapProviderPin})
            pin:OnLoad()
            pin:OnAcquired()
            self.activePins[pin] = true
            return pin
        end
        function map:RemovePin(pin)
            self.activePins[pin] = nil
            pin:OnReleased()
        end
        function map:EnumeratePinsByTemplate()
            self.enumerateCount = self.enumerateCount + 1
            return pairs(self.activePins)
        end

        local frame = {SetScript = function() end, UnregisterAllEvents = function() end, RegisterEvent = function() end}
        QuestieLoader:ImportModule("HBD").RegisterCallback = function() end
        _G.CreateFrame = function() return frame end
        _G.CreateFromMixins = function(mixin)
            local copy = {}
            for k, v in pairs(mixin) do
                copy[k] = v
            end
            return copy
        end
        _G.MapCanvasDataProviderMixin = {GetMap = function() return map end}
        _G.MapCanvasPinMixin = {}
        _G.WOW_PROJECT_ID = WOW_PROJECT_CAMELOT
        _G.C_AddOns = {GetAddOnEnableState = function() return 2 end}
        _G.CreateUnsecuredRegionPoolInstance = nil
        _G.CreateFramePool = function() return {} end
        _G.C_Minimap = nil
        _G.Minimap = {GetZoom = function() return 0 end}
        _G.GetCVar = function() return "0" end
        _G.WorldMapFrame = {
            GetCanvas = function() return {} end,
            pinPools = {},
            AddDataProvider = function() end,
        }

        dofile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")
        pins = QuestieLoader:ImportModule("HBDPins")
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do
            _G[name] = savedGlobals[name]
        end
    end)

    -- Another addon that copied this file kept Questie's template name, so both shared one pool and
    -- Questie's tooltip walked the other addon's pins.
    it("should name its world map pin pool after the addon that loads it", function()
        local original = WorldMapFrame.pinPools[pins.worldmapPinTemplate]
        loadfile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")("OtherAddon")

        assert.are.equal("OtherAddon-WorldMapLayer", pins.worldmapPinTemplate)
        local other = WorldMapFrame.pinPools[pins.worldmapPinTemplate]
        assert.is_not_nil(other)
        assert.are_not.equal(original, other)
    end)

    describe("world map placement", function()
        local function IsPlaced(icon)
            for placed in pins.EnumerateWorldMapIcons() do
                if placed == icon then return true end
            end
            return false
        end

        before_each(function()
            local hbd = QuestieLoader:ImportModule("HBD")
            hbd.mapData = {[1] = {}, [2] = {}}
            hbd.GetWorldCoordinatesFromZone = function(_, x, y) return x, y, 0 end
            hbd.GetZoneCoordinatesFromWorldInstance = function(_, x, y) return x, y end

            map.mapId = 1
            map.ScrollContainer = {zoomLevels = {}}
            map.width, map.height = 1000, 600
            map.scale, map.zoom, map.globalScale = 1, 0, 1
            function map:GetMapID() return self.mapId end
            function map:GetCanvas() return self end
            function map:GetSize() return self.width, self.height end
            function map:GetCanvasScale() return self.scale end
            function map:GetGlobalPinScale() return self.globalScale end
            function map:GetCanvasZoomPercent()
                assert(self.ScrollContainer.zoomLevels)
                return self.zoom
            end
        end)

        describe("registration between refreshes", function()
            local originalHide

            before_each(function()
                originalHide = Questie.db.profile.hideIconsOnContinents
                Questie.db.profile.hideIconsOnContinents = false
            end)

            after_each(function()
                Questie.db.profile.hideIconsOnContinents = originalHide
            end)

            it("places a new objective on first open after leaving the zone and returning", function()
                local old, added = CreateMapIcon(), CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, old, 1, 0.1, 0.3)
                pins.worldmapProvider:RefreshAllData()

                -- Before the first open GetMapID can follow the player without a provider refresh.
                map.mapId = 2
                pins:RemoveWorldMapIcon(Questie, old)
                pins:AddWorldMapIconMap(Questie, added, 1, 0.2, 0.4, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                assert.is_false(IsPlaced(added))

                map.mapId = 1
                pins.worldmapProvider:RefreshAllData()
                assert.is_true(IsPlaced(added))
                assert.is_false(IsPlaced(old))
            end)

            it("places a manual note registered while continent icons were temporarily disabled", function()
                QuestieLoader:ImportModule("HBD").mapData[2].mapType = Enum.UIMapType.Continent
                map.mapId = 2
                local old, note = CreateMapIcon(), CreateMapIcon()
                note.isManualIcon = true
                pins:AddWorldMapIconMap(Questie, old, 1, 0.1, 0.3, HBD_PINS_WORLDMAP_SHOW_WORLD)
                pins.worldmapProvider:RefreshAllData()

                Questie.db.profile.hideIconsOnContinents = true
                pins:RemoveWorldMapIcon(Questie, old)
                pins:AddWorldMapIconMap(Questie, note, 1, 0.2, 0.4, HBD_PINS_WORLDMAP_SHOW_WORLD)
                assert.is_false(IsPlaced(note))

                Questie.db.profile.hideIconsOnContinents = false
                pins.worldmapProvider:RefreshAllData()
                assert.is_true(IsPlaced(note))
            end)
        end)

        it("uses one layer even when another map addon is enabled", function()
            local a, b = CreateMapIcon(), CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, a, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.4)

            assert.are.equal(a.parent, b.parent)
            assert.is_true(map.activePins[a.parent])
            assert.is_nil(a.parent.icon)
        end)

        it("keeps world map registrations and the pool off the shared module", function()
            pins:AddWorldMapIconMap(Questie, CreateMapIcon(), 1, 0.1, 0.2)
            assert.is_nil(pins.worldmapPins)
            assert.is_nil(pins.worldmapPinRegistry)
            assert.is_nil(pins.worldmapIconPins)
            assert.is_nil(pins.worldmapPinsPool)
        end)

        it("enumerates only placed icons, including those hidden by Questie", function()
            local removed, survivor = CreateMapIcon(), CreateMapIcon()
            survivor.hidden = true
            pins:AddWorldMapIconMap(Questie, removed, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, survivor, 1, 0.3, 0.4)
            pins:RemoveWorldMapIcon(Questie, removed)
            pins:AddWorldMapIconMap(Questie, CreateMapIcon(), 2, 0.2, 0.3, HBD_PINS_WORLDMAP_SHOW_CURRENT)

            local placed = {}
            for icon in pins.EnumerateWorldMapIcons() do
                placed[#placed + 1] = icon
            end
            assert.are.equal(1, #placed)
            assert.are.equal(survivor, placed[1])
        end)

        it("enumerates each registered icon with its source map, including off-map icons", function()
            local placed, offMap, removed = CreateMapIcon(), CreateMapIcon(), CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, placed, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, offMap, 2, 0.3, 0.4, HBD_PINS_WORLDMAP_SHOW_CURRENT)
            pins:AddWorldMapIconMap(Questie, removed, 1, 0.5, 0.6)
            pins:RemoveWorldMapIcon(Questie, removed)

            local sources = {}
            for icon, data in pins.EnumerateRegisteredWorldMapIcons() do
                sources[icon] = data.uiMapID
            end
            assert.are.equal(1, sources[placed])
            assert.are.equal(2, sources[offMap])
            assert.is_nil(sources[removed])
        end)

        describe("zone transforms and viewports", function()
            local api, timers, oldTimer, oldReady

            local function addIcon(mapId, x, y, flag)
                local icon = CreateMapIcon()
                icon.data = {Icon = 1, GetIconScale = function() return 1 end}
                function icon:SetFixedFrameLevel() end
                function icon:SetFrameLevel(level) self.level = level end
                function icon:SetSize(width) self.width = width end
                function icon:GlowUpdate() end
                pins:AddWorldMapIconMap(Questie, icon, mapId, x, y, flag)
                return icon
            end

            before_each(function()
                oldTimer = _G.C_Timer
                timers = {}
                _G.C_Timer = {After = function(_, callback) table.insert(timers, callback) end}
                dofile("Public/WorldMapIcons.lua")
                api = Questie.API
                oldReady = api.isReady
                api.isReady = true
            end)

            after_each(function()
                api.isReady = oldReady
                _G.C_Timer = oldTimer
            end)

            it("sets and resets the draw order of both placed and off-map registrations through the public API", function()
                dofile("Modules/Map/QuestieMap.lua")
                dofile("Modules/Map/QuestieMapUtils.lua")
                local placed = addIcon(1, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                local offMap = addIcon(2, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                assert.is_true(IsPlaced(placed))
                assert.is_false(IsPlaced(offMap))
                assert.is_true(api.SetWorldMapIconBaseFrameLevel(2100))
                assert.are.same({2104, 2104}, {placed.level, offMap.level})
                pins:RemoveWorldMapIcon(Questie, placed)
                assert.is_true(api.ClearWorldMapIconBaseFrameLevel())
                assert.are.same({2104, 2020}, {placed.level, offMap.level})
                assert.is_false(api.ClearWorldMapIconBaseFrameLevel())
                api.SetWorldMapIconBaseFrameLevel(2200)
                assert.is_true(api.SetWorldMapIconBaseFrameLevel(nil))
                assert.are.equal(2020, offMap.level)
            end)

            it("can put another addon's icons between townsfolk and quests and reset both together", function()
                dofile("Modules/Map/QuestieMap.lua")
                dofile("Modules/Map/QuestieMapUtils.lua")
                local quest = addIcon(1, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                local manual = addIcon(2, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                manual.isManualIcon = true
                manual.data.Icon = "Interface/Icons/INV_Misc_Coin_01"

                assert.is_true(api.SetWorldMapIconBaseFrameLevel(2100, 2050))
                assert.are.same({2104, 2050}, {quest.level, manual.level})
                assert.is_true(api.SetWorldMapIconBaseFrameLevel(2100, 2060))
                assert.are.equal(2060, manual.level)
                assert.is_true(api.SetWorldMapIconBaseFrameLevel(2100))
                assert.are.same({2104, 2100}, {quest.level, manual.level})

                api.SetWorldMapIconBaseFrameLevel(2100, 2050)
                assert.is_true(api.ClearWorldMapIconBaseFrameLevel())
                assert.are.same({2020, 2016}, {quest.level, manual.level})
            end)

            it("resizes only icons revealed after a continent to zone switch", function()
                dofile("Modules/Map/QuestieMap.lua")
                dofile("Modules/Map/QuestieMapUtils.lua")
                dofile("Modules/Map/HBDHooks.lua")
                local hbd = QuestieLoader:ImportModule("HBD")
                hbd.mapData[1].mapType = Enum.UIMapType.Continent
                hbd.mapData[2].mapType = Enum.UIMapType.Zone
                _G.C_Map = {GetAreaInfo = function() end, GetMapInfo = function(id) return hbd.mapData[id] end}
                pins.worldmapProvider.OnMapChanged = function(self) self:RefreshAllData() end
                QuestieLoader:ImportModule("HBDHooks"):Init()

                local retained = addIcon(1, 0.25, 0.25, HBD_PINS_WORLDMAP_SHOW_WORLD)
                local arriving = addIcon(1, 0.75, 0.25, HBD_PINS_WORLDMAP_SHOW_WORLD)
                pins.worldmapProvider:OnMapChanged()
                local continentWidth = arriving.width
                api.SetWorldMapViewport(2, 0, 0, 0.5, 1)
                map.mapId = 2
                pins.worldmapProvider:OnMapChanged()
                assert.is_false(IsPlaced(arriving))
                assert.is_true(retained.width > continentWidth)
                local retainedGlow = spy.on(retained, "GlowUpdate")

                api.ClearWorldMapViewport(2)
                timers[1]()
                assert.is_true(IsPlaced(arriving))
                assert.are.equal(retained.width, arriving.width)
                assert.spy(retainedGlow).was.not_called()
            end)

            it("skips a queued refresh after removal and resumes on the same map", function()
                local provider = pins.worldmapProvider
                local owningMap = map
                provider.GetMap = function() return owningMap end
                local icon = addIcon(2, 0.25, 0.5)
                api.SetWorldMapViewport(1, 0.5, 0, 1, 1)

                provider:RemoveAllData()
                owningMap = nil
                timers[1]()
                api.SetWorldMapZoneTransform(2, 1, 0.5, 0, 1, 1)
                assert.are.equal(1, #timers)
                assert.are.equal(UIParent, icon.parent)

                owningMap = map
                provider:RefreshAllData()
                assert.are.equal(750, icon.offsetX)
                api.ClearWorldMapZoneTransform(2, 1)
                timers[2]()
                assert.are.equal(UIParent, icon.parent)
            end)

            it("batches viewport and transform changes, then restores the normal bounds", function()
                local neighbour = addIcon(2, 0.25, 0.5)
                local edge = addIcon(1, 1, 0.5)
                local current = addIcon(2, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                assert.is_false(api.SetWorldMapViewport(99, 0, 0, 1, 1))
                assert.is_true(api.SetWorldMapViewport(1, -1, 0, 1, 1))
                api.SetWorldMapZoneTransform(2, 1, -0.5, 0, 1, 1)
                api.SetWorldMapViewport(1, -0.25, 0, 0.75, 1)
                assert.are.equal(1, #timers)
                timers[1]()
                assert.are.equal(-250, neighbour.offsetX)
                assert.is_false(IsPlaced(edge))
                assert.is_false(IsPlaced(current))
                assert.is_true(api.SetWorldMapViewport(1, -0.25, 0, 0.75, 1))
                assert.are.equal(1, #timers)

                assert.is_true(api.ClearWorldMapViewport(1))
                timers[2]()
                assert.is_false(api.ClearWorldMapViewport(1))
                assert.is_false(IsPlaced(neighbour))
                assert.is_true(IsPlaced(edge))
            end)

            it("accepts native projections beyond the edge only on the chosen destination", function()
                local hbd = QuestieLoader:ImportModule("HBD")
                hbd.mapData[2].mapType = Enum.UIMapType.Zone
                hbd.GetZoneCoordinatesFromWorldInstance = function(_, x, y, _, _, allowOutOfBounds)
                    if allowOutOfBounds then return x + 1, y - 1 end
                end
                api.SetWorldMapViewport(2, 0, -0.5, 1.25, 1)
                assert.are.equal(0, #timers)
                local icon = addIcon(1, 0.25, 0.5)
                assert.is_false(IsPlaced(icon))
                map.mapId = 2
                pins.worldmapProvider:RefreshAllData()
                assert.are.same({1250, 300}, {icon.offsetX, icon.offsetY})
                local far = CreateMapIcon()
                pins:AddWorldMapIconWorld(Questie, far, 0, 0.25, 0.49)
                assert.is_false(IsPlaced(far))
                pins:AddWorldMapIconWorld(Questie, far, 0, 0.25, 0.5)
                assert.is_true(IsPlaced(far))
                map.mapId = 1
                pins.worldmapProvider:RefreshAllData()
                assert.is_false(IsPlaced(icon))
            end)

            it("clips both direct and projected Azeroth icons without bypassing the world flag", function()
                local hbd = QuestieLoader:ImportModule("HBD")
                hbd.GetAzerothWorldMapCoordinatesFromWorld = function(_, _, _, _, allowOutOfBounds)
                    if allowOutOfBounds then return 0.5, 1.25 end
                end
                map.mapId = 947
                local direct = CreateMapIcon()
                direct.UiMapID, direct.x, direct.y = 947, 0, 50
                api.SetWorldMapViewport(947, 0.25, 0, 1, 1.25)
                pins:AddWorldMapIconMap(Questie, direct, 947, 0, 0.5)
                local projected = addIcon(1, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_WORLD)
                local hidden = addIcon(1, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
                assert.is_false(IsPlaced(direct))
                assert.is_false(IsPlaced(hidden))
                assert.are.equal(-750, projected.offsetY)
                api.ClearWorldMapViewport(947)
                timers[1]()
                assert.are.equal(0, direct.offsetX)
                assert.is_false(IsPlaced(projected))
            end)

            it("ignores unknown maps and skips an identical request after the first refresh", function()
                assert.is_false(api.SetWorldMapZoneTransform(99, 1, 0, 0, 1, 1))
                assert.is_false(api.SetWorldMapZoneTransform(1, 99, 0, 0, 1, 1))
                assert.are.equal(0, #timers)
                assert.is_true(api.SetWorldMapZoneTransform(2, 1, 0, 0, 1, 1))
                timers[1]()
                assert.is_true(api.SetWorldMapZoneTransform(2, 1, 0, 0, 1, 1))
                assert.are.equal(1, #timers)
            end)

            it("restores the original placement after a partial transform on another map", function()
                local icon = addIcon(1, 0.25, 0.5)
                pins.worldmapProvider:RefreshAllData()
                map.mapId = 2
                api.SetWorldMapZoneTransform(1, 2, 0.5, 0, 1, 1)
                timers[1]()
                assert.are.equal(750, icon.offsetX)

                map.mapId = 1
                pins.worldmapProvider:RefreshAllData()
                assert.are.equal(250, icon.offsetX)
            end)

            it("applies a viewport change skipped while the player was on another map", function()
                local icon = addIcon(1, 0.25, 0.5)
                pins.worldmapProvider:RefreshAllData()
                api.SetWorldMapViewport(1, 0.5, 0, 1, 1)
                map.mapId = 2
                timers[1]()
                map.mapId = 1
                pins.worldmapProvider:RefreshAllData()
                assert.is_false(IsPlaced(icon))

                map.mapId = 2
                api.ClearWorldMapViewport(1)
                map.mapId = 1
                pins.worldmapProvider:RefreshAllData()
                assert.is_true(IsPlaced(icon))
            end)

            it("batches zones and uses the latest rectangle for each without moving unrelated icons", function()
                local hbd = QuestieLoader:ImportModule("HBD")
                hbd.mapData[1].mapType = Enum.UIMapType.Zone
                hbd.mapData[3] = {}
                hbd.GetWorldCoordinatesFromZone = function(_, x, y) return 1 - x, 1 - y, 0 end
                local a = addIcon(2, 0.25, 0.5)
                local b = addIcon(2, 0.5, 0.25)
                local other = addIcon(3, 0.5, 0.5)
                local world = CreateMapIcon()
                pins:AddWorldMapIconWorld(Questie, world, 0, 0.1, 0.2)
                local layer = a.parent
                api.SetWorldMapZoneTransform(2, 1, 0, 0, 0.1, 0.1)
                api.SetWorldMapZoneTransform(2, 1, 0.25, 0.125, 0.5, 0.25)
                api.SetWorldMapZoneTransform(1, 1, 0, 0, 1, 1)
                assert.are.equal(1, #timers)
                timers[1]()

                assert.are.same({375, -150, 500, -112.5}, {a.offsetX, a.offsetY, b.offsetX, b.offsetY})
                assert.are.equal(2, a.placements)
                assert.are.equal(layer, a.parent)
                assert.are.equal(1, other.placements)
                assert.are.equal(1, world.placements)
                assert.is_true(api.ClearWorldMapZoneTransform(2, 1))
                timers[2]()
                assert.are.same({750, -300}, {a.offsetX, a.offsetY})
                assert.is_false(api.ClearWorldMapZoneTransform(2, 1))
            end)

            it("projects new icons only on the chosen map and respects clipping and show flags", function()
                api.SetWorldMapZoneTransform(1, 2, -0.5, 0, 2, 2)
                assert.are.equal(0, #timers)
                local edge = addIcon(1, 0.25, 0.5)
                local outside = addIcon(1, 0.1, 0.5)
                local current = addIcon(1, 0.25, 0.25, HBD_PINS_WORLDMAP_SHOW_CURRENT)
                assert.are.equal(250, edge.offsetX)
                map.mapId = 2
                pins.worldmapProvider:RefreshAllData()
                assert.are.same({0, -600}, {edge.offsetX, edge.offsetY})
                assert.is_false(IsPlaced(outside))
                assert.is_false(IsPlaced(current))

                local late = addIcon(1, 0.5, 0.25)
                assert.are.same({500, -300}, {late.offsetX, late.offsetY})
                api.ClearWorldMapZoneTransform(1, 2)
                timers[1]()
                assert.are.equal(edge.parent, outside.parent)
                assert.are.equal(100, outside.offsetX)
            end)

            it("keeps world-map filtering and ignores queued changes after switching maps", function()
                map.mapId = 947
                api.SetWorldMapZoneTransform(1, 947, 0, 0, 0.5, 0.5)
                local shown = addIcon(1, 0.5, 0.5, HBD_PINS_WORLDMAP_SHOW_WORLD)
                local hidden = addIcon(1, 0.5, 0.5, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
                assert.are.equal(250, shown.offsetX)
                assert.is_false(IsPlaced(hidden))
                map.mapId = 1
                pins.worldmapProvider:RefreshAllData()
                timers[1]()
                assert.are.equal(500, shown.offsetX)
                assert.are.equal(shown.parent, hidden.parent)
            end)

            it("respects the player's continent setting even when the transform would put an icon in bounds", function()
                QuestieLoader:ImportModule("HBD").mapData[1].mapType = Enum.UIMapType.Continent
                local original = Questie.db.profile.hideIconsOnContinents
                Questie.db.profile.hideIconsOnContinents = true
                api.SetWorldMapZoneTransform(2, 1, 0, 0, 1, 1)
                local icon = addIcon(2, 0.25, 0.5, HBD_PINS_WORLDMAP_SHOW_WORLD)
                timers[1]()
                Questie.db.profile.hideIconsOnContinents = original
                assert.is_false(IsPlaced(icon))
            end)
        end)

        it("projects a neighbouring zone even when its source map has no metadata", function()
            QuestieLoader:ImportModule("HBD").mapData[2] = nil
            local neighbour, currentOnly = CreateMapIcon(), CreateMapIcon()

            pins:AddWorldMapIconMap(Questie, neighbour, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)
            pins:AddWorldMapIconMap(Questie, currentOnly, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)

            assert.are.equal(300, neighbour.offsetX)
            assert.is_false(IsPlaced(currentOnly))
        end)

        it("applies the continent flag to world coordinates while keeping mapped spawns in bounds", function()
            local hbd = QuestieLoader:ImportModule("HBD")
            hbd.mapData[1].mapType = Enum.UIMapType.Continent
            local zoneOnly, continent, mapped = CreateMapIcon(), CreateMapIcon(), CreateMapIcon()

            pins:AddWorldMapIconWorld(Questie, zoneOnly, 0, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)
            pins:AddWorldMapIconWorld(Questie, continent, 0, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
            pins:AddWorldMapIconMap(Questie, mapped, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)

            assert.is_false(IsPlaced(zoneOnly))
            assert.are.equal(300, continent.offsetX)
            assert.are.equal(300, mapped.offsetX)
        end)

        it("uses direct Azeroth coordinates and only projects other icons with the world flag", function()
            local hbd = QuestieLoader:ImportModule("HBD")
            hbd.GetAzerothWorldMapCoordinatesFromWorld = spy.new(function() return 0.7, 0.4 end)
            map.mapId = 947
            local direct, projected, continent = CreateMapIcon(), CreateMapIcon(), CreateMapIcon()
            direct.UiMapID, direct.x, direct.y = 947, 0, 50

            pins:AddWorldMapIconMap(Questie, direct, 947, 0, 0.5)
            pins:AddWorldMapIconMap(Questie, projected, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_WORLD)
            pins:AddWorldMapIconMap(Questie, continent, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_CONTINENT)

            assert.are.same({0, -300}, {direct.offsetX, direct.offsetY})
            assert.are.equal(700, projected.offsetX)
            assert.is_false(IsPlaced(continent))
            assert.spy(hbd.GetAzerothWorldMapCoordinatesFromWorld).was.called(1)
        end)

        it("hides both continent and Azeroth views while leaving the source zone visible", function()
            local hbd = QuestieLoader:ImportModule("HBD")
            hbd.mapData[2].mapType = Enum.UIMapType.Continent
            local icon = CreateMapIcon()
            local original = Questie.db.profile.hideIconsOnContinents
            Questie.db.profile.hideIconsOnContinents = true
            pins:AddWorldMapIconMap(Questie, icon, 1, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_WORLD)
            local placed = {}
            for _, id in ipairs({1, 2, 947, 1}) do
                map.mapId = id
                pins.worldmapProvider:RefreshAllData()
                placed[#placed + 1] = IsPlaced(icon)
            end
            Questie.db.profile.hideIconsOnContinents = original

            assert.are.same({true, false, false, true}, placed)
        end)

        it("rechecks retained icons when the continent setting changes on the same map", function()
            QuestieLoader:ImportModule("HBD").mapData[2].mapType = Enum.UIMapType.Continent
            map.mapId = 2
            local original = Questie.db.profile.hideIconsOnContinents
            local icon = CreateMapIcon()
            Questie.db.profile.hideIconsOnContinents = false
            pins.worldmapProvider:RefreshAllData()
            pins:AddWorldMapIconMap(Questie, icon, 1, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_WORLD)
            local visible = {IsPlaced(icon)}
            for _, hide in ipairs({true, false}) do
                Questie.db.profile.hideIconsOnContinents = hide
                pins.worldmapProvider:RefreshAllData()
                visible[#visible + 1] = IsPlaced(icon)
            end
            Questie.db.profile.hideIconsOnContinents = original

            assert.are.same({true, false, true}, visible)
        end)

        it("can refresh the empty provider before Questie initializes its database", function()
            local db = Questie.db
            Questie.db = nil
            local ok, err = pcall(pins.worldmapProvider.RefreshAllData, pins.worldmapProvider)
            Questie.db = db
            assert.is_true(ok, err)
        end)

        it("skips projection after single and bulk removals until the map changes or a refresh is forced", function()
            local owner, removed, survivor, added = {}, CreateMapIcon(), CreateMapIcon(), CreateMapIcon()
            local provider = pins.worldmapProvider
            provider:RefreshAllData()
            pins:AddWorldMapIconMap(owner, removed, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, survivor, 1, 0.3, 0.4)
            local project = spy.on(QuestieLoader:ImportModule("HBD"), "GetZoneCoordinatesFromWorldInstance")

            pins:RemoveWorldMapIcon(owner, removed)
            provider:RefreshAllData()
            assert.spy(project).was.not_called()
            pins:AddWorldMapIconMap(owner, added, 1, 0.5, 0.6)
            pins:RemoveAllWorldMapIcons(owner)
            provider:RefreshAllData()
            assert.spy(project).was.called(1)
            assert.is_false(IsPlaced(removed))
            assert.is_false(IsPlaced(added))
            assert.is_true(IsPlaced(survivor))

            map.mapId = 2
            provider:RefreshAllData()
            provider.forceUpdate = true
            provider:RefreshAllData()
            assert.spy(project).was.called(3)
        end)

        it("keeps the layer and the other owner's icon through bulk removal and a forced refresh", function()
            local a, b = CreateMapIcon(), CreateMapIcon()
            local owner = {}
            pins:AddWorldMapIconMap(owner, a, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.4)
            local layer = b.parent

            pins:RemoveAllWorldMapIcons(owner)
            pins.worldmapProvider.forceUpdate = true
            pins.worldmapProvider:RefreshAllData()

            assert.is_false(IsPlaced(a))
            assert.are.equal(layer, b.parent)
            assert.is_true(IsPlaced(b))
            assert.is_true(map.activePins[layer])
        end)

        it("keeps shared icons attached, drops departures and projects arrivals on a map switch", function()
            local shared, leaving, arriving = CreateMapIcon(), CreateMapIcon(), CreateMapIcon()
            pins.worldmapProvider:RefreshAllData()
            pins:AddWorldMapIconMap(Questie, shared, 1, 0.3, 0.5)
            pins:AddWorldMapIconMap(Questie, leaving, 1, 0.2, 0.4, HBD_PINS_WORLDMAP_SHOW_CURRENT)
            pins:AddWorldMapIconMap(Questie, arriving, 2, 0.1, 0.3, HBD_PINS_WORLDMAP_SHOW_CURRENT)
            local layer = shared.parent
            local reparent = spy.on(shared, "SetParent")
            local hide = spy.on(shared, "Hide")
            local clear = spy.on(shared, "ClearAllPoints")
            local scale = spy.on(shared, "SetScale")
            map.mapId = 2
            QuestieLoader:ImportModule("HBD").GetZoneCoordinatesFromWorldInstance = function(_, x, y)
                return x / 2, y / 2
            end
            pins.worldmapProvider:RefreshAllData()

            assert.spy(reparent).was.not_called()
            assert.spy(hide).was.not_called()
            assert.spy(clear).was.not_called()
            assert.spy(scale).was.not_called()
            assert.are.equal(150, shared.offsetX)
            assert.are.equal(layer, arriving.parent)
            assert.is_false(IsPlaced(leaving))
            pins.worldmapProvider.forceUpdate = true
            pins.worldmapProvider:RefreshAllData()
            assert.are.equal(2, shared.placements)
        end)

        it("positions children independently and reuses an unchanged layout on reopen", function()
            local a, b = CreateMapIcon(), CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, a, 1, 0.3, 0.5)
            pins:AddWorldMapIconMap(Questie, b, 1, 0, 1)
            assert.are.equal(a.parent, b.parent)
            assert.are.equal(map, a.parent.canvas)
            assert.are.same({300, -300, 0, -600}, {a.offsetX, a.offsetY, b.offsetX, b.offsetY})
            a.parent:ApplyCurrentScale()
            assert.are.equal(1, a.placements)
            assert.are.equal(1, b.placements)
        end)

        it("updates zoom, canvas size and global pin scale, including icons placed after zoom", function()
            local a, b = CreateMapIcon(), CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, a, 1, 0.3, 0.5)
            local clear = spy.on(a, "ClearAllPoints")
            local scale = spy.on(a, "SetScale")
            map.scale, map.zoom = 2, 0.5
            a.parent:ApplyCurrentScale()
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.5)
            assert.are.equal(0.55, a.scale)
            assert.are.equal(a.scale, b.scale)
            assert.are.equal(a.offsetX, b.offsetX)
            map.width = 800
            a.parent:OnCanvasSizeChanged()
            assert.near(240, a.offsetX * a.scale, 0.001)
            assert.spy(scale).was.called(1)
            map.globalScale = 1.5
            a.parent:ApplyCurrentScale()
            assert.near(0.825, b.scale, 0.001)
            assert.near(-300, b.offsetY * b.scale, 0.001)
            assert.spy(scale).was.called(2)
            assert.spy(clear).was.not_called()
        end)

        it("clears other anchors on adoption and removes the map anchor before recycling", function()
            local icon = CreateMapIcon()
            local anchors = {TOPLEFT = true}
            function icon:ClearAllPoints() anchors = {} end
            function icon:SetPoint(point) anchors[point] = true end

            pins:AddWorldMapIconMap(Questie, icon, 1, 0, 0)
            assert.are.same({CENTER = true}, anchors)

            pins:RemoveWorldMapIcon(Questie, icon)
            assert.are.same({}, anchors)
        end)

        it("handles login before zoom levels exist and resets scale before minimap reuse", function()
            local icon = CreateMapIcon()
            map.ScrollContainer.zoomLevels = nil
            pins:AddWorldMapIconMap(Questie, icon, 1, 0.3, 0.5)
            local layer = icon.parent
            map.ScrollContainer.zoomLevels, map.scale = {}, 2
            layer:ApplyCurrentScale()
            assert.are.equal(0.5, icon.scale)
            pins:RemoveWorldMapIcon(Questie, icon)
            assert.are.equal(1, icon.scale)
            assert.is_false(IsPlaced(icon))
            pins:AddWorldMapIconMap(Questie, icon, 1, 0.7, 0.5)
            assert.are.equal(layer, icon.parent)
            assert.near(700, icon.offsetX * icon.scale, 0.001)
        end)

        it("releases only the removed icon without scanning the map", function()
            local a, b = CreateMapIcon(), CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, a, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.4)
            local layer = a.parent

            pins:RemoveWorldMapIcon(Questie, a)

            assert.is_false(IsPlaced(a))
            assert.are.equal(layer, b.parent)
            assert.is_true(map.activePins[layer])
            assert.are.equal(0, map.enumerateCount)
        end)

        it("rebuilds released placements on the same map without restoring removed icons", function()
            local a, b = CreateMapIcon(), CreateMapIcon()
            pins.worldmapProvider:RefreshAllData()
            pins:AddWorldMapIconMap(Questie, a, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.4)
            pins:RemoveWorldMapIcon(Questie, a)
            pins.worldmapProvider:RefreshAllData()
            map:RemovePin(b.parent)
            assert.is_false(IsPlaced(b))

            pins.worldmapProvider:RefreshAllData()

            assert.is_false(IsPlaced(a))
            assert.is_true(map.activePins[b.parent])
            assert.is_true(IsPlaced(b))
        end)

        it("drops the old placement when an icon is registered again for another zone", function()
            local icon = CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, icon, 1, 0.1, 0.2)
            local layer = icon.parent
            pins:AddWorldMapIconMap(Questie, icon, 2, 0.3, 0.4, HBD_PINS_WORLDMAP_SHOW_CURRENT)

            assert.is_false(IsPlaced(icon))
            assert.is_true(map.activePins[layer])
        end)

        describe("custom world map canvas", function()
            local api, oldReady

            local function CreateCustomCanvas(width, height, scale)
                return {
                    width = width or 800,
                    height = height or 400,
                    scale = scale or 2,
                    IsObjectType = function(_, objectType) return objectType == "Frame" end,
                    GetSize = function(self) return self.width, self.height end,
                    GetScale = function(self) return self.scale end,
                }
            end

            before_each(function()
                dofile("Public/WorldMapIcons.lua")
                api = Questie.API
                oldReady = api.isReady
                api.isReady = true
            end)

            after_each(function()
                api.isReady = oldReady
            end)

            it("reparents the layer and lays out icons using custom size, scale and clamped zoom", function()
                local icon = CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, icon, 1, 0.25, 0.5)
                local layer = icon.parent
                local customCanvas = CreateCustomCanvas(800, 400, 2)

                -- Nil canvasScale falls back to customCanvas:GetScale(); nil zoomPercent defaults to 0.
                assert.is_true(api.SetWorldMapCanvas(customCanvas))
                assert.are.equal(customCanvas, layer.parent)
                assert.are.equal(customCanvas, layer.canvas)
                assert.near(0.5, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)
                assert.near(-200, icon.offsetY * icon.scale, 0.001)

                -- Explicit canvasScale and zoomPercent override customCanvas:GetScale().
                assert.is_true(api.SetWorldMapCanvas(customCanvas, 4, 0.5))
                assert.near(0.275, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)
                assert.near(-200, icon.offsetY * icon.scale, 0.001)

                -- Out-of-range zoomPercent values are clamped to [0, 1].
                assert.is_true(api.SetWorldMapCanvas(customCanvas, 2, 5))
                assert.near(0.6, icon.scale, 0.001)
                assert.is_true(api.SetWorldMapCanvas(customCanvas, 2, -2))
                assert.near(0.5, icon.scale, 0.001)
            end)

            it("ignores Blizzard scale and canvas size callbacks while a custom canvas is active", function()
                local icon = CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, icon, 1, 0.25, 0.5)
                local layer = icon.parent
                local customCanvas = CreateCustomCanvas(800, 400, 2)

                assert.is_true(api.SetWorldMapCanvas(customCanvas, 2, 0.5))
                local placements = icon.placements
                assert.near(0.55, icon.scale, 0.001)

                map.width, map.height, map.scale, map.zoom = 1200, 900, 3, 1
                layer:ApplyCurrentScale()
                layer:OnCanvasSizeChanged()

                assert.are.equal(placements, icon.placements)
                assert.near(0.55, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)
                assert.near(-200, icon.offsetY * icon.scale, 0.001)
            end)

            it("updates scale and positions via SetWorldMapCanvasScale without rescanning or reacquiring pins", function()
                local icon = CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, icon, 1, 0.25, 0.5)
                local customCanvas = CreateCustomCanvas(800, 400, 1)

                assert.is_false(api.SetWorldMapCanvasScale(2, 0.5))

                assert.is_true(api.SetWorldMapCanvas(customCanvas, 1, 0))
                local acquire = spy.on(map, "AcquirePin")
                local project = spy.on(QuestieLoader:ImportModule("HBD"), "GetZoneCoordinatesFromWorldInstance")
                local placements = icon.placements

                -- Unchanged scale, zoom and size skip layout work.
                assert.is_true(api.SetWorldMapCanvasScale(1, 0))
                assert.are.equal(placements, icon.placements)

                -- Updating scale and zoom repositions without reacquiring or projecting.
                assert.is_true(api.SetWorldMapCanvasScale(2, 0.5))
                assert.are.equal(placements + 1, icon.placements)
                assert.near(0.55, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)

                -- Resizing the custom canvas is picked up even when scale and zoom are unchanged.
                customCanvas.width = 600
                assert.is_true(api.SetWorldMapCanvasScale(2, 0.5))
                assert.are.equal(placements + 2, icon.placements)
                assert.near(150, icon.offsetX * icon.scale, 0.001)

                assert.spy(acquire).was.not_called()
                assert.spy(project).was.not_called()
            end)

            it("restores the default canvas and Blizzard layout on ClearWorldMapCanvas", function()
                local icon = CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, icon, 1, 0.25, 0.5)
                local layer = icon.parent
                local customCanvas = CreateCustomCanvas(800, 400, 2)

                assert.is_false(api.ClearWorldMapCanvas())

                assert.is_true(api.SetWorldMapCanvas(customCanvas, 2, 0))
                assert.are.equal(customCanvas, layer.parent)
                assert.near(0.5, icon.scale, 0.001)

                assert.is_true(api.ClearWorldMapCanvas())
                assert.are.equal(map:GetCanvas(), layer.parent)
                assert.are.equal(map:GetCanvas(), layer.canvas)
                assert.near(1, icon.scale, 0.001)
                assert.near(250, icon.offsetX, 0.001)
                assert.near(-300, icon.offsetY, 0.001)

                assert.is_false(api.ClearWorldMapCanvas())
            end)

            it("attaches directly to a custom canvas set before acquisition and restores default on re-acquire", function()
                local customCanvas = CreateCustomCanvas(800, 400, 2)
                assert.is_true(api.SetWorldMapCanvas(customCanvas, 2, 0.5))

                local icon = CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, icon, 1, 0.25, 0.5)
                local layer = icon.parent

                assert.are.equal(customCanvas, layer.parent)
                assert.are.equal(customCanvas, layer.canvas)
                assert.near(0.55, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)

                map:RemovePin(layer)
                assert.is_false(IsPlaced(icon))
                assert.is_true(api.ClearWorldMapCanvas())

                pins.worldmapProvider:RefreshAllData()
                assert.is_true(IsPlaced(icon))
                assert.are.equal(map:GetCanvas(), icon.parent.parent)
                assert.are.equal(map:GetCanvas(), icon.parent.canvas)
                assert.near(1, icon.scale, 0.001)
                assert.near(250, icon.offsetX, 0.001)
                assert.near(-300, icon.offsetY, 0.001)
            end)

            it("leaves minimap pins unaffected by SetWorldMapCanvas and ClearWorldMapCanvas", function()
                local minimapIcon = CreateMapIcon()
                local worldIcon = CreateMapIcon()
                pins:AddMinimapIconWorld(Questie, minimapIcon, 0, 10, 20)
                pins:AddWorldMapIconMap(Questie, worldIcon, 1, 0.25, 0.5)

                local reparent = spy.on(minimapIcon, "SetParent")
                local scale = spy.on(minimapIcon, "SetScale")
                local move = spy.on(minimapIcon, "SetPoint")
                local hide = spy.on(minimapIcon, "Hide")
                local customCanvas = CreateCustomCanvas(800, 400, 2)

                assert.is_true(api.SetWorldMapCanvas(customCanvas, 2, 0.5))
                assert.is_true(api.SetWorldMapCanvasScale(3, 1))
                assert.is_true(api.ClearWorldMapCanvas())

                assert.are.equal(pins.Minimap, minimapIcon.parent)
                assert.spy(reparent).was.not_called()
                assert.spy(scale).was.not_called()
                assert.spy(move).was.not_called()
                assert.spy(hide).was.not_called()
            end)

            it("preserves the previous custom canvas state when layer:SetParent fails", function()
                local icon = CreateMapIcon()
                pins:AddWorldMapIconMap(Questie, icon, 1, 0.25, 0.5)
                local layer = icon.parent
                local firstCanvas = CreateCustomCanvas(800, 400, 2)
                local secondCanvas = CreateCustomCanvas(1200, 600, 4)

                assert.is_true(api.SetWorldMapCanvas(firstCanvas, 2, 0.5))
                assert.are.equal(firstCanvas, layer.parent)
                assert.near(0.55, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)

                local origSetParent = layer.SetParent
                layer.SetParent = function(self, parent)
                    if parent == secondCanvas then
                        error("invalid parent")
                    end
                    return origSetParent(self, parent)
                end

                assert.has_error(function()
                    api.SetWorldMapCanvas(secondCanvas, 4, 1)
                end)

                assert.are.equal(firstCanvas, layer.parent)
                assert.are.equal(firstCanvas, layer.canvas)
                assert.near(0.55, icon.scale, 0.001)
                assert.near(200, icon.offsetX * icon.scale, 0.001)

                -- Subsequent layout and SetWorldMapCanvasScale still operate on firstCanvas.
                firstCanvas.width = 600
                layer:ApplyCurrentScale()
                assert.near(0.55, icon.scale, 0.001)
                assert.near(150, icon.offsetX * icon.scale, 0.001)

                assert.is_true(api.SetWorldMapCanvasScale(nil, 0))
                assert.near(0.5, icon.scale, 0.001)
                assert.near(150, icon.offsetX * icon.scale, 0.001)
            end)
        end)
    end)
end)
