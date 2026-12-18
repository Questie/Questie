local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class JourneyData
local JourneyData = QuestieLoader:CreateModule("JourneyData")

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type QuestieJourney
local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")

-- The client doesn't tell raids from dungeons on every version, so the raids that are in l10n.zoneCategoryLookup are listed here.
local RAIDS = {
    [2159] = true, -- Onyxia's Lair (Classic)
    [2677] = true, -- Blackwing Lair (Classic)
    [2717] = true, -- Molten Core (Classic)
    [3428] = true, -- Ahn'Qiraj (Classic)
    [3429] = true, -- Ruins of Ahn'Qiraj (Classic)
    [3456] = true, -- Naxxramas (Classic)
    [3457] = true, -- Karazhan (TBC)
    [3606] = true, -- Hyjal Summit (TBC)
    [3845] = true, -- Tempest Keep (TBC)
    [3959] = true, -- Black Temple (TBC)
    [4075] = true, -- Sunwell Plateau (TBC)
    [4273] = true, -- Ulduar (WotLK)
    [4493] = true, -- The Obsidian Sanctum (WotLK)
    [4500] = true, -- The Eye of Eternity (WotLK)
    [4812] = true, -- Icecrown Citadel (WotLK)
    [4987] = true, -- The Ruby Sanctum (WotLK)
    [5094] = true, -- Blackwing Descent (Cata)
    [5334] = true, -- The Bastion of Twilight (Cata)
    [5600] = true, -- Baradin Hold (Cata)
    [5638] = true, -- Throne of the Four Winds (Cata)
    [5723] = true, -- Firelands (Cata)
    [5892] = true, -- Dragon Soul (Cata)
    [6067] = true, -- Terrace of Endless Spring (MoP)
    [6125] = true, -- Mogu'shan Vaults (MoP)
    [6297] = true, -- Heart of Fear (MoP)
    [6622] = true, -- Throne of Thunder (MoP)
    [6738] = true, -- Siege of Orgrimmar (MoP)
    [16236] = true, -- Scarlet Enclave (SoD, Forever)
    [16597] = true, -- Hyjal Summit (Forever)
    [16871] = true, -- The Barrow Deeps (Forever)
}
-- Season of Discovery turned these dungeons into raids
local SOD_RAIDS = {
    [719] = true, -- Blackfathom Deeps
    [721] = true, -- Gnomeregan
    [1417] = true, -- Sunken Temple
    [1477] = true, -- Sunken Temple
}
-- Zul'Gurub and Zul'Aman are raids until Cataclysm made them dungeons
local RAIDS_BEFORE_CATA = {[1977] = true, [3805] = true}

---@param areaId AreaId
---@return boolean
local function _IsRaid(areaId)
    return RAIDS[areaId] == true or (Questie.IsSoD and SOD_RAIDS[areaId] == true) or (RAIDS_BEFORE_CATA[areaId] == true and Expansions.Current < Expansions.Cata)
end

---Moves the raids out of the dungeon choices into their own group.
---@param zones table<number, table<ZoneOrSort, string>> The dropdown choices by Journey category ID
local function _SplitRaids(zones)
    local keys = QuestieJourney.questCategoryKeys
    local raids = {}
    for areaId, name in pairs(zones[keys.DUNGEONS] or {}) do
        if _IsRaid(areaId) then
            raids[areaId] = name
        end
    end
    if next(raids) then
        for areaId in pairs(raids) do
            zones[keys.DUNGEONS][areaId] = nil
        end
        zones[keys.RAIDS] = raids
    end
end

---Build Journey's quest groups and matching dropdown choices after the database and ZoneDB are initialized.
---QuestieJourney:Initialize stores both results in self.zoneMap and self.zones. Tabs should read those tables,
---not call Build again: every call scans the quest database; this module does not cache results.
---Treat the quest map as read-only: it is ZoneDB's latest generated map, not a copy. The dropdown choices are built anew
---for each call, so the caller owns them (QuestieJourney narrows the class group to the player's class).
---@param yield boolean? @True requires a coroutine managed by ThreadLib; false/nil builds synchronously.
---@return table<ZoneOrSort, table<QuestId, boolean>> zoneMap @Quest ID sets keyed by area ID or negative quest sort.
---@return table<number, table<ZoneOrSort, string>> zones @Localized dropdown labels grouped by Journey category ID.
function JourneyData.Build(yield)
    -- Journey grouping policy, not database corrections: quests keep their original zoneOrSort.
    -- Add [source] = destination here, using ZoneDB.zoneIDs for areas and QuestieDB.sortKeys for sorts.
    -- Sources are final groups after parent-zone grouping and seasonal splitting. Destinations are used
    -- as written; add a l10n.zoneCategoryLookup entry if a new destination needs a dropdown choice.
    -- A redirect moves the source quests into the destination, preserving existing quests without duplicates.
    -- Missing sources do nothing. Redirects apply once: A -> B and B -> C leave A's quests in B, not C.
    local zoneOrSortOverrides = {
        -- Blizzard groups these by race; Journey lists them with the starting zone's quests.
        [QuestieDB.sortKeys.NIGHT_ELF] = ZoneDB.zoneIDs.TELDRASSIL,
    }

    local zoneMap = ZoneDB.GetZonesWithQuests(yield, zoneOrSortOverrides)
    -- Derive dropdowns from this same map so removed sources and newly populated destinations stay in sync.
    local zones = ZoneDB.GetRelevantZones(zoneMap)
    _SplitRaids(zones)
    return zoneMap, zones
end
