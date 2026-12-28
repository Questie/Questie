---@class QuestiePartyObjectives : QuestieModule
local QuestiePartyObjectives = QuestieLoader:CreateModule("QuestiePartyObjectives")
---@class QuestiePartyObjectivesPrivate
QuestiePartyObjectives.private = QuestiePartyObjectives.private or {}
-------------------------
--Import modules.
-------------------------
---@type QuestieComms
local QuestieComms = QuestieLoader:ImportModule("QuestieComms")
---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieDBMIntegration
local QuestieDBMIntegration = QuestieLoader:ImportModule("QuestieDBMIntegration")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieFramePool
local QuestieFramePool = QuestieLoader:ImportModule("QuestieFramePool")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
---@type CommsVisibility
local CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type GamepadMapHover
local GamepadMapHover = QuestieLoader:ImportModule("GamepadMapHover")
---@type MapIconTooltip
local MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")

local NOP_FUNCTION = function() end

-- Beyond a 5-man group (party or 5-man dungeon) we stop drawing party objectives, to avoid
-- flooding the map with every raid member's quests.
local MAX_GROUP_SIZE = 5
-- How many quests we redraw per frame when spreading a large refresh across frames.
local CHUNK_SIZE = 10
-- How many icons are unloaded per frame, so clearing many party icons does not stall a single frame.
local ICONS_PER_FRAME = 50

-- The single-character objective types used in the QuestieComms packets, mapped to the
-- full type names used by the drawing pipeline and the database ObjectiveData.
local typeCharToFull = {
    ["m"] = "monster",
    ["o"] = "object",
    ["i"] = "item",
    ["e"] = "event",
}

---@class PartyDrawTarget
---@field type string @Single-character type sent by QuestieComms.
---@field id number? @Fallback target when this client has no matching objective row.

---The same plan drives comparisons and drawing. Tooltips read progress counters directly from QuestieComms.
---@class PartyDrawPlan
---@field known table<ObjectiveIndex, boolean> @All reported rows, including finished rows that control linked extras.
---@field needed table<ObjectiveIndex, PartyDrawTarget> @Targets a visible member needs and the local quest does not draw.
---@field drawSpecials boolean @Whether the party draws extras without a reported row.
---@field enabled boolean @Drawing while objectives are disabled produces no buttons.

---Each party objective table belongs to one draw. PendingRemoval stays set because old buttons can
---still reference this table while a reopened objective is already drawing with a fresh one.
---@class PartyMapObjective : QuestObjective
---@field PartyIndex ObjectiveIndex? @The reported row that owns these pins. Nil for unlinked extras.
---@field PendingRemoval boolean? @The objective has left the draw but its buttons may still be on the map.

---One attempt to draw a quest. The entry itself identifies the attempt across yields.
---Clearing or replacing it invalidates callbacks that still hold the previous entry, even for the same quest ID.
---@class PartyQuestDraw
---@field objectives PartyMapObjective[] @Only adopted objectives. A queued draw still owns its uncommitted buttons.
---@field plan PartyDrawPlan? @Nil when the next update must redraw this quest
---@field iconCount number @One slot per adopted map button. Its minimap twin costs no extra slot.
---@field reserved number @Slots held from the previous draw until its replacement finishes
---@field pending number @Outstanding setup, text load and objective draws

---@type table<QuestId, PartyQuestDraw>
local drawnByQuest = {}
-- Only database rows have a stable target per quest and index. Different peers can report
-- different targets for a missing row, so fallback draws must neither read nor fill this cache.
---@type table<QuestId, table<ObjectiveIndex, table<number|string, SpawnListBase>>>
local spawnListCache = {}
-- The party limit covers all quests, separately from the per-objective limit. Each draw contributes iconCount + reserved.
-- Only this quest can spend its reserved slots while a replacement waits for text or yields between spawns.
local usedSlots = 0
---@type table<QuestId, number> @Smallest rejected objective size, or one when drawing couldn't start
local waiting = {}

