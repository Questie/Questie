-- Classic's world as players travel it (ZoneBorderCorrections). Listed in the TOC files of Vanilla, TBC, Wrath and
-- Forever; Cataclysm reshaped the world. Measured in Forever's player traces (LAZY_TRACKER.md, "Zone borders players
-- cross"): a border is impassable when fewer than 1% of the walks of the quieter of its two zones cross it, with at
-- least 200 to judge by; a link is a route many players take.
-- "Gameplay choice" marks a close call, about 1 to 3% of the walks, where a few players swimming or dropping off a cliff
-- look the same as a route. Those follow how the game is meant to be travelled (decided by David), not the numbers.

---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

ZoneBorderCorrections.AddImpassableBorders({
    -- Eastern Kingdoms
    {1, 11}, -- Dun Morogh - Wetlands
    {1, 51}, -- Dun Morogh - Searing Gorge
    {3, 46}, -- Badlands - Burning Steppes
    {4, 33}, -- Blasted Lands - Stranglethorn Vale
    {4, 41}, -- Blasted Lands - Deadwind Pass
    {11, 1537}, -- Wetlands - Ironforge
    {12, 41}, -- Elwynn Forest - Deadwind Pass
    {12, 46}, -- Elwynn Forest - Burning Steppes
    {33, 41}, -- Stranglethorn Vale - Deadwind Pass
    {36, 47}, -- Alterac Mountains - The Hinterlands
    {36, 85}, -- Alterac Mountains - Tirisfal Glades: gameplay choice, 1.44% of walks, swum across Lordamere Lake
    {41, 44}, -- Deadwind Pass - Redridge Mountains
    {45, 47}, -- Arathi Highlands - The Hinterlands: gameplay choice, 1.85% of walks, no path
    {47, 139}, -- The Hinterlands - Eastern Plaguelands
    {130, 1497}, -- Silverpine Forest - Undercity
    -- Kalimdor
    {14, 16}, -- Durotar - Azshara
    {14, 331}, -- Durotar - Ashenvale
    {16, 618}, -- Azshara - Winterspring
    {16, 1637}, -- Azshara - Orgrimmar
    {148, 361}, -- Darkshore - Felwood
    {148, 493}, -- Darkshore - Moonglade: gameplay choice, 2.90% of walks, at most a drop off a cliff
    {215, 357}, -- Mulgore - Feralas
    {331, 618}, -- Ashenvale - Winterspring
    {357, 1377}, -- Feralas - Silithus
    {400, 490}, -- Thousand Needles - Un'Goro Crater
    {493, 618}, -- Moonglade - Winterspring
})

ZoneBorderCorrections.AddTravelLinks({
    {1519, 1537}, -- Stormwind City - Ironforge: the Deeprun Tram
    {14, 85}, -- Durotar - Tirisfal Glades: zeppelin
    {14, 33}, -- Durotar - Stranglethorn Vale: zeppelin
    {33, 85}, -- Stranglethorn Vale - Tirisfal Glades: zeppelin
    {17, 33}, -- The Barrens - Stranglethorn Vale: boat, Ratchet - Booty Bay
    {11, 15}, -- Wetlands - Dustwallow Marsh: boat, Menethil Harbor - Theramore
    {11, 148}, -- Wetlands - Darkshore: boat, Menethil Harbor - Auberdine
    {141, 148}, -- Teldrassil - Darkshore: boat, Rut'theran Village - Auberdine
    {357, 405}, -- Feralas - Desolace: walked
    {331, 1637}, -- Ashenvale - Orgrimmar: gameplay choice, 1.17% of walks; west out of Orgrimmar over a bridge, north
})

-- Links that lead one way: the second zone is next door to the first only.
ZoneBorderCorrections.AddOneWayLinks({
    -- The Deeprun Tram's stations, a walk from each city. ZoneDB lists the tram among the dungeons, which are far from
    -- outside (a dungeon's quests need a group); the tram's need none. From inside, its entrances are next door anyway.
    {1519, 2257}, -- Stormwind City - Deeprun Tram
    {1537, 2257}, -- Ironforge - Deeprun Tram
})
