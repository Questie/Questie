local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---The colors of names in the Journey, like the game shows them: NPCs by how they react to the player, and items by their
---quality. Objects have no faction, so they are gold like other names. The quality of an item the client doesn't know yet
---is only there once it is loaded, which what shows its name can wait for.
---@class JourneyNameColors
local JourneyNameColors = QuestieLoader:CreateModule("JourneyNameColors")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

-- The faction template of the NPCs that are friendly to everyone. Other NPCs that are friendly to both factions are neutral, like
-- beasts and the goblin towns. Which of those are friendly by the reputation of the player isn't known, so they stay neutral.
local FRIENDLY_TO_ALL = 35

---@param npcId NpcId
---@param name string
---@return string text The name in red, yellow or green
function JourneyNameColors.Npc(npcId, name)
    -- Nil when the NPC is hostile to both factions
    local friendlyTo = QuestieDB.QueryNPCSingle(npcId, "friendlyToFaction") or ""
    local ownFaction = QuestiePlayer.faction == "Horde" and "H" or "A"
    local color
    if not friendlyTo:find(ownFaction, 1, true) then
        color = RED_FONT_COLOR
    elseif friendlyTo == ownFaction or QuestieDB.QueryNPCSingle(npcId, "factionID") == FRIENDLY_TO_ALL then
        color = GREEN_FONT_COLOR
    else
        color = YELLOW_FONT_COLOR
    end
    return color:WrapTextInColorCode(name)
end

---@param name string
---@return string text
function JourneyNameColors.Object(name)
    return NORMAL_FONT_COLOR:WrapTextInColorCode(name)
end

---What is called once the client knows an item, by item. Each function once, however often it waited, so a page that waits
---with the same function each time it is shown is shown again once.
---@type table<ItemId, table<fun(), true>>
local waitingForItem = {}
---What is called on the next frame, for all the items that arrived in this one. The client sends many at once.
---@type table<fun(), true>
local dueCallbacks = {}
local isCallScheduled = false
---@type Frame?
local loadResultListener

local function _CallDue()
    isCallScheduled = false
    local callbacks = dueCallbacks
    dueCallbacks = {}
    -- One that fails doesn't keep the others from being called
    for callback in pairs(callbacks) do xpcall(callback, CallErrorHandler) end
end

---@param itemId ItemId
local function _OnItemLoaded(itemId)
    for callback in pairs(waitingForItem[itemId] or {}) do dueCallbacks[callback] = true end
    waitingForItem[itemId] = nil
    if not isCallScheduled then
        isCallScheduled = true
        C_Timer.After(0, _CallDue)
    end
end

---Blizzard drops what waits for an item the server doesn't send, without calling it (its ItemEventListener, checked in
---Blizzard_ObjectAPI's Item.lua of Era, Anniversary, Titan, Cata and Mists). Its entry here goes as well, so that it is asked
---for again the next time it is shown, instead of never.
local function _ListenForFailedLoads()
    loadResultListener = CreateFrame("Frame")
    loadResultListener:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    loadResultListener:SetScript("OnEvent", function(_, _, itemId, success)
        if not success then
            waitingForItem[itemId] = nil
        end
    end)
end

---Asks the client only once for an item, however often it is waited for.
---@param itemId ItemId
---@param onLoaded fun()
local function _WaitForItem(itemId, onLoaded)
    local waiting = waitingForItem[itemId]
    if waiting then
        waiting[onLoaded] = true
        return
    end
    local item = Item:CreateFromItemID(itemId)
    -- ContinueOnItemLoad raises an error for an item the client doesn't have at all, which never loads (checked in
    -- Blizzard_ObjectAPI's Item.lua of Era, Anniversary, Titan, Cata, Mists and Forever)
    if item:IsItemEmpty() then
        return
    end
    if not loadResultListener then
        _ListenForFailedLoads()
    end
    waitingForItem[itemId] = {[onLoaded] = true}
    item:ContinueOnItemLoad(function() _OnItemLoaded(itemId) end)
end

---@param itemId ItemId
---@param name string
---@param onLoaded fun()? Called on the frame after the client knows the item, when it doesn't yet, so it can be shown again in
---its color. It has to be the same function each time for the same page or list, or that is shown again once for each.
---@return string text The name the client knows in the color of the quality of the item. As it is while the client doesn't know the item yet.
function JourneyNameColors.Item(itemId, name, onLoaded)
    local clientName, _, quality = QuestieCompat.GetItemInfo(itemId)
    if not quality then
        if onLoaded then
            _WaitForItem(itemId, onLoaded)
        end
        return name
    end
    -- The database has no translation for some items, like those only Forever has. The client knows the one of its language.
    name = clientName or name
    local qualityColor = ITEM_QUALITY_COLORS[quality]
    return qualityColor and qualityColor.color:WrapTextInColorCode(name) or name
end

return JourneyNameColors