---Remember the smallest rejected request. A whole objective may exceed the remaining space even below the limit.
---@param questId QuestId @Must already have an entry in drawnByQuest.
---@param count number @One to start a draw, then the actual map icon count before adoption.
---@return boolean @True queues the quest for reconsideration when capacity returns.
local function _ShouldWaitForSlots(questId, count)
    local entry = drawnByQuest[questId]
    if usedSlots - entry.reserved + count <= Questie.db.profile.partyIconLimit then return false end
    waiting[questId] = math.min(waiting[questId] or count, count)
    return true
end

-- Scheduling state.
---@type table<QuestId, boolean> @Changes awaiting the next batch, including arrivals during the current pass.
local dirtyQuests = {}
---@type ("refresh"|"rebuild")? @A rebuild discards old draws. A refresh checks their plans and ownership.
local pendingRefresh
local updateScheduled = false
local processing = false

-- Forward declarations (these reference each other).
local _ScheduleProcessing, _ProcessQueue

---A queued retry reserves no slots. Check again before releasing any accepted buttons, since another
---draw may have claimed the space during the debounce. _ClearQuest removes the wait with its entry.
---@param questId QuestId
---@return boolean
local function _CanRetry(questId)
    local count = waiting[questId]
    return count ~= nil and drawnByQuest[questId].pending == 0 and usedSlots + count <= Questie.db.profile.partyIconLimit
end

-- A visibility swap can reject the incoming quest before the outgoing quest releases its slots.
-- Keep the wait count and plan until the queue decides whether a redraw is still needed.
local function _RetryWaiting()
    if processing or pendingRefresh or not next(waiting) then return end
    if usedSlots >= Questie.db.profile.partyIconLimit then return end
    for id in pairs(waiting) do
        if _CanRetry(id) then
            dirtyQuests[id] = true
        end
    end
    if next(dirtyQuests) then _ScheduleProcessing() end
end

-- On success or error, let queued packets and blocked quests schedule the next pass.
local function _FinishProcessing()
    processing = false
    _RetryWaiting()
    if pendingRefresh or next(dirtyQuests) then _ScheduleProcessing() end
end

-- The objective needs a non-nil Description or the map icon tooltip skips it entirely
-- (see MapIconTooltip "iconData.ObjectiveData.Description" check). Provider objective text
-- is often empty, so fall back to the target's name.
---@param objType string
---@param objId number
---@return string?
local function _GetObjectiveName(objType, objId)
    if objType == "monster" then
        local npc = QuestieDB:GetNPC(objId)
        return npc and npc.name
    elseif objType == "object" then
        return QuestieDB.QueryObjectSingle(objId, "name")
    elseif objType == "item" then
        local item = QuestieDB:GetItem(objId)
        return item and item.name
    end
end

---@return boolean
local function _ShouldDraw()
    return Questie.db.profile.showPartyQuestObjectives
        and QuestiePlayer:GetGroupType() ~= nil
        and GetNumGroupMembers() <= MAX_GROUP_SIZE
end

---@param name string
---@return boolean @true if the named party member is online
local function _IsPlayerOnline(name)
    -- UnitIsConnected accepts a group member's name (same pattern as QuestieComms:CheckInGroup,
    -- which calls UnitInParty/UnitInRaid by name). Returns falsy for offline or non-group names.
    return UnitIsConnected(name)
end

-- PopulateObjective records map and minimap pairs together. A local unload can recycle either while drawing yields.
---@param objective QuestObjective
---@return number? @Number of map icons, or nil if any pair has lost ownership.
local function _CountOwnedIcons(objective)
    local count = 0
    for _, spawn in pairs(objective.AlreadySpawned) do
        for index, icon in pairs(spawn.mapRefs) do
            local twin = spawn.minimapRefs[index]
            if icon.data ~= spawn.data or not twin or twin.data ~= spawn.data then
                return nil
            end
            count = count + 1
        end
    end
    return count
end

