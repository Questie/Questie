dofile("setupTests.lua")

describe("HereBeDragons-Pins world-map icon removal", function()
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
        function map:AcquirePin(_, icon, x, y, frameLevelType)
            local pin = setmetatable({
                UseFrameLevelType = function() end,
                SetPosition = function() end,
                SetScalingLimits = function() end,
                SetAllPoints = function(self, canvas) self.canvas = canvas end,
                GetMap = function() return map end,
            }, {__index = pins.worldmapProviderPin})
            pin:OnLoad()
            pin:OnAcquired(icon, x, y, frameLevelType)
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
        loadfile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")("OtherAddon")

        assert.are.equal("HereBeDragonsPins-OtherAddon-WorldMapPin", pins.worldmapPinTemplate)
        assert.are.equal(pins.worldmapPinsPool, WorldMapFrame.pinPools["HereBeDragonsPins-OtherAddon-WorldMapPin"])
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

        it("keeps a separate, repositionable pin per icon when OpenMap is enabled at login", function()
            _G.C_AddOns = {GetAddOnEnableState = function(name) return name == "OpenMap" and 2 or 0 end}
            dofile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")
            local a, b = CreateMapIcon(), CreateMapIcon()
            pins:AddWorldMapIconMap(Questie, a, 1, 0.1, 0.2)
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.4)
            assert.are.equal(a, a.parent.icon)
            assert.are.equal(b, b.parent.icon)
            assert.are_not.equal(a.parent, b.parent)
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

        it("projects neighbouring zones without walking the source map's parents", function()
            local hbd = QuestieLoader:ImportModule("HBD")
            local parentLookup = spy.new(function() return nil end)
            hbd.mapData[2] = setmetatable({}, {__index = function(_, key) return parentLookup(key) end})
            local neighbour, currentOnly = CreateMapIcon(), CreateMapIcon()

            pins:AddWorldMapIconMap(Questie, neighbour, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)
            pins:AddWorldMapIconMap(Questie, currentOnly, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_CURRENT)

            assert.are.equal(300, neighbour.offsetX)
            assert.is_nil(pins.worldmapIconPins[currentOnly])
            assert.spy(parentLookup).was.not_called_with("parent")
        end)

        it("applies the continent flag to world coordinates while keeping mapped spawns in bounds", function()
            local hbd = QuestieLoader:ImportModule("HBD")
            hbd.mapData[1].mapType = Enum.UIMapType.Continent
            local zoneOnly, continent, mapped = CreateMapIcon(), CreateMapIcon(), CreateMapIcon()

            pins:AddWorldMapIconWorld(Questie, zoneOnly, 0, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)
            pins:AddWorldMapIconWorld(Questie, continent, 0, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_CONTINENT)
            pins:AddWorldMapIconMap(Questie, mapped, 2, 0.3, 0.5, HBD_PINS_WORLDMAP_SHOW_PARENT)

            assert.is_nil(pins.worldmapIconPins[zoneOnly])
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
            assert.is_nil(pins.worldmapIconPins[continent])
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
                placed[#placed + 1] = pins.worldmapIconPins[icon] ~= nil
            end
            Questie.db.profile.hideIconsOnContinents = original

            assert.are.same({true, false, false, true}, placed)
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

            assert.is_nil(pins.worldmapIconPins[a])
            assert.are.equal(layer, b.parent)
            assert.are.equal(layer, pins.worldmapIconPins[b])
            assert.is_true(map.activePins[layer])
        end)

        it("clears native pins acquired directly through the template when there is no shared layer", function()
            local icon = CreateMapIcon()
            local native = map:AcquirePin(pins.worldmapPinTemplate, icon, 0.1, 0.2)

            map.mapId = 2
            pins.worldmapProvider:RefreshAllData()

            assert.is_nil(map.activePins[native])
            assert.is_nil(pins.worldmapIconPins[icon])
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
            assert.is_nil(pins.worldmapIconPins[leaving])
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
            assert.is_nil(pins.worldmapIconPins[icon])
            pins:AddWorldMapIconMap(Questie, icon, 1, 0.7, 0.5)
            assert.are.equal(layer, icon.parent)
            assert.near(700, icon.offsetX * icon.scale, 0.001)
        end)
    end)

    it("should remove only the pin of the given icon without scanning all pins", function()
        local ref = {}
        local removedIcon = CreateIcon()
        local keptIcon = CreateIcon()
        pins.worldmapPinRegistry[ref] = {[removedIcon] = true, [keptIcon] = true}
        local removedPin = map:AcquirePin(pins.worldmapPinTemplate, removedIcon, 0.1, 0.1)
        local keptPin = map:AcquirePin(pins.worldmapPinTemplate, keptIcon, 0.2, 0.2)

        pins:RemoveWorldMapIcon(ref, removedIcon)

        assert.is_nil(map.activePins[removedPin])
        assert.is_true(map.activePins[keptPin])
        assert.are.equal(keptIcon, keptPin.icon)
        assert.are.equal(0, map.enumerateCount)
    end)

    it("should not remove a reused pin when its former icon is removed", function()
        local ref = {}
        local oldIcon = CreateIcon()
        local newIcon = CreateIcon()
        pins.worldmapPinRegistry[ref] = {[oldIcon] = true, [newIcon] = true}
        local pin = map:AcquirePin(pins.worldmapPinTemplate, oldIcon, 0.1, 0.1)
        map:RemovePin(pin)
        map.activePins[pin] = true
        pin:OnAcquired(newIcon, 0.2, 0.2)

        pins:RemoveWorldMapIcon(ref, oldIcon)

        assert.is_true(map.activePins[pin])
        assert.are.equal(newIcon, pin.icon)
    end)

    it("should release the previous pin when an icon is handled again", function()
        local icon = CreateIcon()
        local oldPin = map:AcquirePin(pins.worldmapPinTemplate, icon, 0.1, 0.1)
        map.GetMapID = function() return nil end
        pins.worldmapProvider.GetMap = function() return map end

        pins.worldmapProvider:HandlePin(icon, {})

        assert.is_nil(map.activePins[oldPin])
    end)
end)
