---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")
---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")

---Check for secret values before comparing them. The strict bounds also reject NaN and both infinities.
---@param value any
---@return boolean
local function _IsFinite(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

---Validate the ID format here. HBD checks whether it has map data for this client.
---@param value any
---@return boolean
local function _IsMapId(value)
    return _IsFinite(value) and value > 0 and value % 1 == 0
end

---Place a zone's icons in a rectangle on one destination map. The latest call for this pair wins until cleared or UI reload.
---@param sourceMapId UiMapId @UI map ID used when registering the icons.
---@param destinationMapId UiMapId @UI map ID where the rectangle applies.
---@param left number @Left edge in normalized destination coordinates.
---@param top number @Top edge in normalized destination coordinates, increasing downwards.
---@param width number @Positive fraction of the destination width.
---@param height number @Positive fraction of the destination height.
---@return boolean @False before Questie is ready or for unknown maps. Existing icons on the active destination update next frame.
function Questie.API.SetWorldMapZoneTransform(sourceMapId, destinationMapId, left, top, width, height)
    if not Questie.API.isReady then return false end
    if not _IsMapId(sourceMapId) or not _IsMapId(destinationMapId) then
        error("Questie.API.SetWorldMapZoneTransform: map IDs must be positive integers", 2)
    end
    if not _IsFinite(left) or not _IsFinite(top) then
        error("Questie.API.SetWorldMapZoneTransform: left and top must be finite numbers", 2)
    end
    if not _IsFinite(width) or not _IsFinite(height) or width <= 0 or height <= 0 then
        error("Questie.API.SetWorldMapZoneTransform: width and height must be positive finite numbers", 2)
    end
    return HBDPins.SetWorldMapZoneTransform(sourceMapId, destinationMapId, left, top, width, height)
end

---Restore Questie's normal projection for this pair, regardless of which addon set the rectangle.
---@param sourceMapId UiMapId @Source zone whose icons should use their original projection.
---@param destinationMapId UiMapId @Only the rectangle on this destination is cleared.
---@return boolean @True if a transform was removed.
function Questie.API.ClearWorldMapZoneTransform(sourceMapId, destinationMapId)
    if not Questie.API.isReady then return false end
    if not _IsMapId(sourceMapId) or not _IsMapId(destinationMapId) then
        error("Questie.API.ClearWorldMapZoneTransform: map IDs must be positive integers", 2)
    end
    return HBDPins.SetWorldMapZoneTransform(sourceMapId, destinationMapId)
end

---Select which projected icon centers to draw on this map. The bounds are inclusive and can extend beyond the map art.
---Changes on the active map share one scan next frame. Leave a margin when panning to avoid a scan on every frame.
---@param mapId UiMapId @Destination UI map ID.
---@param minX number @Left edge in normalized map coordinates.
---@param minY number @Top edge in normalized map coordinates, increasing downwards.
---@param maxX number @Right edge, greater than minX.
---@param maxY number @Bottom edge, greater than minY.
---@return boolean @False before Questie is ready or when the destination map is unknown.
function Questie.API.SetWorldMapViewport(mapId, minX, minY, maxX, maxY)
    if not Questie.API.isReady then return false end
    if not _IsMapId(mapId) then
        error("Questie.API.SetWorldMapViewport: map ID must be a positive integer", 2)
    end
    if not (_IsFinite(minX) and _IsFinite(minY) and _IsFinite(maxX) and _IsFinite(maxY)) then
        error("Questie.API.SetWorldMapViewport: bounds must be finite numbers", 2)
    end
    if minX >= maxX or minY >= maxY then
        error("Questie.API.SetWorldMapViewport: minX and minY must be less than maxX and maxY respectively", 2)
    end
    return HBDPins.SetWorldMapViewport(mapId, minX, minY, maxX, maxY)
end

---Restore the default 0–1 bounds on this map.
---@param mapId UiMapId @Destination map whose viewport should be cleared.
---@return boolean @True if a viewport was removed.
function Questie.API.ClearWorldMapViewport(mapId)
    if not Questie.API.isReady then return false end
    if not _IsMapId(mapId) then
        error("Questie.API.ClearWorldMapViewport: map ID must be a positive integer", 2)
    end
    return HBDPins.SetWorldMapViewport(mapId)
end

---Set the draw order of existing and future world map icons. Each call replaces both bases immediately.
---Invalid levels raise an error once Questie is ready. The minimap is unaffected.
---@param level number? @Integer from 0 to 8992, reserving eight priority levels. Nil resets both bases to 2016.
---@param manualLevel? number @Integer from 0 to level for townsfolk and other manual icons. Defaults to level.
---@return boolean @False before Questie is ready or when clearing an absent override.
function Questie.API.SetWorldMapIconBaseFrameLevel(level, manualLevel)
    if not Questie.API.isReady then return false end
    local maxLevel = QuestieMap.utils.MAX_ICON_BASE_FRAME_LEVEL
    if level ~= nil and (not _IsFinite(level) or level % 1 ~= 0 or level < 0 or level > maxLevel) then
        error("Questie.API.SetWorldMapIconBaseFrameLevel: level must be an integer from 0 to " .. maxLevel, 2)
    end
    -- Questie adds priority offsets to both bases. Keep the highest manual icon below the lowest quest icon.
    if manualLevel ~= nil and (level == nil or not _IsFinite(manualLevel) or manualLevel % 1 ~= 0
        or manualLevel < 0 or manualLevel > level) then
        error("Questie.API.SetWorldMapIconBaseFrameLevel: manualLevel requires level and must be an integer from 0 to level", 2)
    end
    return QuestieMap.SetWorldMapIconBaseFrameLevel(level, manualLevel)
end

---Restore the default world map draw order for both quests and manual icons.
---@return boolean @True if an override was removed.
function Questie.API.ClearWorldMapIconBaseFrameLevel()
    return Questie.API.SetWorldMapIconBaseFrameLevel(nil)
end

---Redirect Questie's world map icon layer onto a custom canvas frame instead of Blizzard's world map canvas.
---@param canvasFrame Frame @Unprotected, non-forbidden frame implementing GetSize and GetScale.
---@param canvasScale? number @Positive finite scale override. Omit to read canvasFrame:GetScale().
---@param zoomPercent? number @Finite zoom percentage (clamped to 0–1). Omit for 0.
---@return boolean @False before Questie is ready.
function Questie.API.SetWorldMapCanvas(canvasFrame, canvasScale, zoomPercent)
    if not Questie.API.isReady then return false end
    if (issecretvalue and issecretvalue(canvasFrame)) or type(canvasFrame) ~= "table" then
        error("Questie.API.SetWorldMapCanvas: canvasFrame must be a Frame with GetSize and GetScale", 2)
    end
    if type(canvasFrame.IsForbidden) == "function" and canvasFrame:IsForbidden() then
        error("Questie.API.SetWorldMapCanvas: canvasFrame must not be forbidden", 2)
    end
    if (C_Widget and C_Widget.IsFrameWidget and not C_Widget.IsFrameWidget(canvasFrame))
        or type(canvasFrame.IsObjectType) ~= "function" or not canvasFrame:IsObjectType("Frame")
        or type(canvasFrame.GetSize) ~= "function" or type(canvasFrame.GetScale) ~= "function" then
        error("Questie.API.SetWorldMapCanvas: canvasFrame must be a Frame with GetSize and GetScale", 2)
    end
    if type(canvasFrame.IsProtected) == "function" and canvasFrame:IsProtected() then
        error("Questie.API.SetWorldMapCanvas: canvasFrame must not be protected", 2)
    end
    if canvasScale ~= nil and (not _IsFinite(canvasScale) or canvasScale <= 0) then
        error("Questie.API.SetWorldMapCanvas: canvasScale must be a positive finite number", 2)
    end
    if zoomPercent ~= nil and not _IsFinite(zoomPercent) then
        error("Questie.API.SetWorldMapCanvas: zoomPercent must be a finite number", 2)
    end
    return HBDPins.SetWorldMapCanvas(canvasFrame, canvasScale, zoomPercent)
end

---Update the scale and zoom inputs for an active custom world map canvas without reparenting the icon layer.
---@param canvasScale? number @Positive finite scale override. Omit to read canvasFrame:GetScale().
---@param zoomPercent? number @Finite zoom percentage (clamped to 0–1). Omit for 0.
---@return boolean @False before Questie is ready or when no custom canvas is set.
function Questie.API.SetWorldMapCanvasScale(canvasScale, zoomPercent)
    if not Questie.API.isReady then return false end
    if canvasScale ~= nil and (not _IsFinite(canvasScale) or canvasScale <= 0) then
        error("Questie.API.SetWorldMapCanvasScale: canvasScale must be a positive finite number", 2)
    end
    if zoomPercent ~= nil and not _IsFinite(zoomPercent) then
        error("Questie.API.SetWorldMapCanvasScale: zoomPercent must be a finite number", 2)
    end
    return HBDPins.SetWorldMapCanvasScale(canvasScale, zoomPercent)
end

---Restore Questie's world map icon layer to Blizzard's default world map canvas.
---@return boolean @False before Questie is ready or when no custom canvas was set.
function Questie.API.ClearWorldMapCanvas()
    if not Questie.API.isReady then return false end
    return HBDPins.ClearWorldMapCanvas()
end
