---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

local function _IsFinite(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

local function _IsMapId(value)
    return _IsFinite(value) and value > 0 and value % 1 == 0
end

---Place a zone's icons in a rectangle on one destination map. The latest call for this pair wins until cleared or UI reload.
---@param sourceMapId number @Original UI map ID of the icons.
---@param destinationMapId number @UI map ID where the rectangle applies.
---@param left number @Left edge in normalized destination coordinates.
---@param top number @Top edge in normalized destination coordinates, increasing downwards.
---@param width number @Positive fraction of the destination width.
---@param height number @Positive fraction of the destination height.
---@return boolean @True if accepted. Existing icons update together on the next frame.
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
---@param sourceMapId number
---@param destinationMapId number
---@return boolean @True if a transform was removed.
function Questie.API.ClearWorldMapZoneTransform(sourceMapId, destinationMapId)
    if not Questie.API.isReady then return false end
    if not _IsMapId(sourceMapId) or not _IsMapId(destinationMapId) then
        error("Questie.API.ClearWorldMapZoneTransform: map IDs must be positive integers", 2)
    end
    return HBDPins.SetWorldMapZoneTransform(sourceMapId, destinationMapId)
end
