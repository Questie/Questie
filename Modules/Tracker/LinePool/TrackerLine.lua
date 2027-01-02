---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class TrackerLine
local TrackerLine = QuestieLoader:CreateModule("TrackerLine")

---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker") -- TODO: Remove this explicit dependency
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type TrackerShortcuts
local TrackerShortcuts = QuestieLoader:ImportModule("TrackerShortcuts")
---@type TrackerBaseFrame
local TrackerBaseFrame = QuestieLoader:ImportModule("TrackerBaseFrame")
---@type TrackerQuestTimers
local TrackerQuestTimers = QuestieLoader:ImportModule("TrackerQuestTimers")
---@type TrackerFadeTicker
local TrackerFadeTicker = QuestieLoader:ImportModule("TrackerFadeTicker")
---@type TrackerBar
local TrackerBar = QuestieLoader:ImportModule("TrackerBar")
---@type TrackerLayout
local TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
---@type TrackerMenu
local TrackerMenu = QuestieLoader:ImportModule("TrackerMenu")
---@type VoiceOverPlayButton
local VoiceOverPlayButton = QuestieLoader:ImportModule("VoiceOverPlayButton")
---@type SpokenPlayButton
local SpokenPlayButton = QuestieLoader:ImportModule("SpokenPlayButton")
---@type AchievementCriteriaCheckmark
local AchievementCriteriaCheckmark = QuestieLoader:ImportModule("AchievementCriteriaCheckmark")
---@type ExpandQuestButton
local ExpandQuestButton = QuestieLoader:ImportModule("ExpandQuestButton")
---@type QuestFocusButton
local QuestFocusButton = QuestieLoader:ImportModule("QuestFocusButton")
---@type ExpandZoneButton
local ExpandZoneButton = QuestieLoader:ImportModule("ExpandZoneButton")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")
---@type TrackerQuestTooltip
local TrackerQuestTooltip = QuestieLoader:ImportModule("TrackerQuestTooltip")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type AchievementTracking
local AchievementTracking = QuestieLoader:ImportModule("AchievementTracking")
---@type TrackerRecipes
local TrackerRecipes = QuestieLoader:ImportModule("TrackerRecipes")
---@type MapPreview
local MapPreview = QuestieLoader:ImportModule("MapPreview")
---@type QuestieMenuBuilder
local QuestieMenuBuilder = QuestieLoader:ImportModule("QuestieMenuBuilder")
---@type TrackerQuestLogButton
local TrackerQuestLogButton = QuestieLoader:ImportModule("TrackerQuestLogButton")
---@type DistantQuestSummary
local DistantQuestSummary = QuestieLoader:ImportModule("DistantQuestSummary")

local LSM30 = LibStub("LibSharedMedia-3.0")

local _SetMode, _OnClickQuest, _OnClickAchieve, _OnClickRecipe, _OnClickBar

---@type fun(questId: QuestId)
local openChainDiagram

---@param onOpenChainDiagram fun(questId: QuestId)
function TrackerLine.Initialize(onOpenChainDiagram)
    openChainDiagram = onOpenChainDiagram
end

local lineMarginLeft = 10

-- Hovering a quest objective previews it on the maps: its icons grow, its quest goes in the spotlight,
-- its routes highlight and, in blob mode, its areas show. Hovering a quest's title previews every
-- objective. The preview ends as the cursor leaves or the line hides. A tracker redraw can reassign the
-- pooled line under a still cursor, or move another line under a cursor resting on the quest log
-- button, without OnEnter or OnLeave; TrackerLinePool then starts and ends previews through
-- StartPreview and EndPreview. Achievement and scenario lines carry no quest objective.
---@param line TrackerLineFrame
local function _EndPreview(line)
    local preview = line.mapPreview
    if not preview then return end
    line.mapPreview = nil
    MapPreview.End(preview)
end

