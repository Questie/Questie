-- luacheck: read globals issecretvalue
---Hover for what Questie draws on the world map's canvas beneath its icons: quest areas and patrol
---paths. Each drawing feature adds a layer and keeps its own drawing. One poller reads the cursor
---while the map is open and offers it to the layers top down: a layer drawn above another wins the
---cursor over it, as everything with mouse focus above the map, such as Questie's icons, Blizzard's
---pins and other UI, wins over every layer. Nothing here takes mouse input or calls protected API.
---@class WorldMapLayers
local WorldMapLayers = QuestieLoader:CreateModule("WorldMapLayers")

---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@alias WorldMapLayerName "areas"|"paths"

---Where the cursor is on the world map's canvas. A fresh table for each offer.
---@class WorldMapCursor
---@field mapId number The shown map. A layer hovers only what it drew for this map.
---@field x number Canvas units right of the canvas's left edge.
---@field y number Canvas units below its top edge.
---@field width number The canvas's size in canvas units: x / width * 100 is map percent.
---@field height number
---@field scale number The canvas's zoom. A reach measured on screen, in map UI units, is that many canvas units divided by scale.

---One kind of drawing on the world map. The stack only orders the layers and hovers them. It offers
---the cursor only while nothing covers the map and the gamepad UI is off. After Invalidate the layer
---always gets a fresh result, including nil if something else has the cursor.
---@class WorldMapLayer
---@field Hover fun(cursor: WorldMapCursor?, focus: ScriptRegion?): boolean Return true to claim the cursor. A covering frame supplies focus in place of coordinates.

-- Below Questie's icons, which draw from 2016 up, or in a block of their own below Blizzard's quest pins
-- (QuestieMap.utils.SetDrawOrder).
local PATHS_LEVEL = 2015

-- The layers, bottom to top. Each draws above the ones before it and wins the cursor over them, so
-- draw order and hover order both come from this table. A new drawing feature adds one row.
---@type {name: WorldMapLayerName, FrameLevels: fun(): number, number}[]
local LAYER_ORDER = {
    -- From Blizzard's own level for quest areas, 2004 on Era and 2007 on Forever, where more pin types
    -- come first, to the end of its debug pins' levels: every client registers those, with only map
    -- highlights and scenario areas between, right above quest areas and below the first pins areas must
    -- not cover. Overlapping areas stack in these levels. Read, never written: inserting a level type
    -- would taint Blizzard's pins (docs/map-frame-levels.md). A client without debug levels answers
    -- 2000 for them, leaving the quest area level alone.
    {name = "areas", FrameLevels = function()
        local levels = WorldMapFrame:GetPinFrameLevelsManager()
        local first = levels:GetValidFrameLevel("PIN_FRAME_LEVEL_QUEST_BLOB")
        local debugEnd = levels:GetFrameLevelStart("PIN_FRAME_LEVEL_DEBUG") + levels:GetFrameLevelRange("PIN_FRAME_LEVEL_DEBUG") - 1
        return first, math.max(first, math.min(debugEnd, PATHS_LEVEL - 1))
    end},
    {name = "paths", FrameLevels = function() return PATHS_LEVEL, PATHS_LEVEL end},
}

---@class WorldMapLayerState
---@field name WorldMapLayerName
---@field layer WorldMapLayer
---@field needsHover boolean A layer that drew or had the cursor gets one result even if the cursor is now blocked.
---@field failed boolean Its Hover threw; it is skipped until its next Invalidate.
---@field reported boolean Its first failure was reported; later ones stay quiet, as it may fail on every redraw.

---@type table<WorldMapLayerName, WorldMapLayerState>
local states = {}
---@type Frame?
local poller
-- The normalized cursor and the zoom at the last offer; nil off the canvas.
local lastX, lastY, lastScale, lastFocus
-- A layer drew anew, or the map opened: offer the cursor again even though it is still.
local dirty = true

---@param value any
---@return boolean
local function _IsFinite(value)
    return type(value) == "number" and value > -math.huge and value < math.huge
end

-- Cursor

---The cursor in canvas units, or nil while nothing drawn may hover.
---@param x number Normalized.
---@param y number
---@param scale number
---@return WorldMapCursor?, ScriptRegion?
local function _Cursor(x, y, scale)
    -- The gamepad cursor is not the mouse's, and GameTooltip from per-frame code taints the gamepad UI.
    if QuestieCompat.IsGamepadUIEnabled() then return nil end
    -- Paths and areas take no mouse input: only the bare map lets them hover.
    local focus = QuestieCompat.GetMouseFocus()
    if focus ~= WorldMapFrame.ScrollContainer then return nil, focus end
    local canvas = WorldMapFrame:GetCanvas()
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    if not (width > 0 and height > 0) then return nil end
    return {mapId = WorldMapFrame:GetMapID(), x = x * width, y = y * height, width = width, height = height, scale = scale}
