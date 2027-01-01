---The window that shows a quest chain: a card per quest, with lines from each quest to what it unlocks. JourneyChainLayout decides
---where everything goes, and this moves it there. Prototype, see docs/journey-chain-design.md. Its new texts aren't translated yet.
---@class JourneyChainView
local JourneyChainView = QuestieLoader:CreateModule("JourneyChainView")

---@type JourneyChainCamera
local JourneyChainCamera = QuestieLoader:ImportModule("JourneyChainCamera")
---@type JourneyChainCard
local JourneyChainCard = QuestieLoader:ImportModule("JourneyChainCard")
---@type JourneyChainLayout
local JourneyChainLayout = QuestieLoader:ImportModule("JourneyChainLayout")
---@type JourneyChainLine
local JourneyChainLine = QuestieLoader:ImportModule("JourneyChainLine")
---@type JourneyChainPlaces
local JourneyChainPlaces = QuestieLoader:ImportModule("JourneyChainPlaces")
---@type JourneyChainStatus
local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
---@type JourneyChainTooltip
local JourneyChainTooltip = QuestieLoader:ImportModule("JourneyChainTooltip")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestieOptionsUtils
local QuestieOptionsUtils = QuestieLoader:ImportModule("QuestieOptionsUtils")
---@type QuestieOptionsWindow
local QuestieOptionsWindow = QuestieLoader:ImportModule("QuestieOptionsWindow")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local tremove = table.remove
local GREEN, GOLD, GRAY = JourneyChainLine.GREEN, JourneyChainLine.GOLD, JourneyChainLine.GRAY

local PADDING, FOOTER_HEIGHT = 30, 38
-- The distance is from a line to a label beside it
local LABEL_HEIGHT, LABEL_DISTANCE = 18, 12
local LABEL_FILL, LABEL_TEXT, LABEL_BORDER = {0.07, 0.05, 0.03}, {0.85, 0.8, 0.69}, {0.42, 0.36, 0.27}
-- Large enough for most chains, so that the window never has to change its size
local WIDTH, HEIGHT, MIN_WIDTH, MIN_HEIGHT, MAX_SCREEN_PART = 1050, 680, 560, 320, 0.9
-- Above the frame of the chain. Quests that come out of a branch or go into it are below the others.
local MOVING_LEVEL, ROW_LEVEL, CARD_LEVEL, SELECTED_LEVEL, LABEL_LEVEL = 2, 3, 4, 5, 8

local MOVE_SECONDS = 0.2
-- How bright the rest is while the mouse is on a quest: what it leads to, and what it has nothing to do with. The path to it stays
-- fully lit.
local FOLLOWING, DIMMED = 0.6, 0.25
-- For the whole way from invisible to visible
local LIGHT_SECONDS, UNLIGHT_SECONDS, FAST_UNLIGHT_SECONDS = 0.15, 0.4, 0.15
-- The white glow has its full size around the card under the mouse, and a smaller one around the selected card. It grows and shrinks
-- between them: this fast, where 1 / speed is the time in seconds for about two thirds of the way.
local HOVERED_SIZE, SELECTED_SIZE, HIGHLIGHT_ALPHA, HIGHLIGHT_SPEED = 1, 0.5, 0.7, 24
-- A path stays lit for a moment after the mouse left its card, so it can cross the gap to the next card. Further away than that
-- gap, the player is done with it. Chains go from top to bottom, so the next card is further away up and down than sideways.
local LINGER_SECONDS, FAR_X, FAR_Y = 0.25, 30, 70
-- How far the mouse has to move with the button held until it isn't a click anymore
local DRAG_DISTANCE = 4

local CLASS_BITS = {}
for classId = 1, 13 do CLASS_BITS[classId] = 2 ^ (classId - 1) end

---Something in the chain that keeps its identity while the chain changes, so it can move from its old to its new place.
---@class JourneyChainView.Item
---@field id string
---@field type "card"|"line"|"label"
---@field frame Frame? Of a card or label
---@field line JourneyChainLine.Line?
---@field unit JourneyChainLayout.Unit? Of a card
---@field units JourneyChainLayout.Unit[]? Of a label
---@field links {from: QuestId, to: QuestId}[]? Of a line
---@field borderColor number[]? Of a label
---@field width number? Of a card or label
---@field height number?
---@field place number[] Where it is now: x and y in turn, twice for a line
---@field from number[] Where it was when it started to move
---@field to number[]
---@field presence number From 0 to 1, for appearing and disappearing
---@field light number How bright it is now
---@field targetLight number
---@field highlightSize number? Of the white glow around a card
---@field highlightAlpha number?
---@field isLeaving boolean?

local window
-- What is shown: the chain, the selected quest, and what is collapsed: the keys of its units, by the first one. Only the player
-- changes these.
local graph, makeStep, selectedId
local isCompact, collapsed = false, {}
-- All units of the chain, their branches, and the units on the screen, where a collapsed branch is one
local allUnits, unitByQuest, branches, shownUnits
-- What tells the versions of a quest apart, by the key of its unit. False if nothing does.
local versionNames = {}
---@type table<string, JourneyChainView.Item>
local items = {}
local freeFrames = {card = {}, label = {}}
-- The card under the mouse, the one it left last, and the units to light besides the path, as for the plus or minus
local hovered, lastHovered, litMembers
local lingerSeconds, moveSeconds
local isRefreshing, refreshedQuestId = false, nil
-- Whether the mouse moved the chain since the button was pressed
local hasDragged = false
-- The quests shown for collapsed branches that aren't done completely
local unfinishedLeads = {}

