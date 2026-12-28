-- Shared layout state and helpers for drawing the tracker sections.
-- Imports no other tracker module. QuestieTracker hands in its frames and resize functions on Initialize.
---@class TrackerLayout
local TrackerLayout = QuestieLoader:CreateModule("TrackerLayout")

local SharedMedia = LibStub("LibSharedMedia-3.0")

TrackerLayout.MARGIN_LEFT = 14
TrackerLayout.MARGIN_RIGHT = 30

-- Both the section that selects titles and the line that draws them use these limits and dimensions.
-- Distances are in UI units. The renderer snaps them to screen pixels at the line's effective scale.
---@class TrackerBarAppearance
local BAR_APPEARANCE = {
    dividerPosition = "above",
    expandedDividerPosition = "above",
    barOffset = -27, -- moves the horizontal dots, their divider and minus together
    dotSpacing = 3,
    dotRowGap = 0, -- extra space above the dots and their count
    maxRows = 10,
    firstRowGap = 7.5, -- from the divider to the first visible stroke
    gap = 3,
    offset = 18,
    headerOffset = -7,
    thickness = 2,
    dividerLength = 0.7, -- fraction of the available title width in the compact rows style
    length = 1, -- fraction of each word's measured width
    headerAlpha = 0.8,
    alpha = 0.75,
}

-- Playtest only. AceDB uses the permanent layout as the defaults for each profile.
TrackerLayout.BAR_APPEARANCE = BAR_APPEARANCE

---Shared by all distant quest groups. Read the current profile on each layout so a profile swap takes effect immediately.
---@return TrackerBarAppearance
function TrackerLayout.GetBarAppearance()
    local appearance = Questie.db.profile.trackerRowsProto
    if not appearance then return BAR_APPEARANCE end
    -- Older prototypes could hide the collapse button. Keep other overrides and leave the saved profile untouched.
    if appearance.expandedDividerPosition == "none" then
        return setmetatable({expandedDividerPosition = BAR_APPEARANCE.expandedDividerPosition}, {__index = appearance})
    end
    return appearance
end

---The expanded title and the strokes that represent its words use the same font.
---@return string path, number size, string outline
function TrackerLayout.GetQuestTitleFont()
    local profile = Questie.db.profile
    return SharedMedia:Fetch("font", profile.trackerFontQuest), profile.trackerFontSizeQuest, profile.trackerFontOutline
end

---@class TrackerMargins
---@field left number
---@field right number
---@field quest number Left margin of quest/achievement/recipe titles
---@field objective number Left margin of objective lines
---@field buttonSize number Size of the quest focus, play and expand quest (+/-) buttons
---@field itemButtonSize number
---@field itemButtonLeft number Left edge of the quest item buttons
---@field expandQuestRight number Right edge of the expand quest (+/-) buttons, centered in the quest item button column
---@field playButtonSize number The play button icon has a transparent border, so the button is bigger than the others
---@field playButtonRight number Right edge of the VoiceOver and Spoken play buttons
---@field focusButtonRight number Right edge of the quest focus buttons

-- Gap between the button slots in front of the quest titles and between the last slot and the title
local SLOT_GAP = 2

local baseFrame
local updateWidth, updateHeight
local isFocusSlotShown = function() return false end
local isPlaySlotShown = function() return false end
local itemColumnShown = true
-- Width of the widest line drawn since the last reset
local lineWidth = 0
-- Widest tracker width requested since the last reset, nil before the first request
local requestedWidth

---@param trackerBaseFrame Frame
---@param updateWidthCallback fun(width: number) Resizes the tracker to the given content width
---@param updateHeightCallback fun() Resizes the tracker to its content height
---@param isFocusSlotShownCallback fun(): boolean Whether the quest focus buttons get a slot in front of the quest titles
---@param isPlaySlotShownCallback fun(): boolean Whether the VoiceOver and Spoken play buttons get a slot in front of the quest titles
function TrackerLayout.Initialize(trackerBaseFrame, updateWidthCallback, updateHeightCallback, isFocusSlotShownCallback, isPlaySlotShownCallback)
    baseFrame = trackerBaseFrame
    updateWidth = updateWidthCallback
    updateHeight = updateHeightCallback
    isFocusSlotShown = isFocusSlotShownCallback
    isPlaySlotShown = isPlaySlotShownCallback
end

---Without any visible quest item button, the column in front of the quest titles only fits the expand quest (+/-) buttons.
---@param shown boolean
function TrackerLayout.SetItemColumnShown(shown)
    itemColumnShown = shown
end

