---@class QuestieMap
local QuestieMap = QuestieLoader:CreateModule("QuestieMap");
---@type QuestieMapUtils
QuestieMap.utils = QuestieMap.utils or {}

-------------------------
--Import modules.
-------------------------
---@type QuestieFramePool
local QuestieFramePool = QuestieLoader:ImportModule("QuestieFramePool");
---@type QuestieDBMIntegration
local QuestieDBMIntegration = QuestieLoader:ImportModule("QuestieDBMIntegration");
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib");
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB");
---@type QuestiePartyObjectives
local QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type WeaponMasterSkills
local WeaponMasterSkills = QuestieLoader:ImportModule("WeaponMasterSkills")
---@type Phasing
local Phasing = QuestieLoader:ImportModule("Phasing")
---@type QuestieWaypoints
local QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")
---@type QuestiePolygon
local QuestiePolygon = QuestieLoader:ImportModule("QuestiePolygon")
---@type MapDrawQueue
local MapDrawQueue = QuestieLoader:ImportModule("MapDrawQueue")

QuestieMap.ICON_MAP_TYPE = "MAP";
QuestieMap.ICON_MINIMAP_TYPE = "MINIMAP";

--Useful links.
-- https://github.com/tomrus88/BlizzardInterfaceCode/blob/master/Interface/SharedXML/Pools.lua
-- https://www.townlong-yak.com/framexml/27101/Blizzard_MapCanvas/Blizzard_MapCanvas.lua
-- https://www.townlong-yak.com/framexml/27101/Blizzard_MapCanvas/MapCanvas_DataProviderBase.lua
-- https://www.townlong-yak.com/framexml/27101/Blizzard_MapCanvas/MapCanvas_PinFrameLevelsManager.lua

-- List of frames sorted by quest ID (automatic notes)
-- For details about frame.data see calls to QuestieMap.DrawWorldIcon
---@type table<QuestId, table<string, string>> @Both map and minimap buttons are stored by name, as [name] = name.
QuestieMap.questIdFrames = {}
-- List of frames sorted by NPC/object ID (manual notes)
-- id > 0: NPC
-- id < 0: object
-- E.g. {[-objectId] = {[frameName] = frame, ...}, ...}
-- For details about frame.data see QuestieMap.ShowNPC and QuestieMap.ShowObject
QuestieMap.manualFrames = {}


--Used in my fadelogic.
local fadeOverDistance = 10;
local normalizedValue = 1 / fadeOverDistance; --Opacity / Distance to fade over

---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")
---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

--We should really try and squeeze out all the performance we can, especially in this.
local tostring = tostring;
local tinsert = table.insert;
local pairs = pairs;
local ipairs = ipairs;
local tremove = table.remove;
local tunpack = unpack;
local coYield = coroutine.yield

-- How many frames to unload per coroutine tick.
local TICKS_PER_YIELD = 30
if Questie.IsHardcore then
    -- The addon timing restrictions from the Blizzard watchdog are much higher for HC servers.
    -- Therefore we need a quite low tick rate to make sure we don't get bitten on less performant machines.
    TICKS_PER_YIELD = 1
end


local fadeTicker
local fadeLogicCoroutine

local _MinimapIconSetFade, _MinimapIconFadeLogic


--* TODO: How the frames are handled needs to be reworked, why are we getting them from _G
--Get the frames for a quest, this returns all of the frames
function QuestieMap:GetFramesForQuest(questId)
    local frames = {}
    --If no frames exists or if the quest does not exist we just return an empty list
    if QuestieMap.questIdFrames[questId] then
        for _, name in pairs(QuestieMap.questIdFrames[questId]) do
            if _G[name] then
                frames[name] = _G[name]
            end
        end
    end
    return frames
end

