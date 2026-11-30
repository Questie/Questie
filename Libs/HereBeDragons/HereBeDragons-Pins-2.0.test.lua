dofile("setupTests.lua")

describe("HereBeDragons-Pins world-map icon removal", function()
    local globalNames = {"CreateFrame", "CreateFromMixins", "MapCanvasDataProviderMixin", "MapCanvasPinMixin",
        "CreateUnsecuredRegionPoolInstance", "CreateFramePool", "Minimap", "GetCVar", "WorldMapFrame", "C_Minimap"}
    local savedGlobals
    local pins
    local map

    local function CreateIcon()
        return {
            SetParent = function() end,
            ClearAllPoints = function() end,
            SetPoint = function(self, ...) self.point = {...} end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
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
            acquireCount = 0,
            removeAllCount = 0,
            mapId = 1,
        }
        function map:GetMapID() return self.mapId end
        function map:AcquirePin(_, icon, x, y, frameLevelType)
            self.acquireCount = self.acquireCount + 1
            local pin = setmetatable({
                UseFrameLevelType = function() end,
                SetPosition = function() end,
            }, {__index = pins.worldmapProviderPin})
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
        function map:RemoveAllPinsByTemplate()
            self.removeAllCount = self.removeAllCount + 1
            for pin in pairs(self.activePins) do
                self:RemovePin(pin)
            end
        end

        local frame = {scripts = {}, UnregisterAllEvents = function() end, RegisterEvent = function() end}
        function frame:SetScript(name, callback) self.scripts[name] = callback end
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
        _G.Minimap = {
            GetZoom = function() return 0 end,
            IsVisible = function() return true end,
            GetScale = function() return 1 end,
            GetWidth = function() return 140 end,
            GetHeight = function() return 140 end,
        }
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

    it("should limit routine minimap position requests to 20 per second", function()
        local hbd = QuestieLoader:ImportModule("HBD")
        hbd.GetPlayerWorldPosition = spy.new(function() return nil end)
        hbd.GetPlayerZone = function() return nil end

        for _ = 1, 100 do
            pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.01)
        end

        assert.spy(hbd.GetPlayerWorldPosition).was.called(20)
    end)

    it("should bypass the polling limit when a new minimap pin needs drawing", function()
        local hbd = QuestieLoader:ImportModule("HBD")
        hbd.GetPlayerWorldPosition = spy.new(function() return nil end)
        hbd.GetPlayerZone = function() return nil end
        pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.01)
        assert.spy(hbd.GetPlayerWorldPosition).was.not_called()

        pins:AddMinimapIconWorld({}, CreateIcon(), 0, 100, 100)
        pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.01)

        assert.spy(hbd.GetPlayerWorldPosition).was.called(1)
    end)

    it("should reposition an active minimap pin within one polling interval when the player moves", function()
        local playerX = 0
        local hbd = QuestieLoader:ImportModule("HBD")
        hbd.GetPlayerWorldPosition = function() return playerX, 0, 0 end
        hbd.GetPlayerZone = function() return 1 end
        local icon = CreateIcon()
        pins:AddMinimapIconWorld({}, icon, 0, 100, 0)
        pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.01)
        assert.is_true(icon.shown)
        local oldPoint = icon.point

        playerX = 10
        pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.01)
        assert.are.equal(oldPoint, icon.point)
        pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.04)

        local radius = pins:GetMinimapView()
        assert.are.near(-90 / radius * 70, icon.point[4], 1e-9)
        assert.is_true(icon.shown)
    end)

    it("should still discover previously out-of-range minimap pins on the periodic full scan", function()
        local playerX = 0
        local hbd = QuestieLoader:ImportModule("HBD")
        hbd.GetPlayerWorldPosition = function() return playerX, 0, 0 end
        hbd.GetPlayerZone = function() return 1 end
        local icon = CreateIcon()
        pins:AddMinimapIconWorld({}, icon, 0, 1000, 0)
        pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.01)
        assert.is_nil(pins.activeMinimapPins[icon])

        playerX = 900
        for _ = 1, 21 do
            pins.updateFrame.scripts.OnUpdate(pins.updateFrame, 0.05)
        end

        assert.is_true(icon.shown)
        assert.are.equal(pins.minimapPins[icon], pins.activeMinimapPins[icon])
    end)

    -- Another addon that copied this file kept Questie's template name, so both shared one pool and
    -- Questie's tooltip walked the other addon's pins.
    it("should name its world map pin pool after the addon that loads it", function()
        loadfile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")("OtherAddon")

        assert.are.equal("HereBeDragonsPins-OtherAddon-WorldMapPin", pins.worldmapPinTemplate)
        assert.are.equal(pins.worldmapPinsPool, WorldMapFrame.pinPools["HereBeDragonsPins-OtherAddon-WorldMapPin"])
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

    describe("refresh after incremental changes", function()
        local ref

        local function AddIcon()
            local icon = CreateIcon()
            pins.worldmapPins[icon] = {x = 0.1, y = 0.2}
            pins.worldmapPinRegistry[ref][icon] = true
            pins.worldmapProvider:HandlePin(icon, pins.worldmapPins[icon])
            return icon
        end

        before_each(function()
            ref = {}
            pins.worldmapPinRegistry[ref] = {}
            -- Isolate invalidation from coordinate projection, keeping the real pin ownership lifecycle.
            pins.worldmapProvider.HandlePin = function(_, icon, data)
                map:AcquirePin(pins.worldmapPinTemplate, icon, data.x, data.y)
            end
            pins.worldmapProvider:RefreshAllData()
            map.removeAllCount = 0
        end)

        it("keeps unrelated pins through removals, additions and subsequent same-map refreshes", function()
            local removed = AddIcon()
            local kept = AddIcon()
            local keptPin = pins.worldmapIconPins[kept]
            pins:RemoveWorldMapIcon(ref, removed)
            local added = AddIcon()

            pins.worldmapProvider:RefreshAllData()
            pins.worldmapProvider:RefreshAllData(true)

            assert.is_nil(pins.worldmapIconPins[removed])
            assert.are.equal(keptPin, pins.worldmapIconPins[kept])
            assert.is_not_nil(pins.worldmapIconPins[added])
            assert.are.equal(3, map.acquireCount)
            assert.are.equal(0, map.removeAllCount)
        end)

        it("removes one owner's pins without rebuilding another owner's pins", function()
            local removed = AddIcon()
            local kept = AddIcon()
            local keptPin = pins.worldmapIconPins[kept]
            pins.worldmapPinRegistry[ref][kept] = nil
            pins.worldmapPinRegistry.other = {[kept] = true}

            pins:RemoveAllWorldMapIcons(ref)
            pins.worldmapProvider:RefreshAllData()

            assert.is_nil(pins.worldmapIconPins[removed])
            assert.are.equal(keptPin, pins.worldmapIconPins[kept])
            assert.is_nil(pins.worldmapPins[removed])
            assert.are.equal(2, map.acquireCount)
            assert.are.equal(0, map.removeAllCount)
        end)

        it("still rebuilds remaining pins when the map changes or a refresh is explicitly forced", function()
            local removed = AddIcon()
            local kept = AddIcon()
            pins:RemoveWorldMapIcon(ref, removed)
            map.mapId = 2
            pins.worldmapProvider:RefreshAllData()
            pins.worldmapProvider.forceUpdate = true
            pins.worldmapProvider:RefreshAllData()

            assert.is_nil(pins.worldmapIconPins[removed])
            assert.is_not_nil(pins.worldmapIconPins[kept])
            assert.are.equal(4, map.acquireCount)
            assert.are.equal(2, map.removeAllCount)
        end)
    end)
end)
