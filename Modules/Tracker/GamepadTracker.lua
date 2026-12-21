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
---@type GamepadTrackerSelection
local Selection = QuestieLoader:ImportModule("GamepadTrackerSelection")
---@type GamepadTrackerActions
local Actions = QuestieLoader:ImportModule("GamepadTrackerActions")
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

---@type Frame? Owns the session and listens for interruptions even while the opening chord is held.
local driver
---@type Frame? Only shown while a selection can take button presses.
local input
---@type number? GetTime deadline for releasing the opening chord before abandoning activation.
local releaseDeadline
---@type number? GetTime deadline for a queued filter change to produce a new layout.
local layoutDeadline
---@type integer? Line pool revision used for the last selection.
local revision
---@type GamepadTrackerMenu?
local menu

local function _CanNavigate()
    return Questie.started and QuestieTracker.started and Questie.db.profile.trackerEnabled and not InCombatLockdown()
        and InputUtil.IsGamepadUIEnabled() and not GamepadMode.FrameControlsManager.isUIFocused
        and GamepadSharedUtility.InputBindingManager:IsOnlyCoreBindingSetActive()
        and not WorldMapFrame:IsShown() and not GetCurrentKeyBoardFocus() and not Popup.GetTopDialog()
        and not QuestieMenuBuilder.IsOpen() and not QuestieOptionsEngine:IsShown() and not QuestieJourney:IsShown()
end

local function _Close()
    driver:UnregisterAllEvents()
    if input:IsShown() then TrackerFadeTicker.Fade() end
    input:Hide()
    driver:Hide()
    releaseDeadline, layoutDeadline, revision, menu = nil, nil, nil, nil
    View.Hide()
    QuestMapHover.ClearQuest(QuestMapHover.SOURCE_GAMEPAD)
    Selection.Reset()
    QuestSection.SetShowAll(false)
end

local function _Draw()
    local row, index, count, hasObjectives = Selection.Current()
    local objective = row.objective and row.objective.enrichment
    QuestMapHover.HighlightQuest(row.quest.Id, QuestMapHover.SOURCE_GAMEPAD, objective)
    View.Show(TrackerQuestFrame.questFrame.ScrollFrame, {
        row = row, index = index, count = count, showAll = QuestSection.IsShowingAll(),
        primary = QuestFocus.IsFocused(row.quest.Id) and l10n("Unfocus") or l10n("Focus Quest"),
        hasObjectives = hasObjectives, menu = menu and menu.entries, actionIndex = menu and menu.index,
    })
end

local function _ChangeFilter()
    -- A queued update can be throttled or hide the tracker entirely. Block actions on the old
    -- rows until the pool resets, and give control back if no layout arrives within a second.
    layoutDeadline = GetTime() + 1
    revision = TrackerLinePool.layoutRevision
    QuestSection.SetShowAll(not QuestSection.IsShowingAll())
end

local function _Refresh()
    local opening = releaseDeadline ~= nil
    releaseDeadline, layoutDeadline = nil, nil
    revision = TrackerLinePool.layoutRevision
    Selection.Refresh()
    local row = Selection.Current()
    if opening and not row and next(TrackerData.GetQuests()) then
        return _ChangeFilter()
    end
    -- A quest can leave the native log before its cached row is removed.
    if not row or not TrackerQuestFrame.questFrame:IsVisible() or not Selection.IsCurrent(row) then return _Close() end

    -- A passive redraw must never turn a pending menu confirmation into a focus press.
    if menu then
        menu = Actions.Build(row, menu)
        if not menu then return _Close() end
    end
    TrackerFadeTicker.Unfade()
    _Draw()
    input:Show()
end

