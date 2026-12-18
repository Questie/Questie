---@class GamepadMapSelection
local GamepadMapSelection = QuestieLoader:CreateModule("GamepadMapSelection")

---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

-- Blizzard's gamepad cursor can't see Questie pins (see HBDHooks). Match its hit radius in cursor units.
local MAX_DISTANCE_SQUARED = 12 * 12

---@class GamepadMapMarker
---@field key string
---@field icon IconFrame Closest spawn for this marker in the current scan.
---@field distance number Squared distance in cursor units.

---@type GamepadMapMarker[]
local markers = {}
---@type table<string, GamepadMapMarker>
local byKey = {}
---@type string? Only an explicit cycle persists across scans.
local selectedKey

---@param icon IconFrame
---@param cursorX number
---@param cursorY number
---@param cursorScale number
---@return number? distanceSquared Only for visible icons inside the crosshair.
local function _HitDistance(icon, cursorX, cursorY, cursorScale)
    if not icon.data or icon.hidden or not icon:IsVisible() or select(4, icon.texture:GetVertexColor()) <= 0 then return end
    local x, y = icon:GetCenter()
    if not x then return end

    -- Forever's scroll controller reads SoftCursor:GetRect(). GetCenter uses the icon's own scaled units.
    local scale = icon:GetEffectiveScale() / cursorScale
    local dx, dy = x * scale - cursorX, y * scale - cursorY
    local distance = dx * dx + dy * dy
    if distance <= MAX_DISTANCE_SQUARED then return distance end
end

-- PopulateObjective draws several spawns for one objective. Special objectives arrive with
-- ObjectiveIndex zero and can share a RealObjectiveIndex for completion. Their own Index
-- distinguishes the steps and survives replacement of the pooled icon.
---@param data IconData
---@return string
local function _MarkerKey(data)
    local objective = data.ObjectiveData
    local index = data.ObjectiveIndex
    if objective and (not index or index == 0) then
        index = objective.Index or objective.RealObjectiveIndex
    end
    return tostring(data.Id) .. ":" .. tostring(data.Type) .. ":" .. (index or 0)
end

local function _ClearMarkers()
    for i = #markers, 1, -1 do
        byKey[markers[i].key] = nil
        markers[i] = nil
    end
end

---Release the last scan and its explicit choice when the map changes or another window takes focus.
function GamepadMapSelection.Reset()
    selectedKey = nil
    _ClearMarkers()
end

---@param a GamepadMapMarker
---@param b GamepadMapMarker
local function _ByKey(a, b)
    return a.key < b.key
end

---Rescan before drawing or acting. A closer townsfolk pin takes priority even after cycling.
---@return IconFrame? icon Nil over empty space.
---@return integer position One-based in the cycle, zero for manual pins or empty space.
---@return integer count Number of choices, zero when there is no quest selection.
function GamepadMapSelection.Find()
    _ClearMarkers()
    local cursorX, cursorY = WorldMapFrame.ScrollContainer:GetGamepadCursorPosition()
    local cursorScale = SoftCursor:GetEffectiveScale()
    local manual, manualDistance
    for icon in HBDPins.EnumerateWorldMapIcons() do
        local distance = _HitDistance(icon, cursorX, cursorY, cursorScale)
        if distance and icon.data.Type == "manual" then
            if not manualDistance or distance < manualDistance then manual, manualDistance = icon, distance end
        elseif distance then
            local key = _MarkerKey(icon.data)
            local marker = byKey[key]
            if not marker then
                marker = {key = key, icon = icon, distance = distance}
                byKey[key] = marker
                markers[#markers + 1] = marker
            elseif distance < marker.distance then
                marker.icon, marker.distance = icon, distance
            end
        end
    end

    -- Stable order breaks ties and keeps small cursor movements from reordering the cycle.
    if #markers > 1 then table.sort(markers, _ByKey) end
    local nearest, selected
    for i, marker in ipairs(markers) do
        if marker.key == selectedKey then selected = i end
        if not nearest or marker.distance < markers[nearest].distance then nearest = i end
    end
    if not nearest or (manualDistance and manualDistance < markers[nearest].distance) then
        GamepadMapSelection.Reset()
        return manual, 0, 0
    end
    if not selected then selectedKey = nil end
    local position = selected or nearest
    return markers[position].icon, position, #markers
end

---Advance within the scan that just validated the press, wrapping at the last marker.
---@param position integer Current quest position returned by Find.
---@return IconFrame icon
---@return integer position
---@return integer count
function GamepadMapSelection.Cycle(position)
    local nextPosition = position % #markers + 1
    local marker = markers[nextPosition]
    selectedKey = marker.key
    return marker.icon, nextPosition, #markers
end
