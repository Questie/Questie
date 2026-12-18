local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class HBDHooks
local HBDHooks = QuestieLoader:CreateModule("HBDHooks");
local _HBDHooks = {}

---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap");

---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")


---Wrap HBD's MapCanvasDataProviderMixin.OnMapChanged instead of registering a second provider.
---The original handler must finish placing icons before Questie can size them for the destination map.
function HBDHooks:Init()
    _HBDHooks.ORG_OnMapChanged = HBDPins.worldmapProvider.OnMapChanged;
    HBDPins.worldmapProvider.OnMapChanged = _HBDHooks.OnMapChanged
    HBDPins.InitializeWorldMapIconSizing(QuestieMap.GetScaleValue, QuestieMap.utils.RescaleIcon)

    if Questie.IsForever then
        HBDHooks.HideWorldMapPinsFromGamepadCursor()
    end
end

local function _ReturnNoCenter()
    return nil
end

-- Blizzard's gamepad map cursor uses the pins it finds outside of secure code, so Questie pins taint the map
-- and block the gamepad UI. It skips pins without a center.
function HBDHooks.HideWorldMapPinsFromGamepadCursor()
    -- New pins copy their fields from this mixin
    HBDPins.worldmapProviderPin.GetCenter = _ReturnNoCenter

    for pin in HBDPins.worldmapProvider:GetMap():EnumeratePinsByTemplate(HBDPins.worldmapPinTemplate) do
        pin.GetCenter = _ReturnNoCenter
    end
end

function _HBDHooks:OnMapChanged()
    -- Call the original with HBD's provider as self so GetMap() resolves the owning canvas.
    _HBDHooks.ORG_OnMapChanged(HBDPins.worldmapProvider)

    local mapScale = QuestieMap.GetScaleValue()
    for icon in HBDPins.EnumerateWorldMapIcons() do
        QuestieMap.utils.RescaleIcon(icon, mapScale)
    end
end