---Local and party draws share QuestieMap.questIdFrames[questId]. A full unload can therefore release either button.
---QuestieFrame.Unload clears data. After reuse only the exact IconData table identifies the original spawn.
---@class PartyObjectiveSpawn
---@field data IconData @Both buttons must still reference this exact table before either is adopted.
---@field mapRefs IconFrame[]
---@field minimapRefs IconFrame[] @Paired by index with mapRefs.

---Release only buttons still owned by the rejected draw. The objective may now point to a different spawn table.
---@param spawns table<number|string, PartyObjectiveSpawn> @Original AlreadySpawned captured before PopulateObjective yielded.
local function _UnloadSpawns(spawns)
    for _, spawn in pairs(spawns) do
        for _, mapIcon in pairs(spawn.mapRefs) do
            if mapIcon.data == spawn.data then
                QuestieFramePool:UnloadFrame(mapIcon)
            end
        end
        for _, minimapIcon in pairs(spawn.minimapRefs) do
            if minimapIcon.data == spawn.data then
                QuestieFramePool:UnloadFrame(minimapIcon)
            end
        end
    end
end

-- Icons waiting to be unloaded, as {icon, data} pairs in the order they were queued.
---@type {[1]: IconFrame, [2]: IconData}[]
local pendingUnloads = {}
local pendingUnloadCount = 0
local nextPendingUnload = 1
local unloadScheduled = false

local _UnloadPendingIcons

local function _ScheduleUnload()
    unloadScheduled = true
    C_Timer.After(0, function()
        unloadScheduled = false
        xpcall(_UnloadPendingIcons, CallErrorHandler)
        -- Also reached when an unload failed, so the queue is retired and the icons behind it still get unloaded
        if nextPendingUnload > pendingUnloadCount then
            pendingUnloads = {}
            pendingUnloadCount = 0
            nextPendingUnload = 1
        else
            _ScheduleUnload()
        end
    end)
end

_UnloadPendingIcons = function()
    local stop = math.min(nextPendingUnload + ICONS_PER_FRAME - 1, pendingUnloadCount)
    while nextPendingUnload <= stop do
        local pending = pendingUnloads[nextPendingUnload]
        nextPendingUnload = nextPendingUnload + 1
        -- Checked now rather than when queued, since the icon may have been recycled in between
        if pending[1].data == pending[2] then
            QuestieFramePool:UnloadFrame(pending[1])
        end
    end
end

-- Remove previously accepted icons in batches so a large roster change cannot stall one frame.
---@param objective PartyMapObjective
---@return integer @Map slots released. The paired minimap buttons cost no slots.
local function _UnloadObjectiveLater(objective)
    -- A retained neighbor's tooltip refreshes before the first unload batch runs.
    objective.PendingRemoval = true
    local count = 0
    for _, spawn in pairs(objective.AlreadySpawned) do
        for _, mapIcon in pairs(spawn.mapRefs) do
            count = count + 1
            pendingUnloadCount = pendingUnloadCount + 1
            pendingUnloads[pendingUnloadCount] = {mapIcon, spawn.data}
        end
        for _, minimapIcon in pairs(spawn.minimapRefs) do
            pendingUnloadCount = pendingUnloadCount + 1
            pendingUnloads[pendingUnloadCount] = {minimapIcon, spawn.data}
        end
    end

    if (not unloadScheduled) and nextPendingUnload <= pendingUnloadCount then
        _ScheduleUnload()
    end
    return count
end

-- A quest-wide unload may also have emptied AlreadySpawned. Compare against what was originally adopted.
---@param entry PartyQuestDraw
---@return boolean
local function _HasAllIcons(entry)
    local shownCount = 0
    for _, objective in pairs(entry.objectives) do
        local count = _CountOwnedIcons(objective)
        if not count then return false end
        shownCount = shownCount + count
    end
    return shownCount == entry.iconCount
end

---Free this draw's slots immediately. Removing its entry invalidates late callbacks before the buttons unload.
---@param questId QuestId
local function _ClearQuest(questId)
    waiting[questId] = nil
    local entry = drawnByQuest[questId]
    if not entry then
        return
    end
    for _, objective in pairs(entry.objectives) do
        _UnloadObjectiveLater(objective)
    end
    usedSlots = usedSlots - entry.iconCount - entry.reserved
    drawnByQuest[questId] = nil
