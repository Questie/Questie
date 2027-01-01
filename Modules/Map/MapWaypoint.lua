---@class MapWaypoint
local MapWaypoint = QuestieLoader:CreateModule("MapWaypoint")

-- Forever's WorldMapMixin:GamepadTryPlaceWaypoint uses the canvas cursor. Questie pins retain
-- their source map and percent coordinates even on a continent or a stitched world map.
-- Era, TBC, Titan, Cata and Mists have no controller map. Only Forever loads this module.
---@type UiMapPoint?
local placed

---@param point UiMapPoint?
---@param other UiMapPoint?
local function _SamePoint(point, other)
    if not point or not other then return point == other end
    -- The client stores normalized coordinates as floats.
    return point.uiMapID == other.uiMapID and math.abs(point.position.x - other.position.x) < 0.000001
        and math.abs(point.position.y - other.position.y) < 0.000001
end

---@param icon IconFrame
---@return boolean
function MapWaypoint.CanPlace(icon)
    return icon.UiMapID ~= nil and icon.x ~= nil and icon.y ~= nil
        and icon.x >= 0 and icon.x <= 100 and icon.y >= 0 and icon.y <= 100
        and not C_GameRules.IsGameRuleActive(Enum.GameRule.WorldMapTrackingPinDisabled)
        and C_Map.CanSetUserWaypointOnMap(icon.UiMapID)
end

---@class MapWaypointChoice
---@field action "set"|"replace"|"clear"
---@field previous UiMapPoint?
---@field target UiMapPoint

---Snapshot the user's existing marker too. A replacement confirmation applies only to that point.
---@param icon IconFrame
---@return MapWaypointChoice?
function MapWaypoint.Offer(icon)
    if not MapWaypoint.CanPlace(icon) then return end
    local point = UiMapPoint.CreateFromCoordinates(icon.UiMapID, icon.x / 100, icon.y / 100)
    local current = C_Map.GetUserWaypoint()
    if not _SamePoint(placed, current) then placed = nil end
    if _SamePoint(point, current) then
        if not placed then return end
        return {action = "clear", target = point, previous = current}
    end
    return {action = current and "replace" or "set", target = point, previous = current}
end

---@param choice MapWaypointChoice
---@param icon IconFrame
---@return boolean
function MapWaypoint.Apply(choice, icon)
    if InCombatLockdown() then return false end
    local live = MapWaypoint.Offer(icon)
    if not live or live.action ~= choice.action or not _SamePoint(live.target, choice.target)
        or not _SamePoint(live.previous, choice.previous) then return false end
    if live.action == "clear" then
        C_Map.ClearUserWaypoint()
        placed = nil
        return not C_Map.GetUserWaypoint()
    end
    if not C_Map.SetUserWaypoint(live.target) then return false end
    placed = live.target
    return true
end
