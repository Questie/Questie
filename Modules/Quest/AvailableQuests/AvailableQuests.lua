---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class AvailableQuests
local AvailableQuests = QuestieLoader:CreateModule("AvailableQuests")

---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
---@type IsleOfQuelDanas
local IsleOfQuelDanas = QuestieLoader:ImportModule("IsleOfQuelDanas")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type JourneyWindow
local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
---@type DailyQuestComms
local DailyQuestComms = QuestieLoader:ImportModule("DailyQuestComms")
---@type DailyQuestCommsBlacklist
local DailyQuestCommsBlacklist = QuestieLoader:ImportModule("DailyQuestCommsBlacklist")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type UnavailableQuests
local UnavailableQuests = QuestieLoader:ImportModule("UnavailableQuests")
---@type QuestStartItems
local QuestStartItems = QuestieLoader:ImportModule("QuestStartItems")

local GetQuestGreenRange = QuestieCompat.GetQuestGreenRange
local yield = coroutine.yield
local tinsert = table.insert

local QUESTS_PER_YIELD = 24

--- When CalculateAndDrawAll is called while a pass is already running, we queue a follow-up
--- pass instead of cancelling the running one. This prevents a burst of concurrent callers
--- (turn-in event + reputation event etc.) from repeatedly cancelling each other mid-pass
--- so that a draw pass always runs to completion.
--- true = another pass must start once the current one finishes.
local passQueued = false

--- true while a ThreadLib pass coroutine is alive.
local passRunning = false

--- Callbacks accumulated from callers that arrived while a pass was in flight.
--- They are all invoked after the next completed pass.
---@type function[]
local pendingCallbacks = {}

-- Keep track of all available quests to unload undoable when abandoning a quest
---@type table<QuestId, boolean>
local availableQuests = {}
AvailableQuests.__availableQuests = availableQuests

---@type table<NpcId, table<QuestId, boolean>>
local availableQuestsByNpc = {}
AvailableQuests.__availableQuestsByNpc = availableQuestsByNpc

--- Quests the player can't accept yet, drawn greyed when showUnavailableQuestsGreyed is set. Disjoint from availableQuests.
--- They stay out of availableQuestsByNpc: an NPC not offering them is no news, so the gossip checks must not hide them.
---@type table<QuestId, UnavailableReason>
local greyedQuests = {}
AvailableQuests.__greyedQuests = greyedQuests

--- The level reason of each quest that failed the level check, false for none. Most quests fail it, so the reasons are
--- kept while the player's level and the lowest shown level stay the same, like the level check's own cache.
---@type table<QuestId, UnavailableReason|false>
local levelReasonCache = {}
---@type Level?, Level?
local levelReasonCachePlayerLevel, levelReasonCacheMinLevel

--- Quests with hidden starts that an NPC offered this session: the hidden steps are done, so they are drawn normally.
---@type table<QuestId, true>
local offeredHiddenStarts = {}

--- Whether the running pass found the start items of a quest missing, for the quests it has read the bags for so far
---@type table<QuestId, boolean>
local startItemsReadByPass = {}

--- Quests that were hidden after talking to an NPC
---@type table<QuestId, boolean>
local unavailableQuestsDeterminedByTalking

--- Unavailable daily/weekly quests grouped by NPC, used to answer requests from guild/party members
---@type table<NpcId, table<QuestId, boolean>>
local unavailableDailyQuestsByNpc

local dungeons
local playerFaction
local QIsComplete, IsLevelRequirementsFulfilled, IsDoable = QuestieDB.IsComplete, AvailableQuests.IsLevelRequirementsFulfilled, QuestieDB.IsDoable

local _CalculateAndDrawAvailableQuests, _DrawAvailableQuest, _DrawChildQuests, _AddStarter
local _CalculateGreyedQuests, _RedrawQuest, _UpdateGreyedReason
local _GetIconScaleForAvailable, _HasProperDistanceToAlreadyAddedSpawns
local _ScheduleDailyResetTimer, _MarkQuestAsUnavailableFromNPC, _CanNpcOfferQuestToPlayer

-- Exposed for testing only
AvailableQuests.__getPassState = function()
    return passRunning, passQueued
end

function AvailableQuests.Initialize()
    Questie.Debug(Questie.DEBUG_DEVELOP, "AvailableQuests: Initialize")
    dungeons = ZoneDB:GetDungeons()
    playerFaction = UnitFactionGroup("player")

    local realmName = GetRealmName()
    if (not Questie.db.global.unavailableQuestsDeterminedByTalking[realmName]) or QuestieLib.DidDailyResetHappenSinceLastLogin() then
        Questie.db.global.unavailableQuestsDeterminedByTalking[realmName] = {}
    end
    unavailableQuestsDeterminedByTalking = Questie.db.global.unavailableQuestsDeterminedByTalking[realmName]
    AvailableQuests.__unavailableQuestsDeterminedByTalking = unavailableQuestsDeterminedByTalking

    if (not Questie.db.global.unavailableDailyQuestsByNpc[realmName]) or QuestieLib.DidDailyResetHappenSinceLastLogin() then
        Questie.db.global.unavailableDailyQuestsByNpc[realmName] = {}
    end
    unavailableDailyQuestsByNpc = Questie.db.global.unavailableDailyQuestsByNpc[realmName]
    AvailableQuests.__unavailableDailyQuestsByNpc = unavailableDailyQuestsByNpc

    if (Expansions.Current ~= Expansions.Era) then
        _ScheduleDailyResetTimer()
    end
end

--- Clears both unavailable quest tables for the current realm (triggered by daily reset).
function AvailableQuests.ClearUnavailableDailyQuests()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[AvailableQuests.ClearUnavailableDailyQuests]")

    local realmName = GetRealmName()
    Questie.db.global.unavailableQuestsDeterminedByTalking[realmName] = {}
    Questie.db.global.unavailableDailyQuestsByNpc[realmName] = {}
    unavailableQuestsDeterminedByTalking = Questie.db.global.unavailableQuestsDeterminedByTalking[realmName]
    unavailableDailyQuestsByNpc = Questie.db.global.unavailableDailyQuestsByNpc[realmName]
