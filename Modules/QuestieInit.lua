---@class QuestieInit
local QuestieInit = QuestieLoader:CreateModule("QuestieInit")
local _QuestieInit = QuestieInit.private

---@type ThreadLib
local ThreadLib = QuestieLoader:ImportModule("ThreadLib")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")

---@type QuestEventHandler
local QuestEventHandler = QuestieLoader:ImportModule("QuestEventHandler")
---@type QuestieAPI
local QuestieAPI = QuestieLoader:ImportModule("QuestieAPI")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type Migration
local Migration = QuestieLoader:ImportModule("Migration")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieMenu
local QuestieMenu = QuestieLoader:ImportModule("QuestieMenu")
---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type IsleOfQuelDanas
local IsleOfQuelDanas = QuestieLoader:ImportModule("IsleOfQuelDanas")
---@type EventHandler
local EventHandler = QuestieLoader:ImportModule("EventHandler")
---@type QuestieJourney
local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
---@type HBDHooks
local HBDHooks = QuestieLoader:ImportModule("HBDHooks")
---@type GamepadMapHover
local GamepadMapHover = QuestieLoader:ImportModule("GamepadMapHover")
---@type GamepadTracker
local GamepadTracker = QuestieLoader:ImportModule("GamepadTracker")
---@type GamepadTrackerLayout
local GamepadTrackerLayout = QuestieLoader:ImportModule("GamepadTrackerLayout")
---@type QuestFocusButton
local QuestFocusButton = QuestieLoader:ImportModule("QuestFocusButton")
---@type QuestFocus
local QuestFocus = QuestieLoader:ImportModule("QuestFocus")
---@type TaintWatch
local TaintWatch = QuestieLoader:ImportModule("TaintWatch")
---@type ChatFilter
local ChatFilter = QuestieLoader:ImportModule("ChatFilter")
---@type QuestieShutUp
local QuestieShutUp = QuestieLoader:ImportModule("QuestieShutUp")
---@type Hooks
local Hooks = QuestieLoader:ImportModule("Hooks")
---@type QuestieValidateGameCache
local QuestieValidateGameCache = QuestieLoader:ImportModule("QuestieValidateGameCache")
---@type MinimapIcon
local MinimapIcon = QuestieLoader:ImportModule("MinimapIcon")
---@type DailyQuestComms
local DailyQuestComms = QuestieLoader:ImportModule("DailyQuestComms")
---@type CommsVisibility
local CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
---@type QuestieComms
local QuestieComms = QuestieLoader:ImportModule("QuestieComms");
---@type QuestieOptionsEngine
local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
---@type QuestieCoords
local QuestieCoords = QuestieLoader:ImportModule("QuestieCoords");
---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips");
---@type SecretUnitTooltip
local SecretUnitTooltip = QuestieLoader:ImportModule("SecretUnitTooltip")
---@type QuestieLink
local QuestieLink = QuestieLoader:ImportModule("QuestieLink");
---@type QuestieDBMIntegration
local QuestieDBMIntegration = QuestieLoader:ImportModule("QuestieDBMIntegration");
---@type TrackerQuestTimers
local TrackerQuestTimers = QuestieLoader:ImportModule("TrackerQuestTimers")
---@type ChallengeModeTimer
local ChallengeModeTimer = QuestieLoader:ImportModule("ChallengeModeTimer")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type QuestieSlash
local QuestieSlash = QuestieLoader:ImportModule("QuestieSlash")
---@type QuestXP
local QuestXP = QuestieLoader:ImportModule("QuestXP")
---@type Tutorial
local Tutorial = QuestieLoader:ImportModule("Tutorial")
---@type Phasing
local Phasing = QuestieLoader:ImportModule("Phasing")
---@type JourneyHints
local JourneyHints = QuestieLoader:ImportModule("JourneyHints")
---@type WorldMapButton
local WorldMapButton = QuestieLoader:ImportModule("WorldMapButton")
---@type AvailableQuests
local AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
---@type DailyQuests
local DailyQuests = QuestieLoader:ImportModule("DailyQuests")
---@type SeasonOfDiscovery
local SeasonOfDiscovery = QuestieLoader:ImportModule("SeasonOfDiscovery")
---@type WatchFrameHook
local WatchFrameHook = QuestieLoader:ImportModule("WatchFrameHook")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type ContentPhases
local ContentPhases = QuestieLoader:ImportModule("ContentPhases")
---@type DropDB
local DropDB = QuestieLoader:ImportModule("DropDB")
---@type QuestieAnnounce
local QuestieAnnounce = QuestieLoader:ImportModule("QuestieAnnounce")
---@type CommsEncoding
local CommsEncoding = QuestieLoader:ImportModule("CommsEncoding")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type VersionCheckDB
local VersionCheckDB = QuestieLoader:ImportModule("VersionCheckDB")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type Townsfolk
local Townsfolk = QuestieLoader:ImportModule("Townsfolk")
---@type QuestieEvent
local QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")