---@param questId QuestId
---@param iconType number?
---@param deferPartyUpdate boolean @Completion schedules its own update after checking the quest is still logged.
local function _UnloadQuestFrames(questId, iconType, deferPartyUpdate)
    assert(coroutine.running(), "UnloadQuestFrames must be called from a coroutine")

    if not iconType then
        QuestiePolygon.RemoveQuest(questId)
    end
    local names = QuestieMap.questIdFrames[questId]
    if not names then return end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieMap] Unloading quest frames for questid:", questId)

    -- Snapshot each checkout. A button can be reused for the same quest while this unload yields.
    ---@type table<string, number> @Frame name to pool generation at the start of this unload.
    local pending = {}
    for key, name in pairs(names) do
        local frame = _G[name]
        -- Drop stale names without unloading a button that now belongs to a different quest.
        if not frame or not frame.data or frame.data.Id ~= questId then
            names[key] = nil
        elseif iconType then
            if frame.data.Icon == iconType then
                pending[name] = frame.poolGeneration
            end
        elseif not (frame.data.ObjectiveData and frame.data.ObjectiveData.IsPartyObjective) then
            -- A party draw can still be appending buttons to the same spawn. Only the party renderer
            -- can retire that draw safely when it rechecks the quest after local cleanup.
            pending[name] = frame.poolGeneration
        elseif not deferPartyUpdate and Questie.db.profile.hideUntrackedQuestsMapIcons then
            -- Turn-in or abandonment clears local tracking. Unchanged party pins keep their buttons
            -- through the scheduled update, so recheck their visibility here.
            if frame:ShouldBeHidden() then
                frame:FakeHide()
            else
                frame:FakeShow()
            end
        end
    end

    local yieldCount = 0
    for name, generation in pairs(pending) do
        -- A reset can replace the whole registry. A redraw can replace just one checkout under the same name.
        if QuestieMap.questIdFrames[questId] ~= names then break end
        local frame = _G[name]
        if names[name] and frame and frame.poolGeneration == generation then
            -- Unload clears frame.data. A special objective can already have a new draw for this same key.
            local data = frame.data
            QuestieFramePool:UnloadFrame(frame)
            -- Remove each name before yielding. Clearing the entire set later would also erase new registrations.
            names[name] = nil
            if not iconType and data and data.AlreadySpawnedId then
                local spawns = data.ObjectiveData.AlreadySpawned
                local spawn = spawns[data.AlreadySpawnedId]
                if spawn and spawn.data == data then
                    spawns[data.AlreadySpawnedId] = nil
                end
            end

            yieldCount = yieldCount + 1
            if yieldCount >= TICKS_PER_YIELD then
                yieldCount = 0
                coYield()
            end
        end
    end

    if not iconType then
        if QuestieMap.questIdFrames[questId] == names and not next(names) then
            QuestieMap.questIdFrames[questId] = nil
        end
        if not deferPartyUpdate then
            QuestiePartyObjectives:ScheduleUpdate(questId)
        end
    end
end

---Release local map and minimap buttons in batches, then let the party renderer recheck which objectives are needed.
---Must run in a coroutine. An explicit icon type still selects matching buttons from either owner and skips the recheck.
---@param questId QuestId
---@param iconType? number @Limit removal to one IconData.Icon value and leave shared spawn records intact.
function QuestieMap:UnloadQuestFrames(questId, iconType)
    _UnloadQuestFrames(questId, iconType, false)
end

---Unload local map and minimap icons in a coroutine. Party objectives share this quest ID and stay visible.
---The completion callback schedules the party update, even if there were no local frames to remove.
---@param questId QuestId
function QuestieMap.UnloadLocalQuestFrames(questId)
    _UnloadQuestFrames(questId, nil, true)
end

--Get the frames for manual note, this returns all of the frames/spawns
---@param id number @The ID of the NPC (>0) or object (<0)
function QuestieMap:GetManualFrames(id, typ)
    typ = typ or "any"
    local frames = {}
    --If no frames exists or if the quest does not exist we just return an empty list
    if QuestieMap.manualFrames[typ] and (QuestieMap.manualFrames[typ][id]) then
        for _, name in pairs(QuestieMap.manualFrames[typ][id]) do
            tinsert(frames, _G[name])
        end
    end
    return frames
end

---@param id number @The ID of the NPC (>0) or object (<0)
function QuestieMap:UnloadManualFrames(id, typ)
    typ = typ or "any"
    if QuestieMap.manualFrames[typ] and (QuestieMap.manualFrames[typ][id]) then
        for _, frame in ipairs(QuestieMap:GetManualFrames(id, typ)) do
            QuestieFramePool:UnloadFrame(frame);
        end
        QuestieMap.manualFrames[typ][id] = nil;
    end
end

function QuestieMap:ResetManualFrames(typ)
    typ = typ or "any"
    if not QuestieMap.manualFrames[typ] then return end
    for id, _ in pairs(QuestieMap.manualFrames[typ]) do
        QuestieMap:UnloadManualFrames(id, typ)
    end
end

-- Rescale all the icons
function QuestieMap:RescaleIcons()
    local mapScale = QuestieMap.GetScaleValue()
    for _, framelist in pairs(QuestieMap.questIdFrames) do
        for _, frameName in pairs(framelist) do
            QuestieMap.utils.RescaleIcon(frameName, mapScale)
        end
    end
    for _, frameTypeList in pairs(QuestieMap.manualFrames) do
        for _, framelist in pairs(frameTypeList) do
            for _, frameName in ipairs(framelist) do
                QuestieMap.utils.RescaleIcon(frameName, mapScale)
            end
        end
    end
end

-- Rescale all Townsfolk icons
function QuestieMap:RescaleTownsfolkIcons()
    local mapScale = QuestieMap.GetScaleValue()
    -- Only rescale manual frames (townsfolk), not quest frames
    for _, frameTypeList in pairs(QuestieMap.manualFrames) do
        for _, framelist in pairs(frameTypeList) do
            for _, frameName in ipairs(framelist) do
                QuestieMap.utils.RescaleIcon(frameName, mapScale)
            end
        end
    end
