---What the Journey shows about an item: its tooltip, the quests it has to do with, and where to get it.
---@class JourneyItemDetails
local JourneyItemDetails = QuestieLoader:CreateModule("JourneyItemDetails")

---@type JourneyDetails
local JourneyDetails = QuestieLoader:ImportModule("JourneyDetails")
---@type JourneyEntityDetails
local JourneyEntityDetails = QuestieLoader:ImportModule("JourneyEntityDetails")
---@type JourneyIcon
local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
---@type JourneyLinks
local JourneyLinks = QuestieLoader:ImportModule("JourneyLinks")
---@type JourneyNeededFor
local JourneyNeededFor = QuestieLoader:ImportModule("JourneyNeededFor")
---@type JourneyNameColors
local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
---@type JourneyRawData
local JourneyRawData = QuestieLoader:ImportModule("JourneyRawData")
---@type ManualNotes
local ManualNotes = QuestieLoader:ImportModule("ManualNotes")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieJourneyUtils
local QuestieJourneyUtils = QuestieLoader:ImportModule("QuestieJourneyUtils")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---Where an item can be gotten from, in the order the details list them.
---@class JourneyItemSource
---@field field "npcDrops"|"objectDrops"|"vendors"
---@field kind ManualNoteKind
---@field caption string

---@type JourneyItemSource[]
local SOURCES = {
    {field = "npcDrops", kind = "npc", caption = "NPCs"},
    {field = "objectDrops", kind = "object", caption = "Objects"},
    {field = "vendors", kind = "npc", caption = "Vendors"},
}

---@param itemId ItemId
local function _OnIconClick(itemId)
    local _, link = QuestieCompat.GetItemInfo(itemId)
    if not link then
        return -- The client doesn't know the item yet
    end
    if IsShiftKeyDown() then
        if ChatEdit_GetActiveWindow() then
            ChatEdit_InsertLink(link)
        else
            ChatFrame_OpenChat(link)
        end
    elseif IsControlKeyDown() then
        DressUpItemLink(link)
    end
end

---@class JourneyItemSourceEntry
---@field id number
---@field name string
---@field zoneId AreaId Where it is most of all, like its own page says
---@field dropRate number? In percent

---Those the player can get the item from, the most likely drop first.
---@param itemId ItemId
---@param source JourneyItemSource
---@param ids number[]?
---@return JourneyItemSourceEntry[] entries
---@return boolean isAnyWithoutSpawns Whether the database doesn't know where some are
local function _GetEntries(itemId, source, ids)
    local entries, isAnyWithoutSpawns = {}, false
    for _, id in ipairs(ids or {}) do
        local name, spawns
        if source.kind == "npc" then
            name, spawns = QuestieDB.QueryNPCSingle(id, "name"), QuestieDB.QueryNPCSingle(id, "spawns")
        else
            name, spawns = QuestieDB.QueryObjectSingle(id, "name"), QuestieDB.QueryObjectSingle(id, "spawns")
        end
        local isHostileVendor = source.field == "vendors"
            and not QuestieDB.IsFriendlyToPlayer(QuestieDB.QueryNPCSingle(id, "friendlyToFaction"))
        isAnyWithoutSpawns = isAnyWithoutSpawns or (name ~= nil and spawns == nil and not isHostileVendor)
        if name and spawns and not isHostileVendor then
            -- Only NPCs have drop rates
            local dropRate = source.field == "npcDrops" and QuestieDB.GetItemDroprate(itemId, id)
            table.insert(entries, {
                id = id, name = name, zoneId = JourneyEntityDetails.GetZoneId(spawns), dropRate = dropRate and dropRate[1] or nil,
            })
        end
    end
    table.sort(entries, function(a, b)
        if (a.dropRate or -1) ~= (b.dropRate or -1) then
            return (a.dropRate or -1) > (b.dropRate or -1)
        end
        return a.name < b.name or a.name == b.name and a.id < b.id
    end)
    return entries, isAnyWithoutSpawns
end

---@param entry JourneyItemSourceEntry
---@return string tag Where it is, and how likely it drops the item
local function _GetSourceTag(entry)
    local tag = QuestieJourneyUtils:GetZoneName(entry.zoneId)
    if entry.dropRate then
        tag = tag .. "   " .. QuestieLib.FormatDropRate(entry.dropRate) .. "%"
    end
    return tag
end

---@param source JourneyItemSource
---@param entry JourneyItemSourceEntry
---@param onChanged fun()
---@return JourneyDetails.Row
local function _GetSourceRow(source, entry, onChanged)
    local row = {
        type = "step",
        text = source.kind == "npc" and JourneyNameColors.Npc(entry.id, entry.name) or JourneyNameColors.Object(entry.name),
        tag = _GetSourceTag(entry),
    }
    row.action, row.state = JourneyEntityDetails.GetMapAction(source.kind, entry.id, onChanged)
    return JourneyLinks.Link(row, source.kind, entry.id)
end

