-- HereBeDragons-Pins is a library to show pins/icons on the world map and minimap

-- Questie modification: a Questie module instead of a LibStub library, like HereBeDragons-2.0.lua.
---@class HBDPins
local pins = QuestieLoader:CreateModule("HBDPins")

---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")
---@type TaintWatch
local TaintWatch = QuestieLoader:ImportModule("TaintWatch") -- Questie modification

local MinimapRadiusAPI = C_Minimap and C_Minimap.GetViewRadius

pins.updateFrame          = CreateFrame("Frame")

-- storage for minimap pins
pins.minimapPins          = {}
pins.activeMinimapPins    = {}
pins.minimapPinRegistry   = {}

-- and worldmap pins
pins.worldmapPins         = {}
pins.worldmapPinRegistry  = {}
pins.worldmapIconPins     = {} -- Questie modification: icon -> acquired pin

pins.worldmapProvider     = CreateFromMixins(MapCanvasDataProviderMixin)
pins.worldmapProviderPin  = CreateFromMixins(MapCanvasPinMixin)

-- Questie modification: every addon's world map pins share WorldMapFrame.pinPools, keyed by template name.
-- Naming the template after the loading addon keeps pins apart from addons that copied an earlier version of
-- this file. A copy of this version still registers into Questie's module, so embed upstream HereBeDragons.
-- Use pins.worldmapPinTemplate to enumerate the pins this library placed.
local addonName = ... or "Questie" -- the test runner loads files without the addon name
local WORLDMAP_PIN_TEMPLATE = "HereBeDragonsPins-" .. addonName .. "-WorldMapPin"
pins.worldmapPinTemplate  = WORLDMAP_PIN_TEMPLATE

-- new frame pools in WoW 11.x
if CreateUnsecuredRegionPoolInstance then
    pins.worldmapPinsPool = CreateUnsecuredRegionPoolInstance(WORLDMAP_PIN_TEMPLATE)
else
    pins.worldmapPinsPool = CreateFramePool("FRAME")
end

-- store a reference to the active minimap object
pins.Minimap = Minimap

-- Data Constants
local WORLD_MAP_ID = 947

-- upvalue lua api
local cos, sin, max = math.cos, math.sin, math.max
local type, pairs = type, pairs

-- upvalue wow api
local GetPlayerFacing = GetPlayerFacing

-- upvalue data tables
local minimapPins         = pins.minimapPins
local activeMinimapPins   = pins.activeMinimapPins
local minimapPinRegistry  = pins.minimapPinRegistry

local worldmapPins        = pins.worldmapPins
local worldmapPinRegistry = pins.worldmapPinRegistry
local worldmapIconPins    = pins.worldmapIconPins
local worldmapPinsPool    = pins.worldmapPinsPool
local worldmapProvider    = pins.worldmapProvider
local worldmapProviderPin = pins.worldmapProviderPin

-- OpenMap reads Questie's native template directly. Keep that integration when
-- enabled. On Forever's normal map, keep Questie pins out of Blizzard's
-- synchronous all-pin passes for pan, zoom and suppression.
-- Forever 1.60.1 MapCanvas dispatches zoom to every registered provider and pin via secureexecuterange.
local isForever = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
local openMapEnabled = isForever and C_AddOns and C_AddOns.GetAddOnEnableState
    and (C_AddOns.GetAddOnEnableState("OpenMap") or 0) > 0
local privateCanvas, worldmapWorker
if isForever and not openMapEnabled then
    local canvas = WorldMapFrame:GetCanvas()
    privateCanvas = CreateFrame("Frame", nil, canvas)
    privateCanvas:SetAllPoints(canvas)
    worldmapWorker = CreateFrame("Frame", nil, WorldMapFrame)
end
pins.usesPrivateWorldMapPins = privateCanvas ~= nil

function pins:EnumerateWorldMapPins()
    if privateCanvas then return worldmapPinsPool:EnumerateActive() end
    return worldmapProvider:GetMap():EnumeratePinsByTemplate(WORLDMAP_PIN_TEMPLATE)
end

local minimap_size = {
    indoor = {
        [0] = 300, -- scale
        [1] = 240, -- 1.25
        [2] = 180, -- 5/3
        [3] = 120, -- 2.5
        [4] = 80,  -- 3.75
        [5] = 50,  -- 6
    },
    outdoor = {
        [0] = 466 + 2/3, -- scale
        [1] = 400,       -- 7/6
        [2] = 333 + 1/3, -- 1.4
        [3] = 266 + 2/6, -- 1.75
        [4] = 200,       -- 7/3
        [5] = 133 + 1/3, -- 3.5
    },
}

