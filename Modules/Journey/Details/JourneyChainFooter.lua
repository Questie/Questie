---The bar below a quest chain: how far the player is, and the buttons to collapse branches and to zoom.
---Prototype, see docs/journey-chain-design.md. Its new texts aren't translated yet.
---@class JourneyChainFooter
local JourneyChainFooter = QuestieLoader:CreateModule("JourneyChainFooter")

---@type JourneyChainStatus
local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
---@type JourneyIcon
local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
---@type QuestieOptionsUtils
local QuestieOptionsUtils = QuestieLoader:ImportModule("QuestieOptionsUtils")

local tinsert = table.insert
local floor, max = math.floor, math.max

-- Every supported client has them, also with "-disable" (checked in UiTextureAtlasMember of each build)
local ZOOM_IN_ATLAS, ZOOM_OUT_ATLAS = "common-icon-zoomin", "common-icon-zoomout"
local FIT_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\Journey\\chain-fit.png"
-- Like the labels in the chain
local FILL, HOVERED_FILL, BORDER, HOVERED_BORDER = {0.07, 0.05, 0.03}, {0.14, 0.10, 0.05}, {0.42, 0.36, 0.27}, {0.85, 0.68, 0.25}
local DISABLED_BORDER = {0.22, 0.19, 0.15}
local GOLD, DISABLED_TEXT, TEXT = {1, 0.82, 0}, {0.42, 0.40, 0.37}, {0.72, 0.68, 0.60}

local BUTTON_HEIGHT, BOTTOM, LEFT, RIGHT, GAP, GROUP_GAP = 22, 9, 12, 30, 4, 14
local CHECKBOX_SIZE = 22

---@class JourneyChainFooter.Actions
---@field onCompact fun(isCompact: boolean)
---@field onCollapse fun()
---@field onExpand fun()
---@field onZoom fun(steps: number)
---@field onFit fun()
---@field onFullSize fun()
---@field onJump fun(units: JourneyChainLayout.Unit[]) Goes to the next one of them

---@class JourneyChainFooter.Progress
---@field done number
---@field total number Without the quests the player can't do, or this could never be complete
---@field available JourneyChainLayout.Unit[]
---@field inLog JourneyChainLayout.Unit[]

local window
local compact, doneText, availableButton, inLogButton, collapseButton, expandButton, zoomOutButton, zoomButton, zoomInButton, fitButton
---@type JourneyChainFooter.Progress
local progress

---@param units JourneyChainLayout.Unit[] Of the whole chain
---@return JourneyChainFooter.Progress
function JourneyChainFooter.GetProgress(units)
    local result = {done = 0, total = 0, available = {}, inLog = {}}
    for _, unit in ipairs(units) do
        local status = JourneyChainStatus.Get(unit.lead)
        if status ~= "unobtainable" then result.total = result.total + 1 end
        if status == "completed" then
            result.done = result.done + 1
        elseif status == "available" then
            tinsert(result.available, unit)
        elseif status == "active" or status == "ready" then
            tinsert(result.inLog, unit)
        end
    end
    return result
end

------------------------------------------------------------- Buttons --------------------------------------------------------------

---@param button Button
local function _UpdateColors(button)
    local isEnabled, isHovered = button:IsEnabled(), button:IsEnabled() and button:IsMouseOver()
    if button.border then
        button.border:SetColorTexture(unpack(isHovered and HOVERED_BORDER or isEnabled and BORDER or DISABLED_BORDER))
        button.fill:SetColorTexture(unpack(isHovered and HOVERED_FILL or FILL))
    end
    if button.text then button.text:SetTextColor(unpack(not isEnabled and DISABLED_TEXT or isHovered and {1, 1, 1} or GOLD)) end
    if button.atlas then button.icon:SetAtlas(isEnabled and button.atlas or button.atlas .. "-disable") end
    if button.icon and not button.atlas then
        button.icon:SetDesaturated(not isEnabled)
        button.icon:SetAlpha(isEnabled and 1 or 0.45)
    end
end

---@param onClick fun()
---@param GetTooltip (fun(): string, string?)?
---@return Button
local function _CreateButton(onClick, GetTooltip)
    local button = CreateFrame("Button", nil, window)
    button:SetHeight(BUTTON_HEIGHT)
    button:SetFrameLevel(window:GetFrameLevel() + 10)
    button:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        onClick()
    end)
    button:SetScript("OnEnter", function(self)
        _UpdateColors(self)
        if not GetTooltip then return end
        local title, hint = GetTooltip()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        if hint then GameTooltip:AddLine(hint, 0.5, 0.8, 1) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        _UpdateColors(self)
        GameTooltip:Hide()
    end)
    button:SetMotionScriptsWhileDisabled(true)
    return button
