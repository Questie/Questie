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

---A registration survives map changes. HBD recycles its table when the owner removes the icon.
---@class HBDWorldMapRegistration
---@field instanceID number @World coordinate system shared by the two yard values.
---@field x number @World X in yards.
---@field y number @World Y in yards.
---@field uiMapID UiMapId? @Source zone, absent for AddWorldMapIconWorld.
---@field mapX number? @Original normalized X on the source map. Only valid when uiMapID is set.
---@field mapY number? @Original normalized Y on the source map. Only valid when uiMapID is set.
---@field worldMapShowFlag HereBeDragons-Pins-2.0.WorldMapShowFlag
---@field layerX number? @Normalized distance from the left edge, valid only while placed.
---@field layerY number? @Normalized distance from the top edge, valid only while placed.

---Blizzard owns this canvas-sized pin. Questie owns the individual buttons parented to it.
---@class HBDWorldMapLayer : Frame
---@field GetMap fun(self: HBDWorldMapLayer): table @The owning map canvas while acquired.

-- QuestieLoader exposes module fields to other addons. Only this file maintains these three indexes.
---@type table<IconFrame, HBDWorldMapRegistration>
local worldmapPins = {}        -- icon -> registration, including icons outside the current map
---@type table<string|table, table<IconFrame, boolean>>
local worldmapPinRegistry = {} -- owner -> set of registered icons
---@type table<IconFrame, HBDWorldMapLayer>
local worldmapIconPins = {}    -- placed icon -> shared layer

pins.worldmapProvider     = CreateFromMixins(MapCanvasDataProviderMixin)
pins.worldmapProviderPin  = CreateFromMixins(MapCanvasPinMixin)

-- Questie modification: every addon's world map pins share WorldMapFrame.pinPools, keyed by template name.
-- Naming the template after the loading addon keeps pins apart from addons that copied an earlier version of
-- this file. A copy of this version still registers into Questie's module, so embed upstream HereBeDragons.
local addonName = ... or "Questie" -- the test runner loads files without the addon name
local WORLDMAP_PIN_TEMPLATE = addonName .. "-WorldMapLayer"
pins.worldmapPinTemplate  = WORLDMAP_PIN_TEMPLATE

-- new frame pools in WoW 11.x
local worldmapPinsPool
if CreateUnsecuredRegionPoolInstance then
    worldmapPinsPool = CreateUnsecuredRegionPoolInstance(WORLDMAP_PIN_TEMPLATE)
else
    worldmapPinsPool = CreateFramePool("FRAME")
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

local worldmapProvider    = pins.worldmapProvider
local worldmapProviderPin = pins.worldmapProviderPin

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

-- setup pin pool
worldmapPinsPool.parent = WorldMapFrame:GetCanvas()
worldmapPinsPool.createFunc = function()
    local frame = CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())
    frame:SetSize(1, 1)
    return Mixin(frame, worldmapProviderPin)
end
worldmapPinsPool.resetFunc = function(pinPool, pin)
    pin:Hide()
    pin:ClearAllPoints()
    pin:OnReleased()

    pin.pinTemplate = nil
    pin.owningMap = nil
end

-- pre-11.x func names
worldmapPinsPool.creationFunc = worldmapPinsPool.createFunc
worldmapPinsPool.resetterFunc = worldmapPinsPool.resetFunc

-- register pin pool with the world map
WorldMapFrame.pinPools[WORLDMAP_PIN_TEMPLATE] = worldmapPinsPool

-- Like Blizzard's MapExplorationDataProvider on Era, TBC, Titan, Cata, Mists and Forever, one pin
-- spans the canvas. Only its children change size with zoom. The canvas handles panning and clipping.
---@type HBDWorldMapLayer?
local layer
local layoutWidth, layoutHeight, iconScale
---@type Frame?
local customCanvas
---@type number?
local customCanvasScale
---@type number?
local customZoomPercent

