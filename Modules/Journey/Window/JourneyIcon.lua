---The small icons of the Journey, like the one in front of a quest.
---@class JourneyIcon
local JourneyIcon = QuestieLoader:CreateModule("JourneyIcon")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")

local HEIGHT, WIDTH = 14, 14
local GRAY = 0.75
local LOW_LEVEL_BRIGHTNESS = 0.6

---An icon from one of Blizzard's atlases, shown in gray.
---@class JourneyIcon.GrayAtlas
---@field atlas string
---@field width number
---@field flip boolean? Mirror the atlas horizontally

---One of Questie's icons, shown darker.
---@class JourneyIcon.DarkIcon
---@field name string In Questie.icons
---@field brightness number 1 is as bright as it is

---@alias JourneyIcon.Icon string|number|JourneyIcon.GrayAtlas|JourneyIcon.DarkIcon A string is the path of a texture, a number its file ID

---A crossed-out eye, for a quest that is hidden. Every supported client has it, in two versions that only look the same in
---gray (checked in UiTextureAtlasMember).
---@type JourneyIcon.GrayAtlas
JourneyIcon.HIDDEN = {atlas = "transmog-icon-hidden", width = 17}

---@type table<string, JourneyIcon.DarkIcon>
local lowLevelIcons = {}

-- The arrow of the player on the minimap
JourneyIcon.ARROW = "Interface\\Minimap\\MinimapArrow"
-- A small map, for what puts something on the map
JourneyIcon.MAP = "Interface\\AddOns\\Questie\\Icons\\map_scroll.png"
-- Forever's gold player icon of group frames, which QuestieWorldMap marks the zone of the player with. Saved, because Era and Cata
-- don't have it.
JourneyIcon.HERE = "Interface\\AddOns\\Questie\\Icons\\Journey\\here.png"

---Some Classic clients provide only the atlas or only the standalone icon for a class.
---@param classFile string
---@return string|{atlas: string}
function JourneyIcon.GetClassPicture(classFile)
    local atlas = "classicon-" .. classFile:lower()
    if _G.C_Texture and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(atlas) then return {atlas = atlas} end
    return "Interface\\Icons\\ClassIcon_" .. classFile
end

local raceFallbackFiles = {
    goblin = "Achievement_Goblinhead",
    worgen = "Achievement_Worganhead",
    pandaren = "Achievement_Character_Pandaren_Female",
}

local function _IsSDEnabled()
    local gameRules = _G.C_GameRules
    return gameRules and gameRules.AccountHasSDEnabled and gameRules.AccountHasSDEnabled()
end

local function _IsHordeRace(raceId)
    local characterCreation = _G.C_CharacterCreation
    if characterCreation and characterCreation.GetFactionForRace then
        local name, faction = characterCreation.GetFactionForRace(raceId)
        faction = faction or name
        if faction == "Horde" or faction == "Alliance" then return faction == "Horde" end
    end

    local raceMask = LibQuestieDB and LibQuestieDB.Enum and LibQuestieDB.Enum.raceMaskById
        and LibQuestieDB.Enum.raceMaskById[raceId]
    local hordeMask = QuestieDB and QuestieDB.raceKeys and QuestieDB.raceKeys.ALL_HORDE
    if raceMask and hordeMask then return math.floor(hordeMask / raceMask) % 2 == 1 end

    -- Keep the fallback useful on older clients that do not expose either
    -- faction API. These are the Horde playable race IDs, including Forever.
    return raceId == 2 or raceId == 5 or raceId == 6 or raceId == 8 or raceId == 9
        or raceId == 10 or raceId == 22 or raceId == 26 or raceId == 96
end

local function _ApplyRaceDirection(picture, raceId)
    if _IsSDEnabled() and _IsHordeRace(raceId) and type(picture) == "table" and picture.atlas then
        picture.flip = true
    end
    return picture
end

local function _GetRaceAtlasPicture(race)
    local texture = _G.C_Texture
    if not texture or not texture.GetAtlasInfo then return end

    local isSD = _IsSDEnabled()
    local quality = isSD and "sd" or "hd"
    -- Newer Forever builds publish separate atlas names for the two portrait
    -- sets. Try those explicit names first; this avoids treating the default
    -- (HD) atlas as SD when a client implements GetRaceAtlas without the
    -- optional quality argument.
    local candidates = {
        "raceicon-" .. race .. "-male-" .. quality,
        "raceicon-" .. race .. "-" .. quality .. "-male",
        "raceicon-" .. quality .. "-" .. race .. "-male",
    }
    for _, atlas in ipairs(candidates) do
        if texture.GetAtlasInfo(atlas) then return {atlas = atlas} end
    end

    local getRaceAtlas = _G.GetRaceAtlas
    if not getRaceAtlas then return end
    -- On clients that support it, GetRaceAtlas follows the account's SD/HD
    -- setting when its third argument requests HD artwork.
    local atlas = getRaceAtlas(race, "male", not isSD)
    if atlas and texture.GetAtlasInfo(atlas) then return {atlas = atlas} end
end

