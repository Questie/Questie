---@class JourneyData
local JourneyData = QuestieLoader:CreateModule("JourneyData")

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")

-- Raid area IDs are independent of the client map. Keep mixed dungeon
-- areas such as Blackrock Spire in Dungeons, since Journey groups their quests by area.
local RAID_AREAS = {
    [2159] = true, [2677] = true, [2717] = true, [3428] = true, [3429] = true,
    [3456] = true, [3457] = true, [3606] = true, [3607] = true, [3836] = true, [3845] = true,
    [3923] = true, [3959] = true, [4075] = true, [4273] = true, [4493] = true, [4500] = true,
    [4603] = true, [4722] = true, [4812] = true, [4987] = true, [5094] = true, [5334] = true,
    [5600] = true, [5638] = true, [5723] = true, [5892] = true, [6067] = true, [6125] = true,
    [6297] = true, [6622] = true, [6738] = true, [16236] = true, -- Scarlet Enclave
}

---Moves raid choices out of the dungeon category without changing the underlying quest groups.
---@param dungeons table<AreaId, string>?
---@return table<AreaId, string> raids
function JourneyData.SplitRaids(dungeons)
    local raids = {}
    for areaId, name in pairs(dungeons or {}) do
        -- Zul'Gurub and Zul'Aman became five-player dungeons in Cataclysm.
        if RAID_AREAS[areaId] or ((areaId == 1977 or areaId == 3805) and Expansions.Current < Expansions.Cata) then
            raids[areaId] = name
            dungeons[areaId] = nil
        end
    end
    return raids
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
    return zoneMap, ZoneDB.GetRelevantZones(zoneMap)
end
