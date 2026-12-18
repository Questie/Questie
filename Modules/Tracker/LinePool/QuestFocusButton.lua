---@class QuestFocusButton
local QuestFocusButton = QuestieLoader:CreateModule("QuestFocusButton")

---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type TrackerMapEligibility
local TrackerMapEligibility = QuestieLoader:ImportModule("TrackerMapEligibility")
---@type TrackerFadeTicker
local TrackerFadeTicker = QuestieLoader:ImportModule("TrackerFadeTicker")
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

local ICON_PATH = "Interface\\AddOns\\Questie\\Icons\\"

QuestFocusButton.TEXTURES = {
    incomplete = ICON_PATH .. "poi_incomplete.png",
    incompleteFocused = ICON_PATH .. "poi_incomplete_focused.png",
    complete = ICON_PATH .. "poi_complete.png",
    completeFocused = ICON_PATH .. "poi_complete_focused.png",
}

---Same size as the quest focus button slot in TrackerLayout.
---@return number
local function _GetButtonSize()
    return Questie.db.profile.trackerFontSizeQuest + 3
end

---The quest this button super tracked itself, so it stays focused while following Blizzard is disabled.
---@type QuestId?
local buttonSuperTrackedQuestId

---Super tracked by Blizzard, but only counts when following is enabled or this button selected it.
---@param questId QuestId
---@return boolean
local function _IsSuperTracked(questId)
    local superTrackedQuestId = QuestieCompat.GetSuperTrackedQuestID()
    if buttonSuperTrackedQuestId and buttonSuperTrackedQuestId ~= superTrackedQuestId then
        -- Something else replaced the selection of this button.
        buttonSuperTrackedQuestId = nil
    end
    if superTrackedQuestId ~= questId then
        return false
    end
    return Questie.db.profile.trackerFollowSuperTracking or buttonSuperTrackedQuestId == questId
end

---Focused in Questie, or super tracked by Blizzard, which also covers quests missing from the Questie database.
---@param questId QuestId
---@return boolean
function QuestFocusButton.IsFocused(questId)
    return Questie.db.char.TrackerFocus == questId or _IsSuperTracked(questId)
end

---Only tracker clicks should navigate. The controller already points at the desired map location.
---@param questId QuestId
---@param expectedQuest Quest?
---@return "questie"|"blizzard"|nil source Newly focused quest's map data, nil when clearing focus.
function QuestFocusButton.ToggleFocus(questId, expectedQuest)
    local source
    if Questie.db.char.TrackerFocus == questId then
        TrackerUtils:UnFocus()
        MapIconVisibility.ToggleQuestNotes(true)
    elseif _IsSuperTracked(questId) then
        buttonSuperTrackedQuestId = nil
        QuestieCompat.ClearSuperTrackedQuest()
    elseif TrackerUtils:FocusQuest(questId, expectedQuest) then
        MapIconVisibility.ToggleQuestNotes(false)
        source = "questie"
    else
        -- Questie can not focus the quest, e.g. it is missing from the database; Blizzard super tracking still can.
        buttonSuperTrackedQuestId = questId
        QuestieCompat.SetSuperTrackedQuestID(questId)
        source = "blizzard"
    end
    QuestieTracker.QueueUpdate()
    return source
end

local function _OnClick(self)
    -- A tracker update can reuse the row. Navigate to the quest that was clicked.
    local questId, quest = self.questId, self.expectedQuest
    local source = QuestFocusButton.ToggleFocus(questId, quest)
    if not WorldMapFrame or not WorldMapFrame:IsShown() then return end
    if source == "questie" then
        TrackerUtils.ShowQuestOnMap(questId, quest)
    elseif source == "blizzard" then
        local uiMapId = QuestieCompat.GetQuestUiMapID(questId)
        if uiMapId then QuestieCompat.OpenWorldMap(uiMapId) end
    end
end

local function _OnEnter()
    TrackerFadeTicker.Unfade()
end

local function _OnLeave()
    TrackerFadeTicker.Fade()
end

---@param index number
---@param parent TrackerLineFrame
---@return Button
function QuestFocusButton.New(index, parent)
    local button = CreateFrame("Button", "linePool.questFocus" .. index, parent)
    button:SetFrameLevel(100)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")

    ---@param quest TrackerQuest
    ---@param isComplete boolean
    function button:SetQuest(quest, isComplete)
        self.questId = quest.Id
        self.expectedQuest = quest.enrichment

        local isFocused = QuestFocusButton.IsFocused(quest.Id)
        local canFocus = QuestieCompat.IsSuperTrackingSupported() or TrackerMapEligibility.GetCapabilities(quest).canFocusQuest
        -- A focused quest keeps its button even when it lost eligibility, so it can still be unfocused.
        if (not Questie.db.profile.trackerShowQuestFocusButtons) or (not (canFocus or isFocused)) then
            self:Hide()
            return
        end

        local size = _GetButtonSize()
        self:SetWidth(size)
        self:SetHeight(size)
        local texture
        if isComplete then
            texture = isFocused and QuestFocusButton.TEXTURES.completeFocused or QuestFocusButton.TEXTURES.complete
        else
            texture = isFocused and QuestFocusButton.TEXTURES.incompleteFocused or QuestFocusButton.TEXTURES.incomplete
        end
        self:SetNormalTexture(texture)
        -- The icon itself added on top brightens it while hovered
        self:SetHighlightTexture(texture, "ADD")
        self:Show()
    end

    button:SetScript("OnClick", _OnClick)
    button:SetScript("OnEnter", _OnEnter)
    button:SetScript("OnLeave", _OnLeave)

    if Questie.db.profile.trackerFadeQuestFocusButtons then
        button:SetAlpha(0)
    end

    button:Hide()

    return button
end