end

---@type number?
local worldMapIconBaseFrameLevel
---@type number?
local manualIconBaseFrameLevel

---Draws and hover changes must use the same world map overrides.
---@param frame IconFrame
function QuestieMap.SetIconDrawOrder(frame)
    if frame.miniMapIcon then
        QuestieMap.utils.SetDrawOrder(frame)
    else
        QuestieMap.utils.SetDrawOrder(frame, worldMapIconBaseFrameLevel, manualIconBaseFrameLevel)
    end
end

---Apply both bases to registered buttons now and keep them for future world map draws. Minimap draws use the default.
---@param level number? @Nil restores the default draw order.
---@param manualLevel? number @Omit to move townsfolk and other manual icons with the quest range.
---@return boolean @False only when asked to clear an override that was already absent.
function QuestieMap.SetWorldMapIconBaseFrameLevel(level, manualLevel)
    manualLevel = manualLevel or level
    if worldMapIconBaseFrameLevel == level and manualIconBaseFrameLevel == manualLevel then return level ~= nil end

    -- Include off-map buttons. A later projection can show them without another queue draw.
    for frame in HBDPins.EnumerateRegisteredWorldMapIcons() do
        QuestieMap.utils.SetDrawOrder(frame, level, manualLevel)
    end
    worldMapIconBaseFrameLevel = level
    manualIconBaseFrameLevel = manualLevel
    return true
end

-- What drawing one queued icon means. Handed to MapDrawQueue rather than written inside it: the queue's
-- business is ordering and budget, while this is HereBeDragons, icon scale and frame lifecycle, which is
-- QuestieMap's. Named to pair with QueueDraw above - queued on the way in, drawn on the way out. File-scope
-- rather than closures rebuilt per cycle, so a cycle allocates nothing.

---@param drawCall table
---@param scaleValue number
local function DrawQueuedWorldIcon(drawCall, scaleValue)
    local frame = drawCall[2];
    frame.pendingDraw = nil
    HBDPins:AddWorldMapIconMap(tunpack(drawCall));

    --? If you ever chanage this logic, make sure you change the logic in QuestieMap.utils:RescaleIcon function too!
    -- Use globalTownsfolkScale for townsfolk icons, globalScale for quest icons
    local scaleProfile = frame.isManualIcon and Questie.db.profile.globalTownsfolkScale or Questie.db.profile.globalScale
    local size = (16 * (frame.data.IconScale or 1) * (scaleProfile or 0.7)) * scaleValue;
    frame:SetSize(size, size)
    frame:GlowUpdate()

    QuestieMap.SetIconDrawOrder(frame)

    frame._loaded = true
    if frame._needsUnload then
        QuestieFramePool:UnloadFrame(frame)
    end
end

---@param drawCall table
local function DrawQueuedMinimapIcon(drawCall)
    local frame = drawCall[2];
    frame.pendingDraw = nil
    HBDPins:AddMinimapIconMap(tunpack(drawCall));

    QuestieMap.SetIconDrawOrder(frame)

    frame._loaded = true
    if frame._needsUnload then
        QuestieFramePool:UnloadFrame(frame)
    end
end

function QuestieMap:InitializeQueue() -- now called on every loading screen
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieMap] Starting draw queue timer!")
    -- GetScaleValue rather than its result: it reaches through HBD into C_Map and is read once per cycle.
    MapDrawQueue.Start(DrawQueuedWorldIcon, DrawQueuedMinimapIcon, QuestieMap.GetScaleValue)

    -- Minimap fading is a separate subsystem that merely starts in the same place. It has nothing to do with
    -- the draw queue beyond both being work this addon spreads over time.
    if not fadeTicker then
        -- ! Remember to update the distance variable in ProcessShownMinimapIcons if you change the timer
        fadeTicker = C_Timer.NewTicker(0.1, function()
            if fadeLogicCoroutine and coroutine.status(fadeLogicCoroutine) == "suspended" then
                local success, errorMsg = coroutine.resume(fadeLogicCoroutine)
                if (not success) then
                    Questie.Error("Please report on Github or Discord. Minimap pins fade logic coroutine stopped:", errorMsg)
                    fadeLogicCoroutine = nil
                end
            end
        end)
    end
    if not fadeLogicCoroutine then
        fadeLogicCoroutine = coroutine.create(QuestieMap.ProcessShownMinimapIcons)
    end
end

---@return number @A scale value that is based of the map currently open, smaller icons for World and Continent
function QuestieMap.GetScaleValue()
    local mapId = HBDPins.worldmapProvider:GetMap():GetMapID();
    local scaling = 1;
    if C_Map and C_Map.GetAreaInfo then
        local mapInfo = C_Map.GetMapInfo(mapId)
        if (mapInfo.mapType == 0) then --? Cosmic, This is probably not needed but for the sake of completion...
            scaling = 0.85
        elseif (mapInfo.mapType == 1) then -- World
            scaling = 0.85
        elseif (mapInfo.mapType == 2) then -- Continent
            scaling = 0.9
        end
    end
    return scaling
