---@class NpcReputationFactions
local NpcReputationFactions = QuestieLoader:CreateModule("NpcReputationFactions")

---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")

local GELKIS = QuestieDB.factionIDs.GELKIS_CLAN_CENTAUR
local MAGRAM = QuestieDB.factionIDs.MAGRAM_CLAN_CENTAUR

---The reputation faction of NPCs the player can no longer attack once Friendly with that faction, see
---QuestieReputation.CanAttackFaction. The NPC data only holds a faction template, and new Forever NPCs not even that,
---so nothing else tells which reputation an NPC belongs to. In the long run this belongs in QuestieDB.
---Source: the "Faction" of each NPC on Wowhead (Forever). NPCs without a reputation faction, like the Kolkar,
---Maraudine and Outcast centaurs, must not be listed.
---@type table<NpcId, FactionId>
NpcReputationFactions.factionByNpcId = {}

-- A nil value in the table below would drop its NPCs without any error. All flavors of QuestieDB load the same
-- enum/factions.lua, so a missing ID means a provider which renamed or removed it. The table stays empty then, which
-- shows every NPC as before, and the first GetFactionId reports it: Questie.Error does not exist yet while this file loads.
local isFactionIdMissing = false

-- Only checked for Era content, which Forever uses. A later expansion needs its own check before it lists NPCs.
if Expansions.Current == Expansions.Era then
    if (not GELKIS) or (not MAGRAM) then
        isFactionIdMissing = true
    else
        -- Yor (10237), Staggon (10238) and the second Gelkis Captive (254825) are left out on purpose: Wowhead shows no
        -- Faction for them.
        NpcReputationFactions.factionByNpcId = {
            [4638] = MAGRAM, -- Magram Scout
            [4639] = MAGRAM, -- Magram Outrunner
            [4640] = MAGRAM, -- Magram Wrangler
            [4641] = MAGRAM, -- Magram Windchaser
            [4642] = MAGRAM, -- Magram Stormer
            [4643] = MAGRAM, -- Magram Pack Runner
            [4644] = MAGRAM, -- Magram Marauder
            [4645] = MAGRAM, -- Magram Mauler
            [4646] = GELKIS, -- Gelkis Outrunner
            [4647] = GELKIS, -- Gelkis Scout
            [4648] = GELKIS, -- Gelkis Stamper
            [4649] = GELKIS, -- Gelkis Windchaser
            [4651] = GELKIS, -- Gelkis Earthcaller
            [4652] = GELKIS, -- Gelkis Mauler
            [4653] = GELKIS, -- Gelkis Marauder
            [4661] = GELKIS, -- Gelkis Rumbler
            [4662] = MAGRAM, -- Magram Bonepaw
            [5601] = MAGRAM, -- Khan Jehn
            [5602] = GELKIS, -- Khan Shaka
            [6068] = MAGRAM, -- Warug's Bodyguard. Wowhead lists the Magram Clan; the NPC data has the all-friendly template 35
            [253272] = MAGRAM, -- Magram Necromancer
            [253274] = MAGRAM, -- Magram Necrokhan
            [253431] = GELKIS, -- Gelkis Captive
            [255238] = MAGRAM, -- Magram Outrunner
            [255560] = MAGRAM, -- Magram Guardian
            [255561] = GELKIS, -- Gelkis Guardian
            [262838] = MAGRAM, -- Magram Marauder
        }
    end
end

---@param npcId NpcId
---@return FactionId? @nil when the NPC belongs to no listed reputation faction
function NpcReputationFactions.GetFactionId(npcId)
    if isFactionIdMissing then
        isFactionIdMissing = false
        Questie.Error("NpcReputationFactions: QuestieDB lacks the faction ID GELKIS_CLAN_CENTAUR or MAGRAM_CLAN_CENTAUR.",
            "Quest items show all NPCs dropping them, also those the player cannot attack.")
    end
    return NpcReputationFactions.factionByNpcId[npcId]
end