end

---Gives a button the look of the labels in the chain.
local function _AddBox(button)
    button.border = button:CreateTexture(nil, "BACKGROUND")
    button.border:SetAllPoints()
    button.fill = button:CreateTexture(nil, "BORDER")
    QuestieOptionsUtils.DisableSnapping(button.border)
    QuestieOptionsUtils.DisableSnapping(button.fill)
end

local function _AddText(button, text)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.text:SetText(text)
end

---@param isCollapsed boolean Which of the two signs of the cards it has
local function _CreateBranchButton(text, isCollapsed, onClick, GetTooltip)
    local button = _CreateButton(onClick, GetTooltip)
    _AddBox(button)
    _AddText(button, text)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(14, 14)
    button.icon:SetPoint("LEFT", 6, 0)
    JourneyIcon.SetToggle(button.icon, isCollapsed)
    button.text:SetPoint("LEFT", 25, 0)
    button.width = 25 + button.text:GetStringWidth() + 9
    return button
end

local function _CreateIconButton(onClick, GetTooltip, atlas)
    local button = _CreateButton(onClick, GetTooltip)
    _AddBox(button)
    button.width = BUTTON_HEIGHT + 4
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(16, 16)
    button.icon:SetPoint("CENTER")
    button.atlas = atlas
    return button
end