end

function QuestieMap:ProcessShownMinimapIcons()
    --Upvalue the most used functions in here
    local getTime, cYield, getWorldPos = GetTime, coroutine.yield, HBD.GetPlayerWorldPosition

    --Max icons per tick
    local maxCount = 50

    --Local variables defined here instead of in loop
    --saves time because it doesn't need to remake the variables
    local doEdgeUpdate = true
    local playerX, playerY
    local count
    local lastUpdate = getTime()

    local xd, yd
    local totalDistance = 0

    --This coroutine never dies, we want it to keep looping forever
    --yield stops it from being "infinite" and crashing the game
    while true do
        count = 0

        playerX, playerY = getWorldPos()

        --Calculate squared distance
        -- No need for absolute values as these are used only as squared
        xd = (playerX or 0) - (QuestieMap.playerX or 0)
        yd = (playerY or 0) - (QuestieMap.playerY or 0)
        --Instead of math.sqrt we just used the square distance for speed
        totalDistance = totalDistance + (xd * xd + yd * yd)


        --These variables are used inside the fadelogic
        QuestieMap.playerX = playerX
        QuestieMap.playerY = playerY

        -- Only update icons on the edge every 1 seconds
        -- totalDistance is used because sometimes we move so fast that we need to update it more often.
        -- ! Remember to update the distance variable if you change the timer
        if totalDistance > 3 or getTime() - lastUpdate >= 1 then
            doEdgeUpdate = true
            lastUpdate = getTime()
            --print("Dist:", totalDistance)
            totalDistance = 0
        end

        ---@param minimapFrame IconFrame
        for minimapFrame, data in pairs(HBDPins.activeMinimapPins) do
            if minimapFrame.miniMapIcon and ((data.distanceFromMinimapCenter < 1.1) or doEdgeUpdate) then
                if minimapFrame.FadeLogic then
                    minimapFrame:FadeLogic()
                end
                if minimapFrame.GlowUpdate then
                    minimapFrame:GlowUpdate()
                end
            end

            --Never run more than maxCount in a single run
            if count > maxCount then
                cYield()
                if (not HBDPins.activeMinimapPins[minimapFrame]) then
                    -- table has been edited during traversal at critical key. we can't continue iterating over it. stop iteration and start again.
                    Questie.Debug(Questie.DEBUG_DEVELOP,
                        "[QuestieMap:ProcessShownMinimapIcons] FadeLogic loop coroutine: HBDPins.activeMinimapPins doesn't have the key anymore.")
                    -- force reupdate imeadiately
                    totalDistance = 9000
                    break
                end
                count = 0
            else
                count = count + 1
            end
        end
        cYield()
        doEdgeUpdate = false
    end
end

---@class IconFrame
---@field pendingDraw table? HBD arguments until the draw queue registers this button.

function QuestieMap:QueueDraw(drawType, ...)
    local draw = {...}
    draw[2].pendingDraw = draw
    if (drawType == QuestieMap.ICON_MAP_TYPE) then
        MapDrawQueue.PushWorld(draw)
    elseif (drawType == QuestieMap.ICON_MINIMAP_TYPE) then
        MapDrawQueue.PushMinimap(draw)
    end
end

-- A world button and its minimap twin can be at different points in the draw queue.
local function _MoveButton(frame, x, y)
    frame.x, frame.y = x, y
    frame.worldX, frame.worldY = nil, nil -- Minimap distance fade caches the old world position.
    if frame.pendingDraw then
        frame.pendingDraw[4], frame.pendingDraw[5] = x / 100, y / 100
    elseif frame.miniMapIcon then
        HBDPins:AddMinimapIconMap(Questie, frame, frame.UiMapID, x / 100, y / 100, true, Questie.db.profile.floatIconsOnMinimapEdge)
    else
        HBDPins:AddWorldMapIconMap(Questie, frame, frame.UiMapID, x / 100, y / 100, HBD_PINS_WORLDMAP_SHOW_WORLD)
    end
end

---Set the location once for every button representing this objective marker.
---@param frame IconFrame
---@param twin IconFrame? Omit for objects whose minimap icons mark individual spawns.
---@param x number
---@param y number
function QuestieMap.PlaceObjectiveMarker(frame, twin, x, y)
    _MoveButton(frame, x, y)
    if twin and twin.data == frame.data then
        _MoveButton(twin, x, y)
        if QuestieDBMIntegration.private.hudEnabled then QuestieDBMIntegration.RegisterMapIcon(twin, twin) end
    end
end