---Puts all the places on the map that the details list, or removes them again.
---@param itemId ItemId
---@param idsByKind table<ManualNoteKind, number[]>
---@param onChanged fun()
---@return JourneyDetails.Row? footer Nil when nothing is listed
local function _GetFooter(itemId, idsByKind, onChanged)
    local groups = {}
    for kind, ids in pairs(idsByKind) do
        if #ids > 0 then
            table.insert(groups, {name = "item " .. itemId .. " " .. kind, kind = kind, ids = ids})
        end
    end
    if #groups == 0 then
        return nil
    end
    local function IsShown()
        for _, group in ipairs(groups) do
            if ManualNotes.IsGroupShown(group.name, group.kind, group.ids) then
                return true
            end
        end
        return false
    end
    local isShown = IsShown()
    return {
        type = "footer",
        state = tostring(isShown),
        buttons = {{
            text = isShown and l10n("Remove from Map") or l10n("Show on Map"),
            icon = JourneyIcon.MAP,
            onClick = function()
                -- Its notes can be gone since the button was shown
                local hides = IsShown()
                -- Once all of them are there, so the small maps of the rows are right, and once for all the groups
                local unfinishedGroups = #groups
                local function OnGroupDone()
                    unfinishedGroups = unfinishedGroups - 1
                    if unfinishedGroups == 0 then
                        onChanged()
                    end
                end
                for _, group in ipairs(groups) do
                    if hides then
                        ManualNotes.HideGroup(group.name, group.kind, group.ids, OnGroupDone)
                    else
                        ManualNotes.ShowGroup(group.name, group.kind, group.ids, OnGroupDone)
                    end
                end
                onChanged()
            end,
        }},
    }
end

---The quests that need the item, without the one it starts, like a letter that is delivered for it, which is listed above
---already. None until what quests need is worked out, the first time the Journey is opened, when the page is shown again.
---@param itemId ItemId
---@param startQuest QuestId?
---@return QuestId[]
local function _GetNeededFor(itemId, startQuest)
    if not JourneyNeededFor.IsBuilt() then
        return {}
    end
    local questIds = {}
    for _, questId in ipairs(JourneyNeededFor.GetQuestIds("item", itemId)) do
        if questId ~= startQuest then table.insert(questIds, questId) end
    end
    return questIds
end

---@param itemId ItemId
---@param onChanged fun() Called after the user changed something the rows show
---@return JourneyDetails.Row[] rows Empty when it isn't in the database
function JourneyItemDetails.GetRows(itemId, onChanged)
    local name = QuestieDB.QueryItemSingle(itemId, "name")
    if not name then
        return {}
    end

    -- Where to get it, or why that isn't listed
    ---@type JourneyDetails.Row[]
    local sourceRows = {}
    local note, footer
    if QuestieCorrections.questItemBlacklist[itemId] then
        note = l10n("This item is blacklisted because it has too many sources")
    else
        local idsByKind = {npc = {}, object = {}}
        local isListed = {npc = {}, object = {}}
        local isAnyListed, isAnyWithoutSpawns = false, false
        for _, source in ipairs(SOURCES) do
            local entries, isSomeWithoutSpawns = _GetEntries(itemId, source, QuestieDB.QueryItemSingle(itemId, source.field))
            isAnyListed = isAnyListed or #entries > 0
            isAnyWithoutSpawns = isAnyWithoutSpawns or isSomeWithoutSpawns
            local entryRows = {}
            for _, entry in ipairs(entries) do
                table.insert(entryRows, _GetSourceRow(source, entry, onChanged))
                if not isListed[source.kind][entry.id] then
                    isListed[source.kind][entry.id] = true
                    table.insert(idsByKind[source.kind], entry.id)
                end
            end
            JourneyDetails.AddSection(sourceRows, l10n(source.caption) .. Questie:Colorize("   " .. #entries, "gray"), entryRows)
        end
        footer = _GetFooter(itemId, idsByKind, onChanged)
        if isAnyWithoutSpawns and not isAnyListed then
            note = l10n("No spawn data available.")
        end
    end

    ---@type JourneyDetails.Row[]
    local rows = {
        {type = "page", text = JourneyNameColors.Item(itemId, name, onChanged), tag = l10n("Item ID") .. l10n(": ") .. itemId},
        {type = "gap", height = 6},
        {type = "itemTooltip", itemId = itemId, icon = QuestieCompat.GetItemIcon(itemId), onClick = function() _OnIconClick(itemId) end},
    }
    -- Below its tooltip, like the card of an NPC says it. Further down it would look like it is about the section above it.
    if note then
        table.insert(rows, {type = "text", text = note})
    end
    local startQuest = QuestieDB.QueryItemSingle(itemId, "startQuest")
    JourneyDetails.AddSection(rows, l10n("Starts this quest"), (JourneyLinks.GetQuestSteps({startQuest})))
    JourneyDetails.AddSection(rows, l10n("Needed for"), (JourneyLinks.GetQuestSteps(_GetNeededFor(itemId, startQuest))))
    for _, row in ipairs(sourceRows) do table.insert(rows, row) end
    JourneyDetails.AddSection(rows, l10n("Contained in"), JourneyLinks.GetItemSteps(QuestieDB.QueryItemSingle(itemId, "itemDrops"), onChanged))
    JourneyDetails.AddSection(rows, l10n("Reward from"), (JourneyLinks.GetQuestSteps(QuestieDB.QueryItemSingle(itemId, "questRewards"))))
    -- QuestieDB's item goes through all its sources, which only the raw data needs
    if JourneyRawData.IsShown() then
        JourneyRawData.AddRows(rows, QuestieDB:GetItem(itemId), QuestieDB.itemKeys)
    end
    if footer then
        table.insert(rows, footer)
    end
    return rows
end

return JourneyItemDetails