local minimap_shapes = {
    -- { upper-left, lower-left, upper-right, lower-right }
    ["SQUARE"]                = { false, false, false, false },
    ["CORNER-TOPLEFT"]        = { true,  false, false, false },
    ["CORNER-TOPRIGHT"]       = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]     = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]    = { false, false, false, true },
    ["SIDE-LEFT"]             = { true,  true,  false, false },
    ["SIDE-RIGHT"]            = { false, false, true,  true },
    ["SIDE-TOP"]              = { true,  false, true,  false },
    ["SIDE-BOTTOM"]           = { false, true,  false, true },
    ["TRICORNER-TOPLEFT"]     = { true,  true,  true,  false },
    ["TRICORNER-TOPRIGHT"]    = { true,  false, true,  true },
    ["TRICORNER-BOTTOMLEFT"]  = { true,  true,  false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { false, true,  true,  true },
}

local tableCache = setmetatable({}, {__mode='k'})

local function newCachedTable()
    local t = next(tableCache)
    if t then
        tableCache[t] = nil
    else
        t = {}
    end
    return t
end

local function recycle(t)
    tableCache[t] = true
end

-------------------------------------------------------------------------------------------
-- Minimap pin position logic

-- minimap rotation
local rotateMinimap = GetCVar("rotateMinimap") == "1"

-- is the minimap indoors or outdoors
local indoors = GetCVar("minimapZoom")+0 == pins.Minimap:GetZoom() and "outdoor" or "indoor"

local minimapPinCount, queueFullUpdate = 0, false
local minimapScale, minimapShape, mapRadius, minimapWidth, minimapHeight, mapSin, mapCos
local lastZoom, lastFacing, lastXY, lastYY

local function drawMinimapPin(pin, data)
    local xDist, yDist = lastXY - data.x, lastYY - data.y

    -- handle rotation
    if rotateMinimap then
        local dx, dy = xDist, yDist
        xDist = dx*mapCos - dy*mapSin
        yDist = dx*mapSin + dy*mapCos
    end

    -- adapt delta position to the map radius
    local diffX = xDist / mapRadius
    local diffY = yDist / mapRadius

    -- different minimap shapes
    local isRound = true
    if minimapShape and not (xDist == 0 or yDist == 0) then
        isRound = (xDist < 0) and 1 or 3
        if yDist < 0 then
            isRound = minimapShape[isRound]
        else
            isRound = minimapShape[isRound + 1]
        end
    end

    -- calculate distance from the center of the map
    local dist
    if isRound then
        dist = (diffX*diffX + diffY*diffY) / 0.9^2
    else
        dist = max(diffX*diffX, diffY*diffY) / 0.9^2
    end

    -- if distance > 1, then adapt node position to slide on the border
    if dist > 1 and data.floatOnEdge then
        dist = dist^0.5
        diffX = diffX/dist
        diffY = diffY/dist
    end

    -- Questie Modification.
    -- data.floatOnEdge is replaced by (data.floatOnEdge and ((pin.texture and pin.texture.a and pin.texture.a ~= 0) or pin.texture == nil))
    -- icons will now only float on edge if they have an opacity which is not 0 or if no texture exist.
    data.distanceFromMinimapCenter = dist
    if dist <= 1 or (data.floatOnEdge and ((pin.texture and pin.texture.a and pin.texture.a ~= 0) or pin.texture == nil)) then
        pin:Show()
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", pins.Minimap, "CENTER", diffX * minimapWidth, -diffY * minimapHeight)
        data.onEdge = (dist > 1)
    else
        pin:Hide()
        data.onEdge = nil
        pin.keep = nil
    end
end

local function IsParentMap(originMapId, toCheckMapId)
    local parentMapID = HBD.mapData[originMapId].parent
    while parentMapID and HBD.mapData[parentMapID] do
        local mapType = HBD.mapData[parentMapID].mapType
        if mapType ~= Enum.UIMapType.Zone and mapType ~= Enum.UIMapType.Dungeon and mapType ~= Enum.UIMapType.Micro then
            return false
        end
        if parentMapID == toCheckMapId then
            return true
        end
        parentMapID = HBD.mapData[parentMapID].parent
    end
    return false
end

