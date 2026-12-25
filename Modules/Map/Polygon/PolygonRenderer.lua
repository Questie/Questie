-- luacheck: globals UPPER_LEFT_VERTEX LOWER_LEFT_VERTEX UPPER_RIGHT_VERTEX LOWER_RIGHT_VERTEX
---@class PolygonRenderer
local PolygonRenderer = QuestieLoader:CreateModule("PolygonRenderer")

---@type MapGeometry
local MapGeometry = QuestieLoader:ImportModule("MapGeometry")
---@type PolygonStacking
local PolygonStacking = QuestieLoader:ImportModule("PolygonStacking")

-- Diagnostic tints are chosen on acquisition, not refresh. Set false for newly
-- acquired primitives to use objective colors; retained primitives keep their tints.
PolygonRenderer.debugRandomColors = false

---@class PolygonShape
---@field points table[] Immutable ordered convex outline in destination-map percentages, with named x/y fields.
---@field color number[] RGB plus optional fill alpha; border opacity is independent.
---@field borderAlpha number? Border opacity in [0, 1], default 0.75; callers can apply marker fade.
---@field highlighted boolean? Highlight this outline through its associated marker, independent of cursor hover.
---@field pattern PolygonPattern? Also draws the fill again in this image, through the pattern masks.

---An image a fill is drawn in again, placed by its own coordinates instead of stretched over each piece,
---so the minimap can keep it on the ground.
---@class PolygonPattern
---@field texture string A seamlessly tiling image.
---@field transform number[] {a, b, c, d, e, f}: a point at x, y in the outline's percentages shows the image at u = a*x + b*y + c, v = d*x + e*y + f, in tiles.

---Masks for canvases that do not clip, such as the minimap. Each list is applied once to every
---texture of its kind.
---@class PolygonMasks
---@field fills MaskTexture[]?
---@field borders MaskTexture[]?
---@field patterns MaskTexture[]? For the fills drawn again in a shape's pattern.

---@class PolygonCanvasRenderer
---@field canvas Frame
---@field activeFrames Frame[] Current visible views only.
---@field visibleFrames table<Frame, boolean> Membership index for activeFrames; not the ownership registry.
---@field ownedFrames table<Frame, boolean> Includes hidden views and partial allocations awaiting cleanup.
---@field freeFrames Frame[]
---@field freeFills Texture[]
---@field freeBorders Texture[]
---@field freePatterns Texture[]
---@field hoverInput PolygonHoverInput?
---@field masks PolygonMasks
---@field hoveredFrames table<Frame, boolean> Visible polygons whose outlines contain the cursor.
---@field highlightedFrames table<Frame, boolean> Union of geometric hover and caller-requested marker highlights.
---@field hoverDriver Frame? One shared frame, retained across visible-set changes: hiding the canvas ends hover and highlights, showing it restores them.
---@field cursorX number? The cursor WorldMapLayers last offered, in canvas percent; nil while it offers none.
---@field cursorY number?

---Polygon frames never take mouse input, so they cannot block map clicks or dragging and
---need no protected input setup. Hover is computed from the offered cursor and the outlines instead.
---@class PolygonHoverInput
---@field onHover fun(shapes: PolygonShape[], x: number?, y: number?)? Hears every hover check, with the hovered shapes as last styled and the cursor checked; x and y are nil once the hover ended.

local Renderer = {}
Renderer.__index = Renderer

local WHITE_TEXTURE = "Interface\\BUTTONS\\WHITE8X8"

local function _IsFinite(value)
    return type(value) == "number" and value > -math.huge and value < math.huge
end

---Creates a renderer with no registration or map-global side effects. The canvas owns
---clipping and zoom/pan; configuration uses its full logical extent, not the viewport size.
---@param canvas Frame
---@param hoverInput PolygonHoverInput? Omit for marker highlighting only, without cursor hover.
---@param masks PolygonMasks? Omit for canvases that clip.
---@return PolygonCanvasRenderer
function PolygonRenderer.New(canvas, hoverInput, masks)
    return setmetatable({canvas = canvas, activeFrames = {}, freeFrames = {}, freeFills = {}, freeBorders = {},
        freePatterns = {}, ownedFrames = {}, visibleFrames = {}, hoverInput = hoverInput, masks = masks or {},
        hoveredFrames = {}, highlightedFrames = {}}, Renderer)
