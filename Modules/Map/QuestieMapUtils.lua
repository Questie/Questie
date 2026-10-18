---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap");
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@class QuestieMapUtils
QuestieMap.utils = QuestieMap.utils or {}

-- All the speed we can get is worth it.
local pairs = pairs

-- How far in front each icon type draws among the quest icons, 0 to 3. Every one of QuestieDB's icon
-- types is listed, by name and grouped as QuestieDB groups them: the numbers live in its enum alone,
-- which loads before Questie.
local DRAW_ORDER_BY_ICON_NAME = {
    -- Objective actions
    ICON_TYPE_SLAY = 0,
    ICON_TYPE_LOOT = 0,
    ICON_TYPE_EVENT = 0,
    ICON_TYPE_OBJECT = 0,
    ICON_TYPE_TALK = 0,
    ICON_TYPE_INTERACT = 0,
    ICON_TYPE_MOUNT_UP = 0,

    -- Quest availability, completion and variants
    ICON_TYPE_AVAILABLE = 1,
    ICON_TYPE_AVAILABLE_GRAY = 0,
    ICON_TYPE_COMPLETE = 3,
    ICON_TYPE_GLOW = 0,
    ICON_TYPE_REPEATABLE = 2,
    ICON_TYPE_REPEATABLE_COMPLETE = 3,
    ICON_TYPE_INCOMPLETE = 0,
    ICON_TYPE_EVENTQUEST = 2,
    ICON_TYPE_EVENTQUEST_COMPLETE = 3,
    ICON_TYPE_PVPQUEST = 2,
    ICON_TYPE_PVPQUEST_COMPLETE = 3,

    -- Gathering nodes and treasure
    ICON_TYPE_NODE_FISH = 0,
    ICON_TYPE_NODE_HERB = 0,
    ICON_TYPE_NODE_ORE = 0,
    ICON_TYPE_CHEST = 0,

    -- Runes and pet battles
    ICON_TYPE_SODRUNE = 3,
    ICON_TYPE_PET_BATTLE = 0,
}

-- Notes, such as townsfolk, are drawn from a texture rather than an icon type. They all draw at this
-- order, below every quest icon.
local NOTE_DRAW_ORDER = 0

local iconTypes = LibQuestieDB and LibQuestieDB.Enum and LibQuestieDB.Enum.iconTypes or {}
-- Dungeon quest markers are local to Questie. QuestieDB's enum ends at pet battles.
Questie.ICON_TYPE_DUNGEONQUEST = 25
Questie.ICON_TYPE_DUNGEONQUEST_COMPLETE = 26
---@type table<number, number>
local DRAW_ORDER_BY_ICON_TYPE = {
    [Questie.ICON_TYPE_DUNGEONQUEST] = 2,
    [Questie.ICON_TYPE_DUNGEONQUEST_COMPLETE] = 3,
}
-- One more than the highest draw order, so it also counts them.
local MAX_DRAW_ORDER_BY_ICON_TYPE = 0
for name, order in pairs(DRAW_ORDER_BY_ICON_NAME) do
    if iconTypes[name] then DRAW_ORDER_BY_ICON_TYPE[iconTypes[name]] = order end
    MAX_DRAW_ORDER_BY_ICON_TYPE = math.max(MAX_DRAW_ORDER_BY_ICON_TYPE, order + 1)
end

-- Finishers sit above both the manual and quest icon ranges.
local DRAW_ORDER_QUEST_COMPLETE = 2 * MAX_DRAW_ORDER_BY_ICON_TYPE
-- MapCanvas_PinFrameLevelsManager uses 0–9000 on Era, TBC, Titan, Cata, Mists and Forever.
QuestieMap.utils.MAX_ICON_BASE_FRAME_LEVEL = 9000 - DRAW_ORDER_QUEST_COMPLETE

