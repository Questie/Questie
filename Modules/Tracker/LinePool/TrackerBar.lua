---@class TrackerBar
local TrackerBar = QuestieLoader:CreateModule("TrackerBar")
---@type TrackerLayout
local TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")

-- The divider image has four rows, including a single gold stroke. See Icons/originals/tracker/README.md.
local LINE_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-line.png"
local SHADOW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-shadow.png"
local DOT_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-dot.png"
local LINE_ROWS, DIVIDER_CENTER, TITLE_GAP, HEADER_MARGIN = 4, 3, 7, 2
local MINUS_WIDTH, MINUS_GAP = 8, 4
local DOT_SIZE, MAX_DOTS, NUMBER_GAP = 7, 8, 4
-- Both horizontal sliders align with the title at 17. Changing a default must not move this reference.
local TITLE_ALIGNED_OFFSET = 17
local OVERFLOW_NORMAL_COLOR = "|cFFD9D9D9" -- Light grey
local OVERFLOW_HOVER_COLOR = "|cFFFFD100" -- Gold

---@alias TrackerBarColor {r: number, g: number, b: number}
---@class TrackerBarParts
---@field dividerLeft Texture[] The whole divider when closed, its left half when open.
---@field dividerRight Texture[] Only drawn when open.
---@field dividerLength number? Fraction of the title area. Nil while the divider is hidden.
---@field titleMargin number Left edge of the title area in UI units.
---@field clickPadding number Extra button width for a header or strokes shifted into the right margin.
---@field minusSpace number? Width reserved for the minus and both gaps when open.
---@field headerShadow Texture
---@field minus Texture?
---@field minusOutline Texture?
---@field measure FontString? Hidden, uses the quest title font size.
---@field dots Texture[]
---@field words Texture[]
---@field wordShadows Texture[] One shadow per word, indexed like words.
---@field marks Texture[] The active pool, either dots or words. Only the first count textures are visible.
---@field count number
---@field headerAlpha number Opacity of the divider, shadow and minus when the mouse is away.
---@field rowAlpha number Opacity of compact rows when the mouse is away.
---@field text string? Overflow count, including the plus sign. Cleared on every draw.
---@field kind "rows"|"dots"|"expanded"|nil Nil after the line is returned to the pool.

-- Layouts below, in drawing order.
local _DrawDivider, _DrawRows, _DrawDots

-- PixelUtil.GetPixelToUIUnitFactor uses 768 / physicalHeight. Forever 1.60.1 deprecates other parts of PixelUtil.
-- GetPhysicalScreenSize (PixelUtil.lua) and the snapping methods (NineSlice.lua) were checked on classic_era 1.15.9,
-- classic_anniversary 2.5.6, classic_titan 3.80.2, classic 5.5.4 and forever 1.60.1.
---@param units number UI units.
---@param scale number Screen pixels per UI unit.
---@return number units Rounded to whole screen pixels, at least one for visible strokes.
local function _Snap(units, scale)
    return math.max(1, math.floor(units * scale + 0.5)) / scale
end

---@param units number
---@param scale number
local function _Gap(units, scale)
    return units == 0 and 0 or _Snap(units, scale)
end

-- These edges already share a whole-pixel spacing. Snapping them again can change their distance while scrolling.
---@param line TrackerLineFrame
---@param layer string
---@return Texture
local function _UnsnappedTexture(line, layer)
    local texture = line:CreateTexture(nil, layer)
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
    return texture
end

---Size the button and extend the divider from its fixed left edge. The tracker can widen after
---this group is drawn, so the final layout calls this again without remeasuring any words.
---@param line TrackerLineFrame
---@param width number Available line width in UI units, including the title margin.
function TrackerBar.SetWidth(line, width)
    local bar = line.bar
    line:SetWidth(width + bar.clickPadding)
    if not bar.dividerLength then return end

    local span = (width - bar.titleMargin) * bar.dividerLength
    if bar.minusSpace then
        local side = math.max(1, (span - bar.minusSpace) / 2)
        bar.dividerLeft[1]:SetWidth(side)
        bar.dividerRight[1]:SetWidth(side)
    else
        bar.dividerLeft[1]:SetWidth(math.max(1, span))
    end
