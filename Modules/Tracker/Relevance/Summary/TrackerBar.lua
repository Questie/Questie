---@class TrackerBar
local TrackerBar = QuestieLoader:CreateModule("TrackerBar")

---@type BarAppearance
local BarAppearance = QuestieLoader:ImportModule("BarAppearance")
---@type TrackerLayout
local TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

-- The divider image has four rows, including a single gold stroke. See Icons/originals/tracker/README.md.
local LINE_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-line.png"
local SHADOW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-shadow.png"
local DOT_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\tracker\\bar-dot.png"
local PLUS_TEXTURE = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS_TEXTURE = "Interface\\Buttons\\UI-MinusButton-Up"

local LINE_ROWS, TITLE_GAP, HEADER_MARGIN, CAPTION_GAP = 4, 7, 2, 6
local DOT_SIZE, NUMBER_GAP = 7, 4
local MIN_SIDE_SPACE = 30
local DOT_HEADER_INSET_PIXELS = 8
local DOT_DIVIDER_LIFT_PIXELS = 3
-- Both horizontal sliders align with the title at 17. Changing a default must not move this reference.
local TITLE_ALIGNED_OFFSET = 17
local OVERFLOW_NORMAL_COLOR = "|cFFD9D9D9" -- Light grey
local OVERFLOW_HOVER_COLOR = "|cFFFFD100" -- Gold

---@alias TrackerBarColor {r: number, g: number, b: number}
---@class TrackerBarOptions
---@field key string Group name used for expansion and the tooltip.
---@field questIds QuestId[] Distant quests in display order, including those past the summary limit.

---@class TrackerBarRows : TrackerBarOptions
---@field kind "rows"
---@field dividerPosition "above"|"below"|"none"
---@field questColors TrackerBarColor[] All distant quests in order, including overflow.
---@field questNames string[] Formatted titles for just the visible rows.

---@class TrackerBarDots : TrackerBarOptions
---@field kind "dots"
---@field dividerPosition "above"|"below"|"none"
---@field questColors TrackerBarColor[] All distant quests in order, including overflow.

---@class TrackerBarExpanded : TrackerBarOptions
---@field kind "expanded"
---@field dividerPosition "above"|"below" The divider holds the collapse button.

---@alias BarLineOptions TrackerBarRows|TrackerBarDots|TrackerBarExpanded

---@class TrackerBarParts
---@field questIds QuestId[]? Distant quests in display order until the line returns to the pool.
---@field divider Texture[] Four pixel-aligned rows shared by the open and closed states.
---@field toggle Texture The line owns the click. This icon only shows what the click will do.
---@field caption FontString Total hidden quest count or the action to close the group.
---@field captionText string Full localized caption, restored when the tracker widens.
---@field captionLeft number Start of the caption from the line's left edge, in UI units.
---@field captionRight number End of the full caption from the line's left edge, in UI units.
---@field dividerInset number Width of the toggle, caption and gaps inside the header.
---@field dividerLength number? Fraction of the title area. Nil while the divider is hidden.
---@field titleMargin number Left edge of the title area in UI units.
---@field clickPadding number Extra button width for a header or strokes shifted into the right margin.
---@field headerShadow Texture
---@field measure FontString Hidden. Uses the title font for word strokes and the objective font for dot overflow.
---@field dots Texture[]
---@field dotLimit number Dots prepared by Draw. SetWidth can restore up to this many without another Draw.
---@field dotOrigin number Preferred offset of the first dot from the line center, in UI units.
---@field dotMinLeft number Earliest start after the caption, from the line's left edge.
---@field dotLeft number First dot's unrounded X offset from the line's top center, in UI units.
---@field dotTop number First dot's unrounded Y offset from the line's top center, in UI units.
---@field dotScale number Screen pixels per UI unit when the dot row was measured.
---@field dotPixels number Diameter including the outline, in screen pixels.
---@field dotStride number Distance between adjacent centers, in screen pixels.
---@field words Texture[]
---@field wordShadows Texture[] One shadow per word, indexed like words.
---@field marks Texture[] The active pool, either dots or words.
---@field count number Visible marks after fitting the line.
---@field headerAlpha number Opacity of the entire header when the mouse is away.
---@field rowAlpha number Opacity of compact rows when the mouse is away.
---@field text string? Overflow count, including the plus sign. Cleared on every draw.
---@field hovered boolean Preserve the overflow color when the tracker resizes under the pointer.
---@field kind "rows"|"dots"|"expanded"|nil Nil after the line is returned to the pool.