local function _GetCharacterCreationRacePicture(raceId, race)
    -- Forever's character-creation atlas is the HD portrait. Use the legacy
    -- race texture for SD, except for Skyborne, which has no SD portrait yet.
    if _IsSDEnabled() and race ~= "skyborne" then return end

    local characterCreation = _G.C_CharacterCreation
    if not characterCreation or not characterCreation.GetRaceDataByID then return end
    local raceData = characterCreation.GetRaceDataByID(raceId)
    local atlases = {}
    if race == "skyborne" then
        local faction = raceId == 95 and "alliance" or raceId == 96 and "horde"
        if faction then atlases[#atlases + 1] = "raceicon-skyborne-male-" .. faction end
        if faction then atlases[#atlases + 1] = "raceicon-skyborne-" .. faction .. "-male" end
    end
    if raceData and raceData.createScreenIconAtlas then
        atlases[#atlases + 1] = raceData.createScreenIconAtlas
    end
    if _G.C_Texture and _G.C_Texture.GetAtlasInfo then
        for _, atlas in ipairs(atlases) do
            if _G.C_Texture.GetAtlasInfo(atlas) then return {atlas = atlas} end
        end
    end
end

---@param raceId number
---@param raceFile string
---@return string|{atlas: string}
function JourneyIcon.GetRacePicture(raceId, raceFile)
    local race = raceFile:lower()
    if race == "scourge" then race = "undead" end
    -- Pandaren has separate IDs for its faction variants but one portrait.
    if raceId == 25 or raceId == 26 then race = "pandaren" end

    local raceAtlasPicture = race ~= "skyborne" and _GetRaceAtlasPicture(race)
    if raceAtlasPicture then return _ApplyRaceDirection(raceAtlasPicture, raceId) end

    local characterCreationPicture = _GetCharacterCreationRacePicture(raceId, race)
    if characterCreationPicture then return _ApplyRaceDirection(characterCreationPicture, raceId) end

    local atlases = {}
    if race == "skyborne" then
        -- Prefer faction-specific Skyborne portraits when a client exposes
        -- them, then fall back to the shared race portrait.
        local faction = raceId == 95 and "alliance" or raceId == 96 and "horde"
        if faction then atlases[#atlases + 1] = "raceicon-skyborne-male-" .. faction end
        if faction then atlases[#atlases + 1] = "raceicon-skyborne-" .. faction .. "-male" end
    end
    atlases[#atlases + 1] = "raceicon-" .. race .. "-male"
    if _G.C_Texture and _G.C_Texture.GetAtlasInfo then
        for _, atlas in ipairs(atlases) do
            if _G.C_Texture.GetAtlasInfo(atlas) then return _ApplyRaceDirection({atlas = atlas}, raceId) end
        end
    end
    return "Interface\\Icons\\" .. (raceFallbackFiles[race] or ("Achievement_Character_" .. race .. "_Male"))
end

---The icon of a quest that is too low level to be worth it. Like Blizzard's for those, TrivialQuests, but a bit brighter.
---@param name string In Questie.icons
---@return JourneyIcon.DarkIcon icon Always the same table, because a row with another one counts as changed
function JourneyIcon.GetLowLevel(name)
    lowLevelIcons[name] = lowLevelIcons[name] or {name = name, brightness = LOW_LEVEL_BRIGHTNESS}
    return lowLevelIcons[name]
end

---@param parent Frame
---@return Texture texture Shows nothing yet
function JourneyIcon.Create(parent)
    return parent:CreateTexture(nil, "ARTWORK")
end

---@param texture Texture It may have shown another icon before
---@param icon JourneyIcon.Icon? Nothing is shown when nil
function JourneyIcon.Set(texture, icon)
    texture:SetShown(icon ~= nil)
    if type(icon) == "table" and icon.atlas then
        texture:SetSize(icon.width or WIDTH, HEIGHT)
        texture:SetAtlas(icon.atlas)
        texture:SetTexCoord(icon.flip and 1 or 0, icon.flip and 0 or 1, 0, 1)
        texture:SetDesaturated(true)
        texture:SetVertexColor(GRAY, GRAY, GRAY)
    else
        local isDark = type(icon) == "table"
        local brightness = isDark and icon.brightness or 1
        texture:SetSize(WIDTH, HEIGHT)
        texture:SetTexture(isDark and Questie.icons[icon.name] or icon)
        texture:SetTexCoord(0, 1, 0, 1) -- The whole image, because an atlas is only a part of one
        texture:SetDesaturated(false)
        texture:SetVertexColor(brightness, brightness, brightness)
    end
end

---@param size number
---@return string text The icon of the player, for where the player is. Without the space around it.
function JourneyIcon.GetHereMarkup(size)
    return "|T" .. JourneyIcon.HERE .. ":" .. size .. ":" .. size .. "|t"
end

---@param icon string|JourneyIcon.DarkIcon
---@return string text The icon, for the start of a text
function JourneyIcon.GetMarkup(icon)
    if type(icon) == "string" then
        return "|T" .. icon .. ":" .. HEIGHT .. "|t "
    end
    local color = math.floor(icon.brightness * 255 + 0.5)
    -- The colors come after the size, the offset, and the part of the image that is shown, which is all of it
    return ("|T%s:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t "):format(Questie.icons[icon.name], HEIGHT, WIDTH, color, color, color)
end

return JourneyIcon
