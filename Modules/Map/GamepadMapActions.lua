---@class GamepadMapActions
local GamepadMapActions = QuestieLoader:CreateModule("GamepadMapActions")

---@type GamepadButtons
local GamepadButtons = QuestieLoader:ImportModule("GamepadButtons")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestiePopup
local Popup = QuestieLoader:ImportModule("QuestiePopup")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---Check that the map canvas owns gamepad input before reading the crosshair or accepting a press.
-- Only Forever has WorldMapMixin:SetupGamepad (checked Era, TBC, Titan, Cata, Mists and Forever).
-- Its canvas keeps its focus flag behind other windows and submenus. Check the actual owner as well.
---@return boolean
function GamepadMapActions.IsMapActive()
    if not WorldMapFrame:IsShown() or not InputUtil.IsGamepadUIEnabled() or not WorldMapFrame:IsMapFocused()
        or not SoftCursor:IsShown() or GetCVarBool("GamepadDisableTooltips") or GetCurrentKeyBoardFocus() then
        return false
    end
    local manager = GamepadMode.FrameControlsManager
    if not manager.isUIFocused or manager:GetActiveFrame() ~= WorldMapFrame or manager:IsFrameSuspended() then
        return false
    end
    -- Blizzard_WorldMap's IsSubMenuFocused checks the selected button's parent.
    local selected = SmartNavigation:GetCurrentButton()
    local parent = selected and selected:GetParent()
    return not (parent and parent.skipFrameDeactivation)
end

-- Forever's ClassActionFlyout reads physical triggers with IsKeyDown. When Shift emulation is
-- consumed by the map, also read the mapped button (zero-based device index, one-based Lua array).
---@return string? modifier
---@return boolean held
local function _ReadModifier()
    local key = GetCVar("GamePadEmulateShift")
    if not key then return nil, false end
    key = key:upper()
    if not key:match("^PAD") then return nil, false end
    local index = C_GamePad.ButtonBindingToIndex(key)
    if not index or index < 0 then return nil, false end
    if IsKeyDown(key) then return key, true end
    local state = C_GamePad.GetDeviceMappedState()
    return key, state ~= nil and state.buttons[index + 1] == true
end

---@param questId QuestId
---@return boolean
local function _CanHide(questId)
    local char = Questie.db.char
    return not (char.hidden[questId] or char.complete[questId] or ActiveQuests.Get(questId) or C_QuestLog.IsOnQuest(questId))
end

---@alias GamepadMapTarget "available"|"accepted"

---Never hand a party-only or recycled marker to an action.
---@param data IconData
---@return GamepadMapTarget?
function GamepadMapActions.GetTarget(data)
    if data.Type == "manual" or not data.Id or not data.QuestData then return end
    if data.Type == "available" then
        if _CanHide(data.Id) then return "available" end
        return
    end

    -- A party member's objective or an old pin waiting to unload isn't a quest we can focus.
    if data.ObjectiveData and data.ObjectiveData.IsPartyObjective then return end
    local acceptance = ActiveQuests.Get(data.Id)
    if acceptance and acceptance.quest == data.QuestData and C_QuestLog.IsOnQuest(data.Id) then
        return "accepted"
    end
end

---@class GamepadMapControls
---@field modifier string? Nil when Shift emulation has no button.
---@field expanded boolean
---@field action "focus"|"unfocus"|nil
---@field canOpen boolean
---@field canBack boolean
---@field canCycle boolean

-- B dismisses the whole modifier gesture. Polling a stationary marker must not reopen it.
local dismissed

function GamepadMapActions.Dismiss()
    local key, held = _ReadModifier()
    dismissed = held and key or nil
end

local function _ReadGesture()
    local key, held = _ReadModifier()
    if not held or key ~= dismissed then dismissed = nil end
    return key, held
end

---An empty crosshair has no GetControls call. Closing the map ends the gesture outright.
---@param closed boolean
function GamepadMapActions.UpdateDismissal(closed)
    if not dismissed then return end
    if closed then
        dismissed = nil
    else
        _ReadGesture()
    end
end