-- The tracker can resize without a redraw and scroll without a resize.
-- Draw measures each group, SetWidth fits it to the shared width, and AlignDots snaps the visible dots.
local _DrawDivider, _FitDivider, _DrawRows, _DrawDots, _FitDots

-- PixelUtil.GetPixelToUIUnitFactor uses 768 / physicalHeight. Forever 1.60.1 deprecates other parts of PixelUtil.
-- GetPhysicalScreenSize (PixelUtil.lua) and the snapping methods (NineSlice.lua) were checked on classic_era 1.15.9,
-- classic_anniversary 2.5.6, classic_titan 3.80.2, classic 5.5.4 and forever 1.60.1.
---@param line TrackerLineFrame
---@return number scale Screen pixels per UI unit.
local function _PixelScale(line)
    -- Keep the units-per-pixel conversion first. Reordering it changes rounding at fractional scales.
    local _, screenHeight = GetPhysicalScreenSize()
    return line:GetEffectiveScale() / (768 / screenHeight)
end

---@param units number UI units.
---@param scale number Screen pixels per UI unit.
---@return number units Rounded to whole screen pixels, at least one for visible strokes.
local function _Snap(units, scale)
    return math.max(1, math.floor(units * scale + 0.5)) / scale
end

---@param units number
---@param scale number
---@return number gap A disabled gap stays zero even when one pixel exceeds one UI unit.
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

---@param line TrackerLineFrame
---@return TrackerBarParts
local function _CreateParts(line)
    local bar = {
        divider = {}, toggle = line:CreateTexture(nil, "OVERLAY"),
        caption = line:CreateFontString(nil, "OVERLAY", "GameFontNormal"),
        headerShadow = _UnsnappedTexture(line, "BACKGROUND"),
        measure = line:CreateFontString(nil, "OVERLAY"),
        dots = {}, words = {}, wordShadows = {}, count = 0,
    }
    bar.measure:Hide()
    bar.headerShadow:SetTexture(SHADOW_TEXTURE)
    bar.caption:SetPoint("LEFT", bar.toggle, "RIGHT", CAPTION_GAP, 0)
    return bar
end

-- Draw adds each summary and the pool removes it on reuse. A scroll only visits the current layout.
---@type table<TrackerLineFrame, true>
local activeLines = {}

---Attach once when the tracker creates its scrolling quest frame.
---@param questFrame Frame The tracker frame containing ScrollFrame.
---@param queueUpdate fun() Request a fresh measurement after a scale or display change, respecting combat.
function TrackerBar.Initialize(questFrame, queueUpdate)
    -- ScrollUtil.lua installs OnVerticalScroll on Era, TBC, Wrath, Cata, MoP and Forever. Keep its scrollbar handling.
    questFrame.ScrollFrame:HookScript("OnVerticalScroll", function()
        for line in pairs(activeLines) do
            TrackerBar.AlignDots(line, questFrame.ScrollFrame)
        end
    end)
    -- Scrolling reuses measurements from the last layout. Rebuild them when the size of a UI unit changes.
    -- Both events are in UIManagerDocumentation.lua and VideoDocumentation.lua on all six supported clients.
    questFrame:RegisterEvent("UI_SCALE_CHANGED")
    questFrame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    questFrame:SetScript("OnEvent", function()
        if next(activeLines) then queueUpdate() end
    end)
end

---Fit every summary after the tracker settles, including on resizes without a redraw.
---@param width number Available line width in UI units.
---@param viewport ScrollFrame
function TrackerBar.UpdateLayout(width, viewport)
    for line in pairs(activeLines) do
        TrackerBar.SetWidth(line, width)
        TrackerBar.AlignDots(line, viewport)
    end
end

