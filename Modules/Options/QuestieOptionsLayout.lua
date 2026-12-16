local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---Arranges settings controls on a canvas.
---
---Build creates the controls once, and Place gives them their positions. A search only places them again, without the
---controls that don't match, because WoW never frees frames: rebuilding would leave the old controls behind each time.
---
---Rows are filled left to right until the next control does not fit. A finished row is then aligned, because the
---tallest control is only known once wrapped text, including longer translations, has been measured.
---@class QuestieOptionsLayout
local QuestieOptionsLayout = QuestieLoader:CreateModule("QuestieOptionsLayout")

---@type QuestieOptionsControls
local QuestieOptionsControls = QuestieLoader:ImportModule("QuestieOptionsControls")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type utf8
local utf8 = QuestieLoader:ImportModule("utf8")

local HORIZONTAL_GAP = 10
local VERTICAL_GAP = 10
-- A container's title is drawn above it
local CONTAINER_TITLE_HEIGHT = 24
-- A container sharing its row has its border right at its edge, with no room outside of it like a container filling its
-- row has. So it keeps its controls this far in from its border on either side, as much as a container nested once has.
local SHARED_ROW_CONTAINER_PADDING = QuestieOptionsControls.ROOT_INDENT / 2

local NAMED_WIDTHS = {
    half = 0.5,
    full = 1.0,
    third = 0.32,
    quarter = 0.24,
}

---@param value string|table|nil A string, or a table of l10n format arguments
---@return string?
local function _Translate(value)
    if value == nil or value == "" then
        return value
    end
    if type(value) == "table" then
        return l10n(unpack(value))
    end
    return l10n(value)
end

---@param itemsTable table<string, table>
---@return table[] items Sorted by their order field
local function _GetSortedItems(itemsTable)
    local sorted = {}
    for _, data in pairs(itemsTable) do
        table.insert(sorted, data)
    end
    table.sort(sorted, function(a, b)
        return (a.order or 999) < (b.order or 999)
    end)
    return sorted
end

---@param value string|table|nil
---@return string
local function _SearchText(value)
    value = _Translate(value)
    return value and tostring(value) or ""
end

---@param query string?
---@return string[] terms
local function _GetSearchTerms(query)
    local normalized = utf8.lower(strtrim(query or ""))
    local terms = {}
    for term in normalized:gmatch("%S+") do
        table.insert(terms, term)
    end
    return terms
end

---Every typed letter looks at every option of every tab, and translating and lowercasing all of them takes long.
---Their texts stay the same until the UI is reloaded, which changing the locale does as well.
---@type table<table, string> By item
local searchableTexts = setmetatable({}, {__mode = "k"})

---@param item table
---@return string
local function _GetSearchableText(item)
    local searchableText = searchableTexts[item]
    if not searchableText then
        searchableText = utf8.lower(table.concat({
            _SearchText(item.title),
            _SearchText(item.description),
            _SearchText(item.tooltip),
            _SearchText(item.btnLabel),
        }, " "))
        searchableTexts[item] = searchableText
    end
    return searchableText
end

---@param item table Item definition as the tab file wrote it
---@return boolean
local function _IsShownNow(item)
    return item.shown == nil or item.shown() == true
end

---@param item table
---@param terms string[]
---@return boolean
local function _MatchesItemText(item, terms)
    if item.visible == false then
        return false
    end

    local searchableText = _GetSearchableText(item)
    for _, term in ipairs(terms) do
        if not string.find(searchableText, term, 1, true) then
            return false
        end
    end
    return true
end

---@param item table
---@param terms string[]
---@return boolean matches
---@return boolean directMatch
local function _MatchesItem(item, terms)
    if item.visible == false or (not _IsShownNow(item)) then
        return false, false
    end

    if _MatchesItemText(item, terms) then
        return true, true
    end

    for _, child in pairs(item.items or {}) do
        if _MatchesItem(child, terms) then
            return true, false
        end
    end

    return false, false