---@type QuestieStatus
local QuestieStatus = QuestieLoader:ImportModule("QuestieStatus")
---@type SourceModeStatus
local SourceModeStatus = QuestieLoader:ImportModule("SourceModeStatus")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")

local coYield = coroutine.yield
local startupFailed = false
local addonLoadedTicker, loginTicker

---Latch the first failure and stop both startup jobs, including one suspended inside a yielding dependency.
local function _StopStartup(id, report, action)
    if startupFailed then return end
    startupFailed = true
    Questie.started = false
    if Questie.API then Questie.API.isReady = false end
    if addonLoadedTicker then addonLoadedTicker:Cancel() end
    if loginTicker then loginTicker:Cancel() end
    -- Lua errors can be nil or mutable objects; capture text before tooltip formatting.
    QuestieStatus.Set(id, {
        severity = QuestieStatus.Severity.Error,
        message = "Questie could not start: %s",
        args = {tostring(report)},
        action = action or "Update Questie and QuestieDB, then reload the UI.",
    })
end

---Support checks return diagnostics instead of throwing; retain their once-only chat report.
---@param valid boolean|nil @Only explicit false means validation failed.
---@param report string?
---@return boolean stopped
local function _StopOnSupportFailure(valid, report)
    if valid == false then
        if not startupFailed then
            _StopStartup("startup.support-validation", report)
            Questie.Error(report)
        end
        return true
    end
    return startupFailed
end

-- ********************************************************************************
-- Start of QuestieInit.Stages ******************************************************

-- stage worker functions. Most are coroutines.
QuestieInit.Stages = {}

---@async
QuestieInit.Stages[1] = function() -- run as a coroutine
    if startupFailed then return false end
    Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieInit:Stage1] Starting the real init.")

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] UI Locale initializing.")
    -- This needs to happen after ADDON_LOADED.
    l10n.InitializeUILocale()

    -- This gates login work, not the provider bindings already made during TOC file loading.
    local contractSupported, contractError = VersionCheckDB.Check()
    if not contractSupported then
        _StopStartup("startup.provider-contract", contractError)
        error(contractError, 0)
    end

    if type(LibQuestieDB.l10n) ~= "table" or type(LibQuestieDB.l10n.SetCorrection) ~= "function" then
        local report = "Questie requires QuestieDB localization corrections. Update QuestieDB."
        _StopStartup("startup.provider-localization", report)
        error(report, 0)
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] Entity data preloading.")
    -- After the provider gates, before the steps below: locale overrides and Policy Correction
    -- writes read entity IDs, which would otherwise load several types in one Source mode resume.
    QuestieDB.PreloadEntityData()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] Entity locale forwarding.")
    -- Entity localization is provider-owned; the effective UI locale is forwarded outside l10n.
    local effectiveLocale = l10n:GetUILocale()
    LibQuestieDB.l10n.SetLocale(effectiveLocale)
    l10n.PublishLocaleOverrideEntityNames()
    coYield()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] Questie policy initializing.")
    -- Blacklists plus the static Policy Correction slots (gathering nodes, Content Phase).
    QuestieCorrections.Initialize()
    coYield()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] QuestieDB initializing.")
    -- Binds the ID maps and resets the caches against the applied composed view; queries and
    -- Objective Order were bound when QuestieDB.lua loaded.
    if _StopOnSupportFailure(QuestieDB.Initialize()) then return false end
    coYield()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] Townsfolk building.")
    -- Rebuilt from composed reads on every login until the provider exposes a stable data revision.
    Townsfolk.Initialize()
    Townsfolk:BuildCharacterTownsfolk()
    coYield()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] QuestieEvent initializing.")
    -- After QuestieDB, so the calendar callback's Darkmoon apply refreshes bound pointers and caches.
    QuestieEvent.Initialize()
    coYield()