---Draw the expanded divider, compact rows or horizontal dots on a pooled line.
---LineBuilder sets the provisional width. UpdateLayout runs after the tracker settles.
---@param line TrackerLineFrame
---@param options BarLineOptions
---@param margins TrackerMargins
---@return number minimumWidth Desired line width including the title margin, before the tracker's right margin.
---@return number height Full clickable height, including divider and padding.
function TrackerBar.Draw(line, options, margins)
    if not line.bar then line.bar = _CreateParts(line) end
    TrackerBar.Hide(line)
    activeLines[line] = true
    local bar = line.bar
    bar.kind = options.kind
    bar.questIds = options.questIds
    local scale = _PixelScale(line)
    local appearance = BarAppearance.Get()
    bar.headerAlpha = appearance.headerAlpha

    -- Expanded groups keep the header position of the summary they replace.
    local marginLeft = margins.quest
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
        -- Keep the gold line at the same height when opening a horizontal summary.
        local lift = not rows and options.dividerPosition == "above" and DOT_DIVIDER_LIFT_PIXELS / scale or 0
        top, bottom = _DrawDivider(line, options.dividerPosition, headerLeft, scale, margins, lift)
    end

    local minimumWidth, height
    if options.kind == "expanded" then
        line.label:SetText("")
        minimumWidth = marginLeft + margins.buttonSize + 2 * MIN_SIDE_SPACE
        if options.dividerPosition == "above" then
            height = top + _Snap(TITLE_GAP, scale)
        else
            height = line.label:GetHeight() + HEADER_MARGIN + Questie.db.profile.trackerQuestPadding
        end
    elseif options.kind == "rows" then
        -- The caption can extend below the gold stroke. Keep the row gap wherever it already clears the text.
        local headerHeight = _Snap(margins.buttonSize, scale)
        if top > 0 then top = math.max(headerHeight, top + _Gap(appearance.firstRowGap, scale)) end
        minimumWidth, height = _DrawRows(line, options, appearance, scale, top, bottom, rowLeft)
    elseif options.kind == "dots" then
        if top > 0 then top = top + _Gap(appearance.dotRowGap, scale) end
        minimumWidth, height = _DrawDots(line, options, appearance, scale, top, bottom)
    else
        error("Unknown tracker bar kind: " .. tostring(options.kind))
    end
    TrackerBar.SetHovered(line, false)
    if bar.dividerLength then
        minimumWidth = math.max(minimumWidth, bar.captionRight)
        height = math.max(height, margins.buttonSize)
    end
    return minimumWidth, height
end

---Fit the group to the shared tracker width. Extra click padding never affects the layout.
---@param line TrackerLineFrame
---@param width number UI units including the title margin and excluding the right margin.
function TrackerBar.SetWidth(line, width)
    local bar = line.bar
    line:SetWidth(width + bar.clickPadding)
    if bar.dividerLength then _FitDivider(bar, width) end
    if bar.kind == "dots" then _FitDots(line, width) end
end

---Release the visible parts when the line is reused. Keep its textures for the next bar.
---@param line TrackerLineFrame May have never displayed a bar.
function TrackerBar.Hide(line)
    activeLines[line] = nil
    local bar = line.bar
    if not bar then return end
    bar.questIds = nil
    bar.dividerLength = nil
    for _, row in ipairs(bar.divider) do row:Hide() end
    bar.headerShadow:Hide()
    bar.toggle:Hide()
    bar.caption:Hide()
    for i = 1, bar.count do
        bar.marks[i]:Hide()
        if bar.kind == "rows" then
            bar.wordShadows[i]:Hide()
        end
    end
    bar.count, bar.text, bar.kind = 0, nil, nil
end

---@param line TrackerLineFrame
local function _UpdateOverflowText(line)
    local bar = line.bar
    local color = bar.hovered and OVERFLOW_HOVER_COLOR or OVERFLOW_NORMAL_COLOR
    line.label:SetText(bar.text and color .. bar.text .. "|r" or "")
end

-- Both summaries use the line's objective font for the final count.
---@param line TrackerLineFrame
---@param remaining number Quests beyond the visible limit.
---@return number width Text width without the label's padding.
local function _SetOverflow(line, remaining)
    local label = line.label
    line.bar.text = remaining > 0 and ("+" .. remaining) or nil
    _UpdateOverflowText(line)
    local width = remaining > 0 and label:GetUnboundedStringWidth() or 0
    label:SetWidth(width + 2)
    label:ClearAllPoints()
    return width
end

