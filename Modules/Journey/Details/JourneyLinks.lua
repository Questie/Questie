---The links between quests, NPCs, objects and items in the Journey: the rows of the details that lead to them, and the
---tooltips of those rows, which the entries of its lists have as well.
---@class JourneyLinks
local JourneyLinks = QuestieLoader:CreateModule("JourneyLinks")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
---@type JourneyNameColors
local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type JourneyWindow
local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
---@type QuestieLink
local QuestieLink = QuestieLoader:ImportModule("QuestieLink")
---@type QuestieSearch
local QuestieSearch = QuestieLoader:ImportModule("QuestieSearch")
---@type WrappedText
local WrappedText = QuestieLoader:ImportModule("WrappedText")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

-- The settings that show IDs in tooltips. Quest names come with theirs, from QuestieLib:GetColoredQuestName.
local ID_SETTINGS = {npc = "showNPCIDs", object = "showObjectIDs", item = "showItemIDs"}

---@param kind JourneyKind
---@return {tooltip: boolean, journey: boolean, tracker: boolean} places Where the IDs of the kind are shown. Quests have their own.
function JourneyLinks.GetIdSettings(kind)
    return Questie.db.profile[ID_SETTINGS[kind]]
end

---@param id number
---@param showId boolean
---@return string text Like " (299)" while showId, otherwise empty
function JourneyLinks.GetIdText(id, showId)
    return showId and " " .. l10n("(") .. id .. l10n(")") or ""
end

---@param questId QuestId
local function _FillQuestTooltip(questId)
    local quest = QuestieDB.GetQuest(questId)
    GameTooltip:AddLine(QuestieLib:GetColoredQuestName(questId, true, false, Questie.db.profile.showQuestIDs.tooltip))
    GameTooltip:AddLine(JourneyQuestCategories.GetStatus(questId), 1, 1, 1)
    for _, line in pairs(quest.Description or {}) do
        for _, text in pairs(WrappedText:TextWrap(line, "    ", false, 360)) do
            GameTooltip:AddLine(text, 1, 1, 1)
        end
    end
end

---Like the game's tooltip of an NPC: its name in the color of how it reacts to the player, its title, and its level, with the
---dragon of its rank like on the details.
---@param npcId NpcId
local function _FillNpcTooltip(npcId)
    local npc = QuestieDB:GetNPC(npcId)
    GameTooltip:AddLine(JourneyNameColors.Npc(npcId, npc.name) .. JourneyLinks.GetIdText(npcId, JourneyLinks.GetIdSettings("npc").tooltip))
    if npc.subName then
        GameTooltip:AddLine(npc.subName, 1, 1, 1)
    end
    if npc.minLevel then
        local level = (npc.maxLevel or npc.minLevel) == npc.minLevel and npc.minLevel or (npc.minLevel .. " - " .. npc.maxLevel)
        local rank = QuestieLib.GetRankMarkup(npc.rank)
        -- Blizzard's own "Level %s", which every supported client has in each language (its GlobalStrings, checked in
        -- Ketho/BlizzardInterfaceResources for Era, TBC, Mists and Forever, and in the Forever client)
        GameTooltip:AddLine(TOOLTIP_UNIT_LEVEL:format(level) .. (rank and " " .. rank or ""), 1, 1, 1)
    end
end

---Fills the tooltip that was opened at something that leads to a quest, NPC, object or item, like its link in the details or
---its entry in a list. For an item it is the game's own, which also has the client load what it doesn't know yet of it.
---@param kind JourneyKind
---@param id number
---@param note string? What the entry of a list couldn't show next to its name, like the zone of something the search found
---@param canClick boolean? Whether to add the prompt for opening the linked entry. Defaults to true.
function JourneyLinks.FillTooltip(kind, id, note, canClick)
    if kind == "quest" then
        _FillQuestTooltip(id)
    elseif kind == "item" then
        -- The game's own, which also gets Questie's lines, and the ID while the settings show it
        GameTooltip:SetItemByID(id)
    elseif kind == "npc" then
        _FillNpcTooltip(id)
    else
        GameTooltip:AddLine(JourneyNameColors.Object(QuestieSearch.GetName(kind, id)) .. JourneyLinks.GetIdText(id, JourneyLinks.GetIdSettings(kind).tooltip))
    end
    if note then
        GameTooltip:AddLine(note, 0.7, 0.7, 0.7, true)
    end
    if canClick ~= false then
        GameTooltip:AddLine("\n" .. l10n("Click to show"))
    end
end

---Makes a row lead to something.
---@param row JourneyDetails.Row
---@param kind JourneyKind
---@param id number
---@return JourneyDetails.Row row
function JourneyLinks.Link(row, kind, id)
    row.onClick = function() JourneyWindow.OpenLink(kind, id) end
    row.showTooltip = function() JourneyLinks.FillTooltip(kind, id) end
    return row
end

---Rows that lead to a few quests, like those of an NPC. They are like the entries of the list of quests, and in its order.
---@param questIds QuestId[]? Those the list leaves out are left out
---@return JourneyDetails.Row[] steps
---@return JourneyQuestCategories.Entry[] entries What the player can do with the quests of the steps, in the same order
function JourneyLinks.GetQuestSteps(questIds)
    local entries = JourneyQuestCategories.Arrange(questIds or {})
    local steps = {}
    for index, entry in ipairs(entries) do
        steps[index] = JourneyLinks.Link({
            type = "step",
            text = QuestieLib:GetColoredQuestName(entry.questId, true, false, Questie.db.profile.showQuestIDs.journey),
            trailingIcon = JourneyQuestCategories.GetIcon(entry.questId, entry.category),
            tag = entry.note,
        }, "quest", entry.questId)
    end
    return steps, entries
end

---Rows that lead to items, with their names in the color of their quality and their icons. Those that aren't in the
---database are left out.
---@param itemIds ItemId[]?
---@param onItemLoaded fun()? Called once the client knows an item it didn't yet, to show the rows again in its color
---@return JourneyDetails.Row[] steps
function JourneyLinks.GetItemSteps(itemIds, onItemLoaded)
    local steps = {}
    for _, id in ipairs(itemIds or {}) do
        local name = QuestieDB.QueryItemSingle(id, "name")
        if name then
            table.insert(steps, JourneyLinks.Link({
                type = "step",
                text = JourneyNameColors.Item(id, name, onItemLoaded),
                trailingIcon = QuestieCompat.GetItemIcon(id),
            }, "item", id))
        end
    end
    return steps
end

---Puts a link to a quest into the chat if the user is typing there and clicked with the keys for links.
---@param questId QuestId
function JourneyLinks.TryInsertIntoChat(questId)
    if IsModifiedClick("CHATLINK") and ChatEdit_GetActiveWindow() then
        ChatEdit_InsertLink(QuestieLink.GetQuestLinkStringById(questId))
    end
end

return JourneyLinks