---@param mask number? 0 or nil for everyone
---@param otherMask number?
---@param bits table<number, number>
---@return boolean
local function _HasSharedBit(mask, otherMask, bits)
    if (mask or 0) == 0 or (otherMask or 0) == 0 then return true end
    for _, value in pairs(bits) do
        -- Race masks are too large for the bit library
        if floor(mask / value) % 2 == 1 and floor(otherMask / value) % 2 == 1 then return true end
    end
    return false
end

local quests = {
    CanOfferBoth = function(questId, otherId)
        local Get = QuestieDB.QueryQuestSingle
        return _HasSharedBit(Get(questId, "requiredRaces"), Get(otherId, "requiredRaces"), LibQuestieDB.Enum.raceMaskById)
            and _HasSharedBit(Get(questId, "requiredClasses"), Get(otherId, "requiredClasses"), CLASS_BITS)
    end,
    GetName = function(questId) return QuestieDB.QueryQuestSingle(questId, "name") end,
    GetExclusives = function(questId) return QuestieDB.QueryQuestSingle(questId, "exclusiveTo") or {} end,
    GetRank = function(questId) return JourneyChainStatus.GetRank((JourneyChainStatus.Get(questId))) end,
}

--------------------------------------------------------------- Colors --------------------------------------------------------------

local function _GetTargetColor(questId)
    if JourneyChainStatus.Get(questId) == "completed" then return GREEN end
    return JourneyChainStatus.CanDoNow(questId) and GOLD or GRAY
end

local NOT_DONE, IN_LOG, DONE = 0, 1, 2

---The color for how far the quests are that a line or a join comes from: green if they are done, gold if the rest only has to be in the
---quest log and is, or else gray. Of a choice one quest is enough. Quests that aren't needed only count if there are no others.
---@param links JourneyChainLayout.Link[]
---@return number[] color
function JourneyChainView.GetProgressColor(links)
    local progress, conditions, isNeeded = {}, {}, false
    for _, link in ipairs(links) do
        local status = JourneyChainStatus.Get(link.from)
        local value = status == "completed" and not unfinishedLeads[link.from] and DONE
            or link.need and (status == "active" or status == "ready") and IN_LOG or NOT_DONE
        progress[link.from] = max(progress[link.from] or NOT_DONE, value)
        isNeeded = isNeeded or not link.isOptional
    end
    for _, link in ipairs(links) do
        if not (isNeeded and link.isOptional) then
            local condition = link.choice or not isNeeded and "optional" or link.from
            conditions[condition] = max(conditions[condition] or NOT_DONE, progress[link.from])
        end
    end
    local lowest = DONE
    for _, value in pairs(conditions) do lowest = min(lowest, value) end
    return lowest == DONE and GREEN or lowest == IN_LOG and GOLD or GRAY
end

---@param segment JourneyChainLayout.Segment
local function _GetLineColor(segment)
    if segment.role == "neck" then return _GetTargetColor(segment.links[1].to) end
    local color = JourneyChainView.GetProgressColor(segment.links)
    if segment.role == "branch" and color ~= GRAY then return _GetTargetColor(segment.links[1].to) end
    return color
end

---@param label JourneyChainLayout.Label
---@return string
function JourneyChainView.GetLabelText(label)
    if label.isJoin then
        if label.isChoice then return "Any" end
        if label.needed < 2 then return label.optional .. " optional" end
        return label.needed == 2 and "Requires both" or "Requires all " .. label.needed
    end
    if label.isOptional then return "Optional" end
    local need = label.need == "active" and "While in quest log" or label.need == "accepted" and "Once accepted"
    if not label.isSplit then return need end
    return need and "Only one, " .. need:lower() or "Only one"
end

--------------------------------------------------------------- Items ---------------------------------------------------------------

---@param item JourneyChainView.Item
local function _ShowPlace(item)
    local place = item.place
    if item.type == "line" then
        local line = item.line
        line.x1, line.y1, line.x2, line.y2 = place[1], place[2], place[3], place[4]
        JourneyChainLine.Draw(line)
    elseif item.type == "card" then
        JourneyChainCard.Place(item.frame, place[1], place[2], item.width, item.height)
    else
        local Round, pixel, frame = JourneyChainLine.Round, JourneyChainLine.GetPixelSize(), item.frame
        frame:SetPoint("TOPLEFT", Round(place[1]), -Round(place[2]))
        frame:SetSize(Round(item.width), Round(item.height))
        frame.fill:SetPoint("TOPLEFT", pixel, -pixel)
        frame.fill:SetPoint("BOTTOMRIGHT", -pixel, pixel)
    end
end

---@param item JourneyChainView.Item
local function _ShowAlpha(item)
    if item.type == "line" then
        JourneyChainLine.SetLight(item.line, item.light, item.presence)
    elseif item.type == "label" then
        -- Stays opaque, or the line below it would be visible
        local frame = item.frame
        local red, green, blue = JourneyChainLine.Dim(item.borderColor, item.light)
        frame.border:SetColorTexture(red, green, blue, 1)
        red, green, blue = JourneyChainLine.Dim(LABEL_FILL, item.light)
        frame.fill:SetColorTexture(red, green, blue, 1)
        frame.text:SetTextColor(JourneyChainLine.Dim(LABEL_TEXT, item.light))
        frame:SetAlpha(item.presence)
    else
        item.frame:SetAlpha(item.light * item.presence)
    end
end

---@param item JourneyChainView.Item
local function _Release(item)
    items[item.id] = nil
    if item.type == "line" then
        JourneyChainLine.Release(item.line)
    else
        item.frame.item = nil
        item.frame:Hide()
        item.frame:ClearAllPoints()
        tinsert(freeFrames[item.type], item.frame)
    end
    if hovered == item then hovered = nil end
    if lastHovered == item then lastHovered = nil end