---@param button string
---@param row GamepadTrackerRow
local function _MenuButton(button, row)
    if button == "PADDUP" then
        menu.index = math.max(1, menu.index - 1)
    elseif button == "PADDDOWN" then
        menu.index = math.min(#menu.entries, menu.index + 1)
    elseif button == "PAD1" then
        local current = Actions.Build(row, menu)
        if not current then return _Close() end
        menu = nil
        current.entries[current.index].func()
        if not _CanNavigate() or not TrackerQuestFrame.questFrame:IsVisible() then return _Close() end
        if revision ~= TrackerLinePool.layoutRevision then return _Refresh() end
    end
    _Draw()
end

---Consume navigation only while Questie owns the selection. Drop a press that raced a redraw.
---@param _ Frame
---@param button string
---@return boolean propagate
local function _OnButton(_, button)
    if not _CanNavigate() or not TrackerQuestFrame.questFrame:IsVisible() then
        _Close()
        return true
    end
    -- Back is safe across redraws. Handle it before discarding presses for stale rows,
    -- otherwise a pending confirmation stays armed after the player cancels it.
    if menu and (button == "PAD2" or button == "PAD3") then
        menu = nil
        _Refresh()
        return false
    elseif button == "PAD2" then
        _Close()
        return false
    end
    if layoutDeadline then return false end
    if revision ~= TrackerLinePool.layoutRevision then
        _Refresh()
        return false
    end

    local row = Selection.Current()
    if not Selection.IsCurrent(row) then
        _Close()
        return false
    end
    if menu then
        _MenuButton(button, row)
        return false
    end

    if button == "PADDUP" or button == "PADDDOWN" then
        Selection.MoveQuest(button == "PADDUP" and -1 or 1)
    elseif button == "PADDLEFT" or button == "PADDRIGHT" then
        Selection.MoveObjective(button == "PADDLEFT" and -1 or 1)
    elseif button == "PADLSHOULDER" or button == "PADRSHOULDER" then
        Selection.Page(button == "PADLSHOULDER" and -1 or 1, TrackerQuestFrame.questFrame.ScrollFrame:GetHeight())
    elseif button == "PAD1" then
        QuestFocus.ToggleFocus(row.quest.Id, row.quest.enrichment)
    elseif button == "PAD3" then
        menu = Actions.Build(row)
    elseif button == "PAD4" then
        _ChangeFilter()
        return false
    else
        _Close()
        return true
    end

    -- An incremental quest update can complete the destination objective without
    -- changing the layout revision. Rebuild before highlighting a stale row.
    local destination = Selection.Current()
    if destination ~= row and not Selection.IsCurrent(destination) then
        _Refresh()
    else
        _Draw()
    end
    return false
end

local function _OnUpdate()
    if not _CanNavigate() then return _Close() end
    if releaseDeadline then
        -- Let Blizzard finish the opening chord. Capturing the releases can leave a shoulder
        -- pressed or turn the opening D-pad press into a navigation step.
        if GetTime() > releaseDeadline then return _Close() end
        local state = C_GamePad.GetDeviceMappedState()
        if not state then return _Close() end
        for _, down in ipairs(state.buttons) do
            if down then return end
        end
        if not Questie.db.char.isTrackerExpanded then QuestieTracker:Expand() end
        return _Refresh()
    end

    if layoutDeadline then
        if GetTime() > layoutDeadline then return _Close() end
        if revision == TrackerLinePool.layoutRevision then return end
    end
    if not TrackerQuestFrame.questFrame:IsVisible() then return _Close() end
    if revision ~= TrackerLinePool.layoutRevision then _Refresh() end
end

---@param _button Button
---@param _mouseButton string
---@param down boolean
local function _Open(_button, _mouseButton, down)
    if not down or not _CanNavigate() or ObjectiveTrackerFrame:IsShown() then return end
    if driver and driver:IsShown() then return end
    if not driver then
        driver = CreateFrame("Frame", nil, UIParent)
        driver:SetScript("OnEvent", _Close)
        driver:SetScript("OnUpdate", _OnUpdate)
        input = CreateFrame("Frame", nil, driver)
        input:Hide()
        input:SetScript("OnGamePadButtonDown", _OnButton)
        input:EnableGamePadButton(true)
    end
    -- A stuck button must not activate navigation much later on an unrelated release.
    releaseDeadline = GetTime() + 3
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("GAME_PAD_DISCONNECTED")
    driver:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    driver:RegisterEvent("GLOBAL_MOUSE_DOWN")
    driver:RegisterEvent("PLAYER_LEAVING_WORLD")
    driver:Show()
end

---Install the session hook after the tracker starts and Blizzard loads its shortcut bar.
---PostClick runs for every press and release. Only a press can start a navigation session.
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