---@param data IconData
---@param count integer
---@param isFocused QuestFocusQuery
---@param canManage boolean? Whether the accepted quest has any menu actions.
---@return GamepadMapControls
function GamepadMapActions.GetControls(data, count, isFocused, canManage)
    local modifier, held = _ReadGesture()
    local expanded = not dismissed and (held or not modifier)
    local enabled = held and expanded and not InCombatLockdown()
    local target = enabled and GamepadMapActions.GetTarget(data)
    local action
    if target == "accepted" and modifier ~= "PAD1" then
        action = isFocused(data.Id) and "unfocus" or "focus"
    end
    local canCycle = enabled and count > 1 and modifier ~= "PAD3"
    local canOpen = modifier ~= "PAD4" and (target == "available" or (target == "accepted" and canManage == true))
    return {
        modifier = modifier,
        expanded = expanded,
        action = action,
        canCycle = canCycle,
        canOpen = canOpen,
        canBack = modifier ~= "PAD2" and (action ~= nil or canCycle or canOpen),
    }
end

---@class GamepadMapHints
---@field modifier string?
---@field expanded boolean
---@field action "focus"|"unfocus"|nil
---@field canOpen boolean
---@field canBack boolean
---@field canCycle boolean
---@field position integer
---@field count integer
---@field style string
---@field detailHint string?
---@field actionHint string?
---@field cycleHint string?
---@field menuHint string?
---@field backHint string?

---The hover reuses its tooltip while this returns the same table. A controller style change
---also invalidates the rows because the glyphs come from the active device.
---@param previous GamepadMapHints?
---@param controls GamepadMapControls
---@param position integer
---@param count integer
---@return GamepadMapHints
function GamepadMapActions.GetHints(previous, controls, position, count)
    local style = InputDeviceIconSetManager:GetActiveInputDeviceIconSet()
    if previous and previous.modifier == controls.modifier and previous.expanded == controls.expanded
        and previous.action == controls.action and previous.canCycle == controls.canCycle
        and previous.canOpen == controls.canOpen and previous.canBack == controls.canBack
        and previous.style == style and previous.position == position and previous.count == count then
        return previous
    end

    local hints = {
        modifier = controls.modifier, expanded = controls.expanded, action = controls.action, canCycle = controls.canCycle,
        canOpen = controls.canOpen, canBack = controls.canBack,
        style = style, position = position, count = count,
    }
    local action = controls.action
    if not controls.expanded then
        hints.detailHint = l10n("Hold %s", GamepadButtons.Glyph(controls.modifier))
    end
    if action then
        local label = action == "focus" and l10n("Focus Quest") or l10n("Unfocus")
        hints.actionHint = GamepadButtons.Glyph("PAD1") .. " " .. label
    end
    if controls.canOpen then hints.menuHint = GamepadButtons.Glyph("PAD4") .. " " .. CONTEXT_ACTION_LABEL_MORE_ACTIONS end
    if controls.canBack then hints.backHint = GamepadButtons.Glyph("PAD2") .. " " .. FRAME_ACTION_BACK end
    if controls.canCycle then
        hints.cycleHint = GamepadButtons.Glyph("PAD3") .. " " .. l10n("Next marker") .. " (" .. position .. "/" .. count .. ")"
    end
    return hints
end

-- Only a decision opened by the controller gets an A shortcut. The dialog owns B as usual.
---@class GamepadHideDecision
---@field frame DialogFrame
---@field generation integer Each use of a pooled frame gets a new generation, even for the same quest.
---@field id QuestId
---@field mapID number

---@type GamepadHideDecision?
local pendingHide

---Keep the controller shortcut only for the lifetime of this hide decision.
---@param frame DialogFrame? Nil if the popup could not open.
function GamepadMapActions.BeginHide(frame)
    if not frame or not frame.active then return end
    pendingHide = {frame = frame, generation = frame.generation, id = frame.data, mapID = WorldMapFrame:GetMapID()}
    frame.Button1:SetText(GamepadButtons.Glyph("PAD1") .. " " .. YES)
    frame.Button2:SetText(GamepadButtons.Glyph("PAD2") .. " " .. NO)
    frame:Resize()
end

---Cancel an obsolete hide decision while the original dialog is still ours. A recycled frame
---belongs to its new caller even if it is the topmost dialog again.
---@param mapActive boolean
---@return DialogFrame? top
---@return boolean canConfirm
function GamepadMapActions.CheckDialog(mapActive)
    local top = Popup.GetTopDialog()
    if pendingHide then
        local frame = pendingHide.frame
        if not frame.active or frame.generation ~= pendingHide.generation or frame.data ~= pendingHide.id then
            pendingHide = nil
        elseif not mapActive or InCombatLockdown() or WorldMapFrame:GetMapID() ~= pendingHide.mapID or not _CanHide(pendingHide.id) then
            pendingHide = nil
            frame:Hide()
            top = Popup.GetTopDialog()
        elseif top == frame and frame:IsVisible() then
            return top, true
        end
    end
    return top, false
end
