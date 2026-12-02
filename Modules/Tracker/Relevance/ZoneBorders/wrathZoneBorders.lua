-- Wrath's own routes (ZoneBorderCorrections), on top of Classic's world and TBC's. Listed in the TOC file of Wrath
-- only; Cataclysm reshaped the world. Not measured: there are no player traces of this client, so each route comes from
-- the Warcraft Wiki and Wowhead's Wrath Classic database. No impassable borders: players fly in Northrend, and no
-- source says a border there has no passage.

---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

ZoneBorderCorrections.AddTravelLinks({
    -- To Northrend
    {1519, 3537}, -- Stormwind City - Borean Tundra: boat, Stormwind Harbor - Valiance Keep (Alliance)
    {11, 495}, -- Wetlands - Howling Fjord: boat, Menethil Harbor - Valgarde (Alliance)
    {14, 3537}, -- Durotar - Borean Tundra: zeppelin, Orgrimmar - Warsong Hold (Horde)
    {85, 495}, -- Tirisfal Glades - Howling Fjord: zeppelin, Undercity - Vengeance Landing (Horde)
    -- Northrend
    {65, 3537}, -- Dragonblight - Borean Tundra: turtle boat, Moa'ki Harbor - Unu'pe
    {65, 495}, -- Dragonblight - Howling Fjord: turtle boat, Moa'ki Harbor - Kamagua
    {2817, 4395}, -- Crystalsong Forest - Dalaran: teleport crystals, Violet Stand - Dalaran, which floats above the forest
    -- The old world
    {1519, 148}, -- Stormwind City - Darkshore: boat, Stormwind Harbor - Auberdine (Alliance), instead of Menethil Harbor's
    {14, 1638}, -- Durotar - Thunder Bluff: zeppelin, Orgrimmar - Thunder Bluff (Horde)
})

-- Patch 3.0.2 replaced the boat from Menethil Harbor to Auberdine with the one from Stormwind Harbor.
ZoneBorderCorrections.RemoveTravelLinks({
    {11, 148}, -- Wetlands - Darkshore
})

-- Dalaran's portals in the Silver Enclave and Sunreaver's Sanctuary lead one way, from Dalaran.
ZoneBorderCorrections.AddOneWayLinks({
    {4395, 1519}, -- Dalaran - Stormwind City: portal (Alliance)
    {4395, 1537}, -- Dalaran - Ironforge: portal (Alliance)
    {4395, 1657}, -- Dalaran - Darnassus: portal (Alliance)
    {4395, 3557}, -- Dalaran - The Exodar: portal (Alliance)
    {4395, 1637}, -- Dalaran - Orgrimmar: portal (Horde)
    {4395, 1497}, -- Dalaran - Undercity: portal (Horde)
    {4395, 1638}, -- Dalaran - Thunder Bluff: portal (Horde)
    {4395, 3487}, -- Dalaran - Silvermoon City: portal (Horde)
    {4395, 3703}, -- Dalaran - Shattrath City: portal
})