local function UpdateMinimapPins(force)
    -- get the current player position
    local x, y, instanceID = HBD:GetPlayerWorldPosition()
    local mapID = HBD:GetPlayerZone()

    -- get data from the API for calculations
    local zoom = pins.Minimap:GetZoom()
    local diffZoom = zoom ~= lastZoom

    -- for rotating minimap support
    local facing
    if rotateMinimap then
        facing = GetPlayerFacing()
    else
        facing = lastFacing
    end

    -- check for all values to be available (starting with 7.1.0, instances don't report coordinates)
    if not x or not y or (rotateMinimap and not facing) then
        minimapPinCount = 0
        for pin in pairs(activeMinimapPins) do
            pin:Hide()
            activeMinimapPins[pin] = nil
        end
        return
    end

    local newScale = pins.Minimap:GetScale()
    if minimapScale ~= newScale then
        minimapScale = newScale
        force = true
    end

    if x ~= lastXY or y ~= lastYY or diffZoom or facing ~= lastFacing or force then
        -- minimap information
        minimapShape = GetMinimapShape and minimap_shapes[GetMinimapShape() or "ROUND"]
        minimapWidth = pins.Minimap:GetWidth() / 2
        minimapHeight = pins.Minimap:GetHeight() / 2
        if MinimapRadiusAPI then
            mapRadius = C_Minimap.GetViewRadius()
        else
            mapRadius = minimap_size[indoors][zoom] / 2
        end

        -- update upvalues for icon placement
        lastZoom = zoom
        lastFacing = facing
        lastXY, lastYY = x, y

        if rotateMinimap then
            mapSin = sin(facing)
            mapCos = cos(facing)
        end

        for pin, data in pairs(minimapPins) do
            if data.instanceID == instanceID and math.abs(x-data.x) + math.abs(y-data.y) < 500 then -- questie specific fix
                activeMinimapPins[pin] = data
                data.keep = true
                -- draw the pin (this may reset data.keep if outside of the map)
                drawMinimapPin(pin, data)
            end
        end

        minimapPinCount = 0
        for pin, data in pairs(activeMinimapPins) do
            if not data.keep then
                pin:Hide()
                activeMinimapPins[pin] = nil
            else
                minimapPinCount = minimapPinCount + 1
                data.keep = nil
            end
        end
    end
end

local function UpdateMinimapIconPosition()

    -- get the current map  zoom
    local zoom = pins.Minimap:GetZoom()
    local diffZoom = zoom ~= lastZoom
    -- if the map zoom changed, run a full update sweep
    if diffZoom then
        UpdateMinimapPins()
        return
    end

    -- we have no active minimap pins, just return early
    if minimapPinCount == 0 then return end

    local x, y = HBD:GetPlayerWorldPosition()

    -- for rotating minimap support
    local facing
    if rotateMinimap then
        facing = GetPlayerFacing()
    else
        facing = lastFacing
    end

    -- check for all values to be available (starting with 7.1.0, instances don't report coordinates)
    if not x or not y or (rotateMinimap and not facing) then
        UpdateMinimapPins()
        return
    end

    local refresh
    local newScale = pins.Minimap:GetScale()
    if minimapScale ~= newScale then
        minimapScale = newScale
        refresh = true
    end

    if x ~= lastXY or y ~= lastYY or facing ~= lastFacing or refresh then
        -- update radius of the map
        if MinimapRadiusAPI then
            mapRadius = C_Minimap.GetViewRadius()
        else
            mapRadius = minimap_size[indoors][zoom] / 2
        end
        -- update upvalues for icon placement
        lastXY, lastYY = x, y
        lastFacing = facing

        if rotateMinimap then
            mapSin = sin(facing)
            mapCos = cos(facing)
        end

        -- iterate all nodes and check if they are still in range of our minimap display
        for pin, data in pairs(activeMinimapPins) do
            -- update the position of the node
            drawMinimapPin(pin, data)
        end
    end
end

local function UpdateMinimapZoom()
    if not MinimapRadiusAPI then
        local zoom = pins.Minimap:GetZoom()
        if GetCVar("minimapZoom") == GetCVar("minimapInsideZoom") then
            pins.Minimap:SetZoom(zoom < 2 and zoom + 1 or zoom - 1)
        end
        indoors = GetCVar("minimapZoom")+0 == pins.Minimap:GetZoom() and "outdoor" or "indoor"
        pins.Minimap:SetZoom(zoom)
    end
end

-------------------------------------------------------------------------------------------
-- WorldMap data provider

-- Stable arrays let the private map worker resume without iterating a mutable
-- hash table or making a full snapshot on a zoom or zone change.
local privateIcons = privateCanvas and {}
local createdPins = privateCanvas and {}

-- setup pin pool
worldmapPinsPool.parent = privateCanvas or WorldMapFrame:GetCanvas()
worldmapPinsPool.createFunc = function()
    local frame = CreateFrame("Frame", nil, worldmapPinsPool.parent)
    frame:SetSize(1, 1)
    if createdPins then createdPins[#createdPins + 1] = frame end
    return Mixin(frame, worldmapProviderPin)
end
worldmapPinsPool.resetFunc = function(pinPool, pin)
    pin:Hide()
    pin:ClearAllPoints()
    pin:OnReleased()

    pin.pinTemplate = nil
    if privateCanvas then pin.normalizedX, pin.normalizedY = nil, nil end
    pin.owningMap = nil
end

-- pre-11.x func names
worldmapPinsPool.creationFunc = worldmapPinsPool.createFunc
worldmapPinsPool.resetterFunc = worldmapPinsPool.resetFunc

if not privateCanvas then
    WorldMapFrame.pinPools[WORLDMAP_PIN_TEMPLATE] = worldmapPinsPool
else
    -- The stock positioner reparents pins to the map and queues native nudging.
    -- Keep the native zoom calculation, but anchor inside Questie's own layer.
    function worldmapProviderPin:ApplyCurrentPosition()
        local x, y = self.normalizedX, self.normalizedY
        if not x or not y then return end
        local canvas, scale = self:GetMap():GetCanvas(), self:GetScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * x / scale, -canvas:GetHeight() * y / scale)
    end

    function worldmapProviderPin:SetPosition(x, y)
        self.normalizedX, self.normalizedY = x, y
        self:ApplyCurrentPosition()
    end
end

local redrawIndex, resizeIndex, resizeAgain
local lastUiMapId = -1

if privateCanvas then
    local observedMap, lastScale, lastZoom, lastPinScale, lastWidth, lastHeight
    worldmapWorker:SetScript("OnShow", function() observedMap = nil end)
    worldmapWorker:SetScript("OnUpdate", function()
        local map = worldmapProvider:GetMap()
        local mapId = map:GetMapID()
        if not mapId then return end
        if mapId ~= observedMap or worldmapProvider.forceUpdate then
            observedMap = mapId
            worldmapProvider:OnMapChanged()
        end

        local scale, zoom, pinScale = map:GetCanvasScale(), map:GetCanvasZoomPercent(), map:GetGlobalPinScale()
        local width, height = privateCanvas:GetSize()
        if lastScale ~= scale or lastZoom ~= zoom or lastPinScale ~= pinScale or lastWidth ~= width or lastHeight ~= height then
            lastScale, lastZoom, lastPinScale, lastWidth, lastHeight = scale, zoom, pinScale, width, height
            resizeAgain = true
        end

        if not (redrawIndex or resizeIndex or resizeAgain) then return end
        local deadline = debugprofilestop() + 2
        for _ = 1, 32 do
            if redrawIndex then
                -- Descending order is safe when a removed icon is replaced by the last icon.
                redrawIndex = math.min(redrawIndex, #privateIcons)
                if redrawIndex == 0 then
                    redrawIndex = nil
                    privateCanvas:Show()
                else
                    local icon = privateIcons[redrawIndex]
                    redrawIndex = redrawIndex - 1
                    worldmapProvider:HandlePin(icon, worldmapPins[icon])
                end
            else
                if not resizeIndex then
                    if not resizeAgain then return end
                    resizeIndex, resizeAgain = #createdPins, false
                end
                if resizeIndex == 0 then
                    resizeIndex = nil
                else
                    local pin = createdPins[resizeIndex]
                    resizeIndex = resizeIndex - 1
                    if pin.icon then pin:OnCanvasScaleChanged() end
                end
            end
            if debugprofilestop() >= deadline then return end
        end
    end)
end

-- provider base API
function worldmapProvider:RemoveAllData()
    if privateCanvas then
        redrawIndex, resizeIndex, resizeAgain = nil, nil, nil
        lastUiMapId = -1
        worldmapPinsPool:ReleaseAll()
        return
    end
    TaintWatch.Note("HBD RemoveAllPinsByTemplate") -- Questie modification
    self:GetMap():RemoveAllPinsByTemplate(WORLDMAP_PIN_TEMPLATE)
end

-- Questie modification: look up the pin directly instead of scanning all pins, which made bulk removal O(n^2)
function worldmapProvider:RemovePinByIcon(icon)
    local pin = worldmapIconPins[icon]
    if pin and pin.icon == icon then
        if privateCanvas then
            worldmapPinsPool:Release(pin)
            return
        end
        TaintWatch.Note("HBD RemovePin") -- Questie modification
        self:GetMap():RemovePin(pin)
    end
end

function worldmapProvider:RemovePinsByRef(ref)
    if privateCanvas then
        for icon in pairs(worldmapPinRegistry[ref]) do
            self:RemovePinByIcon(icon)
        end
        return
    end
    for pin in self:GetMap():EnumeratePinsByTemplate(WORLDMAP_PIN_TEMPLATE) do
        if pin.icon and worldmapPinRegistry[ref][pin.icon] then
            TaintWatch.Note("HBD RemovePin") -- Questie modification
            self:GetMap():RemovePin(pin)
        end
    end
end

-- Questie modification
worldmapProvider.forceUpdate = false -- Put into worldmapProvider to allow addons to force update from outside of HBD.
function worldmapProvider:RefreshAllData(fromOnShow)
    local mapId = self:GetMap():GetMapID()
    if(lastUiMapId ~= mapId or worldmapProvider.forceUpdate) then
        if privateCanvas then
            lastUiMapId = mapId
            worldmapProvider.forceUpdate = false
            privateCanvas:Hide()
            redrawIndex = #privateIcons
            return
        end
        self:RemoveAllData()
        local cacheMap = self:GetMap()
        local uiMapID = cacheMap:GetMapID()
        for icon, data in pairs(worldmapPins) do
            self:HandlePin(icon, data, uiMapID, cacheMap)
        end
        --DEFAULT_CHAT_FRAME:AddMessage(mapId .. " - " .. lastUiMapId .. " : " .. tostring(worldmapProvider.forceUpdate));
        lastUiMapId = mapId;
        worldmapProvider.forceUpdate = false;
    end
end

function worldmapProvider:HandlePin(icon, data)
    -- Questie modification: an icon owns at most one pin, so re-adding must not leave the old one behind
    self:RemovePinByIcon(icon)

    local map = self:GetMap()
    local uiMapID = map:GetMapID()

    -- check for a valid map
    if not uiMapID then return end

    -- Questie modification
    if (Questie.db.profile.hideIconsOnContinents == true) and (HBD.mapData[uiMapID].mapType == Enum.UIMapType.Continent or uiMapID == 947) or (uiMapID ~= data.uiMapID and data.worldMapShowFlag == HBD_PINS_WORLDMAP_SHOW_CURRENT) then
        icon:Hide();
        return;
    elseif(uiMapID == data.uiMapID and data.worldMapShowFlag == HBD_PINS_WORLDMAP_SHOW_CURRENT) then
        icon:Show();
    end

    local x, y
    if uiMapID == WORLD_MAP_ID then
        -- should this pin show on the world map?
        if uiMapID ~= data.uiMapID and data.worldMapShowFlag ~= HBD_PINS_WORLDMAP_SHOW_WORLD then return end

        -- Questie modification
        -- Icons which already have world map coordinates are not handled correctly by GetAzerothWorldMapCoordinatesFromWorld, so we use them directly.
        if icon.UiMapID == WORLD_MAP_ID then
            x, y = icon.x / 100, icon.y / 100
        else
            -- translate to the world map
            x, y = HBD:GetAzerothWorldMapCoordinatesFromWorld(data.x, data.y, data.instanceID)
        end
    else
        -- check that there is data
        if not HBD.mapData[uiMapID] then return end

        if uiMapID ~= data.uiMapID then
            local mapType = HBD.mapData[uiMapID].mapType
            if not data.uiMapID then
                if mapType == Enum.UIMapType.Continent and data.worldMapShowFlag >= HBD_PINS_WORLDMAP_SHOW_CONTINENT then
                    -- pass
                elseif mapType ~= Enum.UIMapType.Zone and mapType ~= Enum.UIMapType.Dungeon and mapType ~= Enum.UIMapType.Micro then
                    -- fail
                    return
                end
            else
                local show = true -- Questie fix to show icons in neighbour areas
                local parentMapID = HBD.mapData[data.uiMapID].parent
                while parentMapID and HBD.mapData[parentMapID] do
                    if parentMapID == uiMapID then
                        local parentMapType = HBD.mapData[parentMapID].mapType
                        -- show on any parent zones if they are normal zones
                        if data.worldMapShowFlag >= HBD_PINS_WORLDMAP_SHOW_PARENT and
                            (parentMapType == Enum.UIMapType.Zone or parentMapType == Enum.UIMapType.Dungeon or parentMapType == Enum.UIMapType.Micro) then
                            show = true
                        -- show on the continent
                        elseif data.worldMapShowFlag >= HBD_PINS_WORLDMAP_SHOW_CONTINENT and
                            parentMapType == Enum.UIMapType.Continent then
                            show = true
                        elseif data.worldMapShowFlag == HBD_PINS_WORLDMAP_SHOW_CURRENT then
                            -- Questie modification
                            show = false
                        end
                        break
                        -- worldmap is handled above already
                    else
                        parentMapID = HBD.mapData[parentMapID].parent
                    end
                end

                if not show then return end
            end
        end

        -- translate coordinates
        x, y = HBD:GetZoneCoordinatesFromWorldInstance(data.x, data.y, data.instanceID, uiMapID)
    end
    if x and y then
        if privateCanvas then
            local pin, newPin = worldmapPinsPool:Acquire()
            if pin.SetOwningMap then pin:SetOwningMap(map) else pin.owningMap = map end
            pin.pinTemplate = WORLDMAP_PIN_TEMPLATE
            if newPin then pin:OnLoad() end
            pin:OnAcquired(icon, x, y, data.frameLevelType)
            pin:ApplyFrameLevel()
            pin:OnCanvasScaleChanged()
            if self.rescaleQuestieIcon then self.rescaleQuestieIcon(icon, self.questieIconScale) end
            if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then
                pin:SetShown(x >= 0 and x <= 1 and y >= 0 and y <= 1)
            else
                pin:Show()
            end
            return
        end
        TaintWatch.Note("HBD AcquirePin") -- Questie modification
        map:AcquirePin(WORLDMAP_PIN_TEMPLATE, icon, x, y, data.frameLevelType)
    end
end

--  map pin base API
function worldmapProviderPin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
end

function worldmapProviderPin:OnAcquired(icon, x, y, frameLevelType)
    self:UseFrameLevelType(frameLevelType or "PIN_FRAME_LEVEL_AREA_POI")
    self:SetPosition(x, y)

    self.icon = icon
    worldmapIconPins[icon] = self -- Questie modification
    icon:SetParent(self)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", self, "CENTER")
    icon:Show()
end

function worldmapProviderPin:OnReleased()
    if self.icon then
        if worldmapIconPins[self.icon] == self then -- Questie modification
            worldmapIconPins[self.icon] = nil
        end
        self.icon:Hide()
        self.icon:SetParent(UIParent)
        self.icon:ClearAllPoints()
        self.icon = nil
    end
end

-- hack to avoid in-combat error on 10.1.5
worldmapProviderPin.SetPassThroughButtons = function() end

-- register with the world map
if privateCanvas then
    -- The private pins are not native MapCanvas pins. Observe changes on our
    -- own visible frame instead of entering the secure zoom dispatch at all.
    worldmapProvider:OnAdded(WorldMapFrame)
else
    WorldMapFrame:AddDataProvider(worldmapProvider)
end

-- map event handling
local function UpdateMinimap()
    UpdateMinimapZoom()
    UpdateMinimapPins()
end

local function UpdateWorldMap()
    worldmapProvider:RefreshAllData()
end

local last_update = 0
local function OnUpdateHandler(frame, elapsed)
    last_update = last_update + elapsed

    -- skip updates while the minimap is hidden
    if pins.Minimap and not pins.Minimap:IsVisible() then return end

    -- check for a full update every second, so pins coming in range get properly rendered
    if last_update > 1 or queueFullUpdate then
        UpdateMinimapPins(queueFullUpdate)
        last_update = 0
        queueFullUpdate = false
    else
        UpdateMinimapIconPosition()
    end
end
pins.updateFrame:SetScript("OnUpdate", OnUpdateHandler)

local function OnEventHandler(frame, event, ...)
    if event == "CVAR_UPDATE" then
        local cvar, value = ...
        if cvar == "rotateMinimap" or cvar == "ROTATE_MINIMAP" then
            rotateMinimap = (value == "1")
            queueFullUpdate = true
        end
    elseif event == "MINIMAP_UPDATE_ZOOM" then
        UpdateMinimap()
    elseif event == "PLAYER_LOGIN" then
        -- recheck cvars after login
        rotateMinimap = GetCVar("rotateMinimap") == "1"
    elseif event == "PLAYER_ENTERING_WORLD" then
        UpdateMinimap()
        UpdateWorldMap()
    end
end

pins.updateFrame:SetScript("OnEvent", OnEventHandler)
pins.updateFrame:UnregisterAllEvents()
pins.updateFrame:RegisterEvent("CVAR_UPDATE")
pins.updateFrame:RegisterEvent("MINIMAP_UPDATE_ZOOM")
pins.updateFrame:RegisterEvent("PLAYER_LOGIN")
pins.updateFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

HBD.RegisterCallback(pins, "PlayerZoneChanged", UpdateMinimap)


--- Add a icon to the minimap (x/y world coordinate version)
-- Note: This API does not let you specify a map to limit the pin to, it'll be shown on all maps these coordinates are valid for.
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
-- @param icon Icon Frame
-- @param instanceID Instance ID of the map to add the icon to
-- @param x X position in world coordinates
-- @param y Y position in world coordinates
-- @param floatOnEdge flag if the icon should float on the edge of the minimap when going out of range, or hide immediately (default false)
function pins:AddMinimapIconWorld(ref, icon, instanceID, x, y, floatOnEdge)
    if not ref then
        error("HBDPins: AddMinimapIconWorld: 'ref' must not be nil", 2)
    end
    if type(icon) ~= "table" or not icon.SetPoint then
        error("HBDPins: AddMinimapIconWorld: 'icon' must be a frame", 2)
    end
    if type(instanceID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        error("HBDPins: AddMinimapIconWorld: 'instanceID', 'x' and 'y' must be numbers", 2)
    end

    if not minimapPinRegistry[ref] then
        minimapPinRegistry[ref] = {}
    end

    minimapPinRegistry[ref][icon] = true

    local t = minimapPins[icon] or newCachedTable()
    t.instanceID = instanceID
    t.x = x
    t.y = y
    t.floatOnEdge = floatOnEdge
    t.uiMapID = nil
    t.showInParentZone = nil

    minimapPins[icon] = t
    queueFullUpdate = true

    icon:SetParent(pins.Minimap)
end

--- Add a icon to the minimap (UiMapID zone coordinate version)
-- The pin will only be shown on the map specified, or optionally its parent map if specified
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
-- @param icon Icon Frame
-- @param uiMapID uiMapID of the map to place the icon on
-- @param x X position in local/point coordinates (0-1), relative to the zone
-- @param y Y position in local/point coordinates (0-1), relative to the zone
-- @param showInParentZone flag if the icon should be shown in its parent zone - ie. an icon in a microdungeon in the outdoor zone itself (default false)
-- @param floatOnEdge flag if the icon should float on the edge of the minimap when going out of range, or hide immediately (default false)
function pins:AddMinimapIconMap(ref, icon, uiMapID, x, y, showInParentZone, floatOnEdge)
    if not ref then
        error("HBDPins: AddMinimapIconMap: 'ref' must not be nil", 2)
    end
    if type(icon) ~= "table" or not icon.SetPoint then
        error("HBDPins: AddMinimapIconMap: 'icon' must be a frame", 2)
    end
    if type(uiMapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        error("HBDPins: AddMinimapIconMap: 'uiMapID', 'x' and 'y' must be numbers", 2)
    end

    -- convert to world coordinates and use our known adding function
    local xCoord, yCoord, instanceID = HBD:GetWorldCoordinatesFromZone(x, y, uiMapID)
    if not xCoord then return end

    self:AddMinimapIconWorld(ref, icon, instanceID, xCoord, yCoord, floatOnEdge)

    -- store extra information
    minimapPins[icon].uiMapID = uiMapID
    minimapPins[icon].showInParentZone = showInParentZone
end

--- Check if a floating minimap icon is on the edge of the map
-- @param icon the minimap icon
function pins:IsMinimapIconOnEdge(icon)
    if not icon then return false end
    local data = minimapPins[icon]
    if not data then return nil end

    return data.onEdge
end

--- Remove a minimap icon
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
-- @param icon Icon Frame
function pins:RemoveMinimapIcon(ref, icon)
    if not ref or not icon or not minimapPinRegistry[ref] then return end
    minimapPinRegistry[ref][icon] = nil
    if minimapPins[icon] then
        recycle(minimapPins[icon])
        minimapPins[icon] = nil
        activeMinimapPins[icon] = nil
    end
    icon:Hide()
end

--- Remove all minimap icons belonging to your addon (as tracked by "ref")
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
function pins:RemoveAllMinimapIcons(ref)
    if not ref or not minimapPinRegistry[ref] then return end
    for icon in pairs(minimapPinRegistry[ref]) do
        recycle(minimapPins[icon])
        minimapPins[icon] = nil
        activeMinimapPins[icon] = nil
        icon:Hide()
    end
    wipe(minimapPinRegistry[ref])
end

--- Set the minimap object to position the pins on. Needs to support the usual functions a Minimap-type object exposes.
-- @param minimapObject The new minimap object, or nil to restore the default
function pins:SetMinimapObject(minimapObject)
    pins.Minimap = minimapObject or Minimap
    for pin in pairs(minimapPins) do
        pin:SetParent(pins.Minimap)
    end
    UpdateMinimapPins(true)
end

--- Questie addition: the view minimap icons are placed with, so other minimap drawings line up
--- with them. Clients without C_Minimap.GetViewRadius use the indoor/outdoor zoom table.
-- @return radius Yards from the minimap's center to its edge; nil for an unknown zoom level
-- @return rotating true while the minimap turns with the player
function pins:GetMinimapView()
    local radius
    if MinimapRadiusAPI then
        radius = C_Minimap.GetViewRadius()
    else
        local size = minimap_size[indoors][pins.Minimap:GetZoom()]
        radius = size and size / 2
    end
    return radius, rotateMinimap
end

-- world map constants
-- show worldmap pin only on zone map (Questie modification)
HBD_PINS_WORLDMAP_SHOW_CURRENT   = -1
-- show worldmap pin on its parent zone map (if any)
HBD_PINS_WORLDMAP_SHOW_PARENT    = 1
-- show worldmap pin on the continent map
HBD_PINS_WORLDMAP_SHOW_CONTINENT = 2
-- show worldmap pin on the continent and world map
HBD_PINS_WORLDMAP_SHOW_WORLD     = 3

local function GetWorldMapIconData(icon)
    local data = worldmapPins[icon]
    if not data then
        data = newCachedTable()
        worldmapPins[icon] = data
        if privateIcons then
            data.listIndex = #privateIcons + 1
            privateIcons[data.listIndex] = icon
        end
    end
    return data
end

local function ForgetWorldMapIcon(icon)
    local data = worldmapPins[icon]
    if not data then return end
    if privateIcons then
        local last = privateIcons[#privateIcons]
        privateIcons[data.listIndex] = last
        worldmapPins[last].listIndex = data.listIndex
        privateIcons[#privateIcons] = nil
    end
    worldmapPins[icon] = nil
    recycle(data)
end

--- Add a icon to the world map (x/y world coordinate version)
-- Note: This API does not let you specify a map to limit the pin to, it'll be shown on all maps these coordinates are valid for.
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
-- @param icon Icon Frame
-- @param instanceID Instance ID of the map to add the icon to
-- @param x X position in world coordinates
-- @param y Y position in world coordinates
-- @param showFlag Flag to control on which maps this pin will be shown
-- @param frameLevel Optional Frame Level type registered with the WorldMapFrame, defaults to PIN_FRAME_LEVEL_AREA_POI
function pins:AddWorldMapIconWorld(ref, icon, instanceID, x, y, showFlag, frameLevel)
    if not ref then
        error("HBDPins: AddWorldMapIconWorld: 'ref' must not be nil", 2)
    end
    if type(icon) ~= "table" or not icon.SetPoint then
        error("HBDPins: AddWorldMapIconWorld: 'icon' must be a frame", 2)
    end
    if type(instanceID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        error("HBDPins: AddWorldMapIconWorld: 'instanceID', 'x' and 'y' must be numbers", 2)
    end
    if showFlag ~= nil and type(showFlag) ~= "number" then
        error("HBDPins: AddWorldMapIconWorld: 'showFlag' must be a number (or nil)", 2)
    end

    if not worldmapPinRegistry[ref] then
        worldmapPinRegistry[ref] = {}
    end

    worldmapPinRegistry[ref][icon] = true

    local t = GetWorldMapIconData(icon)
    t.instanceID = instanceID
    t.x = x
    t.y = y
    t.uiMapID = nil
    t.worldMapShowFlag = showFlag or 0
    t.frameLevelType = frameLevel

    worldmapProvider:HandlePin(icon, t)
end

--- Add a icon to the world map (uiMapID zone coordinate version)
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
-- @param icon Icon Frame
-- @param uiMapID uiMapID of the map to place the icon on
-- @param x X position in local/point coordinates (0-1), relative to the zone
-- @param y Y position in local/point coordinates (0-1), relative to the zone
-- @param showFlag Flag to control on which maps this pin will be shown
-- @param frameLevel Optional Frame Level type registered with the WorldMapFrame, defaults to PIN_FRAME_LEVEL_AREA_POI
function pins:AddWorldMapIconMap(ref, icon, uiMapID, x, y, showFlag, frameLevel)
    if not ref then
        error("HBDPins: AddWorldMapIconMap: 'ref' must not be nil", 2)
    end
    if type(icon) ~= "table" or not icon.SetPoint then
        error("HBDPins: AddWorldMapIconMap: 'icon' must be a frame", 2)
    end
    if type(uiMapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        error("HBDPins: AddWorldMapIconMap: 'uiMapID', 'x' and 'y' must be numbers", 2)
    end
    if showFlag ~= nil and type(showFlag) ~= "number" then
        error("HBDPins: AddWorldMapIconMap: 'showFlag' must be a number (or nil)", 2)
    end

    -- convert to world coordinates
    local xCoord, yCoord, instanceID = HBD:GetWorldCoordinatesFromZone(x, y, uiMapID)
    if not xCoord then return end

    if not worldmapPinRegistry[ref] then
        worldmapPinRegistry[ref] = {}
    end

    worldmapPinRegistry[ref][icon] = true

    local t = GetWorldMapIconData(icon)
    t.instanceID = instanceID
    t.x = xCoord
    t.y = yCoord
    t.uiMapID = uiMapID
    t.worldMapShowFlag = showFlag or 0
    t.frameLevelType = frameLevel

    worldmapProvider:HandlePin(icon, t)
end

--- Remove a worldmap icon
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
-- @param icon Icon Frame
function pins:RemoveWorldMapIcon(ref, icon)
    if not ref or not icon or not worldmapPinRegistry[ref] then return end
    worldmapPinRegistry[ref][icon] = nil
    ForgetWorldMapIcon(icon)
    worldmapProvider:RemovePinByIcon(icon)

    if not privateCanvas then worldmapProvider.forceUpdate = true end
end

--- Remove all worldmap icons belonging to your addon (as tracked by "ref")
-- @param ref Reference to your addon to track the icon under (ie. your "self" or string identifier)
function pins:RemoveAllWorldMapIcons(ref)
    if not ref or not worldmapPinRegistry[ref] then return end
    for icon in pairs(worldmapPinRegistry[ref]) do
        ForgetWorldMapIcon(icon)
    end
    worldmapProvider:RemovePinsByRef(ref)
    wipe(worldmapPinRegistry[ref])

    if not privateCanvas then worldmapProvider.forceUpdate = true end
end

--- Return the angle and distance from the player to the specified pin
-- @param icon icon object (minimap or worldmap)
-- @return angle, distance where angle is in radians and distance in yards
function pins:GetVectorToIcon(icon)
    if not icon then return nil, nil end
    local data = minimapPins[icon] or worldmapPins[icon]
    if not data then return nil, nil end

    local x, y, instance = HBD:GetPlayerWorldPosition()
    if not x or not y or instance ~= data.instanceID then return nil end

    return HBD:GetWorldVector(instance, x, y, data.x, data.y)
end