end

---@param objectives table
---@return boolean
local function _AllFinished(objectives)
    if (not objectives[1]) then
        return false
    end
    for _, objective in pairs(objectives) do
        if (not objective.finished) then
            return false
        end
    end
    return true
end

---Collect visible online members' needs. The targets are borrowed from QuestieComms until _SavePlan.
---@param questId QuestId
---@return PartyDrawPlan? @Nil when there are no party objectives to draw.
local function _CollectObjectives(questId)
    local players = QuestieComms.remoteQuestLogs[questId]
    if not players then
        return nil
    end

    -- The local player's own quest draws the objectives they still need, so the party only adds the ones they
    -- finished already. Once their quest is complete it draws none of them anymore.
    local localEntry = QuestLogCache.questLog_DO_NOT_MODIFY[questId] -- DO NOT MODIFY THE RETURNED TABLE
    local localObjectives = localEntry and localEntry.objectives or {}
    -- As in QuestieQuest:UpdateQuest, Forever and sequenced quests keep drawing unlinked specials
    -- until the quest itself is complete, even when every visible objective is finished.
    local localDrawsNothing = localEntry and (localEntry.isComplete == 1 or localEntry.isComplete == -1
        or (not Questie.IsForever and not QuestieCompat.IsQuestSequenced(questId) and _AllFinished(localObjectives)))
    -- Only objectives with ObjectiveData have a runtime objective, which the local quest draws icons for
    local localQuest = localEntry and (not localDrawsNothing) and QuestieDB.GetQuest(questId)
    local localMapped = localQuest and localQuest.Objectives or {}

    -- An objective index is drawn if at least one visible, online party member still needs it.
    -- Offline members disappear until they reconnect, and CommsVisibility can suppress members
    -- who hid or untracked the quest locally. Even finished rows can control linked extras.
    -- Keep their indices to distinguish them from out-of-range links in _DrawQuest.
    ---@type table<ObjectiveIndex, boolean>
    local known = {}
    ---@type table<ObjectiveIndex, PartyDrawTarget>
    local needed = {}
    for playerName, objectives in pairs(players) do
        if _IsPlayerOnline(playerName) and CommsVisibility:ShouldShowPartyObjective(playerName, questId) then
            for objectiveIndex, objective in pairs(objectives) do
                known[objectiveIndex] = true
                local localObjective = localObjectives[objectiveIndex]
                -- An objective the local quest has no row or no objective data for is not drawn by it either
                local drawnByLocalQuest = localEntry and (not localDrawsNothing) and localObjective and (not localObjective.finished)
                    and localMapped[objectiveIndex]
                if (not objective.finished) and (not drawnByLocalQuest) then
                    needed[objectiveIndex] = objective
                end
            end
        end
    end
    if not next(needed) then return nil end

    return {
        known = known,
        needed = needed,
        drawSpecials = (not localEntry) or localDrawsNothing,
        enabled = Questie.db.profile.enableObjectives,
    }
end

---Only retained plans need their own targets. Snapshot them before a draw can yield for objective text
---so later changes to the remote log cannot change the pending draw or its comparison with the next packet.
---@param entry PartyQuestDraw
---@param plan PartyDrawPlan @Takes ownership of this update's plan.
local function _SavePlan(entry, plan)
    for index, target in pairs(plan.needed) do
        plan.needed[index] = {type = target.type, id = target.id}
    end
    entry.plan = plan
end