end

--- Schedules a one-shot timer to fire at the next daily reset time, then reschedules itself for the next reset.
_ScheduleDailyResetTimer = function()
    local realmName = GetRealmName()
    local lastKnownReset = Questie.db.global.lastKnownDailyReset[realmName]
    local now = GetServerTime()
    local delay

    if lastKnownReset then
        delay = lastKnownReset - now + 5 -- +5 seconds safety margin
    else
        -- First login, calculate delay to next reset from current time
        delay = QuestieCompat.GetQuestResetTime() + 5
    end

    if delay < 0 then
        -- Reset already happened; clear and reschedule immediately
        delay = 1
    end

    C_Timer.After(delay, function()
        AvailableQuests.ClearUnavailableDailyQuests()
        QuestieLib.UpdateLastKnownDailyReset()
        _ScheduleDailyResetTimer() -- Reschedule for the next reset

        if QuestieDB.QuestPointers then
            -- A reset may fire during Login Initialization; draw only after composed Quest IDs are bound.
            AvailableQuests.CalculateAndDrawAll()
        end
    end)
end

---Returns all unavailable daily/weekly quests grouped by NPC, for broadcasting to guild/party members.
---@return table<NpcId, QuestId[]>
function AvailableQuests.GetUnavailableDailyQuests()
    local result = {}
    for npcId, questIds in pairs(unavailableDailyQuestsByNpc) do
        local list = {}
        for questId in pairs(questIds) do
            list[#list + 1] = questId
        end
        if #list > 0 then
            result[npcId] = list
        end
    end
    return result
end

--- Starts a fresh draw pass, draining any accumulated pending callbacks as the
--- ThreadLib completion callback so they fire once the new pass finishes.
local function _StartPass()
    passQueued = false
    passRunning = true
    local callbacks = pendingCallbacks
    pendingCallbacks = {}
    ThreadLib.Thread(_CalculateAndDrawAvailableQuests, 0, "Error in AvailableQuests.CalculateAndDrawAll", function()
        passRunning = false

        for i = 1, #callbacks do
            local success, err = pcall(callbacks[i])
            if (not success) then
                Questie.Error("Error in AvailableQuests.CalculateAndDrawAll callback", err)
            end
        end
        -- If another CalculateAndDrawAll arrived while this pass was running, start it now.
        if passQueued then
            _StartPass()
        elseif not passRunning then -- A callback can have started the next pass already
            JourneyWindow.Refresh()
        end
    end, function()
        -- The coroutine errored: reset state and start any queued pass.
        -- Callbacks are intentionally skipped — the draw was incomplete.
        passRunning = false
        if passQueued then
            _StartPass()
        end
    end, "AvailableQuests.CalculateAndDrawAll")
end

---@param callback function | nil
function AvailableQuests.CalculateAndDrawAll(callback)
    Questie.Debug(Questie.DEBUG_INFO, "[AvailableQuests.CalculateAndDrawAll]")

    if callback then
        pendingCallbacks[#pendingCallbacks + 1] = callback
    end

    if passRunning then
        -- A pass is already running. Queue a follow-up so the running pass is not
        -- cancelled mid-flight; it will start once the current pass completes.
        passQueued = true
        return
    end

    _StartPass()
end

--Draw a single available quest, it is used by the CalculateAndDrawAll function.
---@param quest Quest
function AvailableQuests.DrawAvailableQuest(quest) -- prevent recursion
    --? Some quests can be started by both an NPC and a GameObject

    local added = 0
    local limit = Questie.db.profile.availableIconLimit
    if quest.Starts.Item then
        local items = quest.Starts.Item
        for i = 1, #items do
            local item = QuestieDB:GetItem(quest.Starts.Item[i])

            if (not item) then
                -- TODO: This check can be removed once the DB is fixed
                Questie.Warning("Item not found for quest", quest.Id, "Item ID:", items[i], "- Please report this on Github or Discord!")
                return
            end

            if item.npcDrops then
                for _, npc in ipairs(item.npcDrops) do
                    local no = QuestieDB:GetNPC(npc)
                    if limit == 0 or added < limit then
                        added = added + _AddStarter(no, quest, "im_" .. npc, (limit == 0 and 0) or (limit - added))
                    else
                        QuestieTooltips:RegisterQuestStartTooltip(quest.Id, no.name, npc, "m_" .. npc, "itemFromMonster")
                    end
                end
            end
            if item.objectDrops then
                for _, obj in ipairs(item.objectDrops) do
                    local oo = QuestieDB:GetObject(obj)
                    if limit == 0 or added < limit then
                        added = added + _AddStarter(oo, quest, "io_" .. obj, (limit == 0 and 0) or (limit - added))
                    else
                        QuestieTooltips:RegisterQuestStartTooltip(quest.Id, oo.name, obj, "o_" .. obj, "itemFromObject")
                    end
                end
            end
        end
    end
    if quest.Starts.GameObject then
        local gameObjects = quest.Starts.GameObject
        for i = 1, #gameObjects do
            local obj = QuestieDB:GetObject(gameObjects[i])

            if (not obj) then
                -- TODO: This check can be removed once the DB is fixed
                Questie.Warning("Object not found for quest", quest.Id, "Object ID:", gameObjects[i], "- Please report this on Github or Discord!")
                return
            end

            if limit == 0 or added < limit then
                added = added + _AddStarter(obj, quest, "o_" .. obj.id, (limit == 0 and 0) or (limit - added))
            else
                QuestieTooltips:RegisterQuestStartTooltip(quest.Id, obj.name, obj.id, "o_" .. obj.id, "Object")
            end
        end
    end
    if (quest.Starts.NPC) then
        local npcs = quest.Starts.NPC
        for i = 1, #npcs do
            local npc = QuestieDB:GetNPC(npcs[i])

            if (not npc) then
                -- TODO: This check can be removed once the DB is fixed
                Questie.Warning("NPC not found for quest", quest.Id, "NPC ID:", npcs[i], "- Please report this on Github or Discord!")
                return
            end

            if greyedQuests[quest.Id] then
                if availableQuestsByNpc[npc.id] then
                    availableQuestsByNpc[npc.id][quest.Id] = nil
                end
            else
                if (not availableQuestsByNpc[npc.id]) then
                    availableQuestsByNpc[npc.id] = {}
                end
                availableQuestsByNpc[npc.id][quest.Id] = true
            end

            if limit == 0 or added < limit then
                added = added + _AddStarter(npc, quest, "m_" .. npc.id, (limit == 0 and 0) or (limit - added))
            else
                QuestieTooltips:RegisterQuestStartTooltip(quest.Id, npc.name, npc.id, "m_" .. npc.id, "NPC")
            end
        end
    end
end

---@type string|nil
local lastNpcGuid

---This re-enables available quest validation when re-talking to the same NPC. A common case is, when a user talks to an NPC to accept
---a daily quest while still having the one from yesterday in the quest log. Abandoning yesterdays quest will then re-calculate the
---unavailable quests when directly talking to the same NPC again.
function AvailableQuests.ResetLastNpcGuid()
    lastNpcGuid = nil
end

---@param questId QuestId
---@param onComplete function? Optional callback invoked after the starter/finisher frames are unloaded.
function AvailableQuests.RemoveQuest(questId, onComplete)
    availableQuests[questId] = nil
    greyedQuests[questId] = nil
    ThreadLib.ThreadCallbackInstant(function()
        QuestieMap:UnloadQuestFrames(questId)
    end, function()
        if onComplete then
            onComplete()
        end
    end)
    QuestieTooltips:RemoveQuest(questId)
end

---@param quest Quest
function AvailableQuests.RecreateFailedQuest(quest)
    local questId = quest.Id
    availableQuests[questId] = nil
    greyedQuests[questId] = nil
    lastNpcGuid = nil

    ThreadLib.ThreadCallbackInstant(function()
        QuestieMap:UnloadQuestFrames(questId)
    end, function()
        QuestieTooltips:RemoveQuest(questId)
        AvailableQuests.DrawAvailableQuest(quest)
        Questie:SendMessage("QC_ID_BROADCAST_QUEST_REMOVE", questId)
    end)
end

---@param npcId NpcId @The ID of the NPC associated with the daily quests.
---@param questIds QuestId[] @An array of quest IDs that need to be hidden.
function AvailableQuests.RemoveQuestsForToday(npcId, questIds)
    for _, questId in pairs(questIds) do
        if availableQuestsByNpc[npcId] then
            AvailableQuests.RemoveQuest(questId)
            availableQuestsByNpc[npcId][questId] = nil
        end
        unavailableQuestsDeterminedByTalking[questId] = true

        if (not unavailableDailyQuestsByNpc[npcId]) then
            unavailableDailyQuestsByNpc[npcId] = {}
        end
        unavailableDailyQuestsByNpc[npcId][questId] = true
    end
end

---@param unit string
---@return string? npcGuid
---@return NpcId? npcId
local function _GetDialogNPC(unit)
    local npcGuid = UnitGUID(unit)
    if (issecretvalue and issecretvalue(npcGuid)) or (not npcGuid) then
        return
    end

    local kind, _, _, _, _, npcIDStr = strsplit("-", npcGuid)
    if kind ~= "Creature" and kind ~= "Vehicle" then
        -- A readable object GUID can still disambiguate legacy greeting titles.
        return npcGuid
    end
    return npcGuid, tonumber(npcIDStr)
end

---@param questId QuestId
local function _RestoreOfferedQuest(questId)
    if QuestStartItems.hiddenStarts[questId] then
        -- The offer shows the hidden steps are done, which Questie can't see otherwise. Remembered also while the option
        -- is off, so turning it on later doesn't grey the quest again.
        offeredHiddenStarts[questId] = true
    end
    local greyedReason = greyedQuests[questId]
    if greyedReason and greyedReason.kind == "hiddenStart" then
        greyedQuests[questId] = nil
        availableQuests[questId] = true
        _RedrawQuest(questId)
        return
    end

    if not unavailableQuestsDeterminedByTalking[questId] then
        return
    end

    -- An explicit offer disproves the cached unavailability even when its giver is restricted.
    unavailableQuestsDeterminedByTalking[questId] = nil
    for _, questIds in pairs(unavailableDailyQuestsByNpc) do
        questIds[questId] = nil
    end
    local quest = QuestieDB.GetQuest(questId)
    if quest then
        greyedQuests[questId] = nil
        availableQuests[questId] = true
        AvailableQuests.DrawAvailableQuest(quest)
    end
end

--- Called on GOSSIP_SHOW to reconcile offered quests and hide unavailable NPC quests.
function AvailableQuests.ValidateAvailableQuestsFromGossipShow()
    local npcGuid, npcId = _GetDialogNPC("npc")
    if npcGuid and lastNpcGuid == npcGuid then
        return
    end

    local availableQuestsInGossip = QuestieCompat.GetAvailableQuests()
    for _, gossipQuest in pairs(availableQuestsInGossip) do
        _RestoreOfferedQuest(gossipQuest.questID)
    end

    -- Absence is only meaningful for the actual, identified dialog giver.
    if not npcId then
        return
    end
    lastNpcGuid = npcGuid

    -- Active quests are relevant, because the API can fire GOSSIP_SHOW before QUEST_ACCEPTED.
    -- So we need to check active quests to not hide them incorrectly for the day.
    local activeQuests = QuestieCompat.GetActiveQuests()
    local unavailableQuestsToBroadcast = {}
    for questId in pairs(availableQuestsByNpc[npcId] or {}) do
        local isAvailableInGossip = false
        for _, gossipQuest in pairs(availableQuestsInGossip) do
            if gossipQuest.questID == questId then
                isAvailableInGossip = true
                break
            end
        end
        for _, gossipQuest in pairs(activeQuests) do
            if gossipQuest.questID == questId then
                isAvailableInGossip = true
                break
            end
        end

        if (not isAvailableInGossip) and (not DailyQuestCommsBlacklist.IsBlacklisted(questId)) and (QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId)) and _CanNpcOfferQuestToPlayer(questId) then -- no monthly quests here, those are personal
            AvailableQuests.RemoveQuest(questId)
            _MarkQuestAsUnavailableFromNPC(questId, npcId)
            table.insert(unavailableQuestsToBroadcast, questId)
        end
    end

    if next(unavailableQuestsToBroadcast) then
        DailyQuestComms.BroadcastUnavailableDailyQuests(npcId, unavailableQuestsToBroadcast)
    end
end

--- Called on QUEST_DETAIL to hide all quests that are not available from the NPC.
--- This is relevant on NPCs which offer random quests each day and especially a different number of quests.
function AvailableQuests.ValidateAvailableQuestsFromQuestDetail()
    local npcGuid, npcId = _GetDialogNPC("questnpc")
    if npcGuid and lastNpcGuid == npcGuid then
        return
    end

    local availableQuestId = GetQuestID()
    if availableQuestId == 0 then
        -- GetQuestID returns 0 when the dialog is closed. Nothing left to do for us
        return
    end

    _RestoreOfferedQuest(availableQuestId)
    if not npcId then
        return
    end
    lastNpcGuid = npcGuid

    -- Hide all quests but the current one for this NPC.
    local unavailableQuestsToBroadcast = {}
    for questId in pairs(availableQuestsByNpc[npcId] or {}) do
        if questId ~= availableQuestId and (not DailyQuestCommsBlacklist.IsBlacklisted(questId)) and (QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId)) and _CanNpcOfferQuestToPlayer(questId) then -- no monthly quests here, those are personal
            AvailableQuests.RemoveQuest(questId)
            _MarkQuestAsUnavailableFromNPC(questId, npcId)
            table.insert(unavailableQuestsToBroadcast, questId)
        end
    end

    if next(unavailableQuestsToBroadcast) then
        DailyQuestComms.BroadcastUnavailableDailyQuests(npcId, unavailableQuestsToBroadcast)
    end
