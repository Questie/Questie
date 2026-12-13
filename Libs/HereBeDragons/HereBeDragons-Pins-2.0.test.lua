dofile("setupTests.lua")

describe("HereBeDragons-Pins world-map icon removal", function()
    local globalNames = {"CreateFrame", "CreateFromMixins", "MapCanvasDataProviderMixin", "MapCanvasPinMixin",
        "CreateUnsecuredRegionPoolInstance", "CreateFramePool", "Minimap", "GetCVar", "WorldMapFrame", "C_Minimap", "UIParent"}
    local savedGlobals
    local pins
    local map

    local function CreateIcon()
        local icon = {scale = 1}
        function icon:SetParent(parent) self.parent = parent end
        function icon:ClearAllPoints() self.point = nil end
        function icon:SetPoint(...) self.point = {...}; self.placements = (self.placements or 0) + 1 end
        function icon:SetScale(scale) self.scale = scale end
        function icon:Show() self.shown = true end
        function icon:Hide() self.shown = false end
        return icon
    end

    local function CountPins()
        local count = 0
        for _ in pairs(map.activePins) do
            count = count + 1
        end
        return count
    end

    before_each(function()
        savedGlobals = {}
        for _, name in ipairs(globalNames) do
            savedGlobals[name] = _G[name]
        end

        map = {
            activePins = {},
            enumerateCount = 0,
            canvasScale = 1,
            zoom = 0,
        }
        function map:AcquirePin(...)
            local pin = setmetatable({
                UseFrameLevelType = function() end,
                SetPosition = function() end,
                SetSize = function() end,
            }, {__index = pins.worldmapProviderPin})
            pin:OnAcquired(...)
            self.activePins[pin] = true
            return pin
        end
        function map:RemoveAllPinsByTemplate()
            for pin in pairs(self.activePins) do
                self.activePins[pin] = nil
                pin:OnReleased()
            end
        end
        function map:EnumeratePinsByTemplate()
            self.enumerateCount = self.enumerateCount + 1
            return pairs(self.activePins)
        end
        function map:GetMapID() return 1423 end
        function map:GetCanvas() return {GetSize = function() return 1000, 600 end} end
        function map:GetCanvasScale() return self.canvasScale end
        function map:GetCanvasZoomPercent() return self.zoom end
        function map:GetGlobalPinScale() return 1 end

        local HBD = QuestieLoader:ImportModule("HBD")
        HBD.mapData = {[1423] = {mapType = 3}}
        -- In these tests world coordinates are the zone coordinates times 1000
        HBD.GetZoneCoordinatesFromWorldInstance = function(_, x, y) return x / 1000, y / 1000 end
        _G.Questie.db = {profile = {hideIconsOnContinents = false}}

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
        _G.CreateUnsecuredRegionPoolInstance = nil
        _G.CreateFramePool = function() return {} end
        _G.C_Minimap = nil
        _G.Minimap = {GetZoom = function() return 0 end}
        _G.GetCVar = function() return "0" end
        _G.UIParent = {}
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

    local function AddIcon(ref, x, y)
        local icon = CreateIcon()
        pins.worldmapPinRegistry[ref] = pins.worldmapPinRegistry[ref] or {}
        pins.worldmapPinRegistry[ref][icon] = true
        local data = {instanceID = 0, x = x * 1000, y = y * 1000, uiMapID = 1423, worldMapShowFlag = 0}
        pins.worldmapPins[icon] = data
        pins.worldmapProvider:HandlePin(icon, data)
        return icon
    end

    it("should place all icons in a single pin", function()
        local ref = {}
        local first = AddIcon(ref, 0.25, 0.5)
        local second = AddIcon(ref, 0.75, 0.1)

        assert.are.equal(1, CountPins())
        local container = next(map.activePins)
        assert.are.equal(container, first.parent)
        assert.are.equal(container, second.parent)
        assert.is_true(first.shown)
        assert.are.same({"CENTER", container, "TOPLEFT", 250, -300}, first.point)
    end)

    it("should give icons the scale their own pins had and keep them in place when zooming", function()
        local icon = AddIcon({}, 0.25, 0.5)

        map.canvasScale, map.zoom = 2, 0.5
        pins.worldmapProvider:OnCanvasScaleChanged()

        -- (1 + 0.2 * zoom) / canvas scale, from the pins' SetScalingLimits(1, 1.0, 1.2)
        assert.are.equal(0.55, icon.scale)
        assert.are.same({"CENTER", next(map.activePins), "TOPLEFT", 250 / 0.55, -300 / 0.55}, icon.point)
    end)

    it("should not place the icons again when the map opens at the same zoom", function()
        local icon = AddIcon({}, 0.25, 0.5)
        local placements = icon.placements

        pins.worldmapProvider:OnCanvasScaleChanged()
        pins.worldmapProvider:OnCanvasSizeChanged()

        assert.are.equal(placements, icon.placements)
    end)

    it("should remove only the given icon without scanning pins", function()
        local ref = {}
        local removedIcon = AddIcon(ref, 0.1, 0.1)
        local keptIcon = AddIcon(ref, 0.2, 0.2)

        pins:RemoveWorldMapIcon(ref, removedIcon)

        assert.is_false(removedIcon.shown)
        assert.are.equal(1, removedIcon.scale)
        assert.are.equal(UIParent, removedIcon.parent)
        assert.is_true(keptIcon.shown)
        assert.are.equal(1, CountPins())
        assert.are.equal(0, map.enumerateCount)
        local placed = {}
        for icon in pins:EnumerateWorldMapIcons() do
            placed[icon] = true
        end
        assert.are.same({[keptIcon] = true}, placed)
    end)

    it("should release the previous placement when an icon is handled again", function()
        local icon = AddIcon({}, 0.1, 0.1)
        map.GetMapID = function() return nil end

        pins.worldmapProvider:HandlePin(icon, {})

        assert.is_false(icon.shown)
        assert.is_nil(next(pins.worldmapIconPins))
    end)
end)