local function _IsFiniteNumber(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

---Anchor a placed button using its last projection. The offsets must account for the button's own scale.
---@param icon IconFrame
---@param data HBDWorldMapRegistration
local function _PositionIcon(icon, data)
    -- On the layer each button has just one CENTER anchor. SetPoint replaces its offsets in the child's scaled units.
    icon:SetPoint("CENTER", layer, "TOPLEFT", data.layerX * layoutWidth / iconScale, -data.layerY * layoutHeight / iconScale)
end

---Both scale and canvas-size callbacks reach this function. Skip the second pass if the layout already matches.
---@param self HBDWorldMapLayer
local function _LayoutIcons(self)
    local map = self:GetMap()
    local width, height, zoom, canvasScale, globalPinScale
    if customCanvas then
        width, height = customCanvas:GetSize()
        if not _IsFiniteNumber(width) then width = 0 end
        if not _IsFiniteNumber(height) then height = 0 end
        zoom = customZoomPercent or 0
        canvasScale = customCanvasScale or customCanvas:GetScale()
        if not _IsFiniteNumber(canvasScale) or canvasScale <= 0 then
            canvasScale = 1
        end
        globalPinScale = map and map.GetGlobalPinScale and map:GetGlobalPinScale() or 1
    else
        width, height = map:GetCanvas():GetSize()
        -- At login HBD can place icons before the first SetMapID creates the canvas zoom levels.
        zoom = map.ScrollContainer.zoomLevels and map:GetCanvasZoomPercent() or 0
        canvasScale = map:GetCanvasScale()
        globalPinScale = map:GetGlobalPinScale()
    end
    -- MapCanvasPinMixin.ApplyCurrentScale with SetScalingLimits(1, 1.0, 1.2) on all six clients.
    local scale = (1 + 0.2 * math.min(1, math.max(0, zoom))) / canvasScale * globalPinScale
    local scaleChanged = scale ~= iconScale
    if not scaleChanged and width == layoutWidth and height == layoutHeight then
        return
    end
    layoutWidth, layoutHeight, iconScale = width, height, scale
    for icon in pairs(worldmapIconPins) do
        if scaleChanged then
            icon:SetScale(scale)
        end
        _PositionIcon(icon, worldmapPins[icon])
    end
end

---Detach one button without releasing the shared pin or changing its owner's registration.
---@param icon IconFrame
local function _ReleaseIcon(icon)
    worldmapIconPins[icon] = nil
    icon:Hide()
    icon:ClearAllPoints()
    icon:SetParent(UIParent)
    icon:SetScale(1) -- The frame pool can next lend this button to the minimap.
end

-- provider base API
---Iterate icons placed on the current map. Each consumer decides whether hidden or faded icons count.
---@return fun(state: table<IconFrame, HBDWorldMapLayer>, previous?: IconFrame): IconFrame?, HBDWorldMapLayer?
---@return table<IconFrame, HBDWorldMapLayer> state @Live placement index. Treat it as read-only.
---@return nil initialKey
function pins.EnumerateWorldMapIcons()
    return pairs(worldmapIconPins)
end

---Iterate world map buttons and their registration data, including buttons outside the current viewport.
---@return fun(state: table<IconFrame, HBDWorldMapRegistration>, previous?: IconFrame): IconFrame?, HBDWorldMapRegistration?
---@return table<IconFrame, HBDWorldMapRegistration> state @Live registration index. Do not retain recycled entries.
---@return nil initialKey
function pins.EnumerateRegisteredWorldMapIcons()
    return pairs(worldmapPins)
end

---Drop placements but keep registrations so the next refresh can rebuild even on the same map.
function worldmapProvider:RemoveAllData()
    for icon in pairs(worldmapIconPins) do
        _ReleaseIcon(icon)
    end
    self.forceUpdate = true
end

---Look up the button directly. Scanning every pin for each removal made bulk cleanup quadratic.
---@param icon IconFrame
function worldmapProvider:RemovePinByIcon(icon)
    if worldmapIconPins[icon] then
        _ReleaseIcon(icon)
    end
end

---Detach only this owner's buttons. The caller must keep its index intact until this pass finishes.
---@param ref string|table @Owner used when registering the icons.
function worldmapProvider:RemovePinsByRef(ref)
    for icon in pairs(worldmapPinRegistry[ref]) do
        self:RemovePinByIcon(icon)
    end
end

-- A destination can stitch several source zones together. They all share one clipping rectangle.
---@type table<UiMapId, table<UiMapId, {left: number, top: number, width: number, height: number}>>
local transformsByMap = {}
---@type table<UiMapId, {minX: number, minY: number, maxX: number, maxY: number}>
local viewportsByMap = {}
local DEFAULT_VIEWPORT = {minX = 0, minY = 0, maxX = 1, maxY = 1}

local lastUiMapId, lastHideContinents
worldmapProvider.forceUpdate = false

---Read the filter once per batch. Only a full refresh can establish that every icon uses the same inputs.
---Before first open, Forever's MapCanvasMixin:GetMapID can follow the player from A to B and back.
---Projecting even one icon in B invalidates the cached placements for A, including when that icon was clipped.
---@return UiMapId? mapId @On all six clients MapCanvasDataProviderMixin:OnRemoved clears the owning map.
---@return boolean? hideContinents @The provider can refresh before Questie loads its profile.
local function _CurrentProjection()
    local map = worldmapProvider:GetMap()
    local mapId = map and map:GetMapID()
    local profile = Questie and Questie.db and Questie.db.profile
    local hideContinents = profile and profile.hideIconsOnContinents
    if lastUiMapId ~= mapId or lastHideContinents ~= hideContinents then
        worldmapProvider.forceUpdate = true
    end
    return mapId, hideContinents
end

---Project onto the displayed map. A missing map, a visibility rule or an invalid projection yields no point.
---Allow coordinates outside 0–1 here so _UpdateIcon can clip native and transformed points to the same viewport.
---@param icon IconFrame @Direct Azeroth icons carry their original percentage coordinates on the button.
---@param data HBDWorldMapRegistration
---@param uiMapID UiMapId? @Destination map, which may differ from the source zone.
---@param hideContinents boolean? @Suppress continent and Azeroth views.
---@return number? x @Normalized horizontal coordinate from the left.
---@return number? y @Normalized vertical coordinate from the top.
local function _ProjectIcon(icon, data, uiMapID, hideContinents)
    if not uiMapID then return end
    if uiMapID ~= data.uiMapID and data.worldMapShowFlag == HBD_PINS_WORLDMAP_SHOW_CURRENT then return end

    local destination = HBD.mapData[uiMapID]
    if uiMapID == WORLD_MAP_ID then
        if hideContinents then return end
        if data.uiMapID ~= WORLD_MAP_ID and data.worldMapShowFlag ~= HBD_PINS_WORLDMAP_SHOW_WORLD then return end
    elseif not destination or (hideContinents and destination.mapType == Enum.UIMapType.Continent) then
        return
    end

    local zones = transformsByMap[uiMapID]
    local rect = zones and zones[data.uiMapID]
    if rect then
        -- Always start from the source point so replacing a transform cannot compound an earlier offset.
        return rect.left + data.mapX * rect.width, rect.top + data.mapY * rect.height
    end

    if uiMapID == WORLD_MAP_ID then
        -- Coordinates supplied directly on Azeroth cannot round-trip through the instance transform.
        if icon.UiMapID == WORLD_MAP_ID then
            return icon.x / 100, icon.y / 100
        end
        return HBD:GetAzerothWorldMapCoordinatesFromWorld(data.x, data.y, data.instanceID, true)
    end

    -- Only world-coordinate registrations lack a source map. Mapped spawns can also appear in
    -- neighbouring zones, so projection bounds decide visibility regardless of the parent chain.
    if not data.uiMapID then
        local mapType = destination.mapType
        if mapType == Enum.UIMapType.Continent then
            if data.worldMapShowFlag < HBD_PINS_WORLDMAP_SHOW_CONTINENT then return end
        elseif mapType ~= Enum.UIMapType.Zone and mapType ~= Enum.UIMapType.Dungeon and mapType ~= Enum.UIMapType.Micro then
            return
        end
    end

    return HBD:GetZoneCoordinatesFromWorldInstance(data.x, data.y, data.instanceID, uiMapID, true)
end

---Keep at most one placement per button. Re-registering it can move it to a different zone or off the current map.
---@param icon IconFrame
---@param data HBDWorldMapRegistration
---@param mapId UiMapId? @Destination shared by this batch.
---@param hideContinents boolean? @Filter captured with the destination.
---@return boolean? @True when the button just joined the layer.
local function _UpdateIcon(icon, data, mapId, hideContinents)
    local x, y = _ProjectIcon(icon, data, mapId, hideContinents)
    local bounds = viewportsByMap[mapId] or DEFAULT_VIEWPORT
    if not (x and y and x >= bounds.minX and x <= bounds.maxX and y >= bounds.minY and y <= bounds.maxY) then
        worldmapProvider:RemovePinByIcon(icon)
        return
    end
    -- A shared spawn can stay visible from zone to continent to world. Avoid hiding and reparenting it.
    if worldmapIconPins[icon] then
        if data.layerX ~= x or data.layerY ~= y then
            data.layerX, data.layerY = x, y
            _PositionIcon(icon, data)
        end
        return
    end
    if not layer then
        TaintWatch.Note("HBD AcquirePin")
        worldmapProvider:GetMap():AcquirePin(WORLDMAP_PIN_TEMPLATE)
    end
    worldmapIconPins[icon] = layer
    data.layerX, data.layerY = x, y
    icon:SetParent(layer)
    icon:ClearAllPoints() -- A pooled button may still have an anchor other than CENTER.
    icon:SetScale(iconScale)
    _PositionIcon(icon, data)
    icon:Show()
    return true
end

---Keep off-map registrations too, so a later refresh can place them without another draw request.
---@param icon IconFrame
---@param data HBDWorldMapRegistration
local function _RegisterWorldMapIcon(icon, data)
    worldmapPins[icon] = data
    _UpdateIcon(icon, data, _CurrentProjection())
end

-- Map changes and queued draws handle their own sizing. A viewport or transform can reveal icons between those events.
local getMapScale, rescaleIcon
---HBDHooks supplies Questie's sizing rules so HBD can size newly visible buttons without importing QuestieMap.
---@param getScale fun(): number @Read once per refresh that reveals icons.
---@param rescale fun(icon: IconFrame, mapScale: number)
function pins.InitializeWorldMapIconSizing(getScale, rescale)
    getMapScale, rescaleIcon = getScale, rescale
end

-- Viewport changes can bring any registered icon into view. A transform only affects its source zone.
---@class HBDWorldMapRefresh
---@field mapId UiMapId @Destination when the refresh was requested.
---@field all boolean? @A viewport change includes every source, even world-only registrations.
---@field [UiMapId] boolean @Source zones whose transforms changed this frame.

---@type HBDWorldMapRefresh?
local pendingRefresh

---Consume the batch before touching buttons so any changes triggered by their handlers get a fresh batch.
local function _RefreshPlacements()
    local changed = pendingRefresh
    pendingRefresh = nil
    -- Check even a skipped batch. Returning to the cached map must pick up the missed change.
    local mapId, hideContinents = _CurrentProjection()
    if mapId ~= changed.mapId then return end
    local mapScale
    for icon, data in pairs(worldmapPins) do
        if changed.all or changed[data.uiMapID] then
            local added = _UpdateIcon(icon, data, mapId, hideContinents)
            if added and rescaleIcon then
                mapScale = mapScale or getMapScale()
                rescaleIcon(icon, mapScale)
            end
        end
    end
end

---Batch changes for the active destination into one scan next frame. Other maps pick up their settings on entry.
---@param destination UiMapId
---@param source? UiMapId @Omit for a viewport change. It takes precedence over any individual zone changes.
local function _QueueRefresh(destination, source)
    if _CurrentProjection() ~= destination then return end
    if not pendingRefresh then
        C_Timer.After(0, _RefreshPlacements)
    end
    if not pendingRefresh or pendingRefresh.mapId ~= destination then
        pendingRefresh = {mapId = destination}
    end
    if source then
        pendingRefresh[source] = true
    else
        pendingRefresh.all = true
    end
end

---Store a rectangle validated by Questie.API. Omit all four coordinates to restore native projection for this pair.
---@param source UiMapId @Map used to register the icon.
---@param destination UiMapId @Map on which to apply the rectangle.
---@param left? number @Normalized destination X.
---@param top? number @Normalized destination Y, increasing downwards.
---@param width? number @Fraction of the destination width.
---@param height? number @Fraction of the destination height.
---@return boolean @False for an unknown map or when there was no transform to clear.
function pins.SetWorldMapZoneTransform(source, destination, left, top, width, height)
    if not HBD.mapData[source] or (destination ~= WORLD_MAP_ID and not HBD.mapData[destination]) then return false end
    local zones = transformsByMap[destination]
    local old = zones and zones[source]
    if left == nil then
        if not old then return false end
        zones[source] = nil
        if not next(zones) then transformsByMap[destination] = nil end
    else
        if old and old.left == left and old.top == top and old.width == width and old.height == height then return true end
        if not zones then
            zones = {}
            transformsByMap[destination] = zones
        end
        zones[source] = {left = left, top = top, width = width, height = height}
    end

    _QueueRefresh(destination, source)
    return true
end

---Store inclusive destination bounds validated by Questie.API. Omit all four bounds to restore the 0–1 viewport.
---@param mapId UiMapId @Destination map.
---@param minX? number @Normalized left edge.
---@param minY? number @Normalized top edge.
---@param maxX? number @Normalized right edge.
---@param maxY? number @Normalized bottom edge.
---@return boolean @False for an unknown map or when there was no viewport to clear.
function pins.SetWorldMapViewport(mapId, minX, minY, maxX, maxY)
    if mapId ~= WORLD_MAP_ID and not HBD.mapData[mapId] then return false end
    local old = viewportsByMap[mapId]
    if minX == nil then
        if not old then return false end
        viewportsByMap[mapId] = nil
    else
        if old and old.minX == minX and old.minY == minY and old.maxX == maxX and old.maxY == maxY then return true end
        viewportsByMap[mapId] = {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
    end
    _QueueRefresh(mapId)
    return true
end

---Redirect the shared world map pin layer to a custom canvas frame instead of Blizzard's canvas.
---@param canvasFrame Frame @Custom frame whose size and scale drive icon layout.
---@param canvasScale? number @Optional scale override; defaults to canvasFrame:GetScale().
---@param zoomPercent? number @Optional zoom percentage (0–1); defaults to 0.
---@return boolean
function pins.SetWorldMapCanvas(canvasFrame, canvasScale, zoomPercent)
    local changed = customCanvas ~= canvasFrame
    customCanvas = canvasFrame
    customCanvasScale = canvasScale
    customZoomPercent = zoomPercent
    if layer then
        if changed then
            layer:SetParent(canvasFrame)
            layer:ClearAllPoints()
            layer:SetAllPoints(canvasFrame)
        end
        _LayoutIcons(layer)
    end
    return true
end

---Update the scale and zoom inputs for the active custom world map canvas without reparenting.
---@param canvasScale? number @Optional scale override; nil falls back to customCanvas:GetScale().
---@param zoomPercent? number @Optional zoom percentage (0–1); nil defaults to 0.
---@return boolean @False if no custom canvas is currently set.
function pins.SetWorldMapCanvasScale(canvasScale, zoomPercent)
    if not customCanvas then return false end
    customCanvasScale = canvasScale
    customZoomPercent = zoomPercent
    if layer then
        _LayoutIcons(layer)
    end
    return true
end

---Restore the shared world map pin layer to Blizzard's default map canvas.
---@return boolean @False if no custom canvas was set.
function pins.ClearWorldMapCanvas()
    if not customCanvas then return false end
    customCanvas, customCanvasScale, customZoomPercent = nil, nil, nil
    if layer then
        local defaultCanvas = layer:GetMap():GetCanvas()
        layer:SetParent(defaultCanvas)
        layer:ClearAllPoints()
        layer:SetAllPoints(defaultCanvas)
        _LayoutIcons(layer)
    end
    return true
end

---Reproject after a map or continent visibility change, or an explicit invalidation. Zoom and resizing reuse layer coordinates.
---Removal already detaches its buttons. Forcing a refresh there would project every surviving icon on the next map open.
---Callers outside HBD can set the provider's forceUpdate flag to refresh even when the map ID is unchanged.
function worldmapProvider:RefreshAllData()
    -- Retained manual notes can survive a settings reset on the same map.
    local mapId, hideContinents = _CurrentProjection()
    if not self.forceUpdate then return end

    for icon, data in pairs(worldmapPins) do
        _UpdateIcon(icon, data, mapId, hideContinents)
    end
    lastUiMapId, lastHideContinents = mapId, hideContinents
    self.forceUpdate = false
end

-- Map pin base API
---Keep these limits in sync with the scale calculation in _LayoutIcons, which sizes the child buttons.
function worldmapProviderPin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
end

-- Nudging normally reapplies a single point. The layer stays anchored at both corners.
function worldmapProviderPin:ApplyCurrentPosition() end
worldmapProviderPin.ApplyCurrentScale = _LayoutIcons
worldmapProviderPin.OnCanvasSizeChanged = _LayoutIcons

---Anchor the layer to the canvas on acquisition so panning moves every child together.
function worldmapProviderPin:OnAcquired()
    layer = self
    local target = customCanvas or self:GetMap():GetCanvas()
    if self.SetParent then
        self:SetParent(target)
    end
    if self.ClearAllPoints then
        self:ClearAllPoints()
    end
    self:SetAllPoints(target)
    _LayoutIcons(self)
end

---Detach the children before Blizzard returns their shared parent to the pool.
function worldmapProviderPin:OnReleased()
    worldmapProvider:RemoveAllData()
    if self.SetParent and worldmapPinsPool.parent then
        self:SetParent(worldmapPinsPool.parent)
    end
    layer = nil
end

-- hack to avoid in-combat error on 10.1.5
worldmapProviderPin.SetPassThroughButtons = function() end

-- register with the world map
WorldMapFrame:AddDataProvider(worldmapProvider)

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

---Register or move a world map icon using world coordinates. Without a source zone, any eligible map can show it.
---@param ref string|table @Addon instance or identifier used to remove its icons.
---@param icon IconFrame @Reuse this button to update its existing registration.
---@param instanceID number @World coordinate system for x and y.
---@param x number @World X in yards.
---@param y number @World Y in yards.
---@param showFlag? HereBeDragons-Pins-2.0.WorldMapShowFlag @Use the continent or world flag for overview maps.
function pins:AddWorldMapIconWorld(ref, icon, instanceID, x, y, showFlag)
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

    local t = worldmapPins[icon] or newCachedTable()
    t.instanceID = instanceID
    t.x = x
    t.y = y
    t.uiMapID = nil
    t.worldMapShowFlag = showFlag or 0

    _RegisterWorldMapIcon(icon, t)
end

---Register or move a world map icon using coordinates relative to its source map.
---@param ref string|table @Addon instance or identifier used to remove its icons.
---@param icon IconFrame @Reuse this button to update its existing registration.
---@param uiMapID UiMapId @Source map for the coordinate conversion.
---@param x number @Horizontal position from the left (0–1).
---@param y number @Vertical position from the top (0–1).
---@param showFlag? HereBeDragons-Pins-2.0.WorldMapShowFlag @Use HBD_PINS_WORLDMAP_SHOW_CURRENT to restrict it to this map.
function pins:AddWorldMapIconMap(ref, icon, uiMapID, x, y, showFlag)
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

    local t = worldmapPins[icon] or newCachedTable()
    t.instanceID = instanceID
    t.x = xCoord
    t.y = yCoord
    t.uiMapID = uiMapID
    t.mapX, t.mapY = x, y
    t.worldMapShowFlag = showFlag or 0

    _RegisterWorldMapIcon(icon, t)
end

---Remove the registration even if the icon is outside the displayed map.
---@param ref string|table @Owner used when registering the icon.
---@param icon IconFrame @Button to detach from the layer.
function pins:RemoveWorldMapIcon(ref, icon)
    if not ref or not icon or not worldmapPinRegistry[ref] then return end
    worldmapPinRegistry[ref][icon] = nil
    if worldmapPins[icon] then
        recycle(worldmapPins[icon])
        worldmapPins[icon] = nil
    end
    worldmapProvider:RemovePinByIcon(icon)
end

---Remove all of the owner's world map icons, including those outside the displayed map.
---@param ref string|table @Owner used when registering the icons.
function pins:RemoveAllWorldMapIcons(ref)
    if not ref or not worldmapPinRegistry[ref] then return end
    for icon in pairs(worldmapPinRegistry[ref]) do
        recycle(worldmapPins[icon])
        worldmapPins[icon] = nil
    end
    worldmapProvider:RemovePinsByRef(ref)
    wipe(worldmapPinRegistry[ref])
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