end

---@async
---@return false|nil stopped
QuestieInit.Stages[2] = function()
    if startupFailed then return false end
    Questie.Debug(Questie.DEBUG_INFO, "[QuestieInit:Stage2] Stage 2 start.")

    local objectDB = LibQuestieDB.Object
    if type(objectDB) ~= "table" or type(objectDB.BuildNameIndexAsync) ~= "function" then
        local report = "Questie requires QuestieDB asynchronous Object name indexing. Update QuestieDB."
        _StopStartup("startup.provider-object-index", report)
        error(report, 0)
    end

    -- Object tooltips use database-wide name uniqueness for zone filtering even when Object IDs
    -- are hidden. Warm the provider index after locale and policy setup, not on the first hover.
    -- Require yielding builds to avoid the reported script timeout; smaller Hardcore batches
    -- keep each resume short. The provider returns only when the complete index is ready.
    objectDB.BuildNameIndexAsync(Questie.IsHardcore and 250 or 1000)

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage2] QuestiePlayer initializing.")
    QuestiePlayer:Initialize()
    coYield()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage2] QuestieJourney initializing.")
    QuestieJourney:Initialize()

    local keepWaiting = true
    -- We had users reporting that a quest did not reach a valid state in the game cache.
    -- In this case we still need to continue the initialization process, even though a specific quest might be bugged
    C_Timer.After(3, function()
        if keepWaiting then
            Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieInit:Stage2] Timeout waiting for Game Cache validation. Continuing.")
            keepWaiting = false
        end
    end)

    -- Continue to the next Init Stage once Game Cache's Questlog is good
    while (not QuestieValidateGameCache.IsCacheGood()) and keepWaiting do
        coYield()
    end
    keepWaiting = false
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage2] Game cache good.")
end