---@param line TrackerLineFrame
local function _StartPreview(line)
    -- An OnLeave that never came, such as for a line hidden under the cursor, ends with this OnEnter.
    _EndPreview(line)
    local quest, objective = line.Quest, line.Objective
    if line.mode == "objective" and quest and objective and objective.questId == quest.Id then
        line.mapPreview = MapPreview.Start(quest.Id, objective.NativeIndex or objective.Index)
    elseif line.mode == "quest" and quest then
        line.mapPreview = MapPreview.Start(quest.Id)
    elseif line.mode == "objective" and quest and objective == nil and line.onClickMode == "quest" then
        -- A quest's line without an objective, such as its "Quest Complete!" or its timer, previews the whole
        -- quest, which grows its turn-in once it is complete. Achievement lines carry their achievement as Quest.
        line.mapPreview = MapPreview.Start(quest.Id)
    end
end

---Previews on the maps what the line shows now, ending the preview it held.
---@param line TrackerLineFrame
function TrackerLine.StartPreview(line)
    _StartPreview(line)
end

---Ends the line's preview, if it holds one.
---@param line TrackerLineFrame
function TrackerLine.EndPreview(line)
    _EndPreview(line)
end

---@param index number
---@param parent ScrollFrame
---@param previousLine TrackerLineFrame?
---@param OnEnter function @Callback function for OnEnter
---@param OnLeave function @Callback function for OnLeave
---@param OnQuestAdded function @Callback function for SetQuest
---@param OnScenarioCriteriaAdded function @Callback function for SetScenarioCriteria
---@return TrackerLineFrame
function TrackerLine.New(index, parent, previousLine, OnEnter, OnLeave, OnQuestAdded, OnScenarioCriteriaAdded)
    local timeElapsed = 0
    ---@class TrackerLineFrame : Button
    ---@field bar TrackerBarParts? Retained for reuse even when the line returns to a text mode.
    ---@field barGroupName string? Only set for a currently displayed summary.
    ---@field mapPreview MapPreviewHandle? The preview its hover started, which its OnLeave ends.
    local line = CreateFrame("Button", "linePool" .. index, parent)
    line:SetWidth(1)
    line:SetHeight(1)
    line.label = line:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    line.label:SetJustifyH("LEFT")
    line.label:SetJustifyV("TOP")
    line.label:SetPoint("TOPLEFT", line)
    line.label:Hide()

    if previousLine then
        line:SetPoint("TOPLEFT", previousLine, "BOTTOMLEFT", 0, 0)
    else
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", lineMarginLeft, 0)
    end

    line.SetMode = _SetMode

    function line:SetZone(zoneId)
        if type(zoneId) == "string" then
            self.expandZone.zoneId = zoneId
        elseif type(zoneId) == "number" then
            self.ZoneId = ZoneDB.GetZoneName(zoneId)
            self.expandZone.zoneId = zoneId
        end
    end

    function line:SetQuest(quest)
        self.Quest = quest
        self.Recipe = nil
        self.expandQuest.questId = quest.Id

        OnQuestAdded(quest.Id, self)

        -- Set Timed Quest Flag
        if quest.trackTimedQuest then
            self.trackTimedQuest = quest.trackTimedQuest
        end
    end

    function line:SetObjective(objective)
        self.Objective = objective
    end

    ---@param recipe TrackerRecipe
    function line:SetRecipe(recipe)
        self.Recipe = recipe
        self.Quest = nil
        self.Objective = nil
    end

    function line:SetScenarioCriteria(objective)
        self.Objective = objective
        OnScenarioCriteriaAdded(objective.Id, self)
    end

    function line:OnUpdate(elapsed)
        if Expansions.Current >= Expansions.Wotlk then
            timeElapsed = timeElapsed + elapsed

            if timeElapsed > 1 and self.trackTimedQuest and self.label.activeTimer then
                local _, timeRemaining = TrackerQuestTimers:GetRemainingTimeByQuestId(self.Quest.Id)

                if timeRemaining ~= nil then
                    if timeRemaining > 1 then
                        TrackerQuestTimers:UpdateTimerFrame()
                    end

                    if timeRemaining == 1 then
                        TrackerQuestTimers:UpdateTimerFrame()
                    end

                    timeElapsed = 0
                else
                    self.label:SetText("")
                    timeElapsed = 0
                    return
                end
            end
        else
            return
        end
    end

    line:EnableMouse(true)
    line:RegisterForDrag("LeftButton")
    line:RegisterForClicks("RightButtonUp", "LeftButtonUp")

    function line:SetOnClick(onClickMode)
        self.onClickMode = onClickMode
        if onClickMode == "quest" then
            self:SetScript("OnClick", _OnClickQuest)
        elseif onClickMode == "achieve" then
            self:SetScript("OnClick", _OnClickAchieve)
        elseif onClickMode == "recipe" then
            self:SetScript("OnClick", _OnClickRecipe)
        elseif onClickMode == "bar" then
            self:SetScript("OnClick", _OnClickBar)
        end
    end

    line:SetScript("OnDragStart", TrackerBaseFrame.OnDragStart)
    line:SetScript("OnDragStop", TrackerBaseFrame.OnDragStop)

    line:SetScript("OnEnter", function(self)
        OnEnter(self)
        TrackerFadeTicker.Unfade()
        TrackerQuestTooltip.Show(self)
        _StartPreview(self)
        TrackerQuestLogButton.Attach(self)
        if self.mode == "bar" then
            TrackerBar.SetHovered(self, true)
        end
    end)

    line:SetScript("OnLeave", function(self)
        if TrackerQuestLogButton.IsHovering(self) then
            return
        end
        OnLeave(self)
        TrackerFadeTicker.Fade()
        TrackerQuestTooltip.Hide(self)
        if self.mode == "bar" then
            TrackerBar.SetHovered(self, false)
        end
        _EndPreview(self)
    end)
    -- A line hidden under the cursor gets no OnLeave: its party tooltip would stay, and its preview would dim the map on.
    line:SetScript("OnHide", function(self)
        TrackerQuestTooltip.Hide(self)
        _EndPreview(self)
    end)

    line.criteriaMark = AchievementCriteriaCheckmark.New(index, line)
    line.expandZone = ExpandZoneButton.New(index, line, OnEnter, OnLeave)
    if TrackerUtils:IsSpokenLoaded() then
        line.playButton = SpokenPlayButton.New(index, line)
    else
        line.playButton = VoiceOverPlayButton.New(index, line)
    end
    line.expandQuest = ExpandQuestButton.New(index, line)
    line.questFocus = QuestFocusButton.New(index, line)

    -- Hovering a button in front of the title highlights the quest like hovering the line itself
    for _, button in ipairs({line.questFocus, line.playButton, line.expandQuest}) do
        button:HookScript("OnEnter", function()
            OnEnter(line)
        end)
        button:HookScript("OnLeave", function()
            OnLeave(line)
        end)
    end

    return line