---Start a replacement after _ClearQuest. Standard objectives wait for client text while specials can draw immediately.
---@param questId QuestId
---@param plan PartyDrawPlan
---@param reserved number @Slots carried over from this quest's previous draw.
local function _DrawQuest(questId, plan, reserved)
    local quest = QuestieDB.GetQuest(questId)
    if not (quest and quest.ObjectiveData) then
        return
    end
    if not quest.Color then
        quest.Color = QuestieLib:ColorWheel()
    end

    -- ThreadLib starts draws on a later frame. Publish first so leaving the group invalidates even a draw
    -- that has not started yet. Otherwise it can leave buttons behind after Clear has finished.
    -- Setup and text loading each hold one pending task. Both can schedule more draws.
    ---@type PartyQuestDraw
    local entry = {objectives = {}, iconCount = 0, pending = 2, reserved = reserved}
    _SavePlan(entry, plan)
    drawnByQuest[questId] = entry
    usedSlots = usedSlots + reserved
    if _ShouldWaitForSlots(questId, 1) then
        entry.pending = 0
        return
    end

    -- Only the last task releases unused reservations. A superseded draw already returned its slots in _ClearQuest.
    local function _FinishTask()
        entry.pending = entry.pending - 1
        if entry.pending > 0 or drawnByQuest[questId] ~= entry then return end
        if entry.reserved > 0 or waiting[questId] then
            usedSlots = usedSlots - entry.reserved
            entry.reserved = 0
            _RetryWaiting()
        end
    end

    -- The quest may be cleared (or the group left) while a coroutine is queued or yielding.
    local function _IsStale()
        return drawnByQuest[questId] ~= entry or (not _ShouldDraw())
    end

    ---Queue a synthetic objective. Until adoption this task owns any buttons PopulateObjective creates across yields.
    ---@param objective PartyMapObjective @Its Index selects the standard or special row passed to PopulateObjective.
    ---@param cacheSpawnListAt? ObjectiveIndex @Only cache a standard spawn list built by this draw.
    local function _ScheduleObjectiveDraw(objective, cacheSpawnListAt)
        entry.pending = entry.pending + 1
        local spawned = objective.AlreadySpawned

        local function _DrawAndAdopt()
            if _IsStale() then
                -- Dropped while still current (e.g. the group was briefly too large), so it must not be skipped later
                entry.plan = nil
                return
            end

            QuestieQuest:PopulateObjective(quest, objective.Index, objective, true)

            -- PopulateObjective yields. A local unload can replace AlreadySpawned or recycle either button in a pair.
            -- Reject the entire draw before publishing even one marker to HudMap, or it can flash and disappear.
            local objectiveIconCount = _CountOwnedIcons(objective)
            if _IsStale() or objective.AlreadySpawned ~= spawned or not objectiveIconCount then
                entry.plan = nil
                _UnloadSpawns(spawned)
                return
            end

            -- Another draw may have consumed the remaining slots while PopulateObjective yielded.
            if _ShouldWaitForSlots(questId, objectiveIconCount) then
                _UnloadSpawns(spawned)
                return
            end

            if QuestieDBMIntegration.private.hudEnabled then
                for _, spawn in pairs(spawned) do
                    for index, icon in pairs(spawn.mapRefs) do
                        QuestieDBMIntegration.RegisterMapIcon(icon, spawn.minimapRefs[index])
                    end
                end
            end

            -- Publish a newly built spawn list only after accepting the draw.
            if cacheSpawnListAt and objective.spawnList and next(objective.spawnList) then
                if not spawnListCache[questId] then
                    spawnListCache[questId] = {}
                end
                spawnListCache[questId][cacheSpawnListAt] = objective.spawnList
            end

            -- The quest now owns this objective. Spend its reserved slots before charging the shared budget.
            entry.objectives[#entry.objectives + 1] = objective
            entry.iconCount = entry.iconCount + objectiveIconCount
            local claimed = math.min(objectiveIconCount, entry.reserved)
            entry.reserved = entry.reserved - claimed
            usedSlots = usedSlots + objectiveIconCount - claimed
        end

        -- Settle even rejected draws on this tick. ThreadLib's success callback runs a tick later.
        ThreadLib.Thread(function()
            _DrawAndAdopt()
            _FinishTask()
        end, 0, nil, nil, function()
            _FinishTask()
            -- Invalidate before unloading in case releasing a frame also fails.
            entry.plan = nil
            _UnloadSpawns(spawned)
        end)
    end

    ---Matching objective types can have different wording. Load native text for every standard row.
    ---@param apiObjectives? table<ObjectiveIndex, QuestObjectiveInfo> @Omitted on timeout. Use fallback text until the next update.
    local function _DrawObjectives(apiObjectives)
        if _IsStale() then
            entry.plan = nil
            _FinishTask()
            return
        end
        -- A timeout draws with fallback wording. Invalidate the plan so a later update can retry native text.
        if not apiObjectives then entry.plan = nil end

        for objectiveIndex, target in pairs(plan.needed) do
            if _ShouldWaitForSlots(questId, 1) then
                break
            end

            -- Prefer the database ObjectiveData (canonical Type/Id). It only misses an entry at
            -- this index when the party members' databases disagree (e.g. different Questie
            -- versions); in that case fall back to the comms data as a whole, to not mix sources.
            local objData = quest.ObjectiveData[objectiveIndex]
            local objType, objId
            if objData then
                objType = objData.Type
                objId = objData.Id
            else
                objType = typeCharToFull[target.type]
                objId = target.id
            end

            -- A row described by an extra objective brings its spawns and may have no Id, see QuestieDB.GetQuest
            local spawnList = objData and objData.spawnList
            -- A triggerEnd event has neither an Id nor a spawn list, only coordinates
            local rowCoordinates = objData and objData.Coordinates
            if objType and (objId or spawnList or rowCoordinates) then
                local cacheSpawnListAt
                if objData and not spawnList then
                    spawnList = spawnListCache[questId] and spawnListCache[questId][objectiveIndex]
                    if not spawnList then cacheSpawnListAt = objectiveIndex end
                end

                -- Fetch the API text for this objective, if available.
                local apiObjective = apiObjectives and apiObjectives[objectiveIndex]
                local apiText
                if apiObjective then
                    apiText = QuestieLib.GetFullObjectiveText(apiObjective.text) or apiObjective.text
                    apiText = apiText ~= "" and apiText or nil
                end
                local dbText = objData and objData.Text
                local description = apiText or (dbText ~= "" and dbText) or _GetObjectiveName(objType, objId) or ""
                local objective = {
                    Id = objId,
                    Type = objType,
                    Index = objectiveIndex,
                    PartyIndex = objectiveIndex,
                    questId = questId,
                    Description = description,
                    -- Map tooltips replace the native counter with each remote player's progress.
                    NativeText = apiObjective and apiObjective.text,
                    Icon = objData and objData.Icon,
                    Coordinates = rowCoordinates,
                    Completed = false,
                    -- PopulateObjective builds the list when neither the database nor the cache supplied one.
                    spawnList = spawnList or {},
                    AlreadySpawned = {},
                    Update = NOP_FUNCTION,
                    -- Marks this as a party member's objective (one the local player does not need), so the map
                    -- tooltip doesn't label it with the local player's name.
                    IsPartyObjective = true,
                    -- Skip in-world unit/item tooltip registration; the map icon tooltip already
                    -- shows party members via QuestieComms, and this avoids leaking tooltip entries.
                    hasRegisteredTooltips = true,
                    registeredItemTooltips = true,
                }

                _ScheduleObjectiveDraw(objective, cacheSpawnListAt)
            end
        end
        _FinishTask()
    end

    -- ThreadLib reports exceptions from both the read and its callback. Unlike a timeout, neither can safely
    -- start another set of draws here. Release the text task and let the next update retry.
    local function _OnLoadError()
        entry.plan = nil
        _FinishTask()
    end

    QuestieLib.ContinueOnQuestObjectivesLoad(questId, _DrawObjectives, _DrawObjectives, nil, _OnLoadError)

    -- Also draw the quest's extra/special objectives (DB-defined, e.g. "use item" custom spawns
    -- and required source items). These come from QuestieDB.GetQuest, independent of comms data.
    for specialIndex, special in pairs(quest.SpecialObjectives or {}) do
        if _ShouldWaitForSlots(questId, 1) then
            break
        end

        -- An extra tied to a standard objective follows it, as the local pipeline syncs an extraObjective's
        -- Completed from its RealObjectiveIndex (QuestieQuest:PopulateQuestLogInfo): it is drawn while that
        -- objective is needed here, which leaves out one the party finished and one the local quest draws itself.
        -- RealObjectiveIndex is used loosely in the DB (it can be 0 or point past the real objectives), so this
        -- only applies when it maps to an objective the party members actually reported. Any other extra is
        -- drawn by the local quest, unless that draws nothing anymore.
        local realIndex = special.RealObjectiveIndex
        local linked = realIndex and plan.known[realIndex]
        local draw
        if linked then
            draw = plan.needed[realIndex] ~= nil
        else
            draw = plan.drawSpecials
        end
        if draw then
            local objective = {
                Id = special.Id,
                Type = special.Type,
                -- Offset past standard objective indices, matching PopulateQuestLogInfo.
                Index = 64 + specialIndex,
                PartyIndex = linked and realIndex or nil,
                questId = questId,
                Description = special.Description or "Special objective",
                Icon = special.Icon,
                Coordinates = special.Coordinates,
                Completed = false,
                -- Reuse the DB-built spawn list read-only; PopulateObjective builds it from
                -- Type/Id when absent (the required-source-item case).
                spawnList = special.spawnList or {},
                AlreadySpawned = {},
                Update = NOP_FUNCTION,
                IsPartyObjective = true,
                hasRegisteredTooltips = true,
                registeredItemTooltips = true,
            }

            -- Special objectives reuse the DB-built spawn list, so there is nothing to cache.
            _ScheduleObjectiveDraw(objective)
        end
    end

    _FinishTask()
