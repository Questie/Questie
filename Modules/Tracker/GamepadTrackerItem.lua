---@class GamepadTrackerItem
local GamepadTrackerItem = QuestieLoader:CreateModule("GamepadTrackerItem")

---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local BUTTON_NAME = "Questie_GamepadQuestItem"
local NAVIGATION = {"PAD2", "PAD3", "PAD4", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT", "PADLSHOULDER", "PADRSHOULDER"}
local button
local selection, isCurrent, onButton
local used

---@param row GamepadTrackerRow
---@return string? reason
local function _Unavailable(row)
    local start, duration = QuestieCompat.GetItemCooldown(row.itemId)
    if start and duration and duration > 0 and start + duration > GetTime() then
        return l10n("Ready in %ds", math.ceil(start + duration - GetTime()))
    end
    if UnitExists("target") and C_Item.IsItemInRange(row.itemId, "target") == false then
        return ERR_OUT_OF_RANGE
    end
end

---@param row GamepadTrackerRow
---@return boolean
function GamepadTrackerItem.IsOwned(row)
    for _, id in ipairs(TrackerUtils.GetQuestItemIds(row.quest, row.quest:IsComplete())) do
        if id == row.itemId then return true end
    end
    return false
end

-- The override targets a single, normally inert secure button. Never bind a pooled
-- tracker button directly: the next layout can assign it to a different quest.
local function _PreClick(self, key, down)
    used = false
    if not down or key ~= "LeftButton" or InCombatLockdown() then return end
    self:SetAttribute("type1", nil)
    if not selection or not isCurrent(selection) or not GamepadTrackerItem.IsOwned(selection) or _Unavailable(selection) then return end
    self:SetAttribute("item1", "item:" .. selection.itemId)
    self:SetAttribute("type1", "item")
    used = true
end

local function _PostClick(self, key, down)
    if not down or InCombatLockdown() then return end
    self:SetAttribute("type1", nil)
    if not selection then return end
    if key == "LeftButton" then
        -- A rejected use refreshes the restriction or releases a stale selection.
        onButton(nil, used and "ITEM_USED" or "ITEM_BLOCKED")
    else
        onButton(nil, key)
    end
end

local function _Create()
    -- Forever's SecureActionButton_OnClick selects the input edge using useOnKeyDown.
    -- The secure driver can release the overrides even when combat stops addon writes.
    button = CreateFrame("Button", BUTTON_NAME, UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    button:SetSize(1, 1)
    button:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -10, -10)
    button:EnableMouse(false)
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("_onstate-combat", [[
        if newstate == "combat" then
            self:SetAttribute("type1", nil)
            self:ClearBindings()
        end
    ]])
    RegisterStateDriver(button, "combat", "[combat] combat; idle")
    button:SetScript("PreClick", _PreClick)
    button:SetScript("PostClick", _PostClick)
end

function GamepadTrackerItem.Release()
    if not selection then return end
    selection, isCurrent, onButton = nil, nil, nil
    if not InCombatLockdown() then
        ClearOverrideBindings(button)
        button:SetAttribute("type1", nil)
    end
end

---A visible OnGamePadButtonDown listener blocks secure clicks on Forever. While an
---item is selected, route navigation through the same overrides as the item press.
---@param row GamepadTrackerRow
---@param validate fun(row: GamepadTrackerRow): boolean
---@param handle fun(frame: Frame?, button: string): boolean
---@return boolean
function GamepadTrackerItem.Capture(row, validate, handle)
    if InCombatLockdown() then return false end
    if not button then _Create() end
    if not selection then
        SetOverrideBindingClick(button, true, "PAD1", BUTTON_NAME, "LeftButton")
        for _, key in ipairs(NAVIGATION) do
            SetOverrideBindingClick(button, true, key, BUTTON_NAME, key)
        end
    end
    selection, isCurrent, onButton = row, validate, handle
    if GetBindingAction("PAD1", true) ~= "CLICK " .. BUTTON_NAME .. ":LeftButton" then
        GamepadTrackerItem.Release()
        return false
    end
    return true
end

---@param row GamepadTrackerRow
---@return string name
---@return string? reason
function GamepadTrackerItem.Describe(row)
    local name = QuestieCompat.GetItemInfo(row.itemId) or ("#" .. row.itemId)
    local charges = row.item.charges
    if charges and charges > 0 then name = name .. " ×" .. charges end
    return name, _Unavailable(row)
end

---Only Forever has Blizzard_GamepadActionBars. Its tracker calls BindItem after leaving
---navigation (checked Era, TBC, Titan, Cata, Mists and Forever).
---@return boolean
function GamepadTrackerItem.CanBind()
    return GamepadActionBarEditFrame ~= nil and GamepadActionBarEditFrame.BindItem ~= nil
end