end

--- Called on QUEST_GREETING to hide all quests that are not available from the NPC.
--- This is relevant on NPCs which offer random quests each day and especially a different number of quests.
function AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()
    local npcGuid, npcId = _GetDialogNPC("npc")
    if npcGuid and lastNpcGuid == npcGuid then
        return
    end

    -- Read the greeting lists, not their rendered buttons: Forever uses an unnamed button pool.
    local availableQuestsInGreeting = {}
    local unresolvedQuestInGreeting = false
    -- Active quests can appear here before QUEST_ACCEPTED updates Questie's quest log.
    for i = 1, GetNumActiveQuests() do
        local questId = QuestieCompat.GetQuestGreetingQuestID(i, true, npcGuid)
        if questId > 0 then
            availableQuestsInGreeting[questId] = true
        else
            unresolvedQuestInGreeting = true
        end
    end
    for i = 1, GetNumAvailableQuests() do
        local questId = QuestieCompat.GetQuestGreetingQuestID(i, false, npcGuid)
        if questId > 0 then
            availableQuestsInGreeting[questId] = true
        else
            unresolvedQuestInGreeting = true
        end
    end

    for questId in pairs(availableQuestsInGreeting) do
        _RestoreOfferedQuest(questId)
    end

    if (not npcId) or unresolvedQuestInGreeting then
        -- Neither unknown identity nor an incomplete list can prove NPC-specific absence.
        return
    end
    lastNpcGuid = npcGuid

    local unavailableQuestsToBroadcast = {}
    for questId in pairs(availableQuestsByNpc[npcId] or {}) do
        if (not availableQuestsInGreeting[questId]) and (not DailyQuestCommsBlacklist.IsBlacklisted(questId)) and (QuestieDB.IsDailyQuest(questId) or QuestieDB.IsWeeklyQuest(questId)) and _CanNpcOfferQuestToPlayer(questId) then -- no monthly quests here, those are personal
            AvailableQuests.RemoveQuest(questId)
            _MarkQuestAsUnavailableFromNPC(questId, npcId)
            table.insert(unavailableQuestsToBroadcast, questId)
        end
    end

    if next(unavailableQuestsToBroadcast) then
        DailyQuestComms.BroadcastUnavailableDailyQuests(npcId, unavailableQuestsToBroadcast)
    end