end

---@param item table
---@param query string?
---@return boolean
function QuestieOptionsLayout.MatchesSearch(item, query)
    local terms = _GetSearchTerms(query)
    return #terms == 0 or _MatchesItem(item, terms)
end

---Applies defaults and translations, so controls never have to handle missing fields.
---@param rawItem table An entry of a tab's items table
---@return table item
local function _NormalizeItem(rawItem)
    local item = {
        order = rawItem.order or 0,                                -- the index used to sort control and tab hierarchy, required for all items
        type = rawItem.type or "",                                 -- see the list of control types in QuestieOptionsEngine
        title = _Translate(rawItem.title),                         -- user-readable text label
        description = _Translate(rawItem.description),             -- description of the control, appears below the label in small white text
        tooltip = _Translate(rawItem.tooltip),                     -- text shown in tooltip when hovering over control (longer description)
        get = rawItem.get,                                         -- function used to determine what state the control should show (get value of variable)
        set = rawItem.set,                                         -- function used to set the target variable when the control is used
        value = rawItem.value,                                     -- radio button value for this control
        width = rawItem.width or 0.5,                              -- screen width this control occupies where 1 = 100%; also accepts the names in NAMED_WIDTHS
        newline = rawItem.newline or false,                        -- if true, force this element to be at the start of a new line
        visible = rawItem.visible == nil or rawItem.visible,       -- whether this control is shown; only checked when the tab is defined, mainly to filter options by client expansion level
        shown = rawItem.shown,                                     -- function returning whether this control is shown now, for one that depends on another setting; checked whenever the settings change
        enabled = rawItem.enabled == nil or rawItem.enabled,       -- whether this control is enabled or disabled; this is re-evaluated upon any settings change
        min = rawItem.min or 0,                                    -- the minimum value for a slider (left)
        max = rawItem.max or 10,                                   -- the maximum value for a slider (right)
        step = rawItem.step or 0.1,                                -- the size of the 'steps' along a slider
        showValue = rawItem.showValue == nil or rawItem.showValue, -- whether or not to show the raw value beneath a slider
        isPercent = rawItem.isPercent or false,                    -- if true, displays slider values as a percentage (1.0 -> 100%)
        minLabel = _Translate(rawItem.minLabel),                   -- label shown on the left side of a slider; if nil, show min value
        maxLabel = _Translate(rawItem.maxLabel),                   -- label shown on the right side of a slider; if nil, show max value
        options = rawItem.options,                                 -- a list of entries within a dropdown
        sortOrder = rawItem.sortOrder,                             -- a sorted table of keys matching item.options that can be used as a sort order
        items = rawItem.items,                                     -- a nested table of controls within a container
        titleAlign = rawItem.titleAlign,                           -- title text alignment
        titleSize = rawItem.titleSize,                             -- title text font size
        titleFormat = rawItem.titleFormat,                         -- function used to format title text (for instance, to colorize after translating raw string)
        descriptionAlign = rawItem.descriptionAlign or "LEFT",     -- description text alignment
        descriptionSize = rawItem.descriptionSize,                 -- description text font size
        func = rawItem.func,                                       -- function called when control is pressed (buttons only)
        align = rawItem.align or "LEFT",                           -- control alignment within its spacer/wrapper (only noticeable with buttons)
        btnLabel = _Translate(rawItem.btnLabel),                   -- text label placed on a button (may differ from title used in tooltips)
        fonts = rawItem.fonts,                                     -- list of fonts to select from
        hasOpacity = rawItem.hasOpacity or false,                  -- whether a colorPicker should show an alpha selector alongside RGB
        textBoxCharLimit = rawItem.textBoxCharLimit,               -- max number of characters for a text box
    }

    if item.titleAlign == nil then
        item.titleAlign = item.type == "divider" and "CENTER" or "LEFT"
    end

    item.width = NAMED_WIDTHS[item.width] or item.width
    -- A container fills its row unless it asks for less; two of half width share a row
    if item.type == "divider" or (item.type == "container" and rawItem.width == nil) then
        item.width = 1.0
    end

    return item
