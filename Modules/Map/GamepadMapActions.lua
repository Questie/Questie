---@class GamepadMapActions
local GamepadMapActions = QuestieLoader:CreateModule("GamepadMapActions")

---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestiePopup
local Popup = QuestieLoader:ImportModule("QuestiePopup")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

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
local ACTION_BUTTON = {hide = "PAD2", focus = "PAD1", unfocus = "PAD1"}

---@param data IconData
---@param isFocused fun(questId: QuestId): boolean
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

---@class GamepadMapHints
---@field expanded boolean
---@field detailHint string?
---@field actionHint string?
---@field cycleHint string?
---@field modifier string?
---@field action GamepadQuestAction?
---@field actionButton string?
---@field position integer
---@field count integer
---@field style string
---@field canCycle boolean

---Keep the existing rows while the controller, selection and available actions stay the same.
---@param previous GamepadMapHints?
---@param data IconData
---@param position integer
---@param count integer
---@param isFocused fun(questId: QuestId): boolean
---@return GamepadMapHints
function GamepadMapActions.GetHints(previous, data, position, count, isFocused)
    local modifier, held = _ReadModifier()
    local expanded = held or not modifier
    local enabled = held and not InCombatLockdown()
    local canCycle = enabled and count > 1 and modifier ~= "PAD3"
    local action = enabled and _GetAction(data, isFocused) or nil
    if ACTION_BUTTON[action] == modifier then action = nil end
    local style = InputDeviceIconSetManager:GetActiveInputDeviceIconSet()
    if previous and previous.modifier == modifier and previous.expanded == expanded and previous.style == style
        and previous.action == action and previous.canCycle == canCycle and previous.position == position and previous.count == count then
        return previous
    end

    local hints = {modifier = modifier, expanded = expanded, style = style, action = action, actionButton = ACTION_BUTTON[action],
        canCycle = canCycle, position = position, count = count}
    if not expanded then
        hints.detailHint = l10n("Hold %s", _Glyph(modifier))
    end
    if action then
        local label = action == "hide" and l10n("Hide Quest") or action == "focus" and l10n("Focus Quest") or l10n("Unfocus")
        hints.actionHint = _Glyph(hints.actionButton) .. " " .. label
    end
    if canCycle then
        hints.cycleHint = _Glyph("PAD3") .. " " .. l10n("Next marker") .. " (" .. position .. "/" .. count .. ")"
    end
    return hints
end

-- Only a decision opened by the controller gets an A shortcut. The dialog owns B as usual.
local pendingHide

---@param frame DialogFrame?
function GamepadMapActions.BeginHide(frame)
    if not frame or not frame.active then return end
    pendingHide = {frame = frame, generation = frame.generation, id = frame.data, mapID = WorldMapFrame:GetMapID()}
    frame.Button1:SetText(_Glyph("PAD1") .. " " .. YES)
    frame.Button2:SetText(_Glyph("PAD2") .. " " .. NO)
    frame:Resize()
end

---A reused popup belongs to its new caller. Never confirm or dismiss it on behalf of the map.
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
