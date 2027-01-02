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
-- Those of Blizzard's settings, which only Forever has (checked in UiTextureAtlasMember of every client's build)
local EXPANDED_ATLAS, COLLAPSED_ATLAS = "common-button-dropdown-open", "common-button-dropdown-closed"
-- Those of the tracker, which every supported client has (checked in the files of each build)
local EXPANDED_TEXTURE = "Interface\\Buttons\\UI-MinusButton-Up"
local COLLAPSED_TEXTURE = "Interface\\Buttons\\UI-PlusButton-Up"
-- The icons of spells, items and professions have a gray frame in the image. This much of each side cuts it off.
local FRAMED_ICONS, FRAME = "Interface\\Icons\\", 0.07

---An icon from one of Blizzard's atlases, shown in gray.
---@class JourneyIcon.GrayAtlas
---@field atlas string
---@field width number
---@field flip boolean? Mirror the atlas horizontally

---One of Questie's icons, shown darker.
---@class JourneyIcon.DarkIcon
---@field name string In Questie.icons
---@field brightness number 1 is as bright as it is

---@alias JourneyIcon.Picture string|number|JourneyIcon.GrayAtlas|{texture: string, flip: boolean}
---@alias JourneyIcon.Icon JourneyIcon.Picture|JourneyIcon.DarkIcon A string is the path of a texture, a number its file ID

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
-- The swirls of dungeon and raid entrances. Saved, because Forever's are sharper than those of the other clients.
JourneyIcon.DUNGEON = "Interface\\AddOns\\Questie\\Icons\\Journey\\dungeon.png"
JourneyIcon.RAID = "Interface\\AddOns\\Questie\\Icons\\Journey\\raid.png"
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

local function _RaceFaction(raceId)
    local creation = _G.C_CharacterCreation
    if creation and creation.GetFactionForRace then
        local name, faction = creation.GetFactionForRace(raceId)
        if faction == "Horde" or faction == "Alliance" then return faction end
        if name == "Horde" or name == "Alliance" then return name end
    end

    -- Use the active flavor's playable race bits, including those above bit 31.
    local enum = LibQuestieDB.Enum
    local mask = enum and enum.raceMaskById and enum.raceMaskById[raceId]
    if not mask then return end
    local keys = QuestieDB.raceKeys or {}
    local alliance = keys.ALL_ALLIANCE and math.floor(keys.ALL_ALLIANCE / mask) % 2 == 1
    local horde = keys.ALL_HORDE and math.floor(keys.ALL_HORDE / mask) % 2 == 1
    if alliance and not horde then return "Alliance" end
    if horde and not alliance then return "Horde" end
end

-- Several race IDs may use one file name. In that case the creation screen
-- can provide a portrait for the exact ID even when the generic atlas cannot.
local function _SharesRaceFile(raceId, raceFile)
    local info = _G.C_CreatureInfo
    local masks = LibQuestieDB.Enum and LibQuestieDB.Enum.raceMaskById
    if not info or not info.GetRaceInfo or not masks then return false end
    for other in pairs(masks) do
        if other ~= raceId then
            local race = info.GetRaceInfo(other)
            if race and race.clientFileString == raceFile then return true end
        end
    end
    return false
end

