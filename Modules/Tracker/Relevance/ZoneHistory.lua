-- Follow the player's route even when another sort is selected. Only stays of at least MIN_STAY_SECONDS count as recent.
---@class ZoneHistory
local ZoneHistory = QuestieLoader:CreateModule("ZoneHistory")

---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")

local MIN_STAY_SECONDS = 90
local FORGET_ZONES_AFTER_SECONDS = 30 * 60
local MIN_TRIP_YARDS = 300
local MAX_RECENT_ZONES = 4

---Saved per character under trackerLazyZones so visits survive the sort rename.
---@class ZoneMemory
---@field zoneId AreaId? Last known zone, held during flights and corpse runs.
---@field takenAt number? Entry time in GetServerTime() seconds.
---@field recentZoneIds AreaId[]? Earlier stays, most recent first.
---@field enteredAt WorldPosition? Position at the border, landing or dungeon entrance.
---@field seenAt number? Last time the route was saved or used, in GetServerTime() seconds.

---@type AreaId?
local playerZoneId
-- The zones the player stayed in before the current one, most recent first.
---@type AreaId[]
local recentZoneIds = {}
-- Server time keeps counting the current stay across a reload or relog.
local zoneTakenAt = 0
-- Fixed for the stay so walking around the zone leaves distant groups in place.
---@type WorldPosition?
local enteredAt
-- The last outdoor position before a loading screen doubles as the dungeon entrance.
---@type WorldPosition?
local lastWorldPosition
-- Restore once on the first zone lookup after login or reload.
local hasRestoredZones = false
-- A flight or teleport breaks the route, even when the destination is in the same zone.
local isOnTrip = false
-- Compare both ends of a loading screen to tell whether the player actually moved.
---@type {x: number?, y: number?, instance: number?, isInInstance: boolean}?
local loadingScreenStart
-- Retry a deferred zone change on the next layout in case the landing or resurrection event comes too early.
local isZoneCheckPending = false

---@type fun()
local onZoneEntered
---@type fun()
local onHistoryChanged

---Keep these callbacks for the session. A zone change clears per-zone state even during a layout.
---Only changes observed by events need a new layout, including trips within the same zone.
---@param enteredZone fun() Called when the zone ID changes, including the first known zone.
---@param historyChanged fun() Called after an event changes the zone or resets the route.
function ZoneHistory.Initialize(enteredZone, historyChanged)
    onZoneEntered = enteredZone
    onHistoryChanged = historyChanged
end

---@return WorldPosition? position Nil where it cannot be read, as in a dungeon.
local function _GetPlayerPosition()
    local x, y, instance = HBD:GetPlayerWorldPosition()
    return x and {x = x, y = y, instance = instance} or nil
end

---Dungeons and the Deeprun Tram have their own maps. Use their entrances for distances to outdoor targets.
---@param zoneId AreaId?
---@return boolean
local function _IsOnWorldMap(zoneId)
    return zoneId ~= nil and (not ZoneDB.IsDungeonZone(zoneId))
end

---Resume a recent route across a reload or short break.
local function _RestoreZones()
    hasRestoredZones = true
    ---@type ZoneMemory
    local memory = Questie.db.char.trackerLazyZones
    if (not memory.zoneId) or GetServerTime() - (memory.seenAt or 0) > FORGET_ZONES_AFTER_SECONDS then
        return
    end

    playerZoneId, zoneTakenAt = memory.zoneId, memory.takenAt
    recentZoneIds = {unpack(memory.recentZoneIds)}
    enteredAt = memory.enteredAt
end

local function _SaveZones()
    ---@type ZoneMemory
    local memory = Questie.db.char.trackerLazyZones
    memory.zoneId, memory.takenAt = playerZoneId, zoneTakenAt
    memory.recentZoneIds = {unpack(recentZoneIds)}
    memory.enteredAt = enteredAt
    memory.seenAt = GetServerTime()
end