end

---Draw the expanded divider, compact rows or horizontal dots on a pooled line.
---Call SetWidth with the resulting line width after adding the title margin and padding.
---@param line TrackerLineFrame
---@param options BarLineOptions
---@param marginLeft number Where quest titles start.
---@return number contentWidth Width to reserve for the titles, dots or minus before adding margins.
---@return number height Full clickable height, including divider and padding.
function TrackerBar.Draw(line, options, marginLeft)
    if not line.bar then
        line.bar = {
            dividerLeft = {}, dividerRight = {},
            headerShadow = _UnsnappedTexture(line, "BACKGROUND"),
            dots = {}, words = {}, wordShadows = {}, count = 0,
        }
        line.bar.headerShadow:SetTexture(SHADOW_TEXTURE)
    end
    TrackerBar.Hide(line)
    local bar = line.bar
    bar.kind = options.kind
    -- Keep the units-per-pixel conversion first. Reordering it changes rounding at fractional scales.
    local _, screenHeight = GetPhysicalScreenSize()
    local scale = line:GetEffectiveScale() / (768 / screenHeight)
    local appearance = TrackerLayout.GetBarAppearance()
    bar.headerAlpha = appearance.headerAlpha

    -- Expanded titles start at marginLeft. The +/- button moves inside its slot when quest items are visible.
    local rows = options.kind == "rows" or (options.kind == "expanded" and Questie.db.profile.trackerDistantQuestStyle == "rows")
    local headerLeft, rowLeft
    if rows then
        local origin = marginLeft - TITLE_ALIGNED_OFFSET
        headerLeft = origin + appearance.headerOffset
        rowLeft = origin + appearance.offset
    else
        headerLeft = marginLeft + appearance.barOffset
    end
    bar.clickPadding = rows and TrackerLayout.MARGIN_RIGHT or 0
    bar.titleMargin = marginLeft

    local top, bottom = 0, 0
    if options.dividerPosition ~= "none" then
        bar.dividerLength = rows and appearance.dividerLength or 1
        top, bottom = _DrawDivider(line, options.dividerPosition, headerLeft, scale)
    end

    local width, height
    if options.kind == "expanded" then
        line.label:SetText("")
        width = bar.minusSpace
        if options.dividerPosition == "above" then
            height = top + _Snap(TITLE_GAP, scale)
        else
            height = line.label:GetHeight() + HEADER_MARGIN + Questie.db.profile.trackerQuestPadding
        end
    elseif options.kind == "rows" then
        width, height = _DrawRows(line, options, appearance, scale, top, bottom, rowLeft)
    elseif options.kind == "dots" then
        width, height = _DrawDots(line, options, appearance, scale, top, bottom, marginLeft)
    else
        error("Unknown tracker bar kind: " .. tostring(options.kind))
    end
    TrackerBar.SetHovered(line, false)
    return width, height
end

---Release the visible parts when the line is reused. Keep its textures for the next bar.
---@param line TrackerLineFrame May have never displayed a bar.
function TrackerBar.Hide(line)
    local bar = line.bar
    if not bar then return end
    bar.dividerLength, bar.minusSpace = nil, nil
    for _, row in ipairs(bar.dividerLeft) do row:Hide() end
    bar.headerShadow:Hide()
    if bar.kind == "expanded" then
        for _, row in ipairs(bar.dividerRight) do row:Hide() end
        bar.minus:Hide()
        bar.minusOutline:Hide()
    end
    for i = 1, bar.count do
        bar.marks[i]:Hide()
        if bar.kind == "rows" then
            bar.wordShadows[i]:Hide()
        end
    end
    bar.count, bar.text, bar.kind = 0, nil, nil
end

