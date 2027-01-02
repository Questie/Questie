-- Temporary playtest controls. The permanent choice between compact rows and dots lives in NativeOptionsTracker.
---@class TrackerBarPrototype
local TrackerBarPrototype = QuestieLoader:CreateModule("TrackerBarPrototype")

---@type BarAppearance
local BarAppearance = QuestieLoader:ImportModule("BarAppearance")
---@type RelevanceSort
local RelevanceSort = QuestieLoader:ImportModule("RelevanceSort")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type QuestieOptionsEngine
local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

-- The options window outlives a profile switch. Resolve the profile and style when each control is used.
---@param key string
---@param value number|string
local function _Set(key, value)
    Questie.db.profile.trackerRowsProto[key] = value
    QuestieTracker:Update()
end

local function _Reset()
    -- Replace the table so obsolete controls from earlier playtests disappear too.
    ---@type table<string, number|string>
    local tuning = {}
    for key, value in pairs(BarAppearance.DEFAULTS) do
        tuning[key] = value
    end
    Questie.db.profile.trackerRowsProto = tuning
    QuestieTracker:Update()
    QuestieOptionsEngine:RefreshStates()
end

local function _ShowRows()
    return Questie.db.profile.trackerDistantQuestStyle == "rows"
end

local function _ShowDots()
    return Questie.db.profile.trackerDistantQuestStyle == "dots"
end

local function _ShowDividerGap()
    return BarAppearance.Get().dividerPosition == "above"
end

-- One slider remembers two gaps. The dots are already centered vertically on their overflow count.
local function _GapKey()
    return _ShowDots() and "dotRowGap" or "firstRowGap"
end

---@param order number
---@param key string|fun():string A fixed field or the gap for the current style.
---@param title string
---@param min number
---@param max number
---@param step number
---@param shown? fun():boolean
---@param isPercent? boolean
local function _Slider(order, key, title, min, max, step, shown, isPercent)
    local function _Key()
        return type(key) == "function" and key() or key
    end

    return {
        type = "slider", order = order, title = title, width = "half",
        min = min, max = max, step = step, isPercent = isPercent, shown = shown,
        get = function() return BarAppearance.Get()[_Key()] end,
        ---@param _ Slider
        ---@param value number
        set = function(_, value) _Set(_Key(), value) end,
    }
end

---Build the playtest controls for the tracker tab. Turning off debug hides the controls and leaves the saved layout in use.
---@return table
function TrackerBarPrototype.GetOptions()
    return {
        type = "container",
        order = 3.6,
        title = "Distant Quest Tuning (Prototype)",
        shown = function() return Questie.db.profile.debugEnabled and RelevanceSort.SummarizesDistantQuests() end,
        enabled = function() return Questie.db.profile.trackerEnabled end,
        items = {
            dividerPosition = {
                type = "dropdown", order = 1, title = "Collapsed divider", width = "half",
                options = function() return {above = "Above", below = "Below", none = l10n("None")} end,
                sortOrder = {"above", "below", "none"},
                get = function() return BarAppearance.Get().dividerPosition end,
                ---@param position string
                set = function(position) _Set("dividerPosition", position) end,
            },
            -- The expanded divider carries the minus button, so only the collapsed divider can be hidden.
            expandedDividerPosition = {
                type = "dropdown", order = 2, title = "Expanded divider", width = "half",
                options = function() return {above = "Above", below = "Below"} end,
                sortOrder = {"above", "below"},
                get = function() return BarAppearance.Get().expandedDividerPosition end,
                ---@param position string
                set = function(position) _Set("expandedDividerPosition", position) end,
            },
            barOffset = _Slider(3, "barOffset", "Divider horizontal offset", -30, 20, 1, _ShowDots),
            dotSpacing = _Slider(4, "dotSpacing", "Dot spacing", 0, 12, 1, _ShowDots),
            firstRowGap = _Slider(5, _GapKey, "Gap below divider", 0, 16, 0.5, _ShowDividerGap),
            maxDots = _Slider(5.5, "maxDots", "Maximum dots", 1, 8, 1, _ShowDots),
            rowsGap = _Slider(6, "gap", "Row spacing", 0, 8, 1, _ShowRows),
            rowsOffset = _Slider(7, "offset", "Row horizontal offset", -20, 20, 1, _ShowRows),
            headerOffset = _Slider(8, "headerOffset", "Header horizontal offset", -20, 60, 1, _ShowRows),
            rowsLength = _Slider(9, "length", "Line length", 0.1, 1, 0.05, _ShowRows, true),
            dividerLength = _Slider(10, "dividerLength", "Divider length", 0.1, 1, 0.05, _ShowRows, true),
            rowsOpacity = _Slider(11, "alpha", "Row opacity", 0.1, 1, 0.05, _ShowRows, true),
            headerOpacity = _Slider(12, "headerAlpha", "Header opacity", 0.1, 1, 0.05, nil, true),
            rowsThickness = _Slider(13, "thickness", "Line thickness", 1, 7, 1, _ShowRows),
            rowsMaxRows = _Slider(14, "maxRows", "Maximum rows", 1, 15, 1, _ShowRows),
            rowsReset = {
                type = "button", order = 15, title = "Reset tuning", btnLabel = "Reset tuning", width = "half",
                func = _Reset,
            },
        },
    }
end