QuestieInit.Stages[3] = function() -- run as a coroutine
    if startupFailed then return false end
    Questie.Debug(Questie.DEBUG_INFO, "[QuestieInit:Stage3] Stage 3 start.")

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieTooltips initializing.")
    QuestieTooltips:Initialize()
    SecretUnitTooltip.Initialize()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieLink initializing.")
    QuestieLink.Initialize()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] DropDB initializing.")
    if _StopOnSupportFailure(DropDB:Initialize()) then return false end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] Timers initializing.")
    TrackerQuestTimers:Initialize()
    if Expansions.Current >= Expansions.MoP then
        ChallengeModeTimer.Initialize()
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieMap initializing.")
    QuestieMap:InitializeQueue()

    -- Enable before quest initialization draws the first objective icons.
    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieDBM initializing.")
    if Questie.db.profile.dbmHUDEnable then
        QuestieDBMIntegration:EnableHUD()
    end

    coYield()
    QuestieQuest:Initialize()
    coYield()

    -- Fill the QuestLogCache for first time
    local cacheMiss, _, questIdsChecked = QuestLogCache.CheckForChanges(nil)

    if cacheMiss then
        Questie.Debug(Questie.DEBUG_CRITICAL, "QuestieInit: Game Cache did not fill in time, waiting for valid cache.")
        questIdsChecked = QuestieInit.WaitForValidGameCache()
    end

    QuestEventHandler.InitQuestLogStates(questIdsChecked)
    coYield()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] Hydrating quest log for the first time.")
    QuestieQuest:GetAllQuestIds()
    coYield()

    QuestieCombatQueue.Initialize()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieTracker initializing.")
    QuestFocusButton.Initialize(QuestFocus.IsFocused, QuestFocus.ToggleFocus)
    local controllerUI = Questie.IsForever and InputUtil.IsGamepadUIEnabled()
    QuestieTracker.Initialize(controllerUI and GamepadTrackerLayout.Format or nil)
    if Questie.IsForever and QuestieTracker.started then
        GamepadTracker.Initialize()
    end
    Hooks:HookQuestLogTitle()
    coYield()

    QuestEventHandler:Initialize()
    coYield()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieComms initializing.")
    CommsEncoding.Init()
    CommsVisibility:Initialize()
    DailyQuestComms.Initialize()
    if (Expansions.Current ~= Expansions.Era) then
        -- There are no random daily quests on Era, HC or SoD so we skip this
        DailyQuestComms.RequestUnavailableDailyQuests(true)
    end
    QuestieComms:Initialize()
    coYield()

    WorldMapButton.Initialize()
    Townsfolk.PostBoot()
    coYield()

    QuestieAnnounce:InitializeLogoFilter()
    ChatFilter:RegisterEvents()

    local dateToday = date("%y-%m-%d")

    if (not Questie.IsSoD) and Questie.db.profile.showAQWarEffortQuests and ((not Questie.db.profile.aqWarningPrintDate) or (Questie.db.profile.aqWarningPrintDate < dateToday)) then
        Questie.db.profile.aqWarningPrintDate = dateToday
        C_Timer.After(2, function()
            print("|cffff0000-----------------------------|r")
            Questie:Print("|cffff0000" ..
                l10n("The AQ War Effort quests are shown for you. If your server is done you can hide those quests in the Icons settings of Questie!") .. "|r");
            print("|cffff0000-----------------------------|r")
        end)
    end

    if Questie.IsTBC and ContentPhases.activePhases.TBC == 5 and (not Questie.db.profile.isIsleOfQuelDanasPhaseReminderDisabled) then
        C_Timer.After(2, function()
            Questie:Print(l10n("Current active phase of Isle of Quel'Danas is '%s'. Check the General settings to change the phase or disable this message.",
                IsleOfQuelDanas.localizedPhaseNames[Questie.db.global.isleOfQuelDanasPhase]))
        end)
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] QuestieMenu initializing.")
    coYield()
    QuestieMenu:OnLogin()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] DailyQuests initializing.")
    coYield()
    DailyQuests.Initialize()

    coYield()
    if Questie.db.profile.debugEnabled then
        QuestieLoader:PopulateGlobals()
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage1] Tutorial initializing.")
    Tutorial.Initialize()
    coYield()

    if startupFailed then return false end
    Questie.started = true
    JourneyHints.Update()

    -- We only update this if Questie fully loads to make sure we don't update it on crashes/fast reloads
    QuestieLib.UpdateLastKnownDailyReset()

    -- register events that rely on questie being initialized
    EventHandler:RegisterLateEvents()

    Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieInit:Stage3] Drawing available quests.")
    -- Last, because it runs for a while and must not block the rest of the init.
    AvailableQuests.CalculateAndDrawAll()

    -- Let other addons know that Questie is ready
    if startupFailed then return false end
    Questie.API.isReady = true
    QuestieAPI.PropagateOnReady()

    Questie.Debug(Questie.DEBUG_CRITICAL, "[QuestieInit:Stage3] Questie init done.")
end

-- End of QuestieInit.Stages ******************************************************
-- ********************************************************************************


---@async
---@return false|nil stopped
function _QuestieInit.StartStageCoroutine()
    for i = 1, #QuestieInit.Stages do
        if startupFailed or QuestieInit.Stages[i]() == false then return false end
        Questie.Debug(Questie.DEBUG_INFO, "[QuestieInit:StartStageCoroutine] Stage " .. i .. " done.")
        coYield()
    end