---Brighten the header and compact rows on hover. Dots keep their quest colors at full opacity.
---@param line TrackerLineFrame
---@param isHovered boolean
function TrackerBar.SetHovered(line, isHovered)
    local bar = line.bar
    local headerAlpha = isHovered and 1 or bar.headerAlpha
    if bar.dividerLength then
        bar.headerShadow:SetAlpha(headerAlpha)
        for _, row in ipairs(bar.dividerLeft) do row:SetAlpha(headerAlpha) end
    end
    if bar.kind == "expanded" then
        for _, row in ipairs(bar.dividerRight) do row:SetAlpha(headerAlpha) end
        bar.minus:SetAlpha(headerAlpha)
        bar.minusOutline:SetAlpha(headerAlpha)
        if isHovered then
            bar.minus:SetVertexColor(1, 0.82, 0, 1)
        else
            bar.minus:SetVertexColor(0.85, 0.85, 0.85, 1)
        end
    elseif bar.kind == "rows" then
        local alpha = isHovered and 1 or bar.rowAlpha
        for i = 1, bar.count do
            bar.words[i]:SetAlpha(alpha)
            bar.wordShadows[i]:SetAlpha(alpha)
        end
    end
    if bar.text then
        local color = isHovered and OVERFLOW_HOVER_COLOR or OVERFLOW_NORMAL_COLOR
        line.label:SetText(color .. bar.text .. "|r")
    end
end

---@param line TrackerLineFrame
---@param layer string
---@param shade number
---@return Texture
local function _Stroke(line, layer, shade)
    local texture = _UnsnappedTexture(line, layer)
    texture:SetColorTexture(shade, shade, shade, 1)
    return texture
end

-- Dots and strokes keep their own texture and snapping setup across style changes.
---@param line TrackerLineFrame
---@param color TrackerBarColor
---@return Texture
local function _NextMark(line, color)
    local bar = line.bar
    local i = bar.count + 1
    local mark = bar.marks[i]
    if not mark then
        if bar.kind == "dots" then
            -- A dot needs snapping to keep its round outline sharp at fractional scroll offsets.
            mark = line:CreateTexture(nil, "ARTWORK")
            mark:SetTexture(DOT_TEXTURE)
            mark:SetSnapToPixelGrid(true)
            mark:SetTexelSnappingBias(1)
        else
            mark = _Stroke(line, "ARTWORK", 1)
            bar.wordShadows[i] = _Stroke(line, "BORDER", 0)
        end
        bar.marks[i] = mark
    end
    bar.count = i
    mark:SetVertexColor(color.r, color.g, color.b, 1)
    mark:ClearAllPoints()
    mark:Show()
    return mark
end

-- Equal halves keep the minus centered as the divider grows from the left.
---@param line TrackerLineFrame
---@param scale number
---@param gap number
---@param dividerHeight number
---@return number width
local function _DrawMinus(line, scale, gap, dividerHeight)
    local bar = line.bar
    if not bar.minus then
        bar.minus = _Stroke(line, "ARTWORK", 1)
        bar.minusOutline = _UnsnappedTexture(line, "BORDER")
        bar.minusOutline:SetColorTexture(0, 0, 0, 0.9)
        bar.minusOutline:SetPoint("CENTER", bar.minus, "CENTER")
    end
    local width, thickness = _Snap(MINUS_WIDTH, scale), _Snap(2, scale)
    bar.minus:ClearAllPoints()
    bar.minus:SetPoint("LEFT", bar.dividerLeft[1], "TOPRIGHT", gap, -dividerHeight / 2)
    bar.minus:SetSize(width, thickness)
    bar.minusOutline:SetSize(width + 2 / scale, thickness + 2 / scale)
    bar.minusOutline:Show()
    bar.minus:Show()
    return width
end

-- Forever at 1.2 pixels per unit drew the four-row image three or five pixels high in the same list.
-- Sample the center of each source row across its width. Only the first row needs positioning on redraw.
---@param line TrackerLineFrame
---@param rows Texture[]
---@param rowHeight number
---@param below boolean
---@param uLeft number
---@param uRight number
local function _PrepareDividerRows(line, rows, rowHeight, below, uLeft, uRight)
    for i = 1, LINE_ROWS do
        local row = rows[i]
        if not row then
            row = _UnsnappedTexture(line, "BACKGROUND")
            row:SetTexture(LINE_TEXTURE)
            if i > 1 then
                row:SetPoint("TOPLEFT", rows[i - 1], "BOTTOMLEFT")
                row:SetPoint("TOPRIGHT", rows[i - 1], "BOTTOMRIGHT")
            end
            rows[i] = row
        end
        local v = (i - 0.5) / LINE_ROWS
        if below then v = 1 - v end
        row:SetTexCoord(uLeft, uRight, v, v)
        row:SetHeight(rowHeight)
        row:Show()
    end
    rows[1]:ClearAllPoints()
