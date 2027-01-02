---A quest in the chain window: a header strip with its state, and its title. Prototype, see docs/journey-chain-design.md.
---Its new texts aren't translated yet.
---@class JourneyChainCard
local JourneyChainCard = QuestieLoader:CreateModule("JourneyChainCard")

---@type JourneyChainLine
local JourneyChainLine = QuestieLoader:ImportModule("JourneyChainLine")
---@type JourneyChainStatus
local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
---@type JourneyIcon
local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
---@type QuestieOptionsUtils
local QuestieOptionsUtils = QuestieLoader:ImportModule("QuestieOptionsUtils")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local floor, ceil, max = math.floor, math.ceil, math.max
local band = bit.band

local GLOW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\Journey\\chain-glow.png"
-- The glow reaches this far around a card. Its texture is drawn smaller than it is.
local GLOW_REACH, GLOW_SCALE = 16, 0.62
local STRIP_HEIGHT, TITLE_Y, LINE_HEIGHT = 22, 29, 29
local PICTURE_SIZE, PICTURE_STEP, MAX_PICTURES = 18, 21, 2
local TOGGLE_SIZE = 18 -- Like in the lists of the Journey

-- Of a card that is one line, and of one with a strip and a title of one line
JourneyChainCard.LINE_HEIGHT, JourneyChainCard.MIN_HEIGHT = LINE_HEIGHT, 50

local GOLD, WHITE = {1, 0.82, 0}, {1, 1, 1}
local DO_NOW = {fill = {0.115, 0.095, 0.05}, border = GOLD, strip = {0.30, 0.21, 0.03}, text = GOLD}
---@type table<JourneyChainStatus.Name, table>
local LOOKS = {
    completed = {fill = {0.075, 0.09, 0.065}, border = {0.255, 0.376, 0.227}, strip = {0.10, 0.17, 0.07}, text = {0.56, 0.75, 0.47}},
    active = DO_NOW,
    ready = DO_NOW,
    available = {fill = {0.10, 0.085, 0.05}, border = {0.66, 0.54, 0.21}, strip = {0.21, 0.16, 0.05}, text = GOLD},
    missing = {fill = {0.07, 0.07, 0.072}, border = {0.34, 0.34, 0.35}, strip = {0.17, 0.17, 0.175}, text = WHITE},
    locked = {fill = {0.07, 0.07, 0.072}, border = {0.27, 0.27, 0.28}, strip = {0.13, 0.13, 0.135}, text = {0.7, 0.7, 0.7}},
    unobtainable = {fill = {0.06, 0.06, 0.062}, border = {0.19, 0.19, 0.2}, strip = {0.09, 0.09, 0.095}, text = {0.75, 0.75, 0.75}},
}