---Brighten the header and compact rows on hover. Dots keep their quest colors at full opacity.
---@param line TrackerLineFrame
---@param isHovered boolean
function TrackerBar.SetHovered(line, isHovered)
    local bar = line.bar
    bar.hovered = isHovered
    local headerAlpha = isHovered and 1 or bar.headerAlpha
    if bar.dividerLength then
        bar.headerShadow:SetAlpha(headerAlpha)
        for _, row in ipairs(bar.divider) do row:SetAlpha(headerAlpha) end
        bar.toggle:SetAlpha(headerAlpha)
        bar.caption:SetAlpha(headerAlpha)
        if isHovered then
            bar.caption:SetTextColor(1, 0.82, 0) -- Gold
        else
            bar.caption:SetTextColor(0.9, 0.86, 0.76) -- Parchment
        end
    end
    if bar.kind == "rows" then
        local alpha = isHovered and 1 or bar.rowAlpha
        for i = 1, bar.count do
            bar.words[i]:SetAlpha(alpha)
            bar.wordShadows[i]:SetAlpha(alpha)
        end
    end
    if bar.text then
        _UpdateOverflowText(line)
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

-- Dots and strokes keep their own textures across style changes.
---@param line TrackerLineFrame
---@param color TrackerBarColor
---@return Texture
local function _NextMark(line, color)
    local bar = line.bar
    local i = bar.count + 1
    local mark = bar.marks[i]
    if not mark then
        if bar.kind == "dots" then
            -- Snapping the texture again inside a scroll frame can sample opposite edges differently.
            mark = _UnsnappedTexture(line, "ARTWORK")
            mark:SetTexture(DOT_TEXTURE, "CLAMP", "CLAMP", "LINEAR")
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

-- Forever at 1.2 pixels per unit drew the four-row image three or five pixels high in the same list.
-- Sample the center of each source row across its width. Only the first row needs positioning on redraw.
---@param line TrackerLineFrame
---@param rowHeight number
---@param below boolean
local function _PrepareDividerRows(line, rowHeight, below)
    local rows = line.bar.divider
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
        row:SetTexCoord(0, 1, v, v)
        row:SetHeight(rowHeight)
        row:Show()
    end
    rows[1]:ClearAllPoints()
end