end


---@param mode string
_SetMode = function(self, mode)
    if mode ~= self.mode then
        self.mode = mode
        if mode == "zone" then
            local trackerFontSizeZone = Questie.db.profile.trackerFontSizeZone
            self.label:SetFont(LSM30:Fetch("font", Questie.db.profile.trackerFontZone), trackerFontSizeZone, Questie.db.profile.trackerFontOutline)
            self.label:SetHeight(trackerFontSizeZone)
        elseif mode == "quest" or mode == "achieve" then
            local font, size, outline = TrackerLayout.GetQuestTitleFont()
            self.label:SetFont(font, size, outline)
            self.label:SetHeight(size)
        elseif mode == "objective" or mode == "bar" then
            local trackerFontSizeObjective = Questie.db.profile.trackerFontSizeObjective
            self.label:SetFont(LSM30:Fetch("font", Questie.db.profile.trackerFontObjective), trackerFontSizeObjective, Questie.db.profile.trackerFontOutline)
            self.label:SetHeight(trackerFontSizeObjective)
        end
    end
end


---@param button string
_OnClickQuest = function(self, button)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[TrackerLine:_OnClickQuest]")
    if (not self.Quest) then
        return
    end

    if QuestieMenuBuilder.IsOpen() then
        QuestieMenuBuilder.Close()
    end

    if TrackerShortcuts.IsLinkClick(button) then
        ChatEdit_InsertLink(TrackerData.GetQuestLink(self.Quest))
    -- Without TomTom its shortcut is hidden in the options and does nothing, so it must not take the click from another shortcut.
    elseif TrackerUtils.IsTomTomAvailable() and TrackerShortcuts.Matches("trackerbindSetTomTom", button) then
        TrackerUtils.SetQuestTomTomTarget(self.Quest.Id, self.Quest.enrichment)
    elseif TrackerShortcuts.Matches("trackerbindShareQuest", button) then
        if TrackerUtils.CanShareQuest(self.Quest.Id) then
            TrackerUtils.ShareQuest(self.Quest.Id)
        end
    elseif TrackerShortcuts.Matches("trackerbindUntrack", button) then
        QuestieTracker:UntrackQuestId(self.Quest.Id)
        local questLogFrame = QuestLogExFrame or ClassicQuestLog or QuestLogFrame
        if questLogFrame and questLogFrame:IsShown() then
            QuestieCompat.QuestLog_Update()
        end
    elseif TrackerShortcuts.Matches("trackerbindOpenQuestLog", button) then
        TrackerUtils:ShowQuestLog(self.Quest)
    elseif TrackerShortcuts.Matches("trackerbindShowChainDiagram", button) then
        TrackerQuestTooltip.Hide(self)
        openChainDiagram(self.Quest.Id)
    elseif button == "RightButton" then
        local menu = TrackerMenu:GetMenuForQuest(self.Quest)
        QuestieMenuBuilder.Show(menu)
    end