end

-- Borders
-- A border is one quad per outline edge, mitered with its neighbours (MapGeometry.Quads), so its
-- corners neither gap on the outside nor overlap and draw darker on the inside. A corner sharper
-- than MapGeometry.MITER_LIMIT allows adds two fills and a cap; a convex outline has at most two
-- such corners.
-- A highlight thickens the border by half: soft edges make a smaller step hard to see.
local BORDER_THICKNESS, SELECTED_BORDER_THICKNESS = 1.5, 2.25

-- Borders are drawn as patrol paths draw their lines (see "The outline texture" in docs/waypoints.md),
-- with the same textures less their black outline; Icons/originals/blobs/build.py draws them. The
-- line texture's 16 rows run across a piece: white in the middle 12, then a fade to transparent, so
-- the border's edges stay smooth instead of stair-stepping. The cap texture is the same rows turned
-- into rings.
local LINE_TEXTURE = "Interface\\Addons\\Questie\\Icons\\blobs\\blob-line-aa.png"
local CAP_TEXTURE = "Interface\\Addons\\Questie\\Icons\\blobs\\blob-cap-aa.png"
-- Pieces are wider than the border by the fade, so the border keeps its thickness.
local PIECE_SCALE = 16 / 12
-- The cap disc's radius, 8 texels of the 32 wide image, spans a piece's half width.
local CAP_RADIUS = 8 / 32
-- An edge stretches the whole line texture over its piece. A fill's start corners take the texture's
-- edge rows, and its end corners, both at the turn's point, the centre row between them.
-- ulX, ulY, llX, llY, urX, urY, lrX, lrY, matching start left, start right, end left, end right.
local EDGE_LOOK = {texture = LINE_TEXTURE, texCoords = {0, 0, 0, 1, 1, 0, 1, 1}}
local FILL_LOOK = {texture = LINE_TEXTURE, texCoords = {0, 0, 0, 1, 1, 0.5, 1, 0.5}}

---A configured border's geometry, kept so a highlight can redraw it at another thickness.
---@class PolygonBorder
---@field ring table[] The outline closed back to its first point, in frame units with y down.
---@field frameWidth number
---@field frameHeight number
---@field thickness number The thickness it is drawn at.

---The cap's look: its kite on the disc, with its first corner, the turn's point, at the disc's centre
---and the disc's radius spanning halfWidth, so the cap carries the edges' rows around the point.
---@param cap number[]
---@param halfWidth number
---@return table look
local function _CapLook(cap, halfWidth)
    local scale = CAP_RADIUS / halfWidth
    local x, y = cap[1], cap[2]
    return {texture = CAP_TEXTURE, texCoords = {0.5, 0.5, 0.5 + (cap[3] - x) * scale, 0.5 + (cap[4] - y) * scale,
        0.5 + (cap[5] - x) * scale, 0.5 + (cap[6] - y) * scale, 0.5 + (cap[7] - x) * scale, 0.5 + (cap[8] - y) * scale}}
end

