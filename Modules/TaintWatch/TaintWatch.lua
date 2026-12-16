local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class TaintWatch
local TaintWatch = QuestieLoader:CreateModule("TaintWatch")
---@class TaintWatchPrivate
local _TaintWatch = TaintWatch.private

---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")

-- On Forever, a blocked action can follow a tainted write by several minutes. Keep the first observed
-- taint and the actions leading up to it alongside recent calls, hooks and events. TaintWatch only observes.

-- Debug can be enabled later. All frame headings are relative to addon load.
local START_TIME = GetTime()
local MAX_NOTES = 40
local MAX_CAPTURES = 5
local NOTE_COALESCE_SECONDS = 1
local NOTE_COALESCE_DEPTH = 3
local POLL_INTERVAL = 1
local STACK_LEVELS = 25
local QUESTIE = "Questie"

-- Blizzard events that show what the player was doing around Questie's actions
local BREADCRUMB_EVENTS = {
    PLAYER_REGEN_DISABLED = true,
    PLAYER_REGEN_ENABLED = true,
    PLAYER_ENTERING_WORLD = true,
    WORLD_MAP_OPEN = true,
    SUPER_TRACKING_CHANGED = true,
    QUEST_ACCEPTED = true,
    QUEST_DETAIL = true,
    GOSSIP_SHOW = true,
    EDIT_MODE_LAYOUTS_UPDATED = true,
}

---@alias TaintWatchNoteKind "func"|"skip"|"hook"|"event"

---@class TaintWatchNote
---@field time number Frame time in GetTime() seconds.
---@field offset number Milliseconds since the first observation in this frame.
---@field kind TaintWatchNoteKind
---@field label string
---@field detail? any
---@field combat boolean
---@field count number
---@field context? TaintWatchChatContext

---@type TaintWatchNote[]
_TaintWatch.notes = {}
---@type TaintWatchNote[]
_TaintWatch.firstActions = {}
local seenActions = {}
_TaintWatch.captures = {}
_TaintWatch.otherCaptures = {}
_TaintWatch.reported = {}
_TaintWatch.lastStatus = {}
_TaintWatch.active = false

---TaintWatch only works while Questie's debug mode is enabled. The hooks stay installed after debug is disabled
---until the next reload, but they do nothing.
---@return boolean
function _TaintWatch.IsEnabled()
    return _TaintWatch.active and Questie.db ~= nil and Questie.db.profile.debugEnabled == true
end

-- Recording the timeline

local lastFrame, firstReading

---On Forever 71427, encounter end and chat release shared a GetTime() value. The clocks have different
---origins, so all report sections measure offsets from the same first precise reading in each frame.
---@return number frameTime GetTime() in seconds.
---@return number offsetMs Zero when the precise clock is unavailable.
local function _Timestamp()
    local frame = GetTime()
    local precise = GetTimePreciseSec and GetTimePreciseSec() or frame
    if frame ~= lastFrame then
        lastFrame, firstReading = frame, precise
    end
    return frame, (precise - firstReading) * 1000
end

---Chat samples and refusals must stay between the actions that preceded and followed them.
---@param label string
---@param kind TaintWatchNoteKind
---@param context TaintWatchChatContext?
---@return boolean
local function _CanCoalesce(label, kind, context)
    return context == nil and (kind ~= "event" or BREADCRUMB_EVENTS[label] == true)
end

---Look back a few entries because pin operations often alternate between acquiring and removing pins.
---@param label string
---@param detail any?
---@param kind TaintWatchNoteKind
---@param combat boolean
---@param frameTime number GetTime() in seconds.
---@return integer? index Matching note within the coalescing window.
local function _FindRecentNote(label, detail, kind, combat, frameTime)
    local notes = _TaintWatch.notes
    for i = #notes, math.max(1, #notes - NOTE_COALESCE_DEPTH + 1), -1 do
        local note = notes[i]
        if not _CanCoalesce(note.label, note.kind, note.context) then
            break
        end
        if note.kind == kind and note.label == label and note.detail == detail and note.combat == combat
            and frameTime - note.time < NOTE_COALESCE_SECONDS then
            return i
        end
    end
end

