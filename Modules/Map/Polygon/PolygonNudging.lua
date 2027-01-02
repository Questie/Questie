---@class PolygonNudging
local PolygonNudging = QuestieLoader:CreateModule("PolygonNudging")

---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

---@class PolygonNudgeItem
---@field key string Stable quest/objective/map/location identity, never a pooled frame name.
---@field uiMapId number Original UI map; projections never combine different map coordinates.
---@field x number Original zone percentage, not a screen position.
---@field y number Original zone percentage.
---@field width number Base configured icon width in icon units, without map-type scaling or tracker animation.
---@field share string? Items in one group with the same share look identical and take one slot, overlapping exactly.
---@field marker PolygonMarker? Owner during the one-time world-map placement.

local MAP_TOLERANCE = 0.01 -- Percentage points; normalized equivalent is 0.0001.
local SPACING_FACTOR = 0.7 -- Slight overlap keeps related markers visually connected.
---@class PolygonNudgeLayout
local Layout = {}
Layout.__index = Layout

local function _IsFinite(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

---Groups almost-identical original locations and assigns stable horizontal slots.
---Only membership, coordinates, or configured widths affect this result. Zoom, viewport,
---neighboring hitboxes, and visibility are intentionally not layout inputs.
---@param items PolygonNudgeItem[]
---@return table<string, number> offsets Horizontal displacement in icon units.
function PolygonNudging.Calculate(items)
    -- Stable identities determine both the group seeds and the left-to-right order.
    local orderedItems = {}
    for _, item in ipairs(items) do
        if type(item.key) == "string" and _IsFinite(item.uiMapId) and _IsFinite(item.x) and _IsFinite(item.y)
            and item.x >= 0 and item.x <= 100 and item.y >= 0 and item.y <= 100
            and _IsFinite(item.width) and item.width > 0 and (item.share == nil or type(item.share) == "string") then
            orderedItems[#orderedItems + 1] = item
        end
    end
    table.sort(orderedItems, function(a, b) return a.key < b.key end)

    -- The first stable identity is the seed. Comparing only with seeds prevents
    -- near-location chains from gradually collecting otherwise unrelated markers.
    local groups = {}
    for _, item in ipairs(orderedItems) do
        local group
        for _, candidate in ipairs(groups) do
            local seed = candidate.items[1]
            if item.uiMapId == seed.uiMapId and math.abs(item.x - seed.x) <= MAP_TOLERANCE
                and math.abs(item.y - seed.y) <= MAP_TOLERANCE then
                local dx, dy = item.x - seed.x, item.y - seed.y
                if dx * dx + dy * dy <= MAP_TOLERANCE^2 + 1e-12 then
                    group = candidate
                    break
                end
            end
        end
        if not group then
            group = {items = {}, widestIconWidth = 0}
            groups[#groups + 1] = group
        end
        group.items[#group.items + 1] = item
        group.widestIconWidth = math.max(group.widestIconWidth, item.width)
    end

    -- Center each stack on its original location, using the widest configured icon. Identical
    -- items share a slot: overlapping them hides nothing, while separate slots would suggest
    -- markers that differ.
    local offsets = {}
    for _, group in ipairs(groups) do
        local slots, slotOf, itemSlots = 0, {}, {}
        for index, item in ipairs(group.items) do
            local slot = item.share and slotOf[item.share]
            if not slot then
                slots = slots + 1
                slot = slots
                if item.share then slotOf[item.share] = slot end
            end
            itemSlots[index] = slot
        end
        local spacing = group.widestIconWidth * SPACING_FACTOR
        local centerSlot = (slots + 1) / 2
        for index, item in ipairs(group.items) do
            offsets[item.key] = (itemSlots[index] - centerSlot) * spacing
        end
    end
    return offsets
end

---Owns the initial choice of marker position and the horizontal offsets.
---@param place fun(frame: IconFrame, twin: IconFrame?, x: number, y: number)
---@return PolygonNudgeLayout
function PolygonNudging.New(place)
    return setmetatable({owned = {}, offsets = {}, enabled = true, place = place}, Layout)
end

local function _Key(marker)
    local frame = marker.frame
    return string.format("%010d:%04d:%06d:%.12f:%.12f", marker.entry.quest.Id, frame.data.ObjectiveIndex, frame.UiMapID, frame.x, frame.y)
end

-- Compare configured icon sizes at a full-zone view. Keep hidden and queued neighbors
-- in the layout so showing them later cannot displace an established marker.
local function _Crowded(item, position, items, width, height)
    for _, other in ipairs(items) do
        if other ~= item and other.uiMapId == item.uiMapId then
            local gap = (item.width + other.width) / 2
            if math.abs(other.x - position.x) * width < gap and math.abs(other.y - position.y) * height < gap then return true end
        end
    end
    return false
end

local function _ChoosePositions(pending, items, map, place)
    local width, height = map.ScrollContainer:GetSize()
    if width <= 0 or height <= 0 then return end
    local units = 100 * map:GetGlobalPinScale()
    width, height = width / units, height / units

    -- All primary spots are reserved. Give competing alternatives stable priority.
    table.sort(pending, function(a, b) return a.key < b.key end)
    for _, item in ipairs(pending) do
        local marker = item.marker
        local frame, alternate = marker.frame, marker.cluster.alternate
        marker.positionChosen = true
        if _Crowded(item, item, items, width, height) and not _Crowded(item, alternate, items, width, height) then
            local cluster = marker.cluster
            cluster.x, cluster.y = alternate.x, alternate.y
            local twin
            if not cluster.isObject then twin = frame.minimapTwin end
            place(frame, twin, cluster.x, cluster.y)
            item.x, item.y, item.key = frame.x, frame.y, _Key(marker)
        end
    end
end

---Replaces marker membership and reapplies offsets; unchanged signatures skip regrouping.
---Callers include hidden/offscreen/queued members so visibility alone cannot change slots.
---Configured width never reads the icon's zoomed or animated native dimensions.
---@param markers PolygonMarker[]
---@param iconScale number Questie's configured world-map icon scale.
---@param map? table World map, used only for the initial fit of new markers.
function Layout:Update(markers, iconScale, map)
    -- Gather original locations and configured widths, not current screen bounds.
    local items = {}
    local pending
    for _, marker in ipairs(markers) do
        local frame = marker.frame
        local data = frame.data
        -- Preference setters rescale before writing the new setting. The deferred
        -- refresh reads the current getter, not IconScale cached during that rescale.
        local configuredScale = type(data.GetIconScale) == "function" and data:GetIconScale() or nil
        if not _IsFinite(configuredScale) or configuredScale <= 0 then configuredScale = data.IconScale end
        if not _IsFinite(configuredScale) or configuredScale <= 0 then configuredScale = 1 end
        local width = 16 * configuredScale * iconScale
        if _IsFinite(width) and width > 0 and _IsFinite(frame.UiMapID) and _IsFinite(frame.x) and _IsFinite(frame.y)
            and frame.x >= 0 and frame.x <= 100 and frame.y >= 0 and frame.y <= 100 then
            -- A marker with an area needs its own slot for hovering and clicking. Markers without
            -- one, of the same quest and icon, look identical and may overlap.
            local cluster = marker.cluster
            local share
            if not (cluster and cluster.outline) then
                share = string.format("%d:%s", marker.entry.quest.Id, tostring(data.Icon))
            end
            local item = {key = _Key(marker), uiMapId = frame.UiMapID, x = frame.x, y = frame.y,
                width = width, share = share, marker = marker}
            items[#items + 1] = item
            if map and cluster and cluster.alternate and not marker.positionChosen then
                pending = pending or {}
                pending[#pending + 1] = item
            end
        end
    end
    if pending then _ChoosePositions(pending, items, map, self.place) end

    local currentOwnership, signatureParts = {}, {}
    for i, item in ipairs(items) do
        currentOwnership[item.marker.frame] = {marker = item.marker, key = item.key}
        signatureParts[i] = table.concat({item.key, item.width, item.share or ""}, ":")
    end

    -- Regroup only when identity, original coordinates, or configured size changes.
    table.sort(signatureParts)
    local nextSignature = table.concat(signatureParts, "|")
    if self.signature ~= nextSignature then
        self.offsets = PolygonNudging.Calculate(items)
        self.signature = nextSignature
    end
    -- Remove stale ownership before applying offsets to current pooled frames.
    for frame, state in pairs(self.owned) do
        if not currentOwnership[frame] or currentOwnership[frame].marker ~= state.marker then
            self:Remove(frame)
        end
    end
    self.owned = currentOwnership
    for frame, state in pairs(currentOwnership) do
        state.offset = self.offsets[state.key]
        self:Apply(frame)
    end
end

---The shared layer scales each button, so its slot and width already use the same units.
---@param frame IconFrame
function Layout:Apply(frame)
    local state = self.owned[frame]
    if not state or frame.polygonMarker ~= state.marker then return end
    HBDPins.SetWorldMapIconOffset(frame, self.enabled and state.offset or nil)
end

function Layout:Reapply()
    for frame in pairs(self.owned) do self:Apply(frame) end
end

-- Disabling recenters child anchors but retains membership and cached slots for the next show.
function Layout:SetEnabled(enabled)
    if self.enabled == enabled then return end
    self.enabled = enabled
    self:Reapply()
end

---Clear the offset before pooling, without touching a button already assigned to another marker.
---@param frame IconFrame
function Layout:Remove(frame)
    local state = self.owned[frame]
    if state and frame.polygonMarker == state.marker then
        HBDPins.SetWorldMapIconOffset(frame, nil)
    end
    self.owned[frame] = nil
end

function Layout:Clear()
    for frame in pairs(self.owned) do self:Remove(frame) end
    self.signature, self.offsets = nil, {}
end
