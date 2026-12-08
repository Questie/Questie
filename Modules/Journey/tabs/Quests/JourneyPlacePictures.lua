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
local ZONE_ICONS = {
    [16593] = "achievement_dungeon_skywall", -- Zephras Isle's native Forever zone icon
    [2521] = "achievement_dungeon_skywall", -- Map ID used by Forever's Journey data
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

-- These Finder exports occupy only the top-left of their 64px files. Crop to the
-- same centered 45px square inside the artwork on both the padded and inset variants.
local PADDED_FINDER_ART = {
    AQTemple = true, ArathiBasin = true, BlackfathomDeeps = true, BlackrockSpire = true, BlackwingLair = true,
    Deadmines = true, DireMaul = true, Gnomeregan = true, MoltenCore = true, Naxxramas = true,
    RagefireChasm = true, RazorfenDowns = true, RazorfenKraul = true, StormwindStockades = true, Stratholme = true,
    SunkenTemple = true, Uldaman = true, WailingCaverns = true, WarsongGulch = true, ZulGurub = true,
}
local FINDER_CROP = {3.5 / 64, 48.5 / 64, 1 / 64, 46 / 64}
-- Blizzard's Encounter Journal search results use this square in an instance banner.
local JOURNAL_CROP = {43 / 256, 131 / 256, 4 / 128, 92 / 128}

local function _PlacePicture(folder, name)
    local file = ART .. folder .. "\\" .. name .. ".tga"
    if PADDED_FINDER_ART[name] then
        return {file = file, texCoords = FINDER_CROP}
    end
    return file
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
    local icon = BATTLEGROUND_ICONS[areaId]
    if icon then return ICONS .. icon end
    local name = BATTLEGROUNDS[areaId]
    for _ = 1, 6 do
        if not areaId or areaId == 0 or name then break end
        icon = ZONE_ICONS[areaId]
        if icon then return ICONS .. icon end
        name = ZONES[areaId]
        if name then break end
        areaId = ZoneDB:GetParentZoneId(areaId)
    end
    return name and _PlacePicture("Zones", name) or nil
end

---@param sortId number
---@return JourneyOverviewRows.Picture?
function JourneyPlacePictures.GetEvent(sortId)
    return CALENDAR_PICTURES[sortId]
end
