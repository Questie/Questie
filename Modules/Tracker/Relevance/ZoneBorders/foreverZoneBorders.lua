-- Forever's own zones and boats (ZoneBorderCorrections), on top of Classic's world. Listed in the TOC file of Forever
-- only. Measured in Forever's player traces; David confirmed the three boats (LAZY_TRACKER.md, "Zone borders players
-- cross"). "Gameplay choice" marks a close call decided by how the game is meant to be travelled, not by the numbers,
-- as in classicZoneBorders.lua.

---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

ZoneBorderCorrections.AddImpassableBorders({
    {357, 16651}, -- Feralas - Shen'dralas: reached from Desolace
    {215, 16651}, -- Mulgore - Shen'dralas: gameplay choice, 1.54% of walks, no way over on the map
    {361, 616}, -- Felwood - Mount Hyjal: reached from Winterspring
})

ZoneBorderCorrections.AddTravelLinks({
    {148, 1519}, -- Darkshore - Stormwind City: boat
    {148, 267}, -- Darkshore - Hillsbrad Foothills: boat
    {440, 16591}, -- Tanaris - Riverglades: boat
})
