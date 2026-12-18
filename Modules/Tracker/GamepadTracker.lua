---@class GamepadTracker
local GamepadTracker = QuestieLoader:CreateModule("GamepadTracker")

---@type GamepadTrackerView
local View = QuestieLoader:ImportModule("GamepadTrackerView")
---@type TrackerLinePool
local TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
---@type TrackerQuestFrame
local TrackerQuestFrame = QuestieLoader:ImportModule("TrackerQuestFrame")
---@type TrackerFadeTicker
local TrackerFadeTicker = QuestieLoader:ImportModule("TrackerFadeTicker")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")
---@type QuestSection
local QuestSection = QuestieLoader:ImportModule("QuestSection")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type QuestFocus
local QuestFocus = QuestieLoader:ImportModule("QuestFocus")
---@type QuestMapHover
local QuestMapHover = QuestieLoader:ImportModule("QuestMapHover")
---@type TrackerMenu
local TrackerMenu = QuestieLoader:ImportModule("TrackerMenu")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type TrackerMapEligibility
local TrackerMapEligibility = QuestieLoader:ImportModule("TrackerMapEligibility")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type QuestiePopup
local Popup = QuestieLoader:ImportModule("QuestiePopup")
---@type QuestieMenuBuilder
local QuestieMenuBuilder = QuestieLoader:ImportModule("QuestieMenuBuilder")
---@type QuestieOptionsEngine
local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
---@type QuestieJourney
local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@class GamepadTrackerRow
---@field quest TrackerQuest
---@field line TrackerLineFrame
---@field top number Distance from the top of the scroll child.
---@field objective table?
---@field nativeIndex integer?
---@field objectives GamepadTrackerRow[]? Only title rows have children.

local driver, input
local opening, waitingForLayout
local revision
---@type GamepadTrackerRow[]
local titles = {}
local index, objectiveIndex = 1, 0
local menu, actionIndex

local function _CanNavigate()
    return Questie.started and QuestieTracker.started and Questie.db.profile.trackerEnabled and not InCombatLockdown()
        and InputUtil.IsGamepadUIEnabled() and not GamepadMode.FrameControlsManager.isUIFocused
        and GamepadSharedUtility.InputBindingManager:IsOnlyCoreBindingSetActive()
        and not WorldMapFrame:IsShown() and not GetCurrentKeyBoardFocus() and not Popup.GetTopDialog()
        and not QuestieMenuBuilder.IsOpen() and not QuestieOptionsEngine:IsShown() and not QuestieJourney:IsShown()
end

local function _Close()
    driver:UnregisterAllEvents()
    input:Hide()
    driver:Hide()
    opening, waitingForLayout, revision = nil, nil, nil
    menu, actionIndex = nil, nil
    View.Hide()
    QuestMapHover.ClearQuest(QuestMapHover.SOURCE_GAMEPAD)
    if #titles > 0 then TrackerFadeTicker.Fade() end
    titles, index, objectiveIndex = {}, 1, 0
    if QuestSection.showAll then
        QuestSection.showAll = false
        QuestieTracker.QueueUpdate()
    end
end

---@return GamepadTrackerRow?
local function _Selected()
    local title = titles[index]
    return title and (title.objectives[objectiveIndex] or title)
end