---The checkbox of the game's settings, which each client draws in its own style. Questie's options have the same.
local function _CreateCompact(onCompact)
    compact = CreateFrame("CheckButton", nil, window, "SettingsCheckboxTemplate")
    compact:SetSize(CHECKBOX_SIZE, CHECKBOX_SIZE)
    compact:SetPoint("LEFT", window, "BOTTOMLEFT", LEFT, BOTTOM + BUTTON_HEIGHT / 2)
    compact:SetFrameLevel(window:GetFrameLevel() + 10)
    compact.label = compact:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    compact.label:SetTextColor(unpack(GOLD))
    compact.label:SetPoint("LEFT", compact, "RIGHT", 3, 0)
    compact.label:SetText("Compact View")
    compact:SetHitRectInsets(0, -compact.label:GetStringWidth() - 6, 0, 0)

    -- The box is at the bottom, the highlight above it, and the checkmark on top
    compact:GetNormalTexture():SetDrawLayer("BACKGROUND", 0)
    compact:GetCheckedTexture():SetDrawLayer("OVERLAY", 1)
    local highlight = compact:CreateTexture(nil, "ARTWORK", nil, 1)
    highlight:SetAllPoints()
    highlight:SetTexture("Interface\\AddOns\\Questie\\Icons\\checkbox-minimal-highlight.png")
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.5)
    highlight:Hide()

    compact:SetScript("OnClick", function(self)
        PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        onCompact(self:GetChecked())
    end)
    compact:SetScript("OnEnter", function(self)
        highlight:Show()
        self.label:SetTextColor(1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Compact View", 1, 1, 1)
        GameTooltip:AddLine("Completed and unobtainable quests are only one line", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    compact:SetScript("OnLeave", function(self)
        highlight:Hide()
        self.label:SetTextColor(unpack(GOLD))
        GameTooltip:Hide()
    end)
end

---@param parent Frame The window
---@param actions JourneyChainFooter.Actions
function JourneyChainFooter.Create(parent, actions)
    window = parent
    _CreateCompact(actions.onCompact)

    doneText = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    doneText:SetTextColor(unpack(TEXT))
    local function CreateJumpButton(field)
        local button = _CreateButton(function() actions.onJump(progress[field]) end, function()
            return #progress[field] > 1 and "Click to go to the next one" or "Click to go there"
        end)
        _AddText(button, "")
        button.text:SetPoint("LEFT")
        return button
    end
    availableButton, inLogButton = CreateJumpButton("available"), CreateJumpButton("inLog")

    collapseButton = _CreateBranchButton("Collapse others", false, actions.onCollapse, function()
        return "Collapse others", "Only the selected quest and what belongs to it stays open"
    end)
    expandButton = _CreateBranchButton("Expand all", true, actions.onExpand)
    zoomOutButton = _CreateIconButton(function() actions.onZoom(-1) end, function() return "Zoom out", "Or scroll down" end, ZOOM_OUT_ATLAS)
    zoomButton = _CreateButton(actions.onFullSize, function() return "Full size", "Click to go back to the selected quest" end)
    _AddText(zoomButton, "100%")
    zoomButton.text:SetPoint("CENTER")
    zoomButton.width = zoomButton.text:GetStringWidth() + 10
    zoomInButton = _CreateIconButton(function() actions.onZoom(1) end, function() return "Zoom in", "Or scroll up" end, ZOOM_IN_ATLAS)
    fitButton = _CreateIconButton(actions.onFit, function() return "Show everything" end)
    fitButton.icon:SetTexture(FIT_TEXTURE)
end

------------------------------------------------------------- Updates --------------------------------------------------------------

---Puts the buttons at the right, on whole pixels of the screen. Otherwise their thin borders aren't equally wide.
---@return number left Of the first button, from the right side of the window
local function _PlaceButtons()
    local pixel = PixelUtil.GetNearestPixelSize(1, window:GetEffectiveScale(), 1)
    local function Round(value) return floor(value / pixel + 0.5) * pixel end
    local windowRight, windowBottom = window:GetRight(), window:GetBottom()
    local bottom, right = Round(windowBottom + BOTTOM), windowRight - RIGHT
    for _, entry in ipairs({{fitButton, GAP}, {zoomInButton, 0}, {zoomButton, 0}, {zoomOutButton, GROUP_GAP}, {expandButton, GAP}, {collapseButton, 0}}) do
        local button, gap = entry[1], entry[2]
        button:SetSize(Round(button.width), Round(BUTTON_HEIGHT))
        button:ClearAllPoints()
        button:SetPoint("BOTTOMRIGHT", Round(right) - windowRight, bottom - windowBottom)
        if button.fill then
            button.fill:SetPoint("TOPLEFT", pixel, -pixel)
            button.fill:SetPoint("BOTTOMRIGHT", -pixel, pixel)
        end
        right = right - button:GetWidth() - gap
    end
    return windowRight - right
end

---Puts everything in its place. In a narrow window there is no room for the progress.
function JourneyChainFooter.Layout()
    local width, right = window:GetWidth(), _PlaceButtons()

    local parts, partsWidth = {}, 0
    for _, part in ipairs({doneText, availableButton, inLogButton}) do
        if part.isUsed then
            parts[#parts + 1] = part
            partsWidth = partsWidth + part:GetWidth()
        end
    end
    local left = LEFT + CHECKBOX_SIZE + 3 + compact.label:GetStringWidth()
    local hasRoom = left + partsWidth + 2 * GROUP_GAP < width - right
    -- In the middle of the window, or else of the space that is left
    local x = max(left + GROUP_GAP, (width - partsWidth) / 2)
    if x + partsWidth + GROUP_GAP > width - right then x = (left + width - right - partsWidth) / 2 end
    for _, part in ipairs({doneText, availableButton, inLogButton}) do part:SetShown(hasRoom and part.isUsed) end
    for _, part in ipairs(parts) do
        part:ClearAllPoints()
        part:SetPoint("LEFT", window, "BOTTOMLEFT", x, BOTTOM + BUTTON_HEIGHT / 2)
        x = x + part:GetWidth()
    end
end

---@param units JourneyChainLayout.Unit[] Of the whole chain
---@param canCollapse boolean
---@param canExpand boolean
function JourneyChainFooter.Update(units, canCollapse, canExpand)
    progress = JourneyChainFooter.GetProgress(units)
    doneText.isUsed = progress.total > 0
    doneText:SetText(progress.done .. " of " .. progress.total .. " done")
    for button, text in pairs({[availableButton] = "available", [inLogButton] = "in quest log"}) do
        local count = #(button == availableButton and progress.available or progress.inLog)
        button.isUsed = count > 0
        button.text:SetText("|cffb8ad99  ·  |r" .. count .. " " .. text)
        button:SetWidth(button.text:GetStringWidth())
        _UpdateColors(button)
    end
    collapseButton:SetEnabled(canCollapse)
    expandButton:SetEnabled(canExpand)
    _UpdateColors(collapseButton)
    _UpdateColors(expandButton)
    JourneyChainFooter.Layout()
end

---@param zoom number
---@param isSmallest boolean
function JourneyChainFooter.SetZoom(zoom, isSmallest)
    zoomButton.text:SetText(floor(zoom * 100 + 0.5) .. "%")
    zoomInButton:SetEnabled(zoom < 1)
    zoomOutButton:SetEnabled(not isSmallest)
    for _, button in ipairs({zoomInButton, zoomOutButton, fitButton, zoomButton}) do _UpdateColors(button) end
end

return JourneyChainFooter
