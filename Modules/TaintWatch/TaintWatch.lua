-- luacheck: read globals C_RestrictedActions C_EventUtils
---@class TaintWatch
local TaintWatch = QuestieLoader:CreateModule("TaintWatch")
---@class TaintWatchPrivate
local _TaintWatch = TaintWatch.private

---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")

-- Forever blocks Blizzard code that runs with Questie's taint, often long after the Questie call that caused it.
-- TaintWatch records Questie's risky calls and checks Blizzard state for taint, so a report of the first taint
-- and the later blocked action shows what led to it. It only reads Blizzard state and never calls protected code.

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

_TaintWatch.notes = {}
-- The first time of each Questie action, as the taint it caused often shows long after the last notes dropped it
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

-- On Forever 71427, encounter end and chat release shared a GetTime() value. The clocks have different origins,
-- so measure offsets from TaintWatch's first precise reading in each frame, shared across all report sections.
local lastFrame, firstReading

local function _Timestamp()
    local frame = GetTime()
    local precise = GetTimePreciseSec and GetTimePreciseSec() or frame
    if frame ~= lastFrame then
        lastFrame, firstReading = frame, precise
    end
    return frame, (precise - firstReading) * 1000
end

---Count repeated calls together so bulk pin updates do not push older actions out.
---@param label string
---@param detail any?
---@param kind? "func"|"skip"|"hook"|"event" Only calls Questie attempts belong in the first-action history.
---@param context table? Restriction state sampled at the time of this note.
function TaintWatch.Note(label, detail, kind, context)
    if not _TaintWatch.IsEnabled() then
        return
    end
    local now, offset = _Timestamp()
    local notes = _TaintWatch.notes
    local combat = InCombatLockdown()
    kind = kind or "func"
    if kind == "func" and not seenActions[label] then
        seenActions[label] = true
        table.insert(_TaintWatch.firstActions, {time = now, offset = offset, label = label, detail = detail, combat = combat})
    end
    -- Preserve individual chat decisions, restriction samples and blocked actions.
    if not context and (kind ~= "event" or BREADCRUMB_EVENTS[label]) then
        for i = #notes, math.max(1, #notes - NOTE_COALESCE_DEPTH + 1), -1 do
            local note = notes[i]
            if note.kind == kind and note.label == label and note.detail == detail and note.combat == combat
                and (now - note.time) < NOTE_COALESCE_SECONDS then
                note.count = note.count + 1
                note.time, note.offset = now, offset
                -- A repeated note represents its latest occurrence. Keep insertion order even when both clocks tie.
                if i ~= #notes then
                    table.remove(notes, i)
                    table.insert(notes, note)
                end
                return
            end
        end
    end

    table.insert(notes, {
        time = now,
        offset = offset,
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

local function _TimingLegend()
    if not GetTimePreciseSec then
        return "Only frame time is available. All offsets are zero."
    end
    return "Frames are seconds since addon load. Offsets start at the first observation in each frame."
end

local function _FormatFrame(frame, now)
    local age = now and frame ~= now and (" (-%.3fs)"):format(now - frame) or ""
    return ("Frame %.3fs%s"):format(frame - START_TIME, age)
end

local CONTEXT_FIELDS = {"Chat", "Map", "Encounter", "Combat", "instance", "group", "realmRestricted"}

local function _FormatContext(context, previous)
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
    if not context.send and (not previous or context.locked ~= previous.locked) then
        fields[#fields + 1] = "locked=" .. context.locked
    end
    return table.concat(fields, " ")
end

local NOTE_TAGS = {func = "[func]  ", skip = "[func]  ", hook = "[hook]  ", event = "[event] "}

local function _FormatTimeline(entries, now)
    if #entries == 0 then
        return "  none"
    end
    local lines = {}
    local frame, header, combat, context
    for _, entry in ipairs(entries) do
        if entry.time ~= frame then
            frame, combat, context = entry.time, entry.combat, nil
            header = #lines + 1
            lines[header] = "  " .. _FormatFrame(frame, now) .. (combat and " (combat)" or "")
        end
        local line = ("    +%.3f ms %s%s"):format(entry.offset, NOTE_TAGS[entry.kind or "func"], entry.label)
        if entry.detail ~= nil then line = line .. " " .. tostring(entry.detail) end
        if entry.count and entry.count > 1 then line = line .. " x" .. entry.count end
        if entry.combat ~= combat then
            combat = entry.combat
            line = line .. (combat and " (combat)" or " (out of combat)")
        end
        -- Encounter and chat can unlock in the same frame. Show the first sample once, then only changed fields.
        if entry.context then
            local changes = _FormatContext(entry.context, context)
            if not context then
                -- A chat sample can follow other actions in this frame. Its state is only known from that point.
                local sampledAt = #lines > header and ("At +%.3f ms  "):format(entry.offset) or ""
                lines[header] = lines[header] .. "\n    " .. sampledAt .. changes
            elseif changes ~= "" then
                line = line .. " " .. changes
            end
            context = entry.context
        end
        lines[#lines + 1] = line
    end
    return table.concat(lines, "\n")
end

local CHAT_EVENTS = {ADDON_RESTRICTION_STATE_CHANGED = true, ENCOUNTER_START = true, ENCOUNTER_END = true}

local function _ChatContext()
    local types = Enum.AddOnRestrictionType
    local state = C_RestrictedActions.GetAddOnRestrictionState
    local _, instance = IsInInstance()
    local group = IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and "instance" or IsInGroup() and "home" or "solo"
    local realmCheck = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
    return {
        Chat = state(types.Chat), Map = state(types.Map), Encounter = state(types.Encounter), Combat = state(types.Combat),
        instance = instance, group = group, realmRestricted = realmCheck and tostring(realmCheck()) or "unavailable",
    }
end

local function _ChatSnapshot(locked)
    -- An optional diagnostic query must never prevent an otherwise eligible send.
    local ok, result = pcall(_ChatContext)
    local context = ok and result or {}
    context.locked = locked == nil and "unavailable" or tostring(locked)
    return context
end

local function _SampleTransition(label)
    local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    TaintWatch.Note(label, nil, "event", _ChatSnapshot(check and check()))
end

local function _TraceTransition(event, restriction, state)
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then
        event = ("%s(%d,%d)"):format(event, restriction, state)
    end
    -- Forever 71427 reported Chat Activating with lockdown still false. No Active event followed.
    _SampleTransition(event)
    C_Timer.After(0, function()
        if _TaintWatch.IsEnabled() then
            _SampleTransition(event .. " (next update)")
        end
    end)
end

---Use the guard's reading so diagnostics describe the exact decision. Never collect the message.
---@param trigger string Short diagnostic label for the action that triggered the send.
---@param channel string
---@param locked boolean? Nil when the client has no chat lockdown query.
function TaintWatch.TraceChatSend(trigger, channel, locked)
    if not _TaintWatch.IsEnabled() then
        return
    end
    local status = locked and "skipped, locked" or (locked == nil and "lockdown unavailable" or "unlocked")
    local detail = ("%s %s (%s)"):format(channel, trigger, status)
    local context = _ChatSnapshot(locked)
    context.send = true
    TaintWatch.Note("SendChatMessage", detail, locked and "skip" or "func", context)
end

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
        notes = _FormatTimeline(_TaintWatch.notes, frame),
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
        _TraceTransition(event, ...)
    elseif BREADCRUMB_EVENTS[event] then
        local detail = ...
        TaintWatch.Note(event, type(detail) == "number" and detail or nil, "event")
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local addonName, func = ...
        if addonName == "Questie" then
            local title = event .. " " .. tostring(func)
            -- Record even repeated refusals. Timing alone cannot identify the call that WoW blocked.
            TaintWatch.Note(event, tostring(func), "event")
            _TaintWatch.Report(event .. ":" .. tostring(func), title)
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
        ("%s +%.3f ms"):format(_FormatFrame(now), offset),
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
        table.insert(lines, ("  %s +%.3f ms %s tainted by %s%s"):format(
            _FormatFrame(capture.time, now), capture.offset, capture.label, capture.taintedBy, capture.combat and " (combat)" or ""))
        table.insert(lines, "  Actions and events before it:")
        table.insert(lines, "  " .. capture.notes:gsub("\n", "\n  "))
        if capture.stack then
            table.insert(lines, "  Stack:")
            table.insert(lines, "    " .. capture.stack:gsub("\n", "\n    "))
        end
    end
    for _, capture in ipairs(_TaintWatch.otherCaptures) do
        table.insert(lines, ("Also tainted: %s +%.3f ms %s by %s%s"):format(
            _FormatFrame(capture.time, now), capture.offset, capture.label, capture.taintedBy, capture.combat and " (combat)" or ""))
    end
    table.insert(lines, "First time of each Questie action this session:")
    table.insert(lines, _FormatTimeline(_TaintWatch.firstActions, now))
    table.insert(lines, "Last actions and events:")
    table.insert(lines, _FormatTimeline(_TaintWatch.notes, now))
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