end

---Keep a draw when only progress changed or the party stopped needing some of its rows.
---A new or missing row can change how extras are linked, so validate the whole change before releasing anything.
---@param questId QuestId
---@param entry PartyQuestDraw
---@param plan PartyDrawPlan
---@return boolean @False requests a fresh draw.
local function _TryKeepDraw(questId, entry, plan)
    local previous = entry.plan
    if not previous or previous.enabled ~= plan.enabled or previous.drawSpecials ~= plan.drawSpecials then
        return false
    end

    local lostTargets = false
    for index in pairs(plan.known) do
        if not previous.known[index] then return false end
        local target, old = plan.needed[index], previous.needed[index]
        if target then
            if not old or old.type ~= target.type or old.id ~= target.id then return false end
        elseif old then
            lostTargets = true
        end
    end
    for index in pairs(previous.known) do
        if not plan.known[index] then return false end
    end
    if not _HasAllIcons(entry) then return false end
    if not lostTargets then return true end

    -- Queued work could still adopt a finished row. A partial draw may need the freed slots itself.
    if entry.pending > 0 or waiting[questId] then return false end
    for i = #entry.objectives, 1, -1 do
        local objective = entry.objectives[i]
        if objective.PartyIndex and not plan.needed[objective.PartyIndex] then
            local count = _UnloadObjectiveLater(objective)
            table.remove(entry.objectives, i)
            entry.iconCount = entry.iconCount - count
            usedSlots = usedSlots - count
        end
    end
    _SavePlan(entry, plan)
    return true
