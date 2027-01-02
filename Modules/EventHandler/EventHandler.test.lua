dofile("setupTests.lua")
local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("EventHandler event dispatch", function()
    local savedGlobals
    local savedQuestieFields
    local originalQuestAccepted
    ---@type RelevanceSort
    local RelevanceSort
    local originalRelevanceAccept
    local originalExpansion
    local callbacks
    local bucketEvents
    local scheduledTimers
    local QuestEventHandler
    local QuestieTracker, originalQueueUpdate
    local Expansions
    local QuestieProfessions
    local ProfessionStations
    local AvailableQuests
    local savedSkillCallbacks
    local TrackerRecipes
    local PetFood
    local originalHideUnlearned
    local ZoneHistory
    local savedZoneHistoryFields

    before_each(function()
        savedGlobals = {
            ERR_QUEST_ACCEPTED_S = _G.ERR_QUEST_ACCEPTED_S,
            ERR_QUEST_COMPLETE_S = _G.ERR_QUEST_COMPLETE_S,
            GetQuestLogIndexByID = _G.GetQuestLogIndexByID,
            GetSkillLineInfo = _G.GetSkillLineInfo,
            WorldMapFrame = _G.WorldMapFrame,
            GameTooltip = _G.GameTooltip,
            MouseIsOver = QuestieLoader:ImportModule("QuestieCompat").MouseIsOver,
        }
        savedQuestieFields = {
            IsForever = Questie.IsForever,
            RegisterEvent = Questie.RegisterEvent,
            RegisterBucketEvent = Questie.RegisterBucketEvent,
            RegisterBucketMessage = Questie.RegisterBucketMessage,
            SendMessage = Questie.SendMessage,
            ScheduleTimer = Questie.ScheduleTimer,
        }
        _G.ERR_QUEST_ACCEPTED_S = "Quest accepted: %s"
        _G.ERR_QUEST_COMPLETE_S = "Quest completed: %s"
        _G.GetQuestLogIndexByID = spy.new(function() return 2 end)
        _G.GetSkillLineInfo = function() end
        Questie.IsForever = false
        callbacks = {}
        bucketEvents = {}
        scheduledTimers = {}
        Questie.RegisterEvent = function(_, event, callback) callbacks[event] = callback end
        Questie.RegisterBucketEvent = function(_, event, interval, callback)
            bucketEvents[event] = {interval = interval, callback = callback}
        end
        Questie.RegisterBucketMessage = spy.new(function() end)
        Questie.SendMessage = spy.new(function() end)
        Questie.ScheduleTimer = function(_, callback, delay, ...)
            local timer = {callback = callback, delay = delay, argumentCount = select("#", ...)}
            table.insert(scheduledTimers, timer)
            return timer
        end

        QuestEventHandler = QuestieLoader:ImportModule("QuestEventHandler")
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        originalQueueUpdate = QuestieTracker.QueueUpdate
        QuestieTracker.QueueUpdate = spy.new(function() end)
        originalQuestAccepted = QuestEventHandler.QuestAccepted
        QuestEventHandler.QuestAccepted = spy.new(function() end)
        RelevanceSort = QuestieLoader:ImportModule("RelevanceSort")
        originalRelevanceAccept = RelevanceSort.OnQuestAccepted
        RelevanceSort.OnQuestAccepted = spy.new(function() end)
        Expansions = QuestieLoader:ImportModule("Expansions")
        originalExpansion = Expansions.Current
        Expansions.Current = Expansions.Era
        QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
        ProfessionStations = QuestieLoader:ImportModule("ProfessionStations")
        originalHideUnlearned = ProfessionStations.HideUnlearned
        ProfessionStations.HideUnlearned = spy.new(function() end)
        AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
        savedSkillCallbacks = {
            Update = QuestieProfessions.Update,
            CalculateAndDrawAll = AvailableQuests.CalculateAndDrawAll,
        }
        QuestieProfessions.Update = spy.new(function() return false, false end)
        AvailableQuests.CalculateAndDrawAll = spy.new(function() end)
        local TrackerSuperTrack = QuestieLoader:ImportModule("TrackerSuperTrack")
        TrackerSuperTrack.OnQuestAccepted = function() end
        TrackerRecipes = QuestieLoader:ImportModule("TrackerRecipes")
        TrackerRecipes.IsSupported = function() return false end
        PetFood = QuestieLoader:ImportModule("PetFood")
        PetFood.IsNeeded = function() return false end
        ZoneHistory = QuestieLoader:ImportModule("ZoneHistory")
        savedZoneHistoryFields = {Started = ZoneHistory.OnLoadingScreenStarted, Ended = ZoneHistory.OnLoadingScreenEnded}
        ZoneHistory.OnLoadingScreenStarted = spy.new(function() end)
        ZoneHistory.OnLoadingScreenEnded = spy.new(function() end)

        dofile("Modules/EventHandler/EventHandler.lua")
        QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()
    end)

    after_each(function()
        _G.ERR_QUEST_ACCEPTED_S = savedGlobals.ERR_QUEST_ACCEPTED_S
        _G.ERR_QUEST_COMPLETE_S = savedGlobals.ERR_QUEST_COMPLETE_S
        _G.GetQuestLogIndexByID = savedGlobals.GetQuestLogIndexByID
        _G.GetSkillLineInfo = savedGlobals.GetSkillLineInfo
        _G.WorldMapFrame, _G.GameTooltip = savedGlobals.WorldMapFrame, savedGlobals.GameTooltip
        QuestieLoader:ImportModule("QuestieCompat").MouseIsOver = savedGlobals.MouseIsOver
        Questie.IsForever = savedQuestieFields.IsForever
        Questie.RegisterEvent = savedQuestieFields.RegisterEvent
        Questie.RegisterBucketEvent = savedQuestieFields.RegisterBucketEvent
        Questie.RegisterBucketMessage = savedQuestieFields.RegisterBucketMessage
        Questie.SendMessage = savedQuestieFields.SendMessage
        Questie.ScheduleTimer = savedQuestieFields.ScheduleTimer
        QuestieTracker.QueueUpdate = originalQueueUpdate
        QuestEventHandler.QuestAccepted = originalQuestAccepted
        RelevanceSort.OnQuestAccepted = originalRelevanceAccept
        Expansions.Current = originalExpansion
        QuestieProfessions.Update = savedSkillCallbacks.Update
        AvailableQuests.CalculateAndDrawAll = savedSkillCallbacks.CalculateAndDrawAll
        ProfessionStations.HideUnlearned = originalHideUnlearned
        ZoneHistory.OnLoadingScreenStarted = savedZoneHistoryFields.Started
        ZoneHistory.OnLoadingScreenEnded = savedZoneHistoryFields.Ended
    end)

    it("preserves Classic's explicit log index and quest ID", function()
        callbacks.QUEST_ACCEPTED("QUEST_ACCEPTED", 7, 783)

        assert.spy(QuestEventHandler.QuestAccepted).was.called_with(7, 783)
        assert.spy(RelevanceSort.OnQuestAccepted).was.called_with(783)
        assert.spy(GetQuestLogIndexByID).was.not_called()
    end)

    it("resolves Forever's single quest ID without treating it as a log index", function()
        Questie.IsForever = true

        callbacks.QUEST_ACCEPTED("QUEST_ACCEPTED", 783)

        assert.spy(GetQuestLogIndexByID).was.called_with(783)
        assert.spy(QuestEventHandler.QuestAccepted).was.called_with(2, 783)
        assert.spy(RelevanceSort.OnQuestAccepted).was.called_with(783)
    end)

    it("forwards CRITERIA_UPDATE to QuestEventHandler, which marks criteria-tree progress", function()
        local originalCriteriaUpdate = QuestEventHandler.CriteriaUpdate
        QuestEventHandler.CriteriaUpdate = spy.new(function() end)
        QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()

        callbacks.CRITERIA_UPDATE("CRITERIA_UPDATE")

        assert.spy(QuestEventHandler.CriteriaUpdate).was.called(1)
        QuestEventHandler.CriteriaUpdate = originalCriteriaUpdate
    end)

    it("starts the quest log cache's loading-screen protection at PLAYER_LEAVING_WORLD and at LOADING_SCREEN_ENABLED", function()
        local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        local originalOnLoadingScreenEnabled = QuestLogCache.OnLoadingScreenEnabled
        QuestLogCache.OnLoadingScreenEnabled = spy.new(function() end)

        callbacks.PLAYER_LEAVING_WORLD("PLAYER_LEAVING_WORLD")
        assert.spy(QuestLogCache.OnLoadingScreenEnabled).was.called(1)

        callbacks.LOADING_SCREEN_ENABLED("LOADING_SCREEN_ENABLED")
        assert.spy(QuestLogCache.OnLoadingScreenEnabled).was.called(2)
        QuestLogCache.OnLoadingScreenEnabled = originalOnLoadingScreenEnabled
    end)

    it("lets the tracker's zone history notice a flight at take-off, when the player loses control", function()
        local originalUpdatePlayerZone = ZoneHistory.UpdatePlayerZone
        ZoneHistory.UpdatePlayerZone = spy.new(function() end)

        callbacks.PLAYER_CONTROL_LOST("PLAYER_CONTROL_LOST")

        assert.spy(ZoneHistory.UpdatePlayerZone).was.called(1)
        ZoneHistory.UpdatePlayerZone = originalUpdatePlayerZone
    end)

    it("tells the tracker's zone history when a loading screen starts and ends, to notice a trip", function()
        local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        local originalOnLoadingScreenEnabled = QuestLogCache.OnLoadingScreenEnabled
        QuestLogCache.OnLoadingScreenEnabled = function() end

        callbacks.LOADING_SCREEN_ENABLED("LOADING_SCREEN_ENABLED")
        assert.spy(ZoneHistory.OnLoadingScreenStarted).was.called(1)
        assert.spy(ZoneHistory.OnLoadingScreenEnded).was.not_called()

        callbacks.LOADING_SCREEN_DISABLED("LOADING_SCREEN_DISABLED")
        assert.spy(ZoneHistory.OnLoadingScreenEnded).was.called(1)
        QuestLogCache.OnLoadingScreenEnabled = originalOnLoadingScreenEnabled
    end)

    describe("recipe tracking", function()
        local originalCurrencyDisplayUpdate

        before_each(function()
            originalCurrencyDisplayUpdate = QuestEventHandler.CurrencyDisplayUpdate
            Questie.db.profile.trackerEnabled = true
            TrackerRecipes.IsSupported = function() return true end
            TrackerRecipes.HasTrackedRecipes = function() return true end
            TrackerRecipes.OnItemInfoReceived = function(itemId) return itemId == 10 end
            callbacks = {}
            bucketEvents = {}
            QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()
        end)

        after_each(function()
            QuestEventHandler.CurrencyDisplayUpdate = originalCurrencyDisplayUpdate
        end)

        it("should update the tracker when a recipe is tracked or untracked", function()
            callbacks.TRACKED_RECIPE_UPDATE("TRACKED_RECIPE_UPDATE", 2538, true)

            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
        end)

        it("should update the tracker on bag changes while recipes are tracked", function()
            bucketEvents.BAG_UPDATE_DELAYED.callback()

            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
        end)

        it("should not update the tracker on bag changes without tracked recipes", function()
            TrackerRecipes.HasTrackedRecipes = function() return false end

            bucketEvents.BAG_UPDATE_DELAYED.callback()

            assert.spy(QuestieTracker.QueueUpdate).was.not_called()
        end)

        it("should update the tracker only for item data requested for recipes", function()
            callbacks.ITEM_DATA_LOAD_RESULT("ITEM_DATA_LOAD_RESULT", 11, true)
            assert.spy(QuestieTracker.QueueUpdate).was.not_called()

            callbacks.ITEM_DATA_LOAD_RESULT("ITEM_DATA_LOAD_RESULT", 10, true)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
        end)

        it("should not update the tracker when loading requested item data failed", function()
            callbacks.ITEM_DATA_LOAD_RESULT("ITEM_DATA_LOAD_RESULT", 10, false)

            assert.spy(QuestieTracker.QueueUpdate).was.not_called()
        end)

        it("should update the tracker on currency changes while a tracked recipe needs a currency", function()
            QuestEventHandler.CurrencyDisplayUpdate = spy.new(function() end)
            TrackerRecipes.HasCurrencyReagents = function() return true end

            callbacks.CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE")

            assert.spy(QuestEventHandler.CurrencyDisplayUpdate).was.called(1)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
        end)

        it("should not update the tracker on currency changes when no tracked recipe needs a currency", function()
            QuestEventHandler.CurrencyDisplayUpdate = spy.new(function() end)
            TrackerRecipes.HasCurrencyReagents = function() return false end

            callbacks.CURRENCY_DISPLAY_UPDATE("CURRENCY_DISPLAY_UPDATE")

            assert.spy(QuestEventHandler.CurrencyDisplayUpdate).was.called(1)
            assert.spy(QuestieTracker.QueueUpdate).was.not_called()
        end)

        it("should not register recipe events when recipe tracking is not supported", function()
            TrackerRecipes.IsSupported = function() return false end
            callbacks = {}
            bucketEvents = {}

            QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()

            assert.is_nil(callbacks.TRACKED_RECIPE_UPDATE)
            assert.is_nil(bucketEvents.BAG_UPDATE_DELAYED)
            assert.is_nil(callbacks.ITEM_DATA_LOAD_RESULT)
        end)
    end)

    it("redraws Questie's map icon tooltips on Shift while the cursor is over a map", function()
        local MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
        MapIconTooltip.Redraw = spy.new(function() end)
        local overMap = false
        QuestieLoader:ImportModule("QuestieCompat").MouseIsOver = function() return overMap end
        _G.WorldMapFrame = {IsShown = function() return true end}

        callbacks.MODIFIER_STATE_CHANGED("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
        assert.spy(MapIconTooltip.Redraw).was.not_called()

        overMap = true
        callbacks.MODIFIER_STATE_CHANGED("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
        assert.spy(MapIconTooltip.Redraw).was.called(1)
    end)

    it("registers skill chat directly without a bucket or message relay", function()
        assert.is_nil(bucketEvents.CHAT_MSG_SKILL)
        assert.is_function(callbacks.CHAT_MSG_SKILL)
        assert.spy(Questie.RegisterBucketMessage).was.not_called()
        assert.spy(Questie.SendMessage).was.not_called()
        assert.are.equal(0, #scheduledTimers)
    end)

    it("batches ordinary and opaque skill chat in one fixed two-second window without forwarding arguments", function()
        -- This ordinary marker cannot reproduce native secret semantics.
        local opaqueMessage = setmetatable({}, {
            __index = function() error("Skill chat must not be read") end,
            __tostring = function() error("Skill chat must not be formatted") end,
        })

        callbacks.CHAT_MSG_SKILL("CHAT_MSG_SKILL", "Your skill in Cooking has increased to 75.", "extra argument")
        callbacks.CHAT_MSG_SKILL("CHAT_MSG_SKILL", opaqueMessage, nil, opaqueMessage)

        assert.are.equal(1, #scheduledTimers)
        assert.are.equal(2, scheduledTimers[1].delay)
        assert.are.equal(0, scheduledTimers[1].argumentCount)
        assert.spy(Questie.SendMessage).was.not_called()
        assert.spy(QuestieProfessions.Update).was.not_called()
        assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()

        scheduledTimers[1].callback()

        assert.spy(QuestieProfessions.Update).was.called(1)
    end)

    it("rereads profession state without redrawing unchanged available quests", function()
        callbacks.CHAT_MSG_SKILL("CHAT_MSG_SKILL")
        scheduledTimers[1].callback()

        assert.spy(QuestieProfessions.Update).was.called_with(QuestieProfessions)
        assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()
    end)

    it("redraws available quests for changed skills and newly learned professions", function()
        callbacks.CHAT_MSG_SKILL("CHAT_MSG_SKILL")
        QuestieProfessions.Update = function() return true, false end
        scheduledTimers[1].callback()

        callbacks.CHAT_MSG_SKILL("CHAT_MSG_SKILL")
        assert.are.equal(2, #scheduledTimers)
        assert.are.equal(2, scheduledTimers[2].delay)
        QuestieProfessions.Update = function() return false, true end
        scheduledTimers[2].callback()

        assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(2)
    end)

    it("should register SUPER_TRACKING_CHANGED only when the client supports super tracking", function()
        local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        local originalIsSupported = QuestieCompat.IsSuperTrackingSupported
        local TrackerSuperTrack = QuestieLoader:ImportModule("TrackerSuperTrack")
        local originalOnSuperTrackingChanged = TrackerSuperTrack.OnSuperTrackingChanged
        TrackerSuperTrack.OnSuperTrackingChanged = function() end

        QuestieCompat.IsSuperTrackingSupported = function() return false end
        QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()
        local unsupportedCallback = callbacks.SUPER_TRACKING_CHANGED

        QuestieCompat.IsSuperTrackingSupported = function() return true end
        QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()
        QuestieCompat.IsSuperTrackingSupported = originalIsSupported
        local registeredCallback = TrackerSuperTrack.OnSuperTrackingChanged
        TrackerSuperTrack.OnSuperTrackingChanged = originalOnSuperTrackingChanged

        assert.is_nil(unsupportedCallback)
        assert.are.equal(registeredCallback, callbacks.SUPER_TRACKING_CHANGED)
    end)

    it("should refresh professions in a two-second bucket when skills are learned or unlearned", function()
        assert.are.equal(2, bucketEvents.SKILL_LINES_CHANGED.interval)
        bucketEvents.SKILL_LINES_CHANGED.callback()

        assert.spy(QuestieProfessions.Update).was.called_with(QuestieProfessions)
        assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()
    end)

    describe("vendors that depend on the player's level and pet", function()
        local QuestieMenu, queued, reportedErrors
        local originals

        before_each(function()
            QuestieMenu = QuestieLoader:ImportModule("QuestieMenu")
            local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
            local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
            local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
            originals = {
                RefreshPlayerVendors = QuestieMenu.RefreshPlayerVendors,
                RegisterEvents = PetFood.RegisterEvents,
                Queue = QuestieCombatQueue.Queue,
                SetPlayerLevel = QuestiePlayer.SetPlayerLevel,
                PlayerLevelUp = QuestieJourney.PlayerLevelUp,
                Update = QuestieTracker.Update,
                ResetLevelRequirementCache = AvailableQuests.ResetLevelRequirementCache,
                CallErrorHandler = _G.CallErrorHandler,
            }
            reportedErrors = {}
            _G.CallErrorHandler = function(message) table.insert(reportedErrors, message) end
            QuestieMenu.RefreshPlayerVendors = spy.new(function() end)
            PetFood.RegisterEvents = spy.new(function() end)
            QuestiePlayer.SetPlayerLevel = function() end
            QuestieJourney.PlayerLevelUp = function() end
            QuestieTracker.Update = function() end
            AvailableQuests.ResetLevelRequirementCache = function() end
            queued = {}
            QuestieCombatQueue.Queue = function(_, callback) table.insert(queued, callback) end
        end)

        after_each(function()
            _G.CallErrorHandler = originals.CallErrorHandler
            QuestieMenu.RefreshPlayerVendors = originals.RefreshPlayerVendors
            PetFood.RegisterEvents = originals.RegisterEvents
            QuestieLoader:ImportModule("QuestieCombatQueue").Queue = originals.Queue
            QuestieLoader:ImportModule("QuestiePlayer").SetPlayerLevel = originals.SetPlayerLevel
            QuestieLoader:ImportModule("QuestieJourney").PlayerLevelUp = originals.PlayerLevelUp
            QuestieTracker.Update = originals.Update
            AvailableQuests.ResetLevelRequirementCache = originals.ResetLevelRequirementCache
        end)

        local function _LeaveCombat()
            for _, callback in ipairs(queued) do callback() end
            queued = {}
        end

        it("should refresh when the pet was updated", function()
            PetFood.IsNeeded = function() return true end
            PetFood.RegisterEvents = function(onUpdated) onUpdated() end

            QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()

            assert.spy(QuestieMenu.RefreshPlayerVendors).was.called(1)
        end)

        it("should leave the pet alone when nobody needs pet food", function()
            QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()

            assert.spy(PetFood.RegisterEvents).was.not_called()
        end)

        it("should still listen for quests when the client does not know a pet event, and report that", function()
            PetFood.IsNeeded = function() return true end
            PetFood.RegisterEvents = function() error("Attempt to register unknown event") end
            callbacks = {}

            QuestieLoader:ImportModule("EventHandler"):RegisterLateEvents()

            assert.is_function(callbacks.QUEST_ACCEPTED)
            assert.is_function(callbacks.QUEST_TURNED_IN)
            assert.are_equal(1, #reportedErrors)
            assert.is_truthy(reportedErrors[1]:find("unknown event", 1, true))
        end)

        it("should refresh after combat when the player levels up", function()
            callbacks.PLAYER_LEVEL_UP("PLAYER_LEVEL_UP", 11)
            assert.spy(QuestieMenu.RefreshPlayerVendors).was.not_called()
            _LeaveCombat()

            assert.spy(QuestieMenu.RefreshPlayerVendors).was.called(1)
        end)
    end)

    describe("combat", function()
        local isJourneyShown, savedTracker, savedTimer
        local chainDiagram, savedHideChainDiagram

        before_each(function()
            isJourneyShown = true
            local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
            JourneyWindow.IsShown = function() return isJourneyShown end
            JourneyWindow.Hide = function() isJourneyShown = false end
            JourneyWindow.ShowAgain = function() isJourneyShown = true end
            chainDiagram = QuestieLoader:ImportModule("JourneyChainDiagram")
            savedHideChainDiagram = chainDiagram.Hide
            chainDiagram.Hide = spy.new(function() end)
            savedTracker = {HandleCombatStarted = QuestieTracker.HandleCombatStarted, HandleCombatEnded = QuestieTracker.HandleCombatEnded}
            QuestieTracker.HandleCombatStarted, QuestieTracker.HandleCombatEnded = function() end, function() end
            savedTimer = _G.C_Timer
            _G.C_Timer = {After = function() end}
        end)

        after_each(function()
            QuestieTracker.HandleCombatStarted, QuestieTracker.HandleCombatEnded = savedTracker.HandleCombatStarted, savedTracker.HandleCombatEnded
            chainDiagram.Hide = savedHideChainDiagram
            _G.C_Timer = savedTimer
        end)

        it("hides the Journey until it is over", function()
            callbacks.PLAYER_REGEN_DISABLED()
            assert.is_false(isJourneyShown)

            callbacks.PLAYER_REGEN_ENABLED()
            assert.is_true(isJourneyShown)
        end)

        it("leaves a Journey alone that was closed", function()
            isJourneyShown = false

            callbacks.PLAYER_REGEN_DISABLED()
            callbacks.PLAYER_REGEN_ENABLED()

            assert.is_false(isJourneyShown)
        end)

        it("closes a tracker diagram when combat starts with Journey closed", function()
            isJourneyShown = false

            callbacks.PLAYER_REGEN_DISABLED()
            assert.spy(chainDiagram.Hide).was.called(1)
        end)

        it("doesn't open the Journey after a later fight, once it was closed", function()
            callbacks.PLAYER_REGEN_DISABLED()
            callbacks.PLAYER_REGEN_ENABLED()
            isJourneyShown = false

            callbacks.PLAYER_REGEN_DISABLED()
            callbacks.PLAYER_REGEN_ENABLED()

            assert.is_false(isJourneyShown)
        end)
    end)

    describe("loading screens", function()
        local savedGetCVar

        before_each(function()
            savedGetCVar = _G.GetCVar
            _G.GetCVar = function() return "1" end

            QuestieLoader:ImportModule("EventHandler"):RegisterEarlyEvents()
        end)

        after_each(function()
            _G.GetCVar = savedGetCVar
        end)

        -- Quest-log checks skip unchanged quests, but leaving an instance must still restart the proximity sort.
        it("lays out the tracker before MoP too", function()
            callbacks.PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", false, false)

            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
        end)
    end)

    describe("chat messages", function()
        local savedSystemGlobals
        local savedSystemCallbacks
        local MinimapIcon
        local QuestieReputation
        local QuestieInit
        local secretMessage

        before_each(function()
            savedSystemGlobals = {
                C_Reputation = _G.C_Reputation,
                GetLocale = _G.GetLocale,
                QuestieConfig = _G.QuestieConfig,
                FACTION_STANDING_CHANGED = _G.FACTION_STANDING_CHANGED,
                issecretvalue = _G.issecretvalue,
            }
            _G.GetLocale = function() return "enUS" end
            _G.QuestieConfig = {}
            _G.FACTION_STANDING_CHANGED = "You are now %s with %s."
            -- This marker tests dispatch only; native secret semantics require a client probe.
            secretMessage = {}
            _G.issecretvalue = function(value) return value == secretMessage end

            MinimapIcon = QuestieLoader:ImportModule("MinimapIcon")
            QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
            QuestieInit = QuestieLoader:ImportModule("QuestieInit")
            savedSystemCallbacks = {
                UpdateText = MinimapIcon.UpdateText,
                UpdateReputation = QuestieReputation.Update,
                Init = QuestieInit.Init,
            }
            MinimapIcon.UpdateText = spy.new(function() end)
            QuestieReputation.Update = spy.new(function() return false, false end)
            QuestieInit.Init = function() end
            savedSystemCallbacks.ReputationChange = QuestEventHandler.ReputationChange
            QuestEventHandler.ReputationChange = spy.new(function() end)

            QuestieLoader:ImportModule("EventHandler"):RegisterEarlyEvents()
            callbacks.PLAYER_LOGIN("PLAYER_LOGIN")
        end)

        after_each(function()
            QuestEventHandler.ReputationChange = savedSystemCallbacks.ReputationChange
            _G.C_Reputation = savedSystemGlobals.C_Reputation
            _G.GetLocale = savedSystemGlobals.GetLocale
            _G.QuestieConfig = savedSystemGlobals.QuestieConfig
            _G.FACTION_STANDING_CHANGED = savedSystemGlobals.FACTION_STANDING_CHANGED
            _G.issecretvalue = savedSystemGlobals.issecretvalue
            MinimapIcon.UpdateText = savedSystemCallbacks.UpdateText
            QuestieReputation.Update = savedSystemCallbacks.UpdateReputation
            QuestieInit.Init = savedSystemCallbacks.Init
        end)

        it("unblocks More Marks of Kil'jaeden when the listed Aldor go from zero to 250 within Neutral", function()
            Expansions.Current = Expansions.Cata
            local aldor = {factionID = 932, name = "The Aldor", description = "", reaction = 4, currentStanding = 0}
            _G.C_Reputation = {
                GetNumFactions = function() return 1 end,
                GetFactionDataByIndex = function() return aldor end,
            }
            LoadQuestieDBMock()
            dofile("Database/QuestieDB.lua")
            dofile("Modules/Quest/QuestieQuest.lua")
            dofile("Modules/QuestieReputation.lua")
            ---@type QuestieDB
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieReputation:Update(true)
            QuestieDB.autoBlacklist[10326] = "rep" -- Requires one point with the Aldor.

            aldor.currentStanding = 250
            bucketEvents.CHAT_MSG_COMBAT_FACTION_CHANGE.callback()

            assert.is_nil(QuestieDB.autoBlacklist[10326])
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
        end)

        it("preserves accepted and completed quest messages", function()
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Quest accepted: Test quest")
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Quest completed: Test quest")

            assert.spy(MinimapIcon.UpdateText).was.called_with(MinimapIcon, "Quest accepted: Test quest")
            assert.spy(MinimapIcon.UpdateText).was.called_with(MinimapIcon, "Quest completed: Test quest")
            assert.spy(QuestieReputation.Update).was.not_called()
        end)

        it("retains ordinary handling on clients without the secret-value API", function()
            _G.issecretvalue = nil

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Quest accepted: Test quest")
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Friendly with Stormwind.")

            assert.spy(MinimapIcon.UpdateText).was.called_with(MinimapIcon, "Quest accepted: Test quest")
            assert.spy(QuestieReputation.Update).was.called_with(QuestieReputation, false)
        end)

        it("refreshes quests and queues the tracker for a standing change", function()
            QuestieReputation.Update = spy.new(function() return true, false end)

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Friendly with Stormwind.")

            assert.spy(QuestieReputation.Update).was.called_with(QuestieReputation, false)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
            assert.spy(MinimapIcon.UpdateText).was.not_called()
        end)

        it("refreshes quests and the tracker for a newly discovered faction", function()
            QuestieReputation.Update = spy.new(function() return false, true end)

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Neutral with Stormwind.")

            assert.spy(QuestieReputation.Update).was.called_with(QuestieReputation, false)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
        end)

        it("avoids redraws when a readable reputation message reports no state change", function()
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Friendly with Stormwind.")

            assert.spy(QuestieReputation.Update).was.called_with(QuestieReputation, false)
            assert.spy(QuestieTracker.QueueUpdate).was.not_called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()
        end)

        it("ignores unrelated readable system messages", function()
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Player has come online.")

            assert.spy(MinimapIcon.UpdateText).was.not_called()
            assert.spy(QuestieReputation.Update).was.not_called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()
        end)

        it("does not parse secret text or forward it to the icon, and handles later readable messages", function()
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", secretMessage)

            assert.spy(QuestieReputation.Update).was.called_with(QuestieReputation, false)
            assert.spy(MinimapIcon.UpdateText).was.not_called()
            assert.spy(QuestieTracker.QueueUpdate).was.not_called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Quest accepted: Test quest")

            assert.spy(MinimapIcon.UpdateText).was.called_with(MinimapIcon, "Quest accepted: Test quest")
        end)

        it("preserves standing changes when system text is secret", function()
            QuestieReputation.Update = spy.new(function() return true, false end)

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", secretMessage)

            assert.spy(QuestieReputation.Update).was.called_with(QuestieReputation, false)
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
            assert.spy(MinimapIcon.UpdateText).was.not_called()
        end)

        it("should mark the quest log for a scan on a standing change", function()
            QuestieReputation.Update = spy.new(function() return true, false end)

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Friendly with Stormwind.")

            assert.spy(QuestEventHandler.ReputationChange).was.called(1)
        end)

        it("should mark the quest log for a scan on a standing change when system text is secret", function()
            QuestieReputation.Update = spy.new(function() return true, false end)

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", secretMessage)

            assert.spy(QuestEventHandler.ReputationChange).was.called(1)
        end)

        it("should not mark the quest log for a scan for a new faction or no change", function()
            QuestieReputation.Update = spy.new(function() return false, true end)
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Neutral with Stormwind.")

            QuestieReputation.Update = spy.new(function() return false, false end)
            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "You are now Friendly with Stormwind.")

            assert.spy(QuestEventHandler.ReputationChange).was.not_called()
        end)

        it("preserves newly discovered factions when system text is secret", function()
            QuestieReputation.Update = spy.new(function() return false, true end)

            callbacks.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", secretMessage)

            assert.spy(QuestieTracker.QueueUpdate).was.called(1)
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called(1)
        end)
    end)
end)
