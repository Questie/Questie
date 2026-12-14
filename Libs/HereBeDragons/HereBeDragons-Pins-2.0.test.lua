dofile("setupTests.lua")

describe("HereBeDragons-Pins world-map icon removal", function()
    local globalNames = {"CreateFrame", "CreateFromMixins", "MapCanvasDataProviderMixin", "MapCanvasPinMixin",
        "CreateUnsecuredRegionPoolInstance", "CreateFramePool", "Minimap", "GetCVar", "WorldMapFrame", "C_Minimap",
        "WOW_PROJECT_ID", "C_AddOns", "debugprofilestop", "Mixin"}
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

        _G.WOW_PROJECT_ID = nil
        map = {
            activePins = {},
            enumerateCount = 0,
        }
        function map:AcquirePin(_, icon, x, y, frameLevelType)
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

    it("should keep OpenMap on its native pin pool on Forever", function()
        _G.WOW_PROJECT_ID = WOW_PROJECT_CAMELOT
        _G.C_AddOns = {GetAddOnEnableState = function(name) return name == "OpenMap" and 2 or 0 end}
        dofile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")
        assert.is_false(pins.usesPrivateWorldMapPins)
        assert.are.equal(pins.worldmapPinsPool, WorldMapFrame.pinPools[pins.worldmapPinTemplate])
    end)

    it("should redraw registered icons over multiple frames outside the native zoom dispatcher on Forever", function()
        _G.WOW_PROJECT_ID = WOW_PROJECT_CAMELOT
        _G.C_AddOns = {GetAddOnEnableState = function() return 0 end}
        local now, cost = 0, 0
        _G.debugprofilestop = function() now = now + cost; return now end
        _G.Mixin = function(frame, mixin)
            for key, value in pairs(mixin) do frame[key] = value end
            return frame
        end
        local worker
        _G.CreateFrame = function(_, _, parent)
            local frame = CreateIcon()
            frame.SetAllPoints = function() end
            frame.SetSize = function() end
            frame.SetScript = function(self, key, fn) self[key] = fn end
            frame.GetSize = function() return 1000, 400 end
            frame.RegisterEvent = function() end
            frame.UnregisterAllEvents = function() end
            if parent == WorldMapFrame then worker = frame end
            return frame
        end
        local mapID, scale = 1, 1
        map.GetMapID = function() return mapID end
        map.GetCanvasScale = function() return scale end
        map.GetGlobalPinScale = function() return 1 end
        map.GetCanvasZoomPercent = function() return 0.5 end
        _G.MapCanvasDataProviderMixin.OnAdded = function() end
        _G.MapCanvasDataProviderMixin.OnMapChanged = function(self) self:RefreshAllData() end
        _G.WorldMapFrame.pinPools = {}
        _G.WorldMapFrame.AddDataProvider = function() error("registered with native zoom dispatch") end
        dofile("Libs/HereBeDragons/HereBeDragons-Pins-2.0.lua")
        assert.is_true(pins.usesPrivateWorldMapPins)
        assert.is_nil(WorldMapFrame.pinPools[pins.worldmapPinTemplate])
        local seen, icons, calls = {}, {}, 0
        pins.worldmapProvider.HandlePin = function(_, icon)
            seen[icon], calls = mapID, calls + 1
        end
        for i = 1, 100 do
            icons[i] = CreateIcon()
            pins:AddWorldMapIconWorld("test", icons[i], 1, 0, 0)
        end
        mapID = 2
        calls = 0
        worker:OnUpdate()
        assert.is_true(calls > 0 and calls <= 32)
        pins:RemoveWorldMapIcon("test", icons[1])
        mapID, scale = 3, 2
        for _ = 1, 10 do worker:OnUpdate() end
        assert.are.equal(1, seen[icons[1]])
        for i = 2, 100 do assert.are.equal(3, seen[icons[i]]) end
        local before = calls
        worker:OnUpdate()
        assert.are.equal(before, calls)

        local active, visits = {}, 0
        pins.worldmapProviderPin.OnCanvasScaleChanged = function(pin)
            visits = visits + 1
            pin.lastScale = scale
        end
        for i = 1, 70 do
            local pin = pins.worldmapPinsPool.createFunc()
            pin.icon = icons[i]
            active[i] = pin
        end
        scale, cost = 3, 1
        worker:OnUpdate()
        assert.are.equal(2, visits)
        scale, cost = 4, 0
        active[10].icon = nil -- returned to the pool during a pass
        for _ = 1, 10 do
            local previous = visits
            worker:OnUpdate()
            assert.is_true(visits - previous <= 32)
        end
        for i, pin in ipairs(active) do
            if i ~= 10 then assert.are.equal(4, pin.lastScale) end
        end
        assert.is_nil(active[10].lastScale)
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
end)
