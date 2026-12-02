-- The Burning Crusade's own zones and routes (ZoneBorderCorrections), on top of Classic's world. Listed in the TOC files
-- of TBC and Wrath, where these routes still run; Cataclysm's file has its own. Not measured: there are no player traces of this client. The routes come from TBC Classic travel guides and
-- the wiki. Links between zones that share a border on the map are only added where the crossing is too narrow for the
-- map to be sure to show it. No impassable borders: no source rules out a border this client's map shows.

---@type ZoneBorderCorrections
local ZoneBorderCorrections = QuestieLoader:ImportModule("ZoneBorderCorrections")

ZoneBorderCorrections.AddTravelLinks({
    -- Blood elf lands
    {139, 3433}, -- Eastern Plaguelands - Ghostlands: walked through the Thalassian Pass and the portal at its end
    {1497, 3487}, -- Undercity - Silvermoon City: Orb of Translocation (Horde)
    -- Draenei lands
    {148, 3524}, -- Darkshore - Azuremyst Isle: boat, Auberdine - Valaar's Berth
    -- Outland
    {4, 3483}, -- Blasted Lands - Hellfire Peninsula: the Dark Portal (level 58)
    {3522, 3523}, -- Blade's Edge Mountains - Netherstorm: walked over the Gyro-Plank Bridge
})

-- Shattrath City's portals on the Terrace of Light lead one way, from Shattrath City.
ZoneBorderCorrections.AddOneWayLinks({
    {3703, 1519}, -- Shattrath City - Stormwind City: portal (Alliance)
    {3703, 1537}, -- Shattrath City - Ironforge: portal (Alliance)
    {3703, 1657}, -- Shattrath City - Darnassus: portal (Alliance)
    {3703, 3557}, -- Shattrath City - The Exodar: portal (Alliance)
    {3703, 1637}, -- Shattrath City - Orgrimmar: portal (Horde)
    {3703, 1497}, -- Shattrath City - Undercity: portal (Horde)
    {3703, 1638}, -- Shattrath City - Thunder Bluff: portal (Horde)
    {3703, 3487}, -- Shattrath City - Silvermoon City: portal (Horde)
    {3703, 4080}, -- Shattrath City - Isle of Quel'Danas: portal (once the Shattered Sun Offensive has opened it)
})