-- Show NPC on map
-- This function does the same for manualFrames as similar functions in
-- QuestieQuest do for questIdFrames
---@param npcID number @The ID of the NPC
function QuestieMap:ShowNPC(npcID, icon, scale, title, body, disableShiftToRemove, typ, excludeDungeon)
    if type(npcID) ~= "number" then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieMap:ShowNPC] Got <" .. type(npcID) .. "> instead of <number>")
        return
    end
    -- get the NPC data
    local npc = QuestieDB:GetNPC(npcID)
    if (not npc) or (not npc.spawns) then return end

    -- create the icon data
    local data = {}
    data.id = npc.id
    data.Icon = icon or "Interface\\WorldMap\\WorldMapPartyIcon"

    data.GetIconScale = function() return scale or Questie.db.profile.manualScale or 0.7 end
    data.IconScale = data:GetIconScale()
    data.Type = "manual"
    data.spawnType = "monster"
    data.npcData = npc
    data.Name = npc.name
    data.IsObjectiveNote = false
    data.ManualTooltipData = {}
    local baseTitle = title or (npc.name .. " " .. l10n("(") .. l10n("NPC") .. l10n(")"))
    data.ManualTooltipData.Title = WeaponMasterSkills.AppendSkillsToTitle(baseTitle, data.id)
    local level = tostring(npc.minLevel)
    if npc.minLevel ~= npc.maxLevel then
        level = level .. "-" .. tostring(npc.maxLevel)
    end
    if not body then
        -- Without health, which the database no longer has
        body = {{l10n("Level") .. l10n(": "), level}}
        if Questie.db.profile.showNPCIDs.journey then
            table.insert(body, 1, {l10n("ID") .. l10n(": "), tostring(npc.id)})
        end
    end
    data.ManualTooltipData.Body = body
    data.ManualTooltipData.disableShiftToRemove = disableShiftToRemove

    local manualIcons = {}
    -- draw the notes
    for zone, spawns in pairs(npc.spawns) do
        if (zone ~= nil and spawns ~= nil) and ((not excludeDungeon) or (not ZoneDB.IsDungeonZone(zone))) then
            for _, coords in ipairs(spawns) do
                -- instance spawn, draw entrance on map
                local dungeonLocation = ZoneDB:GetDungeonLocation(zone)
                if dungeonLocation ~= nil then
                    for _, value in ipairs(dungeonLocation) do
                        QuestieMap:DrawManualIcon(data, value[1], value[2], value[3], typ)
                    end
                    -- {-1, -1} only says the spawn is somewhere inside, so the entrance is its only icon
                    if coords[1] ~= -1 and coords[2] ~= -1 then
                        manualIcons[zone] = QuestieMap:DrawManualIcon(data, zone, coords[1], coords[2], typ)
                    end
                    -- world spawn
                else
                    manualIcons[zone] = QuestieMap:DrawManualIcon(data, zone, coords[1], coords[2], typ)
                end
            end
        end
    end
    -- draw waypoints
    if npc.waypoints then
        for zone, waypoints in pairs(npc.waypoints) do
            if waypoints[1] and waypoints[1][1] and waypoints[1][1][1] then
                if not manualIcons[zone] then
                    manualIcons[zone] = QuestieMap:DrawManualIcon(data, zone, waypoints[1][1][1], waypoints[1][1][2], typ)
                end
                QuestieMap:DrawWaypoints(manualIcons[zone], "m_" .. npc.id, waypoints, zone)
            end
        end
    end
end

