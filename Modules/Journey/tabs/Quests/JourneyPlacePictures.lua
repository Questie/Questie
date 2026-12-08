---Pictures for individual places in the Journey tabs.
---@class JourneyPlacePictures
local JourneyPlacePictures = QuestieLoader:CreateModule("JourneyPlacePictures")

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")

local ART = [[Interface\AddOns\Questie\Icons\Journey\]]
local ICONS = [[Interface\Icons\]]

-- Zone and battleground pictures shared with Spoken. See Icons/Journey/ARTWORK.md.
local ZONES = {
    [14] = "Durotar", [215] = "Mulgore", [17] = "Barrens", [36] = "AlteracMountains",
    [45] = "ArathiHighlands", [3] = "Badlands", [4] = "BlastedLands", [85] = "TirisfalGlades",
    [130] = "Silverpine", [28] = "WesternPlaguelands", [139] = "EasternPlaguelands",
    [267] = "HillsbradFoothills", [47] = "Hinterlands", [1] = "DunMorogh", [51] = "SearingGorge",
    [46] = "BurningSteppes", [12] = "ElwynnForest", [41] = "DeadwindPass", [10] = "Duskwood",
    [38] = "LochModan", [44] = "RedridgeMountains", [33] = "Stranglethorn", [8] = "SwampOfSorrows",
    [40] = "Westfall", [11] = "Wetlands", [141] = "Teldrassil", [148] = "Darkshore", [331] = "Ashenvale",
    [400] = "ThousandNeedles", [406] = "Stonetalon", [405] = "Desolace", [357] = "Feralas",
    [15] = "DustwallowMarsh", [440] = "Tanaris", [16] = "Azshara", [361] = "Felwood",
    [490] = "UngoroCrater", [493] = "Moonglade", [1377] = "Silithus", [618] = "Winterspring",
    [1519] = "Stormwind", [1637] = "Orgrimmar", [1537] = "Ironforge", [1638] = "ThunderBluff",
    [1657] = "Darnassus", [1497] = "Undercity", [616] = "MountHyjal",
    [16593] = "ZephrasIsle", [16606] = "DarkspearIslands", [16591] = "Riverglades", [16651] = "Shendralas",
}

-- Battleground and instance entries use area IDs, including instances without a UI map on some clients.
local BATTLEGROUNDS = {
    [2597] = "AlteracValley", [3277] = "WarsongGulch", [3358] = "ArathiBasin", [16606] = "DarkspearIslands",
}
local BATTLEGROUND_ICONS = {
    [3820] = "spell_nature_eyeofthestorm", -- Eye of the Storm Mark of Honor
    [4384] = "inv_jewelry_amulet_01", -- Strand of the Ancients Mark of Honor
    [4710] = "inv_jewelry_necklace_27", -- Isle of Conquest Mark of Honor
}
local DUNGEONS = {
    [209] = "ShadowfangKeep", [491] = "RazorfenKraul", [717] = "StormwindStockades", [718] = "WailingCaverns",
    [719] = "BlackfathomDeeps", [721] = "Gnomeregan", [722] = "RazorfenDowns", [796] = "ScarletMonastery",
    [1176] = "ZulFarak", [1337] = "Uldaman", [1417] = "SunkenTemple", [1477] = "SunkenTemple",
    [1581] = "Deadmines", [1583] = "BlackrockSpire", [1584] = "BlackrockDepths", [1585] = "BlackrockDepths",
    [1977] = "ZulGurub", [2017] = "Stratholme", [2057] = "Scholomance", [2100] = "Maraudon",
    [2159] = "OnyxiaEncounter", [2437] = "RagefireChasm", [2557] = "DireMaul", [2677] = "BlackwingLair",
    [2717] = "MoltenCore", [3428] = "AQTemple", [3429] = "AQRuins", [3456] = "Naxxramas",
    [6066] = "Scholomance", [6109] = "ScarletMonastery", [16544] = "Dalaran", [16611] = "RuinsOfLordaeron",
    [16732] = "ExcavationSite", [16919] = "HallOfThanes",
}

local sorts = QuestieDB.sortKeys
-- Blizzard texture names verified via Wowhead's holiday items. They are loaded from the game.
local EVENTS = {
    [sorts.AHN_QIRAJ_WAR] = "inv_hammer_25",
    [sorts.HALLOWS_END] = "inv_misc_food_59",
    [sorts.DAY_OF_THE_DEAD] = "inv_misc_marrigolds_01",
    [sorts.DARKMOON_FAIRE] = "inv_misc_ticket_darkmoon_01",
    [sorts.LUNAR_FESTIVAL] = "inv_misc_elvencoins",
    [sorts.MIDSUMMER] = "inv_summerfest_fireflower",
    [sorts.BREWFEST] = "inv_drink_08",
    [sorts.NOBLEGARDEN] = "achievement_noblegarden_chocolate_egg",
    [sorts.PILGRIMS_BOUNTY] = "inv_misc_herb_07",
    [sorts.LOVE_IS_IN_THE_AIR] = "inv_jewelry_ring_03",
    [sorts.CHILDRENS_WEEK] = "ability_hunter_beastcall",
    [sorts.HARVEST_FESTIVAL] = "inv_misc_horn_03",
    [sorts.WINTER_VEIL] = "inv_misc_plant_03",
}

---@param areaId AreaId
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetDungeon(areaId)
    local name = DUNGEONS[areaId]
    if name then
        return ART .. "Dungeons\\" .. name .. ".tga"
    end
    local uiMapId = ZoneDB:GetUiMapIdByAreaId(areaId)
    local journalId = uiMapId and _G.EJ_GetInstanceForMap and _G.EJ_GetInstanceForMap(uiMapId)
    if journalId and journalId > 0 and _G.EJ_GetInstanceInfo then
        local _, _, _, picture = _G.EJ_GetInstanceInfo(journalId)
        if picture and picture ~= 0 then
            return {file = picture}
        end
    end
end

---@param areaId AreaId
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetZone(areaId)
    local icon = BATTLEGROUND_ICONS[areaId]
    if icon then return ICONS .. icon end
    local name = BATTLEGROUNDS[areaId]
    for _ = 1, 6 do
        if not areaId or areaId == 0 or name then break end
        name = ZONES[areaId]
        if name then break end
        areaId = ZoneDB:GetParentZoneId(areaId)
    end
    return name and ART .. "Zones\\" .. name .. ".tga" or nil
end

---@param sortId number
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetEvent(sortId)
    local name = EVENTS[sortId]
    return name and ICONS .. name or nil
end
