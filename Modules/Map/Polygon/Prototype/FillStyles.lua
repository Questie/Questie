---PROTOTYPE, to remove before merging: fill styles tried around the player on the minimap, their settings
---under Map > Blobs, and the window comparing them (PatternLab). See README.md. It only reaches the minimap
---through MinimapCanvas.TryFillStyle; without this folder the minimap draws MinimapCanvas.FILL_STYLE.
---@class PrototypeFillStyles
local FillStyles = QuestieLoader:CreateModule("PrototypeFillStyles")

---@type MinimapCanvas
local MinimapCanvas = QuestieLoader:ImportModule("MinimapCanvas")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieOptionsEngine
local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
---@type PatternLab
local PatternLab = QuestieLoader:ImportModule("PatternLab")

FillStyles.PATH = QuestieLib.AddonPath .. "Modules\\Map\\Polygon\\Prototype\\"
local IMAGES = FillStyles.PATH .. "Images\\"
local FINAL = MinimapCanvas.FILL_STYLE

-- Styles

---@type table<string, MinimapFillStyle>
FillStyles.styles = {}
---@type table<string, string>
FillStyles.labels = {}
---@type string[]
FillStyles.order = {}

local function _Add(key, label, style)
    FillStyles.styles[key], FillStyles.labels[key] = style, label
    FillStyles.order[#FillStyles.order + 1] = key
end

---A pattern of its own inside the hole, so it moves with the player.
local function _Hole(image)
    return {hole = IMAGES .. image .. ".png"}
end

---A pattern on the ground, faded as the final style's.
local function _Ground(image, tile)
    return {hole = FINAL.hole, pattern = IMAGES .. image .. ".png", patternMask = FINAL.patternMask, tile = tile or 24}
end

---A pattern on the ground with masks of its own.
local function _GroundMasked(image, tile, hole, patternMask)
    return {hole = IMAGES .. hole .. ".png", pattern = IMAGES .. image .. ".png", patternMask = IMAGES .. patternMask .. ".png",
        tile = tile}
end

_Add("cone", "Cone", {hole = QuestieLib.AddonPath .. "Icons\\minimap-player-mask.tga"})
_Add("core", "Clear core", {hole = FINAL.hole})
_Add("hatch", "Hatched", _Hole("hatch"))
_Add("halftone", "Halftone", _Hole("halftone"))
_Add("halo", "Halo", _Hole("halo"))
_Add("extra1", "Sparse hatch", _Hole("extra1"))
_Add("extra2", "Cored halftone", _Hole("extra2"))
_Add("groundHatch", "Ground: hatched", _Ground("hatch-tile"))
_Add("groundHatchFine", "Ground: fine hatch", _Ground("hatch-fine"))
_Add("groundHatchBold", "Ground: bold hatch", _Ground("hatch-bold"))
_Add("groundHatchWide", "Ground: wide hatch", _Ground("hatch-tile", 40))
_Add("groundHatchBack", "Ground: hatch, other diagonal", _Ground("hatch-back"))
_Add("groundCross", "Ground: cross-hatch", _Ground("cross"))
_Add("groundGrid", "Ground: grid", _Ground("grid"))
_Add("groundDots", "Ground: dots", _Ground("dots"))
_Add("groundDotsOffset", "Ground: offset dots", _Ground("dots-offset"))
_Add("groundChevrons", "Ground: chevrons", _Ground("chevrons"))
_Add("groundWaves", "Ground: waves", _Ground("waves"))
_Add("groundStipple", "Ground: stipple", _Ground("stipple"))
_Add("groundHatchHalo", "Ground: halo with hatch", _GroundMasked("hatch-tile", 24, "halo", "halo-near"))
_Add("groundInkHatch", "Ground: inked hatch", _Ground("ink-hatch", 48))
_Add("groundInkSoft", "Ground: inked hatch, soft (final)", FINAL)
_Add("groundInkBrush", "Ground: inked hatch, brushed", _Ground("ink-hatch-brush", 48))
_Add("groundInkNotched", "Ground: inked hatch, notched", _Ground("ink-hatch-notched", 48))
_Add("groundInkBrushSoft", "Ground: inked hatch, brushed and soft", _Ground("ink-hatch-brush-soft", 48))
_Add("groundInkBrushNotched", "Ground: inked hatch, brushed and notched", _Ground("ink-hatch-brush-notched", 48))
_Add("groundWash", "Ground: painted wash", _Ground("wash", 80))
_Add("groundBrush", "Ground: brush strokes", _Ground("brush", 64))
for _, name in ipairs({
    {key = "groundCobble", label = "cobble", image = "fable-cobble"},
    {key = "groundThatch", label = "thatch", image = "fable-thatch"},
    -- Sparse, so its hole keeps a faint wash of the fill under the marks.
    {key = "groundPenCrosses", label = "pen crosses", image = "fable-crosses", hole = "fable-crosses-hole", mask = "fable-crosses-near"},
    {key = "groundVermicule", label = "worm tracks", image = "fable-vermicule"},
}) do
    for _, look in ipairs({{"", "", ""}, {"Soft", ", soft", "-soft"}, {"SuperSoft", ", super soft", "-supersoft"},
        {"SuperSoftStrong", ", super soft, strong", "-supersoft-strong"}}) do
        local image = name.image .. look[3]
        _Add(name.key .. look[1], "Ground: " .. name.label .. look[2],
            name.hole and _GroundMasked(image, 96, name.hole, name.mask) or _Ground(image, 96))
    end
end

-- Settings
-- Kept in the profile without AceDB defaults or a migration, so removing them leaves nothing behind but
-- unused keys.

local DEFAULTS = {minimapPlayerFillMaskStyle = "groundInkSoft", minimapPlayerFillMaskSize = 150, minimapPlayerLineMaskSize = 38}

---@param key "minimapPlayerFillMaskStyle"|"minimapPlayerFillMaskSize"|"minimapPlayerLineMaskSize"
function FillStyles.Get(key)
    local value = Questie.db.profile[key]
    if value == nil then return DEFAULTS[key] end
    return value
end

---Draws the minimap with the settings.
function FillStyles.Apply()
    local key = FillStyles.Get("minimapPlayerFillMaskStyle")
    local style = FillStyles.styles[key]
    if not style then
        Questie.Error("Unknown prototype fill style " .. tostring(key) .. ", drawing the final one")
        style = FINAL
    end
    MinimapCanvas.TryFillStyle(style, FillStyles.Get("minimapPlayerFillMaskSize"), FillStyles.Get("minimapPlayerLineMaskSize"))
end

function FillStyles.Set(key, value)
    Questie.db.profile[key] = value
    FillStyles.Apply()
end

-- The first layer is added once the profile exists.
hooksecurefunc(MinimapCanvas, "AddLayer", function() FillStyles.Apply() end)

local function _Slider(key, order, title, min, max, step)
    return {
        type = "slider",
        order = order,
        title = title,
        tooltip = "Default: " .. DEFAULTS[key],
        width = "half",
        min = min,
        max = max,
        step = step,
        get = function() return FillStyles.Get(key) end,
        set = function(_, value) FillStyles.Set(key, value) end,
    }
end

local initializeMapTab = QuestieOptionsEngine.tabs.map.Initialize
function QuestieOptionsEngine.tabs.map:Initialize()
    local tab = initializeMapTab(self)
    tab.items.prototypeLineHoleSize = _Slider("minimapPlayerLineMaskSize", 0.4, "Minimap player hole size (lines)", 10, 100, 1)
    tab.items.prototypeFillHoleSize = _Slider("minimapPlayerFillMaskSize", 0.5, "Minimap player hole size (area fill)", 10, 200, 2)
    tab.items.prototypeFillStyle = {
        type = "dropdown",
        order = 0.6,
        title = "Minimap player hole style (area fill)",
        width = "half",
        options = FillStyles.labels,
        sortOrder = FillStyles.order,
        get = function() return FillStyles.Get("minimapPlayerFillMaskStyle") end,
        set = function(key) FillStyles.Set("minimapPlayerFillMaskStyle", key) end,
    }
    tab.items.prototypePatternLab = {
        type = "button",
        order = 0.7,
        title = "Compare fill styles",
        btnLabel = "Compare fill styles",
        tooltip = "Opens a window comparing the fill styles side by side on minimap art.",
        width = "half",
        func = function() PatternLab.Toggle() end,
    }
    return tab
end