end

-- The UI elements might not be loaded at this point, so we must only initialize modules that do not rely on the UI
---@return false|nil stopped
function QuestieInit.OnAddonLoaded()
    if startupFailed then return false end

    local sourceMode = SourceModeStatus.Update()

    -- Keep the provider banner unless Questie's replacement UI has registered successfully.
    local statusUIReady = MinimapIcon:Init() == true
    local modeIndicator = LibQuestieDB and LibQuestieDB.ModeIndicator
    if sourceMode and statusUIReady and modeIndicator and type(modeIndicator.Hide) == "function" then
        modeIndicator.Hide()
    end

    Questie.SetIcons()

    Migration:Migrate()

    if _StopOnSupportFailure(ZoneDB.Initialize()) then return false end
    AvailableQuests.Initialize()
    QuestieProfessions:Init()
    if _StopOnSupportFailure(QuestXP.Init()) then return false end

    -- This block still runs on a later frame. Submit it only after synchronous support checks pass.
    addonLoadedTicker = ThreadLib.Thread(function()
        if startupFailed then return end
        HBDHooks:Init()
        if Questie.IsForever then
            GamepadMapHover.Initialize(QuestFocus.IsFocused, QuestFocus.ToggleFocus, QuestieTracker)
            TaintWatch.Initialize()
        end
        QuestieShutUp:ToggleFilters(Questie.db.profile.questieShutUp)
        QuestieCoords:Initialize()
        QuestieSlash.RegisterSlashCommands()

        IsleOfQuelDanas.Initialize() -- This has to happen before option init
        QuestieOptionsEngine:Initialize()
    end, 0, "Error during AddonLoaded initialization!", nil, function(err)
        _StopStartup("startup.addon-loaded", err, "Reload the UI. If the problem persists, report this error.")
    end)

    Phasing.Initialize()

    if Questie.IsSoD then
        SeasonOfDiscovery.Initialize()
    end
end

-- called by the PLAYER_LOGIN event handler
---@return false|nil stopped
function QuestieInit:Init()
    if startupFailed then return false end
    loginTicker = ThreadLib.Thread(_QuestieInit.StartStageCoroutine, 0, l10n("Error during initialization!"), nil, function(err)
        _StopStartup("startup.login", err, "Reload the UI. If the problem persists, report this error.")
    end)

    if Questie.db.profile.trackerEnabled then
        -- This needs to be called ASAP otherwise tracked Achievements in the Blizzard WatchFrame shows upon login
        WatchFrameHook.Hide()

        if Expansions.Current < Expansions.Wotlk and ScrollFrame_OnScrollRangeChanged then
            -- Need to hook this ASAP otherwise the scroll bars show up
            hooksecurefunc("ScrollFrame_OnScrollRangeChanged", function()
                if TrackedQuestsScrollFrame then
                    TrackedQuestsScrollFrame.ScrollBar:Hide()
                end
            end)
        end
    end
end

--- We really want to wait for the cache to be filled before we continue.
--- Other addons (e.g. ATT) can interfere with the cache and we need to make sure it's correct.
---@return table<number>
function QuestieInit.WaitForValidGameCache()
    local doWait = true
    local retries = 0
    local questIdsChecked

    local timer
    timer = C_Timer.NewTicker(1, function()
        local cacheMiss, _, newQuestIdsChecked = QuestLogCache.CheckForChanges(nil)
        if (not cacheMiss) or retries >= 3 then
            if retries == 3 then
                Questie.Debug(Questie.DEBUG_CRITICAL, "QuestieInit: Game Cache did not become valid in 3 seconds, continuing with initialization.")
            end
            doWait = false
            timer:Cancel()
        end
        questIdsChecked = newQuestIdsChecked
        retries = retries + 1
    end)

    while doWait do
        coYield()
    end

    return questIdsChecked
end
