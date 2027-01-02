---@class Migration
local Migration = QuestieLoader:CreateModule("Migration")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")

-- add functions to this table to migrate users who have not yet run said function.
-- make sure to always add to the end of the table as it runs first to last
local migrationFunctions = {
    [1] = function()
        -- this is the big Questie v9.0 settings refactor, implementing profiles
        if Questie.db.char then -- if you actually have previous settings, then on first startup we should notify you of this
            Questie:Print("[Migration] Migrated Questie for v9.0. This will reset all Questie settings to default. Journey history has been preserved.")
        end
        -- theres no need to delete old settings, since we read/write to different addresses now;
        -- old settings can linger unused unless you roll back versions, no harm no foul
    end,
    [2] = function()
        -- Blizzard removed some sounds from Era/SoD, which are present in TBC
        local objectiveSound = Questie.db.profile.objectiveCompleteSoundChoiceName
        if Expansions.Current < Expansions.Tbc and
            objectiveSound == "Explosion" or
            objectiveSound == "Shing!" or
            objectiveSound == "Wham!" or
            objectiveSound == "Simon Chime" or
            objectiveSound == "War Drums" or
            objectiveSound == "Humm" or
            objectiveSound == "Short Circuit"
        then
            Questie.db.profile.objectiveCompleteSoundChoiceName = "ObjectiveDefault"
        end

        local progressSound = Questie.db.profile.objectiveProgressSoundChoiceName
        if Expansions.Current < Expansions.Tbc and
            progressSound == "Explosion" or
            progressSound == "Shing!" or
            progressSound == "Wham!" or
            progressSound == "Simon Chime" or
            progressSound == "War Drums" or
            progressSound == "Humm" or
            progressSound == "Short Circuit"
        then
            Questie.db.profile.objectiveProgressSoundChoiceName = "ObjectiveProgress"
        end
    end,
    [3] = function()
        if Questie.IsSoD then
            if Questie.db.profile.showSoDRunes then
                Questie.db.profile.showRunesOfPhase = {
                    phase1 = true,
                    phase2 = false,
                    phase3 = false,
                    phase4 = false,
                }
            else
                Questie.db.profile.showRunesOfPhase = {
                    phase1 = false,
                    phase2 = false,
                    phase3 = false,
                    phase4 = false,
                }
            end
        end
    end,
    [4] = function()
        Questie.db.profile.tutorialShowRunesDone = false
    end,
    [5] = function()
        Questie.db.profile.enableTooltipsNextInChain = true
    end,
    [6] = function()
        Questie.db.profile.tutorialShowRunesDone = false
    end,
    [7] = function()
        Questie.db.profile.tutorialShowRunesDone = false
    end,
    [8] = function()
        if Questie.IsSoD then
            Questie.db.profile.showAQWarEffortQuests = true
        end
    end,
    [9] = function()
        Questie.db.profile.autoAccept = {
            enabled = Questie.db.profile.autoaccept,
            trivial = Questie.db.profile.acceptTrivial,
            repeatable = true,
        }
        Questie.db.profile.autoaccept = nil
        Questie.db.profile.acceptTrivial = nil
    end,
    [10] = function()
        -- The previous release had the default value set to "true", which was incorrect.
        Questie.db.profile.autoAccept.enabled = false
    end,
    [11] = function()
        Questie.db.profile.autoAccept.pvp = true
    end,
    [12] = function()
        Questie.db.profile.autoAccept.rejectSharedInBattleground = false
    end,
    [13] = function()
        Questie.db.profile.questAnnounceIncompleteBreadcrumb = true
    end,
    [14] = function()
        Questie.db.profile.hideTrackerInPetBattles = true
    end,
    [15] = function()
        Questie.db.profile.globalTownsfolkScale = 0.6
        Questie.db.profile.globalMiniMapTownsfolkScale = 0.7
    end,
    [16] = function()
        if (not Questie.db.global.isleOfQuelDanasPhase) then
            if Expansions.Current > Expansions.Tbc then
                Questie.db.global.isleOfQuelDanasPhase = 9 -- Max phase for everything that comes after TBC
            elseif Expansions.Current == Expansions.Tbc then
                Questie.db.global.isleOfQuelDanasPhase = 1
            end
        end
    end,
    [17] = function()
        Questie.db.global.unavailableQuestsDeterminedByTalking = {}
        ---@type table<string, number>
        Questie.db.global.lastKnownDailyReset = {}
    end,
    [18] = function()
        Questie.db.profile.trackerDisableHoverFade = false
    end,
    [19] = function()
        -- Only migrate if the user has a previous migration
        local previousVersion = Questie.db.profile.migrationVersion or 0
        if previousVersion == 0 then
            return
        end

        -- Preserve previous dungeon hide preference for new flag
        local previousHideInDungeons = Questie.db.profile.hideTrackerInDungeons

        Questie.db.profile.minimizeTrackerInCombat = false
        Questie.db.profile.minimizeTrackerInDungeons = previousHideInDungeons
        Questie.db.profile.hideTrackerInCombat = false
        Questie.db.profile.hideTrackerInDungeons = false
    end,
    [20] = function()
        Questie.db.profile.alwaysGlowMinimap = true
    end,
    [21] = function()
        if Questie.IsTBC then
            Questie.db.profile.showAQWarEffortQuests = false
        end
    end,
    [22] = function()
        local alpha = Questie.db.profile.trackerBackdropAlpha or 1
        Questie.db.profile.trackerBackdropColor = {r = 0, g = 0, b = 0, a = alpha}
        Questie.db.profile.trackerBackdropAlpha = nil
    end,
    [23] = function()
        Questie.db.profile.enableTooltipDroprates = true
    end,
    [24] = function()
        Questie.db.profile.trackerWidthRatio = 0.20
    end,
    [25] = function()
        local playerClass = UnitClassBase("player")
        if playerClass == "ROGUE" and Questie.db.profile.townsfolkConfig["Reagents"] then
            Questie.db.profile.townsfolkConfig["Reagents"] = false
            Questie.db.profile.townsfolkConfig["Poisons"] = true
        else
            Questie.db.profile.townsfolkConfig["Poisons"] = false
        end
    end,
    [26] = function()
        Questie.db.profile.clusterLevelHotzone = nil
        Questie.db.profile.objectiveFilterDistance = 2
    end,
    [27] = function()
        if Questie.db.profile.trackerFontOutline == "None" then
            Questie.db.profile.trackerFontOutline = ""
        end
    end,
    [28] = function()
        Questie.db.profile.trimObjectiveText = true
    end,
    [29] = function()
        Questie.db.profile.showQuestXpAtMaxLevel = false
    end,
    [30] = function()
        Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
    end,
    [31] = function()
        Questie.db.profile.showPartyQuestObjectives = true
    end,
    [32] = function()
        Questie.db.profile.skipValidation = nil
    end,
    [33] = function()
        -- trackerFontOutline was previously stored as a localized string (e.g. "None", "无")
        -- because the dropdown used the localized WoW global NONE as a key.
        local outline = Questie.db.profile.trackerFontOutline
        if outline ~= "" and outline ~= "OUTLINE" then
            Questie.db.profile.trackerFontOutline = ""
        end
    end,
    [34] = function()
        Questie.db.profile.enableTooltipsBreadcrumbQuests = false
    end,
    [35] = function()
        Questie.db.global.lastDailyRequestDate = nil
        Questie.db.global.lastDailyRequestResetTime = nil
    end,
    [36] = function()
        Questie.db.global.unavailableDailyQuestsByNpc = {}
    end,
    [37] = function()
        -- Reserved for the former Titan compiler-storage invalidation migration.
    end,
    [38] = function()
        -- Preserve previous dungeon hide & minimize preference for both new flags
        local previousMinimizeInInstances = Questie.db.profile.minimizeTrackerInDungeons
        local previousHideInInstances = Questie.db.profile.hideTrackerInDungeons

        Questie.db.profile.minimizeTrackerInInstances = previousMinimizeInInstances
        Questie.db.profile.hideTrackerInInstances = previousHideInInstances

        Questie.db.profile.minimizeTrackerInDungeons = nil
        Questie.db.profile.hideTrackerInDungeons = nil
    end,
    [39] = function()
        -- Compiler payloads existed in the ordinary, SoD, and Titan global scopes.
        local compilerPayloadKeys = {
            "dbIsCompiled",
            "dbCompiledOnVersion",
            "dbCompiledLang",
            "dbCompiledExpansion",
            "dbCompiledCount",
            "npcBin",
            "npcPtrs",
            "questBin",
            "questPtrs",
            "objBin",
            "objPtrs",
            "itemBin",
            "itemPtrs",
        }
        local compilerScopes = {
            Questie.db.global,
            Questie.db.global.sod,
            Questie.db.global.titanReforged,
        }

        for _, scope in pairs(compilerScopes) do
            if scope then
                for _, key in ipairs(compilerPayloadKeys) do
                    scope[key] = nil
                end
            end
        end

        Questie.db.profile.disableDatabaseWarnings = nil
        Questie.db.char.townsfolkVersion = nil
    end,
    [40] = function()
        -- Townsfolk lookups moved from SavedVariables to the Townsfolk module; they are rebuilt every login.
        Questie.db.global.townsfolk = nil
        Questie.db.global.professionTrainers = nil
        Questie.db.global.classSpecificTownsfolk = nil
        Questie.db.global.factionSpecificTownsfolk = nil
        Questie.db.global.petFoodVendorTypes = nil
    end,
    [41] = function()
        -- Native wording and counter-free fallbacks no longer have a shortened/full display preference.
        Questie.db.profile.trimObjectiveText = nil
    end,
    [42] = function()
        Questie.db.profile.enableTooltipsSpellID = false
    end,
    [43] = function()
        -- NPC patrol path settings, under Map > Waypoints; the hover area under Advanced > Developer Options.
        local profile = Questie.db.profile
        profile.waypointMapEnabled = true
        profile.waypointMinimapEnabled = true
        profile.waypointWidth = 3
        profile.waypointOpacity = 1
        profile.waypointColor = {1, 0.72, 0, 0.5}
        profile.waypointHostileColor = {1, 0.2, 0, 0.7}
        profile.waypointHighlight = true
        profile.waypointHighlightColor = {0.93, 0.46, 0.13, 0.8}
        profile.waypointSmoothing = 0.75
        profile.waypointDebugHover = false
    end,
    [44] = function()
        Questie.db.profile.trackerShowQuestFocusButtons = true
    end,
    [45] = function()
        Questie.db.profile.trackerFadeQuestFocusButtons = false
    end,
    [46] = function()
        Questie.db.profile.trackerShowPlayButtons = true
    end,
    [47] = function()
        Questie.db.profile.trackerFollowSuperTracking = false
    end,
    [48] = function()
        -- New setting: show Questie in the addon compartment by default, mirroring DBM.
        Questie.db.profile.minimap = Questie.db.profile.minimap or {hide = false}
        Questie.db.profile.minimap.showInCompartment = true
    end,
    [49] = function()
        -- The Blizzard quest timer is always hidden now; timed quests are shown in the Questie tracker.
        Questie.db.profile.showBlizzardQuestTimer = nil
    end,
    [50] = function()
        -- Shift + Left Click shares quests now, instead of untracking them
        local profile = Questie.db.profile
        if profile.trackerbindUntrack == "shiftleft" then
            profile.trackerbindUntrack = "disabled"
        end
        -- Sharing is checked before the other shortcuts, so it must not take over one of them
        local isTaken = profile.trackerbindOpenQuestLog == "shiftleft" or profile.trackerbindSetTomTom == "shiftleft"
        profile.trackerbindShareQuest = isTaken and "disabled" or "shiftleft"
    end,
    [51] = function()
        Questie.db.profile.questAnnounceChannel = "disabled"
    end,
    [52] = function()
        Questie.db.profile.enableTooltipsNextInChainOnActiveQuests = false
    end,
    [53] = function()
        -- Tracker shortcuts can no longer share a click. Every kind of tracker line checks Untrack before Show in Quest Log,
        -- so Show in Quest Log on Untrack's click never ran: disable it. Other shared clicks stay, because which action ran
        -- depended on the line or on TomTom: quest lines check TomTom and Share first, achievement and recipe lines neither.
        local profile = Questie.db.profile
        local untrackShortcut = profile.trackerbindUntrack
        if untrackShortcut and untrackShortcut ~= "disabled" and profile.trackerbindOpenQuestLog == untrackShortcut then
            profile.trackerbindOpenQuestLog = "disabled"
        end
    end,
    [54] = function()
        -- The pfQuest/ClassicCodex icon toggle is gone; the icon theme choice replaced it.
        Questie.db.profile.usePfQuestIcons = nil
    end,
    [55] = function()
        -- The Isle of Quel'Danas phase lives in the global scope; this profile copy was never read by the phase logic
        Questie.db.profile.isleOfQuelDanasPhase = nil
    end,
    [56] = function()
        -- The default progress sound changed from "ObjectiveProgress" to "Map Ping". Keep the old default for
        -- users who have progress sounds enabled and never picked a sound themselves.
        local profile = Questie.db.profile
        if profile.soundOnObjectiveProgress and rawget(profile, "objectiveProgressSoundChoiceName") == nil then
            profile.objectiveProgressSoundChoiceName = "ObjectiveProgress"
        end
    end,
    [57] = function()
        -- Hide untracked quests no longer hides completed turn-in pins. Players who want those pins
        -- hidden again can turn this off.
        Questie.db.profile.showUntrackedTurnInIcons = true
    end,
    [58] = function()
        -- The tracker's single sort setting became a zone sort and a quest sort, each with its own direction.
        -- A profile without a saved value used the former default, which the new defaults match.
        local formerSorts = {
            byZone = {zoneSort = "alphabetical", questSort = "level"},
            byZonePlayerProximity = {zoneSort = "proximity", questSort = "proximity"},
            byZonePlayerProximityReversed = {zoneSort = "proximity", zoneSortReversed = true, questSort = "proximity", questSortReversed = true},
            byLevel = {zoneSort = "none", questSort = "level"},
            byLevelReversed = {zoneSort = "none", questSort = "level", questSortReversed = true},
            byComplete = {zoneSort = "none", questSort = "complete"},
            byCompleteReversed = {zoneSort = "none", questSort = "complete", questSortReversed = true},
            byLatest = {zoneSort = "none", questSort = "latest"},
            byLatestReversed = {zoneSort = "none", questSort = "latest", questSortReversed = true},
            byProximity = {zoneSort = "none", questSort = "proximity"},
            byProximityReversed = {zoneSort = "none", questSort = "proximity", questSortReversed = true},
        }
        local profile = Questie.db.profile
        local sorts = formerSorts[profile.trackerSortObjectives]
        if sorts then
            profile.trackerZoneSort = sorts.zoneSort
            profile.trackerZoneSortReversed = sorts.zoneSortReversed or false
            profile.trackerQuestSort = sorts.questSort
            profile.trackerQuestSortReversed = sorts.questSortReversed or false
        end
        profile.trackerSortObjectives = nil
    end,
    [59] = function()
        -- Each "Show <type> IDs" setting became a choice of places. Whoever showed the IDs gets them in all the places there are for them.
        local profile = Questie.db.profile
        if profile.enableTooltipsQuestID then
            profile.showQuestIDs = {tooltip = true, journey = true, tracker = true}
        end
        if profile.enableTooltipsNPCID then
            profile.showNPCIDs = {tooltip = true, journey = true}
        end
        if profile.enableTooltipsObjectID then
            profile.showObjectIDs = {tooltip = true, journey = true}
        end
        if profile.enableTooltipsItemID then
            profile.showItemIDs = {tooltip = true, journey = true}
        end
        if profile.enableTooltipsSpellID then
            profile.showSpellIDs = {tooltip = true}
        end
        profile.enableTooltipsQuestID = nil
        profile.enableTooltipsNPCID = nil
        profile.enableTooltipsObjectID = nil
        profile.enableTooltipsItemID = nil
        profile.enableTooltipsSpellID = nil
    end,
    [60] = function()
        -- A profile switch can happen without reloading. Convert the saved sort in inactive profiles too.
        ---@param profile table
        local function _MigrateRelevance(profile)
            local sort = profile.trackerZoneSort
            if sort == "lazyScoreOpen" or sort == "lazyScoreBar" then
                profile.trackerZoneSort = "relevance"
                profile.trackerSummarizeDistantQuests = sort == "lazyScoreBar"
            end
            if profile.trackerLazyBehindBarOrder then
                profile.trackerDistantQuestOrder = profile.trackerLazyBehindBarOrder
                profile.trackerLazyBehindBarOrder = nil
            end
        end

        _MigrateRelevance(Questie.db.profile)
        for _, profile in pairs(Questie.db.profiles or {}) do
            _MigrateRelevance(profile)
        end
    end,
    [61] = function()
        -- The divider now has its own length. Bring stored copies of the old row default up to full title width.
        local tuning = Questie.db.profile.trackerRowsProto
        if tuning and tuning.length == 0.7 then
            tuning.length = 1
        end
    end,
    [62] = function()
        -- Reset tuning copied all defaults into the profile. Update each former default independently.
        local tuning = Questie.db.profile.trackerRowsProto
        if not tuning then return end

        if tuning.expandedDividerPosition == "below" then tuning.expandedDividerPosition = "above" end
        if tuning.offset == 17 then tuning.offset = 18 end
        if tuning.headerOffset == 17 then tuning.headerOffset = -7 end
    end,
    [63] = function()
        -- Only version 62 defaulted to opaque rows. Earlier profiles already used 75% and could have chosen 100%.
        local profile = Questie.db.profile
        local tuning = profile.trackerRowsProto
        if profile.migrationVersion ~= 62 or not tuning then return end

        if tuning.headerOffset == -8 then tuning.headerOffset = -7 end
        if tuning.headerAlpha == 1 then tuning.headerAlpha = 0.8 end
        if tuning.alpha == 1 then tuning.alpha = 0.75 end
    end,
    [64] = function()
        -- Existing profiles keep their objective style until the player selects Questie blobs.
        if Questie.db.profile.enableQuestiePolygons == nil then
            Questie.db.profile.enableQuestiePolygons = false
        end
    end,
}

function Migration:Migrate()
    if not Questie.db.profile.migrationVersion then
        Questie.db.profile.migrationVersion = 0
    end

    local currentVersion = Questie.db.profile.migrationVersion
    local targetVersion = table.getn(migrationFunctions)

    if currentVersion == targetVersion then
        Questie.Debug(Questie.DEBUG_DEVELOP, "[Migration] Nothing to migrate. Already on latest version:", targetVersion)
        return
    end

    Questie.Debug(Questie.DEBUG_DEVELOP, "[Migration] Starting Questie migration for targetVersion", targetVersion)

    while currentVersion < targetVersion do
        currentVersion = currentVersion + 1
        migrationFunctions[currentVersion]()
    end

    Questie.db.profile.migrationVersion = currentVersion
end