end

---Existing quest starters need a texture refresh when the player levels up: a gray ! can become yellow
---once the quest's level requirement is met. Update those icons without redrawing their locations.
---Only touch starter frames; party objectives sharing the quest ID must keep their own textures.
---@param questId QuestId
---@return boolean hasAvailableFrames @True even when the existing starter textures need no update.
local function _UpdateDrawnAvailableIcons(questId)
    local hasAvailableFrames = false
    ---@type table<IconData, number>?
    local newIconByData -- Several frames share one data table, such as a map icon and its minimap twin
    for _, frame in pairs(QuestieMap:GetFramesForQuest(questId)) do
        if frame and frame.data and frame.data.Type == "available" and frame.data.QuestData then
            hasAvailableFrames = true
            local newIcon = QuestieLib.GetQuestIcon(frame.data.QuestData)

            if newIcon ~= frame.data.Icon then
                -- Only the image follows the icon. UpdateTexture sets an icon up as if new, which would reset its
                -- size and the alpha its fade code gave it. The minimap fade logic applies a fade only when it
                -- changes, so a minimap icon would stay invisible. A starter keeps its picture and gets a new badge.
                frame:SetQuestIcon(Questie.usedIcons[newIcon])
                newIconByData = newIconByData or {}
                newIconByData[frame.data] = newIcon
            end
        end
    end

    if newIconByData then
        -- Stored only now, so every frame sharing the data got the new texture first.
        -- Later calculations then find the icon unchanged and leave these frames alone.
        for data, newIcon in pairs(newIconByData) do
            data.Icon = newIcon
        end
    end
    return hasAvailableFrames
