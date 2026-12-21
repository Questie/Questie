-- Mists of Pandaria's own routes (ZoneBorderCorrections), on top of Cataclysm's world (cataZoneBorders.lua). Listed in
-- the TOC file of Mists only. Not measured: there are no player traces of this client. Taken from Warcraft Wiki and
-- the portal spawns in QuestieDB's Mists data. Pandaria's mountain walls are left to the map, as no source says which of
-- its borders nobody crosses.

---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

ZoneBorderCorrections.AddTravelLinks({
    {1519, 5785}, -- Stormwind City - The Jade Forest: portal to Paw'don Village and back (after the intro quests)
    {1637, 5785}, -- Orgrimmar - The Jade Forest: portal to Honeydew Village and back (after the intro quests)
    {5842, 6507}, -- Townlong Steppes - Isle of Thunder: portal at the Shado-Pan Garrison and back (after the isle's intro)
})

-- The shrines' portals lead one way, from the Vale of Eternal Blossoms.
ZoneBorderCorrections.AddOneWayLinks({
    -- Shrine of Seven Stars
    {5840, 1519}, -- Vale of Eternal Blossoms - Stormwind City: portal
    {5840, 1537}, -- Vale of Eternal Blossoms - Ironforge: portal
    {5840, 1657}, -- Vale of Eternal Blossoms - Darnassus: portal
    {5840, 3557}, -- Vale of Eternal Blossoms - The Exodar: portal
    -- Shrine of Two Moons
    {5840, 1637}, -- Vale of Eternal Blossoms - Orgrimmar: portal
    {5840, 1497}, -- Vale of Eternal Blossoms - Undercity: portal
    {5840, 1638}, -- Vale of Eternal Blossoms - Thunder Bluff: portal
    {5840, 3487}, -- Vale of Eternal Blossoms - Silvermoon City: portal
    -- Both shrines
    {5840, 3703}, -- Vale of Eternal Blossoms - Shattrath City: portal
    {5840, 4395}, -- Vale of Eternal Blossoms - Dalaran: portal
})