---Keep manual icons below quest icons and finishers above both, even when an addon moves the whole range.
---@param frame IconFrame
---@param baseFrameLevel? number @Omit for the default world map order and for all minimap icons.
---@param manualLevel? number @Lower base for townsfolk and other manual icons when an addon draws between the two ranges.
function QuestieMap.utils.SetDrawOrder(frame, baseFrameLevel, manualLevel)
    -- The default clears the WorldMapFrame scroll container (around 2000) and sits one level above WaypointMap's lines (2015).
    local frameLevel = (frame.isManualIcon and manualLevel) or baseFrameLevel or 2016

    if frame.data and frame.data.Type == "complete" then
        -- Show quest finishers always infront of other icons.
        frameLevel = frameLevel + DRAW_ORDER_QUEST_COMPLETE
    else
        -- Two levels per tier: its icons', and a grown icon's above them.
        frameLevel = FIXED_LEVEL + tier * 2 + (frame.pictureScale and 1 or 0)
    end

    frame:SetFixedFrameLevel(false)
    frame:SetFrameLevel(frameLevel)
    frame:SetFixedFrameLevel(true) -- Stop framelevel changes when parent changes
end

function QuestieMap.utils.IsExplored(uiMapId, x, y)
    local IsExplored = false
    if uiMapId then
        local exploredAreaIDs = C_MapExplorationInfo.GetExploredAreaIDsAtPosition(uiMapId, CreateVector2D(x / 100, y / 100))
        if exploredAreaIDs then
            IsExplored = true -- Explored
        elseif (uiMapId == 1453) then
            IsExplored = true -- Stormwind
        elseif (uiMapId == 1455) then
            IsExplored = true -- Ironforge
        elseif (uiMapId == 1457) then
            IsExplored = true -- Darnassus
        elseif (uiMapId == 1458) then
            IsExplored = true -- Undercity
        elseif (uiMapId == 1454) then
            IsExplored = true -- Orgrimmar
        elseif (uiMapId == 1456) then
            IsExplored = true -- Thunder Bluff
        end
    end
    return IsExplored
end

function QuestieMap.utils.MapExplorationUpdate()
    for _, frameList in pairs(QuestieMap.questIdFrames) do
        for _, frameName in pairs(frameList) do
            local frame = _G[frameName]
            if (frame and frame.x and frame.y and frame.UiMapID and frame.hidden) then
                if (QuestieMap.utils.IsExplored(frame.UiMapID, frame.x, frame.y) and not frame:ShouldBeHidden()) then
                    frame:FakeShow()
                end
            end
        end
    end
    MapIconVisibility.ShowManualIcons()
end

--- Rescale a single icon
---@param frameRef string|IconFrame @The global name/iconRef of the icon frame, e.g. "QuestieFrame1"
---@param mapScale number? @Scale value for the final size of the Icon
function QuestieMap.utils.RescaleIcon(frameRef, mapScale)
    local frame = frameRef;
    local iconScale = mapScale or 1
    if type(frameRef) == "string" then
        frame = _G[frameRef];
    end
    if frame and frame.data then
        if frame.data.GetIconScale then
            frame.data.IconScale = frame.data:GetIconScale();
            local scale
            if frame.miniMapIcon then
                -- Use globalMiniMapTownsfolkScale for townsfolk icons, globalMiniMapScale for quest icons
                local scaleProfile = frame.isManualIcon and Questie.db.profile.globalMiniMapTownsfolkScale or Questie.db.profile.globalMiniMapScale
                scale = 16 * (frame.data.IconScale or 1) * (scaleProfile or 0.7);
            else
                --? If you ever chanage this logic, make sure you change the logic in DrawQueuedWorldIcon too!
                local scaleProfile = frame.isManualIcon and Questie.db.profile.globalTownsfolkScale or Questie.db.profile.globalScale
                scale = (16 * (frame.data.IconScale or 1) * (scaleProfile or 0.7)) * iconScale;
            end

            if scale > 1 then
                frame:SetSize(scale, scale)
                frame:GlowUpdate()
            end
        else
            Questie.Error("A frame is lacking the GetIconScale function for resizing!", frame.data.Id);
        end
    end
end