-- The divider starts after this group's caption. The dots also reserve a wide two-digit count
-- so that groups with one and two digits start in the same column.
---@param bar TrackerBarParts
---@param buttonRight number Right edge of the toggle in UI units from the line's left edge.
---@return number start Left edge of the gold line in the same units.
local function _DrawCaption(bar, buttonRight)
    local caption = bar.caption
    caption:SetFont(TrackerLayout.GetQuestTitleFont())
    bar.captionLeft = buttonRight + CAPTION_GAP
    local reservedWidth = 0
    if bar.kind == "dots" then
        caption:SetText(l10n("%s more", 88))
        reservedWidth = caption:GetUnboundedStringWidth()
    end
    bar.captionText = bar.kind == "expanded" and l10n("Show fewer") or l10n("%s more", #bar.questIds)
    caption:SetText(bar.captionText)
    bar.captionRight = bar.captionLeft + caption:GetUnboundedStringWidth()
    caption:Show()
    bar.dotMinLeft = math.max(bar.captionRight, bar.captionLeft + reservedWidth) + CAPTION_GAP
    return bar.captionRight + CAPTION_GAP
end

---@param line TrackerLineFrame
---@param position "above"|"below"
---@param x number Left edge relative to the clickable line, in UI units.
---@param scale number
---@param margins TrackerMargins
---@param lift number Raise the line and dots relative to the caption, in UI units.
---@return number topInset Space before the summary or first expanded quest.
---@return number bottomInset Space to reserve after the summary.
_DrawDivider = function(line, position, x, scale, margins, lift)
    local bar = line.bar
    local rowHeight = _Snap(1, scale)
    local height = LINE_ROWS * rowHeight
    local below = position == "below"
    local expanded = bar.kind == "expanded"
    local padding = Questie.db.profile.trackerQuestPadding
    -- Round outwards so the whole icon is clickable without taking space from the previous line.
    local halfButton = math.ceil(margins.buttonSize * scale / 2) / scale

    local anchor, y
    if not below then
        anchor, y = "TOPLEFT", -halfButton
    elseif expanded then
        anchor, y = "LEFT", 0
    else
        anchor, y = "BOTTOMLEFT", math.max(halfButton, padding + height / 2)
    end

    -- Align with the quest controls unless the user has shifted the divider past them.
    local size = margins.buttonSize
    local buttonRight = math.max(margins.expandQuestRight, x + size)
    local toggle = bar.toggle
    toggle:SetTexture(expanded and MINUS_TEXTURE or PLUS_TEXTURE)
    toggle:ClearAllPoints()
    toggle:SetPoint("CENTER", line, anchor, buttonRight - size / 2, y)
    toggle:SetSize(size, size)
    toggle:Show()

    local start = _DrawCaption(bar, buttonRight)
    bar.dividerInset = start - x
    local rows, shadow = bar.divider, bar.headerShadow
    _PrepareDividerRows(line, rowHeight, below)
    -- Keep the divider inside the button's height at small UI scales.
    lift = math.min(lift, math.max(0, halfButton - height / 2))
    rows[1]:SetPoint("TOPLEFT", line, anchor, start, y + height / 2 + lift)

    -- The shadow always fades towards the quests.
    local near, far = below and "BOTTOM" or "TOP", below and "TOP" or "BOTTOM"
    local edge = below and 1 or LINE_ROWS
    shadow:ClearAllPoints()
    shadow:SetPoint(near .. "LEFT", rows[edge], far .. "LEFT")
    shadow:SetPoint(near .. "RIGHT", rows[edge], far .. "RIGHT")
    shadow:SetTexCoord(0, 1, below and 1 or 0, below and 0 or 1)
    shadow:SetHeight(_Snap(line.label:GetHeight() + 2 * HEADER_MARGIN - height, scale))
    shadow:Show()

    -- Let the dot row share eight screen pixels with the header, stopping at the divider center on small buttons.
    local clearance = below and halfButton or height / 2
    if bar.kind == "dots" then
        clearance = math.max(0, halfButton - DOT_HEADER_INSET_PIXELS / scale)
        -- Move the same amount of space below the dots so the click target and following lines stay put.
        if not below then return clearance - y - lift, lift end
    end
    if below then return 0, y + clearance - padding end
    return clearance - y, 0
end

---@param bar TrackerBarParts
---@param width number Available line width in UI units.
_FitDivider = function(bar, width)
    -- Keep the count readable even in languages that put it last. The minus alone can close an open group.
    if bar.captionRight <= width then
        bar.caption:SetText(bar.captionText)
        bar.caption:Show()
    elseif bar.kind == "expanded" then
        bar.caption:Hide()
    else
        bar.caption:SetText(tostring(#bar.questIds))
        if bar.captionLeft + bar.caption:GetUnboundedStringWidth() <= width then
            bar.caption:Show()
        else
            bar.caption:Hide()
        end
    end

    -- Keep the gold line anchored to the full caption even if only the count fits.
    local span = (width - bar.titleMargin) * bar.dividerLength - bar.dividerInset
    if span > 0 then
        bar.divider[1]:SetWidth(span)
        for _, row in ipairs(bar.divider) do row:Show() end
        bar.headerShadow:Show()
    else
        for _, row in ipairs(bar.divider) do row:Hide() end
        bar.headerShadow:Hide()
    end
end

---@param bar TrackerBarParts
---@param text string
---@return number width Unwrapped text width in UI units, using the current summary's measurement font.
local function _TextWidth(bar, text)
    bar.measure:SetText(text)
    return bar.measure:GetUnboundedStringWidth()
end

---@param line TrackerLineFrame
---@param options TrackerBarRows
---@param settings TrackerBarAppearance
---@param scale number
---@param top number Reserved for the divider above, in UI units.
---@param bottom number Reserved for the divider below, in UI units.
---@param left number Left edge of the strokes and overflow count.
---@return number minimumWidth Based on the expanded titles so changing stroke length leaves the divider in place.
---@return number height
_DrawRows = function(line, options, settings, scale, top, bottom, left)
    local bar = line.bar
    bar.marks, bar.rowAlpha = bar.words, settings.alpha
    bar.measure:SetFont(TrackerLayout.GetQuestTitleFont())

    -- Measure an interior space because trailing spaces are ignored.
    local space = _TextWidth(bar, "x x") - _TextWidth(bar, "xx")
    local thickness, rowHeight = _Snap(settings.thickness, scale), _Snap(DOT_SIZE, scale)
    local rowGap = _Gap(settings.gap, scale)
    local stride = rowHeight + rowGap
    local inset = (rowHeight - thickness) / 2
    -- The gap ends at the visible stroke, regardless of its thickness.
    local first = top > 0 and top - inset or HEADER_MARGIN
    local pixel = 1 / scale
    local widestTitle = 0
    for i, title in ipairs(options.questNames) do
        local y = first + (i - 1) * stride + inset
        local plain = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local titleWidth = _TextWidth(bar, plain)
        widestTitle = math.max(widestTitle, titleWidth)

        -- Subtract the remaining text to locate the next word. Snap both edges relative to the title,
        -- since rounding each word and space separately lets the strokes drift across a long row.
        local start, minimumX = 0, 0
        for spaces, nextWord in plain:gmatch("%S+(%s*)()") do
            local nextStart, finish = titleWidth, titleWidth
            if nextWord <= #plain then
                nextStart = titleWidth - _TextWidth(bar, plain:sub(nextWord))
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

    local textWidth = _SetOverflow(line, #options.questIds - #options.questNames)
    local height = first + #options.questNames * stride
    line.label:SetPoint("TOPLEFT", line, "TOPLEFT", left, -height)
    if bar.text then
        height = height + line.label:GetHeight() + bottom
    else
        -- The last row may already leave room for the bottom divider.
        height = height + math.max(0, bottom - rowGap - inset)
    end
    return bar.titleMargin + math.max(widestTitle, textWidth), height + Questie.db.profile.trackerQuestPadding
end

---@param bar TrackerBarParts
---@param scale number Screen pixels per UI unit.
---@param spacing number Gap between dots in UI units.
---@return number size Diameter in UI units.
---@return number stride Center-to-center spacing in UI units.
local function _MeasureDots(bar, scale, spacing)
    local size = _Snap(DOT_SIZE, scale)
    local stride = size + _Gap(spacing, scale)
    bar.dotScale = scale
    bar.dotPixels, bar.dotStride = size * scale, stride * scale
    return size, stride
end

-- Dropping one dot can turn +9 into +10. Measure each candidate without moving or recoloring the visible label.
---@param bar TrackerBarParts
---@param count number Candidate number of visible dots.
---@return number width Gap and overflow text in UI units, or zero when every quest has a dot.
local function _OverflowSpace(bar, count)
    local remaining = #bar.questIds - count
    if remaining == 0 then return 0 end
    return NUMBER_GAP + _TextWidth(bar, "+" .. remaining)
end

---@param line TrackerLineFrame
---@param options TrackerBarDots
---@param settings TrackerBarAppearance
---@param scale number
---@param top number Reserved for the divider above, in UI units.
---@param bottom number Reserved for the divider below, in UI units.
---@return number minimumWidth Room for all configured dots and their overflow count.
---@return number height
_DrawDots = function(line, options, settings, scale, top, bottom)
    local bar = line.bar
    bar.marks = bar.dots
    bar.measure:SetFont(line.label:GetFont())
    bar.dotLimit = math.min(#options.questIds, settings.maxDots)
    local size, stride = _MeasureDots(bar, scale, settings.dotSpacing)

    -- Start every row at the left edge of a centered trio, even when only one dot is visible.
    bar.dotOrigin = bar.titleMargin / 2 + settings.barOffset - stride - size / 2
    if not bar.dividerLength then bar.dotMinLeft = 0 end

    -- Either the caption or the centered trio can push the row farther right. For the latter,
    -- the right half of the line must accommodate the offset plus the row.
    local dotsWidth = bar.dotLimit > 0 and (bar.dotLimit - 1) * stride + size or 0
    local width = dotsWidth + _OverflowSpace(bar, bar.dotLimit)
    local minimumWidth = math.max(
        bar.titleMargin + width + 2 * MIN_SIDE_SPACE,
        bar.dotMinLeft + width,
        2 * (bar.dotOrigin + width)
    )

    -- Keep dots centered on the overflow count as the objective font changes.
    local rowHeight = math.max(size, line.label:GetHeight())
    bar.dotTop = -top - (rowHeight - size) / 2
    for i = 1, bar.dotLimit do
        _NextMark(line, options.questColors[i])
    end

    -- A bottom divider needs its full thickness clear of both the dots and the count.
    local extra = options.dividerPosition == "none" and HEADER_MARGIN or bottom
    return minimumWidth, top + rowHeight + extra + Questie.db.profile.trackerQuestPadding
end

-- The manual width or screen cap can leave less room than Draw requested.
---@param line TrackerLineFrame
---@param width number Available width in UI units.
_FitDots = function(line, width)
    local bar = line.bar
    local size, stride = bar.dotPixels / bar.dotScale, bar.dotStride / bar.dotScale
    local left = math.max(bar.dotMinLeft, width / 2 + bar.dotOrigin)
    bar.dotLeft = left - width / 2

    -- Always try the full row first, even if a previous resize hid every dot.
    local count, right = 0, left
    for candidate = bar.dotLimit, 1, -1 do
        right = left + (candidate - 1) * stride + size
        if right + _OverflowSpace(bar, candidate) <= width then
            count = candidate
            break
        end
    end

    if count > 0 then
        _SetOverflow(line, #bar.questIds - count)
        local y = bar.dotTop + (line.label:GetHeight() - size) / 2
        line.label:SetPoint("TOPLEFT", line, "TOP", right - width / 2 + NUMBER_GAP, y)
    else
        -- Leave the total to the header when present. A headerless row still needs a count.
        _SetOverflow(line, bar.dividerLength and 0 or #bar.questIds)
        line.label:SetPoint("TOPLEFT", line, "TOPLEFT")
    end
    for i = count + 1, bar.count do bar.dots[i]:Hide() end
    for i = bar.count + 1, count do bar.dots[i]:Show() end
    bar.count = count
end

-- Forever 1.60.1 rounds the scroll frame's two edges separately, then fits the contents between them.
-- A frame from 2152.6 to 2443.4 covers 290 pixels, even though its reported width scales to 290.8.
---@param position number Desired screen position in UI units.
---@param origin number Left or bottom of the scroll frame in UI units.
---@param extent number Width or height of the scroll frame in UI units.
---@param scale number Screen pixels per UI unit outside the scroll frame.
---@return number position Corrected position in UI units.
---@return number pixelSize Size of one pixel inside the scroll frame in UI units.
local function _AlignAxis(position, origin, extent, scale)
    local first = math.floor(origin * scale + 0.5)
    local last = math.floor((origin + extent) * scale + 0.5)
    if last <= first then return position, 1 / scale end
    local pixelSize = extent / (last - first)
    return origin + (math.floor(position * scale + 0.5) - first) * pixelSize, pixelSize
end

---Position the dots after the tracker settles or scrolls. Always start from the original offsets
---so rounding never accumulates. The size and spacing stay whole pixels along both axes.
---@param line TrackerLineFrame
---@param viewport ScrollFrame
function TrackerBar.AlignDots(line, viewport)
    local bar = line.bar
    if bar.kind ~= "dots" or bar.count == 0 then return end

    -- A scroll can precede the queued layout, particularly if the display changes in combat.
    local scale = _PixelScale(line)
    if scale ~= bar.dotScale then
        _MeasureDots(bar, scale, BarAppearance.Get().dotSpacing)
    end
    local x, y = bar.dotLeft, bar.dotTop
    local pixelWidth, pixelHeight = 1 / scale, 1 / scale
    local center, top = line:GetCenter(), line:GetTop()
    local left, bottom, width, height = viewport:GetRect()
    -- During the initial layout the line can still be waiting for its parent to be positioned.
    if center and top and left then
        x, pixelWidth = _AlignAxis(center + x, left, width, scale)
        y, pixelHeight = _AlignAxis(top + y, bottom, height, scale)
        x, y = x - center, y - top
    end
    for i = 1, bar.count do
        local dot = bar.dots[i]
        dot:SetPoint("TOPLEFT", line, "TOP", x + (i - 1) * bar.dotStride * pixelWidth, y)
        dot:SetSize(bar.dotPixels * pixelWidth, bar.dotPixels * pixelHeight)
    end
end