-- Read the actual layout, including its sort, wrapping and filters. A redraw can give the same
-- frame to another quest and reuse its objective table at a different native index.
local function _ReadRows()
    local previous = _Selected()
    revision = TrackerLinePool.layoutRevision
    titles = {}
    local top, title = 0, nil
    local nextIndex, nextObjective
    for i = 1, TrackerLinePool.GetHighestIndex() do
        local line = TrackerLinePool.GetLine(i)
        local quest = line.Quest
        if line.onClickMode == "quest" and quest and line:IsShown() and TrackerData.GetQuest(quest.Id) == quest then
            if line.mode == "quest" then
                title = {line = line, quest = quest, top = top, objectives = {}}
                titles[#titles + 1] = title
                if previous and previous.quest.Id == quest.Id then nextIndex = #titles end
            elseif line.mode == "objective" and title and title.quest == quest then
                local objective = line.Objective
                if objective and objective.NativeIndex and not objective.Completed then
                    local rows = title.objectives
                    rows[#rows + 1] = {line = line, quest = quest, top = top, objective = objective, nativeIndex = objective.NativeIndex}
                    if nextIndex == #titles and previous.nativeIndex == objective.NativeIndex then nextObjective = #rows end
                end
            end
        end
        top = top + line:GetHeight()
    end
    index = nextIndex or math.min(index, #titles)
    objectiveIndex = nextObjective or 0
    menu, actionIndex = nil, nil
end

-- Forever's QuestMapQuestOptions_TrackQuest caps native watches at MAX_QUEST_WATCHES.
-- Questie can already track more. Restore those rows without evicting a native watch.
---@param questId QuestId
local function _Track(questId)
    if C_QuestLog.GetNumQuestWatches() >= Constants.QuestWatchConsts.MAX_QUEST_WATCHES then
        QuestieTracker:AQW_Insert(C_QuestLog.GetLogIndexForQuestID(questId), QUEST_WATCH_NO_EXPIRE)
    else
        -- QuestieTracker's native watch hook handles the add.
        C_QuestLog.AddQuestWatch(questId)
    end
end

-- Use the same validated actions as the mouse menu. Quest log and chat controls belong to
-- Blizzard's controller UI. The tracker's own focus button works without opening either.
---@param row GamepadTrackerRow
local function _Actions(row)
    local quest = row.quest
    local caps = TrackerMapEligibility.GetCapabilities(quest)
    local original = caps.quest
    local objective = row.objective and row.objective.enrichment
    local actions = {}
    if objective and caps.objectives[objective] then
        TrackerMenu.addShowObjectivesOnMapOption(actions, original, objective)
        if TrackerUtils.IsTomTomAvailable() then TrackerMenu.addTomTomOptionForObjective(actions, original, objective) end
        if caps.focusObjectives[objective.Index] == objective then
            TrackerMenu.addShowHideObjectivesOption(actions, original, objective)
        end
    elseif not row.objective then
        if caps.canShowFinisher then
            TrackerMenu.addShowFinisherOnMapOption(actions, original)
        elseif next(caps.objectives) then
            TrackerMenu.addShowQuestObjectivesOnMapOption(actions, original)
        end
        if caps.canNavigateQuest and TrackerUtils.IsTomTomAvailable() then TrackerMenu.addTomTomOptionForQuest(actions, quest) end
        if caps.canFocusQuest or (original and original.HideIcons) then TrackerMenu.addShowHideQuestsOption(actions, original) end
    end
    TrackerMenu.minMaxQuestOption(actions, quest)
    if QuestieTracker.IsTrackedByQuestie(quest.Id) then
        TrackerMenu.addUntrackOption(actions, quest)
    else
        actions[#actions + 1] = {text = TRACK_QUEST, func = function() _Track(quest.Id) end}
    end
    if TrackerUtils.CanShareQuest(quest.Id) then TrackerMenu.addShareQuestOption(actions, quest) end
    return actions
end

local function _Draw()
    local row = _Selected()
    local objective = row.objective and row.objective.enrichment
    QuestMapHover.HighlightQuest(row.quest.Id, QuestMapHover.SOURCE_GAMEPAD, objective)
    View.Show(TrackerQuestFrame.questFrame.ScrollFrame, {
        row = row, index = index, count = #titles, showAll = QuestSection.showAll,
        primary = QuestFocus.IsFocused(row.quest.Id) and l10n("Unfocus") or l10n("Focus Quest"),
        hasObjectives = #titles[index].objectives > 0, menu = menu, actionIndex = actionIndex,
    })
end

local function _ChangeFilter()
    QuestSection.showAll = not QuestSection.showAll
    -- Update can be throttled. Keep actions off the old rows until the new layout arrives.
    waitingForLayout = GetTime() + 1
    revision = TrackerLinePool.layoutRevision
    QuestieTracker:Update()
end

local function _ShowSelection()
    if #titles == 0 or not TrackerQuestFrame.questFrame:IsVisible() then return _Close() end
    TrackerFadeTicker.Unfade()
    _Draw()
    input:Show()
end

local function _Refresh()
    _ReadRows()
    _ShowSelection()
end

local function _Page(direction)
    local target = titles[index].top + direction * TrackerQuestFrame.questFrame.ScrollFrame:GetHeight()
    while titles[index + direction] and (titles[index].top - target) * direction < 0 do
        index = index + direction
    end
    objectiveIndex = 0
end

---@param button string
local function _OnButton(_, button)
    if not _CanNavigate() or not TrackerQuestFrame.questFrame:IsVisible() then
        _Close()
        return true
    end
    if button == "PAD2" and not menu then
        _Close()
        return false
    end
    if waitingForLayout then return false end

    local row = _Selected()
    if revision ~= TrackerLinePool.layoutRevision or row.line.Quest ~= row.quest or not TrackerData.ContainsQuest(row.quest.Id)
        or (row.objective and (row.line.Objective ~= row.objective or row.objective.NativeIndex ~= row.nativeIndex)) then
        _Refresh()
        return false
    end

    if menu then
        if button == "PAD2" or button == "PAD3" then
            menu, actionIndex = nil, nil
        elseif button == "PADDUP" then
            actionIndex = math.max(1, actionIndex - 1)
        elseif button == "PADDDOWN" then
            actionIndex = math.min(#menu, actionIndex + 1)
        elseif button == "PAD1" then
            local action = menu[actionIndex]
            menu, actionIndex = nil, nil
            action.func()
            if not _CanNavigate() then _Close() return false end
        end
    elseif button == "PADDUP" or button == "PADDDOWN" then
        index = math.max(1, math.min(#titles, index + (button == "PADDUP" and -1 or 1)))
        objectiveIndex = 0
    elseif button == "PADDLEFT" or button == "PADDRIGHT" then
        local count = #titles[index].objectives
        objectiveIndex = (objectiveIndex + (button == "PADDLEFT" and -1 or 1)) % (count + 1)
    elseif button == "PADLSHOULDER" or button == "PADRSHOULDER" then
        _Page(button == "PADLSHOULDER" and -1 or 1)
    elseif button == "PAD1" then
        QuestFocus.ToggleFocus(row.quest.Id, row.quest.enrichment)
    elseif button == "PAD3" then
        menu, actionIndex = _Actions(row), 1
    elseif button == "PAD4" then
        _ChangeFilter()
        return false
    else
        _Close()
        return true
    end
    _Draw()
    return false
end

-- Let the opening chord finish on Blizzard's action bar. Capturing the releases can leave
-- a shoulder modifier pressed or turn the opening D-pad press into a navigation step.
local function _OnUpdate()
    if not _CanNavigate() then return _Close() end
    if opening then
        if GetTime() > opening then return _Close() end
        local state = C_GamePad.GetDeviceMappedState()
        if not state then return _Close() end
        for _, down in ipairs(state.buttons) do
            if down then return end
        end
        opening = nil
        if not Questie.db.char.isTrackerExpanded then QuestieTracker:Expand() end
        _ReadRows()
        if #titles == 0 and next(TrackerData.GetQuests()) then
            index = 1
            _ChangeFilter()
            return
        end
        return _ShowSelection()
    end

    if waitingForLayout then
        if GetTime() > waitingForLayout then return _Close() end
        if revision == TrackerLinePool.layoutRevision then return end
        waitingForLayout = nil
    end
    if not TrackerQuestFrame.questFrame:IsVisible() then return _Close() end
    if revision ~= TrackerLinePool.layoutRevision then _Refresh() end
end

local function _Open(_, _, down)
    if not down or not _CanNavigate() or ObjectiveTrackerFrame:IsShown() then return end
    if not driver then
        driver = CreateFrame("Frame", nil, UIParent)
        driver:SetScript("OnEvent", _Close)
        driver:SetScript("OnUpdate", _OnUpdate)
        input = CreateFrame("Frame", nil, driver)
        input:Hide()
        input:SetScript("OnGamePadButtonDown", _OnButton)
        input:EnableGamePadButton(true)
    end
    opening = GetTime() + 3
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("GAME_PAD_DISCONNECTED")
    driver:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    driver:RegisterEvent("GLOBAL_MOUSE_DOWN")
    driver:RegisterEvent("PLAYER_LEAVING_WORLD")
    driver:Show()
end

function GamepadTracker.Initialize()
    -- Forever 1.60.1 ShortcutsActionBar:SetUpDpadTop only enters Blizzard's tracker when it is
    -- shown. Questie hides it. Observe that same action after Blizzard handles the HUD modifier
    -- (LB + RB by default), without replacing its binding. Era, TBC, Titan, Cata and Mists lack this bar.
    EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadActionBars", function()
        QuestieCombatQueue:Queue(function()
            GamepadMainActionBarFrame.PageUnit.ShortcutsActionBar.dpadTopButton:HookScript("PostClick", _Open)
        end)
    end)
end