local function _RaceAtlas(raceId, raceFile, race, faction, isSD)
    local texture = _G.C_Texture
    if not texture or not texture.GetAtlasInfo then return end
    local quality = isSD and "sd" or "hd"
    local prefix = "raceicon-" .. race
    local atlases = {}
    if faction then
        local side = faction:lower()
        atlases[#atlases + 1] = prefix .. "-male-" .. side
        atlases[#atlases + 1] = prefix .. "-" .. side .. "-male"
        atlases[#atlases + 1] = prefix .. side .. "-male"
    end
    local creationAtlas
    local creation = _G.C_CharacterCreation
    if creation and creation.GetRaceDataByID then
        local data = creation.GetRaceDataByID(raceId)
        creationAtlas = data and data.createScreenIconAtlas
        if creationAtlas and _SharesRaceFile(raceId, raceFile) then
            atlases[#atlases + 1] = creationAtlas
        end
    end
    atlases[#atlases + 1] = prefix .. "-male-" .. quality
    atlases[#atlases + 1] = prefix .. "-" .. quality .. "-male"
    atlases[#atlases + 1] = "raceicon-" .. quality .. "-" .. race .. "-male"
    for _, atlas in ipairs(atlases) do
        if texture.GetAtlasInfo(atlas) then return atlas end
    end
    if _G.GetRaceAtlas then
        local atlas = _G.GetRaceAtlas(race, "male", not isSD)
        if atlas and texture.GetAtlasInfo(atlas) then return atlas end
    end
    -- An ordinary creation-screen portrait is HD even in SD mode.
    if not isSD and creationAtlas and texture.GetAtlasInfo(creationAtlas) then return creationAtlas end
    if texture.GetAtlasInfo(prefix .. "-male") then return prefix .. "-male" end
end

---@param raceId number
---@param raceFile string
---@return JourneyIcon.Picture
function JourneyIcon.GetRacePicture(raceId, raceFile)
    -- Clients can append the faction to a shared race file name.
    local race = raceFile:lower():gsub("alliance$", ""):gsub("horde$", "")
    if race == "scourge" then race = "undead" end
    local faction, isSD = _RaceFaction(raceId), _IsSDEnabled()
    local atlas = _RaceAtlas(raceId, raceFile, race, faction, isSD)
    local flip = isSD and faction == "Horde" or nil
    if atlas then return {atlas = atlas, flip = flip} end
    local file = "Interface\\Icons\\" .. (raceFallbackFiles[race] or ("Achievement_Character_" .. race .. "_Male"))
    if flip then return {texture = file, flip = true} end
    return file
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

---@param texture Texture
---@param picture JourneyIcon.Picture?
function JourneyIcon.SetPicture(texture, picture)
    local descriptor = type(picture) == "table" and picture
    if descriptor and descriptor.atlas then
        -- A reused texture can keep its flipped coordinates when given the same atlas.
        -- SetAtlas supports resetTexCoords in all supported clients' SimpleTextureBaseAPI.
        texture:SetAtlas(descriptor.atlas, false, nil, true)
    else
        local file = descriptor and descriptor.texture or picture
        local cut = type(file) == "string" and file:sub(1, #FRAMED_ICONS) == FRAMED_ICONS and FRAME or 0
        texture:SetTexture(file)
        texture:SetTexCoord(cut, 1 - cut, cut, 1 - cut)
    end
    if descriptor and descriptor.flip then
        -- Swap left and right corners inside the selected atlas region.
        local ulX, ulY, llX, llY, urX, urY, lrX, lrY = texture:GetTexCoord()
        texture:SetTexCoord(urX, urY, lrX, lrY, ulX, ulY, llX, llY)
    end
end

---Shows the plus or minus for something that can be collapsed.
---@param texture Texture
---@param isCollapsed boolean
function JourneyIcon.SetToggle(texture, isCollapsed)
    if C_Texture.GetAtlasInfo(EXPANDED_ATLAS) then
        texture:SetAtlas(isCollapsed and COLLAPSED_ATLAS or EXPANDED_ATLAS)
    else
        texture:SetTexture(isCollapsed and COLLAPSED_TEXTURE or EXPANDED_TEXTURE)
    end
end

---@param texture Texture It may have shown another icon before
---@param icon JourneyIcon.Icon? Nothing is shown when nil
function JourneyIcon.Set(texture, icon)
    texture:SetShown(icon ~= nil)
    if type(icon) == "table" and icon.atlas then
        texture:SetSize(icon.width or WIDTH, HEIGHT)
        JourneyIcon.SetPicture(texture, icon)
        texture:SetDesaturated(true)
        texture:SetVertexColor(GRAY, GRAY, GRAY)
    else
        local isDark = type(icon) == "table" and icon.name
        local brightness = isDark and icon.brightness or 1
        texture:SetSize(WIDTH, HEIGHT)
        JourneyIcon.SetPicture(texture, isDark and Questie.icons[icon.name] or icon)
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
