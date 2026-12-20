---@class TrackerShortcuts
local TrackerShortcuts = QuestieLoader:CreateModule("TrackerShortcuts")

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

-- A shortcut is a click on a tracker line with at most one modifier key held. It is stored as the
-- modifier followed by the button, e.g. "left", "shiftleft" or "ctrlright". Every click is exactly one
-- shortcut, so a Left Click never runs a Ctrl + Left Click shortcut, and Ctrl + Left Click never runs
-- a Left Click shortcut. Together with Set, which keeps a click bound to one action, a click runs at most one action.
-- The one exception is linking to chat, which no shortcut does: Shift + Left Click links while the chat input is open.

---@alias TrackerShortcutSetting "trackerbindOpenQuestLog"|"trackerbindUntrack"|"trackerbindShareQuest"|"trackerbindSetTomTom"|"trackerbindShowChainDiagram"

-- Older profiles can share a click within the first group: the tracker line
-- type and TomTom availability decide which action runs (migration 53).
-- Each later group must yield to established bindings, including on map pins.
local SHORTCUT_GROUPS = {
    {
        {setting = "trackerbindOpenQuestLog", label = "Show in Quest Log"},
        {setting = "trackerbindUntrack", label = "Untrack Quest"},
        {setting = "trackerbindShareQuest", label = "Share Quest"},
        {setting = "trackerbindSetTomTom"},
    },
    {
        {setting = "trackerbindShowChainDiagram", label = "Show chain diagram"},
    },
}

local SHORTCUT_LABELS = {
    left = "Left Click", right = "Right Click",
    shiftleft = "Shift + Left Click", shiftright = {"Shift", "Right Click"},
    ctrlleft = "Ctrl + Left Click", ctrlright = "Ctrl + Right Click",
    altleft = {"Alt", "Left Click"}, altright = {"Alt", "Right Click"},
    disabled = "Disabled",
}

local function _GetLabel(shortcut)
    local label = SHORTCUT_LABELS[shortcut] or "Disabled"
    if type(label) == "table" then
        return l10n(label[1]) .. " + " .. l10n(label[2])
    end
    return l10n(label)
end

function TrackerShortcuts.GetOptions()
    local options = {}
    for key in pairs(SHORTCUT_LABELS) do
        options[key] = _GetLabel(key)
    end
    return options
end

---Resolve saved bindings without rewriting the profile when new defaults are added.
---@param setting TrackerShortcutSetting
---@return string
function TrackerShortcuts.GetBinding(setting)
    local profile = Questie.db.profile
    local shortcut = profile[setting]
    if not shortcut or shortcut == "disabled" then return "disabled" end
    for _, group in ipairs(SHORTCUT_GROUPS) do
        local taken = false
        for _, action in ipairs(group) do
            if action.setting == setting then return shortcut end
            if profile[action.setting] == shortcut then taken = true end
        end
        if taken then return "disabled" end
    end
    return "disabled"
end

---@param tooltip GameTooltip
function TrackerShortcuts.AddQuestTooltipLines(tooltip)
    local function AddShortcut(shortcut, action)
        tooltip:AddDoubleLine(Questie:Colorize(_GetLabel(shortcut), "lightBlue"), Questie:Colorize(l10n(action), "white"))
    end

    tooltip:AddLine(" ")
    tooltip:AddLine(Questie:Colorize(l10n("Quests"), "gold"))
    AddShortcut("shiftleft", "Link Quest to chat")
    for _, group in ipairs(SHORTCUT_GROUPS) do
        for _, action in ipairs(group) do
            if action.label then AddShortcut(TrackerShortcuts.GetBinding(action.setting), action.label) end
        end
    end
end

---The shortcut name of each mouse button a shortcut can use.
local SHORTCUT_BUTTONS = {LeftButton = "left", RightButton = "right"}

---@param button string The mouse button of the click, e.g. "LeftButton"
---@return string? shortcut e.g. "left" or "ctrlleft"; nil for another button, or for several modifier keys held at once
local function _GetClickShortcut(button)
    local buttonName = SHORTCUT_BUTTONS[button]
    if not buttonName then
        return nil
    end

    local heldModifiers = {}
    if IsShiftKeyDown() then heldModifiers[#heldModifiers + 1] = "shift" end
    if IsControlKeyDown() then heldModifiers[#heldModifiers + 1] = "ctrl" end
    if IsAltKeyDown() then heldModifiers[#heldModifiers + 1] = "alt" end
    if #heldModifiers > 1 then
        return nil
    end
    return (heldModifiers[1] or "") .. buttonName
end

---Checks whether the current click links a tracker line to chat: Shift + Left Click while the chat input is open.
---This is fixed, like Shift-clicking a link anywhere else, and goes before the shortcut bound to Shift + Left Click.
---@param button string The mouse button of the click, e.g. "LeftButton"
---@return boolean
function TrackerShortcuts.IsLinkClick(button)
    return _GetClickShortcut(button) == "shiftleft" and ChatEdit_GetActiveWindow() ~= nil
end

---Checks whether the current click is the shortcut bound to an action. A disabled action matches no click.
---@param setting TrackerShortcutSetting
---@param button string The mouse button of the click, e.g. "LeftButton"
---@return boolean
function TrackerShortcuts.Matches(setting, button)
    local shortcut = _GetClickShortcut(button)
    return shortcut ~= nil and shortcut == TrackerShortcuts.GetBinding(setting)
end

---Binds a shortcut to one tracker action. Any other action bound to the same shortcut is disabled, so a click never has two actions.
---@param setting TrackerShortcutSetting
---@param shortcut string A key of the options' shortcut list, e.g. "ctrlleft" or "disabled"
function TrackerShortcuts.Set(setting, shortcut)
    local profile = Questie.db.profile
    for _, group in ipairs(SHORTCUT_GROUPS) do
        for _, action in ipairs(group) do
            if profile[action.setting] == shortcut then profile[action.setting] = "disabled" end
        end
    end
    profile[setting] = shortcut
end