---Record a call just before Questie makes it. Only attempted calls enter the first-action history.
---@param label string Stable action or event name.
---@param detail any? Public diagnostic value, such as a quest ID or frame name.
---@param kind TaintWatchNoteKind? Defaults to "func" for calls made by Questie.
---@param context TaintWatchChatContext? Chat restrictions sampled with this note.
function TaintWatch.Note(label, detail, kind, context)
    if not _TaintWatch.IsEnabled() then
        return
    end
    local frameTime, offsetMs = _Timestamp()
    local combat = InCombatLockdown()
    kind = kind or "func"

    -- Keep a separate copy. Coalescing updates the most recent time, and the note can later be evicted.
    if kind == "func" and not seenActions[label] then
        seenActions[label] = true
        table.insert(_TaintWatch.firstActions, {
            time = frameTime, offset = offsetMs, kind = kind, label = label, detail = detail, combat = combat, count = 1,
        })
    end

    local notes = _TaintWatch.notes
    local index = _CanCoalesce(label, kind, context) and _FindRecentNote(label, detail, kind, combat, frameTime)
    if index then
        local note = notes[index]
        note.count = note.count + 1
        note.time, note.offset = frameTime, offsetMs
        -- Keep the order of the latest occurrences even when both clocks tie.
        if index ~= #notes then
            table.remove(notes, index)
            table.insert(notes, note)
        end
        return
    end

    table.insert(notes, {
        time = frameTime,
        offset = offsetMs,
        kind = kind,
        label = label,
        detail = detail,
        count = 1,
        combat = combat,
        context = context,
    })
    if #notes > MAX_NOTES then
        table.remove(notes, 1)
    end
end

-- Chat restriction samples

local CHAT_EVENTS = {ADDON_RESTRICTION_STATE_CHANGED = true, ENCOUNTER_START = true, ENCOUNTER_END = true}

---@class TaintWatchChatContext
---@field locked string Chat lockdown at the event or send, or "unavailable" when the client lacks the query.
---@field Chat? Enum.AddOnRestrictionState
---@field Map? Enum.AddOnRestrictionState
---@field Encounter? Enum.AddOnRestrictionState
---@field Combat? Enum.AddOnRestrictionState
---@field instance? string
---@field group? string
---@field realmRestricted? string Realm policy is recorded for diagnosis only.

---@param lockdownReading string
---@return TaintWatchChatContext
local function _ReadChatContext(lockdownReading)
    local types = Enum.AddOnRestrictionType
    local getState = C_RestrictedActions.GetAddOnRestrictionState
    local _, instance = IsInInstance()
    local group = "solo"
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        group = "instance"
    elseif IsInGroup() then
        group = "home"
    end
    local realmCheck = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
    return {
        locked = lockdownReading,
        Chat = getState(types.Chat),
        Map = getState(types.Map),
        Encounter = getState(types.Encounter),
        Combat = getState(types.Combat),
        instance = instance,
        group = group,
        realmRestricted = realmCheck and tostring(realmCheck()) or "unavailable",
    }
end

---Keep the lockdown reading even if another diagnostic query fails. Debugging must never prevent a send.
---@param locked boolean?
---@return TaintWatchChatContext
local function _ChatSnapshot(locked)
    local reading = locked == nil and "unavailable" or tostring(locked)
    local ok, context = pcall(_ReadChatContext, reading)
    return ok and context or {locked = reading}
end

---@param label string
local function _SampleTransition(label)
    local inChatLockdown = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    local locked = inChatLockdown and inChatLockdown()
    TaintWatch.Note(label, nil, "event", _ChatSnapshot(locked))
end

---@param label string Encounter event name or restriction event with its type and state.
local function _TraceTransition(label)
    -- On Forever 71427 the Chat Activating event fired before lockdown took effect. No Active event
    -- followed, so sample again on the next update. Neither sample controls later sends.
    _SampleTransition(label)
    C_Timer.After(0, function()
        if _TaintWatch.IsEnabled() then
            _SampleTransition(label .. " (next update)")
        end
    end)
end

---Record the guard's decision without querying lockdown again or retaining the message.
---@param trigger string Short diagnostic label for the action that triggered the send.
---@param channel string
---@param locked boolean? Nil when the client has no chat lockdown query.
function TaintWatch.TraceChatSend(trigger, channel, locked)
    if not _TaintWatch.IsEnabled() then
        return
    end
    local status = "unlocked"
    if locked then
        status = "skipped, locked"
    elseif locked == nil then
        status = "lockdown unavailable"
    end
    local detail = ("%s %s (%s)"):format(channel, trigger, status)
    TaintWatch.Note("SendChatMessage", detail, locked and "skip" or "func", _ChatSnapshot(locked))
end