-- Show object on map
-- This function does the same for manualFrames as similar functions in
-- QuestieQuest do for questIdFrames
---@param objectID number
---@param typ string? @The type of manual icon (e.g. "Repair" or "Trade Goods" for townsfolk icons
function QuestieMap:ShowObject(objectID, icon, scale, title, body, disableShiftToRemove, typ)
    if type(objectID) ~= "number" then return end
    -- get the gameobject data
    local object = QuestieDB:GetObject(objectID)
    if not object or not object.spawns then return end

    -- create the icon data
    local data = {}
    -- hack: clean up this code, we shouldnt be using negative indexes
    if typ then
        data.id = object.id
    else
        data.id = -object.id
    end
    data.Icon = icon or "Interface\\WorldMap\\WorldMapPartyIcon"
    data.GetIconScale = function() return scale or Questie.db.profile.manualScale or 0.7 end
    data.IconScale = data:GetIconScale()
    data.Type = "manual"
    data.spawnType = "object"
    data.objectData = object
    data.Name = object.name
    data.IsObjectiveNote = false
    data.ManualTooltipData = {}
    data.ManualTooltipData.Title = title or (object.name .. " " .. l10n("(") .. l10n("Object") .. l10n(")"))
    if not body then
        body = {}
        if Questie.db.profile.showObjectIDs.journey then
            table.insert(body, {"ID:", tostring(object.id)})
        end
    end
    data.ManualTooltipData.Body = body
    data.ManualTooltipData.disableShiftToRemove = disableShiftToRemove

    local manualIcons = {}
    -- draw the notes
    for zone, spawns in pairs(object.spawns) do
        if (zone ~= nil and spawns ~= nil) then
            for _, coords in ipairs(spawns) do
                -- instance spawn, draw entrance on map
                local dungeonLocation = ZoneDB:GetDungeonLocation(zone)
                if dungeonLocation ~= nil then
                    for _, value in ipairs(dungeonLocation) do
                        QuestieMap:DrawManualIcon(data, value[1], value[2], value[3], typ)
                    end
                    -- {-1, -1} only says the spawn is somewhere inside, so the entrance is its only icon
                    if coords[1] ~= -1 and coords[2] ~= -1 then
                        manualIcons[zone] = QuestieMap:DrawManualIcon(data, zone, coords[1], coords[2], typ)
                    end
                    -- world spawn
                else
                    manualIcons[zone] = QuestieMap:DrawManualIcon(data, zone, coords[1], coords[2], typ)
                end
            end
        end
    end
    -- draw waypoints
    if object.waypoints then
        for zone, waypoints in pairs(object.waypoints) do
            if not ZoneDB:GetDungeonLocation(zone) and waypoints[1] and waypoints[1][1] and waypoints[1][1][1] then
                if not manualIcons[zone] then
                    manualIcons[zone] = QuestieMap:DrawManualIcon(data, zone, waypoints[1][1][1], waypoints[1][1][2], typ)
                end
                QuestieMap:DrawWaypoints(manualIcons[zone], "o_" .. object.id, waypoints, zone)
            end
        end
    end
end

-- Draw manually added NPC/object notes
-- TODO: item and custom notes
---@param data table<...> @A table created by the calling function, must contain `id`, `Name`, `GetIconScale()`, and `Type`
---@param areaID number @The zone ID from the raw data
---@param x number @The X coordinate in 0-100 format
---@param y number @The Y coordinate in 0-100 format
---@param typ? string @The type of manual icon (e.g. "Repair" or "Trade Goods" for townsfolk icons
function QuestieMap:DrawManualIcon(data, areaID, x, y, typ)
    if type(data) ~= "table" then
        error("Questie" .. ": AddWorldMapIconMap: must have some data")
    end
    if type(areaID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        error("Questie" .. ": AddWorldMapIconMap: 'AreaID', 'x' and 'y' must be numbers " .. areaID .. " " .. x .. " " .. y)
    end
    if type(data.id) ~= "number" or type(data.id) ~= "number" then
        error("Questie" .. "Data.id must be set to the NPC or object ID!")
    end

    -- this needs to be refactored. Fix the capitalization. Who made this id instead of Id?
    data.Id = data.id

    local uiMapId = ZoneDB:GetUiMapIdByAreaId(areaID)
    if (not uiMapId) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieMap:DrawManualIcon] No UiMapID for areaId:", areaID, tostring(data.Name))
        return nil, nil
    end
    -- set the icon
    local texture = data.Icon or "Interface\\WorldMap\\WorldMapPartyIcon"
    -- Save new zone ID format, used in QuestieFramePool
    -- create a list for all frames belonging to a NPC (id > 0) or an object (id < 0)
    typ = typ or "any"
    if not QuestieMap.manualFrames[typ] then
        QuestieMap.manualFrames[typ] = {}
    end
    if not QuestieMap.manualFrames[typ][data.id] then
        QuestieMap.manualFrames[typ][data.id] = {}
    end

    -- create the map icon
    local icon = QuestieFramePool:GetFrame()
    icon.isManualIcon = true
    icon.manualType = typ
    icon.data = data
    icon.x = x
    icon.y = y
    icon.AreaID = areaID -- used by QuestieFramePool
    icon.UiMapID = uiMapId
    icon.miniMapIcon = false;
    icon.texture:SetTexture(texture)
    icon:SetWidth(16 * (data:GetIconScale() or 0.7))
    icon:SetHeight(16 * (data:GetIconScale() or 0.7))

    -- add the map icon
    QuestieMap:QueueDraw(QuestieMap.ICON_MAP_TYPE, Questie, icon, icon.UiMapID, x / 100, y / 100, HBD_PINS_WORLDMAP_SHOW_WORLD)
    tinsert(QuestieMap.manualFrames[typ][data.id], icon:GetName())

    -- create the minimap icon
    local iconMinimap = QuestieFramePool:GetFrame()
    iconMinimap.isManualIcon = true
    iconMinimap.manualType = typ
    local colorsMinimap = {1, 1, 1}
    if data.IconColor ~= nil and Questie.db.profile.questMinimapObjectiveColors then
        colorsMinimap = data.IconColor
    end
    iconMinimap:SetWidth(16 * ((data:GetIconScale() or 0.7) * (Questie.db.profile.globalMiniMapTownsfolkScale or 0.7)))
    iconMinimap:SetHeight(16 * ((data:GetIconScale() or 0.7) * (Questie.db.profile.globalMiniMapTownsfolkScale or 0.7)))
    iconMinimap.data = data
    iconMinimap.x = x
    iconMinimap.y = y
    iconMinimap.AreaID = areaID -- used by QuestieFramePool
    iconMinimap.UiMapID = uiMapId
    iconMinimap.texture:SetTexture(texture)
    iconMinimap.texture:SetVertexColor(colorsMinimap[1], colorsMinimap[2], colorsMinimap[3], 1);
    iconMinimap.miniMapIcon = true;
    -- Waypoints drawn for the map icon follow this icon's visibility on the minimap.
    icon.minimapTwin = iconMinimap

    if (not iconMinimap.FadeLogic) then
        iconMinimap.SetFade = _MinimapIconSetFade
        iconMinimap.FadeLogic = _MinimapIconFadeLogic
    end

    -- add the minimap icon
    QuestieMap:QueueDraw(QuestieMap.ICON_MINIMAP_TYPE, Questie, iconMinimap, iconMinimap.UiMapID, x / 100, y / 100, true, Questie.db.profile.floatIconsOnMinimapEdge);
    tinsert(QuestieMap.manualFrames[typ][data.id], iconMinimap:GetName())

    -- make sure notes are only shown when they are supposed to
    if (not Questie.db.profile.enabled) then -- TODO: or (not Questie.db.profile.manualNotes)
        icon:FakeHide()
        iconMinimap:FakeHide()
    else
        local isUnexplored = typ ~= "any" and Questie.db.profile.hideUnexploredMapIcons and (not QuestieMap.utils.IsExplored(uiMapId, x, y))
        if isUnexplored or (not Questie.db.profile.enableMapIcons) then
            icon:FakeHide()
        end
        if isUnexplored or (not Questie.db.profile.enableMiniMapIcons) then
            iconMinimap:FakeHide()
        end
    end

    QuestieMap.utils.RescaleIcon(icon)

    -- return the frames in case they need to be stored seperately from QuestieMap.manualFrames
    return icon, iconMinimap;
end

---Queue the requested buttons for drawing. Keep zone percentages on the frames and convert to 0–1 only for HBD.
---Register ordinary HUD markers here. Party draws must first confirm that the whole objective fits.
---Invalid data or an unmappable parent raises an error. A hidden phase or missing map and parent returns two nils.
---@param data IconData @Shared by the map and minimap buttons for this spawn.
---@param areaID AreaId @Source area resolved through ZoneDB.
---@param x number @Horizontal zone percentage from the left.
---@param y number @Vertical zone percentage from the top.
---@param phase? number @Spawn phase checked before borrowing either button.
---@param showFlag? HereBeDragons-Pins-2.0.WorldMapShowFlag @Defaults to showing on continent and world maps.
---@param destination? "map"|"minimap" @Omit for a linked pair. Polygon markers link separately drawn twins.
---@return IconFrame? mapIcon @World map button when the spawn can be drawn.
---@return IconFrame? minimapIcon @Minimap twin returned with mapIcon.
function QuestieMap:DrawWorldIcon(data, areaID, x, y, phase, showFlag, destination)
    if type(data) ~= "table" then
        error("Questie" .. ": AddWorldMapIconMap: must have some data")
    end

    if (not Phasing.IsSpawnVisible(phase)) then
        Questie.Debug(Questie.DEBUG_SPAM, "Skipping invisible phase", phase)
        return nil, nil
    end

    local uiMapId = ZoneDB:GetUiMapIdByAreaId(areaID)
    if (not uiMapId) then
        local parentMapId
        local mapInfo = C_Map.GetMapInfo(areaID)
        if mapInfo then
            parentMapId = mapInfo.parentMapID
        else
            parentMapId = ZoneDB:GetParentZoneId(areaID)
        end

        if (not parentMapId) then
            Questie.Warning("No UiMapID or fitting parentAreaId for areaId : " .. areaID .. " - " .. tostring(data.Name))
            return nil, nil
        else
            areaID = parentMapId
            uiMapId = ZoneDB:GetUiMapIdByAreaId(areaID)
        end
    end

    if (not showFlag) then
        showFlag = HBD_PINS_WORLDMAP_SHOW_WORLD
    end

    if (not uiMapId) then
        --ZoneDB:GetUiMapIdByAreaId
        error("No UiMapID or fitting uiMapId for areaId : " .. areaID .. " - " .. tostring(data.Name))
        return nil, nil
    end

    local floatOnEdge = Questie.db.profile.floatIconsOnMinimapEdge

    if not QuestieMap.questIdFrames[data.Id] then
        QuestieMap.questIdFrames[data.Id] = {}
    end

    ---@type IconFrame?
    local iconMap
    if destination ~= "minimap" then
        iconMap = QuestieFramePool:GetFrame()
        iconMap.data = data
        iconMap.x, iconMap.y = x, y
        iconMap.AreaID, iconMap.UiMapID = areaID, uiMapId
        iconMap.miniMapIcon = false
        iconMap:UpdateTexture(Questie.usedIcons[data.Icon])
        QuestieMap:QueueDraw(QuestieMap.ICON_MAP_TYPE, Questie, iconMap, uiMapId, x / 100, y / 100, showFlag)
        QuestieMap.questIdFrames[data.Id][iconMap:GetName()] = iconMap:GetName()
        if iconMap:ShouldBeHidden() then
            iconMap:FakeHide()
        end
    end

    ---@type IconFrame?
    local iconMinimap
    if destination ~= "map" then
        iconMinimap = QuestieFramePool:GetFrame()
        iconMinimap.data = data
        iconMinimap.x, iconMinimap.y = x, y
        iconMinimap.AreaID, iconMinimap.UiMapID = areaID, uiMapId
        iconMinimap.miniMapIcon = true
        iconMinimap:UpdateTexture(Questie.usedIcons[data.Icon])
        if not iconMinimap.FadeLogic then
            iconMinimap.SetFade = _MinimapIconSetFade
            iconMinimap.FadeLogic = _MinimapIconFadeLogic
        end
        QuestieMap:QueueDraw(QuestieMap.ICON_MINIMAP_TYPE, Questie, iconMinimap, uiMapId, x / 100, y / 100, true, floatOnEdge)
        QuestieMap.questIdFrames[data.Id][iconMinimap:GetName()] = iconMinimap:GetName()
        if iconMinimap:ShouldBeHidden() then
            iconMinimap:FakeHide()
        end
    end

    if iconMap and iconMinimap then
        -- Waypoints drawn for the map icon follow this icon's visibility on the minimap.
        iconMap.minimapTwin = iconMinimap
    end
    -- Party draws register only after the renderer accepts the entire objective.
    if iconMinimap and QuestieDBMIntegration.private.hudEnabled and not (data.ObjectiveData and data.ObjectiveData.IsPartyObjective) then
        QuestieDBMIntegration.RegisterMapIcon(iconMap or iconMinimap, iconMinimap)
    end
    return iconMap, iconMinimap;
end

---Draws an NPC's patrol paths in one zone on the world map and minimap. The paths follow the
---icon: they show while it does, fade with it, and are released when it unloads.
---@param icon IconFrame? World map icon of the NPC in this zone; nothing is drawn without one.
---@param entity string? Whose waypoints these are, as tooltip keys: "m_<npcId>" or "o_<objectId>". Icons
---drawing the same entity's waypoints, such as one per quest of an NPC, draw them once together.
---@param waypoints CoordPair[][] The zone's waypoints, {{{x, y}, ...}, ...} in percentages.
---@param zone AreaId
---@param hostile boolean? The NPC is fought, such as for an objective; its paths take the hostile color.
function QuestieMap:DrawWaypoints(icon, entity, waypoints, zone, hostile)
    if icon and waypoints and waypoints[1] and waypoints[1][1] and waypoints[1][1][1] then -- check that waypoint data actually exists
        QuestieWaypoints.Add(icon, entity, waypoints, zone, hostile)
    end
end

_MinimapIconSetFade = function(self, value)
    if self.lastGlowFade ~= value then
        self.lastGlowFade = value
        self.glowTexture:SetVertexColor(self.glowTexture.r, self.glowTexture.g, self.glowTexture.b, value)
        self.texture:SetVertexColor(self.texture.r, self.texture.g, self.texture.b, value)
    end
end

_MinimapIconFadeLogic = function(self)
    local profile = Questie.db.profile
    if self.miniMapIcon and self.x and self.y and self.UiMapID and HBD and HBD.GetPlayerZonePosition and QuestieLib and QuestieLib.Euclid then
        if (QuestieMap.playerX and QuestieMap.playerY) then
            local x, y
            if (not self.worldX) then
                x, y = HBD:GetWorldCoordinatesFromZone(self.x / 100, self.y / 100, self.UiMapID)
                self.worldX = x
                self.worldY = y
            else
                x = self.worldX
                y = self.worldY
            end
            if (x and y) then
                --Very small value before, hard to work with.
                local distance = QuestieLib.Euclid(QuestieMap.playerX, QuestieMap.playerY, x, y) / 10;

                if (distance > profile.fadeLevel) then
                    local fade = 1 - (math.min(10, (distance - profile.fadeLevel)) * normalizedValue);
                    self:SetFade(fade)
                elseif (distance < profile.fadeOverPlayerDistance) and profile.fadeOverPlayer then
                    local fadeAmount = profile.fadeOverPlayerLevel + distance * (1 - profile.fadeOverPlayerLevel) / profile.fadeOverPlayerDistance
                    if self.faded and fadeAmount > profile.iconFadeLevel then
                        fadeAmount = profile.iconFadeLevel
                    end
                    self:SetFade(fadeAmount)
                else
                    if self.faded then
                        self:SetFade(profile.iconFadeLevel)
                    else
                        self:SetFade(1)
                    end
                end
            end
        else
            if self.faded then
                self:SetFade(profile.iconFadeLevel)
            else
                self:SetFade(1)
            end
        end
    end
end
