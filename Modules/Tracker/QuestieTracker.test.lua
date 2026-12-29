dofile("setupTests.lua")
dofile("Modules/Quest/ActiveQuests.lua")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
local stub = require("luassert.stub")
local match = require("luassert.match")

_G.GetQuestTimers = function() return nil end

-- Real Classic Alliance Elwynn Forest quests: 11 = Riverpaw Gnoll Bounty, 112 = Collecting Kelp.
local RIVERPAW_GNOLL_BOUNTY_ID = 11
local COLLECTING_KELP_ID = 112

describe("QuestieTracker", function()
    ---@type QuestieTracker
    local QuestieTracker
    ---@type TrackerUtils
    local TrackerUtils
    ---@type MapIconVisibility
    local MapIconVisibility
    ---@type QuestieCombatQueue
    local QuestieCombatQueue
    local TrackerData

    before_each(function()
        Questie.db.char = {
            collapsedQuests = {},
            AutoUntrackedQuests = {},
            TrackedQuests = {},
            isTrackerExpanded = true,
        }
        Questie.db.profile = {
            trackerEnabled = true,
            minimizeTrackerInInstances = false,
            hideTrackerInInstances = false,
        }

        TrackerData = QuestieLoader:ImportModule("TrackerData")
        TrackerData.RemoveQuest = spy.new(function() end)
        TrackerData.ContainsQuest = function() return false end
        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        TrackerUtils.UnFocus = spy.new(function() end)
        MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
        MapIconVisibility.ToggleQuestNotes = spy.new(function() end)
        QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
        QuestieCombatQueue.Queue = function(_, callback) callback() end

        QuestieLoader:ImportModule("RelevanceSort").Initialize = spy.new(function() end)
        dofile("Modules/Tracker/TrackerLayout.lua")
        dofile("Modules/Tracker/QuestieTracker.lua")
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
    end)

    describe("QuestItemLooted", function()
        local getItemInfoMock, getItemCountMock, usableItemMock, afterMock, registerEventMock
        local originalTimer
        local lootGlobals = {"LOOT_ITEM", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_BONUS_ROLL_SELF"}
        local originalLootGlobals

        before_each(function()
            originalLootGlobals = {}
            for _, name in ipairs(lootGlobals) do
                originalLootGlobals[name] = _G[name]
            end
            _G.LOOT_ITEM = "%s receives loot: %s."
            _G.LOOT_ITEM_SELF = "You receive loot: %s."
            _G.LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
            _G.LOOT_ITEM_CREATED_SELF = "You create: %s."
            local compat = QuestieLoader:ImportModule("QuestieCompat")
            getItemInfoMock = stub(compat, "GetItemInfo")
            getItemInfoMock.returns(nil, nil, nil, nil, nil, "Quest")
            getItemCountMock = stub(compat, "GetItemCount", function() return 1 end)
            usableItemMock = stub(TrackerUtils, "IsQuestItemUsable", function() return true end)
            originalTimer = _G.C_Timer
            afterMock = spy.new(function() end)
            _G.C_Timer = {After = afterMock}
            registerEventMock = stub(Questie, "RegisterEvent")
            dofile("Modules/Tracker/TrackerLayout.lua")
            dofile("Modules/Tracker/QuestieTracker.lua")
        end)

        after_each(function()
            getItemInfoMock:revert()
            getItemCountMock:revert()
            usableItemMock:revert()
            _G.C_Timer = originalTimer
            registerEventMock:revert()
            for _, name in ipairs(lootGlobals) do
                _G[name] = originalLootGlobals[name]
            end
        end)

        it("schedules a tracker refresh when the looted quest item is already in the bag", function()
            QuestieTracker:QuestItemLooted("You receive loot: |Hitem:123|h[A Letter]|h")

            assert.spy(getItemInfoMock).was.called_with(123)
            assert.spy(getItemCountMock).was.called_with(123)
            assert.spy(afterMock).was.called(2)
            assert.equal(0.25, afterMock.calls[1].vals[1])
            assert.equal(0.5, afterMock.calls[2].vals[1])
            assert.spy(registerEventMock).was.not_called()
        end)

        it("waits for a bag update when the looted quest item is not in the bag yet", function()
            getItemCountMock.returns(0)

            QuestieTracker:QuestItemLooted("You receive loot: |Hitem:123|h[A Letter]|h")

            assert.spy(getItemCountMock).was.called_with(123)
            assert.spy(registerEventMock).was.called(1)
            assert.equal("BAG_UPDATE_DELAYED", registerEventMock.calls[1].vals[2])
            assert.spy(afterMock).was.called(1)
        end)

        it("schedules a tracker refresh for the localized own loot message of a non-English client", function()
            _G.LOOT_ITEM_SELF = "Du erhältst Beute: %s."
            _G.LOOT_ITEM_PUSHED_SELF = "Du erhältst den Gegenstand: %s."
            _G.LOOT_ITEM_CREATED_SELF = "Du stellst her: %s."

            QuestieTracker:QuestItemLooted("Du erhältst Beute: |Hitem:123|h[Brief]|h.")

            assert.spy(afterMock).was.called(2)
        end)

        it("schedules a tracker refresh for a bonus roll loot message", function()
            _G.LOOT_ITEM_BONUS_ROLL_SELF = "You receive bonus loot: %s."

            QuestieTracker:QuestItemLooted("You receive bonus loot: |Hitem:123|h[A Letter]|h.")

            assert.spy(afterMock).was.called(2)
        end)

        it("treats pattern characters in the localized loot prefix literally", function()
            _G.LOOT_ITEM_SELF = "Vous recevez (le) butin-: %s."

            QuestieTracker:QuestItemLooted("Vous recevez (le) butin-: |Hitem:123|h[Lettre]|h.")

            assert.spy(afterMock).was.called(2)
        end)

        it("does not schedule a tracker refresh when another player loots the quest item", function()
            QuestieTracker:QuestItemLooted("Bob receives loot: |Hitem:123|h[A Letter]|h.")

            assert.spy(afterMock).was.not_called()
            assert.spy(registerEventMock).was.not_called()
        end)

        it("does not error when the loot globals are not defined", function()
            _G.LOOT_ITEM_SELF = nil
            _G.LOOT_ITEM_PUSHED_SELF = nil
            _G.LOOT_ITEM_CREATED_SELF = nil

            assert.has_no.errors(function()
                QuestieTracker:QuestItemLooted("You receive loot: |Hitem:123|h[A Letter]|h.")
            end)
            assert.spy(afterMock).was.not_called()
        end)
    end)

    local function _CaptureCombatQueue()
        local queued = {}
        QuestieCombatQueue.Queue = function(_, callback)
            table.insert(queued, callback)
            return true
        end
        return queued
    end

    describe("QueueUpdate", function()
        local queued

        before_each(function()
            queued = _CaptureCombatQueue()
            QuestieTracker.Update = spy.new(function() end)
        end)

        it("keeps one forced update queued when quest-log checks follow it", function()
            QuestieTracker.QueueUpdate()
            QuestieTracker.QueueUpdate(true)
            QuestieTracker.QueueUpdate(true)

            assert.are.equal(1, #queued)
            queued[1]()
            assert.spy(QuestieTracker.Update).was.called(1)
            assert.spy(QuestieTracker.Update).was.called_with(QuestieTracker, false)
        end)

        it("should run the update as a check when every request was a check", function()
            QuestieTracker.QueueUpdate(true)
            QuestieTracker.QueueUpdate(true)

            queued[1]()

            assert.spy(QuestieTracker.Update).was.called_with(QuestieTracker, true)
        end)

        it("upgrades a queued quest-log check when a forced request follows it", function()
            QuestieTracker.QueueUpdate(true)
            QuestieTracker.QueueUpdate()

            assert.are.equal(1, #queued)
            queued[1]()

            assert.spy(QuestieTracker.Update).was.called_with(QuestieTracker, false)
        end)

        it("keeps the first quest-log check conditional when a forced update was dropped before startup", function()
            local accepting = false
            QuestieCombatQueue.Queue = function(_, callback)
                if accepting then
                    queued[#queued + 1] = callback
                end
                return accepting
            end

            QuestieTracker.QueueUpdate()
            accepting = true
            QuestieTracker.QueueUpdate(true)

            assert.are.equal(1, #queued)
            queued[1]()
            assert.spy(QuestieTracker.Update).was.called_with(QuestieTracker, true)
        end)

        it("should queue the next update once the queued one ran and forget its forced state", function()
            QuestieTracker.QueueUpdate()
            queued[1]()

            QuestieTracker.QueueUpdate(true)
            assert.are.equal(2, #queued)
            queued[2]()

            assert.spy(QuestieTracker.Update).was.called_with(QuestieTracker, true)
        end)
    end)

    describe("IsTrackedByQuestie", function()
        it("should return false when questId is nil", function()
            assert.is_false(QuestieTracker.IsTrackedByQuestie(nil))
        end)

        it("should return true when manual tracking has the quest in TrackedQuests", function()
            Questie.db.profile.autoTrackQuests = false
            Questie.db.char.TrackedQuests[RIVERPAW_GNOLL_BOUNTY_ID] = true
            assert.is_true(QuestieTracker.IsTrackedByQuestie(RIVERPAW_GNOLL_BOUNTY_ID))
        end)

        it("should return false when manual tracking does not have the quest in TrackedQuests", function()
            Questie.db.profile.autoTrackQuests = false
            assert.is_false(QuestieTracker.IsTrackedByQuestie(RIVERPAW_GNOLL_BOUNTY_ID))
        end)

        it("should auto-track native quests without requiring database enrichment", function()
            Questie.db.profile.autoTrackQuests = true
            TrackerData.ContainsQuest = function(id) return id == 91741 end
            ActiveQuests.Reset()
            assert.is_true(QuestieTracker.IsTrackedByQuestie(91741))
        end)

        it("should return false when auto-tracking has the quest auto-untracked", function()
            Questie.db.profile.autoTrackQuests = true
            TrackerData.ContainsQuest = function() return true end
            Questie.db.char.AutoUntrackedQuests[RIVERPAW_GNOLL_BOUNTY_ID] = true
            assert.is_false(QuestieTracker.IsTrackedByQuestie(RIVERPAW_GNOLL_BOUNTY_ID))
        end)
    end)

    describe("GetNumTrackedQuests", function()
        local countMock

        before_each(function()
            TrackerData.ContainsQuest = function() return true end
            countMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetNumQuestLogEntries", function() return 6, 5 end)
        end)

        after_each(function()
            countMock:revert()
        end)

        it("should count TrackedQuests when auto-tracking is disabled", function()
            Questie.db.profile.autoTrackQuests = false
            Questie.db.char.TrackedQuests = {[RIVERPAW_GNOLL_BOUNTY_ID] = true, [COLLECTING_KELP_ID] = true}
            assert.are.equal(2, QuestieTracker.GetNumTrackedQuests())
        end)

        it("should subtract auto-untracked quests from the quest log count when auto-tracking is enabled", function()
            Questie.db.profile.autoTrackQuests = true
            Questie.db.char.AutoUntrackedQuests = {[RIVERPAW_GNOLL_BOUNTY_ID] = true}
            ActiveQuests.Reset()
            assert.are.equal(4, QuestieTracker.GetNumTrackedQuests())
        end)

        it("should not subtract auto-untracked quests that are no longer in the quest log", function()
            Questie.db.profile.autoTrackQuests = true
            Questie.db.char.AutoUntrackedQuests = {[RIVERPAW_GNOLL_BOUNTY_ID] = true}
            TrackerData.ContainsQuest = function() return false end
            assert.are.equal(5, QuestieTracker.GetNumTrackedQuests())
        end)
    end)

    describe("legacy quest watch display shim", function()
        local originalIsWatched, originalCount

        before_each(function()
            originalIsWatched = _G.IsQuestWatched
            originalCount = _G.GetNumQuestWatches
            local timers = QuestieLoader:ImportModule("TrackerQuestTimers")
            timers.HideBlizzardTimer = function() end
            timers.ShowBlizzardTimer = function() end
            QuestieTracker.alreadyHooked = nil
            QuestieTracker.alreadyHookedSecure = true
            _G.GetQuestLogTitle = function() return nil, nil, nil, nil, nil, nil, nil, RIVERPAW_GNOLL_BOUNTY_ID end
        end)

        after_each(function()
            _G.IsQuestWatched = originalIsWatched
            _G.GetNumQuestWatches = originalCount
        end)

        it("should redirect IsQuestWatched to Questie's own tracking state on non-Forever clients", function()
            Questie.IsForever = false
            Questie.db.profile.autoTrackQuests = false
            Questie.db.char.TrackedQuests[RIVERPAW_GNOLL_BOUNTY_ID] = true

            QuestieTracker:HookBaseTracker()

            assert.is_true(_G.IsQuestWatched(1))
        end)

        it("should leave GetNumQuestWatches untouched so Blizzard's native watch limit still applies", function()
            Questie.IsForever = false
            local nativeCount = function() return 3 end
            _G.GetNumQuestWatches = nativeCount

            QuestieTracker:HookBaseTracker()

            assert.are.equal(nativeCount, _G.GetNumQuestWatches)
        end)

        it("should restore the original IsQuestWatched global on unhook", function()
            Questie.IsForever = false
            local nativeIsWatched = function() return true end
            _G.IsQuestWatched = nativeIsWatched

            QuestieTracker:HookBaseTracker()
            QuestieTracker:Unhook()

            assert.are.equal(nativeIsWatched, _G.IsQuestWatched)
        end)

        it("should not touch IsQuestWatched on Forever clients", function()
            Questie.IsForever = true
            local nativeIsWatched = function() return true end
            _G.IsQuestWatched = nativeIsWatched

            QuestieTracker:HookBaseTracker()

            assert.are.equal(nativeIsWatched, _G.IsQuestWatched)
        end)
    end)

    describe("RemoveQuest", function()
        it("should not unfocus when another quest is removed", function()
            Questie.db.char.TrackerFocus = COLLECTING_KELP_ID

            QuestieTracker:RemoveQuest(RIVERPAW_GNOLL_BOUNTY_ID)

            assert.spy(TrackerUtils.UnFocus).was.not_called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
        end)

        it("should unfocus when the removed quest id matches the focused quest id", function()
            Questie.db.char.TrackerFocus = COLLECTING_KELP_ID

            QuestieTracker:RemoveQuest(COLLECTING_KELP_ID)

            assert.spy(TrackerUtils.UnFocus).was.called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(true)
        end)
    end)

    describe("native-only quest tracking", function()
        local originalForever, originalQuestLog
        local titleMock, removeWatchMock, quest, QuestEventHandler

        before_each(function()
            originalForever = Questie.IsForever
            originalQuestLog = _G.C_QuestLog
            Questie.IsForever = true
            _G.C_QuestLog = {
                GetQuestWatchType = function() return 1 end,
                RemoveQuestWatch = spy.new(function() end),
            }
            Questie.db.profile.autoTrackQuests = true
            Questie.db.char.collapsedZones = {}
            ActiveQuests.Reset()
            quest = {Id = 91741, name = "Nibbled-On Book", zoneName = "Northshire Abbey", Objectives = {}}
            QuestEventHandler = QuestieLoader:ImportModule("QuestEventHandler")
            QuestEventHandler.IsQuestAccepted = spy.new(function() return true end)
            TrackerData.RefreshQuest = spy.new(function() return quest end)
            TrackerUtils.GetQuestGroupName = function(trackerQuest) return trackerQuest.zoneName end
            QuestieLoader:ImportModule("CommsVisibility").ScheduleSnapshot = spy.new(function() end)
            removeWatchMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "RemoveQuestWatch")
            titleMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetQuestLogTitle", function()
                return "Nibbled-On Book", 2, nil, false, false, 1, nil, 91741
            end)
            QuestieTracker.Update = spy.new(function() end)
        end)

        after_each(function()
            Questie.IsForever = originalForever
            _G.C_QuestLog = originalQuestLog
            titleMock:revert()
            removeWatchMock:revert()
        end)

        it("keeps Classic's watch migration when tracking a quest without database enrichment", function()
            Questie.IsForever = false
            Questie.db.profile.autoTrackQuests = false
            QuestieTracker.last_aqw = nil

            QuestieTracker:AQW_Insert(2)

            assert.spy(removeWatchMock).was.called_with(2, true)
            assert.is_true(Questie.db.char.TrackedQuests[91741])
            assert.spy(QuestieTracker.Update).was.called()
        end)

        it("retracks and expands an unknown native quest", function()
            Questie.db.char.AutoUntrackedQuests[91741] = true
            Questie.db.char.collapsedQuests[91741] = true
            Questie.db.char.collapsedZones["Northshire Abbey"] = true

            QuestieTracker:AQW_Insert(2)

            assert.spy(QuestEventHandler.IsQuestAccepted).was.called_with(91741)
            assert.is_nil(Questie.db.char.AutoUntrackedQuests[91741])
            assert.is_nil(Questie.db.char.collapsedQuests[91741])
            assert.is_nil(Questie.db.char.collapsedZones["Northshire Abbey"])
            assert.spy(removeWatchMock).was.not_called()
            assert.spy(QuestieTracker.Update).was.called()
        end)

        it("expands the tracker group the quest is listed under on retrack", function()
            -- Non-zone sort modes list every quest under one group, not under its zone.
            TrackerUtils.GetQuestGroupName = function() return "Quests (By Level)" end
            Questie.db.char.AutoUntrackedQuests[91741] = true
            Questie.db.char.collapsedZones["Quests (By Level)"] = true

            QuestieTracker:AQW_Insert(2)

            assert.is_nil(Questie.db.char.collapsedZones["Quests (By Level)"])
        end)

        it("should keep zones and quests collapsed when migrating native watches on startup", function()
            local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            local countMock = stub(QuestieCompat, "GetNumQuestWatches", function() return 1 end)
            local watchMock = stub(QuestieCompat, "GetQuestIndexForWatch", function() return 2 end)
            local indexMock = stub(QuestieCompat, "GetQuestLogIndexByID", function() return 2 end)
            dofile("Modules/Tracker/QuestieTracker.lua")
            QuestieTracker.Update = spy.new(function() end)
            Questie.db.char.collapsedQuests[91741] = true
            Questie.db.char.collapsedZones["Northshire Abbey"] = true

            QuestieTracker.MigrateNativeQuestWatches()

            countMock:revert()
            watchMock:revert()
            indexMock:revert()
            assert.spy(QuestieTracker.Update).was.called()
            assert.is_true(Questie.db.char.collapsedQuests[91741])
            assert.is_true(Questie.db.char.collapsedZones["Northshire Abbey"])
        end)

        it("ignores Blizzard's auto-watch before Questie finishes accepting the quest in manual tracking", function()
            Questie.IsForever = false
            Questie.db.profile.autoTrackQuests = false
            QuestieTracker.last_aqw = nil
            -- The quest is already in the native log; only Questie's acceptance is still pending.
            TrackerData.ContainsQuest = function() return true end
            QuestEventHandler.IsQuestAccepted = function() return false end

            QuestieTracker:AQW_Insert(2)

            assert.is_nil(Questie.db.char.TrackedQuests[91741])
            assert.spy(removeWatchMock).was.not_called()
            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("ignores a stale add after the native quest was removed", function()
            QuestEventHandler.IsQuestAccepted = function() return false end
            Questie.db.char.AutoUntrackedQuests[91741] = true

            QuestieTracker:AQW_Insert(2)

            assert.is_true(Questie.db.char.AutoUntrackedQuests[91741])
            assert.spy(TrackerData.RefreshQuest).was.not_called()
            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("untracks the native watch without requiring a database object", function()
            QuestieTracker:UntrackQuestId(91741)

            assert.is_true(Questie.db.char.AutoUntrackedQuests[91741])
            assert.spy(_G.C_QuestLog.RemoveQuestWatch).was.called_with(91741)
            assert.spy(QuestieTracker.Update).was.called()
        end)

        it("should unfocus when the untracked quest is the focused quest", function()
            Questie.db.char.TrackerFocus = 91741

            QuestieTracker:UntrackQuestId(91741)

            assert.spy(TrackerUtils.UnFocus).was.called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(true)
        end)

        it("should not unfocus when another quest is untracked", function()
            Questie.db.char.TrackerFocus = 1

            QuestieTracker:UntrackQuestId(91741)

            assert.spy(TrackerUtils.UnFocus).was.not_called()
        end)

        it("should unfocus when the tracker is disabled", function()
            _G.ReloadUI = function() end
            QuestieTracker.ResetDurabilityFrame = function() end
            QuestieTracker.ResetVoiceOverFrame = function() end
            Questie.db.char.TrackerFocus = 1

            QuestieTracker:Disable()

            assert.spy(TrackerUtils.UnFocus).was.called()
        end)

        it("should unfocus and restore map notes when the tracker is toggled off", function()
            Questie.db.profile.trackerEnabled = true

            QuestieTracker:Toggle()

            assert.spy(TrackerUtils.UnFocus).was.called()
            assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(true)
        end)

        it("passes refreshed data to text-only updates", function()
            local pool = QuestieLoader:ImportModule("TrackerLinePool")
            pool.UpdateQuestLines = spy.new(function() end)

            QuestieTracker.UpdateQuestLines(91741)

            assert.spy(TrackerData.RefreshQuest).was.called_with(91741)
            assert.spy(pool.UpdateQuestLines).was.called_with(91741, quest)
        end)

        it("does not update old rows after the quest leaves the native log", function()
            TrackerData.RefreshQuest = function() return nil end
            local pool = QuestieLoader:ImportModule("TrackerLinePool")
            pool.UpdateQuestLines = spy.new(function() end)

            QuestieTracker.UpdateQuestLines(91741)

            assert.spy(pool.UpdateQuestLines).was.not_called()
        end)

        it("invalidates display data when a quest is removed", function()
            QuestieTracker:RemoveQuest(91741)

            assert.spy(TrackerData.RemoveQuest).was.called_with(91741)
        end)
    end)

    describe("explicit display refresh", function()
        local now, inCombat, expansion, originalExpansion, originalTimer, originalDurability, originalBindingLabel
        local startupUpdate, baseFrame, originalPetBattles
        local timeMock, combatMock, countMock, instanceMock, infoMock, screenMock
        local header, pool, revision, RecipeSection, ScenarioSection, AchievementSection, QuestSection, drawnSections
        local questFrame, scrollChild, scrollFrame, physicalSize

        before_each(function()
            physicalSize = _G.GetPhysicalScreenSize
            Questie.db.profile.trackerQuestPadding = 4
            _G.GetPhysicalScreenSize = function() return 2732, 1536 end
            now, inCombat = 0, false
            timeMock = stub(_G, "GetTime", function() return now end)
            combatMock = stub(_G, "InCombatLockdown", function() return inCombat end)
            instanceMock = stub(_G, "IsInInstance", function() return false end)
            infoMock = stub(_G, "GetInstanceInfo", function() return "Outside", "none" end)
            screenMock = stub(_G, "GetScreenWidth", function() return 1000 end)
            countMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "GetNumQuestWatches", function() return 0 end)
            expansion = QuestieLoader:ImportModule("Expansions")
            originalExpansion = expansion.Current
            expansion.Current = expansion.Era
            originalTimer, originalDurability = _G.C_Timer, _G.DurabilityFrame
            originalPetBattles = _G.C_PetBattles
            originalBindingLabel = _G.BINDING_NAME_QUESTIE_TOGGLE_TRACKER
            startupUpdate = nil
            _G.C_Timer = {After = function(_, callback) startupUpdate = callback end}
            _G.DurabilityFrame = {GetPoint = function() return "TOPLEFT" end}
            Questie.db.profile.trackerFontSizeZone = 12
            Questie.db.profile.trackerFontSizeQuest = 10
            Questie.db.profile.trackerFontSizeObjective = 10
            Questie.db.profile.trackerWidthRatio = 0.5

            TrackerData.Refresh = spy.new(function() return {} end)
            revision = 0
            TrackerData.GetLayoutRevision = function() return revision end
            local base = QuestieLoader:ImportModule("TrackerBaseFrame")
            base.Initialize = function()
                baseFrame = CreateFrame("Frame")
                baseFrame.GetWidth = function() return 200 end
                local shown = true
                baseFrame.IsShown = function() return shown end
                baseFrame.Show = function() shown = true end
                baseFrame.Hide = function() shown = false end
                return baseFrame
            end
            base.Update = function() end
            header = QuestieLoader:ImportModule("TrackerHeaderFrame")
            header.Initialize = function()
                local frame = CreateFrame("Frame")
                frame:SetHeight(16)
                return frame
            end
            header.Update = function() assert.spy(TrackerData.Refresh).was.called(1) end
            local frame = QuestieLoader:ImportModule("TrackerQuestFrame")
            frame.Initialize = function()
                questFrame = CreateFrame("Frame")
                questFrame.RegisterEvent = spy.new(function() end)
                scrollChild = CreateFrame("Frame")
                questFrame.ScrollChildFrame = scrollChild
                scrollFrame = {SetVerticalScroll = spy.new(function() end)}
                ---@param script string
                ---@param callback function
                function scrollFrame:HookScript(script, callback)
                    self[script] = callback
                end
                questFrame.ScrollFrame = scrollFrame
                return questFrame
            end
            frame.Update = function() end
            pool = QuestieLoader:ImportModule("TrackerLinePool")
            pool.Initialize = function() end
            pool.ResetLinesForChange = function() end
            pool.ResetButtonsForChange = function() end
            pool.GetLastLine = function() return nil end
            pool.RefreshHighlight = function() end
            RecipeSection = QuestieLoader:ImportModule("RecipeSection")
            RecipeSection.Draw = spy.new(function() end)
            ScenarioSection = QuestieLoader:ImportModule("ScenarioSection")
            ScenarioSection.Draw = spy.new(function() end)
            AchievementSection = QuestieLoader:ImportModule("AchievementSection")
            AchievementSection.Draw = spy.new(function() table.insert(drawnSections, "achievements") end)
            QuestSection = QuestieLoader:ImportModule("QuestSection")
            QuestSection.Draw = spy.new(function() table.insert(drawnSections, "quests") end)
            QuestSection.HasVisibleQuestItems = function() return false end
            drawnSections = {}
            QuestieLoader:ImportModule("TrackerFadeTicker").Initialize = function() end
            TrackerUtils.IsVoiceOverLoaded = function() return false end
            TrackerUtils.IsSpokenLoaded = function() return false end
            TrackerUtils.GetShownQuestGroups = spy.new(function()
                assert.spy(TrackerData.Refresh).was.called(1)
                return {}, {}
            end)

            dofile("Localization/l10n.lua")
            dofile("Modules/Tracker/TrackerLayout.lua")
            dofile("Modules/Tracker/Relevance/Summary/BarAppearance.lua")
            dofile("Modules/Tracker/Relevance/Summary/TrackerBar.lua")
            QuestieLoader:ImportModule("TrackerLayout").SetItemColumnShown = spy.new(function() end)
            dofile("Modules/Tracker/QuestieTracker.lua")
            QuestieTracker.started = false
            QuestieTracker.alreadyHooked = nil
            QuestieTracker.HookBaseTracker = function() end
            local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))
            assert.is_true(initialized, err)
            _G.C_Timer.After = function() end
        end)

        after_each(function()
            timeMock:revert()
            combatMock:revert()
            countMock:revert()
            instanceMock:revert()
            infoMock:revert()
            screenMock:revert()
            _G.GetPhysicalScreenSize = physicalSize
            Questie.db.profile.listAchievementsFirst = nil
            expansion.Current = originalExpansion
            _G.C_Timer, _G.DurabilityFrame = originalTimer, originalDurability
            _G.C_PetBattles = originalPetBattles
            _G.BINDING_NAME_QUESTIE_TOGGLE_TRACKER = originalBindingLabel
        end)

        it("lets a relevance zone change scroll the current tracker to the top", function()
            local initialize = QuestieLoader:ImportModule("RelevanceSort").Initialize
            local args = initialize.calls[#initialize.calls].vals
            assert.are.equal(QuestieTracker.QueueUpdate, args[1])
            args[2]()
            assert.spy(scrollFrame.SetVerticalScroll).was.called_with(scrollFrame, 0)
        end)

        ---@param kind "rows"|"dots"
        ---@param total number
        ---@return TrackerLineFrame
        local function _AddSummary(kind, total)
            dofile("Modules/Tracker/LinePool/LineBuilder.lua")
            QuestieLoader:ImportModule("TrackerLayout").UpdateWidth = function() end
            local function _Region()
                local region = CreateFrame("Frame")
                ---@param text string
                function region:SetText(text) self.text = text end
                function region:GetStringHeight() return self.text == "" and 0 or 10 end
                function region:GetUnboundedStringWidth() return #self.text * 5 end
                function region:GetFont() return "font", 10, "" end
                region:SetHeight(10)
                return setmetatable(region, {__index = function() return function() end end})
            end
            local line = CreateFrame("Button")
            pool.GetNextLine = function() return line end
            line.label = _Region()
            line.CreateTexture, line.CreateFontString = _Region, _Region
            line.GetEffectiveScale = function() return 1 end
            ---@param self table
            ---@param mode string
            line.SetMode = function(self, mode) self.mode = mode end
            line.SetOnClick = function() end
            line.expandZone, line.expandQuest, line.criteriaMark, line.playButton = _Region(), _Region(), _Region(), _Region()
            local options = {kind = kind, key = "Duskwood", dividerPosition = "above", questIds = {}, questColors = {}, questNames = {}}
            for i = 1, total do
                options.questIds[i] = i
                options.questColors[i] = {r = 1, g = 1, b = 0}
                if i <= 10 then options.questNames[i] = "Quest " .. i end
            end
            return QuestieLoader:ImportModule("LineBuilder").AddBar(options)
        end

        it("realigns the visible dots on scroll until the line is returned to the pool", function()
            ---@type TrackerBar
            local bar = QuestieLoader:ImportModule("TrackerBar")
            local line = _AddSummary("dots", 3)
            local alignDots = stub(bar, "AlignDots", function() end)
            scrollFrame:OnVerticalScroll(0.25)
            bar.Hide(line)
            scrollFrame:OnVerticalScroll(0.75)

            assert.spy(alignDots).was.called(1)
            assert.spy(alignDots).was.called_with(match.is_ref(line), match.is_ref(scrollFrame))
            assert.spy(QuestSection.Draw).was.not_called()
            alignDots:revert()
        end)

        describe("last line sizing", function()
            local screenHeight, line

            before_each(function()
                screenHeight = _G.GetScreenHeight
                _G.GetScreenHeight = function() return 1000 end
                Questie.db.profile.trackerHeightRatio = 0.5
                Questie.db.profile.TrackerHeight = 0
                Questie.db.profile.trackerHeaderEnabled = true
                local first = CreateFrame("Frame")
                first:SetHeight(20)
                line = CreateFrame("Button")
                pool.GetNextLine = function() return line end
                pool.GetCurrentLine = pool.GetNextLine
                pool.GetHighestIndex = function() return 2 end
                pool.GetLine = function(i) return i == 1 and first or line end
            end)

            after_each(function()
                _G.GetScreenHeight = screenHeight
            end)

            for _, case in ipairs({{total = 10, height = 117.5}, {total = 12, height = 127.5}}) do
                it("preserves the full last bar and scroll extent with " .. case.total .. " distant quests", function()
                    line = _AddSummary("rows", case.total)

                    -- The button includes the right margin. The divider uses only the available title area.
                    assert.are.equal(200, line:GetWidth())
                    local titleMargin = QuestieLoader:ImportModule("TrackerLayout").GetMargins().quest
                    assert.is_near(0.7 * (170 - titleMargin), line.bar.dividerInset + line.bar.divider[1]:GetWidth(), 1e-6)
                    -- 13.5 units above the rows, 10 rows of 10, 4 padding, plus a 10-unit label only for overflow.
                    assert.are.equal(case.height, line:GetHeight())
                    QuestieTracker:UpdateHeight()
                    assert.are.equal(case.height, line:GetHeight())
                    assert.are.equal(20 + case.height, scrollChild:GetHeight())
                end)
            end

            it("still trims a final text line and leaves room for descenders", function()
                line.mode = "objective"
                line.label = {GetStringHeight = function() return 10 end}
                line:SetHeight(16)
                QuestieTracker:UpdateHeight()
                assert.are.equal(10, line:GetHeight())
                assert.are.equal(33, scrollChild:GetHeight())
            end)
        end)

        it("should draw quests and recipes outside scenarios before WotLK", function()
            now = 1

            QuestieTracker:Update()

            assert.spy(QuestSection.Draw).was.called(1)
            assert.spy(RecipeSection.Draw).was.called(1)
            assert.spy(ScenarioSection.Draw).was.not_called()
            assert.spy(AchievementSection.Draw).was.not_called()
        end)

        it("should show the quest item column when a quest item button is visible", function()
            local originalPredicate = QuestSection.HasVisibleQuestItems
            local passedArguments
            QuestSection.HasVisibleQuestItems = function(...)
                passedArguments = {...}
                return true
            end
            local questGroups, questDetails = {{name = "Elwynn Forest", questIds = {1}}}, {[1] = {}}
            TrackerUtils.GetShownQuestGroups = function() return questGroups, questDetails end
            now = 1

            QuestieTracker:Update()
            QuestSection.HasVisibleQuestItems = originalPredicate

            assert.are_same({questGroups, questDetails}, passedArguments)
            assert.spy(QuestieLoader:ImportModule("TrackerLayout").SetItemColumnShown).was.called_with(true)
        end)

        it("should hide the quest item column when no quest item button is visible", function()
            now = 1

            QuestieTracker:Update()

            assert.spy(QuestieLoader:ImportModule("TrackerLayout").SetItemColumnShown).was.called_with(false)
        end)

        it("should draw the achievement section from WotLK on", function()
            expansion.Current = expansion.Wotlk
            now = 1

            QuestieTracker:Update()

            assert.are_same({"quests", "achievements"}, drawnSections)
        end)

        it("should draw achievements before quests when configured", function()
            expansion.Current = expansion.Wotlk
            Questie.db.profile.listAchievementsFirst = true
            now = 1

            QuestieTracker:Update()

            assert.are_same({"achievements", "quests"}, drawnSections)
        end)

        it("should only draw the scenario section in a scenario", function()
            expansion.Current = expansion.MoP
            infoMock.invokes(function() return "Scenario", "scenario" end)
            now = 1

            QuestieTracker:Update()

            assert.spy(ScenarioSection.Draw).was.called_with(false)
            assert.spy(TrackerUtils.GetShownQuestGroups).was.not_called()
            assert.spy(QuestSection.Draw).was.not_called()
            assert.spy(RecipeSection.Draw).was.not_called()
        end)

        it("should draw the scenario section with the timer in a Challenge Mode", function()
            expansion.Current = expansion.MoP
            infoMock.invokes(function() return "Temple of the Jade Serpent", "party", 8, "Challenge Mode" end)
            now = 1

            QuestieTracker:Update()

            assert.spy(ScenarioSection.Draw).was.called_with(true)
            assert.spy(TrackerUtils.GetShownQuestGroups).was.not_called()
            assert.spy(QuestSection.Draw).was.not_called()
            assert.spy(RecipeSection.Draw).was.not_called()
        end)

        it("refreshes once before layout and sorting read the snapshot", function()
            now = 1
            QuestieTracker:Update()
            QuestieTracker:Update() -- The throttled call does not rebuild the data again.

            assert.spy(TrackerData.Refresh).was.called(1)
            assert.spy(TrackerUtils.GetShownQuestGroups).was.called(1)
        end)

        it("refreshes only the affected quest for combat-safe text updates", function()
            now, inCombat = 1, true
            local quest = {Id = 91741, Objectives = {}}
            TrackerData.RefreshQuest = spy.new(function() return quest end)
            pool.UpdateQuestLines = spy.new(function() end)

            QuestieTracker:Update()
            QuestieTracker.UpdateQuestLines(91741)

            assert.spy(TrackerData.Refresh).was.not_called()
            assert.spy(TrackerData.RefreshQuest).was.called_with(91741)
            assert.spy(pool.UpdateQuestLines).was.called_with(91741, quest)
        end)

        describe("quest-log checks", function()
            local layouts

            local function _CountLayouts()
                layouts = layouts + 1
                return {}, {}
            end

            before_each(function()
                layouts = 0
                header.Update = function() end
                TrackerUtils.GetShownQuestGroups = _CountLayouts
                -- Initialization at time zero throttles the first forced update. Finish it before testing conditional checks.
                now = 1
                startupUpdate()
                assert.are.equal(1, layouts)
            end)

            it("skips the layout when quest data is unchanged since the last one", function()
                now = 2
                QuestieTracker:Update(true)

                assert.spy(TrackerData.Refresh).was.called(2)
                assert.are.equal(1, layouts)
            end)

            for _, event in ipairs({"UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED"}) do
                it("leaves an ordinary tracker alone on " .. event, function()
                    local queued = _CaptureCombatQueue()
                    questFrame.scripts.OnEvent(questFrame, event)
                    assert.are.equal(0, #queued)
                end)

                it("remeasures visible summaries on " .. event .. " after combat", function()
                    _AddSummary("rows", 3)
                    assert.spy(questFrame.RegisterEvent).was.called_with(match.is_ref(questFrame), event)
                    local queued = _CaptureCombatQueue()
                    now, inCombat = 2, true
                    QuestieTracker.QueueUpdate(true)
                    questFrame.scripts.OnEvent(questFrame, event)
                    assert.are.equal(1, #queued)
                    assert.are.equal(1, layouts)

                    inCombat = false
                    queued[1]()
                    assert.are.equal(2, layouts)
                end)
            end

            local function _QueuePetBattleHide()
                expansion.Current = expansion.MoP
                QuestieLoader:ImportModule("ChallengeModeTimer").SetTimerLabel = function() end
                _G.C_PetBattles = {IsInBattle = function() return true end}
                Questie.db.profile.hideTrackerInPetBattles = true
                baseFrame:Show()
                local queued = _CaptureCombatQueue()
                now = 2
                QuestieTracker.QueueUpdate(true)
                QuestieTracker:Update()
                return queued
            end

            it("keeps the tracker visible if pet battle hiding is turned off before the queue drains", function()
                local queued = _QueuePetBattleHide()
                Questie.db.profile.hideTrackerInPetBattles = false
                QuestieTracker:Show()
                for _, callback in ipairs(queued) do callback() end
                assert.is_true(baseFrame:IsShown())
            end)

            it("ignores a queued pet battle hide when hiding is re-enabled after the battle ends", function()
                local queued = _QueuePetBattleHide()

                -- Show merges into the pending redraw. Closing with hiding off queues no further Show.
                Questie.db.profile.hideTrackerInPetBattles = false
                QuestieTracker:Show()
                _G.C_PetBattles.IsInBattle = function() return false end
                Questie.db.profile.hideTrackerInPetBattles = true

                for _, callback in ipairs(queued) do callback() end
                assert.is_true(baseFrame:IsShown())
            end)

            it("hides the tracker if the pet battle is still active when the queue drains", function()
                local queued = _QueuePetBattleHide()
                for _, callback in ipairs(queued) do callback() end
                assert.is_false(baseFrame:IsShown())
            end)

            it("ignores an older hide when the tracker is toggled back on during combat", function()
                Questie.db.profile.hideTrackerInCombat = true
                Questie.db.profile.stickyDurabilityFrame = true
                Questie.db.profile.stickyVoiceOverFrame = true
                QuestieTracker.ResetDurabilityFrame = spy.new(function() end)
                QuestieTracker.ResetVoiceOverFrame = spy.new(function() end)
                baseFrame:Show()
                local queued = _CaptureCombatQueue()
                now = 2
                QuestieTracker.QueueUpdate(true)
                QuestieTracker:Toggle()

                inCombat = true
                QuestieTracker.HandleCombatStarted()
                QuestieTracker:Toggle()
                now, inCombat = 3, false
                QuestieTracker.HandleCombatEnded()
                for _, callback in ipairs(queued) do callback() end

                assert.is_true(baseFrame:IsShown())
                assert.spy(QuestieTracker.ResetDurabilityFrame).was.not_called()
                assert.spy(QuestieTracker.ResetVoiceOverFrame).was.not_called()
            end)

            it("hides the tracker when it stays disabled until the queue drains", function()
                baseFrame:Show()
                local queued = _CaptureCombatQueue()
                now = 2
                QuestieTracker:Toggle()
                assert.is_true(baseFrame:IsShown())

                for _, callback in ipairs(queued) do callback() end
                assert.is_false(baseFrame:IsShown())
            end)

            it("lays out when quest data changed since the last layout", function()
                revision = 1
                now = 2
                QuestieTracker:Update(true)

                assert.are.equal(2, layouts)
            end)

            it("lays out on the next quest-log check after a throttled explicit update", function()
                now = 1.05
                QuestieTracker:Update()
                now = 2
                QuestieTracker:Update(true)

                assert.are.equal(2, layouts)
            end)

            it("should run a dropped update once the throttle window has passed", function()
                local afters = {}
                _G.C_Timer.After = function(delay, callback) table.insert(afters, {delay = delay, callback = callback}) end
                now = 1.05
                QuestieTracker:Update()
                QuestieTracker:Update(true)

                assert.are.equal(1, layouts)
                assert.are.equal(1, #afters)
                assert.is_true(math.abs(afters[1].delay - 0.05) < 1e-9)

                now = 1.1
                afters[1].callback()

                assert.are.equal(2, layouts)
            end)

            it("removes an earned achievement after combat interrupts a throttled quest-log check", function()
                dofile("Modules/EventHandler/AchievementEventHandler.lua")
                local achievements = QuestieLoader:ImportModule("AchievementEventHandler")
                expansion.Current = expansion.Wotlk
                local trackedIds = {42}
                local rendered = {}
                AchievementSection.Draw = function() table.insert(rendered, trackedIds) end
                now = 2
                QuestieTracker:Update()

                local queued = _CaptureCombatQueue()
                local onThrottleEnd
                _G.C_Timer.After = function(_, callback) onThrottleEnd = callback end

                -- The achievement changes without changing the quest revision. Only the first queued update fits before combat.
                now = 2.01
                QuestieTracker.QueueUpdate(true)
                trackedIds = {}
                achievements.AchievementEarned()
                now = 2.05
                table.remove(queued, 1)()

                now, inCombat = 2.11, true
                onThrottleEnd()
                assert.are_same({{42}}, rendered)

                now, inCombat = 3, false
                for _, callback in ipairs(queued) do callback() end
                assert.are_same({{42}, {}}, rendered)
            end)

            it("rechecks quests after combat without redrawing an unchanged layout", function()
                local queued = _CaptureCombatQueue()
                local onThrottleEnd
                _G.C_Timer.After = function(_, callback) onThrottleEnd = callback end
                now = 1.05
                QuestieTracker:Update(true)

                now, inCombat = 1.11, true
                onThrottleEnd()
                now, inCombat = 2, false
                for _, callback in ipairs(queued) do callback() end

                assert.spy(TrackerData.Refresh).was.called(2)
                assert.are.equal(1, layouts)
            end)

            it("does not let a skipped check throttle the next explicit update", function()
                now = 2
                QuestieTracker:Update(true)
                now = 2.05
                QuestieTracker:Update()

                assert.are.equal(2, layouts)
            end)

            it("retries a layout that failed partway", function()
                TrackerUtils.GetShownQuestGroups = function() error("layout failed") end
                revision = 1
                now = 2
                assert.has_error(function() QuestieTracker:Update(true) end)
                TrackerUtils.GetShownQuestGroups = _CountLayouts
                now = 3
                QuestieTracker:Update(true)

                assert.are.equal(2, layouts)
            end)

            -- Zoning in changes no quest data, but the quest layout on screen is no longer the right one.
            it("should lay out a Challenge Mode entered without quest changes", function()
                expansion.Current = expansion.MoP
                pool.GetNextLine = function() return nil end
                infoMock.invokes(function() return "Temple of the Jade Serpent", "party", 8, "Challenge Mode" end)
                now = 2
                QuestieTracker:Update(true)

                assert.spy(ScenarioSection.Draw).was.called_with(true)
                assert.are.equal(1, layouts)
            end)

            it("should lay out quests again after leaving a Challenge Mode", function()
                expansion.Current = expansion.MoP
                pool.GetNextLine = function() return nil end
                QuestieLoader:ImportModule("ChallengeModeTimer").SetTimerLabel = function() end
                infoMock.invokes(function() return "Temple of the Jade Serpent", "party", 8, "Challenge Mode" end)
                now = 2
                QuestieTracker:Update()
                infoMock.invokes(function() return "Outside", "none" end)
                -- This tracker was loaded as Era, without MoP achievement state. The quest layout is the same.
                expansion.Current = expansion.Era
                now = 3
                QuestieTracker:Update(true)

                assert.are.equal(2, layouts)
                assert.spy(QuestSection.Draw).was.called(2)
            end)
        end)

        describe("hidden or collapsed tracker", function()
            local layouts, timerMock

            before_each(function()
                layouts = 0
                header.Update = function() end
                TrackerUtils.GetShownQuestGroups = function()
                    layouts = layouts + 1
                    return {}, {}
                end
                local afters = {}
                _G.C_Timer.After = function(_, callback) table.insert(afters, callback) end
                now = 1
                QuestieTracker:Update()
                -- The first run allows formatting with a delayed update
                afters[1]()
                _G.C_Timer.After = function() end
                assert.are.equal(1, layouts)

                QuestieTracker.UpdateFormatting = spy.new(function() end)
                QuestieTracker.UpdateWidth = spy.new(function() end)
                QuestieTracker.UpdateHeight = spy.new(function() end)
                Questie.db.profile.trackerHeaderEnabled = true
                TrackerData.GetQuests = function() return {} end
                now = 2
            end)

            after_each(function()
                if timerMock then
                    timerMock:revert()
                    timerMock = nil
                end
                Questie.db.profile.trackerHeaderEnabled = nil
                Questie.db.profile.hideTrackerInInstances = false
            end)

            it("should not lay out while the tracker is hidden in an instance", function()
                Questie.db.profile.hideTrackerInInstances = true
                instanceMock.invokes(function() return true end)
                QuestieTracker.HandleZoneChanged()

                QuestieTracker:Update()

                assert.are.equal(1, layouts)
                assert.spy(QuestieTracker.UpdateFormatting).was.not_called()
            end)

            it("should lay out again when the tracker is shown after leaving the instance", function()
                Questie.db.profile.hideTrackerInInstances = true
                instanceMock.invokes(function() return true end)
                QuestieTracker.HandleZoneChanged()
                QuestieTracker:Update()

                instanceMock.invokes(function() return false end)
                now = 3
                QuestieTracker.HandleZoneChanged()

                assert.are.equal(2, layouts)
            end)

            it("should only size the header while the tracker is collapsed", function()
                Questie.db.char.isTrackerExpanded = false

                QuestieTracker:Update()

                assert.are.equal(1, layouts)
                assert.spy(QuestSection.Draw).was.called(1)
                assert.spy(QuestieTracker.UpdateFormatting).was.called(1)
                assert.spy(QuestieTracker.UpdateWidth).was.called(1)
                assert.spy(QuestieTracker.UpdateHeight).was.called(1)
            end)

            it("should keep the timers of completed quests current while the tracker is collapsed", function()
                local quest = {Id = 11, IsComplete = function() return 1 end}
                TrackerData.GetQuests = function() return {[11] = quest} end
                local timers = QuestieLoader:ImportModule("TrackerQuestTimers")
                timerMock = stub(timers, "UpdateAndGetRemainingTime")
                Questie.db.char.isTrackerExpanded = false

                QuestieTracker:Update()

                assert.stub(timerMock).was.called_with(timers, quest)
            end)

            it("should lay out the quests when the collapsed tracker has no header", function()
                Questie.db.char.isTrackerExpanded = false
                Questie.db.profile.trackerHeaderEnabled = false

                QuestieTracker:Update()

                assert.are.equal(2, layouts)
            end)

            it("should lay out the quests when the tracker is expanded again", function()
                Questie.db.char.isTrackerExpanded = false
                QuestieTracker:Update()

                Questie.db.char.isTrackerExpanded = true
                now = 3
                QuestieTracker:Update()

                assert.are.equal(2, layouts)
            end)
        end)

        describe("saved focus before the first full refresh", function()
            local original, objective

            before_each(function()
                objective = {Index = 3, HideIcons = true, spawnList = {{Spawns = {[12] = {{50, 50}}}}}}
                original = {Id = 11, HideIcons = true, Objectives = {[3] = objective}, SpecialObjectives = {}}
                ActiveQuests.Reset()
                ActiveQuests.Add(11, original)
                QuestieLoader:ImportModule("QuestieDB").GetQuest = function() return original end
                TrackerData.RefreshQuest = spy.new(function()
                    return {Id = 11, enrichment = original, Objectives = {{enrichment = objective}},
                        SpecialObjectives = {}, IsComplete = function() return 0 end}
                end)
                dofile("Modules/Tracker/TrackerMapEligibility.lua")
                dofile("Modules/Tracker/TrackerUtils.lua")
                TrackerUtils.IsVoiceOverLoaded = function() return false end
                TrackerUtils.IsSpokenLoaded = function() return false end
                QuestieTracker.started = false
            end)

            it("restores quest focus through an explicit single-quest refresh", function()
                Questie.db.char.TrackerFocus = 11

                local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))

                assert.is_true(initialized, err)
                assert.spy(TrackerData.Refresh).was.not_called()
                assert.spy(TrackerData.RefreshQuest).was.called_with(11)
                assert.are.equal(11, Questie.db.char.TrackerFocus)
                assert.is_nil(original.HideIcons)
                assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(false)
            end)

            it("keeps saved focus while its quest is still loading and restores it on a later update", function()
                local ready = false
                TrackerData.RefreshQuest = spy.new(function()
                    return {Id = 11, enrichment = ready and original or nil, Objectives = {{enrichment = objective}},
                        SpecialObjectives = {}, IsComplete = function() return 0 end}
                end)
                TrackerData.ContainsQuest = function() return true end
                Questie.db.char.TrackerFocus = 11

                local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))

                assert.is_true(initialized, err)
                assert.are.equal(11, Questie.db.char.TrackerFocus)
                assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()

                ready, now = true, 1
                TrackerUtils.GetShownQuestGroups = function() return {}, {} end
                QuestieTracker:Update()

                assert.is_nil(original.HideIcons)
                assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(false)
            end)

            it("should restore saved focus while the tracker is hidden in an instance", function()
                local ready = false
                TrackerData.RefreshQuest = spy.new(function()
                    return {Id = 11, enrichment = ready and original or nil, Objectives = {{enrichment = objective}},
                        SpecialObjectives = {}, IsComplete = function() return 0 end}
                end)
                TrackerData.ContainsQuest = function() return true end
                TrackerUtils.GetShownQuestGroups = function() return {}, {} end
                header.Update = function() end
                Questie.db.char.TrackerFocus = 11
                local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))
                assert.is_true(initialized, err)
                now = 1
                QuestieTracker:Update()
                Questie.db.profile.hideTrackerInInstances = true
                instanceMock.invokes(function() return true end)
                QuestieTracker.HandleZoneChanged()

                ready, now = true, 2
                QuestieTracker:Update()
                Questie.db.profile.hideTrackerInInstances = false

                assert.is_nil(original.HideIcons)
                assert.spy(MapIconVisibility.ToggleQuestNotes).was.called_with(false)
            end)

            it("clears saved focus that still cannot apply once the restore timeout passes", function()
                TrackerData.RefreshQuest = spy.new(function()
                    return {Id = 11, Objectives = {}, SpecialObjectives = {}, IsComplete = function() return 0 end}
                end)
                TrackerData.ContainsQuest = function() return true end
                TrackerUtils.GetShownQuestGroups = function() return {}, {} end
                TrackerUtils.UnFocus = spy.new(function() Questie.db.char.TrackerFocus = nil end)
                Questie.db.char.TrackerFocus = 11

                local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))
                assert.is_true(initialized, err)

                now = 30
                QuestieTracker:Update()
                assert.are.equal(11, Questie.db.char.TrackerFocus)

                now = 61
                TrackerData.Refresh:clear() -- The shared header stub asserts one refresh per update.
                QuestieTracker:Update()
                assert.spy(TrackerUtils.UnFocus).was.called(1)
                assert.is_nil(Questie.db.char.TrackerFocus)
                assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
            end)

            it("should clear a saved objective focus from older versions at startup", function()
                Questie.db.char.TrackerFocus = "11 3"

                local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))

                assert.is_true(initialized, err)
                assert.is_nil(Questie.db.char.TrackerFocus)
                assert.spy(TrackerData.RefreshQuest).was.not_called()
            end)

            it("clears saved focus when its quest is no longer in the quest log", function()
                TrackerData.RefreshQuest = spy.new(function() return nil end)
                TrackerData.ContainsQuest = function() return false end
                TrackerUtils.UnFocus = spy.new(function() Questie.db.char.TrackerFocus = nil end)
                Questie.db.char.TrackerFocus = 11

                local initialized, err = coroutine.resume(coroutine.create(QuestieTracker.Initialize))

                assert.is_true(initialized, err)
                assert.spy(TrackerUtils.UnFocus).was.called(1)
                assert.spy(MapIconVisibility.ToggleQuestNotes).was.not_called()
            end)
        end)
    end)

    describe("ToggleTracker", function()
        it("should collapse when tracker is expanded", function()
            Questie.db.char.isTrackerExpanded = true
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.ToggleTracker()

            assert.spy(QuestieTracker.Collapse).was.called()
        end)

        it("should expand when tracker is collapsed", function()
            Questie.db.char.isTrackerExpanded = false
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.ToggleTracker()

            assert.spy(QuestieTracker.Expand).was.called()
        end)

        it("should do nothing when tracker is disabled", function()
            Questie.db.profile.trackerEnabled = false
            QuestieTracker.Collapse = spy.new(function() end)
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.ToggleTracker()

            assert.spy(QuestieTracker.Collapse).was.not_called()
            assert.spy(QuestieTracker.Expand).was.not_called()
        end)
    end)

    describe("HandleZoneChanged", function()
        it("should collapse the tracker when entering an instance with minimize enabled", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Collapse).was.called()
        end)

        it("should not claim ownership of an already-manually-minimized tracker when entering an instance, so it is not auto-expanded on leaving", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            Questie.db.char.isTrackerExpanded = false -- manually minimized by the player before entering
            _G.IsInInstance = function() return true end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.HandleZoneChanged() -- entering the instance

            _G.IsInInstance = function() return false end
            _G.UnitIsGhost = function() return false end
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleZoneChanged() -- leaving the instance

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)

        it("should queue the collapse via QuestieCombatQueue instead of calling it directly", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieCombatQueue.Queue = spy.new(function() end)
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieCombatQueue.Queue).was.called()
            assert.spy(QuestieTracker.Collapse).was.not_called()
        end)

        it("should hide the tracker directly when entering an instance with hide enabled", function()
            Questie.db.profile.hideTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.Hide = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Hide).was.called()
        end)

        it("should update the tracker when only the quests of the current zone are shown", function()
            Questie.db.profile.trackerShowOnlyCurrentZoneQuests = true
            _G.IsInInstance = function() return false end
            QuestieTracker.Update = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Update).was.called_with(QuestieTracker, false)
        end)

        it("should not update the tracker on a zone change when quests of every zone are shown", function()
            Questie.db.profile.trackerShowOnlyCurrentZoneQuests = false
            _G.IsInInstance = function() return false end
            QuestieTracker.Update = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("should do nothing when the tracker is disabled, even if in an instance with minimize enabled", function()
            Questie.db.profile.trackerEnabled = false
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Collapse).was.not_called()
        end)

        it("should do nothing when leaving an instance while the tracker is disabled, even if previously minimized", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- entered instance, minimizedByInstance is now true

            Questie.db.profile.trackerEnabled = false
            _G.IsInInstance = function() return false end
            _G.UnitIsGhost = function() return false end
            Questie.db.char.isTrackerExpanded = false
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)

        it("should expand the tracker when leaving an instance after having been minimized", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- entered instance, minimizedByInstance is now true

            _G.IsInInstance = function() return false end
            _G.UnitIsGhost = function() return false end
            Questie.db.char.isTrackerExpanded = false
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Expand).was.called()
        end)

        it("should show the tracker when leaving an instance after having been hidden", function()
            Questie.db.profile.hideTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- entered instance, hiddenByInstance is now true

            _G.IsInInstance = function() return false end
            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Show).was.called()
        end)

        it("should not expand when leaving an instance if minimize was turned off in the meantime", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- entered instance, minimizedByInstance is now true

            Questie.db.profile.minimizeTrackerInInstances = false
            _G.IsInInstance = function() return false end
            _G.UnitIsGhost = function() return false end
            Questie.db.char.isTrackerExpanded = false
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)

        it("should not expand when leaving an instance while the player is a ghost", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- entered instance, minimizedByInstance is now true

            _G.IsInInstance = function() return false end
            _G.UnitIsGhost = function() return true end
            Questie.db.char.isTrackerExpanded = false
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)

        it("should not show when leaving an instance if hide was turned off in the meantime", function()
            Questie.db.profile.hideTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- entered instance, hiddenByInstance is now true

            Questie.db.profile.hideTrackerInInstances = false
            _G.IsInInstance = function() return false end
            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Show).was.not_called()
        end)

        it("should do nothing when leaving an instance if the tracker was never minimized or hidden by it", function()
            _G.IsInInstance = function() return false end
            QuestieTracker.Expand = spy.new(function() end)
            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Expand).was.not_called()
            assert.spy(QuestieTracker.Show).was.not_called()
        end)
    end)

    describe("OnMinimizeInInstancesChanged", function()
        it("should collapse the tracker when enabled while in an instance and expanded", function()
            Questie.db.char.isTrackerExpanded = true
            _G.IsInInstance = function() return true end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.OnMinimizeInInstancesChanged(true)

            assert.spy(QuestieTracker.Collapse).was.called()
        end)

        it("should not collapse the tracker when enabled while not in an instance", function()
            _G.IsInInstance = function() return false end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.OnMinimizeInInstancesChanged(true)

            assert.spy(QuestieTracker.Collapse).was.not_called()
        end)

        it("should expand the tracker when disabled after it claimed ownership of the collapse", function()
            Questie.db.char.isTrackerExpanded = true
            _G.IsInInstance = function() return true end
            QuestieTracker.OnMinimizeInInstancesChanged(true) -- claims ownership

            Questie.db.char.isTrackerExpanded = false
            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.OnMinimizeInInstancesChanged(false)

            assert.spy(QuestieTracker.Expand).was.called()
        end)

        it("should not expand the tracker when disabled if it never claimed ownership (manually minimized)", function()
            Questie.db.char.isTrackerExpanded = false -- already manually minimized
            _G.IsInInstance = function() return true end
            QuestieTracker.OnMinimizeInInstancesChanged(true) -- does not claim ownership

            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.OnMinimizeInInstancesChanged(false)

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)
    end)

    describe("OnHideInInstancesChanged", function()
        it("should hide the tracker when enabled while in an instance", function()
            _G.IsInInstance = function() return true end
            QuestieTracker.Hide = spy.new(function() end)

            QuestieTracker.OnHideInInstancesChanged(true)

            assert.spy(QuestieTracker.Hide).was.called()
        end)

        it("should not hide the tracker when enabled while not in an instance", function()
            _G.IsInInstance = function() return false end
            QuestieTracker.Hide = spy.new(function() end)

            QuestieTracker.OnHideInInstancesChanged(true)

            assert.spy(QuestieTracker.Hide).was.not_called()
        end)

        it("should show the tracker when disabled after it claimed ownership of the hide", function()
            _G.IsInInstance = function() return true end
            QuestieTracker.OnHideInInstancesChanged(true) -- claims ownership

            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.OnHideInInstancesChanged(false)

            assert.spy(QuestieTracker.Show).was.called()
        end)

        it("should not show the tracker when disabled if it never claimed ownership", function()
            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.OnHideInInstancesChanged(false)

            assert.spy(QuestieTracker.Show).was.not_called()
        end)
    end)

    describe("HandleCombatStarted / HandleCombatEnded", function()
        local originalTimer

        before_each(function()
            originalTimer = _G.C_Timer
            _G.C_Timer = {After = function() end}
        end)

        after_each(function()
            _G.C_Timer = originalTimer
        end)

        it("should collapse the tracker when entering combat with minimize enabled and expanded", function()
            Questie.db.profile.minimizeTrackerInCombat = true
            Questie.db.char.isTrackerExpanded = true
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.HandleCombatStarted()

            assert.spy(QuestieTracker.Collapse).was.called()
        end)

        it("should hide the tracker when entering combat with hide enabled", function()
            Questie.db.profile.hideTrackerInCombat = true
            QuestieTracker.Hide = spy.new(function() end)

            QuestieTracker.HandleCombatStarted()

            assert.spy(QuestieTracker.Hide).was.called()
        end)

        it("should re-collapse when entering combat while already in an instance with minimize enabled", function()
            Questie.db.profile.minimizeTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.HandleCombatStarted()

            assert.spy(QuestieTracker.Collapse).was.called()
        end)

        it("should expand the tracker when leaving combat after it was minimized due to combat", function()
            Questie.db.profile.minimizeTrackerInCombat = true
            Questie.db.char.isTrackerExpanded = true
            QuestieTracker.HandleCombatStarted() -- entered combat, claims ownership

            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleCombatEnded()

            assert.spy(QuestieTracker.Expand).was.called()
        end)

        it("should not expand when leaving combat while still in an instance that also wants it minimized", function()
            Questie.db.profile.minimizeTrackerInCombat = true
            Questie.db.profile.minimizeTrackerInInstances = true
            Questie.db.char.isTrackerExpanded = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleCombatStarted() -- entered combat, claims ownership

            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.HandleCombatEnded()

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)

        it("should show the tracker when leaving combat after it was hidden due to combat", function()
            Questie.db.profile.hideTrackerInCombat = true
            QuestieTracker.HandleCombatStarted() -- entered combat, claims ownership

            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.HandleCombatEnded()

            assert.spy(QuestieTracker.Show).was.called()
        end)

        it("should not show when leaving combat while still in an instance that also wants it hidden", function()
            Questie.db.profile.hideTrackerInCombat = true
            Questie.db.profile.hideTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleCombatStarted() -- entered combat, claims ownership

            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.HandleCombatEnded()

            assert.spy(QuestieTracker.Show).was.not_called()
        end)

        it("should queue an Update when leaving combat after minimize was active due to combat", function()
            Questie.db.profile.minimizeTrackerInCombat = true
            Questie.db.char.isTrackerExpanded = true
            QuestieTracker.HandleCombatStarted()

            QuestieCombatQueue.Queue = spy.new(function() end)

            QuestieTracker.HandleCombatEnded()

            assert.spy(QuestieCombatQueue.Queue).was.called()
        end)

        it(
            "should transfer minimize ownership from combat to instance when entering an instance while minimized by combat, so leaving the instance later still expands",
            function()
                Questie.db.profile.minimizeTrackerInCombat = true
                Questie.db.profile.minimizeTrackerInInstances = true
                Questie.db.char.isTrackerExpanded = true
                _G.IsInInstance = function() return false end
                QuestieTracker.Collapse = spy.new(function() Questie.db.char.isTrackerExpanded = false end)

                QuestieTracker.HandleCombatStarted() -- combat starts outside the instance, claims ownership via minimizedByCombat

                _G.IsInInstance = function() return true end
                QuestieTracker.HandleZoneChanged() -- zones into the instance while still collapsed/in combat

                QuestieTracker.HandleCombatEnded() -- combat ends while still in the instance; ownership should transfer to minimizedByInstance

                _G.IsInInstance = function() return false end
                _G.UnitIsGhost = function() return false end
                QuestieTracker.Expand = spy.new(function() end)
                QuestieTracker.HandleZoneChanged() -- leaves the instance

                assert.spy(QuestieTracker.Expand).was.called()
            end)

        it("should keep minimize ownership with instance when entering combat while minimized by instance, so leaving the instance still expands", function()
            Questie.db.profile.minimizeTrackerInCombat = true
            Questie.db.profile.minimizeTrackerInInstances = true
            Questie.db.char.isTrackerExpanded = true
            _G.IsInInstance = function() return true end
            QuestieTracker.Collapse = spy.new(function() Questie.db.char.isTrackerExpanded = false end)

            QuestieTracker.HandleZoneChanged() -- enters the instance, claims ownership via minimizedByInstance

            QuestieTracker.HandleCombatStarted() -- combat starts while already minimized by the instance

            QuestieTracker.HandleCombatEnded() -- combat ends while still in the instance

            _G.IsInInstance = function() return false end
            _G.UnitIsGhost = function() return false end
            QuestieTracker.Expand = spy.new(function() end)
            QuestieTracker.HandleZoneChanged() -- leaves the instance

            assert.spy(QuestieTracker.Expand).was.called()
        end)

        it("should transfer hide ownership from combat to instance when entering an instance while hidden by combat, so leaving the instance later still shows",
            function()
                Questie.db.profile.hideTrackerInCombat = true
                Questie.db.profile.hideTrackerInInstances = true
                _G.IsInInstance = function() return false end

                QuestieTracker.HandleCombatStarted() -- combat starts outside the instance, claims ownership via hiddenByCombat

                _G.IsInInstance = function() return true end
                QuestieTracker.HandleZoneChanged() -- zones into the instance while still hidden/in combat

                QuestieTracker.HandleCombatEnded() -- combat ends while still in the instance; ownership should transfer to hiddenByInstance

                _G.IsInInstance = function() return false end
                QuestieTracker.Show = spy.new(function() end)
                QuestieTracker.HandleZoneChanged() -- leaves the instance

                assert.spy(QuestieTracker.Show).was.called()
            end)

        it("should keep hide ownership with instance when entering combat while hidden by instance, so leaving the instance still shows", function()
            Questie.db.profile.hideTrackerInCombat = true
            Questie.db.profile.hideTrackerInInstances = true
            _G.IsInInstance = function() return true end

            QuestieTracker.HandleZoneChanged() -- enters the instance, claims ownership via hiddenByInstance

            QuestieTracker.HandleCombatStarted() -- combat starts while already hidden by the instance

            QuestieTracker.HandleCombatEnded() -- combat ends while still in the instance

            _G.IsInInstance = function() return false end
            QuestieTracker.Show = spy.new(function() end)
            QuestieTracker.HandleZoneChanged() -- leaves the instance

            assert.spy(QuestieTracker.Show).was.called()
        end)
    end)

    describe("OnMinimizeInCombatChanged", function()
        it("should collapse the tracker when enabled while in combat and expanded", function()
            Questie.db.char.isTrackerExpanded = true
            _G.InCombatLockdown = function() return true end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.OnMinimizeInCombatChanged(true)

            assert.spy(QuestieTracker.Collapse).was.called()
        end)

        it("should not collapse the tracker when enabled while not in combat", function()
            _G.InCombatLockdown = function() return false end
            QuestieTracker.Collapse = spy.new(function() end)

            QuestieTracker.OnMinimizeInCombatChanged(true)

            assert.spy(QuestieTracker.Collapse).was.not_called()
        end)

        it("should expand the tracker when disabled after it claimed ownership of the collapse", function()
            Questie.db.char.isTrackerExpanded = true
            _G.InCombatLockdown = function() return true end
            QuestieTracker.OnMinimizeInCombatChanged(true) -- claims ownership

            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.OnMinimizeInCombatChanged(false)

            assert.spy(QuestieTracker.Expand).was.called()
        end)

        it("should not expand the tracker when disabled if it never claimed ownership (manually minimized)", function()
            Questie.db.char.isTrackerExpanded = false -- already manually minimized
            _G.InCombatLockdown = function() return true end
            QuestieTracker.OnMinimizeInCombatChanged(true) -- does not claim ownership, tracker was not expanded

            QuestieTracker.Expand = spy.new(function() end)

            QuestieTracker.OnMinimizeInCombatChanged(false)

            assert.spy(QuestieTracker.Expand).was.not_called()
        end)

        it("should not expand when disabled while still minimized for an instance, and should transfer ownership so leaving the instance still expands",
            function()
                Questie.db.profile.minimizeTrackerInCombat = true
                Questie.db.profile.minimizeTrackerInInstances = true
                Questie.db.char.isTrackerExpanded = true
                _G.InCombatLockdown = function() return true end
                _G.IsInInstance = function() return false end
                QuestieTracker.Collapse = spy.new(function() Questie.db.char.isTrackerExpanded = false end)

                QuestieTracker.OnMinimizeInCombatChanged(true) -- combat claims ownership, outside any instance

                _G.IsInInstance = function() return true end
                QuestieTracker.HandleZoneChanged() -- zones into the instance while still collapsed/in combat

                QuestieTracker.Expand = spy.new(function() end)
                QuestieTracker.OnMinimizeInCombatChanged(false) -- disables combat-minimize while still in the instance

                assert.spy(QuestieTracker.Expand).was.not_called()

                -- Ownership should have transferred to the instance: leaving it afterwards should expand.
                _G.IsInInstance = function() return false end
                _G.UnitIsGhost = function() return false end
                QuestieTracker.HandleZoneChanged()

                assert.spy(QuestieTracker.Expand).was.called()
            end)
    end)

    describe("OnHideInCombatChanged", function()
        it("should hide the tracker when enabled while in combat", function()
            _G.InCombatLockdown = function() return true end
            QuestieTracker.Hide = spy.new(function() end)

            QuestieTracker.OnHideInCombatChanged(true)

            assert.spy(QuestieTracker.Hide).was.called()
        end)

        it("should not hide the tracker when enabled while not in combat", function()
            _G.InCombatLockdown = function() return false end
            QuestieTracker.Hide = spy.new(function() end)

            QuestieTracker.OnHideInCombatChanged(true)

            assert.spy(QuestieTracker.Hide).was.not_called()
        end)

        it("should show the tracker when disabled after it claimed ownership of the hide", function()
            _G.InCombatLockdown = function() return true end
            QuestieTracker.OnHideInCombatChanged(true) -- claims ownership

            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.OnHideInCombatChanged(false)

            assert.spy(QuestieTracker.Show).was.called()
        end)

        it("should not show the tracker when disabled if it never claimed ownership", function()
            QuestieTracker.Show = spy.new(function() end)

            QuestieTracker.OnHideInCombatChanged(false)

            assert.spy(QuestieTracker.Show).was.not_called()
        end)

        it("should not clear instance-hidden state when disabling hide-in-combat while still hidden by an instance", function()
            Questie.db.profile.hideTrackerInInstances = true
            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- legitimately hidden by the instance

            Questie.db.profile.hideTrackerInCombat = true
            _G.InCombatLockdown = function() return true end
            QuestieTracker.OnHideInCombatChanged(true) -- also hidden by combat now

            QuestieTracker.OnHideInCombatChanged(false) -- toggling combat-hide off mid-fight, still inside the instance

            -- The instance-hide should still be in effect: leaving the instance afterwards
            -- should still show the tracker, proving hiddenByInstance was not cleared above.
            _G.IsInInstance = function() return false end
            QuestieTracker.Show = spy.new(function() end)
            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Show).was.called()
        end)

        it("should not show when disabled while still hidden for an instance, and should transfer ownership so leaving the instance still shows", function()
            Questie.db.profile.hideTrackerInCombat = true
            Questie.db.profile.hideTrackerInInstances = true
            _G.InCombatLockdown = function() return true end
            _G.IsInInstance = function() return false end

            QuestieTracker.OnHideInCombatChanged(true) -- combat claims ownership, outside any instance

            _G.IsInInstance = function() return true end
            QuestieTracker.HandleZoneChanged() -- zones into the instance while still hidden/in combat

            QuestieTracker.Show = spy.new(function() end)
            QuestieTracker.OnHideInCombatChanged(false) -- disables combat-hide while still in the instance

            assert.spy(QuestieTracker.Show).was.not_called()

            -- Ownership should have transferred to the instance: leaving it afterwards should show.
            _G.IsInInstance = function() return false end
            QuestieTracker.HandleZoneChanged()

            assert.spy(QuestieTracker.Show).was.called()
        end)
    end)

    describe("Collapse and Expand", function()
        it("should guard against calling when conditions are not met", function()
            -- Test that Collapse does nothing when tracker is already collapsed
            Questie.db.char.isTrackerExpanded = false
            _G.InCombatLockdown = function() return false end

            -- This should be a no-op since isTrackerExpanded is false (guard fails)
            QuestieTracker:Collapse()
            assert.is_false(Questie.db.char.isTrackerExpanded)
        end)

        it("should guard against calling when conditions are not met (expand)", function()
            -- Test that Expand does nothing when tracker is already expanded
            Questie.db.char.isTrackerExpanded = true
            _G.InCombatLockdown = function() return false end

            -- This should be a no-op since isTrackerExpanded is true (guard fails)
            QuestieTracker:Expand()
            assert.is_true(Questie.db.char.isTrackerExpanded)
        end)
    end)
end)