end

--------------------------------------------------------------- Light ---------------------------------------------------------------

local _StartUpdating, _StartDragging, _ShowCamera, _UpdateZoomText

---Lights up everything that leads to the quest under the mouse, softly what it leads to, and dims the rest.
local function _UpdateLight()
    local light = {}
    local function AddBefore(unit)
        if light[unit.lead] == 1 then return end
        light[unit.lead] = 1
        for _, input in ipairs(unit.inputs) do AddBefore(input.unit) end
    end
    local function AddAfter(unit)
        for _, output in ipairs(unit.outputs) do
            if not light[output.lead] then
                light[output.lead] = FOLLOWING
                AddAfter(output)
            end
        end
    end
    if hovered then
        AddBefore(hovered.unit)
        AddAfter(hovered.unit)
        local isMember = {}
        for _, member in ipairs(litMembers or {}) do isMember[member.key] = true end
        for _, unit in ipairs(shownUnits) do
            if isMember[unit.key] then light[unit.lead] = 1 end
        end
    end

    for _, item in pairs(items) do
        local target = hovered and DIMMED or 1
        if hovered and item.unit then
            target = light[item.unit.lead] or DIMMED
        elseif hovered and item.units then
            for _, unit in ipairs(item.units) do target = max(target, light[unit.lead] or DIMMED) end
        elseif hovered then
            -- A line is as bright as the darker one of its ends, or of the brightest pair if it leads to several quests
            for _, link in ipairs(item.links) do target = max(target, min(light[link.from] or 0, light[link.to] or 0)) end
        end
        if not item.isLeaving then item.targetLight = target end
    end
    _StartUpdating()
end

---@param item JourneyChainView.Item?
---@param members JourneyChainLayout.Unit[]? Units to light besides the path to it
local function _SetHovered(item, members)
    lingerSeconds = nil
    lastHovered = hovered or lastHovered
    hovered, litMembers = item, members
    _UpdateLight()
end

---@param item JourneyChainView.Item Of a card
local function _IsSelected(item)
    local hiddenIds = item.unit.hiddenIds
    return item.questId == selectedId or (hiddenIds ~= nil and hiddenIds[selectedId] == true)
end

---@param item JourneyChainView.Item Of a card
local function _SetLevel(item)
    local isPassing = item.isLeaving or item.isNew
    local level = isPassing and MOVING_LEVEL or _IsSelected(item) and SELECTED_LEVEL or item.level
    item.frame:SetFrameLevel(window.canvas:GetFrameLevel() + level)
end

---@return JourneyChainLayout.Unit unit The one on the screen that has the selected quest, which can be a collapsed branch
local function _GetSelectedUnit()
    for _, unit in ipairs(shownUnits) do
        if unit.key == unitByQuest[selectedId].key or (unit.hiddenIds and unit.hiddenIds[selectedId]) then return unit end
    end
    error("The selected quest isn't in the chain")
end

---@param unit JourneyChainLayout.Unit
---@return number x In the chain
---@return number y
local function _GetCenter(unit)
    local place = unit.cards[1].to
    return place[1] + unit.width / 2, place[2] + unit.height / 2
end

---Shows which quest is selected. Moves nothing.
local function _UpdateSelection()
    for _, item in pairs(items) do
        if item.type == "card" then
            if not moveSeconds then _SetLevel(item) end
        end
    end
    _StartUpdating()
    window:SetTitle(l10n(graph.missingRequirements and "Incomplete chain" or "Chain") .. "  /  " .. makeStep(selectedId).text)

    local others, isOnlyOthers = JourneyChainLayout.GetOthers(allUnits, branches, unitByQuest[selectedId]), true
    for key, keys in pairs(collapsed) do isOnlyOthers = isOnlyOthers and others[key] and #others[key] == #keys end
    for key in pairs(others) do isOnlyOthers = isOnlyOthers and collapsed[key] end
    window.expandAll:SetEnabled(next(collapsed) ~= nil)
    window.collapseOthers:SetEnabled(not isOnlyOthers)
end

--------------------------------------------------------------- Mouse ---------------------------------------------------------------

---@param item JourneyChainView.Item
local function _ShowCardTooltip(item)
    GameTooltip:SetOwner(item.frame, "ANCHOR_RIGHT")
    JourneyChainTooltip.Fill(item.questId, unitByQuest[item.questId])
    local unit = item.unit
    GameTooltip:AddLine(" ")
    if #unit.ids > 1 then GameTooltip:AddLine(#unit.ids .. " versions of this quest. You only need one.", 0.5, 0.8, 1) end
    if unit.folded then
        GameTooltip:AddLine("Click to expand all " .. unit.foldedCount .. " quests", 0.5, 0.8, 1)
    elseif item.questId ~= selectedId then
        GameTooltip:AddLine("Click to select it", 0.5, 0.8, 1)
    end
    GameTooltip:AddLine("Right-click to open it in the Journey", 0.5, 0.8, 1)
    local target = JourneyChainPlaces.GetTarget(item.questId)
    if target and target.showOnMap then GameTooltip:AddLine("Shift+Right-click to show " .. target.name .. " on the map", 0.5, 0.8, 1) end
    GameTooltip:Show()
end