---The button slots are laid out from the quest title to the left: [focus] [play] [quest item or +/-] title
---@return TrackerMargins
function TrackerLayout.GetMargins()
    local fontSizeQuest = Questie.db.profile.trackerFontSizeQuest
    local buttonSize = fontSizeQuest + 3
    local itemButtonSize = 12 + fontSizeQuest
    local itemColumn = itemColumnShown and itemButtonSize or buttonSize
    local playButtonSize = buttonSize + 2
    local playSlot = isPlaySlotShown() and (playButtonSize + SLOT_GAP) or 0
    local focusSlot = isFocusSlotShown() and (buttonSize + SLOT_GAP) or 0

    local quest = focusSlot + playSlot + itemColumn + SLOT_GAP
    local itemColumnRight = quest - SLOT_GAP
    local itemButtonLeft = itemColumnRight - itemColumn
    local playButtonRight = itemButtonLeft - SLOT_GAP
    return {
        left = TrackerLayout.MARGIN_LEFT,
        right = TrackerLayout.MARGIN_RIGHT,
        quest = quest,
        objective = quest + fontSizeQuest,
        buttonSize = buttonSize,
        itemButtonSize = itemButtonSize,
        itemButtonLeft = itemButtonLeft,
        expandQuestRight = itemColumnRight - math.floor((itemColumn - buttonSize) / 2),
        playButtonSize = playButtonSize,
        playButtonRight = playButtonRight,
        focusButtonRight = playButtonRight - playSlot,
    }
end

---@return Frame
function TrackerLayout.GetBaseFrame()
    return baseFrame
end

---@return number
function TrackerLayout.GetBaseFrameWidth()
    return baseFrame:GetWidth()
end

-- Lets the next UpdateWidth resize the tracker to any width again, e.g. when it formats the lines of a drawn
-- tracker after its maximum width changed
function TrackerLayout.ResetRequestedWidth()
    requestedWidth = nil
end

function TrackerLayout.ResetLineWidth()
    lineWidth = 0
    TrackerLayout.ResetRequestedWidth()
end

---@return number
function TrackerLayout.GetLineWidth()
    return lineWidth
end

---@param width number
function TrackerLayout.TrackLineWidth(width)
    lineWidth = math.max(lineWidth, width)
end

---@param width number
function TrackerLayout.UpdateWidth(width)
    -- Lines only need the tracker to grow while a layout is drawn; UpdateFormatting sets its final width afterwards.
    -- Resizing it for every narrower line made the game lay out the whole tracker again for each line.
    if requestedWidth and width <= requestedWidth then
        return
    end
    requestedWidth = width
    updateWidth(width)
end

function TrackerLayout.UpdateHeight()
    updateHeight()
end

--- Sizes an objective line and the tracker to its text, wrapping the text when it exceeds the max tracker width.
---@param line TrackerLineFrame
---@param marginLeft number
function TrackerLayout.UpdateLineWidth(line, marginLeft)
    local trackerMaxWidth = GetScreenWidth() * Questie.db.profile.trackerWidthRatio
    local margin = marginLeft + TrackerLayout.MARGIN_RIGHT
    local contentMaxWidth = trackerMaxWidth - margin

    local unboundedWidth = line.label:GetUnboundedStringWidth()
    if (unboundedWidth + margin) < contentMaxWidth then
        -- If the text width is less than the max tracker width, we update the base frame width to fit the text
        TrackerLayout.UpdateWidth(unboundedWidth + margin)
    else
        -- If the text width exceeds the max tracker width, we set the base frame width to the max and allow text to wrap
        TrackerLayout.UpdateWidth(trackerMaxWidth)
    end

    line.label:SetWidth(baseFrame:GetWidth() - margin)
    line:SetWidth(line.label:GetWidth() + marginLeft)

    -- If the line width is less than the minimum Tracker width then don't wrap text
    if unboundedWidth + marginLeft < contentMaxWidth then
        TrackerLayout.TrackLineWidth(unboundedWidth + marginLeft)
    else
        -- We use the fontSize as reliable way to determine the line height. GetStringHeight can be inconsistent.
        -- We add an extra pixel per line to account for WoW's internal line spacing on top of the raw font size.
        local _, fontSize = line.label:GetFont()
        local lineHeight = ((fontSize + 1) * line.label:GetNumLines()) + 1 -- add an extra pixel to make sure it really wraps
        line.label:SetHeight(lineHeight)
        line:SetHeight(line.label:GetHeight() + (Questie.db.profile.trackerQuestPadding + 2))

        TrackerLayout.TrackLineWidth(line.label:GetWrappedWidth() + marginLeft)
    end
end