---Hold the departure zone during flights and the zone of death during corpse runs.
---Only a change of zone ID triggers onZoneEntered. A trip within the zone still resets the route.
---@return boolean changed Whether the zone or route changed.
local function _RefreshZone()
    if not hasRestoredZones then
        _RestoreZones()
    end

    if UnitOnTaxi("player") then
        isOnTrip = true
        isZoneCheckPending = true
        return false
    elseif UnitIsDeadOrGhost("player") then
        isZoneCheckPending = true
        return false
    end

    -- ZoneDB raises an error for a map it does not know. That must not stop the tracker from drawing.
    local found, zoneId = pcall(QuestiePlayer.GetCurrentZoneId, QuestiePlayer)
    if (not found) or (not zoneId) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[ZoneHistory] The player's zone is unknown", zoneId)
        isZoneCheckPending = true
        return false
    end
    isZoneCheckPending = false

    -- A sub-area with a name of its own, like Blackrock Mountain, belongs to its zone.
    zoneId = ZoneDB:GetParentZoneId(zoneId) or zoneId
    local arrivesFromTrip = isOnTrip
    isOnTrip = false
    if zoneId == playerZoneId and (not arrivesFromTrip) then
        return false
    end

    if arrivesFromTrip then
        recentZoneIds = {}
    elseif playerZoneId and GetServerTime() - zoneTakenAt >= MIN_STAY_SECONDS then
        -- The zone left becomes a recent one, unless the player only passed through.
        for index = #recentZoneIds, 1, -1 do
            if recentZoneIds[index] == playerZoneId or recentZoneIds[index] == zoneId then
                table.remove(recentZoneIds, index)
            end
        end
        table.insert(recentZoneIds, 1, playerZoneId)
        recentZoneIds[MAX_RECENT_ZONES + 1] = nil
    end
    -- The client can report the destination zone a moment late. Restart the stay now so that delay cannot
    -- put the departure zone back into recent history.
    zoneTakenAt = GetServerTime()
    if _IsOnWorldMap(zoneId) then
        enteredAt = _GetPlayerPosition()
    else
        enteredAt = lastWorldPosition
    end

    local changedZone = zoneId ~= playerZoneId
    playerZoneId = zoneId
    _SaveZones()
    if changedZone then
        onZoneEntered()
    end
    return true
end

---Check for a new zone at a border, on takeoff or landing, or on resurrection. Notify the tracker if the route changed.
function ZoneHistory.UpdatePlayerZone()
    if _RefreshZone() then
        onHistoryChanged()
    end
end

---Remember the departure point, which doubles as the entry point when walking into a dungeon.
---Ignore releasing to a graveyard, which also shows a loading screen.
function ZoneHistory.OnLoadingScreenStarted()
    if UnitIsDeadOrGhost("player") then
        loadingScreenStart = nil
        return
    end
    local x, y, instance = HBD:GetPlayerWorldPosition()
    loadingScreenStart = {x = x, y = y, instance = instance, isInInstance = (IsInInstance())}
    if x and _IsOnWorldMap(playerZoneId) then
        lastWorldPosition = {x = x, y = y, instance = instance}
    end
end

---Reset the route after a loading screen that moved the player between continents or at least MIN_TRIP_YARDS.
---Dungeon transitions are local. Login and reload have no matching start event in this UI session.
function ZoneHistory.OnLoadingScreenEnded()
    local start = loadingScreenStart
    loadingScreenStart = nil
    if (not start) or start.isInInstance or IsInInstance() then
        return
    end

    local x, y, instance = HBD:GetPlayerWorldPosition()
    if not (start.x and x) then
        return
    end
    if instance == start.instance and (x - start.x) ^ 2 + (y - start.y) ^ 2 < MIN_TRIP_YARDS ^ 2 then
        return
    end
    isOnTrip = true
    ZoneHistory.UpdatePlayerZone()
end

---Return the route used for this layout and refresh its expiry. A deferred zone change can call onZoneEntered
---here without requesting another layout.
---@return AreaId? zoneId Nil until the first known zone.
---@return AreaId[] recentZoneIds Most recent first. Owned by ZoneHistory, read-only to callers.
---@return WorldPosition? enteredAt World coordinates in yards, or nil until a position is available.
function ZoneHistory.GetForSort()
    if (not playerZoneId) or isZoneCheckPending then
        _RefreshZone()
    end
    Questie.db.char.trackerLazyZones.seenAt = GetServerTime()
    -- Older saves and failed position lookups can leave the entry point missing. Use the first available position.
    if playerZoneId and (not enteredAt) then
        enteredAt = _GetPlayerPosition()
        if enteredAt then
            _SaveZones()
        end
    end
    return playerZoneId, recentZoneIds, enteredAt
end