---Edges, then sharp corners' fills, then their caps, each in MapGeometry.Quads' corner layout, with
---each piece's texture and coordinates. How many there are, and which kind each is, depends only on
---the outline's angles, so any thickness fits the same textures.
---@param ring table[]
---@param thickness number
---@return number[][] pieces
---@return table[] looks
local function _BorderPieces(ring, thickness)
    local halfWidth = thickness / 2 * PIECE_SCALE
    local pieces, fills, caps = MapGeometry.Quads(ring, halfWidth)
    local looks = {}
    for i = 1, #pieces do looks[i] = EDGE_LOOK end
    for _, fill in ipairs(fills) do
        pieces[#pieces + 1] = fill
        looks[#pieces] = FILL_LOOK
    end
    for _, cap in ipairs(caps) do
        pieces[#pieces + 1] = cap
        looks[#pieces] = _CapLook(cap, halfWidth)
    end
    return pieces, looks
end

---Stretches a texture spanning the frame over one border piece, as _DrawSquare does for fills:
---each vertex moves from the frame's corner onto the piece's. Vertex offsets have y up.
---Pooled border textures keep their image; it changes only when a piece of another kind reuses one.
local function _DrawBorderPiece(texture, frame, piece, look, frameWidth, frameHeight)
    if texture.polygonBorderTexture ~= look.texture then
        -- Bilinear filtering of the full-size image blends the rows across pixels; NEAREST would step
        -- them as lines move. TRILINEAR's mipmaps were tried too: zoomed out, they blur and fade
        -- the border.
        texture:SetTexture(look.texture, "CLAMP", "CLAMP", "LINEAR")
        texture.polygonBorderTexture = look.texture
    end
    local startLeftX, startLeftY, startRightX, startRightY = piece[1], piece[2], piece[3], piece[4]
    local endLeftX, endLeftY, endRightX, endRightY = piece[5], piece[6], piece[7], piece[8]
    texture:SetAllPoints(frame)
    texture:SetVertexOffset(UPPER_LEFT_VERTEX, startLeftX, -startLeftY)
    texture:SetVertexOffset(LOWER_LEFT_VERTEX, startRightX, frameHeight - startRightY)
    texture:SetVertexOffset(UPPER_RIGHT_VERTEX, endLeftX - frameWidth, -endLeftY)
    texture:SetVertexOffset(LOWER_RIGHT_VERTEX, endRightX - frameWidth, frameHeight - endRightY)
    texture:SetTexCoord(unpack(look.texCoords))
end

-- Hover selection and border styling
-- Border geometry is retained so hover changes neither fills nor pooled ownership.
-- RGB brightening keeps the caller's faded opacity intact, including a transparent border.
local function _RestyleBorders(frame, selected)
    local border = frame.polygonBorder
    -- A failed configuration leaves no border record. Cleanup must not redraw or tint that
    -- unfinished border; it releases the textures anyway.
    if not border then return end
    local thickness = selected and SELECTED_BORDER_THICKNESS or BORDER_THICKNESS
    if border.thickness ~= thickness then
        local pieces, looks = _BorderPieces(border.ring, thickness)
        for i, piece in ipairs(pieces) do
            _DrawBorderPiece(frame.borders[i], frame, piece, looks[i], border.frameWidth, border.frameHeight)
        end
        border.thickness = thickness
    end
    local brightness = selected and 1.25 or 1
    for _, texture in ipairs(frame.borders) do
        local color = texture.polygonDebugColor or frame.polygonColor
        texture:SetVertexColor(math.min(color[1] * brightness, 1), math.min(color[2] * brightness, 1),
            math.min(color[3] * brightness, 1), frame.polygonBorderAlpha)
    end
end

---Listeners hear every check, so they can follow cursor moves within the same areas.
local function _NotifyHover(self)
    local onHover = self.hoverInput and self.hoverInput.onHover
    if not onHover then return end
    local shapes = {}
    for _, frame in ipairs(self.activeFrames) do
        if self.hoveredFrames[frame] and frame.polygonShape then shapes[#shapes + 1] = frame.polygonShape end
    end
    onHover(shapes, self.cursorX, self.cursorY)
end

---Ends geometric hover, telling listeners only if something was hovered.
local function _ResetHover(self)
    local hadHover = next(self.hoveredFrames) ~= nil
    self.hoveredFrames = {}
    local onHover = self.hoverInput and self.hoverInput.onHover
    if hadHover and onHover then onHover({}) end
end

local function _SetHighlightedFrames(self, selected)
    for frame in pairs(self.highlightedFrames) do
        if not selected[frame] then _RestyleBorders(frame, false) end
    end
    for frame in pairs(selected) do
        if not self.highlightedFrames[frame] then _RestyleBorders(frame, true) end
    end
    self.highlightedFrames = selected
end

-- Inclusive edges avoid flicker at vertices and shared borders. The renderer receives
-- ordered outlines; this odd/even test does not assume rectangular frame bounds are the shape.
local function _ContainsPoint(points, x, y)
    local inside = false
    local previous = points[#points]
    for _, point in ipairs(points) do
        local cross = (x - previous.x) * (point.y - previous.y) - (y - previous.y) * (point.x - previous.x)
        if math.abs(cross) <= 1e-8 and x >= math.min(previous.x, point.x) and x <= math.max(previous.x, point.x)
            and y >= math.min(previous.y, point.y) and y <= math.max(previous.y, point.y) then
            return true
        end
        if (previous.y > y) ~= (point.y > y)
            and x < (point.x - previous.x) * (y - previous.y) / (point.y - previous.y) + previous.x then
            inside = not inside
        end
        previous = point
    end
    return inside
end

-- The outline's bounding box rejects most polygons before the full test.
local function _Contains(frame, x, y)
    local bounds = frame.polygonBounds
    return x >= bounds[1] and x <= bounds[3] and y >= bounds[2] and y <= bounds[4] and frame:IsShown()
        and _ContainsPoint(frame.polygonOutline, x, y)
end

---Reconciles the kept cursor's hits and marker requests for the published visible set. Hover
---selects every visible outline containing the cursor, overlaps included. Only changed effective
---highlights restyle borders.
function Renderer:UpdateHover()
    local hovered, selected = {}, {}
    local x, y = self.cursorX, self.cursorY
    if self.hoverInput and x then
        for _, frame in ipairs(self.activeFrames) do
            if _Contains(frame, x, y) then hovered[frame], selected[frame] = true, true end
        end
    end
    -- Marker association remains independent of geometric hover.
    -- Leaving a polygon cannot erase the outline highlight requested by its hovered marker.
    for _, frame in ipairs(self.activeFrames) do
        if frame.polygonHighlighted and frame:IsShown() then selected[frame] = true end
    end
    self.hoveredFrames = hovered
    _SetHighlightedFrames(self, selected)
    _NotifyHover(self)
end

---The shapes of the visible outlines containing a point, overlaps included, as last styled. Changes
---no hover.
---@param x number In the outlines' units, such as canvas percent.
---@param y number
---@return PolygonShape[]
function Renderer:ShapesAt(x, y)
    local shapes = {}
    for _, frame in ipairs(self.activeFrames) do
        if frame.polygonShape and _Contains(frame, x, y) then shapes[#shapes + 1] = frame.polygonShape end
    end
    return shapes
end

---Hovers the outlines under the cursor WorldMapLayers offers, or ends the hover for nil. The
---renderer keeps the cursor, so outlines drawn anew under a still cursor hover at once.
---@param x number? Canvas percent.
---@param y number?
---@return boolean hovered Whether any outline contains the cursor.
function Renderer:Hover(x, y)
    self.cursorX, self.cursorY = x, y
    self:UpdateHover()
    return next(self.hoveredFrames) ~= nil
end

-- Visible polygons with a hover input, and marker highlights, need the driver's hide/show
-- lifecycle: a hidden canvas shows neither.
local function _SyncHoverDriver(self)
    local canHover = self.hoverInput ~= nil and #self.activeFrames > 0
    local hasMarkerHighlight = false
    for _, frame in ipairs(self.activeFrames) do
        hasMarkerHighlight = hasMarkerHighlight or frame.polygonHighlighted
    end
    if not canHover and not hasMarkerHighlight then
        if self.hoverDriver then self.hoverDriver:Hide() end
        _ResetHover(self)
        _SetHighlightedFrames(self, {})
        return
    end

    if not self.hoverDriver then
        local driver = CreateFrame("Frame", nil, self.canvas)
        self.hoverDriver = driver
        driver:Hide()
        driver:SetScript("OnHide", function()
            _ResetHover(self)
            _SetHighlightedFrames(self, {})
        end)
        driver:SetScript("OnShow", function()
            _SyncHoverDriver(self)
            self:UpdateHover()
        end)
    end
    if not self.hoverDriver:IsShown() then self.hoverDriver:Show() end
end

-- Geometry configuration and primitive reuse
-- Validate shared appearance inputs before allocating or mutating native regions.
local function _Appearance(shape)
    local color = shape.color
    assert(type(color) == "table" and _IsFinite(color[1]) and _IsFinite(color[2]) and _IsFinite(color[3])
        and (color[4] == nil or _IsFinite(color[4])), "Invalid polygon color")
    local borderAlpha = shape.borderAlpha == nil and 0.75 or shape.borderAlpha
    assert(_IsFinite(borderAlpha) and borderAlpha >= 0 and borderAlpha <= 1, "Invalid polygon border alpha")
    assert(shape.highlighted == nil or type(shape.highlighted) == "boolean", "Invalid polygon highlight flag")
    return color[1], color[2], color[3], color[4] or 0.3, borderAlpha, shape.highlighted == true
end

-- The arithmetic mean is an interior fan anchor for a convex outline, not the
-- area-weighted objective-marker centroid computed by PolygonGeometry.
---@return table center
---@return number[] bounds {minX, minY, maxX, maxY} in map percentages; also the hover hit box.
---@return number frameWidth
---@return number frameHeight
local function _Bounds(points, width, height)
    assert(_IsFinite(width) and width > 0 and _IsFinite(height) and height > 0, "Invalid polygon canvas extent")
    assert(type(points) == "table" and #points >= 3, "Polygon outlines need at least three points")
    local center, minX, minY, maxX, maxY = {x = 0, y = 0}, math.huge, math.huge, -math.huge, -math.huge
    for _, point in ipairs(points) do
        assert(_IsFinite(point.x) and _IsFinite(point.y), "Invalid polygon coordinate")
        center.x, center.y = center.x + point.x, center.y + point.y
        minX, minY = math.min(minX, point.x), math.min(minY, point.y)
        maxX, maxY = math.max(maxX, point.x), math.max(maxY, point.y)
    end
    center.x, center.y = center.x / #points, center.y / #points
    local frameWidth, frameHeight = (maxX - minX) * width / 100, (maxY - minY) * height / 100
    assert(frameWidth > 0 and frameHeight > 0, "Polygon outline has empty bounds")
    return center, {minX, minY, maxX, maxY}, frameWidth, frameHeight
end

---@alias PolygonTextureKind "fills"|"borders"|"patterns"

---@param kind PolygonTextureKind
---@return Texture[] owned
---@return Texture[] free
local function _Pools(self, frame, kind)
    if kind == "borders" then return frame.borders, self.freeBorders end
    if kind == "patterns" then return frame.patterns, self.freePatterns end
    return frame.fills, self.freeFills
end

---@param kind PolygonTextureKind
local function _AcquireTexture(self, frame, kind, index)
    local owned, free = _Pools(self, frame, kind)
    local texture = owned[index]
    if texture then return texture end
    local recycled = table.remove(free)
    texture = recycled or frame:CreateTexture(nil, "OVERLAY", nil, kind == "borders" and 1 or 0)
    -- Record ownership before native configuration, including partial allocations.
    owned[index] = texture
    -- Pooled textures never leave this renderer and each kind pools apart, so a recycled texture
    -- already carries its kind's masks.
    if not recycled then
        for _, mask in ipairs(self.masks[kind] or {}) do texture:AddMaskTexture(mask) end
    end
    texture:SetParent(frame)
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
    -- A border's image depends on its piece's kind, so _DrawBorderPiece sets it, and a pattern's on its
    -- shape, so _ConfigureFrame does.
    if kind == "fills" then
        texture:SetTexture(WHITE_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
    end
    texture.polygonDebugColor = PolygonRenderer.debugRandomColors and {math.random(), math.random(), math.random()} or nil
    return texture
end

local function _ReleaseTextures(owned, free, count)
    for index = #owned, count + 1, -1 do
        local texture = owned[index]
        texture:Hide()
        texture:ClearAllPoints()
        texture.polygonDebugColor = nil
        free[#free + 1], owned[index] = texture, nil
    end
end

---The image coordinates a pattern's transform gives a point, in tiles.
local function _PatternAt(transform, point)
    return transform[1] * point.x + transform[2] * point.y + transform[3],
        transform[4] * point.x + transform[5] * point.y + transform[6]
end

-- Two adjacent fan triangles share one distorted texture. Reconfiguration retains
-- its identity/debug tint; hide/show and appearance changes never enter this path.
-- A pattern's coordinates are linear in position, and each triangle interpolates its corners'
-- linearly, so the image lands exactly where the transform puts it, without seams between pieces.
local function _DrawSquare(texture, frame, a, b, c, center, width, height, minX, minY, frameWidth, frameHeight, transform)
    local cross = (b.y - a.y) * (c.x - b.x) - (b.x - a.x) * (c.y - b.y)
    if cross < 0 then a, c = c, a end
    texture:SetAllPoints(frame)
    texture:SetVertexOffset(UPPER_LEFT_VERTEX, (a.x - minX) * width / 100, -(a.y - minY) * height / 100)
    texture:SetVertexOffset(LOWER_LEFT_VERTEX, (center.x - minX) * width / 100, frameHeight - (center.y - minY) * height / 100)
    texture:SetVertexOffset(UPPER_RIGHT_VERTEX, (b.x - minX) * width / 100 - frameWidth, -(b.y - minY) * height / 100)
    texture:SetVertexOffset(LOWER_RIGHT_VERTEX, (c.x - minX) * width / 100 - frameWidth, frameHeight - (c.y - minY) * height / 100)
    if transform then
        local ulU, ulV = _PatternAt(transform, a)
        local llU, llV = _PatternAt(transform, center)
        local urU, urV = _PatternAt(transform, b)
        local lrU, lrV = _PatternAt(transform, c)
        texture:SetTexCoord(ulU, ulV, llU, llV, urU, urV, lrU, lrV)
    else
        texture:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1)
    end
    texture:Show()
end

---@param textures Texture[]
---@param color number[] RGB; a texture's debug color overrides it.
---@param alpha number
local function _Tint(textures, color, alpha)
    for _, texture in ipairs(textures) do
        local tint = texture.polygonDebugColor or color
        texture:SetVertexColor(tint[1], tint[2], tint[3], alpha)
    end
end

---Updates appearance without geometry setup, comparing scalar values rather than
---the caller's color-table identity. Finish each batch with SetVisibleFrames to
---combine staged marker-highlight requests with cursor hover.
---@param frame Frame Owned view returned by Create.
---@param shape PolygonShape
function Renderer:Style(frame, shape)
    assert(self.ownedFrames[frame], "Polygon view is not owned by this renderer")
    local r, g, b, fillAlpha, borderAlpha, highlighted = _Appearance(shape)
    -- Every caller styles each visible view per publication, so this is the shape on screen.
    frame.polygonShape = shape
    local old = frame.polygonColor
    local tintChanged = not old or old[1] ~= r or old[2] ~= g or old[3] ~= b
    local fillChanged = tintChanged or not old or old[4] ~= fillAlpha
    local borderChanged = tintChanged or frame.polygonBorderAlpha ~= borderAlpha
    if fillChanged then
        frame.polygonColor = {r, g, b, fillAlpha}
        _Tint(frame.fills, frame.polygonColor, fillAlpha)
        _Tint(frame.patterns, frame.polygonColor, fillAlpha)
    end
    frame.polygonBorderAlpha, frame.polygonHighlighted = borderAlpha, highlighted
    if borderChanged then _RestyleBorders(frame, self.highlightedFrames[frame] == true) end
end

local function _ConfigureFrame(self, frame, shape, width, height, center, bounds, frameWidth, frameHeight)
    local points = shape.points
    local minX, minY = bounds[1], bounds[2]
    frame.polygonOutline, frame.polygonBounds = points, bounds
    -- Recorded again only once every border piece is drawn; see _RestyleBorders.
    frame.polygonBorder = nil
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", minX * width / 100, -minY * height / 100)
    frame:SetSize(frameWidth, frameHeight)

    -- Preserve the two-edge fan and its odd-vertex degenerate closing quad.
    local pattern = shape.pattern
    for i = 1, #points, 2 do
        local a, b, c = points[i], points[i + 1], points[i + 2]
        if i == #points then
            a, b, c = points[1], points[#points], center
        elseif i + 2 > #points then
            a, b, c = points[1], points[#points], points[#points - 1]
        end
        local texture = _AcquireTexture(self, frame, "fills", (i + 1) / 2)
        _DrawSquare(texture, frame, a, b, c, center, width, height, minX, minY, frameWidth, frameHeight)
        if pattern then
            local patterned = _AcquireTexture(self, frame, "patterns", (i + 1) / 2)
            patterned:SetTexture(pattern.texture, "REPEAT", "REPEAT")
            _DrawSquare(patterned, frame, a, b, c, center, width, height, minX, minY, frameWidth, frameHeight,
                pattern.transform)
        end
    end
    _ReleaseTextures(frame.fills, self.freeFills, math.ceil(#points / 2))
    _ReleaseTextures(frame.patterns, self.freePatterns, pattern and math.ceil(#points / 2) or 0)

    -- Borders are centered on the outline. Frame units scale both axes alike, unlike percentages,
    -- so miters computed in them stay true on screen.
    local ring = {}
    for i, point in ipairs(points) do
        ring[i] = {x = (point.x - minX) * width / 100, y = (point.y - minY) * height / 100}
    end
    ring[#ring + 1] = ring[1]
    local thickness = self.highlightedFrames[frame] and SELECTED_BORDER_THICKNESS or BORDER_THICKNESS
    local pieces, looks = _BorderPieces(ring, thickness)
    for i, piece in ipairs(pieces) do
        local texture = _AcquireTexture(self, frame, "borders", i)
        _DrawBorderPiece(texture, frame, piece, looks[i], frameWidth, frameHeight)
        texture:Show()
    end
    _ReleaseTextures(frame.borders, self.freeBorders, #pieces)
    ---@type PolygonBorder
    frame.polygonBorder = {ring = ring, frameWidth = frameWidth, frameHeight = frameHeight, thickness = thickness}
    -- New/grown primitives need appearance even if the caller's color is unchanged.
    frame.polygonColor, frame.polygonBorderAlpha = nil, nil
    self:Style(frame, shape)
end

---Allocates one initially hidden view. Mutating operations throw on failure; the
---cache catches failures and calls Clear, which owns even partially configured regions.
---Its frame level is set when it is published.
---@param shape PolygonShape
---@param width number Canvas logical width in UI pixels.
---@param height number Canvas logical height in UI pixels.
---@return Frame
function Renderer:Create(shape, width, height)
    _Appearance(shape)
    local center, bounds, frameWidth, frameHeight = _Bounds(shape.points, width, height)
    local frame = table.remove(self.freeFrames)
    if not frame then
        -- New frames take no mouse input, and nothing here ever enables it.
        frame = CreateFrame("Frame", nil, self.canvas)
        frame.fills, frame.borders, frame.patterns = {}, {}, {}
    end
    self.ownedFrames[frame] = true
    frame:Hide()
    _ConfigureFrame(self, frame, shape, width, height, center, bounds, frameWidth, frameHeight)
    return frame
end

---Configures supplied map percentages at the new canvas extent; coordinate-space
---translation belongs to the caller. Reused primitives retain their debug colors.
---Replace the outline table rather than mutating points shared with cached views.
---Publish the view again to restack it.
---@param frame Frame
---@param shape PolygonShape
---@param width number
---@param height number
function Renderer:Configure(frame, shape, width, height)
    assert(self.ownedFrames[frame], "Polygon view is not owned by this renderer")
    _Appearance(shape)
    local center, bounds, frameWidth, frameHeight = _Bounds(shape.points, width, height)
    _ConfigureFrame(self, frame, shape, width, height, center, bounds, frameWidth, frameHeight)
end

-- Visibility publication and teardown
---Publishes a complete visible set without releasing absent views, stacking overlapping outlines
---smaller on top in the frame levels given (PolygonStacking). A cached view from another map stays
---hidden/inert, with its primitive configuration intact.
---@param frames Frame[]
---@param firstLevel number? The level of outlines that overlap nothing larger. Required unless frames is empty.
---@param lastLevel number? The highest level a stack may reach, firstLevel or above; below whatever must draw over every outline.
function Renderer:SetVisibleFrames(frames, firstLevel, lastLevel)
    local visible = {}
    for _, frame in ipairs(frames) do
        assert(self.ownedFrames[frame], "Polygon view is not owned by this renderer")
        assert(not visible[frame], "Duplicate polygon view in visible set")
        visible[frame] = true
    end
    local levels = {}
    if frames[1] then
        assert(_IsFinite(firstLevel) and _IsFinite(lastLevel) and firstLevel <= lastLevel, "Invalid polygon frame levels")
        local outlines = {}
        for i, frame in ipairs(frames) do outlines[i] = frame.polygonOutline end
        levels = PolygonStacking.Levels(outlines, firstLevel, lastLevel)
    end
    for _, frame in ipairs(self.activeFrames) do
        if not visible[frame] then frame:Hide() end
    end
    local activeFrames = {}
    for i, frame in ipairs(frames) do
        if frame.polygonFrameLevel ~= levels[i] then
            frame:SetFrameLevel(levels[i])
            frame.polygonFrameLevel = levels[i]
        end
        activeFrames[#activeFrames + 1] = frame
        if not frame:IsShown() then frame:Show() end
    end
    self.visibleFrames, self.activeFrames = visible, activeFrames
    local wasShown = self.hoverDriver and self.hoverDriver:IsShown()
    _SyncHoverDriver(self)
    -- OnShow already evaluates a newly started driver. An unchanged active driver still
    -- needs one immediate check of the kept cursor after geometry/highlight changes.
    if wasShown or not self.hoverDriver or not self.hoverDriver:IsShown() then self:UpdateHover() end
end

---Releases one view; hidden retained views follow the same cleanup as visible ones.
---Native cleanup failure throws, but keeps the unpooled view owned for a later retry.
---Discard the handle after successful release: its native frame can serve another view.
---@param frame Frame
function Renderer:Release(frame)
    if not self.ownedFrames[frame] then return end
    if self.highlightedFrames[frame] then
        -- Cleanup must still release ownership if the native styling call that
        -- failed publication also fails while restoring the unselected border.
        pcall(_RestyleBorders, frame, false)
    end
    self.highlightedFrames[frame], self.hoveredFrames[frame] = nil, nil
    local wasVisible = self.visibleFrames[frame]
    self.visibleFrames[frame] = nil
    for i = #self.activeFrames, 1, -1 do
        if self.activeFrames[i] == frame then table.remove(self.activeFrames, i); break end
    end
    -- Hide first: a failing native cleanup call must not leave a visible stale view.
    -- Ownership stays reachable until every cleanup step succeeds.
    frame:Hide()
    if wasVisible then _SyncHoverDriver(self) end
    frame.polygonOutline, frame.polygonBounds, frame.polygonColor, frame.polygonBorderAlpha = nil, nil, nil, nil
    frame.polygonHighlighted, frame.polygonFrameLevel, frame.polygonShape, frame.polygonBorder = nil, nil, nil, nil
    _ReleaseTextures(frame.fills, self.freeFills, 0)
    _ReleaseTextures(frame.borders, self.freeBorders, 0)
    _ReleaseTextures(frame.patterns, self.freePatterns, 0)
    frame:ClearAllPoints()
    self.ownedFrames[frame] = nil
    self.freeFrames[#self.freeFrames + 1] = frame
end

---Attempts every view, including hidden views on other maps. Pools and the driver
---remain reachable for reuse. After all attempts, throws the first cleanup error;
---failed views stay owned and can be retried without double-pooling successful ones.
function Renderer:Clear()
    -- Unlike ordinary Hide publication, error cleanup cannot depend on successful
    -- border styling. Remove selections first so the driver's OnHide is harmless.
    local highlighted = self.highlightedFrames
    self.highlightedFrames = {}
    self.activeFrames, self.visibleFrames = {}, {}
    _ResetHover(self)
    for frame in pairs(highlighted) do pcall(_RestyleBorders, frame, false) end
    local firstError
    if self.hoverDriver then
        local ok, err = pcall(self.hoverDriver.Hide, self.hoverDriver)
        if not ok then firstError = err end
    end
    for frame in pairs(self.ownedFrames) do
        local ok, err = pcall(self.Release, self, frame)
        if not ok and not firstError then firstError = err end
    end
    if firstError then error(firstError, 0) end
end