end

_CalculateAndDrawAvailableQuests = function()
    startItemsReadByPass = {}
    -- Localize the variables for speeeeed
    local debugEnabled = Questie.db.profile.debugEnabled

    local questIds = QuestieDB.QuestPointers

    local playerLevel = QuestiePlayer.GetPlayerLevel()
    local minLevel = playerLevel - GetQuestGreenRange("player")
    local maxLevel = playerLevel

    if Questie.db.profile.lowLevelStyle == Questie.LOWLEVEL_RANGE then
        minLevel = Questie.db.profile.minLevelFilter
        maxLevel = Questie.db.profile.maxLevelFilter
    elseif Questie.db.profile.lowLevelStyle == Questie.LOWLEVEL_OFFSET then
        minLevel = playerLevel - Questie.db.profile.manualLevelOffset
    end

    local completedQuests = Questie.db.char.complete
    local showRepeatableQuests = Questie.db.profile.showRepeatableQuests
    local showDungeonQuests = Questie.db.profile.showDungeonQuests
    local showRaidQuests = Questie.db.profile.showRaidQuests
    local showPvPQuests = Questie.db.profile.showPvPQuests
    local showAQWarEffortQuests = Questie.db.profile.showAQWarEffortQuests

    local autoBlacklist = QuestieDB.autoBlacklist
    local hiddenQuests = QuestieCorrections.hiddenQuests
    local hidden = Questie.db.char.hidden

    local activeQuests = ActiveQuests.GetAll()
    local currentIsleOfQuelDanasQuests = IsleOfQuelDanas.quests[Questie.db.global.isleOfQuelDanasPhase or 1] or {}
    local aqWarEffortQuests = QuestieQuestBlacklist.AQWarEffortQuests

    QuestieDB.activeChildQuests = {} -- Reset here so we don't need to keep track in the quest event system

    local isEraContent = Expansions.Current == Expansions.Era
    local IsSoD = Questie.IsSoD

    local showGreyed = Questie.db.profile.showUnavailableQuestsGreyed
    local isRangeStyle = Questie.db.profile.lowLevelStyle == Questie.LOWLEVEL_RANGE
    -- Quests that failed only the level check or only IsDoable, to be checked for greying once availableQuests is known
    local levelCandidates, doableCandidates = {}, {}

    -- We create a local function here to improve readability but use the localized variables above.
    -- The order of checks is important here to bring the speed to a max
    local questsToRemove = {}
    local function _CheckAvailability(questId)
        if activeQuests[questId] then
            _DrawChildQuests(questId, activeQuests, completedQuests, hiddenQuests)

            if QIsComplete(questId) ~= -1 then -- The quest in the quest log is not failed, so we don't show it as available
                availableQuests[questId] = nil
                return
            end
        end

        if (
                ((not showRepeatableQuests) and QuestieDB.IsRepeatable(questId)) or -- Don't show repeatable quests if option is disabled
                ((not showPvPQuests) and QuestieDB.IsPvPQuest(questId)) or -- Don't show PvP quests if option is disabled
                ((not showDungeonQuests) and QuestieDB.IsDungeonQuest(questId)) or -- Don't show dungeon quests if option is disabled
                ((not showRaidQuests) and QuestieDB.IsRaidQuest(questId)) or -- Don't show raid quests if option is disabled
                ((not showAQWarEffortQuests) and aqWarEffortQuests[questId]) or -- Don't show AQ War Effort quests if the option disabled
                (isEraContent and currentIsleOfQuelDanasQuests[questId]) or -- Don't show Isle of Quel'Danas quests for Era/HC/SoX
                (IsSoD and QuestieDB.IsRuneAndShouldBeHidden(questId)) -- Don't show SoD Rune quests with the option disabled
            ) then
            if availableQuests[questId] then
                questsToRemove[#questsToRemove + 1] = questId
            end
            availableQuests[questId] = nil
            return
        end

        local isLevelFulfilled = IsLevelRequirementsFulfilled(questId, minLevel, maxLevel, playerLevel)
        if (not isLevelFulfilled) or (not IsDoable(questId, debugEnabled)) then
            --If the quests are not within level range we want to unload them
            --(This is for when people level up or change settings etc)

            if showGreyed then
                if not isLevelFulfilled then
                    -- A set level range is the player's choice, so nothing outside it is greyed in
                    if not isRangeStyle then
                        levelCandidates[#levelCandidates + 1] = questId
                    end
                else
                    doableCandidates[#doableCandidates + 1] = questId
                end
            end

            if availableQuests[questId] then
                questsToRemove[#questsToRemove + 1] = questId
            end
            availableQuests[questId] = nil
            return
        end

        availableQuests[questId] = true
    end

    for questId in pairs(questIds) do
        if (autoBlacklist[questId] or -- Don't show autoBlacklist quests marked as such by IsDoable
                completedQuests[questId] or -- Don't show completed quests
                hiddenQuests[questId] or -- Don't show blacklisted quests
                hidden[questId] or -- Don't show quests hidden by the player
                unavailableQuestsDeterminedByTalking[questId] -- Don't show quests hidden after talking to an NPC
            ) then
            availableQuests[questId] = nil
        else
            _CheckAvailability(questId)
        end
    end

    ---@type table<QuestId, UnavailableReason>
    local newGreyed = {}
    if showGreyed then
        newGreyed = _CalculateGreyedQuests(levelCandidates, doableCandidates, playerLevel, minLevel, isRangeStyle, activeQuests)
    end

    -- Quests switching between greyed and normal are redrawn, so their icons and gossip bookkeeping follow
    ---@type table<QuestId, boolean>
    local redrawn = {}
    for questId in pairs(greyedQuests) do
        if not newGreyed[questId] then
            greyedQuests[questId] = nil
            if availableQuests[questId] then
                redrawn[questId] = true
                _RedrawQuest(questId)
            else
                questsToRemove[#questsToRemove + 1] = questId
            end
        end
    end
    for questId, reason in pairs(newGreyed) do
        local oldReason = greyedQuests[questId]
        greyedQuests[questId] = reason
        if oldReason then
            if oldReason ~= reason then
                _UpdateGreyedReason(questId, reason)
            end
        else
            redrawn[questId] = true
            _RedrawQuest(questId)
        end
    end

    -- Process removals in a separate yielding loop to avoid a spike when many quests
    -- are unloaded at once (e.g. switching from "show all levels" to default).
    local yieldCount = 0
    for i = 1, #questsToRemove do
        local questId = questsToRemove[i]
        -- A quest that turned greyed was redrawn above
        if not greyedQuests[questId] then
            AvailableQuests.RemoveQuest(questId)
        end

        yieldCount = yieldCount + 1
        if yieldCount >= QUESTS_PER_YIELD then
            yieldCount = 0
            yield()
        end
    end

    yieldCount = 0
    for _, quests in ipairs({availableQuests, greyedQuests}) do
        for questId in pairs(quests) do
            -- Party objectives can exist without starter frames for the same quest.
            if (not redrawn[questId]) and (not _UpdateDrawnAvailableIcons(questId)) then
                _DrawAvailableQuest(questId)
            end

            -- Reset the yieldCount
            yieldCount = yieldCount + 1
            if yieldCount > QUESTS_PER_YIELD then
                yieldCount = 0
                yield()
            end
        end
    end
end

---Decides which quests to draw greyed. Quests already in availableQuests that can't be accepted yet move over, the
---rest come from the candidates that failed exactly one of the level check and IsDoable.
---@param levelCandidates QuestId[]
---@param doableCandidates QuestId[]
---@param playerLevel Level
---@param minLevel Level
---@param isRangeStyle boolean
---@param activeQuests table<QuestId, any>
---@return table<QuestId, UnavailableReason>
_CalculateGreyedQuests = function(levelCandidates, doableCandidates, playerLevel, minLevel, isRangeStyle, activeQuests)
    local greyed = {}

    for questId in pairs(availableQuests) do
        local reason
        if isRangeStyle then
            -- A set level range can show quests above the player's level
            local level, requiredLevel = QuestieLib.GetEffectiveQuestLevel(questId, playerLevel)
            if requiredLevel == 0 then
                -- Missing in the data, so the quest's level stands in, like in the level check
                requiredLevel = level
            end
            if requiredLevel > playerLevel then
                reason = {kind = "level", requiredLevel = requiredLevel}
            end
        end
        if (not reason) and QuestStartItems.hiddenStarts[questId] and (not offeredHiddenStarts[questId]) then
            reason = {kind = "hiddenStart"}
        end
        if not reason then
            local missingItems = UnavailableQuests.GetMissingStartItems(questId)
            if QuestStartItems.startItems[questId] then
                startItemsReadByPass[questId] = missingItems ~= nil
            end
            if missingItems then
                reason = {kind = "startItem", items = missingItems}
            end
        end
        if reason then
            greyed[questId] = reason
        end
    end
    for questId in pairs(greyed) do
        availableQuests[questId] = nil
    end

    if levelReasonCachePlayerLevel ~= playerLevel or levelReasonCacheMinLevel ~= minLevel then
        levelReasonCache = {}
        levelReasonCachePlayerLevel, levelReasonCacheMinLevel = playerLevel, minLevel
    end
    for i = 1, #levelCandidates do
        local questId = levelCandidates[i]
        local reason = levelReasonCache[questId]
        if reason == nil then
            reason = UnavailableQuests.GetLevelReason(questId, playerLevel, minLevel) or false
            levelReasonCache[questId] = reason
        end
        if reason and IsDoable(questId) then
            greyed[questId] = reason
        end
    end

    -- Only quests the player can take now unlock a greyed follow-up, not other greyed ones
    local function _IsReachable(questId)
        return (availableQuests[questId] or activeQuests[questId]) and true or false
    end
    for i = 1, #doableCandidates do
        local questId = doableCandidates[i]
        local reason = UnavailableQuests.GetPreQuestReason(questId, _IsReachable)
        if reason then
            greyed[questId] = reason
        end
    end

    return greyed
end

---Unloads a quest's icons and draws it again in its current state: available, greyed or gone.
---@param questId QuestId
_RedrawQuest = function(questId)
    ThreadLib.ThreadCallbackInstant(function()
        QuestieMap:UnloadQuestFrames(questId)
    end, function()
        QuestieTooltips:RemoveQuest(questId)
        if availableQuests[questId] or greyedQuests[questId] then
            _DrawAvailableQuest(questId)
        end
    end)
end

---A greyed quest can stay greyed for another reason, e.g. a different pre-quest. Its icons show the reason in their tooltip.
---@param questId QuestId
---@param reason UnavailableReason
_UpdateGreyedReason = function(questId, reason)
    for _, frame in pairs(QuestieMap:GetFramesForQuest(questId)) do
        if frame and frame.data and frame.data.Type == "available" then
            frame.data.UnavailableReason = reason
        end
    end
end

---Follows the player's bags for quests only offered while carrying an item: such a quest turns greyed or normal
---without a full pass. A quest greyed for its start item passed every other check in the last pass.
function AvailableQuests.UpdateStartItemQuests()
    if not Questie.db.profile.showUnavailableQuestsGreyed then
        return
    end
    local passReadOutdated = false
    for questId in pairs(QuestStartItems.startItems) do
        local missingItems = UnavailableQuests.GetMissingStartItems(questId)
        -- A running pass that hasn't read the bags for this quest yet will see the change itself
        local readByPass = startItemsReadByPass[questId]
        if readByPass ~= nil and readByPass ~= (missingItems ~= nil) then
            passReadOutdated = true
        end

        -- A running pass decides these quests itself, see below
        if not passRunning then
            local reason = greyedQuests[questId]
            if reason and reason.kind == "startItem" then
                if missingItems then
                    reason.items = missingItems
                else
                    greyedQuests[questId] = nil
                    availableQuests[questId] = true
                    _RedrawQuest(questId)
                end
            elseif availableQuests[questId] and missingItems then
                availableQuests[questId] = nil
                greyedQuests[questId] = {kind = "startItem", items = missingItems}
                _RedrawQuest(questId)
            end
        end
    end

    -- The running pass read the bags before the change. Any other bag change needs no second pass.
    if passRunning and passReadOutdated then
        AvailableQuests.CalculateAndDrawAll()
    end
end

--- Mark all child quests as active when the parent quest is in the quest log
---@param questId number
---@param activeQuests table<QuestId, Acceptance>
---@param completedQuests table<number, boolean>
_DrawChildQuests = function(questId, activeQuests, completedQuests, hiddenQuests)
    local childQuests = QuestieDB.QueryQuestSingle(questId, "childQuests")
    if (not childQuests) then
        return
    end

    for _, childQuestId in pairs(childQuests) do
        local requiredRaces = QuestieDB.QueryQuestSingle(childQuestId, "requiredRaces")
        if (not completedQuests[childQuestId]) and (not activeQuests[childQuestId]) and (not hiddenQuests[childQuestId]) and (QuestiePlayer.HasRequiredRace(requiredRaces)) then
            local childQuestExclusiveTo = QuestieDB.QueryQuestSingle(childQuestId, "exclusiveTo")
            local blockedByExclusiveTo = false
            for _, exclusiveToQuestId in pairs(childQuestExclusiveTo or {}) do
                if activeQuests[exclusiveToQuestId] or completedQuests[exclusiveToQuestId] then
                    blockedByExclusiveTo = true
                    break
                end
            end
            if (not blockedByExclusiveTo) then
                local isPreQuestSingleFulfilled = true
                local isPreQuestGroupFulfilled = true

                local preQuestSingle = QuestieDB.QueryQuestSingle(childQuestId, "preQuestSingle")
                if preQuestSingle then
                    isPreQuestSingleFulfilled = QuestieDB:IsPreQuestSingleFulfilled(preQuestSingle)
                else
                    local preQuestGroup = QuestieDB.QueryQuestSingle(childQuestId, "preQuestGroup")
                    if preQuestGroup then
                        isPreQuestGroupFulfilled = QuestieDB:IsPreQuestGroupFulfilled(preQuestGroup)
                    end
                end

                if isPreQuestSingleFulfilled and isPreQuestGroupFulfilled then
                    QuestieDB.activeChildQuests[childQuestId] = true
                    availableQuests[childQuestId] = true
                    -- Draw them right away and skip all other irrelevant checks
                    _DrawAvailableQuest(childQuestId)
                end
            end
        end
    end
end

---@param questId number
_DrawAvailableQuest = function(questId)
    ThreadLib.Thread(function()
        local quest = QuestieDB.GetQuest(questId)
        if (not quest.tagInfoWasCached) then
            QuestieDB.GetQuestTagInfo(questId) -- cache to load in the tooltip

            quest.tagInfoWasCached = true
        end

        AvailableQuests.DrawAvailableQuest(quest)
    end, 0, nil, nil, nil, "_DrawAvailableQuest")
end

-- Corrections list some friendly NPCs as dropping a quest-starting item they hand out or sell, so that the quest
-- shows. They aren't fought for it. This reads friendlyToFaction itself: QuestieDB.IsFriendlyToPlayer also counts
-- NPCs hostile to both factions as friendly.
---@param npc NPC
---@return boolean
local function _IsFriendlyToPlayer(npc)
    local friendlyToFaction = npc.friendlyToFaction
    return friendlyToFaction == "AH" or friendlyToFaction == (playerFaction == "Alliance" and "A" or "H")
end

---Shows what a quest that can't be accepted yet waits for, on an Alt-click of its icon: the missing quest in the Journey,
---or the missing item, as a link in the chat while the player types there. A level gap or hidden steps have nothing to
---show, so the click does what it does on any icon.
---@param reason UnavailableReason
---@return boolean shown @False when the reason has nothing to show or the Journey refused to open, e.g. in combat
local function _OpenUnavailableReason(reason)
    if reason.kind == "preQuest" then
        return JourneyWindow.OpenEntity("quest", reason.questIds[1])
    elseif reason.kind == "startItem" then
        local itemId = reason.items[1][1]
        local _, itemLink = QuestieCompat.GetItemInfo(itemId)
        if itemLink and ChatEdit_GetActiveWindow() then
            ChatEdit_InsertLink(itemLink)
            return true
        end
        return JourneyWindow.OpenEntity("item", itemId)
    end
    return false
end

---@param starter Object|NPC Either an object or an NPC from QuestieDB.
---@param quest Quest A Quest from QuestieDB.
---@param tooltipKey string The tooltip key. For objects it's "o_<ID>", for NPCs it's "m_<ID>", for items it's "im_<ID>" or "io_<ID".
---@param limit number The number of icons left to draw before the limit set in AvailableQuests.DrawAvailableQuest is reached. Zero means no limit.
---@return number added The amount of notes that were added (excluding waypoints)
_AddStarter = function(starter, quest, tooltipKey, limit)
    if (not starter) then
        return 0
    end

    -- Need to know when this quest starts from an item or object, so we save it later
    ---@type string|nil
    local starterType

    if tooltipKey == "m_" .. starter.id then
        -- filter hostile starters
        if playerFaction == "Alliance" and starter.friendlyToFaction == "H" then
            return 0
        elseif playerFaction == "Horde" and starter.friendlyToFaction == "A" then
            return 0
        end
    elseif tooltipKey == "im_" .. starter.id then
        -- We don't filter items by faction, because Questie can not differentiate neutral NPCs from friendly ones.
        -- overwrite tooltipKey, so stuff shows in monster tooltips
        tooltipKey = "m_" .. starter.id
        starterType = "itemFromMonster"
    elseif tooltipKey == "o_" .. starter.id then
        starterType = "Object"
    elseif tooltipKey == "io_" .. starter.id then
        -- overwrite tooltipKey, so stuff shows in object tooltips
        tooltipKey = "o_" .. starter.id
        starterType = "itemFromObject"
    end

    local starterName = QuestieTooltips:RegisterQuestStartTooltip(quest.Id, starter.name, starter.id, tooltipKey, (starterType or "NPC"))

    -- An NPC dropping the starting item is killed for it, unless it is friendly to the player.
    local killedForItem = starterType == "itemFromMonster" and not _IsFriendlyToPlayer(starter)
    local dropperRank = killedForItem and starter.rank or nil
    local unavailableReason = greyedQuests[quest.Id]

    local starterIcons = {}
    local starterLocs = {}
    local added = 0
    for zone, spawns in pairs(starter.spawns or {}) do
        local alreadyAddedSpawns = {}
        if (zone and spawns) then
            local coords
            for spawnIndex = 1, #spawns do
                coords = spawns[spawnIndex]
                if (#spawns == 1 or _HasProperDistanceToAlreadyAddedSpawns(coords, alreadyAddedSpawns)) and (limit == 0 or limit - added > 0) then
                    ---@type IconData
                    local data = {
                        Id = quest.Id,
                        Icon = QuestieLib.GetQuestIcon(quest),
                        GetIconScale = _GetIconScaleForAvailable,
                        IconScale = _GetIconScaleForAvailable(),
                        Type = "available",
                        QuestData = quest,
                        Name = starterName,
                        IsObjectiveNote = false,
                        StarterType = starterType,
                        StarterInDungeon = dungeons[zone] and true or nil,
                        DropperRank = dropperRank,
                        Unavailable = unavailableReason and true or nil,
                        UnavailableReason = unavailableReason,
                        OpenUnavailableReason = unavailableReason and _OpenUnavailableReason or nil,
                    }

                    if (coords[1] == -1 or coords[2] == -1) then
                        local dungeonLocation = ZoneDB:GetDungeonLocation(zone)
                        if dungeonLocation then
                            for _, value in ipairs(dungeonLocation) do
                                QuestieMap:DrawWorldIcon(data, value[1], value[2], value[3])
                                added = added + 1
                            end
                        end
                    else
                        local icon = QuestieMap:DrawWorldIcon(data, zone, coords[1], coords[2], coords[3])
                        if starter.waypoints then
                            -- This is only relevant for waypoint drawing
                            starterIcons[zone] = icon
                            if not starterLocs[zone] then
                                starterLocs[zone] = {coords[1], coords[2]}
                            end
                        end
                        if icon then
                            tinsert(alreadyAddedSpawns, coords)
                            added = added + 1
                        end
                    end
                end
            end
        end
    end

    -- Only for NPCs since objects do not move
    if starter.waypoints then
        for zone, waypoints in pairs(starter.waypoints or {}) do
            if not dungeons[zone] and waypoints[1] and waypoints[1][1] and waypoints[1][1][1] then
                if not starterIcons[zone] then
                    ---@type IconData
                    local data = {
                        Id = quest.Id,
                        Icon = QuestieLib.GetQuestIcon(quest),
                        GetIconScale = _GetIconScaleForAvailable,
                        IconScale = _GetIconScaleForAvailable(),
                        Type = "available",
                        QuestData = quest,
                        Name = starterName,
                        IsObjectiveNote = false,
                        StarterType = starterType,
                        DropperRank = dropperRank,
                        Unavailable = unavailableReason and true or nil,
                        UnavailableReason = unavailableReason,
                        OpenUnavailableReason = unavailableReason and _OpenUnavailableReason or nil,
                    }
                    starterIcons[zone] = QuestieMap:DrawWorldIcon(data, zone, waypoints[1][1][1], waypoints[1][1][2])
                    starterLocs[zone] = {waypoints[1][1][1], waypoints[1][1][2]}
                    added = added + 1
                end
                -- By now tooltipKey names the NPC or object, also when the quest starts from an item
                -- it drops, so every quest of one NPC shares his route. The route of an NPC killed for
                -- the starting item is hostile like an objective's.
                QuestieMap:DrawWaypoints(starterIcons[zone], tooltipKey, waypoints, zone, killedForItem)
            end
        end
    end
    return added
end

_HasProperDistanceToAlreadyAddedSpawns = function(coords, alreadyAddedSpawns)
    for _, alreadyAdded in pairs(alreadyAddedSpawns) do
        local distance = QuestieLib.GetSpawnDistance(alreadyAdded, coords)
        -- 28 seems like a good distance. The NPC Denalan in Teldrassil shows both spawns for the quests
        if distance < Questie.db.profile.spawnFilterDistance then
            return false
        end
    end
    return true
end

_GetIconScaleForAvailable = function()
    return Questie.db.profile.availableScale or 1.3
end

--- Quests outside the player's level capability are never offered by an NPC in the game, so their
--- absence from the gossip/greeting UI is not evidence that they are unavailable today. Such quests
--- must not be hidden or broadcast as unavailable.
--- This scenario can happen though when players use a non-default "Which available quests should be displayed"
--- setting and show quests which are not available yet due to level restrictions.
---@param questId QuestId
---@return boolean
_CanNpcOfferQuestToPlayer = function(questId)
    local playerLevel = QuestiePlayer.GetPlayerLevel()
    local _, requiredLevel, requiredMaxLevel = QuestieLib.GetEffectiveQuestLevel(questId, playerLevel)
    if requiredLevel and requiredLevel > playerLevel then
        return false
    end
    if requiredMaxLevel and requiredMaxLevel ~= 0 and playerLevel > requiredMaxLevel then
        return false
    end
    return true
end

---@param questId QuestId
---@param npcId NpcId
_MarkQuestAsUnavailableFromNPC = function(questId, npcId)
    unavailableQuestsDeterminedByTalking[questId] = true
    availableQuestsByNpc[npcId][questId] = nil

    if (not unavailableDailyQuestsByNpc[npcId]) then
        unavailableDailyQuestsByNpc[npcId] = {}
    end
    unavailableDailyQuestsByNpc[npcId][questId] = true
end
