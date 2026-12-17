dofile("setupTests.lua")

describe("TaintWatch", function()
    ---@type TaintWatch
    local TaintWatch
    ---@type TaintWatchPrivate
    local _TaintWatch
    local now, preciseTime, taintedValues, errorHandler, eventScript, tickerCallback
    local originals = {}
    local originalDb, originalForever, registered
    local globalNames = {"issecurevariable", "geterrorhandler", "debugstack", "GetTime", "GetCVar", "C_Timer", "CreateFrame",
                         "hooksecurefunc", "WorldMapFrame", "ObjectiveTrackerFrame", "QuestFrameDetailPanel",
                         "QuestDetailScrollChildFrame", "C_AddOns", "InCombatLockdown", "ShowUIPanel", "HideUIPanel",
                         "CloseSpecialWindows", "C_EventUtils", "C_RestrictedActions", "C_ChatInfo", "SendChatMessage", "Enum",
                         "IsInInstance", "IsInGroup", "LE_PARTY_CATEGORY_INSTANCE", "GetTimePreciseSec"}

    before_each(function()
        for _, name in ipairs(globalNames) do
            originals[name] = _G[name]
        end
        originalDb = Questie.db
        originalForever = Questie.IsForever
        Questie.db = {profile = {debugEnabled = true}}
        now = 100
        preciseTime = 7
        taintedValues = {}
        eventScript = nil
        tickerCallback = nil
        errorHandler = spy.new(function() end)

        _G.GetTime = function() return now end
        _G.GetTimePreciseSec = function() return preciseTime end
        _G.GetCVar = function() return "1" end
        _G.debugstack = function() return "stack line" end
        _G.geterrorhandler = function() return errorHandler end
        _G.issecurevariable = function(tbl, key)
            local taintedBy = taintedValues[tbl] and taintedValues[tbl][key]
            return taintedBy == nil, taintedBy
        end
        _G.hooksecurefunc = function() end
        _G.C_Timer = {NewTicker = function(_, callback) tickerCallback = callback end}
        registered = {}
        _G.C_EventUtils = {IsEventValid = function() return true end}
        _G.CreateFrame = function()
            return {
                RegisterEvent = function(_, event) registered[event] = true end,
                SetScript = function(_, _, script) eventScript = script end,
            }
        end
        _G.C_AddOns = {
            GetNumAddOns = function() return 2 end,
            GetAddOnInfo = function(index) return index == 1 and "Questie" or "OtherAddon" end,
            IsAddOnLoaded = function() return true end,
        }
        _G.WorldMapFrame = {ScrollContainer = {}, pinPools = {}, dataProviders = {}}
        _G.ObjectiveTrackerFrame = {}
        _G.QuestFrameDetailPanel = nil
        _G.QuestDetailScrollChildFrame = nil
        Questie.IsForever = true

        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetAddonVersionString = function() return "v1.0.0" end

        dofile("Modules/TaintWatch/TaintWatch.lua")
        TaintWatch = QuestieLoader:ImportModule("TaintWatch")
        _TaintWatch = TaintWatch.private
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do
            _G[name] = originals[name]
        end
        Questie.IsForever = originalForever
        Questie.db = originalDb
    end)

    describe("Note", function()
        before_each(function()
            _TaintWatch.active = true
        end)

        it("should count repeated notes within a second on one entry", function()
            TaintWatch.Note("HBD RemovePin")
            TaintWatch.Note("HBD AcquirePin")
            TaintWatch.Note("HBD RemovePin")
            TaintWatch.Note("HBD AcquirePin")

            assert.are.same(2, #_TaintWatch.notes)
            assert.are.same(2, _TaintWatch.notes[1].count)
            assert.are.same(2, _TaintWatch.notes[2].count)
        end)

        it("should add a new entry when the same note repeats after a second", function()
            TaintWatch.Note("OpenWorldMap", 1429)
            now = now + 2
            TaintWatch.Note("OpenWorldMap", 1429)

            assert.are.same(2, #_TaintWatch.notes)
        end)

        it("should add a new entry when the combat state changed", function()
            local inCombat = false
            _G.InCombatLockdown = function() return inCombat end
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")
            inCombat = true
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")

            assert.are.same(2, #_TaintWatch.notes)
            assert.is_false(_TaintWatch.notes[1].combat)
            assert.is_true(_TaintWatch.notes[2].combat)
            assert.matches("Frame 0.000s\n    +0.000 ms [func]  ObjectiveTrackerFrame:Hide\n" ..
                "    +0.000 ms [func]  ObjectiveTrackerFrame:Hide (combat)", _TaintWatch.BuildReport("test"), 1, true)
        end)

        it("should keep only the last 40 notes", function()
            for i = 1, 45 do
                TaintWatch.Note("note", i)
            end

            assert.are.same(40, #_TaintWatch.notes)
            assert.are.same(6, _TaintWatch.notes[1].detail)
        end)

        it("should keep the first time of each Questie action after its notes dropped out", function()
            TaintWatch.Note("HideUIPanel WorldMapFrame")
            now = 200
            for i = 1, 45 do
                TaintWatch.Note("note", i)
            end

            local report = _TaintWatch.BuildReport("title")

            assert.matches("First time of each Questie action this session:\n" ..
                "  Frame 0.000s\n    +0.000 ms [func]  HideUIPanel WorldMapFrame\n" ..
                "  Frame 100.000s\n    +0.000 ms [func]  note 1", report, 1, true)
        end)

        it("should not keep the first time of Blizzard events", function()
            _TaintWatch.OnEvent(nil, "QUEST_ACCEPTED", 6134)

            local report = _TaintWatch.BuildReport("title")
            assert.matches("First time of each Questie action this session:\n  none\nLast actions and events:", report, 1, true)
            assert.matches("[event] QUEST_ACCEPTED 6134", report, 1, true)
        end)

        it("keeps the original and latest times of a repeated action in their respective timelines", function()
            TaintWatch.Note("RemovePin")
            preciseTime = 7.000125
            TaintWatch.Note("AcquirePin")
            preciseTime = 7.000375
            TaintWatch.Note("RemovePin")
            now, preciseTime = 100.016, 7.016
            TaintWatch.Note("ShowMap")

            local report = _TaintWatch.BuildReport("title")
            assert.matches("+0.000 ms [func]  RemovePin\n    +0.125 ms [func]  AcquirePin", report, 1, true)
            assert.matches("+0.125 ms [func]  AcquirePin\n    +0.375 ms [func]  RemovePin x2\n" ..
                "  Frame 0.016s\n    +0.000 ms [func]  ShowMap", report, 1, true)
        end)
    end)

    describe("debug mode", function()
        it("should not start while debug is disabled", function()
            Questie.db.profile.debugEnabled = false

            TaintWatch.Initialize()

            assert.is_false(_TaintWatch.active)
            assert.is_nil(tickerCallback)
        end)

        it("should start when debug is enabled later", function()
            Questie.db.profile.debugEnabled = false
            TaintWatch.Initialize()
            now = 112.345
            Questie.db.profile.debugEnabled = true

            TaintWatch.Initialize()

            assert.is_true(_TaintWatch.active)
            assert.is_not_nil(tickerCallback)
            TaintWatch.Note("OpenWorldMap", 1429)
            now = 113
            local report = _TaintWatch.BuildReport("test")
            assert.matches("Reported at: 13.000s +0.000 ms", report, 1, true)
            assert.matches("Frame 12.345s\n    +0.000 ms [func]  OpenWorldMap 1429", report, 1, true)
        end)

        it("should not note, poll or report after debug is disabled", function()
            TaintWatch.Initialize()
            Questie.db.profile.debugEnabled = false
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            TaintWatch.Note("OpenWorldMap", 1429)
            tickerCallback()
            eventScript(nil, "ADDON_ACTION_BLOCKED", "Questie", "Frame:SetPassThroughButtons()")

            assert.are.same(0, #_TaintWatch.notes)
            assert.are.same(0, #_TaintWatch.captures)
            assert.spy(errorHandler).was.not_called()
        end)

        it("should not note before the database exists", function()
            Questie.db = nil

            assert.has_no.errors(function() TaintWatch.Note("OpenWorldMap", 1429) end)
            assert.are.same(0, #_TaintWatch.notes)
        end)
    end)

    describe("Initialize", function()
        it("should not start outside of Forever", function()
            Questie.IsForever = false

            TaintWatch.Initialize()

            assert.is_false(_TaintWatch.active)
            assert.is_nil(tickerCallback)
        end)

        it("should report the first tainted Blizzard value with the preceding Questie actions", function()
            TaintWatch.Initialize()
            TaintWatch.Note("HBD AcquirePin")
            preciseTime = 7.000625
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.truthy(report:find("Questie TaintWatch: ScrollContainer.currentScale was tainted by Questie", 1, true))
            assert.matches("Frame 0.000s +0.625 ms ScrollContainer.currentScale tainted by Questie", report, 1, true)
            assert.matches("+0.000 ms [func]  HBD AcquirePin", report, 1, true)
            assert.truthy(report:find("Other addons: OtherAddon", 1, true))
        end)

        it("should report each tainted value only once", function()
            TaintWatch.Initialize()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            tickerCallback()
            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            assert.are.same(1, #_TaintWatch.captures)
        end)

        it("should not mention BugGrabber in the report, as BugGrabber would only print it to the chat", function()
            _G.C_AddOns.GetAddOnInfo = function(index) return index == 1 and "Questie" or "!BugGrabber" end
            TaintWatch.Initialize()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.is_nil(report:find("BugGrabber", 1, true))
            assert.truthy(report:find("!Bug Grabber", 1, true))
        end)

        it("should not report secure values", function()
            TaintWatch.Initialize()

            tickerCallback()

            assert.spy(errorHandler).was.not_called()
        end)

        it("should keep Questie's taint when other addons tainted more values before", function()
            TaintWatch.Initialize()
            taintedValues[WorldMapFrame] = {}
            for _, key in ipairs({"mapID", "pinPools", "pinSuppressionDirty", "pinNudgingDirty", "pinPostProcessDirty", "pinsToNudge"}) do
                taintedValues[WorldMapFrame][key] = "OtherAddon"
            end
            tickerCallback()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            assert.are.same(1, #_TaintWatch.captures)
            assert.are.same("ScrollContainer.currentScale", _TaintWatch.captures[1].label)
            local report = errorHandler.calls[1].vals[1]
            assert.matches("Also tainted: Frame 0.000s +0.000 ms WorldMapFrame.mapID by OtherAddon", report, 1, true)
        end)

        it("should capture Questie's taint of a value that another addon tainted before", function()
            TaintWatch.Initialize()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "OtherAddon"}
            tickerCallback()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            assert.are.same(1, #_TaintWatch.captures)
        end)
    end)

    describe("events", function()
        before_each(function()
            TaintWatch.Initialize()
        end)

        it("should report a blocked action of Questie once", function()
            eventScript(nil, "ADDON_ACTION_BLOCKED", "Questie", "Frame:SetPassThroughButtons()")
            eventScript(nil, "ADDON_ACTION_BLOCKED", "Questie", "Frame:SetPassThroughButtons()")

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.truthy(report:find("ADDON_ACTION_BLOCKED Frame:SetPassThroughButtons()", 1, true))
        end)

        it("should ignore blocked actions of other addons", function()
            eventScript(nil, "ADDON_ACTION_FORBIDDEN", "OtherAddon", "CopyToClipboard()")

            assert.spy(errorHandler).was.not_called()
        end)

        it("should report a Lua warning that mentions Questie once", function()
            eventScript(nil, "LUA_WARNING", 0, "GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'Questie'")
            eventScript(nil, "LUA_WARNING", 0, "GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'Questie'")

            assert.spy(errorHandler).was.called(1)
        end)

        it("should note Blizzard events as breadcrumbs", function()
            eventScript(nil, "PLAYER_REGEN_DISABLED")
            eventScript(nil, "QUEST_ACCEPTED", 6134)

            local report = _TaintWatch.BuildReport("test")
            assert.matches("[event] PLAYER_REGEN_DISABLED\n    +0.000 ms [event] QUEST_ACCEPTED 6134", report, 1, true)
        end)

        it("should ignore Lua warnings of other addons", function()
            eventScript(nil, "LUA_WARNING", "script ran too long in OtherAddon")

            assert.spy(errorHandler).was.not_called()
        end)

        it("should report a Lua warning that only has the warning text", function()
            eventScript(nil, "LUA_WARNING", "LUA_WARNING: tainted by 'Questie'")

            assert.spy(errorHandler).was.called(1)
        end)
    end)

    describe("player chat", function()
        ---@type QuestieCompat
        local QuestieCompat
        local restriction = {Combat = 0, Encounter = 1, Map = 4, Chat = 5}
        local INACTIVE, ACTIVATING, ACTIVE = 0, 1, 2
        local locked, states, updates

        local function _Fire(event, ...)
            assert.is_true(registered[event], event)
            eventScript(nil, event, ...)
        end

        local function _RecentNotes()
            local report = _TaintWatch.BuildReport("test")
            return assert(report:match("Last actions and events:\n(.+)"))
        end

        before_each(function()
            locked, states, updates = false, {}, {}
            _G.Enum = {AddOnRestrictionType = restriction}
            _G.C_RestrictedActions = {GetAddOnRestrictionState = function(kind) return states[kind] or INACTIVE end}
            _G.C_ChatInfo = {
                InChatMessagingLockdown = function() return locked end,
                AreOutgoingAddonChatMessagesRestricted = function() return true end,
            }
            _G.LE_PARTY_CATEGORY_INSTANCE = 2
            _G.IsInGroup = function(category) return category == 2 end
            _G.IsInInstance = function() return true, "party" end
            _G.SendChatMessage = spy.new(function() end)
            _G.C_Timer.After = function(_, callback) updates[#updates + 1] = callback end
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            TaintWatch.Initialize()
        end)

        -- Forever announces activation before enforcement and sends no second event for Active.
        local function _Activate(kind)
            states[kind] = ACTIVATING
            _Fire("ADDON_RESTRICTION_STATE_CHANGED", kind, ACTIVATING)
            states[kind] = ACTIVE
        end

        local function _Deactivate(kind)
            states[kind] = INACTIVE
            _Fire("ADDON_RESTRICTION_STATE_CHANGED", kind, INACTIVE)
        end

        for _, combatFirst in ipairs({true, false}) do
            local order = combatFirst and "before" or "after"
            it("observes Chat activation when Combat starts " .. order .. " Chat, without an Active event", function()
                local inCombat = false
                _G.InCombatLockdown = function() return inCombat end
                if combatFirst then _Activate(restriction.Combat) end
                _Fire("ENCOUNTER_START", 3493, "unused boss name")
                _Activate(restriction.Encounter)
                _Activate(restriction.Chat)

                locked, inCombat = true, combatFirst
                now, preciseTime = 100.021, 7.021
                for _, callback in ipairs(updates) do callback() end
                if not combatFirst then _Activate(restriction.Combat) end
                QuestieCompat.SendPlayerChat("private", "INSTANCE_CHAT", "objective")

                local trace = _RecentNotes()
                local combat = assert(trace:find("ADDON_RESTRICTION_STATE_CHANGED(0,1)", 1, true))
                local start = assert(trace:find("ENCOUNTER_START", 1, true))
                local encounter = assert(trace:find("ADDON_RESTRICTION_STATE_CHANGED(1,1)", 1, true))
                local chat = assert(trace:find("ADDON_RESTRICTION_STATE_CHANGED(5,1)", 1, true))
                assert.is_true(start < encounter and encounter < chat, trace)
                if combatFirst then
                    assert.is_true(combat < start, trace)
                    assert.matches("Frame 0.021s (combat)\n    Chat=2 Map=0 Encounter=2 Combat=2", trace, 1, true)
                else
                    assert.is_true(chat < combat, trace)
                    assert.matches("Frame 0.021s\n    Chat=2 Map=0 Encounter=2 Combat=0", trace, 1, true)
                    assert.matches("ADDON_RESTRICTION_STATE_CHANGED(0,1) Combat=1", trace, 1, true)
                end
                assert.matches("locked=false.-ADDON_RESTRICTION_STATE_CHANGED%(5,1%) Chat=1", trace)
                assert.matches("instance=party group=instance realmRestricted=true locked=true", trace, 1, true)
                assert.matches("+0.000 ms [event] ADDON_RESTRICTION_STATE_CHANGED(5,1) (next update)", trace, 1, true)
                assert.matches("[func]  SendChatMessage INSTANCE_CHAT objective (skipped, locked)", trace, 1, true)
                assert.is_nil(trace:find("private"))
                assert.spy(SendChatMessage).was.not_called()
                assert.spy(errorHandler).was.not_called()
                assert.is_nil(trace:find("objective (unlocked)", 1, true))
            end)
        end

        it("retains the first real send after the recent notes roll over, even if a skip came first", function()
            locked = true
            QuestieCompat.SendPlayerChat("private", "PARTY", "accepted")
            locked, preciseTime = false, 7.0005
            QuestieCompat.SendPlayerChat("private", "RAID", "objective")
            QuestieCompat.SendPlayerChat("private", "PARTY", "completed")
            for i = 1, 40 do TaintWatch.Note("OpenWorldMap", i) end

            local report = _TaintWatch.BuildReport("test")
            local first = assert(report:match("First time of each Questie action this session:\n(.-)Last actions and events:"))
            assert.matches("+0.500 ms [func]  SendChatMessage RAID objective (unlocked)", first, 1, true)
            assert.is_nil(first:find("SendChatMessage PARTY", 1, true))
            assert.is_nil(_RecentNotes():find("SendChatMessage", 1, true))
            assert.is_nil(report:find("private", 1, true))
        end)

        it("orders skips and attempts around chat release within one frame", function()
            _G.InCombatLockdown = function() return true end
            locked = true
            states = {
                [restriction.Chat] = ACTIVE, [restriction.Map] = ACTIVE,
                [restriction.Encounter] = ACTIVE, [restriction.Combat] = ACTIVE,
            }

            _Fire("ENCOUNTER_END")
            QuestieCompat.SendPlayerChat("first", "PARTY", "objective")
            _Deactivate(restriction.Encounter)
            QuestieCompat.SendPlayerChat("second", "PARTY", "completed")
            locked = false
            _Deactivate(restriction.Chat)
            QuestieCompat.SendPlayerChat("third", "PARTY", "item")

            local trace = _RecentNotes()
            assert.are.equal(table.concat({
                "  Frame 0.000s (combat)",
                "    Chat=2 Map=2 Encounter=2 Combat=2 instance=party group=instance realmRestricted=true locked=true",
                "    +0.000 ms [event] ENCOUNTER_END",
                "    +0.000 ms [func]  SendChatMessage PARTY objective (skipped, locked)",
                "    +0.000 ms [event] ADDON_RESTRICTION_STATE_CHANGED(1,0) Encounter=0",
                "    +0.000 ms [func]  SendChatMessage PARTY completed (skipped, locked)",
                "    +0.000 ms [event] ADDON_RESTRICTION_STATE_CHANGED(5,0) Chat=0 locked=false",
                "    +0.000 ms [func]  SendChatMessage PARTY item (unlocked)",
            }, "\n"), trace)
            assert.spy(SendChatMessage).was.called(1)
            assert.spy(SendChatMessage).was.called_with("third", "PARTY")
        end)

        it("keeps the send decision when a diagnostic query fails", function()
            _G.C_RestrictedActions.GetAddOnRestrictionState = function() error("unavailable") end
            QuestieCompat.SendPlayerChat("allowed", "RAID", "accepted")
            locked = true
            QuestieCompat.SendPlayerChat("blocked", "RAID", "abandoned")

            assert.spy(SendChatMessage).was.called(1)
            assert.spy(SendChatMessage).was.called_with("allowed", "RAID")
            assert.matches("context unavailable.-RAID accepted %(unlocked%).-RAID abandoned %(skipped, locked%)", _RecentNotes())
        end)

        it("uses the same frame and offsets for normal actions, sends and refusals", function()
            TaintWatch.Note("OpenWorldMap", 1429)
            preciseTime = 7.000250
            _G.SendChatMessage = function()
                preciseTime = 7.000305
                _Fire("ADDON_ACTION_BLOCKED", "Questie", "UNKNOWN()")
            end
            QuestieCompat.SendPlayerChat("private text", "RAID", "objective")

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.matches("Reported at: 0.000s +0.305 ms", report, 1, true)
            assert.matches("Frame 0.000s\n    At +0.250 ms  Chat=0", report, 1, true)
            assert.matches("+0.000 ms [func]  OpenWorldMap 1429\n    +0.250 ms [func]  SendChatMessage RAID objective (unlocked)",
                report, 1, true)
            assert.matches("+0.305 ms [event] ADDON_ACTION_BLOCKED UNKNOWN()", report, 1, true)
            assert.is_nil(report:find("private text"))
        end)

        it("preserves identical chat decisions and transitions around other actions in the same frame", function()
            local function _Announce()
                _Fire("ADDON_RESTRICTION_STATE_CHANGED", restriction.Chat, INACTIVE)
                QuestieCompat.SendPlayerChat("private", "PARTY", "objective")
            end

            _Announce()
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")
            preciseTime = 7.0005
            _Announce()

            local pair = "ADDON_RESTRICTION_STATE_CHANGED%(5,0%).-SendChatMessage PARTY objective %(unlocked%)"
            assert.matches(pair .. ".-ObjectiveTrackerFrame:Hide.-" .. pair, _RecentNotes())
        end)

        it("keeps tracker actions on both sides of chat decisions and restriction changes", function()
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")
            QuestieCompat.SendPlayerChat("first", "PARTY", "objective")
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")
            _Activate(restriction.Chat)
            locked = true
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")
            QuestieCompat.SendPlayerChat("second", "PARTY", "completed")
            TaintWatch.Note("ObjectiveTrackerFrame:Hide")

            local hide = "ObjectiveTrackerFrame:Hide"
            assert.matches(hide .. ".-SendChatMessage PARTY objective.-" .. hide ..
                ".-ADDON_RESTRICTION_STATE_CHANGED%(5,1%).-" .. hide .. ".-SendChatMessage PARTY completed.-" .. hide, _RecentNotes())
        end)

        it("keeps the action preceding a refusal when it repeats after the report", function()
            TaintWatch.Note("OpenWorldMap", 1429)
            _Fire("ADDON_ACTION_BLOCKED", "Questie", "UNKNOWN()")
            preciseTime = 7.0005
            TaintWatch.Note("OpenWorldMap", 1429)

            assert.matches("+0.000 ms [func]  OpenWorldMap 1429\n    +0.000 ms [event] ADDON_ACTION_BLOCKED UNKNOWN()\n" ..
                "    +0.500 ms [func]  OpenWorldMap 1429", _RecentNotes(), 1, true)
        end)

        it("retains repeated refusals in observation order when timestamps tie and reports are deduplicated", function()
            _G.GetTimePreciseSec = nil
            _G.C_ChatInfo = nil
            _Fire("ADDON_ACTION_FORBIDDEN", "Questie", "UNKNOWN()")
            QuestieCompat.SendPlayerChat("private", "EMOTE", "flex")
            _Fire("ADDON_ACTION_FORBIDDEN", "Questie", "UNKNOWN()")

            assert.spy(errorHandler).was.called(1)
            local refusal = "ADDON_ACTION_FORBIDDEN UNKNOWN%(%)"
            assert.matches(refusal .. ".*SendChatMessage EMOTE flex %(lockdown unavailable%).*" .. refusal, _RecentNotes())
        end)

        it("stops sampling on debug disable while the send guard stays active", function()
            _Fire("ADDON_RESTRICTION_STATE_CHANGED", restriction.Chat, ACTIVATING)
            local before = _RecentNotes()
            Questie.db.profile.debugEnabled = false
            locked = true
            updates[1]()
            QuestieCompat.SendPlayerChat("blocked", "PARTY", "item")
            locked = false
            QuestieCompat.SendPlayerChat("allowed", "PARTY", "item")
            assert.are.equal(before, _RecentNotes())
            assert.spy(SendChatMessage).was.called(1)
            assert.spy(SendChatMessage).was.called_with("allowed", "PARTY")
        end)
    end)

    describe("managed frame containers", function()
        it("should report a managed frame container that Questie tainted", function()
            _G.RightManagedFrameContainer = {showingFrames = {}}
            TaintWatch.Initialize()
            taintedValues[_G.RightManagedFrameContainer] = {showingFrames = "Questie"}

            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.truthy(report:find("RightManagedFrameContainer.showingFrames was tainted by Questie", 1, true))
            _G.RightManagedFrameContainer = nil
        end)
    end)

    describe("quest details", function()
        it("should report a quest details value that Questie tainted", function()
            _G.QuestMapFrame = {DetailsFrame = {}}
            TaintWatch.Initialize()
            taintedValues[_G.QuestMapFrame.DetailsFrame] = {questID = "Questie"}

            tickerCallback()

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.truthy(report:find("QuestMapFrame.DetailsFrame.questID was tainted by Questie", 1, true))
            _G.QuestMapFrame = nil
        end)

        it("should not fail when the quest map frame does not exist", function()
            _G.QuestMapFrame = nil
            TaintWatch.Initialize()

            assert.has_no.errors(function() tickerCallback() end)
        end)
    end)

    describe("hooks", function()
        it("should note when the world map is shown and hidden", function()
            local scripts = {}
            WorldMapFrame.HookScript = function(_, name, script) scripts[name] = script end
            TaintWatch.Initialize()

            scripts.OnShow()
            scripts.OnHide()

            local report = _TaintWatch.BuildReport("test")
            assert.matches("%[hook%]  WorldMapFrame:OnShow.-%[hook%]  WorldMapFrame:OnHide", report)
        end)

        it("should note when Blizzard's panel manager shows or hides a panel, or Escape closes the open windows", function()
            local hooks = {}
            _G.hooksecurefunc = function(functionName, hook) hooks[functionName] = hook end
            _G.ShowUIPanel, _G.HideUIPanel, _G.CloseSpecialWindows = function() end, function() end, function() end
            TaintWatch.Initialize()
            local questFrame = {GetName = function() return "QuestFrame" end, IsForbidden = function() return false end}

            hooks.ShowUIPanel(questFrame)
            hooks.HideUIPanel(questFrame)
            hooks.CloseSpecialWindows()

            local report = _TaintWatch.BuildReport("test")
            assert.matches("First time of each Questie action this session:\n  none\nLast actions and events:", report, 1, true)
            assert.matches("[hook]  ShowUIPanel QuestFrame\n    +0.000 ms [hook]  HideUIPanel QuestFrame\n" ..
                "    +0.000 ms [hook]  CloseSpecialWindows", report, 1, true)
            assert.matches("CloseSpecialWindows$", report)

            TaintWatch.Note("HideUIPanel WorldMapFrame")
            hooks.HideUIPanel({GetName = function() return "WorldMapFrame" end, IsForbidden = function() return false end})
            assert.matches("[func]  HideUIPanel WorldMapFrame\n    +0.000 ms [hook]  HideUIPanel WorldMapFrame",
                _TaintWatch.BuildReport("test"), 1, true)
        end)

        it("should not read the name of a forbidden panel", function()
            local hooks = {}
            _G.hooksecurefunc = function(functionName, hook) hooks[functionName] = hook end
            _G.ShowUIPanel = function() end
            TaintWatch.Initialize()
            local forbiddenFrame = {GetName = spy.new(function() end), IsForbidden = function() return true end}

            hooks.ShowUIPanel(forbiddenFrame)

            assert.spy(forbiddenFrame.GetName).was.not_called()
            assert.is_nil(_TaintWatch.notes[1].detail)
        end)

        it("should not build a stack for a capture that would be discarded", function()
            local hooks = {}
            _G.hooksecurefunc = function(tbl, method, hook) hooks[method] = {tbl = tbl, hook = hook} end
            _G.debugstack = spy.new(function() return "stack line" end)
            WorldMapFrame.ScrollContainer.MarkCanvasDirty = function() end
            TaintWatch.Initialize()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            hooks.MarkCanvasDirty.hook(WorldMapFrame.ScrollContainer)
            hooks.MarkCanvasDirty.hook(WorldMapFrame.ScrollContainer)

            assert.spy(_G.debugstack).was.called(1)
        end)

        it("should not build a stack when the slots for other addons are full", function()
            local hooks = {}
            _G.hooksecurefunc = function(tbl, method, hook) hooks[method] = {tbl = tbl, hook = hook} end
            _G.debugstack = spy.new(function() return "stack line" end)
            WorldMapFrame.ScrollContainer.MarkCanvasDirty = function() end
            TaintWatch.Initialize()
            for i = 1, 5 do
                _TaintWatch.Capture("other" .. i, "OtherAddon", nil)
            end
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "OtherAddon"}

            hooks.MarkCanvasDirty.hook(WorldMapFrame.ScrollContainer)

            assert.spy(_G.debugstack).was.not_called()
        end)
        it("should report the stack when Blizzard code writes a tainted value", function()
            local hooks = {}
            _G.hooksecurefunc = function(tbl, method, hook) hooks[method] = {tbl = tbl, hook = hook} end
            WorldMapFrame.ScrollContainer.MarkCanvasDirty = function() end
            TaintWatch.Initialize()
            taintedValues[WorldMapFrame.ScrollContainer] = {currentScale = "Questie"}

            hooks.MarkCanvasDirty.hook(WorldMapFrame.ScrollContainer)

            assert.spy(errorHandler).was.called(1)
            local report = errorHandler.calls[1].vals[1]
            assert.truthy(report:find("ScrollContainer.currentScale was tainted by Questie", 1, true))
            assert.truthy(report:find("stack line", 1, true))
        end)
    end)
end)