end

---@param button string
_OnClickAchieve = function(self, button)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[TrackerLine:_OnClickAchieve]")
    if (not self.Quest) then
        return
    end

    if QuestieMenuBuilder.IsOpen() then
        QuestieMenuBuilder.Close()
    end

    if TrackerShortcuts.IsLinkClick(button) then
        ChatEdit_InsertLink(GetAchievementLink(self.Quest.Id))
    elseif TrackerShortcuts.Matches("trackerbindUntrack", button) then
        if AchievementTracking.IsTracked(self.Quest.Id) then
            AchievementTracking.Untrack(self.Quest.Id)

            if (not AchievementFrame) then
                AchievementFrame_LoadUI()
            end

            QuestieCompat.AchievementFrameAchievements_ForceUpdate()

            QuestieTracker.QueueUpdate()
        else
            -- Assume this is an Objective of an Achievement
            UIErrorsFrame:AddMessage(format(l10n("You can't untrack an objective of an achievement.")), 1.0, 0.1, 0.1, 1.0)
        end
    elseif TrackerShortcuts.Matches("trackerbindOpenQuestLog", button) then
        if (not AchievementFrame) then
            AchievementFrame_LoadUI()
        end

        if (not AchievementFrame:IsShown()) then
            QuestieCompat.AchievementFrame_ToggleAchievementFrame()
            QuestieCompat.AchievementFrame_SelectAchievement(self.Quest.Id)
        else
            if (AchievementFrameAchievements.selection ~= self.Quest.Id) then
                QuestieCompat.AchievementFrame_SelectAchievement(self.Quest.Id)
            end
        end
    elseif button == "RightButton" then
        local menu = TrackerMenu:GetMenuForAchievement(self.Quest)
        QuestieMenuBuilder.Show(menu)
    end
end

---@param button string
_OnClickRecipe = function(self, button)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[TrackerLine:_OnClickRecipe]")
    if (not self.Recipe) then
        return
    end

    if QuestieMenuBuilder.IsOpen() then
        QuestieMenuBuilder.Close()
    end

    if TrackerShortcuts.IsLinkClick(button) then
        ChatEdit_InsertLink(TrackerRecipes.GetLink(self.Recipe.Id))
    elseif TrackerShortcuts.Matches("trackerbindUntrack", button) then
        TrackerRecipes.Untrack(self.Recipe.Id)
    elseif TrackerShortcuts.Matches("trackerbindOpenQuestLog", button) then
        TrackerRecipes.OpenRecipe(self.Recipe.Id)
    end
end

---Shows or hides the quests behind the bar of a group.
---@param button string
_OnClickBar = function(self, button)
    -- A header keeps the click handler of the line it reuses, so a former bar line must not toggle anything.
    if self.mode ~= "bar" or button ~= "LeftButton" then
        return
    end

    if QuestieMenuBuilder.IsOpen() then
        QuestieMenuBuilder.Close()
    end

    DistantQuestSummary.Toggle(self.barGroupName)
    QuestieTracker.QueueUpdate()
end
