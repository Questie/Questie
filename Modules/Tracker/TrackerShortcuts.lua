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

---Every profile setting that binds a shortcut to a tracker action.
---@type TrackerShortcutSetting[]
local SHORTCUT_SETTINGS = {
    "trackerbindOpenQuestLog", "trackerbindUntrack", "trackerbindShareQuest", "trackerbindSetTomTom", "trackerbindShowChainDiagram",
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

---Preserve shortcuts from profiles that already used the diagram's default click.
function TrackerShortcuts.GetChainDiagramBinding()
    local profile = Questie.db.profile
    local shortcut = profile.trackerbindShowChainDiagram
    for _, setting in ipairs(SHORTCUT_SETTINGS) do
        if setting ~= "trackerbindShowChainDiagram" and profile[setting] == shortcut then
            return "disabled"
        end
    end
    return shortcut or "disabled"
end

local QUEST_ACTIONS = {
    {"trackerbindOpenQuestLog", "Show in Quest Log"},
    {"trackerbindUntrack", "Untrack Quest"},
    {"trackerbindShareQuest", "Share Quest"},
}

---@param tooltip GameTooltip
function TrackerShortcuts.AddQuestTooltipLines(tooltip)
    local function AddShortcut(shortcut, action)
        tooltip:AddDoubleLine(Questie:Colorize(_GetLabel(shortcut), "lightBlue"), Questie:Colorize(l10n(action), "white"))
    end

    tooltip:AddLine(" ")
    tooltip:AddLine(Questie:Colorize(l10n("Quests"), "gold"))
    AddShortcut("shiftleft", "Link Quest to chat")
    for _, entry in ipairs(QUEST_ACTIONS) do
        AddShortcut(Questie.db.profile[entry[1]], entry[2])
    end
    AddShortcut(TrackerShortcuts.GetChainDiagramBinding(), "Show chain diagram")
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
    if setting == "trackerbindShowChainDiagram" then
        return shortcut ~= nil and shortcut == TrackerShortcuts.GetChainDiagramBinding()
    end
    return shortcut ~= nil and Questie.db.profile[setting] == shortcut
end

---Binds a shortcut to one tracker action. Any other action bound to the same shortcut is disabled, so a click never has two actions.
---@param setting TrackerShortcutSetting
---@param shortcut string A key of the options' shortcut list, e.g. "ctrlleft" or "disabled"
function TrackerShortcuts.Set(setting, shortcut)
    local profile = Questie.db.profile
    for _, otherSetting in ipairs(SHORTCUT_SETTINGS) do
        if profile[otherSetting] == shortcut then
            profile[otherSetting] = "disabled"
        end
    end
    profile[setting] = shortcut
end