end

---Makes containers sharing a row as tall as the row, so their borders end together whatever each of them shows.
---@param rowContainers {control: QuestieOptionsControl, titleHeight: number}[]
---@param rowHeight number
local function _StretchContainersToRow(rowContainers, rowHeight)
    for _, container in ipairs(rowContainers) do
        container.control:SetHeight(rowHeight - container.titleHeight)
    end
end

---Centers controls shorter than the tallest one of their row. Containers are not in the list: they stay at the top.
---@param rowControls QuestieOptionsControl[]
---@param rowHeight number
---@param rowY number
local function _AlignRowVertically(rowControls, rowHeight, rowY)
    if #rowControls < 2 then
        return
    end

    for _, control in ipairs(rowControls) do
        local height = control:GetHeight()
        if height < rowHeight then
            -- Keep the X coordinate so horizontal flow stays intact
            local point, relativeTo, relativePoint, x = control:GetPoint(1)
            control:SetPoint(point, relativeTo, relativePoint, x, rowY - (rowHeight - height) / 2)
        end
    end
end

---@param item table Normalized item definition
---@param maxWidth number
---@return number
local function _GetControlWidth(item, maxWidth)
    -- A control sharing its row leaves room for half of the gap to its neighbor
    if item.width < 1.0 then
        return maxWidth * item.width - HORIZONTAL_GAP / 2
    end
    return maxWidth * item.width
end

---@class QuestieOptionsEntry
---@field rawItem table Item definition as the tab file wrote it, which is what a search looks at
---@field control QuestieOptionsControl
---@field contents QuestieOptionsArea? What is inside of a container

---The controls of a canvas or container
---@class QuestieOptionsArea
---@field parentFrame Frame
---@field maxWidth number
---@field level number Nesting depth, starting at 1 for the canvas itself
---@field indent number Space left of the controls: the canvas's margin, or the padding of a container sharing its row
---@field entries QuestieOptionsEntry[] In display order

---Creates the controls of a canvas or container. They have no position yet, which is up to Place.
---Must run in a coroutine when onControlCreated yields, which it may do for any control.
---@param parentFrame Frame
---@param rawItems table<string, table> Item definitions by key
---@param maxWidth number
---@param level number Nesting depth, starting at 1 for the canvas itself
---@param onControlCreated fun(control: QuestieOptionsControl)
---@return QuestieOptionsArea
function QuestieOptionsLayout.Build(parentFrame, rawItems, maxWidth, level, onControlCreated)
    ---@type QuestieOptionsArea
    local area = {
        parentFrame = parentFrame,
        maxWidth = maxWidth,
        level = level,
        indent = level == 1 and QuestieOptionsControls.ROOT_INDENT or 0,
        entries = {},
    }

    for _, rawItem in ipairs(_GetSortedItems(rawItems)) do
        local item = _NormalizeItem(rawItem)

        if item.visible ~= false then
            local control = QuestieOptionsControls.Create(parentFrame, item, _GetControlWidth(item, maxWidth), level)
            ---@type QuestieOptionsEntry
            local entry = {rawItem = rawItem, control = control}
            table.insert(area.entries, entry)
            onControlCreated(control)

            if item.type == "container" and item.items then
                local padding = item.width < 1.0 and SHARED_ROW_CONTAINER_PADDING or 0
                entry.contents = QuestieOptionsLayout.Build(
                    control.contentArea, item.items, _GetControlWidth(item, maxWidth) - 2 * padding, level + 1, onControlCreated
                )
                entry.contents.indent = padding
            end
        end
    end

    return area
end