---Icons for what kind of quest it is and who can do it, the most important one first.
---@param isRow boolean? The versions of a quest only show what tells them apart: who can do them
---@return (string|table)[] pictures
---@return number typeCount How many of them, from the first one, say what kind of quest it is
local function _GetPictures(questId, status, isRow)
    local pictures = {}
    local mark = QuestieEvent.IsEventQuest(questId) and Questie.icons.eventquest or JourneyQuestCategories.GetStartIcon(questId)
    if not isRow then
        -- The strip already starts with the mark of a quest that can be done now. Dungeons and raids have a swirl instead of a mark.
        local isInStrip = status == "available" or status == "ready" or status == "active"
        if not isInStrip and mark ~= Questie.icons.available and mark ~= Questie.icons.dungeonquest then pictures[1] = mark end
        if QuestieDB.IsDungeonQuest(questId) then pictures[#pictures + 1] = JourneyIcon.DUNGEON end
        if QuestieDB.IsRaidQuest(questId) then pictures[#pictures + 1] = JourneyIcon.RAID end
    end
    local typeCount = #pictures

    local restricted = {}
    local classes = QuestieDB.QueryQuestSingle(questId, "requiredClasses") or 0
    if classes > 0 and classes ~= QuestieDB.classKeys.ALL_CLASSES then
        for classId = 1, 13 do
            local info = band(classes, 2 ^ (classId - 1)) > 0 and C_CreatureInfo.GetClassInfo(classId)
            if info then restricted[#restricted + 1] = JourneyIcon.GetClassPicture(info.classFile) end
        end
    else
        local races = QuestieDB.QueryQuestSingle(questId, "requiredRaces") or 0
        if races > 0 and races ~= QuestieDB.raceKeys.ALL_ALLIANCE and races ~= QuestieDB.raceKeys.ALL_HORDE then
            for raceId, mask in pairs(LibQuestieDB.Enum.raceMaskById) do
                -- Race masks are too large for the bit library
                local info = floor(races / mask) % 2 == 1 and C_CreatureInfo.GetRaceInfo(raceId)
                if info then restricted[#restricted + 1] = JourneyIcon.GetRacePicture(raceId, info.clientFileString) end
            end
        end
    end
    if #restricted <= MAX_PICTURES then
        for _, picture in ipairs(restricted) do pictures[#pictures + 1] = picture end
    end
    local skill = not isRow and QuestieDB.QueryQuestSingle(questId, "requiredSkill")
    if skill then pictures[#pictures + 1] = QuestieProfessions.GetProfessionIcon(skill[1]) end
    return pictures, typeCount
end

---@return boolean isForSame Whether the same races and classes can do both quests
local function _IsForSame(questId, otherId)
    for _, field in ipairs({"requiredRaces", "requiredClasses"}) do
        if (QuestieDB.QueryQuestSingle(questId, field) or 0) ~= (QuestieDB.QueryQuestSingle(otherId, field) or 0) then return false end
    end
    return true
end

local function _SetStatusIcon(icon, questId, status, y)
    local size = 18
    icon:SetDesaturated(status == "active" or status == "unobtainable")
    icon:SetVertexColor(1, 1, 1)
    icon:SetTexCoord(0, 1, 0, 1)
    if status == "completed" then
        icon:SetTexture(Questie.icons.checkmark)
        size = 16
    elseif status == "active" or status == "ready" then
        icon:SetTexture(JourneyQuestCategories.GetCompleteIcon(questId))
    elseif status == "available" then
        local isEvent = QuestieEvent.IsEventQuest(questId)
        icon:SetTexture(isEvent and Questie.icons.eventquest or JourneyQuestCategories.GetStartIcon(questId))
    elseif status == "locked" then
        icon:SetAtlas("AdventureMapIcon-Lock")
    else
        icon:SetTexture(Questie.icons.cross)
        size = 16
        if status == "unobtainable" then icon:SetVertexColor(0.6, 0.6, 0.6) end
    end
    icon:SetSize(status == "locked" and 14 or size, size)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", icon:GetParent(), "TOPLEFT", 15, y)
    icon:Show()
end

local function _CreateGlow(card, layer, sublevel, color)
    local glow = card:CreateTexture(nil, layer, nil, sublevel)
    glow:SetTexture(GLOW_TEXTURE)
    glow:SetTextureSliceMargins(24, 24, 24, 24)
    glow:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    glow:SetBlendMode("ADD")
    glow:SetScale(GLOW_SCALE)
    glow:SetVertexColor(color[1], color[2], color[3], color[4])
    glow:SetPoint("TOPLEFT", -GLOW_REACH, GLOW_REACH)
    glow:SetPoint("BOTTOMRIGHT", GLOW_REACH, -GLOW_REACH)
    glow:Hide()
    return glow
end

---A border of four edges. One texture behind the card would shine through it while the card is dimmed.
---@return Texture[] edges Top, bottom, left and right
local function _CreateEdges(card)
    local edges = {}
    for index = 1, 4 do
        edges[index] = card:CreateTexture(nil, "BORDER", nil, 3)
        QuestieOptionsUtils.DisableSnapping(edges[index])
    end
    return edges
end

---@param edges Texture[]
---@param card Button
---@param thickness number
local function _SetEdgeSize(edges, card, thickness)
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    top:SetPoint("TOPLEFT", card, "TOPLEFT")
    top:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", 0, -thickness)
    bottom:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, thickness)
    bottom:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT")
    left:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -thickness)
    left:SetPoint("BOTTOMRIGHT", card, "BOTTOMLEFT", thickness, thickness)
    right:SetPoint("TOPLEFT", card, "TOPRIGHT", -thickness, -thickness)
    right:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, thickness)
end

---@param parent Frame
---@return Button card
function JourneyChainCard.Create(parent)
    local card = CreateFrame("Button", nil, parent)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- The edges of the cards behind a folded one
    card.behind = {}
    for step = 1, 2 do
        local border = card:CreateTexture(nil, "BACKGROUND", nil, -4 - step * 2)
        local fill = card:CreateTexture(nil, "BACKGROUND", nil, -3 - step * 2)
        border:SetPoint("TOPLEFT", card, "BOTTOMLEFT", step * 5, 0)
        border:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -step * 5, -step * 4)
        fill:SetPoint("TOPLEFT", border, "TOPLEFT", 1, 0)
        fill:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
        QuestieOptionsUtils.DisableSnapping(border)
        QuestieOptionsUtils.DisableSnapping(fill)
        card.behind[step] = {border = border, fill = fill}
    end
    card.glow = _CreateGlow(card, "BACKGROUND", -3, {1, 0.76, 0.15, 0.8})
    card.highlight = _CreateGlow(card, "OVERLAY", 5, {1, 0.95, 0.8, 1})
    card.fill = card:CreateTexture(nil, "BORDER")
    card.fill:SetAllPoints()
    QuestieOptionsUtils.DisableSnapping(card.fill)
    card.strip = card:CreateTexture(nil, "BORDER", nil, 2)
    card.strip:SetPoint("TOPLEFT")
    card.strip:SetPoint("TOPRIGHT")
    card.strip:SetHeight(STRIP_HEIGHT + 1)
    card.edges = _CreateEdges(card)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.pictures = {}
    card.state = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.state:SetPoint("TOPLEFT", 30, -6)
    card.state:SetJustifyH("LEFT")
    card.state:SetWordWrap(false)
    card.count = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.count:SetTextColor(0.72, 0.68, 0.60)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.title:SetJustifyH("LEFT")
    card.title:SetWordWrap(true)
    -- Below the title, where this version of a quest starts. The other versions are rows like this one.
    card.version = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.version:SetJustifyH("LEFT")
    card.version:SetWordWrap(false)
    card.versionIcon = card:CreateTexture(nil, "ARTWORK")
    card.versionEdge = card:CreateTexture(nil, "BORDER", nil, 3)
    QuestieOptionsUtils.DisableSnapping(card.versionEdge)

    -- The plus or minus where the lines leave the first card of a branch
    local toggle = CreateFrame("Button", nil, card)
    toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
    toggle:SetFrameLevel(card:GetFrameLevel() + 6)
    toggle:SetHitRectInsets(-6, -6, -4, -4)
    toggle.icon = toggle:CreateTexture(nil, "ARTWORK")
    toggle.icon:SetAllPoints()
    -- The same icon on top of itself, so it gets brighter under the mouse
    toggle.highlight = toggle:CreateTexture(nil, "HIGHLIGHT")
    toggle.highlight:SetAllPoints()
    toggle.highlight:SetBlendMode("ADD")
    toggle.highlight:SetAlpha(0.5)
    card.toggle = toggle
    QuestieOptionsUtils.HideTooltipOnHide(toggle)
    QuestieOptionsUtils.HideTooltipOnHide(card)
    return card
end

---Shows the white glow around a card.
---@param card Button
---@param size number 1 for the full size
---@param alpha number
function JourneyChainCard.SetHighlight(card, size, alpha)
    card.highlight:SetScale(GLOW_SCALE * size) -- Also scales how far it reaches
    card.highlight:SetAlpha(alpha)
    card.highlight:SetShown(alpha > 0)
end

---Shows the plus or minus below the lowest card of a unit.
---@param card Button The first card of the unit
---@param lowestCard Button
---@param unit JourneyChainLayout.Unit
function JourneyChainCard.SetToggle(card, lowestCard, unit)
    local toggle = card.toggle
    toggle:ClearAllPoints()
    toggle:SetPoint("CENTER", lowestCard, "BOTTOM", 0, 0)
    JourneyIcon.SetToggle(toggle.icon, unit.folded ~= nil)
    JourneyIcon.SetToggle(toggle.highlight, unit.folded ~= nil)
    toggle:SetShown(unit.folded ~= nil or unit.branch ~= nil)
end

---@param card Button
---@param unit JourneyChainLayout.Unit
---@param questId QuestId
---@param title string
---@param rowIndex number? Further versions of a quest are rows below its card
---@param isCompact boolean Whether completed and unobtainable quests are one line high
---@param versionName string? What tells this version of the quest apart. The title is only on the first card then.
---@return number height
function JourneyChainCard.Fill(card, unit, questId, title, rowIndex, isCompact, versionName)
    local status, reason, shortReason = JourneyChainStatus.Get(questId)
    local look, width = LOOKS[status], unit.width
    versionName = versionName and "|cffcfccc4" .. versionName .. "|r"
    local isLine = rowIndex ~= nil or (isCompact and not unit.folded and #unit.ids == 1 and (status == "completed" or status == "unobtainable"))
    local isFaded = status == "unobtainable"
    card.fill:SetColorTexture(look.fill[1], look.fill[2], look.fill[3], 1)
    for _, edge in ipairs(card.edges) do edge:SetColorTexture(look.border[1], look.border[2], look.border[3], 1) end
    card.strip:SetColorTexture(look.strip[1], look.strip[2], look.strip[3], 1)
    card.strip:SetShown(not isLine)
    card.state:SetShown(not isLine)
    card.glow:SetShown((status == "active" or status == "ready") and not rowIndex)
    for _, behind in ipairs(card.behind) do
        behind.border:SetColorTexture(look.border[1], look.border[2], look.border[3], 1)
        behind.fill:SetColorTexture(look.strip[1], look.strip[2], look.strip[3], 1)
        behind.border:SetShown(unit.folded ~= nil)
        behind.fill:SetShown(unit.folded ~= nil)
    end

    -- Rows only show their status if it isn't the same for all
    local isMixed = false
    for _, id in ipairs(unit.ids) do isMixed = isMixed or JourneyChainStatus.Get(id) ~= JourneyChainStatus.Get(unit.lead) end
    local hasIcon = not rowIndex or isMixed
    if hasIcon then _SetStatusIcon(card.icon, questId, status, isLine and -14 or -12) else card.icon:Hide() end

    local pictures, typeCount = _GetPictures(questId, status, rowIndex ~= nil)
    if versionName and rowIndex and _IsForSame(questId, unit.ids[1]) then pictures = {} end
    local countText = unit.folded and unit.foldedDone .. " of " .. unit.foldedCount or #unit.ids > 1 and "any" or ""
    card.count:SetText(countText)
    card.count:SetShown(not rowIndex)
    local countWidth = countText ~= "" and not rowIndex and card.count:GetStringWidth() + 8 or 0

    card.state:SetWidth(0)
    card.state:SetText(reason or JourneyChainStatus.GetName(status == "missing" and "locked" or status))
    card.state:SetTextColor(look.text[1], look.text[2], look.text[3])
    card.state:SetAlpha(isFaded and 0.6 or 1)
    local function GetSpace() return width - 36 - #pictures * PICTURE_STEP - countWidth end
    -- For a long text: drop the icons of the quest type, then the label of the requirement, then cut the text off
    if not isLine and card.state:GetStringWidth() > GetSpace() then
        while typeCount > 0 and card.state:GetStringWidth() > GetSpace() do
            table.remove(pictures, 1)
            typeCount = typeCount - 1
        end
        if card.state:GetStringWidth() > GetSpace() and shortReason then card.state:SetText(shortReason) end
        if card.state:GetStringWidth() > GetSpace() then card.state:SetWidth(GetSpace()) end
    end
    for index = 1, max(#pictures, #card.pictures) do
        local texture = card.pictures[index] or card:CreateTexture(nil, "ARTWORK")
        card.pictures[index] = texture
        texture:SetShown(pictures[index] ~= nil)
        if pictures[index] then
            texture:SetSize(PICTURE_SIZE, PICTURE_SIZE)
            texture:ClearAllPoints()
            texture:SetPoint("TOPRIGHT", -4 - (index - 1) * PICTURE_STEP, isLine and -5 or -3)
            JourneyIcon.SetPicture(texture, pictures[index])
        end
    end
    card.count:ClearAllPoints()
    card.count:SetPoint("TOPRIGHT", -8 - #pictures * PICTURE_STEP, -6)

    local textX = (isMixed or not rowIndex) and 28 or 8
    local titleX = isLine and textX or 8
    card.title:ClearAllPoints()
    card.title:SetPoint("TOPLEFT", titleX, isLine and -8 or -TITLE_Y)
    card.title:SetWidth(isLine and width - titleX - 6 - #pictures * PICTURE_STEP or width - 16)
    card.title:SetMaxLines(isLine and 1 or 2)
    card.title:SetText(rowIndex and versionName or title)
    card.title:SetAlpha(isFaded and 0.6 or 1)

    local height = JourneyChainLine.Round(isLine and LINE_HEIGHT or TITLE_Y + ceil(card.title:GetStringHeight()) + 9)
    -- Small text is a bit wider when the chain is zoomed out. It gets some more room then, but not another line, which wouldn't fit.
    if card.title:GetStringHeight() < 1.5 * select(2, card.title:GetFont()) then card.title:SetMaxLines(1) end
    card.title:SetWidth(card.title:GetWidth() + (isLine and 4 or 7))
    local hasVersion = versionName ~= nil and not rowIndex
    card.version:SetShown(hasVersion)
    card.versionEdge:SetShown(hasVersion)
    card.versionIcon:SetShown(hasVersion and isMixed)
    if hasVersion then
        if isMixed then _SetStatusIcon(card.versionIcon, questId, status, -height - 14) end
        local x = isMixed and 28 or 8
        card.version:SetPoint("TOPLEFT", x, -height - 8)
        card.version:SetWidth(width - x - 6)
        card.version:SetText(versionName)
        card.version:SetAlpha(isFaded and 0.6 or 1)
        card.versionEdge:SetColorTexture(look.border[1], look.border[2], look.border[3], 1)
        card.versionEdge:SetPoint("TOPLEFT", 0, -height)
        card.versionEdge:SetPoint("TOPRIGHT", 0, -height)
        height = height + JourneyChainLine.Round(LINE_HEIGHT)
    end
    card:Show()
    return height
end

---Puts a card on whole pixels of the screen. Has to be called again after the zoom changed.
---@param card Button
---@param x number
---@param y number Downwards
---@param width number
---@param height number
function JourneyChainCard.Place(card, x, y, width, height)
    local Round = JourneyChainLine.Round
    local pixel, left, top = JourneyChainLine.GetPixelSize(), Round(x), Round(y)
    card:SetPoint("TOPLEFT", left, -top)
    -- The edges of two rows are on top of each other
    card:SetSize(Round(x + width) - left, Round(y + height) - top + (card.isAboveRow and pixel or 0))
    if card.pixel ~= pixel then
        card.pixel = pixel
        _SetEdgeSize(card.edges, card, pixel)
        card.versionEdge:SetHeight(pixel)
    end
end

return JourneyChainCard
