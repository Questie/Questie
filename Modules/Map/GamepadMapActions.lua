---@class GamepadMapActions
local GamepadMapActions = QuestieLoader:CreateModule("GamepadMapActions")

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

-- SharedTooltipTemplates uses the normal atlas from the active device's texture set.
-- The normal-atlas helper indexes the result unconditionally, but custom keys can lack artwork.
---@param key string
---@return string
local function _Glyph(key)
    local textures = InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key)
    local atlas = textures and textures[1]
    if type(atlas) == "string" then return CreateAtlasMarkup(atlas, 24, 24) end
    return GetBindingText(key, "KEY_")
end

---@param questId QuestId
---@return boolean
local function _CanHide(questId)
    local char = Questie.db.char
    return not (char.hidden[questId] or char.complete[questId] or ActiveQuests.Get(questId) or C_QuestLog.IsOnQuest(questId))
end

---@alias GamepadQuestAction "hide"|"focus"|"unfocus"
---@type table<GamepadQuestAction, string>
local ACTION_BUTTON = {hide = "PAD2", focus = "PAD1", unfocus = "PAD1"}

---@param data IconData
---@param isFocused QuestFocusQuery
---@return GamepadQuestAction?
local function _GetAction(data, isFocused)
    if data.Type == "manual" or not data.Id or not data.QuestData then return end
    if data.Type == "available" then
        if _CanHide(data.Id) then return "hide" end
        return
    end

    -- A party member's objective or an old pin waiting to unload isn't a quest we can focus.
    if data.ObjectiveData and data.ObjectiveData.IsPartyObjective then return end
    local acceptance = ActiveQuests.Get(data.Id)
    if acceptance and acceptance.quest == data.QuestData and C_QuestLog.IsOnQuest(data.Id) then
        return isFocused(data.Id) and "unfocus" or "focus"
    end
end

---@class GamepadMapControls
---@field modifier string? Nil when Shift emulation has no button.
---@field expanded boolean
---@field action GamepadQuestAction?
---@field actionButton string?
---@field canCycle boolean

---Read the current chord and quest state again on each press. The last displayed hint can be a tick old.
---@param data IconData
---@param count integer Number of distinct quest markers under the crosshair.
---@param isFocused QuestFocusQuery
---@return GamepadMapControls
function GamepadMapActions.GetControls(data, count, isFocused)
    local modifier, held = _ReadModifier()
    local enabled = held and not InCombatLockdown()
    local action = enabled and _GetAction(data, isFocused) or nil
    -- A remapped modifier cannot also be the button that triggers the shortcut.
    if ACTION_BUTTON[action] == modifier then action = nil end
    return {
        modifier = modifier,
        expanded = held or not modifier,
        action = action,
        actionButton = ACTION_BUTTON[action],
        canCycle = enabled and count > 1 and modifier ~= "PAD3",
    }
end

---@class GamepadMapHints
---@field modifier string?
---@field expanded boolean
---@field action GamepadQuestAction?
---@field canCycle boolean
---@field position integer
---@field count integer
---@field style string
---@field detailHint string?
---@field actionHint string?
---@field cycleHint string?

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
        and previous.style == style and previous.position == position and previous.count == count then
        return previous
    end

    local hints = {
        modifier = controls.modifier, expanded = controls.expanded, action = controls.action, canCycle = controls.canCycle,
        style = style, position = position, count = count,
    }
    local action = controls.action
    if not controls.expanded then
        hints.detailHint = l10n("Hold %s", _Glyph(controls.modifier))
    end
    if action then
        local label = action == "hide" and l10n("Hide Quest") or action == "focus" and l10n("Focus Quest") or l10n("Unfocus")
        hints.actionHint = _Glyph(controls.actionButton) .. " " .. label
    end
    if controls.canCycle then
        hints.cycleHint = _Glyph("PAD3") .. " " .. l10n("Next marker") .. " (" .. position .. "/" .. count .. ")"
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
    frame.Button1:SetText(_Glyph("PAD1") .. " " .. YES)
    frame.Button2:SetText(_Glyph("PAD2") .. " " .. NO)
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
