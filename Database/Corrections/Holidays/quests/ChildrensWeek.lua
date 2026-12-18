local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type ContentPhases
local ContentPhases = QuestieLoader:ImportModule("ContentPhases")

local tinsert = table.insert
local eventQuests = QuestieEvent.eventQuests

tinsert(eventQuests, {"Children's Week", 171}) -- A Warden of the Alliance
tinsert(eventQuests, {"Children's Week", 172}) -- Children's Week
tinsert(eventQuests, {"Children's Week", 558}) -- Jaina's Autograph
tinsert(eventQuests, {"Children's Week", 910}) -- Down at the Docks
tinsert(eventQuests, {"Children's Week", 911}) -- Gateway to the Frontier
tinsert(eventQuests, {"Children's Week", 915}) -- You Scream, I Scream...
tinsert(eventQuests, {"Children's Week", 925}) -- Cairne's Hoofprint
tinsert(eventQuests, {"Children's Week", 1468}) -- Children's Week
tinsert(eventQuests, {"Children's Week", 1479}) -- The Bough of the Eternals
tinsert(eventQuests, {"Children's Week", 1558}) -- The Stonewrought Dam
tinsert(eventQuests, {"Children's Week", 1687}) -- Spooky Lighthouse
tinsert(eventQuests, {"Children's Week", 1800}) -- Lordaeron Throne Room
tinsert(eventQuests, {"Children's Week", 4822}) -- You Scream, I Scream...
tinsert(eventQuests, {"Children's Week", 5502}) -- A Warden of the Horde

-- TBC quests
tinsert(eventQuests, {"Children's Week", 10942}) -- Children's Week
tinsert(eventQuests, {"Children's Week", 10943}) -- Children's Week
tinsert(eventQuests, {"Children's Week", 10945}) -- Hch'uu and the Mushroom People
tinsert(eventQuests, {"Children's Week", 10950}) -- Auchindoun and the Ring of Observance
tinsert(eventQuests, {"Children's Week", 10951}) -- A Trip to the Dark Portal
tinsert(eventQuests, {"Children's Week", 10952}) -- A Trip to the Dark Portal
tinsert(eventQuests, {"Children's Week", 10953}) -- Visit the Throne of the Elements
tinsert(eventQuests, {"Children's Week", 10954}) -- Jheel is at Aeris Landing!
tinsert(eventQuests, {"Children's Week", 10956}) -- The Seat of the Naaru
tinsert(eventQuests, {"Children's Week", 10960, nil, nil, nil, nil, Expansions.Current >= Expansions.Wotlk or (Expansions.Current == Expansions.Tbc and ContentPhases.activePhases.TBC >= 5)}) -- When I Grow Up...
tinsert(eventQuests, {"Children's Week", 10962}) -- Time to Visit the Caverns
tinsert(eventQuests, {"Children's Week", 10963}) -- Time to Visit the Caverns
tinsert(eventQuests, {"Children's Week", 10966}) -- Back to the Orphanage
tinsert(eventQuests, {"Children's Week", 10967}) -- Back to the Orphanage
tinsert(eventQuests, {"Children's Week", 10968}) -- Call on the Farseer
tinsert(eventQuests, {"Children's Week", 11975, nil, nil, nil, nil, Expansions.Current == Expansions.Tbc and ContentPhases.activePhases.TBC < 5}) -- Now, When I Grow Up...

-- WotLK quests
tinsert(eventQuests, {"Children's Week", 13926}) -- Little Orphan Roo Of The Oracles
tinsert(eventQuests, {"Children's Week", 13927}) -- Little Orphan Kekek Of The Wolvar
tinsert(eventQuests, {"Children's Week", 13929}) -- The Biggest Tree Ever!
tinsert(eventQuests, {"Children's Week", 13930}) -- Home Of The Bear-Men
tinsert(eventQuests, {"Children's Week", 13933}) -- The Bronze Dragonshrine
tinsert(eventQuests, {"Children's Week", 13934}) -- The Bronze Dragonshrine
tinsert(eventQuests, {"Children's Week", 13937}) -- A Trip To The Wonderworks
tinsert(eventQuests, {"Children's Week", 13938}) -- A Visit To The Wonderworks
tinsert(eventQuests, {"Children's Week", 13950}) -- Playmates!
tinsert(eventQuests, {"Children's Week", 13951}) -- Playmates!
tinsert(eventQuests, {"Children's Week", 13954}) -- The Dragon Queen
tinsert(eventQuests, {"Children's Week", 13955}) -- The Dragon Queen
tinsert(eventQuests, {"Children's Week", 13956}) -- Meeting a Great One
tinsert(eventQuests, {"Children's Week", 13957}) -- The Mighty Hemet Nesingwary
tinsert(eventQuests, {"Children's Week", 13959}) -- Back To The Orphanage
tinsert(eventQuests, {"Children's Week", 13960}) -- Back To The Orphanage

-- Cata quests
--tinsert(eventQuests, {"Children's Week", 28879}) -- Back To The Orphanage -- not available yet in children's week 2024
--tinsert(eventQuests, {"Children's Week", 28880}) -- Back To The Orphanage -- not available yet in children's week 2024
tinsert(eventQuests, {"Children's Week", 29093}) -- Cruisin' the Chasm
tinsert(eventQuests, {"Children's Week", 29106}) -- The Biggest Diamond Ever!
tinsert(eventQuests, {"Children's Week", 29107}) -- Malfurion Has Returned!
tinsert(eventQuests, {"Children's Week", 29117}) -- Let's Go Fly a Kite
tinsert(eventQuests, {"Children's Week", 29119}) -- You Scream, I Scream...
tinsert(eventQuests, {"Children's Week", 29146}) -- Ridin' the Rocketway
tinsert(eventQuests, {"Children's Week", 29167}) -- The Banshee Queen
tinsert(eventQuests, {"Children's Week", 29176}) -- The Fallen Chieftain
tinsert(eventQuests, {"Children's Week", 29190}) -- Let's Go Fly a Kite
tinsert(eventQuests, {"Children's Week", 29191}) -- You Scream, I Scream...
