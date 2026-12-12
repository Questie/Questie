-- luacheck: globals QuestiePatternLab UISpecialFrames
---PROTOTYPE, to remove before merging: a window comparing the fill styles side by side on real minimap art,
---drawn by the renderer and images the minimap itself uses. Open it from Map > Blobs. See README.md.
---@class PatternLab
local PatternLab = QuestieLoader:CreateModule("PatternLab")

---@type PolygonRenderer
local PolygonRenderer = QuestieLoader:ImportModule("PolygonRenderer")
---@type PrototypeFillStyles
local FillStyles = QuestieLoader:ImportModule("PrototypeFillStyles")
---@type MinimapCanvas
local MinimapCanvas = QuestieLoader:ImportModule("MinimapCanvas")
---@type ObjectiveColors
local ObjectiveColors = QuestieLoader:ImportModule("ObjectiveColors")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")

-- The minimap's own numbers: area opacity (PolygonMinimap) and the yards across at each outdoor zoom
-- (HereBeDragons-Pins).
local FILL_ALPHA, BORDER_ALPHA = 0.25, 0.75
local YARDS_ACROSS = {[0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3}

local ROWS, COLUMNS, GAP, ROW_HEADER, TOP, LIST_WIDTH, LINE = 3, 4, 8, 20, 66, 264, 15
local IMAGE_YARDS = 2 * 1600 / 3 -- Every terrain image spans two minimap tiles.
local TERRAINS = {"duskwood", "elwynn", "westfall", "dunmorogh", "burningsteppes", "barrens", "tanaris", "ashenvale"}

-- What each column shows around the arrow. Areas are {x, y, radiusX, radiusY, turn, color}, in yards right and
-- down of where the arrow starts; color 2 is the next palette color after the chosen one.
local SCENES = {
    {title = "Deep inside", areas = {{0, 0, 190, 150, 0.3, 1}}},
    {title = "At the edge", areas = {{120, -75, 150, 110, -0.4, 1}}},
    {title = "Just outside", areas = {{95, -120, 105, 80, 0.2, 1}, {-190, -135, 110, 70, 0.5, 1}}},
    {title = "Overlapping", areas = {{-75, 25, 150, 120, 0.4, 1}, {85, -25, 140, 115, -0.6, 2}}},
}

local window
local cells, columns, listLines = {}, {}, {}
-- Compared style keys, one per row.
local compared = {}
-- The client draws the minimap darker than its art: measured about 0.7 of it, by day in Duskwood.
local zoom, holeSize, brightness, colorIndex, listOffset, dragged = 0, 150, 0.7, 1, 0, nil

---A convex, slightly irregular outline in yards.
local function _Outline(area)
    local points, seed = {}, area[1] + area[2]
    local sin, cos = math.sin(area[5]), math.cos(area[5])
    for i = 1, 20 do
        local t = (i - 1) / 20 * 2 * math.pi
        local r = 1 + 0.07 * math.sin(2 * t + seed) + 0.04 * math.cos(3 * t + 2 * seed)
        local x, y = math.cos(t) * r * area[3], math.sin(t) * r * area[4]
        points[i] = {x = area[1] + x * cos - y * sin, y = area[2] + x * sin + y * cos}
    end
    return points
end

local function _UnitsPerYard()
    return window.cellSize / YARDS_ACROSS[zoom]
end

---@return Color color
---@return string name
local function _PaletteColor(offset)
    local colors, names = ObjectiveColors.GetPalette()
    local index = (colorIndex + offset - 2) % #colors + 1
    return colors[index], names[index]
end

---Moves a column's maps under their arrows, within the terrain image.
local function _PlaceColumn(column)
    local limit = math.max(0, IMAGE_YARDS * _UnitsPerYard() / 2 - window.cellSize / 2)
    column.x = math.max(-limit, math.min(limit, column.x))
    column.y = math.max(-limit, math.min(limit, column.y))
    for _, cell in ipairs(cells) do
        if cell.column == column then
            cell.container:ClearAllPoints()
            cell.container:SetPoint("TOPLEFT", cell.frame, "CENTER", column.x, -column.y)
        end
    end
end

---Draws a cell's terrain and areas again, in its row's style.
local function _DrawCell(cell)
    local key = compared[cell.row]
    cell.frame:SetShown(key ~= nil)
    if not key then return end
    local style, scale = FillStyles.styles[key], _UnitsPerYard()
    cell.map:SetTexture(FillStyles.PATH .. "Terrain\\" .. TERRAINS[cell.column.terrain] .. ".png")
    cell.map:SetSize(IMAGE_YARDS * scale, IMAGE_YARDS * scale)
    cell.map:SetVertexColor(brightness, brightness, brightness)
    cell.hole:SetTexture(style.hole, "CLAMP", "CLAMP")
    cell.hole:SetSize(holeSize, holeSize)
    if style.pattern then cell.pattern:SetTexture(style.patternMask, "CLAMP", "CLAMP") end
    cell.pattern:SetSize(holeSize, holeSize)
    local lineSize = FillStyles.Get("minimapPlayerLineMaskSize")
    cell.line:SetSize(lineSize, lineSize)

    cell.renderer:Clear()
    local views = {}
    for i, area in ipairs(cell.column.scene.areas) do
        local points, color = _Outline(area), _PaletteColor(area[6])
        for _, point in ipairs(points) do point.x, point.y = point.x * scale, point.y * scale end
        -- Pinned to the container, so the pattern moves with the terrain, as on the minimap's ground.
        views[i] = cell.renderer:Create({points = points, color = {color[1], color[2], color[3], FILL_ALPHA},
            borderAlpha = BORDER_ALPHA, pattern = style.pattern and {texture = style.pattern,
                transform = {1 / style.tile, 0, 0, 0, 1 / style.tile, 0}}}, 100, 100)
    end
    local level = cell.container:GetFrameLevel()
    cell.renderer:SetVisibleFrames(views, level + 1, level + MinimapCanvas.LAYER_LEVELS)
end

local function _Refresh()
    for _, column in ipairs(columns) do
        column.title:SetText(column.scene.title .. ": " .. TERRAINS[column.terrain])
        _PlaceColumn(column)
    end
    for _, cell in ipairs(cells) do _DrawCell(cell) end
    for row, header in ipairs(window.rowHeaders) do
        header:SetShown(compared[row] ~= nil)
        if compared[row] then header.text:SetText(FillStyles.labels[compared[row]]) end
    end
    for i, line in ipairs(listLines) do
        local key = FillStyles.order[i + listOffset]
        line:SetShown(key ~= nil)
        if key then
            local chosen
            for row = 1, ROWS do chosen = chosen or (compared[row] == key and row) end
            local inUse = FillStyles.Get("minimapPlayerFillMaskStyle") == key
            line.text:SetText((chosen and "|cff40ff40" .. chosen .. "|r  " or "    ") .. (inUse and "|cffffd100" or "|cffffffff")
                .. FillStyles.labels[key] .. "|r")
        end
    end
    window.values.zoom:SetText("Zoom " .. zoom)
    window.values.hole:SetText("Hole " .. holeSize)
    window.values.brightness:SetText(string.format("Light %.2f", brightness))
    window.values.color:SetText((select(2, _PaletteColor(1))))
end

---Adds the style to the first free row, replacing the last row's when all are taken; a compared style leaves.
local function _ToggleStyle(key)
    for row = 1, ROWS do
        if compared[row] == key then
            table.remove(compared, row)
            return _Refresh()
        end
    end
    if #compared == ROWS then table.remove(compared) end
    compared[#compared + 1] = key
    _Refresh()
end

-- Building the window

local function _Button(parent, width, text, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 20)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function _Text(parent, template)
    return parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
end

---A value with a button to either side.
local function _Stepper(name, x, width, onStep)
    local less = _Button(window, 20, "<", function() onStep(-1); _Refresh() end)
    less:SetPoint("TOPLEFT", x, -10)
    window.values[name] = _Text(window)
    window.values[name]:SetPoint("LEFT", less, "RIGHT", 2, 0)
    window.values[name]:SetWidth(width)
    local more = _Button(window, 20, ">", function() onStep(1); _Refresh() end)
    more:SetPoint("LEFT", less, "RIGHT", width + 4, 0)
end

local function _CreateCell(row, column, x, y)
    local frame = CreateFrame("Frame", nil, window)
    frame:SetSize(window.cellSize, window.cellSize)
    frame:SetPoint("TOPLEFT", x, y)
    frame:SetClipsChildren(true)
    frame:EnableMouse(true)
    local container = CreateFrame("Frame", nil, frame)
    container:SetSize(1, 1)
    local map = container:CreateTexture(nil, "BACKGROUND")
    map:SetPoint("CENTER", container, "TOPLEFT")
    local cell = {row = row, column = column, frame = frame, container = container, map = map}
    for _, name in ipairs({"hole", "pattern", "line"}) do
        cell[name] = frame:CreateMaskTexture()
        cell[name]:SetPoint("CENTER", frame, "CENTER")
    end
    cell.line:SetTexture(QuestieLib.AddonPath .. "Icons\\minimap-player-mask.tga", "CLAMP", "CLAMP")
    cell.renderer = PolygonRenderer.New(container, nil, {fills = {cell.hole}, borders = {cell.line}, patterns = {cell.pattern}})
    local top = CreateFrame("Frame", nil, frame)
    top:SetAllPoints()
    top:SetFrameLevel(container:GetFrameLevel() + MinimapCanvas.LAYER_LEVELS + 2)
    local arrow = top:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    arrow:SetSize(32, 32)
    arrow:SetPoint("CENTER")
    frame:SetScript("OnMouseDown", function()
        local cursorX, cursorY = GetCursorPosition()
        dragged = {column = column, x = cursorX, y = cursorY}
    end)
    frame:SetScript("OnMouseUp", function() dragged = nil end)
    cells[#cells + 1] = cell
end

local function _CreateWindow()
    window = CreateFrame("Frame", "QuestiePatternLab", UIParent)
    tinsert(UISpecialFrames, "QuestiePatternLab")
    window.values, window.rowHeaders, window.cellSize = {}, {}, Minimap:GetWidth()
    -- At the minimap's scale, so every stroke has its size in game.
    window:SetScale(Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale())
    window:SetFrameStrata("DIALOG")
    local pitch = window.cellSize + GAP
    window:SetSize(LIST_WIDTH + COLUMNS * pitch + 20, TOP + ROWS * (pitch + ROW_HEADER) + 6)
    window:SetPoint("CENTER")
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    local background = window:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.07, 0.07, 0.08, 0.97)

    _Stepper("zoom", LIST_WIDTH + 10, 56, function(step) zoom = math.max(0, math.min(5, zoom + step)) end)
    _Stepper("hole", LIST_WIDTH + 130, 62, function(step) holeSize = math.max(30, math.min(400, holeSize + step * 10)) end)
    _Stepper("brightness", LIST_WIDTH + 256, 66, function(step)
        brightness = math.max(0.2, math.min(1, brightness + step * 0.05))
    end)
    _Stepper("color", LIST_WIDTH + 386, 130, function(step)
        colorIndex = (colorIndex - 1 + step) % #ObjectiveColors.GetPalette() + 1
    end)
    local recenter = _Button(window, 80, "Recenter", function()
        for _, column in ipairs(columns) do column.x, column.y = 0, 0 end
        _Refresh()
    end)
    recenter:SetPoint("TOPLEFT", LIST_WIDTH + 590, -10)
    local close = _Button(window, 60, "Close", function() window:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -10)
    local help = _Text(window, "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", 10, -14)
    help:SetText("Click styles to compare up to " .. ROWS .. ".\nDrag a map to walk. Gold: on your minimap.")
    help:SetJustifyH("LEFT")

    for c = 1, COLUMNS do
        local x = LIST_WIDTH + 10 + (c - 1) * pitch
        local column = {scene = SCENES[c], terrain = ({1, 2, 6, 4})[c], x = 0, y = 0}
        columns[c] = column
        local function _Step(step)
            return function()
                column.terrain = (column.terrain - 1 + step) % #TERRAINS + 1
                _Refresh()
            end
        end
        local less = _Button(window, 20, "<", _Step(-1))
        less:SetPoint("TOPLEFT", x, -38)
        local more = _Button(window, 20, ">", _Step(1))
        more:SetPoint("TOPLEFT", x + window.cellSize - 20, -38)
        column.title = _Text(window)
        column.title:SetPoint("TOP", window, "TOPLEFT", x + window.cellSize / 2, -42)
        for row = 1, ROWS do
            _CreateCell(row, column, x, -(TOP + (row - 1) * (pitch + ROW_HEADER) + ROW_HEADER))
        end
    end
    for row = 1, ROWS do
        local header = CreateFrame("Frame", nil, window)
        header:SetSize(COLUMNS * pitch, ROW_HEADER)
        header:SetPoint("TOPLEFT", LIST_WIDTH + 10, -(TOP + (row - 1) * (pitch + ROW_HEADER)))
        local use = _Button(header, 120, "Use on minimap", function()
            FillStyles.Set("minimapPlayerFillMaskStyle", compared[row])
            _Refresh()
        end)
        use:SetPoint("LEFT")
        header.text = _Text(header, "GameFontNormal")
        header.text:SetPoint("LEFT", use, "RIGHT", 8, 0)
        window.rowHeaders[row] = header
    end

    local visibleLines = math.floor((window:GetHeight() - 56) / LINE)
    for i = 1, visibleLines do
        local line = CreateFrame("Button", nil, window)
        line:SetSize(LIST_WIDTH - 8, LINE)
        line:SetPoint("TOPLEFT", 8, -(48 + (i - 1) * LINE))
        line.text = _Text(line, "GameFontHighlightSmall")
        line.text:SetPoint("LEFT")
        line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        line:SetScript("OnClick", function() _ToggleStyle(FillStyles.order[i + listOffset]) end)
        listLines[i] = line
    end
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta)
        listOffset = math.max(0, math.min(math.max(0, #FillStyles.order - visibleLines), listOffset - delta * 3))
        _Refresh()
    end)
    window:SetScript("OnUpdate", function()
        if not dragged then return end
        local cursorX, cursorY = GetCursorPosition()
        local scale = window:GetEffectiveScale()
        local column = dragged.column
        column.x, column.y = column.x + (cursorX - dragged.x) / scale, column.y - (cursorY - dragged.y) / scale
        dragged.x, dragged.y = cursorX, cursorY
        _PlaceColumn(column)
    end)
    window:SetScript("OnHide", function() dragged = nil end)
end

---Opens the window, or closes it when it is open.
function PatternLab.Toggle()
    if window and window:IsShown() then return window:Hide() end
    if not window then
        holeSize = FillStyles.Get("minimapPlayerFillMaskSize")
        compared[1] = FillStyles.Get("minimapPlayerFillMaskStyle")
        for _, key in ipairs({"groundInkSoft", "groundCobbleSoft", "groundThatch"}) do
            if #compared < ROWS and compared[1] ~= key then compared[#compared + 1] = key end
        end
        _CreateWindow()
    end
    window:Show()
    _Refresh()
end
