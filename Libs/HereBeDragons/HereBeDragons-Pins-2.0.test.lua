dofile("setupTests.lua")

describe("HereBeDragons-Pins world map", function()
    local globalNames = {"CreateFrame", "CreateFromMixins", "MapCanvasDataProviderMixin", "MapCanvasPinMixin",
        "CreateUnsecuredRegionPoolInstance", "CreateFramePool", "Minimap", "GetCVar", "WorldMapFrame", "C_Minimap",
        "WOW_PROJECT_ID", "C_AddOns"}
    local savedGlobals
    local pins
    local map

    local function CreateIcon()
        return {
            SetParent = function() end,
            ClearAllPoints = function() end,
            SetPoint = function() end,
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
        _G.C_AddOns = {GetAddOnEnableState = function() return 0 end}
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
        local function CreateMapIcon()
            local icon = CreateIcon()
            function icon:SetParent(parent) self.parent = parent end
            function icon:SetScale(scale) self.scale = scale end
            function icon:SetPoint(_, _, _, x, y)
                self.offsetX, self.offsetY = x, y
                self.placements = (self.placements or 0) + 1
            end
            return icon
        end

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
            function map:RemoveAllPinsByTemplate()
                for pin in pairs(self.activePins) do
                    self:RemovePin(pin)
                end
            end
            function map:GetCanvasZoomPercent()
                assert(self.ScrollContainer.zoomLevels)
                return self.zoom
            end
        end)

        it("uses one layer even when another map addon is enabled", function()
            _G.C_AddOns = {GetAddOnEnableState = function() return 2 end}
            dofile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")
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

        it("projects neighbouring zones without walking the source map's parents", function()
            local hbd = QuestieLoader:ImportModule("HBD")
            local parentLookup = spy.new(function() return nil end)
            hbd.mapData[2] = setmetatable({}, {__index = function(_, key) return parentLookup(key) end})
            local neighbour, currentOnly = CreateMapIcon(), CreateMapIcon()

            pins:AddWorldMapIconMap(Questie, neighbour, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)
            pins:AddWorldMapIconMap(Questie, currentOnly, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)

            assert.are.equal(300, neighbour.offsetX)
            assert.is_false(IsPlaced(currentOnly))
            assert.spy(parentLookup).was.not_called_with("parent")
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
    end)
end)