---@param item JourneyChainView.Item
local function _ShowToggleTooltip(item)
    GameTooltip:SetOwner(item.frame.toggle, "ANCHOR_RIGHT")
    local unit = item.unit
    GameTooltip:SetText(unit.folded and "Expand " .. #unit.folded .. " quests" or "Collapse " .. #unit.branch .. " quests", 1, 1, 1)
    GameTooltip:Show()
end

---Collapses or expands a branch, while the plus or minus stays under the mouse.
---@param item JourneyChainView.Item
local function _ToggleBranch(item)
    local unit = item.unit
    local key = unit.key
    collapsed[key] = not unit.folded and JourneyChainLayout.GetKeys(unit.branch) or nil
    PlaySound(collapsed[key] and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    litMembers = unit.folded or unit.branch -- What comes out of the branch shouldn't be dimmed
    JourneyChainView.Draw(key)
    if GameTooltip:IsOwned(item.frame.toggle) then _ShowToggleTooltip(item) else GameTooltip:Hide() end
end

---The part of the plus or minus that is outside of the card counts too.
local function _IsMouseOver(item)
    local frame = item.frame
    return window.view:IsMouseOver() and (frame:IsMouseOver() or (frame.toggle:IsShown() and frame.toggle:IsMouseOver(4, -4, -6, 6)))
end

---@param item JourneyChainView.Item?
---@return boolean isFar Whether the mouse is further from a card than the next card could be
local function _IsMouseFar(item)
    if not item or not window.view:IsMouseOver() then return true end
    local scale, frame = item.frame:GetEffectiveScale(), item.frame
    local x, y = GetCursorPosition()
    x, y = x / scale, y / scale
    local distanceX = max(frame:GetLeft() - x, x - frame:GetRight(), 0)
    local distanceY = max(frame:GetBottom() - y, y - frame:GetTop(), 0)
    return distanceX > FAR_X or distanceY > FAR_Y
end

local function _OnLeave()
    GameTooltip:Hide()
    -- While cards move they slide in and out under the mouse. _FinishMoving looks where the mouse is afterwards.
    if moveSeconds or not hovered then return end
    lingerSeconds = LINGER_SECONDS
    _StartUpdating()
end

local function _CreateCard()
    local card = JourneyChainCard.Create(window.canvas)
    card:SetScript("OnEnter", function(self)
        if moveSeconds or not self.item then return end
        _SetHovered(self.item)
        _ShowCardTooltip(self.item)
    end)
    card:SetScript("OnLeave", _OnLeave)
    card:SetScript("OnMouseDown", function(_, button) _StartDragging(button) end)
    card:SetScript("OnClick", function(self, button)
        if hasDragged and button == "LeftButton" then return end
        local item = self.item
        if button == "RightButton" and IsShiftKeyDown() then
            local target = JourneyChainPlaces.GetTarget(item.questId)
            if target and target.showOnMap then
                window:Hide() -- It would cover the map, and so would the Journey
                makeStep(item.questId).hideJourney()
                target.showOnMap()
            end
        elseif button == "RightButton" then
            window:Hide() -- It would cover the Journey
            makeStep(item.questId).onClick()
        elseif item.unit.folded then
            _ToggleBranch(item)
        else
            selectedId = item.questId
            _UpdateSelection()
            _ShowCardTooltip(item)
        end
    end)
    card.toggle:SetScript("OnEnter", function()
        if moveSeconds or not card.item then return end
        _SetHovered(card.item, not card.item.unit.folded and card.item.unit.branch or nil)
        _ShowToggleTooltip(card.item)
    end)
    card.toggle:SetScript("OnLeave", _OnLeave)
    card.toggle:SetScript("OnClick", function() _ToggleBranch(card.item) end)
    return card
end

--------------------------------------------------------------- Moving --------------------------------------------------------------

local function _FinishMoving()
    moveSeconds = nil
    for _, item in pairs(items) do
        if item.isLeaving then
            _Release(item)
        elseif item.type == "card" then
            _SetLevel(item)
        end
    end
    if hovered and _IsMouseOver(hovered) then return end
    for _, item in pairs(items) do
        if item.type == "card" and _IsMouseOver(item) then
            _SetHovered(item)
            _ShowCardTooltip(item)
            return
        end
    end
    _OnLeave()
end

---@param part number How much of the move is done, from 0 to 1
local function _Move(part)
    local left = (1 - part) ^ 3 -- Fast at first, and then slower
    for _, item in pairs(items) do
        if item.isMoving then
            for index, to in ipairs(item.to) do item.place[index] = to + (item.from[index] - to) * left end
            _ShowPlace(item)
        end
        local target = item.isLeaving and 0 or 1
        if item.presence ~= target or item.isMoving then
            -- Lines leave before the cards have moved far, and new ones come when the cards are almost there
            local progress = part
            if item.type ~= "card" then progress = item.isLeaving and min(1, part * 3) or max(0, part * 2 - 1) end
            item.presence = item.startPresence + (target - item.startPresence) * progress
            _ShowAlpha(item)
        end
    end
end

---Brings the glow of a card closer to how it should be.
---@param item JourneyChainView.Item Of a card
---@param seconds number
---@return boolean hasChanged
local function _UpdateHighlight(item, seconds)
    local isHovered = item == hovered
    local size = isHovered and HOVERED_SIZE or SELECTED_SIZE
    local alpha = (isHovered or _IsSelected(item)) and not item.isLeaving and HIGHLIGHT_ALPHA or 0
    if item.highlightSize == size and item.highlightAlpha == alpha then return false end

    local part = 1 - math.exp(-seconds * HIGHLIGHT_SPEED) -- Fast at first, and then slower
    item.highlightSize = item.highlightSize + (size - item.highlightSize) * part
    item.highlightAlpha = item.highlightAlpha + (alpha - item.highlightAlpha) * part
    if abs(size - item.highlightSize) < 0.01 and abs(alpha - item.highlightAlpha) < 0.01 then
        item.highlightSize, item.highlightAlpha = size, alpha
    end
    JourneyChainCard.SetHighlight(item.frame, item.highlightSize, item.highlightAlpha)
    return true
end

local function _Update(_, seconds)
    local isBusy = false
    if JourneyChainCamera.Update(seconds) then
        _ShowCamera()
        isBusy = true
    end
    if moveSeconds then
        moveSeconds = moveSeconds + seconds
        _Move(min(1, moveSeconds / MOVE_SECONDS))
        if moveSeconds >= MOVE_SECONDS then _FinishMoving() end
        isBusy = true
    end
    if lingerSeconds then
        lingerSeconds = lingerSeconds - seconds
        if lingerSeconds <= 0 or _IsMouseFar(hovered) then _SetHovered(nil) end
        isBusy = true
    end
    local step = seconds / (hovered and LIGHT_SECONDS or _IsMouseFar(lastHovered) and FAST_UNLIGHT_SECONDS or UNLIGHT_SECONDS)
    for _, item in pairs(items) do
        if item.type == "card" and _UpdateHighlight(item, seconds) then isBusy = true end
        if item.light ~= item.targetLight then
            item.light = item.light < item.targetLight and min(item.targetLight, item.light + step) or max(item.targetLight, item.light - step)
            _ShowAlpha(item)
            isBusy = true
        end
    end
    if not isBusy then window.canvas:SetScript("OnUpdate", nil) end
end

function _StartUpdating()
    window.canvas:SetScript("OnUpdate", _Update)
end

--------------------------------------------------------------- Window --------------------------------------------------------------

---Shows the part of the chain that the camera is at.
---@param isNew boolean? Whether everything is put in place afterwards anyway
function _ShowCamera(isNew)
    local zoom, canvas = JourneyChainCamera.zoom, window.canvas
    local hasZoomed = canvas:GetScale() ~= zoom
    canvas:SetScale(zoom)
    JourneyChainLine.UpdatePixelSize()
    -- On whole pixels of the screen, as the window itself can be between two of them. Otherwise thin edges get lost.
    local left, top = window.view:GetLeft() / zoom, window.view:GetTop() / zoom
    local x = JourneyChainLine.Round(left + JourneyChainCamera.x / zoom) - left
    local y = top - JourneyChainLine.Round(top - JourneyChainCamera.y / zoom)
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", x, -y)
    if hasZoomed and not isNew then
        for _, item in pairs(items) do
            _ShowPlace(item)
            if item.type == "line" then _ShowAlpha(item) end
        end
    end
    _UpdateZoomText()
end

---@param x number
---@param y number
local function _Pan(x, y)
    JourneyChainCamera.MoveTo(x, y)
    _ShowCamera()
end

---@return number x Where the mouse is in the window
---@return number y Downwards
local function _GetMousePlace()
    local x, y = GetCursorPosition()
    local scale = window.view:GetEffectiveScale()
    return x / scale - window.view:GetLeft(), window.view:GetTop() - y / scale
end

function JourneyChainView.ZoomToFit()
    JourneyChainCamera.ZoomToFit()
    _StartUpdating()
end

---Goes back to the full size at the selected quest.
function JourneyChainView.ZoomToSelected()
    JourneyChainCamera.ZoomTo(_GetCenter(_GetSelectedUnit()))
    _StartUpdating()
end

---Moves the chain with the mouse for as long as the button is held. A click on a card is only one if the mouse didn't move.
function _StartDragging(button)
    if button ~= "LeftButton" then return end
    local startX, startY = _GetMousePlace()
    local chainX, chainY = JourneyChainCamera.x, JourneyChainCamera.y
    hasDragged = false
    window.view:SetScript("OnUpdate", function(self)
        if not IsMouseButtonDown("LeftButton") then
            self:SetScript("OnUpdate", nil)
            return
        end
        local x, y = _GetMousePlace()
        if not hasDragged and max(abs(x - startX), abs(y - startY)) < DRAG_DISTANCE then return end
        if not hasDragged then
            hasDragged = true
            JourneyChainCamera.Stop()
            GameTooltip:Hide()
        end
        _Pan(chainX + x - startX, chainY + y - startY)
    end)
end

local function _CreateView(content)
    local view = CreateFrame("Frame", nil, content)
    view:SetPoint("TOPLEFT")
    view:SetPoint("BOTTOMRIGHT", 0, FOOTER_HEIGHT - 10)
    view:SetClipsChildren(true)
    view:EnableMouse(true)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta)
        JourneyChainCamera.ZoomBy(delta, _GetMousePlace())
        _StartUpdating()
    end)
    view:SetScript("OnMouseDown", function(_, button) _StartDragging(button) end)
    view:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    view:SetScript("OnSizeChanged", function(self, width, height)
        JourneyChainCamera.SetView(width, height)
        -- Keeps the middle in the middle
        if self.width and graph then
            _Pan(JourneyChainCamera.x + (width - self.width) / 2, JourneyChainCamera.y + (height - self.height) / 2)
        end
        self.width, self.height = width, height
    end)
    return view