end

-- Process a queue of questIds in chunks, one chunk per frame, to avoid a single large hitch.
---@param queue QuestId[]
---@param index number @First quest to process this frame.
_ProcessQueue = function(queue, index)
    local stop = math.min(index + CHUNK_SIZE - 1, #queue)
    for i = index, stop do
        local questId = queue[i]
        local plan = _CollectObjectives(questId)
        local entry = drawnByQuest[questId]
        if plan and entry and not _CanRetry(questId) and _TryKeepDraw(questId, entry, plan) then
            -- Retained icons keep their tooltips open, so refresh the progress on them.
            MapIconTooltip.RefreshQuest(questId)
            if GamepadMapHover.RefreshQuest then
                GamepadMapHover.RefreshQuest(questId)
            end
        else
            _ClearQuest(questId)
            if plan then
                -- A second change can replace a draw that is still loading. Carry its unused reservation forward too.
                local reserved = entry and entry.iconCount + entry.reserved or 0
                local ok, err = pcall(_DrawQuest, questId, plan, reserved)
                if not ok then
                    -- Left incomplete, so a later update must draw the quest again
                    local failed = drawnByQuest[questId]
                    if failed then
                        failed.plan = nil
                        usedSlots = usedSlots - failed.reserved
                        failed.reserved = 0
                    end
                    error(err, 0)
                end
            end
        end
    end

    if stop < #queue then
        C_Timer.After(0, function()
            local ok = xpcall(function()
                _ProcessQueue(queue, stop + 1)
            end, CallErrorHandler)
            if not ok then
                _FinishProcessing()
            end
        end)
    else
        _FinishProcessing()
    end
end

local function _ProcessScheduled()
    if processing then
        _ScheduleProcessing()
        return
    end

    if not _ShouldDraw() then
        QuestiePartyObjectives:Clear()
        dirtyQuests = {}
        pendingRefresh = nil
        return
    end

    if pendingRefresh then
        -- Settings can change how every icon looks. Roster changes only require rechecking old and new IDs.
        if pendingRefresh == "rebuild" then QuestiePartyObjectives:Clear() end
        pendingRefresh = nil
        for id in pairs(drawnByQuest) do dirtyQuests[id] = true end
        for id in pairs(QuestieComms.remoteQuestLogs) do dirtyQuests[id] = true end
    end
    ---@type QuestId[]
    local queue = {}
    for questId in pairs(dirtyQuests) do
        queue[#queue + 1] = questId
    end
    dirtyQuests = {}

    if #queue == 0 then
        return
    end
    processing = true
    _ProcessQueue(queue, 1)
end

-- Immediate rebuilds and timer callbacks both start the first chunk here. A setup error must
-- release the processing flag or every later update will keep rescheduling itself.
local function _RunScheduledSafely()
    if not xpcall(_ProcessScheduled, CallErrorHandler) then
        _FinishProcessing()
    end
end

-- Debounce: coalesce bursts of incoming packets into a single processing pass.
_ScheduleProcessing = function()
    if updateScheduled then
        return
    end
    updateScheduled = true
    C_Timer.After(1.5, function()
        updateScheduled = false
        _RunScheduledSafely()
    end)
end

---Forget the current party draws and budget immediately. Their buttons unload in batches.
function QuestiePartyObjectives:Clear()
    for _, entry in pairs(drawnByQuest) do
        for _, objective in pairs(entry.objectives) do
            _UnloadObjectiveLater(objective)
        end
    end
    drawnByQuest = {}
    usedSlots = 0
    waiting = {}
end

---Rebuild all party icons after settings change, including quests previously blocked by the limit.
---Start immediately when idle. An active batch finishes first, and a pending rebuild supersedes a roster refresh.
function QuestiePartyObjectives:Update()
    pendingRefresh = "rebuild"
    _RunScheduledSafely()
end

---Coalesce settings changes into one rebuild after 1.5 seconds, even if the setting returns to its
---original value. A draw between toggles can have the right plan but no icons.
function QuestiePartyObjectives:ScheduleRebuild()
    if not Questie.db.profile.showPartyQuestObjectives then return end
    pendingRefresh = "rebuild"
    _ScheduleProcessing()
end

---Coalesce requests for 1.5 seconds while party objectives are enabled. Keep unchanged icons and refresh their tooltips.
---@param questId? QuestId @Omit after a roster change to check both existing draws and newly reported quests.
function QuestiePartyObjectives:ScheduleUpdate(questId)
    if not Questie.db.profile.showPartyQuestObjectives then
        return
    end
    if questId then
        dirtyQuests[questId] = true
    else
        pendingRefresh = pendingRefresh or "refresh"
    end
    _ScheduleProcessing()
end