---Whether each control with a `shown` condition is shown now, as text. When it differs from the text of the last Place,
---the controls need placing again.
---@param area QuestieOptionsArea
---@return string shownState Empty when no control has a condition
function QuestieOptionsLayout.GetShownState(area)
    local states = {}
    local function _Collect(currentArea)
        for _, entry in ipairs(currentArea.entries) do
            if entry.rawItem.shown then
                states[#states + 1] = _IsShownNow(entry.rawItem) and "1" or "0"
            end
            if entry.contents then
                _Collect(entry.contents)
            end
        end
    end
    _Collect(area)
    return table.concat(states)
end

---Places the controls matching a search and shown now, and hides the others. Creates nothing, so it can run for every
---search and every change of a setting that shows or hides another.
---@param area QuestieOptionsArea
---@param searchQuery string? Without one, every control is placed
---@param forceInclude boolean? Place every control, because the title of what they are in matches the search
---@return number height Height used by the placed controls
---@return number visibleCount Number of controls placed
function QuestieOptionsLayout.Place(area, searchQuery, forceInclude)
    local maxWidth = area.maxWidth
    local cursorX = 0
    local cursorY = area.level > 1 and -10 or 0 -- Containers leave room for their art at the top
    local rowHeight = 0
    local rowControls = {}
    local rowContainers = {}
    local visibleCount = 0
    local searchTerms = _GetSearchTerms(searchQuery)

    local function ShouldInclude(rawItem)
        if not _IsShownNow(rawItem) then
            return false, false
        end
        if #searchTerms == 0 or forceInclude then
            return true, forceInclude
        end

        local matches, directMatch = _MatchesItem(rawItem, searchTerms)
        return matches, directMatch
    end

    for _, entry in ipairs(area.entries) do
        local control = entry.control
        local item = control.itemData
        local includeControl, includeContents = ShouldInclude(entry.rawItem)

        control:SetShown(includeControl)

        if includeControl then
            visibleCount = visibleCount + 1
            local isFullWidth = item.width == 1.0
            local controlWidth = _GetControlWidth(item, maxWidth)

            local needsNewRow = cursorX + controlWidth > maxWidth
                or item.type == "divider"
                or item.newline == true
                or (isFullWidth and cursorX > 0)

            -- Containers aren't in rowControls, so whether the row has begun shows in the cursor
            if needsNewRow and cursorX > 0 then
                _AlignRowVertically(rowControls, rowHeight, cursorY)
                _StretchContainersToRow(rowContainers, rowHeight)
                wipe(rowControls)
                wipe(rowContainers)
                cursorY = cursorY - rowHeight - VERTICAL_GAP
                cursorX = 0
                rowHeight = 0
            end

            -- A container's title is drawn above it, inside of the container's own slot of the row
            local titleHeight = (item.type == "container" and item.title) and CONTAINER_TITLE_HEIGHT or 0

            local x = cursorX + area.indent

            control:SetPoint("TOPLEFT", area.parentFrame, "TOPLEFT", x, cursorY - titleHeight)
            if item.type ~= "container" then
                table.insert(rowControls, control)
            end

            if entry.contents then
                local contentHeight, contentCount = QuestieOptionsLayout.Place(
                    entry.contents, searchQuery, forceInclude or includeContents
                )
                visibleCount = visibleCount + contentCount
                control:SetHeight(contentHeight + VERTICAL_GAP)
                table.insert(rowContainers, {control = control, titleHeight = titleHeight})
            end

            if control:GetHeight() + titleHeight > rowHeight then
                rowHeight = control:GetHeight() + titleHeight
            end

            -- Full-width controls finish their row right away
            if isFullWidth then
                cursorY = cursorY - rowHeight - VERTICAL_GAP
                cursorX = 0
                rowHeight = 0
                wipe(rowControls)
                wipe(rowContainers)
            else
                cursorX = cursorX + controlWidth + HORIZONTAL_GAP
            end
        end
    end

    _AlignRowVertically(rowControls, rowHeight, cursorY)
    _StretchContainersToRow(rowContainers, rowHeight)

    return math.abs(cursorY - rowHeight), visibleCount
end

return QuestieOptionsLayout