end

-- Dispatch

---@param state WorldMapLayerState
---@param cursor WorldMapCursor?
---@param focus? ScriptRegion
---@return boolean claimed
local function _Hover(state, cursor, focus)
    local ok, hovered = pcall(state.layer.Hover, cursor, focus)
    if ok then return hovered == true end
    if not state.reported then
        state.reported = true
        Questie.Error("World map " .. state.name .. " hover failed:", hovered)
    end
    state.failed, state.needsHover = true, false
    pcall(state.layer.Hover, nil)
    return false
end

---Offer the cursor top down. A blocked layer gets nil once after drawing or losing the cursor.
---@param cursor WorldMapCursor?
---@param focus? ScriptRegion
local function _Offer(cursor, focus)
    local focusChanged = focus ~= lastFocus
    lastFocus = focus
    local claimed = false
    for i = #LAYER_ORDER, 1, -1 do
        local state = states[LAYER_ORDER[i].name]
        if state and not state.failed then
            if cursor and not claimed then
                state.needsHover = true
                claimed = _Hover(state, cursor)
            elseif state.needsHover or focusChanged then
                state.needsHover = false
                _Hover(state, nil, focus)
            end
        end
    end
end

-- Poller
-- One frame on the canvas runs while the map is open. It offers the cursor only when it moved, the
-- zoom changed, or a layer drew anew; UI appearing over a still cursor is noticed on its next move.

local function _Poll()
    local x, y, scale
    -- Blizzard clamps the normalized position to the canvas edges, so the canvas itself must be under the cursor.
    if WorldMapFrame:GetCanvas():IsMouseOver() then
        x, y = WorldMapFrame.ScrollContainer:GetNormalizedCursorPosition()
        -- Secret values cannot even be compared; a canvas not laid out yet normalizes to NaN or infinity.
        if (issecretvalue and (issecretvalue(x) or issecretvalue(y))) or not (_IsFinite(x) and _IsFinite(y)) then
            x, y = nil, nil
        end
        scale = WorldMapFrame.ScrollContainer:GetCanvasScale()
    end
    if not dirty and x == lastX and y == lastY and scale == lastScale then return end
    dirty, lastX, lastY, lastScale = false, x, y, scale
    if x then _Offer(_Cursor(x, y, scale)) else _Offer(nil) end
end

---Ends every hover and forgets the cursor, so the next poll offers it afresh.
local function _EndAll()
    _Offer(nil)
    lastX, lastY, lastScale, dirty = nil, nil, nil, true
end

local function _OnUpdate()
    local ok, err = pcall(_Poll)
    if ok then return end
    -- Polling stops until the map opens again; the hovers it started end now.
    Questie.Error("World map hover failed:", err)
    poller:SetScript("OnUpdate", nil)
    pcall(_EndAll)
end

local function _CreatePoller()
    poller = CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())
    poller:SetScript("OnUpdate", _OnUpdate)
    -- Closing the map ends every hover; opening it offers the cursor afresh, also after an error.
    poller:SetScript("OnHide", function() pcall(_EndAll) end)
    poller:SetScript("OnShow", function() poller:SetScript("OnUpdate", _OnUpdate) end)
end

---@param name WorldMapLayerName
---@return {name: WorldMapLayerName, FrameLevels: fun(): number, number}
local function _Row(name)
    for _, row in ipairs(LAYER_ORDER) do
        if row.name == name then return row end
    end
    error("WorldMapLayers: unknown layer " .. tostring(name))
end

---Adds a feature's layer at its place in the stack; hover starts with the next frame the map is open.
---@param name WorldMapLayerName
---@param layer WorldMapLayer
function WorldMapLayers.AddLayer(name, layer)
    _Row(name)
    states[name] = {name = name, layer = layer, needsHover = false, failed = false, reported = false}
    dirty = true
    if not poller then _CreatePoller() end
end

---The layer's drawing changed, so what lies under a still cursor may have too: offer the cursor again
---on the next frame. A layer whose Hover failed is offered it again from then on.
---@param name WorldMapLayerName
function WorldMapLayers.Invalidate(name)
    _Row(name)
    local state = states[name]
    if state then state.failed, state.needsHover = false, true end
    dirty = true
end

---The frame levels the layer's drawings use, so it draws in the order it hovers: every layer's lie
---below the next one's.
---@param name WorldMapLayerName
---@return number first
---@return number last The same as first for a layer drawn at one level.
function WorldMapLayers.FrameLevels(name)
    return _Row(name).FrameLevels()
end
