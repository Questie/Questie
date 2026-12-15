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
            map.scale, map.zoom = 2, 0.5
            a.parent:ApplyCurrentScale()
            pins:AddWorldMapIconMap(Questie, b, 1, 0.3, 0.5)
            assert.are.equal(0.55, a.scale)
            assert.are.equal(a.scale, b.scale)
            assert.are.equal(a.offsetX, b.offsetX)
            map.width = 800
            a.parent:OnCanvasSizeChanged()
            assert.near(240, a.offsetX * a.scale, 0.001)
            map.globalScale = 1.5
            a.parent:ApplyCurrentScale()
            assert.near(0.825, b.scale, 0.001)
            assert.near(-300, b.offsetY * b.scale, 0.001)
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
