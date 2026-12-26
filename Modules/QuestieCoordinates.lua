---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class QuestieCoords
local QuestieCoords = QuestieLoader:CreateModule("QuestieCoords");

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local posX = 0;
local posY = 0;

QuestieCoords.updateInterval = 0.5;
-- Placing the functions locally to save time when spamming the updateInterval
local GetBestMapForUnit = C_Map.GetBestMapForUnit;
local GetPlayerMapPosition = C_Map.GetPlayerMapPosition;
local GetCursorPosition = GetCursorPosition;

local GetMinimapZoneText = GetMinimapZoneText;
local IsInInstance = IsInInstance;
local format = format;

local IsAddOnLoaded = QuestieCompat.IsAddOnLoaded


local cachedBorderFrame
local cachedMapTitleText
local cachedMapTitleSetter
local cachedMiniBorderFrame
local cachedMiniWorldMapTitleText
local cachedPrecision
local cachedCoordsFormat

local function _GetMapTitleText()
    local borderFrame = WorldMapFrame.BorderFrame
    if borderFrame == cachedBorderFrame and cachedMapTitleText then
        return cachedMapTitleText, cachedMapTitleSetter
    end
    cachedBorderFrame = borderFrame
    cachedMapTitleText = nil
    cachedMapTitleSetter = nil
    -- Newer clients use PortraitFrameTemplate, where the title is set via SetTitle and is not a direct region
    if borderFrame.SetTitle then
        cachedMapTitleText = borderFrame
        cachedMapTitleSetter = "SetTitle"
        return cachedMapTitleText, cachedMapTitleSetter
    end
    local regions = {borderFrame:GetRegions()}
    for i = 1, #regions do
        if (regions[i].SetText) then
            cachedMapTitleText = regions[i]
            cachedMapTitleSetter = "SetText"
            return cachedMapTitleText, cachedMapTitleSetter
        end
    end
end

local function _GetMiniWorldMapTitleText()
    local miniBorderFrame = WorldMapFrame.MiniBorderFrame
    if (not miniBorderFrame) then
        return nil
    end
    if miniBorderFrame == cachedMiniBorderFrame and cachedMiniWorldMapTitleText then
        return cachedMiniWorldMapTitleText
    end
    cachedMiniBorderFrame = miniBorderFrame
    cachedMiniWorldMapTitleText = nil
    local regions = {miniBorderFrame:GetRegions()}
    for i = 1, #regions do
        if regions[i].SetText then
            cachedMiniWorldMapTitleText = regions[i]
            return cachedMiniWorldMapTitleText
        end
    end
end

function QuestieCoords:WriteCoords()
    if not ((Questie.db.profile.mapCoordinatesEnabled and WorldMapFrame:IsVisible()) or (Questie.db.profile.minimapCoordinatesEnabled and Minimap:IsVisible())) then
        return -- no need to write coords
    end
    local isInInstance, instanceType = IsInInstance()

    if isInInstance and "pvp" ~= instanceType then
        return -- dont write coords in raids
    end

    local position = QuestieCoords.GetPlayerMapPosition()
    if (not position) then
        return
    end

    if position.x ~= 0 and position.y ~= 0 and (position.x ~= QuestieCoords._lastX or position.y ~= QuestieCoords._lastY) then
        QuestieCoords._lastX = position.x
        QuestieCoords._lastY = position.y

        posX = position.x * 100;
        posY = position.y * 100;

        -- if minimap
        if Questie.db.profile.minimapCoordinatesEnabled and Minimap:IsVisible() then
            MinimapZoneText:SetText(format("(%d, %d) ", posX, posY) .. GetMinimapZoneText());
        end
    end
    -- if main map
    if Questie.db.profile.mapCoordinatesEnabled and WorldMapFrame:IsVisible() then
        local mapTitleText, setter = _GetMapTitleText()
        if mapTitleText then
            -- get cursor position
            local curX, curY = GetCursorPosition();

            local canvas = WorldMapFrame:GetCanvas()

            local scale = canvas:GetEffectiveScale();
            curX = curX / scale;
            curY = curY / scale;

            local width = canvas:GetWidth();
            local height = canvas:GetHeight();
            local left = canvas:GetLeft();
            local top = canvas:GetTop();

            curX = (curX - left) / width * 100;
            curY = (top - curY) / height * 100;
            local precision = Questie.db.profile.mapCoordinatePrecision;
            if precision ~= cachedPrecision then
                cachedPrecision = precision;
                local fmt = "%." .. precision .. "f";
                cachedCoordsFormat = "Cursor: " .. fmt .. " X, " .. fmt .. " Y  |  Player: " .. fmt .. " X , " .. fmt .. " Y";
            end

            local worldmapCoordsText = format(cachedCoordsFormat, curX, curY, posX, posY);
            -- Add text to world map
            mapTitleText[setter](mapTitleText, worldmapCoordsText)

            -- Adding text to mini world map
            local miniWorldMapTitleText = _GetMiniWorldMapTitleText()
            if miniWorldMapTitleText then
                miniWorldMapTitleText:SetText(worldmapCoordsText)
            end
        end
    end
end

---@return Coordinates|nil, number | nil
function QuestieCoords.GetPlayerMapPosition()
    local mapID = GetBestMapForUnit("player")
    if (not mapID) then
        return nil, nil
    end

    return GetPlayerMapPosition(mapID, "player"), mapID
end

function QuestieCoords:Initialize()

    -- Do not fight with Coordinates addon
    if IsAddOnLoaded("Coordinates") and ((Questie.db.profile.minimapCoordinatesEnabled) or (Questie.db.profile.mapCoordinatesEnabled)) then
        Questie:Print("|cFFFF0000", l10n("WARNING!"), "|r", l10n("Coordinates addon is enabled and will cause buggy behavior. Disabling global map and mini map coordinates. These can be re-enabled in settings"))
        Questie.db.profile.minimapCoordinatesEnabled = false
        Questie.db.profile.mapCoordinatesEnabled = false
    end

    C_Timer.NewTicker(QuestieCoords.updateInterval, QuestieCoords.Update)
end

function QuestieCoords:Update()
    if (Questie.db.profile.minimapCoordinatesEnabled) or (Questie.db.profile.mapCoordinatesEnabled) then
        QuestieCoords:WriteCoords();
    end
end

function QuestieCoords:ResetMinimapText()
    MinimapZoneText:SetText(GetMinimapZoneText());
end

function QuestieCoords:ResetMapText()
    local mapTitleText, setter = _GetMapTitleText()
    if mapTitleText then
        local title = WORLD_MAP
        if setter == "SetTitle" and (not WorldMapFrame:IsMaximized()) then
            title = MAP_AND_QUEST_LOG
        end
        mapTitleText[setter](mapTitleText, title)
    end
end

function QuestieCoords:ResetMiniWorldMapText()
    local currentMapId = WorldMapFrame:GetMapID();
    if currentMapId then
        local info = C_Map.GetMapInfo(currentMapId);
        local miniWorldMapTitleText = _GetMiniWorldMapTitleText()
        if info and miniWorldMapTitleText then
            miniWorldMapTitleText:SetText(info.name);
        end
    end
end