end

local function _CreateFooterButton(text, onClick)
    local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    button:SetSize(130, 22)
    button:SetFrameLevel(window:GetFrameLevel() + 10)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

---How large the chain is. A click shows all of it, and another one goes back to the selected quest.
local function _CreateZoomText()
    local button = CreateFrame("Button", nil, window)
    button:SetSize(60, 22)
    button:SetPoint("BOTTOM", 0, 10)
    button:SetFrameLevel(window:GetFrameLevel() + 10)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.text:SetPoint("CENTER")
    button:SetScript("OnClick", function()
        if JourneyChainCamera.IsFitting() then JourneyChainView.ZoomToSelected() else JourneyChainView.ZoomToFit() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Scroll to zoom, drag to move", 1, 1, 1)
        GameTooltip:AddLine("Click to show everything, or to go back to the selected quest", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

function _UpdateZoomText()
    window.zoomText.text:SetText(floor(JourneyChainCamera.zoom * 100 + 0.5) .. "%")
end

local function _CreateWindow()
    local screenWidth, screenHeight = UIParent:GetSize()
    window = QuestieOptionsWindow.Create({
        name = "QuestieJourneyChainViewFrame",
        title = l10n("Chain"),
        strata = "FULLSCREEN_DIALOG", -- Match Journey, with the popup above its content
        isPopup = true,
        width = min(WIDTH, screenWidth * MAX_SCREEN_PART),
        height = min(HEIGHT, screenHeight * MAX_SCREEN_PART),
        minWidth = MIN_WIDTH,
        minHeight = MIN_HEIGHT,
        onResized = function() JourneyChainView.Draw() end, -- Stacks can have more or fewer columns now
    })
    window.view = _CreateView(window.canvasContainer)
    window.dragBar:HookScript("OnMouseUp", function() _ShowCamera() end) -- The window can be between two pixels now
    window.canvas = CreateFrame("Frame", nil, window.view)
    window.canvas:SetSize(1, 1)
    JourneyChainLine.Initialize(window.canvas, {QuestieOptionsWindow.GetBackgroundColor()})

    local compact = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    compact:SetSize(24, 24)
    compact:SetPoint("BOTTOMLEFT", 12, 8)
    compact:SetFrameLevel(window:GetFrameLevel() + 10)
    compact.label = compact:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    compact.label:SetPoint("LEFT", compact, "RIGHT", 2, 0)
    compact.label:SetText("Compact completed and unobtainable")
    compact:SetScript("OnClick", function(self)
        isCompact = self:GetChecked()
        JourneyChainView.Draw()
    end)
    window.compact = compact

    window.zoomText = _CreateZoomText()

    window.expandAll = _CreateFooterButton("Expand all", function()
        wipe(collapsed)
        JourneyChainView.Draw()
    end)
    window.expandAll:SetPoint("BOTTOMRIGHT", -30, 10)
    window.collapseOthers = _CreateFooterButton("Collapse others", function()
        collapsed = JourneyChainLayout.GetOthers(allUnits, branches, unitByQuest[selectedId])
        JourneyChainView.Draw()
    end)
    window.collapseOthers:SetPoint("RIGHT", window.expandAll, "LEFT", -6, 0)
end

-------------------------------------------------------------- Drawing --------------------------------------------------------------

---Chooses the quest that a collapsed branch shows: one the player can do now, or else the next one in a plain row of quests. A
---branch that splits up has no next one, so it shows its first quest.
local function _PrepareFolded(unit)
    local actionable, nextInRow, isRow = nil, nil, true
    unit.foldedDone, unit.foldedCount, unit.hiddenIds = 0, #unit.folded, {}
    for index, member in ipairs(unit.folded) do
        for _, id in ipairs(member.ids) do unit.hiddenIds[id] = true end
        isRow = isRow and (index == #unit.folded or #member.outputs == 1)
        if JourneyChainStatus.Get(member.lead) == "completed" then
            unit.foldedDone = unit.foldedDone + 1
        else
            nextInRow = nextInRow or member.lead
            if JourneyChainStatus.CanDoNow(member.lead) then actionable = actionable or member.lead end
        end
    end
    local first, last = unit.folded[1].lead, unit.folded[#unit.folded].lead
    unit.lead = actionable or (isRow and (nextInRow or last)) or first
    unit.ids = {unit.lead}
    unfinishedLeads[unit.lead] = unit.foldedDone < unit.foldedCount
end

---@return table<QuestId, QuestId> containers For each unit in a collapsed branch, the unit that is shown for it
local function _GetContainers()
    local containers = {}
    for _, unit in ipairs(shownUnits or {}) do
        for _, member in ipairs(unit.folded or {}) do containers[member.key] = unit.key end
    end
    return containers
end

---@param id string
---@param type "card"|"line"|"label"
---@return JourneyChainView.Item
local function _UseItem(id, type)
    local item = items[id]
    if not item then
        item = {id = id, type = type, presence = 0, isNew = true}
        items[id] = item
        if type ~= "line" then
            item.frame = tremove(freeFrames[type]) or (type == "card" and _CreateCard() or JourneyChainView.CreateLabel())
            item.frame.item = item
            item.frame:Show()
        end
        if type == "card" then
            item.highlightSize, item.highlightAlpha = SELECTED_SIZE, 0
            JourneyChainCard.SetHighlight(item.frame, SELECTED_SIZE, 0)
        end
    end
    item.isUsed, item.isLeaving = true, nil
    return item
end

function JourneyChainView.CreateLabel()
    local frame = CreateFrame("Frame", nil, window.canvas)
    frame:SetFrameLevel(window.canvas:GetFrameLevel() + LABEL_LEVEL)
    frame.border = frame:CreateTexture(nil, "BACKGROUND")
    frame.border:SetAllPoints()
    frame.fill = frame:CreateTexture(nil, "BORDER")
    QuestieOptionsUtils.DisableSnapping(frame.border)
    QuestieOptionsUtils.DisableSnapping(frame.fill)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.text:SetPoint("CENTER")
    return frame
end

---Fills a card per quest, and sets the size of each unit from its cards.
---@param unit JourneyChainLayout.Unit
local function _UseCards(unit)
    if unit.folded then _PrepareFolded(unit) end
    unit.width, unit.height, unit.cards = JourneyChainLayout.GetWidth(unit), 0, {}
    if #unit.ids > 1 and versionNames[unit.key] == nil then versionNames[unit.key] = JourneyChainPlaces.GetVersionNames(unit.ids) or false end
    local names = #unit.ids > 1 and versionNames[unit.key] or {}
    for index, questId in ipairs(unit.ids) do
        local item = _UseItem("card:" .. unit.key .. ":" .. index, "card")
        item.unit, item.questId, item.level = unit, questId, index > 1 and ROW_LEVEL or CARD_LEVEL
        item.frame:EnableMouse(true)
        item.offsetY = unit.height
        local title, name, rowIndex = makeStep(questId).text, names[questId], index > 1 and index - 1 or nil
        if name then
            title = QuestieLib:GetColoredQuestName(questId, true, false, false) -- Every version has its own ID
            if Questie.db.profile.showQuestIDs.journey then name = name .. " (" .. questId .. ")" end
        end
        local height = JourneyChainCard.Fill(item.frame, unit, questId, title, rowIndex, isCompact, name)
        item.width, item.height = unit.width, height
        item.frame.isAboveRow = index < #unit.ids
        unit.height = unit.height + height
        item.frame.toggle:Hide()
        unit.cards[index] = item
    end
    JourneyChainCard.SetToggle(unit.cards[1].frame, unit.cards[#unit.cards].frame, unit)
end

---@param segment JourneyChainLayout.Segment
---@param keyByLead table<QuestId, QuestId>
local function _UseLine(segment, keyByLead)
    -- What a line connects identifies it, also when a branch collapses at one of its ends
    local names = {}
    for index, link in ipairs(segment.links) do names[index] = keyByLead[link.from] .. ">" .. keyByLead[link.to] end
    if segment.role == "neck" then names = {keyByLead[segment.links[1].to]} end -- The only one into this quest
    table.sort(names)
    local id = "line:" .. segment.role .. (segment.y1 == segment.y2 and "h" or "v") .. table.concat(names, ",")
    while items[id] and items[id].isUsed do id = id .. "+" end

    local item = _UseItem(id, "line")
    local color = _GetLineColor(segment)
    item.line = item.line or {}
    item.line.kind, item.line.color, item.line.hasArrow = segment.kind, color, segment.arrow
    item.line.topColor = segment.fade and JourneyChainView.GetProgressColor(segment.links) or nil
    item.line.continuesStart, item.line.continuesEnd = segment.continuesStart, segment.continuesEnd
    item.links = segment.links
    item.to = {segment.x1 + PADDING, segment.y1 + PADDING, segment.x2 + PADDING, segment.y2 + PADDING}
end

---@param label JourneyChainLayout.Label
local function _UseLabel(label)
    local item = _UseItem("label:" .. label.id, "label")
    local isMet
    if label.links then
        isMet = JourneyChainView.GetProgressColor(label.links) == GREEN
    elseif label.isLeaving then
        local status = JourneyChainStatus.Get(label.units[1].lead)
        isMet = status == "completed" or (label.need ~= nil and (status == "active" or status == "ready"))
    else
        isMet = _GetTargetColor(label.units[1].lead) ~= GRAY
    end
    local frame = item.frame
    item.units = label.units
    item.borderColor = isMet and GREEN or LABEL_BORDER
    frame.text:SetText(JourneyChainView.GetLabelText(label))
    item.width, item.height = frame.text:GetStringWidth() + 16, LABEL_HEIGHT
    local left = label.isBeside and label.x + LABEL_DISTANCE or label.x - item.width / 2
    item.to = {left + PADDING, label.y + PADDING - item.height / 2}
end

---Sends every item from where it is now to its new place. Quests of a branch come out of its card or go into it.
---@param shiftX number How far the chain itself moved in the window
---@param shiftY number
---@param oldContainers table<QuestId, QuestId>
---@param canMove boolean Otherwise everything is there right away
local function _StartMoving(shiftX, shiftY, oldContainers, canMove)
    local containers = _GetContainers()
    local isMoving = false
    local function GetHeadPlace(key, field)
        local head = key and items["card:" .. key .. ":1"]
        return head and head[field]
    end
    for _, item in pairs(items) do
        if not item.isNew then
            for index = 1, #item.place do item.place[index] = item.place[index] - (index % 2 == 1 and shiftX or shiftY) end
        end
    end
    for _, item in pairs(items) do
        if not item.isUsed and not item.isLeaving then
            item.isLeaving, item.to = true, {unpack(item.place)}
            if item.type == "card" then
                item.to = {unpack(GetHeadPlace(containers[item.unit.key], "to") or item.place)}
                item.frame:EnableMouse(false)
                item.frame.toggle:Hide()
            end
        elseif item.isNew then
            local origin = item.type == "card" and GetHeadPlace(oldContainers[item.unit.key], "place")
            item.place = {unpack(origin or item.to)}
        end
        item.from, item.startPresence, item.isMoving = {unpack(item.place)}, item.presence, false
        for index, to in ipairs(item.to) do item.isMoving = item.isMoving or abs(to - item.from[index]) > 0.5 end
        isMoving = isMoving or item.isMoving or item.isNew or item.isLeaving
        if item.type == "card" then
            _SetLevel(item)
        end
    end
    if hovered and hovered.isLeaving then hovered, lingerSeconds = nil, nil end
    moveSeconds = isMoving and 0 or nil
    _UpdateSelection()
    _UpdateLight()
    for _, item in pairs(items) do
        if item.isNew then item.light = item.targetLight end
        if not item.isMoving and not item.isLeaving then item.place = {unpack(item.to)} end
        item.isNew, item.isUsed = nil, nil
        _ShowPlace(item)
        _ShowAlpha(item)
    end

    if isMoving and not canMove then
        _Move(1)
        _FinishMoving()
    end
    _StartUpdating()
end

---@param anchorKey QuestId? The unit whose lower edge stays where it is in the window. Otherwise the selected one does.
function JourneyChainView.Draw(anchorKey)
    window.canvas:SetScale(1) -- Texts can be wrapped differently in another size
    JourneyChainLine.UpdatePixelSize()
    wipe(unfinishedLeads)
    local oldContainers, oldBottoms = _GetContainers(), {}
    for _, unit in ipairs(shownUnits or {}) do
        local first = items["card:" .. unit.key .. ":1"]
        if first and first.unit == unit then
            oldBottoms[unit.key] = {
                x = (first.to[1] + unit.width / 2) * JourneyChainCamera.zoom + JourneyChainCamera.x,
                y = (first.to[2] + unit.height) * JourneyChainCamera.zoom + JourneyChainCamera.y,
            }
        end
    end

    shownUnits = JourneyChainLayout.Collapse(allUnits, branches, collapsed)
    for _, unit in ipairs(shownUnits) do _UseCards(unit) end
    local layout = JourneyChainLayout.Place(shownUnits, quests, window.view:GetWidth() - 2 * PADDING)
    window.canvas:SetSize(layout.width + 2 * PADDING, layout.height + 2 * PADDING - 8)
    JourneyChainCamera.SetChain(layout.width + 2 * PADDING, layout.height + 2 * PADDING - 8, PADDING)

    local keyByLead, anchor = {}, nil
    for _, unit in ipairs(shownUnits) do
        keyByLead[unit.lead] = unit.key
        for _, item in ipairs(unit.cards) do
            item.to = {unit.x + PADDING - unit.width / 2, unit.y + PADDING + item.offsetY}
        end
        if unit.key == anchorKey then anchor = unit end
    end
    for _, segment in ipairs(layout.segments) do _UseLine(segment, keyByLead) end
    for _, label in ipairs(layout.labels) do _UseLabel(label) end

    anchor = anchor or _GetSelectedUnit()
    local zoom, oldX, oldY = JourneyChainCamera.zoom, JourneyChainCamera.x, JourneyChainCamera.y
    local middle, top = anchor.cards[1].to[1] + anchor.width / 2, anchor.cards[1].to[2]
    local old = oldBottoms[anchor.key] or oldBottoms[oldContainers[anchor.key]]
    if old then
        JourneyChainCamera.MoveTo(old.x - middle * zoom, old.y - (top + anchor.height) * zoom)
    else
        JourneyChainCamera.CenterOn(_GetCenter(anchor))
    end
    _ShowCamera(true)
    _StartMoving((JourneyChainCamera.x - oldX) / zoom, (JourneyChainCamera.y - oldY) / zoom, oldContainers, old ~= nil)
    -- Less is left after collapsing, so it can be larger
    if zoom < JourneyChainCamera.GetSmallestZoom() then JourneyChainView.ZoomToFit() end
end

---Has to be called when a quest changed, since that can change which version of a quest comes first.
local function _ReadChain()
    allUnits, unitByQuest = JourneyChainLayout.GetUnits(graph, quests)
    branches = JourneyChainLayout.GetBranches(allUnits)
end

---Only the size of the cards, without the lines. Large chains don't have to be drawn to know that they don't fit.
---@return boolean
local function _CouldFit()
    local cardHeight = isCompact and JourneyChainCard.LINE_HEIGHT or JourneyChainCard.MIN_HEIGHT
    local area = 0
    for _, unit in ipairs(allUnits) do area = area + JourneyChainLayout.GetWidth(unit) * cardHeight end
    return area < window.view:GetWidth() * window.view:GetHeight()
end

---Shows the whole chain if it fits in the window. Otherwise the branches beside the quest start collapsed.
---@param chain JourneyChainDiagram.Graph
---@param questId QuestId
---@param getStep fun(questId: QuestId): JourneyDetails.Row
function JourneyChainView.Show(chain, questId, getStep)
    if not window then _CreateWindow() end
    window:Show()
    JourneyChainStatus.Reset()
    graph, selectedId, makeStep = chain, questId, getStep
    JourneyChainCamera.Reset()
    wipe(versionNames)
    _ReadChain()
    local function DrawNew(newCollapsed)
        for _, item in pairs(items) do _Release(item) end -- Another chain has nothing to move from
        collapsed, shownUnits = newCollapsed, nil
        JourneyChainView.Draw()
    end

    local others = JourneyChainLayout.GetOthers(allUnits, branches, unitByQuest[selectedId])
    if _CouldFit() or not next(others) then
        DrawNew({})
        local fits = window.canvas:GetWidth() <= window.view:GetWidth() and window.canvas:GetHeight() <= window.view:GetHeight()
        if fits or not next(others) then return end
    end
    DrawNew(others)
end

function JourneyChainView.Hide()
    if window then window:Hide() end
end

---A changed quest can unlock or block others, so everything is drawn again. Several events can come at once, so that waits for the next
---frame.
---@param turnedInQuestId QuestId?
function JourneyChainView.Refresh(turnedInQuestId)
    if not window or not window:IsShown() then return end
    refreshedQuestId = turnedInQuestId or refreshedQuestId
    if isRefreshing then return end
    isRefreshing = true
    C_Timer.After(0, function()
        local questId = refreshedQuestId
        isRefreshing, refreshedQuestId = false, nil
        if not window:IsShown() then return end
        JourneyChainStatus.Reset(questId)
        _ReadChain()
        JourneyChainView.Draw()
    end)
end

return JourneyChainView
