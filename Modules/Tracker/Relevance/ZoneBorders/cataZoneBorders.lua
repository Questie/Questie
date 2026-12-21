-- Cataclysm's whole world as players travel it (ZoneBorderCorrections): the old world as Cataclysm left it, Outland,
-- Northrend and Cataclysm's own zones. Listed in the TOC files of Cataclysm and Mists, which load none of the files of
-- the clients before; Mists adds Pandaria in a file of its own. Not measured in player traces: taken from what
-- warcraft.wiki.gg says of Cataclysm (its archived Cataclysm travel guide, patch 4.0.3a's world changes) and from where
-- Questie's Cataclysm data places the portals. Portals that lead one way are listed apart: their destination is next
-- door to where they start only.

---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

ZoneBorderCorrections.AddImpassableBorders({
    -- Kalimdor
    {148, 493}, -- Darkshore - Moonglade: the only way in on foot is Timbermaw Hold, from Felwood and Winterspring
    {357, 1377}, -- Feralas - Silithus: Silithus is only entered on foot from Un'Goro Crater
    {1377, 5034}, -- Silithus - Uldum: Uldum is only entered on foot from Tanaris
    {490, 5034}, -- Un'Goro Crater - Uldum: Uldum is only entered on foot from Tanaris
})

ZoneBorderCorrections.AddTravelLinks({
    -- Eastern Kingdoms
    {1519, 1537}, -- Stormwind City - Ironforge: the Deeprun Tram
    {33, 85}, -- Northern Stranglethorn - Tirisfal Glades: zeppelin, Grom'gol - Undercity
    {85, 3487}, -- Tirisfal Glades - Silvermoon City: Orb of Translocation, Ruins of Lordaeron - Sunfury Spire
    -- Between Eastern Kingdoms and Kalimdor. Orgrimmar's zeppelin towers stand inside the city since Cataclysm.
    {1519, 141}, -- Stormwind City - Teldrassil: boat, Stormwind Harbor - Rut'theran Village
    {11, 15}, -- Wetlands - Dustwallow Marsh: boat, Menethil Harbor - Theramore
    {17, 5287}, -- Northern Barrens - The Cape of Stranglethorn: boat, Ratchet - Booty Bay
    {33, 1637}, -- Northern Stranglethorn - Orgrimmar: zeppelin, Grom'gol
    {85, 1637}, -- Tirisfal Glades - Orgrimmar: zeppelin, Undercity
    -- Kalimdor
    {1637, 1638}, -- Orgrimmar - Thunder Bluff: zeppelin
    {141, 3524}, -- Teldrassil - Azuremyst Isle: boat, Rut'theran Village - Valaar's Berth
    {1657, 3557}, -- Darnassus - The Exodar: portal each way
    -- Outland
    {4, 3483}, -- Blasted Lands - Hellfire Peninsula: the Dark Portal
    -- Northrend
    {1519, 3537}, -- Stormwind City - Borean Tundra: boat, Stormwind Harbor - Valiance Keep
    {11, 495}, -- Wetlands - Howling Fjord: boat, Menethil Harbor - Valgarde
    {1637, 3537}, -- Orgrimmar - Borean Tundra: zeppelin, Warsong Hold
    {85, 495}, -- Tirisfal Glades - Howling Fjord: zeppelin, Undercity - Vengeance Landing
    {65, 3537}, -- Dragonblight - Borean Tundra: turtle boat, Moa'ki Harbor - Unu'pe
    {65, 495}, -- Dragonblight - Howling Fjord: turtle boat, Moa'ki Harbor - Kamagua
    {2817, 4395}, -- Crystalsong Forest - Dalaran: teleport crystal, Violet Stand (after a quest in Dalaran)
    -- Cataclysm's zones, by the portals of the Earthshrines in Stormwind City and Orgrimmar
    {616, 1519}, -- Mount Hyjal - Stormwind City: portal each way (after the zone's opening quest)
    {616, 1637}, -- Mount Hyjal - Orgrimmar: portal each way (after the zone's opening quest)
    {5042, 1519}, -- Deepholm - Stormwind City: portal each way (after the zone's opening quest)
    {5042, 1637}, -- Deepholm - Orgrimmar: portal each way (after the zone's opening quest)
    {4922, 1519}, -- Twilight Highlands - Stormwind City: portal each way (after the zone's opening quests)
    {4922, 1637}, -- Twilight Highlands - Orgrimmar: portal each way (after the zone's opening quests)
    {5389, 1519}, -- Tol Barad Peninsula - Stormwind City: portal each way (level 85)
    {5389, 1637}, -- Tol Barad Peninsula - Orgrimmar: portal each way (level 85)
})

-- Portals that lead one way: the second zone is next door to the first only.
ZoneBorderCorrections.AddOneWayLinks({
    -- The Deeprun Tram's stations, a walk from each city. ZoneDB lists the tram among the dungeons, which are far from
    -- outside (a dungeon's quests need a group); the tram's need none. From inside, its entrances are next door anyway.
    {1519, 2257}, -- Stormwind City - Deeprun Tram
    {1537, 2257}, -- Ironforge - Deeprun Tram
    -- Every capital's portal to the Blasted Lands, for the Dark Portal
    {1519, 4}, -- Stormwind City - Blasted Lands: portal
    {1537, 4}, -- Ironforge - Blasted Lands: portal
    {1657, 4}, -- Darnassus - Blasted Lands: portal
    {3557, 4}, -- The Exodar - Blasted Lands: portal
    {1637, 4}, -- Orgrimmar - Blasted Lands: portal
    {1497, 4}, -- Undercity - Blasted Lands: portal
    {1638, 4}, -- Thunder Bluff - Blasted Lands: portal
    {3487, 4}, -- Silvermoon City - Blasted Lands: portal
    -- Shattrath City and Dalaran back to the capitals
    {3703, 1519}, -- Shattrath City - Stormwind City: portal
    {3703, 1637}, -- Shattrath City - Orgrimmar: portal
    {4395, 1519}, -- Dalaran - Stormwind City: portal
    {4395, 1637}, -- Dalaran - Orgrimmar: portal
    {4395, 440}, -- Dalaran - Tanaris: portal to the Caverns of Time
    -- The Earthshrines' portals into Vashj'ir and Uldum
    {1519, 4815}, -- Stormwind City - Kelp'thar Forest: portal to Vashj'ir (after the zone's opening quest)
    {1637, 4815}, -- Orgrimmar - Kelp'thar Forest: portal to Vashj'ir (after the zone's opening quest)
    {1519, 5034}, -- Stormwind City - Uldum: portal (after reaching Ramkahen)
    {1637, 5034}, -- Orgrimmar - Uldum: portal (after reaching Ramkahen)
})