end

---@param line TrackerLineFrame
---@param position "above"|"below"
---@param x number Left edge relative to the clickable line, in UI units.
---@param scale number
---@return number topInset Space before the summary or first expanded quest.
---@return number bottomInset Space to reserve after the summary.
_DrawDivider = function(line, position, x, scale)
    local bar = line.bar
    local left, shadow = bar.dividerLeft, bar.headerShadow
    local rowHeight = _Snap(1, scale)
    local height = LINE_ROWS * rowHeight
    local below = position == "below"
    local expanded = bar.kind == "expanded"

    local anchor, y
    if not below then
        anchor, y = "TOPLEFT", -_Snap(DIVIDER_CENTER, scale)
    elseif expanded then
        anchor, y = "LEFT", 0
    else
        anchor, y = "BOTTOMLEFT", Questie.db.profile.trackerQuestPadding + height / 2
    end

    -- A closed group uses the whole image. Opening it makes a gap around the minus.
    local right = expanded and bar.dividerRight or left
    _PrepareDividerRows(line, left, rowHeight, below, 0, expanded and 0.5 or 1)
    left[1]:SetPoint("TOPLEFT", line, anchor, x, y + height / 2)
    if expanded then
        local gap = _Snap(MINUS_GAP, scale)
        bar.minusSpace = _DrawMinus(line, scale, gap, height) + 2 * gap
        _PrepareDividerRows(line, right, rowHeight, below, 0.5, 1)
        right[1]:SetPoint("TOPLEFT", bar.minus, "RIGHT", gap, height / 2)
    end

    -- The shadow always fades towards the quests.
    local near, far = below and "BOTTOM" or "TOP", below and "TOP" or "BOTTOM"
    local edge = below and 1 or LINE_ROWS
    shadow:ClearAllPoints()
    shadow:SetPoint(near .. "LEFT", left[edge], far .. "LEFT")
    shadow:SetPoint(near .. "RIGHT", right[edge], far .. "RIGHT")
    shadow:SetTexCoord(0, 1, below and 1 or 0, below and 0 or 1)
    shadow:SetHeight(_Snap(line.label:GetHeight() + 2 * HEADER_MARGIN - height, scale))
    shadow:Show()
    if below then return 0, height end
    return height / 2 - y, 0
end

-- Both summaries measure the count before positioning it next to the dots or below the last row.
---@param line TrackerLineFrame
---@param remaining number Quests beyond the visible limit.
---@return number width Text width without the label's padding.
local function _Overflow(line, remaining)
    local label = line.label
    line.bar.text = remaining > 0 and ("+" .. remaining) or nil
    label:SetText(line.bar.text or "")
    local width = remaining > 0 and label:GetUnboundedStringWidth() or 0
    label:SetWidth(width + 2)
    label:ClearAllPoints()
    return width
end

