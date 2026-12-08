---@class QuestStartItems
local QuestStartItems = QuestieLoader:CreateModule("QuestStartItems")

--- Quests an NPC only offers while the player carries certain items. The quest DB can't express this: such an item is
--- at most listed as an objective, which says nothing about when the quest is offered.
--- Quest IDs are unique across clients, so the list needs no client check.
---@type table<QuestId, {[1]: ItemId, [2]: number}[]> @questId -> list of {itemId, count}
QuestStartItems.startItems = {
    [91738] = {{247824, 1}}, -- An Apple Treat (Forever): Thunder Applejack, made from a Shiny Red Apple
}

--- Quests an NPC only offers after hidden steps elsewhere, like a gossip option, a note to find and a fight, none of which
--- Questie can see. They are always drawn as unavailable while the player can't have them yet.
---@type table<QuestId, true>
QuestStartItems.hiddenStarts = {
    [95771] = true, -- A Taste of Darkness (Forever): Brother Romulus, a Charred Note, and a passphrase and a fight with Ada Gelhardt
}
