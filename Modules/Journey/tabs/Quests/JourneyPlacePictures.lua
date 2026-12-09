---Pictures for individual places in the Journey tabs.
---@class JourneyPlacePictures
local JourneyPlacePictures = QuestieLoader:CreateModule("JourneyPlacePictures")

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")

local ART = [[Interface\AddOns\Questie\Icons\Journey\]]
local ICONS = [[Interface\Icons\]]

-- Built-in zone and battleground textures. Verify paths against the WoW community listfile.
local ZONE_ICONS = {
    [1] = "achievement_zone_dunmorogh",
    [3] = "achievement_zone_badlands_01",
    [4] = "achievement_zone_blastedlands_01",
    [8] = "achievement_zone_swampsorrows_01",
    [10] = "achievement_zone_duskwood",
    [11] = "achievement_zone_wetlands_01",
    [12] = "achievement_zone_elwynnforest",
    [14] = "achievement_zone_durotar",
    [15] = "achievement_zone_dustwallowmarsh",
    [16] = "achievement_zone_azshara_01",
    [17] = "achievement_zone_barrens_01",
    [28] = "achievement_zone_westernplaguelands_01",
    [33] = "achievement_zone_stranglethorn_01",
    [36] = "achievement_zone_alteracmountains_01",
    [38] = "achievement_zone_lochmodan",
    [40] = "achievement_zone_westfall_01",
    [41] = "achievement_zone_deadwindpass",
    [44] = "achievement_zone_redridgemountains",
    [45] = "achievement_zone_arathihighlands_01",
    [46] = "achievement_zone_burningsteppes_01",
    [47] = "achievement_zone_hinterlands_01",
    [51] = "achievement_zone_searinggorge_01",
    [85] = "achievement_zone_tirisfalglades_01",
    [130] = "achievement_zone_silverpine_01",
    [139] = "achievement_zone_easternplaguelands",
    [141] = "achievement_zone_darnassus",
    [148] = "achievement_zone_darkshore_01",
    [215] = "achievement_zone_mulgore_01",
    [267] = "achievement_zone_hillsbradfoothills",
    [331] = "achievement_zone_ashenvale_01",
    [357] = "achievement_zone_feralas",
    [361] = "achievement_zone_felwood",
    [400] = "achievement_zone_thousandneedles_01",
    [405] = "achievement_zone_desolace",
    [406] = "achievement_zone_stonetalon_01",
    [440] = "achievement_zone_tanaris_01",
    [490] = "achievement_zone_ungorocrater_01",
    [493] = "spell_arcane_teleportmoonglade",
    [616] = 409547, -- Explore Mount Hyjal
    [618] = "achievement_zone_winterspring",
    [1377] = "achievement_zone_silithus_01",
    [2521] = "achievement_dungeon_skywall", -- Map ID used by Forever's Journey data
    [2597] = "achievement_bg_winav",
    [3277] = "achievement_bg_winwsg",
    [3358] = "achievement_bg_winab",
    [3820] = "achievement_bg_wineos",
    [4384] = "achievement_bg_winsoa",
    [4710] = "inv_shield_61", -- Isle of Conquest Victory
    [16593] = "achievement_dungeon_skywall", -- Zephras Isle's native Forever zone icon
    [16606] = "inv_misc_rune_14", -- Darkspear Islands Mark of Honor
}
local CITIES = {
    [1497] = "Undercity", [1519] = "Stormwind", [1537] = "Ironforge",
    [1637] = "Orgrimmar", [1638] = "ThunderBluff", [1657] = "Darnassus",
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

-- Blizzard's Encounter Journal search results use this square in an instance banner.
local JOURNAL_CROP = {43 / 256, 131 / 256, 4 / 128, 92 / 128}

local function _PlacePicture(folder, name)
    return ART .. folder .. "\\" .. name .. ".png"
end

local sorts = QuestieDB.sortKeys
-- Blizzard's calendar uses the top-left 91 pixels of its 128px textures. Center a
-- tighter square on holidays whose start artwork leaves extra space at the bottom.
local function _CalendarPicture(file, visibleHeight)
    local size = visibleHeight or 91
    local left = (91 - size) / 2
    return {file = file, texCoords = {left / 128, (left + size) / 128, 0, size / 128}}
end

-- Blizzard's calendar start textures are also available when the event is out of season.
-- Verified against the Wowhead event records and the WoW file list (Interface/Calendar/Holidays).
local CALENDAR_PICTURES = {
    [sorts.HALLOWS_END] = _CalendarPicture(235462), -- Calendar_HallowsEndStart
    [sorts.DAY_OF_THE_DEAD] = _CalendarPicture(307365), -- Calendar_DayOfTheDeadStart
    [sorts.DARKMOON_FAIRE] = _CalendarPicture(235448), -- Calendar_DarkMoonFaireElwynnStart, for the shared Faire tab
    [sorts.LUNAR_FESTIVAL] = _CalendarPicture(235471), -- Calendar_LunarFestivalStart
    [sorts.MIDSUMMER] = _CalendarPicture(235474), -- Calendar_MidsummerStart
    [sorts.BREWFEST] = _CalendarPicture(235442, 68), -- Calendar_BrewfestStart
    [sorts.NOBLEGARDEN] = _CalendarPicture(235477), -- Calendar_NoblegardenStart
    [sorts.PILGRIMS_BOUNTY] = _CalendarPicture(235465), -- Calendar_HarvestFestivalStart, shared by both holidays
    [sorts.LOVE_IS_IN_THE_AIR] = _CalendarPicture(235468), -- Calendar_LoveInTheAirStart
    [sorts.CHILDRENS_WEEK] = _CalendarPicture(235445, 68), -- Calendar_ChildrensWeekStart
    [sorts.HARVEST_FESTIVAL] = _CalendarPicture(235465), -- Calendar_HarvestFestivalStart
    [sorts.WINTER_VEIL] = _CalendarPicture(235485, 69), -- Calendar_WinterVeilStart
}

---@param areaId AreaId
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetDungeon(areaId)
    local name = DUNGEONS[areaId]
    if name then
        return _PlacePicture("Dungeons", name)
    end
    local uiMapId = ZoneDB:GetUiMapIdByAreaId(areaId)
    local journalId = uiMapId and _G.EJ_GetInstanceForMap and _G.EJ_GetInstanceForMap(uiMapId)
    if journalId and journalId > 0 and _G.EJ_GetInstanceInfo then
        local _, _, _, picture = _G.EJ_GetInstanceInfo(journalId)
        if picture and picture ~= 0 then
            return {file = picture, texCoords = JOURNAL_CROP}
        end
    end
end

---@param areaId AreaId
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetZone(areaId)
    for _ = 1, 6 do
        if not areaId or areaId == 0 then break end
        local city = CITIES[areaId]
        if city then return _PlacePicture("Zones", city) end
        local icon = ZONE_ICONS[areaId]
        if icon then return type(icon) == "number" and icon or ICONS .. icon end
        areaId = ZoneDB:GetParentZoneId(areaId)
    end
end

---@param sortId number
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetEvent(sortId)
    return CALENDAR_PICTURES[sortId]
end