-- Formatting the timeline

local function _TimingLegend()
    if not GetTimePreciseSec then
        return "Only frame time is available. All offsets are zero."
    end
    return "Frames are seconds since addon load. Offsets start at the first observation in each frame."
end

---@param frameTime number GetTime() in seconds.
---@return string
local function _FormatElapsedTime(frameTime)
    return ("%.3fs"):format(frameTime - START_TIME)
end

local CONTEXT_FIELDS = {"Chat", "Map", "Encounter", "Combat", "instance", "group", "realmRestricted"}

---@param context TaintWatchChatContext
---@param previous TaintWatchChatContext? The preceding sample in this frame.
---@param kind TaintWatchNoteKind
local function _FormatRestrictionChanges(context, previous, kind)
    local fields = {}
    if context.Chat == nil and (not previous or previous.Chat ~= nil) then
        fields[1] = "context unavailable"
    end
    for _, key in ipairs(CONTEXT_FIELDS) do
        if context[key] ~= nil and (not previous or context[key] ~= previous[key]) then
            fields[#fields + 1] = key .. "=" .. tostring(context[key])
        end
    end
    -- SendChatMessage already shows its own reading beside the channel and trigger.
    if kind == "event" and (not previous or context.locked ~= previous.locked) then
        fields[#fields + 1] = "locked=" .. context.locked
    end
    return table.concat(fields, " ")
end

local NOTE_TAGS = {func = "[func]  ", skip = "[func]  ", hook = "[hook]  ", event = "[event] "}

---@param note TaintWatchNote
local function _FormatNote(note)
    local line = ("    +%.3f ms %s%s"):format(note.offset, NOTE_TAGS[note.kind], note.label)
    if note.detail ~= nil then
        line = line .. " " .. tostring(note.detail)
    end
    if note.count > 1 then
        line = line .. " x" .. note.count
    end
    return line
end

---Group notes in recording order. Combat and chat restrictions can both change within a frame.
---@param notes TaintWatchNote[]
local function _FormatTimeline(notes)
    if #notes == 0 then
        return "  none"
    end
    local lines = {}
    local frameTime, headerIndex, combat, previousSample
    for _, note in ipairs(notes) do
        if note.time ~= frameTime then
            frameTime = note.time
            combat = note.combat
            previousSample = nil
            headerIndex = #lines + 1
            lines[headerIndex] = "  Frame " .. _FormatElapsedTime(frameTime) .. (combat and " (combat)" or "")
        end

        local line = _FormatNote(note)
        if note.combat ~= combat then
            combat = note.combat
            line = line .. (combat and " (combat)" or " (out of combat)")
        end

        -- Put the first sample in the heading. If earlier actions lack a reading, say when the sample was taken.
        if note.context then
            local changes = _FormatRestrictionChanges(note.context, previousSample, note.kind)
            if not previousSample then
                local sampledAt = #lines > headerIndex and ("At +%.3f ms  "):format(note.offset) or ""
                lines[headerIndex] = lines[headerIndex] .. "\n    " .. sampledAt .. changes
            elseif changes ~= "" then
                line = line .. " " .. changes
            end
            previousSample = note.context
        end
        lines[#lines + 1] = line
    end
    return table.concat(lines, "\n")
end

-- Taint captures

---@param tbl any
---@param key any
---@return string? taintedBy The addon that tainted the value, nil when it is secure or can not be checked
function _TaintWatch.GetTaint(tbl, key)
    if type(tbl) ~= "table" or type(key) ~= "string" then
        return nil
    end
    local secure, taintedBy = issecurevariable(tbl, key)
    if secure then
        return nil
    end
    return taintedBy or "unknown"
end

---Finds where a capture would be stored. Other addons' taint is kept apart, so it can not use up the slots
---for Questie's taint.
---@param label string
---@param taintedBy string
---@return table[]? captures The list the capture belongs to, nil when it would be discarded
function _TaintWatch.GetCaptureList(label, taintedBy)
    local previous = _TaintWatch.lastStatus[label]
    if previous == taintedBy or previous == QUESTIE then
        return nil
    end

    local captures = taintedBy == QUESTIE and _TaintWatch.captures or _TaintWatch.otherCaptures
    if #captures >= MAX_CAPTURES then
        return nil
    end
    return captures
end

---Stores the first time a watched value becomes tainted. Only Questie's first capture of the session is reported.
---@param label string
---@param taintedBy string
---@param stack string?
function _TaintWatch.Capture(label, taintedBy, stack)
    local captures = _TaintWatch.GetCaptureList(label, taintedBy)
    if (not captures) then
        return
    end
    _TaintWatch.lastStatus[label] = taintedBy

    local frame, offset = _Timestamp()
    table.insert(captures, {
        time = frame,
        offset = offset,
        label = label,
        taintedBy = taintedBy,
        combat = InCombatLockdown(),
        stack = stack,
        notes = _FormatTimeline(_TaintWatch.notes),
    })

    if taintedBy == QUESTIE then
        _TaintWatch.Report("taint", label .. " was tainted by " .. taintedBy)
    end
end

---Checks a value right after Blizzard code wrote it, so the stack still shows the caller.
---The stack is only built for a capture that will be stored.
---@param label string
---@param tbl any
---@param key string
function _TaintWatch.CheckWrite(label, tbl, key)
    if (not _TaintWatch.IsEnabled()) or _TaintWatch.lastStatus[label] == QUESTIE then
        return
    end
    local taintedBy = _TaintWatch.GetTaint(tbl, key)
    if taintedBy and _TaintWatch.GetCaptureList(label, taintedBy) then
        _TaintWatch.Capture(label, taintedBy, debugstack(2, STACK_LEVELS, 0))
    end
end

---@return table? pin Blizzard's quest blob pin on the world map
function _TaintWatch.FindQuestBlobPin()
    if (not WorldMapFrame) or type(WorldMapFrame.dataProviders) ~= "table" then
        return nil
    end
    for provider in pairs(WorldMapFrame.dataProviders) do
        local pin = type(provider) == "table" and provider.pin
        if type(pin) == "table" and pin.pinTemplate == "QuestBlobPinTemplate" then
            return pin
        end
    end
    return nil
end

---@return table<number, {label: string, getTable: fun(): any, key: string}>
function _TaintWatch.GetPolledValues()
    local values = {}
    local function Add(label, getTable, key)
        table.insert(values, {label = label, getTable = getTable, key = key})
    end

    local function WorldMap() return WorldMapFrame end
    for _, key in ipairs({"mapID", "pinPools", "pinSuppressionDirty", "pinNudgingDirty", "pinPostProcessDirty", "pinsToNudge", "pinSuppressors"}) do
        Add("WorldMapFrame." .. key, WorldMap, key)
    end

    local function ScrollContainer() return WorldMapFrame and WorldMapFrame.ScrollContainer end
    for _, key in ipairs({"currentScale", "targetScale", "currentScrollX", "targetScrollX", "currentScrollY", "targetScrollY"}) do
        Add("ScrollContainer." .. key, ScrollContainer, key)
    end

    Add("pinPools.QuestPinTemplate", function() return WorldMapFrame and WorldMapFrame.pinPools end, "QuestPinTemplate")
    local function QuestPinPool() return WorldMapFrame and WorldMapFrame.pinPools and WorldMapFrame.pinPools.QuestPinTemplate end
    Add("QuestPinPool.activeObjects", QuestPinPool, "activeObjects")
    Add("QuestPinPool.inactiveObjects", QuestPinPool, "inactiveObjects")

    for _, key in ipairs({"mapAllowsBlobs", "questID", "focusedQuestID", "highlightedQuestID", "dirty"}) do
        Add("QuestBlobPin." .. key, _TaintWatch.FindQuestBlobPin, key)
    end

    Add("QuestDetailScrollChildFrame.alphaDependentText", function() return QuestDetailScrollChildFrame end, "alphaDependentText")

    local function QuestDetails() return QuestMapFrame and QuestMapFrame.DetailsFrame end
    for _, key in ipairs({"questID", "returnMapID", "questMapID"}) do
        Add("QuestMapFrame.DetailsFrame." .. key, QuestDetails, key)
    end

    local function Tracker() return ObjectiveTrackerFrame end
    for _, key in ipairs({"dirty", "dirtyCallback", "layoutParent"}) do
        Add("ObjectiveTrackerFrame." .. key, Tracker, key)
    end
    local function TrackerLayout() return ObjectiveTrackerFrame and ObjectiveTrackerFrame.layoutParent end
    for _, key in ipairs({"showingFrames", "isDirty", "dirty"}) do
        Add("ObjectiveTrackerFrame.layoutParent." .. key, TrackerLayout, key)
    end
    for _, name in ipairs({"QuestObjectiveTracker", "ScenarioObjectiveTracker", "CampaignQuestObjectiveTracker"}) do
        Add(name .. ".isDirty", function() return _G[name] end, "isDirty")
    end

    -- Blizzard keeps the layout of the tracker, the durability frame and similar frames in these containers
    for _, name in ipairs({"RightManagedFrameContainer", "BottomManagedFrameContainer", "PlayerBottomManagedFrameContainer"}) do
        Add(name .. ".showingFrames", function() return _G[name] end, "showingFrames")
    end

    return values
end

function _TaintWatch.Poll()
    if (not _TaintWatch.IsEnabled()) then
        return
    end
    for _, value in ipairs(_TaintWatch.polledValues) do
        if _TaintWatch.lastStatus[value.label] ~= QUESTIE then
            local taintedBy = _TaintWatch.GetTaint(value.getTable(), value.key)
            if taintedBy then
                _TaintWatch.Capture(value.label, taintedBy, nil)
            end
        end
    end
end

---Hooks run after Blizzard's code and only read what it wrote. hooksecurefunc and HookScript keep the hooked code secure.
function _TaintWatch.InstallHooks()
    local scrollContainer = WorldMapFrame and WorldMapFrame.ScrollContainer
    if scrollContainer and scrollContainer.MarkCanvasDirty then
        hooksecurefunc(scrollContainer, "MarkCanvasDirty", function(self)
            _TaintWatch.CheckWrite("ScrollContainer.currentScale", self, "currentScale")
            _TaintWatch.CheckWrite("ScrollContainer.currentScrollX", self, "currentScrollX")
            _TaintWatch.CheckWrite("ScrollContainer.currentScrollY", self, "currentScrollY")
        end)
    end

    local blobPin = _TaintWatch.FindQuestBlobPin()
    if blobPin and blobPin.OnMapChanged then
        hooksecurefunc(blobPin, "OnMapChanged", function(self)
            _TaintWatch.CheckWrite("QuestBlobPin.mapAllowsBlobs", self, "mapAllowsBlobs")
        end)
    end

    if QuestFrameDetailPanel and QuestDetailScrollChildFrame then
        QuestFrameDetailPanel:HookScript("OnShow", function()
            _TaintWatch.CheckWrite("QuestDetailScrollChildFrame.alphaDependentText", QuestDetailScrollChildFrame, "alphaDependentText")
        end)
    end

    if WorldMapFrame and WorldMapFrame.HookScript then
        WorldMapFrame:HookScript("OnShow", function() TaintWatch.Note("WorldMapFrame:OnShow", nil, "hook") end)
        WorldMapFrame:HookScript("OnHide", function() TaintWatch.Note("WorldMapFrame:OnHide", nil, "hook") end)
    end

    -- Blizzard's panel manager keeps the open panels. Code that changes them tainted taints every later panel.
    for _, functionName in ipairs({"ShowUIPanel", "HideUIPanel", "CloseSpecialWindows"}) do
        if _G[functionName] then
            hooksecurefunc(functionName, function(frame)
                local isFrame = type(frame) == "table" and frame.GetName and (not frame:IsForbidden())
                TaintWatch.Note(functionName, isFrame and frame:GetName() or nil, "hook")
            end)
        end
    end

    if ObjectiveTrackerFrame and ObjectiveTrackerFrame.MarkDirty then
        hooksecurefunc(ObjectiveTrackerFrame, "MarkDirty", function(self)
            _TaintWatch.CheckWrite("ObjectiveTrackerFrame.dirty", self, "dirty")
        end)
    end
end

---@param event string
---@param ... any
function _TaintWatch.OnEvent(_, event, ...)
    if (not _TaintWatch.IsEnabled()) then
        return
    end
    if CHAT_EVENTS[event] then
        if event == "ADDON_RESTRICTION_STATE_CHANGED" then
            ---@type Enum.AddOnRestrictionType, Enum.AddOnRestrictionState
            local restriction, state = ...
            _TraceTransition(("%s(%d,%d)"):format(event, restriction, state))
        else
            _TraceTransition(event)
        end
    elseif BREADCRUMB_EVENTS[event] then
        local detail = ...
        TaintWatch.Note(event, type(detail) == "number" and detail or nil, "event")
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local addonName, func = ...
        if addonName == QUESTIE then
            -- Keep every refusal in the timeline, even when UNKNOWN() already produced a report.
            -- Use the stack to identify the call. Nearby timestamps alone cannot establish the cause.
            local action = tostring(func)
            TaintWatch.Note(event, action, "event")
            _TaintWatch.Report(event .. ":" .. action, event .. " " .. action)
        end
    elseif event == "LUA_WARNING" then
        for i = 1, select("#", ...) do
            local text = select(i, ...)
            if type(text) == "string" and text:find("Questie", 1, true) then
                -- Strip numbers so repeats of the same warning are reported once
                _TaintWatch.Report("warning:" .. text:gsub("%d+", ""), "LUA_WARNING " .. text)
                return
            end
        end
    end
end

---@return string
function _TaintWatch.GetOtherAddons()
    local names = {}
    if C_AddOns and C_AddOns.GetNumAddOns then
        for i = 1, C_AddOns.GetNumAddOns() do
            local name = C_AddOns.GetAddOnInfo(i)
            if name and C_AddOns.IsAddOnLoaded(i) and name ~= "Questie" then
                table.insert(names, name)
            end
        end
    end
    return table.concat(names, ", ")
end

---@param title string
---@return string
function _TaintWatch.BuildReport(title)
    local now, offset = _Timestamp()
    local _, build = GetBuildInfo()
    local lines = {
        "Questie TaintWatch: " .. title,
        ("Reported at: %s +%.3f ms"):format(_FormatElapsedTime(now), offset),
        _TimingLegend(),
        ("Questie %s, client build %s, combat=%s, questPOI=%s"):format(
            QuestieLib:GetAddonVersionString(), tostring(build), tostring(InCombatLockdown()), tostring(GetCVar("questPOI"))),
        "Other addons: " .. _TaintWatch.GetOtherAddons(),
        "Taint captures:",
    }
    if #_TaintWatch.captures == 0 then
        table.insert(lines, "  none")
    end
    for _, capture in ipairs(_TaintWatch.captures) do
        table.insert(lines, ("  Frame %s +%.3f ms %s tainted by %s%s"):format(
            _FormatElapsedTime(capture.time), capture.offset, capture.label, capture.taintedBy, capture.combat and " (combat)" or ""))
        table.insert(lines, "  Actions and events before it:")
        table.insert(lines, "  " .. capture.notes:gsub("\n", "\n  "))
        if capture.stack then
            table.insert(lines, "  Stack:")
            table.insert(lines, "    " .. capture.stack:gsub("\n", "\n    "))
        end
    end
    for _, capture in ipairs(_TaintWatch.otherCaptures) do
        table.insert(lines, ("Also tainted: Frame %s +%.3f ms %s by %s%s"):format(
            _FormatElapsedTime(capture.time), capture.offset, capture.label, capture.taintedBy, capture.combat and " (combat)" or ""))
    end
    table.insert(lines, "First time of each Questie action this session:")
    table.insert(lines, _FormatTimeline(_TaintWatch.firstActions))
    table.insert(lines, "Last actions and events:")
    table.insert(lines, _FormatTimeline(_TaintWatch.notes))
    return table.concat(lines, "\n")
end

---Hands a report to the error handler, so BugSack keeps it without interrupting anything. Once per key and session.
---BugGrabber only prints messages that mention it to the chat instead of storing them, so its name is altered.
---@param key string
---@param title string
function _TaintWatch.Report(key, title)
    if (not _TaintWatch.IsEnabled()) or _TaintWatch.reported[key] then
        return
    end
    _TaintWatch.reported[key] = true
    geterrorhandler()((_TaintWatch.BuildReport(title):gsub("BugGrabber", "Bug Grabber")))
end

---Starts the watchers. Safe to call again, e.g. when debug mode is enabled later in the session.
function TaintWatch.Initialize()
    if _TaintWatch.active or (not Questie.IsForever) or (not Questie.db.profile.debugEnabled) then
        return
    end
    _TaintWatch.active = true

    _TaintWatch.polledValues = _TaintWatch.GetPolledValues()
    _TaintWatch.InstallHooks()

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
    eventFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    eventFrame:RegisterEvent("LUA_WARNING")
    for event in pairs(BREADCRUMB_EVENTS) do
        eventFrame:RegisterEvent(event)
    end
    for event in pairs(CHAT_EVENTS) do
        if C_EventUtils.IsEventValid(event) then
            eventFrame:RegisterEvent(event)
        end
    end
    eventFrame:SetScript("OnEvent", _TaintWatch.OnEvent)

    C_Timer.NewTicker(POLL_INTERVAL, _TaintWatch.Poll)
end