---@param line TrackerLineFrame
---@param options TrackerBarRows
---@param settings TrackerBarAppearance
---@param scale number
---@param top number Reserved for the divider above, in UI units.
---@param bottom number Reserved for the divider below, in UI units.
---@param left number Left edge of the strokes and overflow count.
---@return number width
---@return number height
_DrawRows = function(line, options, settings, scale, top, bottom, left)
    local bar = line.bar
    bar.marks, bar.rowAlpha = bar.words, settings.alpha
    if not bar.measure then
        bar.measure = line:CreateFontString(nil, "OVERLAY")
        bar.measure:Hide()
    end
    local font, fontSize, flags = TrackerLayout.GetQuestTitleFont()
    bar.measure:SetFont(font, fontSize, flags)
    ---@param text string
    local function _Width(text)
        bar.measure:SetText(text)
        return bar.measure:GetUnboundedStringWidth()
    end

    -- Measure an interior space because trailing spaces are ignored.
    local space = _Width("x x") - _Width("xx")
    local thickness, rowHeight = _Snap(settings.thickness, scale), _Snap(DOT_SIZE, scale)
    local rowGap = _Gap(settings.gap, scale)
    local stride = rowHeight + rowGap
    local inset = (rowHeight - thickness) / 2
    -- The gap starts at the divider and ends at the visible stroke, regardless of its thickness.
    local first = top > 0 and top + _Gap(settings.firstRowGap, scale) - inset or HEADER_MARGIN
    local pixel = 1 / scale
    local widestTitle = 0
    for i, title in ipairs(options.questNames) do
        local y = first + (i - 1) * stride + inset
        local plain = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        -- Size the tracker from the expanded title so changing stroke length leaves the divider in place.
        local titleWidth = _Width(plain)
        widestTitle = math.max(widestTitle, titleWidth)

        -- Subtract the remaining text to locate the next word. Snap both edges relative to the title,
        -- since rounding each word and space separately lets the strokes drift across a long row.
        local start, minimumX = 0, 0
        for spaces, nextWord in plain:gmatch("%S+(%s*)()") do
            local nextStart, finish = titleWidth, titleWidth
            if nextWord <= #plain then
                nextStart = titleWidth - _Width(plain:sub(nextWord))
                finish = nextStart - #spaces * space
            end
            local x = math.max(start, minimumX)
            local width = math.max(pixel, _Snap(finish * settings.length, scale) - start)
            local mark = _NextMark(line, options.questColors[i])
            mark:SetPoint("TOPLEFT", line, "TOPLEFT", left + x, -y)
            mark:SetSize(width, thickness)
            local shadow = bar.wordShadows[bar.count]
            shadow:ClearAllPoints()
            shadow:SetPoint("TOPLEFT", mark, "TOPLEFT", pixel, -pixel)
            shadow:SetSize(width, thickness)
            shadow:Show()
            -- Keep very short strokes distinct without taking space from the following word.
            minimumX = x + width + 2 * pixel
            start = _Snap(nextStart * settings.length, scale)
        end
    end

    local textWidth = _Overflow(line, #options.questColors - #options.questNames)
    local height = first + #options.questNames * stride
    line.label:SetPoint("TOPLEFT", line, "TOPLEFT", left, -height)
    if bar.text then
        height = height + line.label:GetHeight() + bottom
    else
        -- The last row may already leave room for the bottom divider.
        height = height + math.max(0, bottom - rowGap - inset)
    end
    return math.max(widestTitle, textWidth), height + Questie.db.profile.trackerQuestPadding
end

---@param line TrackerLineFrame
---@param options TrackerBarDots
---@param settings TrackerBarAppearance
---@param scale number
---@param top number Reserved for the divider above, in UI units.
---@param bottom number Reserved for the divider below, in UI units.
---@param margin number Left edge of quest titles in UI units.
---@return number width
---@return number height
_DrawDots = function(line, options, settings, scale, top, bottom, margin)
    local bar = line.bar
    bar.marks = bar.dots
    local count = math.min(#options.questColors, MAX_DOTS)
    local textWidth = _Overflow(line, #options.questColors - count)
    local size, gap = _Snap(DOT_SIZE, scale), _Gap(settings.dotSpacing, scale)
    local dotsWidth = count > 0 and count * (size + gap) - gap or 0
    local width = dotsWidth + (bar.text and NUMBER_GAP + textWidth or 0)
    local left = margin / 2 + settings.barOffset - width / 2

    -- Keep dots centered on the overflow count as the objective font changes.
    if top > 0 then top = top + _Gap(settings.dotRowGap, scale) end
    local labelHeight = line.label:GetHeight()
    local rowHeight = math.max(size, labelHeight)
    local y = -top - (rowHeight - size) / 2
    for i = 1, count do
        local dot = _NextMark(line, options.questColors[i])
        dot:SetPoint("TOPLEFT", line, "TOP", left + (i - 1) * (size + gap), y)
        dot:SetSize(size, size)
    end
    line.label:SetPoint("TOPLEFT", line, "TOP", left + dotsWidth + NUMBER_GAP, -top - (rowHeight - labelHeight) / 2)

    -- A bottom divider needs its full thickness clear of both the dots and the count.
    local extra = options.dividerPosition == "none" and HEADER_MARGIN or bottom
    return width, top + rowHeight + extra + Questie.db.profile.trackerQuestPadding
end
