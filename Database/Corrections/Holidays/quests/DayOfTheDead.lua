local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")

local tinsert = table.insert
local eventQuests = QuestieEvent.eventQuests

-- WotLK quests
tinsert(eventQuests, {"Day of the Dead", 13952}) -- The Grateful Dead -- Human
tinsert(eventQuests, {"Day of the Dead", 14166}) -- The Grateful Dead -- Dalaran
tinsert(eventQuests, {"Day of the Dead", 14167}) -- The Grateful Dead -- Dwarf
tinsert(eventQuests, {"Day of the Dead", 14168}) -- The Grateful Dead -- Gnome
tinsert(eventQuests, {"Day of the Dead", 14169}) -- The Grateful Dead -- Draenei
tinsert(eventQuests, {"Day of the Dead", 14170}) -- The Grateful Dead -- Night Elf
tinsert(eventQuests, {"Day of the Dead", 14171}) -- The Grateful Dead -- Blood Elf
tinsert(eventQuests, {"Day of the Dead", 14172}) -- The Grateful Dead -- Shattrath Aldor
tinsert(eventQuests, {"Day of the Dead", 14173}) -- The Grateful Dead -- Shattrath Scryer
tinsert(eventQuests, {"Day of the Dead", 14174}) -- The Grateful Dead -- Undead
tinsert(eventQuests, {"Day of the Dead", 14175}) -- The Grateful Dead -- Orc
tinsert(eventQuests, {"Day of the Dead", 14176}) -- The Grateful Dead -- Tauren
tinsert(eventQuests, {"Day of the Dead", 14177}) -- The Grateful Dead -- Troll

-- Cata quests
tinsert(eventQuests, {"Day of the Dead", 27841}) -- The Grateful Dead -- Goblin
tinsert(eventQuests, {"Day of the Dead", 27846}) -- The Grateful Dead -- Worgen
