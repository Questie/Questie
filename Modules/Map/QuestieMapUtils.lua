---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap");
---@type MapIconVisibility
local MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")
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

local iconTypes = LibQuestieDB.Enum and LibQuestieDB.Enum.iconTypes or {}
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

-- Draw order
-- Each kind of icon has a tier: notes lowest, then quest objectives, quest givers, and turn-ins on top.
-- On the world map, Questie's icons are quest pins, so they draw in a block of frame levels of their
-- own just below Blizzard's quest pins: those and the player's arrow stay above them, flight points
-- and other points of interest below. The block is not registered with Blizzard's level manager:
-- inserting a level rewrites the levels above it from addon code, and those tainted values then block
-- Blizzard's quest pins in combat. It lies in the 500 levels Blizzard keeps for world quest pins just
-- below the quest pins. Classic clients draw none; Forever fills that range from its bottom, below the
-- block. Within a tier, an icon lower on its map draws in front. On the minimap, and where the world map
-- gives no block, tiers keep fixed levels from 2016, above patrol paths and far above the minimap's own
-- frames. A grown icon, such as a hovered one, draws in front
-- of the others in its tier, never above a higher tier: its frame keeps its size, so a larger icon,
-- such as a townsfolk note, drawn above a smaller one would keep the cursor from ever reaching it.
local TIERS = DRAW_ORDER_QUEST_COMPLETE + 1
local Y_STEPS = 51 -- One row of levels per two percent of the map's height, 0 to 100.
local TIER_LEVELS = Y_STEPS + 1 -- And one more on top of the tier's rows for a grown icon.
local BLOCK_RANGE = TIERS * TIER_LEVELS
local FIXED_LEVEL = 2016

---The first frame level of Questie's block on the world map, read fresh as other addons can move the
---quest pins. Nil when the block would not clear the patrol paths: Blizzard's manager answers 2000 for
---a level type the client lacks.
---@return number?
local function _BlockStart()
    local levels = WorldMapFrame and WorldMapFrame.GetPinFrameLevelsManager and WorldMapFrame:GetPinFrameLevelsManager()
    if not levels then return nil end
    local start = levels:GetFrameLevelStart("PIN_FRAME_LEVEL_ACTIVE_QUEST") - BLOCK_RANGE
    return start >= FIXED_LEVEL and start or nil
end

---@type table<unknown, true> Icon types without a draw order, each reported once.
local reportedIconTypes = {}

---The icon's tier, 0 to TIERS - 1: notes first, then the quest icons by their icon type's draw order,
---and turn-ins on top.
---@param frame IconFrame
---@param data IconData
---@return number
local function _Tier(frame, data)
    if data.Type == "complete" then return DRAW_ORDER_QUEST_COMPLETE end
    if frame.isManualIcon then return NOTE_DRAW_ORDER end
    local order = DRAW_ORDER_BY_ICON_TYPE[data.Icon]
    if not order then
        -- An icon type QuestieDB added after this list: drawn with the objectives until it is listed.
        if not reportedIconTypes[data.Icon] then
            reportedIconTypes[data.Icon] = true
            Questie.Error("No map draw order for icon type", tostring(data.Icon))
        end
        order = DRAW_ORDER_BY_ICON_NAME.ICON_TYPE_SLAY
    end
    return MAX_DRAW_ORDER_BY_ICON_TYPE + order
end

---Sets the icon's frame level from its tier, its place on its map and whether it is grown. HereBeDragons
---sets the parent frame and strata; the level stays fixed as the parent changes.
---@param frame IconFrame
---@param baseFrameLevel? number @An addon can request a compact range of nine levels.
---@param manualLevel? number @Optional lower base for manual icons.
function QuestieMap.utils.SetDrawOrder(frame, baseFrameLevel, manualLevel)
    local data = frame.data
    -- A pooled icon shows nothing; its next draw sets its level.
    if not data then return end
    local frameLevel
    local tier = _Tier(frame, data)
    local start = not baseFrameLevel and not frame.miniMapIcon and _BlockStart()
    if baseFrameLevel then
        -- Stay within the public API's range even while a highlight grows the icon.
        if frame.isManualIcon then
            frameLevel = (manualLevel or baseFrameLevel) + (DRAW_ORDER_BY_ICON_TYPE[data.Icon] or NOTE_DRAW_ORDER)
        else
            frameLevel = baseFrameLevel + tier
        end
    elseif start then
        local row = frame.pictureScale and Y_STEPS or math.floor(math.min(math.max(frame.y or 0, 0), 100) / 2)
        frameLevel = start + tier * TIER_LEVELS + row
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
