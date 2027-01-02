dofile("setupTests.lua")

describe("Migration", function()
    local LATEST_VERSION = 64
    ---@type Migration
    local Migration
    local originalQuestieDB

    before_each(function()
        originalQuestieDB = Questie.db
        Questie.db = {
            profile = {
                migrationVersion = 37,
                disableDatabaseWarnings = true,
            },
            global = {},
            char = {
                townsfolkVersion = 42,
            },
        }

        dofile("Modules/Migration.lua")
        Migration = QuestieLoader:ImportModule("Migration")
    end)

    after_each(function()
        Questie.db = originalQuestieDB
    end)

    it("clears compiler payloads from ordinary, SoD, and Titan scopes", function()
        local compilerPayload = {
            dbIsCompiled = true,
            dbCompiledOnVersion = "v1",
            dbCompiledLang = "deDE",
            dbCompiledExpansion = 1,
            dbCompiledCount = 2,
            npcBin = "npc",
            npcPtrs = {1},
            questBin = "quest",
            questPtrs = {2},
            objBin = "object",
            objPtrs = {3},
            itemBin = "item",
            itemPtrs = {4},
            retained = "keep",
        }
        Questie.db.global = {}
        Questie.db.global.sod = {}
        Questie.db.global.titanReforged = {}
        for key, value in pairs(compilerPayload) do
            Questie.db.global[key] = value
            Questie.db.global.sod[key] = value
            Questie.db.global.titanReforged[key] = value
        end

        Migration:Migrate()

        local expectedScope = {retained = "keep"}
        assert.are_same(expectedScope, Questie.db.global.sod)
        assert.are_same(expectedScope, Questie.db.global.titanReforged)
        Questie.db.global.sod = nil
        Questie.db.global.titanReforged = nil
        assert.are_same(expectedScope, Questie.db.global)
        assert.is_nil(Questie.db.profile.disableDatabaseWarnings)
        assert.is_nil(Questie.db.char.townsfolkVersion)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("preserves tracker preferences when upgrading from version 37", function()
        Questie.db.profile.minimizeTrackerInDungeons = true
        Questie.db.profile.hideTrackerInDungeons = false

        Migration:Migrate()

        assert.is_true(Questie.db.profile.minimizeTrackerInInstances)
        assert.is_false(Questie.db.profile.hideTrackerInInstances)
        assert.is_nil(Questie.db.profile.minimizeTrackerInDungeons)
        assert.is_nil(Questie.db.profile.hideTrackerInDungeons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("clears compiler state without rerunning tracker migration from version 38", function()
        Questie.db.profile.migrationVersion = 38
        Questie.db.profile.minimizeTrackerInInstances = false
        Questie.db.profile.hideTrackerInInstances = true
        Questie.db.global.dbIsCompiled = true
        Questie.db.global.questBin = "quest"

        Migration:Migrate()

        assert.is_nil(Questie.db.global.dbIsCompiled)
        assert.is_nil(Questie.db.global.questBin)
        assert.is_nil(Questie.db.profile.disableDatabaseWarnings)
        assert.is_nil(Questie.db.char.townsfolkVersion)
        assert.is_false(Questie.db.profile.minimizeTrackerInInstances)
        assert.is_true(Questie.db.profile.hideTrackerInInstances)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("clears Titan compiler payloads when the SoD scope is absent", function()
        Questie.db.profile.migrationVersion = 38
        Questie.db.global.titanReforged = {
            dbIsCompiled = true,
            questBin = "quest",
            retained = "keep",
        }

        Migration:Migrate()

        assert.are_same({retained = "keep"}, Questie.db.global.titanReforged)
        assert.is_nil(Questie.db.global.sod)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("removes the Townsfolk lookups when upgrading from version 39", function()
        Questie.db.profile.migrationVersion = 39
        Questie.db.global.townsfolk = {Repair = {1001}}
        Questie.db.global.professionTrainers = {[1] = {2001}}
        Questie.db.global.classSpecificTownsfolk = {WARRIOR = {}}
        Questie.db.global.factionSpecificTownsfolk = {Horde = {}}
        Questie.db.global.petFoodVendorTypes = {Meat = {7001}}
        Questie.db.global.retained = "keep"

        Migration:Migrate()

        assert.are_same({retained = "keep"}, Questie.db.global)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("retires the wording preference without rerunning completed migrations", function()
        Questie.db.profile.migrationVersion = 40
        Questie.db.profile.trimObjectiveText = false
        Questie.db.profile.minimizeTrackerInInstances = true
        Questie.db.global.retained = "keep"

        Migration:Migrate()

        assert.is_nil(Questie.db.profile.trimObjectiveText)
        assert.is_true(Questie.db.profile.minimizeTrackerInInstances)
        assert.are_same({retained = "keep"}, Questie.db.global)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("keeps generated polygons opt-in when upgrading existing profiles", function()
        Questie.db.profile.migrationVersion = 63
        Questie.db.profile.iconTheme = "pfquest"

        Migration:Migrate()

        assert.is_false(Questie.db.profile.enableQuestiePolygons)
        assert.are_same("pfquest", Questie.db.profile.iconTheme)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("preserves an explicit polygon choice during migration", function()
        Questie.db.profile.migrationVersion = 47
        Questie.db.profile.enableQuestiePolygons = true
        Questie.db.profile.iconTheme = "polygon"

        Migration:Migrate()

        assert.is_true(Questie.db.profile.enableQuestiePolygons)
        assert.are_same("polygon", Questie.db.profile.iconTheme)
    end)

    it("does not reset a polygon choice after reaching the latest version", function()
        Questie.db.profile.migrationVersion = LATEST_VERSION
        Questie.db.profile.enableQuestiePolygons = true

        Migration:Migrate()

        assert.is_true(Questie.db.profile.enableQuestiePolygons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("handles Saved Variables without former seasonal compiler scopes", function()
        Questie.db.global.retained = true

        Migration:Migrate()

        assert.is_true(Questie.db.global.retained)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should enable the quest focus buttons when upgrading from version 43", function()
        Questie.db.profile.migrationVersion = 43

        Migration:Migrate()

        assert.is_true(Questie.db.profile.trackerShowQuestFocusButtons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should not fade the quest focus buttons when upgrading from version 44", function()
        Questie.db.profile.migrationVersion = 44

        Migration:Migrate()

        assert.is_false(Questie.db.profile.trackerFadeQuestFocusButtons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should show the tracker play buttons when upgrading from version 45", function()
        Questie.db.profile.migrationVersion = 45

        Migration:Migrate()

        assert.is_true(Questie.db.profile.trackerShowPlayButtons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should not follow Blizzard super tracking when upgrading from version 46", function()
        Questie.db.profile.migrationVersion = 46
        Questie.db.profile.trackerFollowSuperTracking = true

        Migration:Migrate()

        assert.is_false(Questie.db.profile.trackerFollowSuperTracking)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should enable the compartment button when upgrading from version 47", function()
        Questie.db.profile.migrationVersion = 47
        Questie.db.profile.minimap = {hide = false}

        Migration:Migrate()

        assert.is_true(Questie.db.profile.minimap.showInCompartment)
        assert.is_false(Questie.db.profile.minimap.hide)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should create the minimap table when it is missing", function()
        Questie.db.profile.migrationVersion = 47
        Questie.db.profile.minimap = nil

        Migration:Migrate()

        assert.is_true(Questie.db.profile.minimap.showInCompartment)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should remove the Blizzard quest timer setting when upgrading from version 48", function()
        Questie.db.profile.migrationVersion = 48
        Questie.db.profile.showBlizzardQuestTimer = true

        Migration:Migrate()

        assert.is_nil(Questie.db.profile.showBlizzardQuestTimer)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should move Shift + Left Click from untracking to sharing quests when upgrading from version 49", function()
        Questie.db.profile.migrationVersion = 49
        Questie.db.profile.trackerbindUntrack = "shiftleft"

        Migration:Migrate()

        assert.are_same("disabled", Questie.db.profile.trackerbindUntrack)
        assert.are_same("shiftleft", Questie.db.profile.trackerbindShareQuest)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should keep a custom untrack shortcut when upgrading from version 49", function()
        Questie.db.profile.migrationVersion = 49
        Questie.db.profile.trackerbindUntrack = "altleft"

        Migration:Migrate()

        assert.are_same("altleft", Questie.db.profile.trackerbindUntrack)
        assert.are_same("shiftleft", Questie.db.profile.trackerbindShareQuest)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should keep a Shift + Left Click quest log shortcut and not share quests with it when upgrading from version 49", function()
        Questie.db.profile.migrationVersion = 49
        Questie.db.profile.trackerbindOpenQuestLog = "shiftleft"
        Questie.db.profile.trackerbindUntrack = "altleft"

        Migration:Migrate()

        assert.are_same("shiftleft", Questie.db.profile.trackerbindOpenQuestLog)
        assert.are_same("altleft", Questie.db.profile.trackerbindUntrack)
        assert.are_same("disabled", Questie.db.profile.trackerbindShareQuest)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should disable the party announcement when upgrading from version 50", function()
        Questie.db.profile.migrationVersion = 50
        Questie.db.profile.questAnnounceChannel = "party"

        Migration:Migrate()

        assert.are_same("disabled", Questie.db.profile.questAnnounceChannel)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should not show next in chain on active quests when upgrading from version 51", function()
        Questie.db.profile.migrationVersion = 51

        Migration:Migrate()

        assert.is_false(Questie.db.profile.enableTooltipsNextInChainOnActiveQuests)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should keep a quest log shortcut on the share click, which achievement and recipe lines still run, when upgrading from version 52", function()
        Questie.db.profile.migrationVersion = 52
        Questie.db.profile.trackerbindShareQuest = "left"
        Questie.db.profile.trackerbindOpenQuestLog = "left"
        Questie.db.profile.trackerbindUntrack = "disabled"

        Migration:Migrate()

        assert.are_same("left", Questie.db.profile.trackerbindShareQuest)
        assert.are_same("left", Questie.db.profile.trackerbindOpenQuestLog)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should keep an untrack shortcut on the share click, which achievement and recipe lines still run, when upgrading from version 52", function()
        Questie.db.profile.migrationVersion = 52
        Questie.db.profile.trackerbindShareQuest = "shiftleft"
        Questie.db.profile.trackerbindUntrack = "shiftleft"

        Migration:Migrate()

        assert.are_same("shiftleft", Questie.db.profile.trackerbindShareQuest)
        assert.are_same("shiftleft", Questie.db.profile.trackerbindUntrack)
    end)

    it("should leave a click shared with the TomTom shortcut as it is when upgrading from version 52", function()
        Questie.db.profile.migrationVersion = 52
        Questie.db.profile.trackerbindUntrack = "ctrlleft"
        Questie.db.profile.trackerbindSetTomTom = "ctrlleft"

        Migration:Migrate()

        assert.are_same("ctrlleft", Questie.db.profile.trackerbindUntrack)
        assert.are_same("ctrlleft", Questie.db.profile.trackerbindSetTomTom)
    end)

    it("should disable a default shortcut that a saved shortcut checked before it shadowed when upgrading from version 52", function()
        -- Like AceDB, the profile stores only changed settings and reads the others from the defaults
        Questie.db.profile.migrationVersion = 52
        Questie.db.profile.trackerbindUntrack = "left"
        setmetatable(Questie.db.profile, {__index = {
            trackerbindOpenQuestLog = "left",
            trackerbindShareQuest = "shiftleft",
            trackerbindSetTomTom = "ctrlleft",
        }})

        Migration:Migrate()

        assert.are_same("left", Questie.db.profile.trackerbindUntrack)
        assert.are_same("disabled", rawget(Questie.db.profile, "trackerbindOpenQuestLog"))
        assert.is_nil(rawget(Questie.db.profile, "trackerbindShareQuest"))
        assert.is_nil(rawget(Questie.db.profile, "trackerbindSetTomTom"))
    end)

    it("should remove the pfQuest icons setting when upgrading from version 53", function()
        Questie.db.profile.migrationVersion = 53
        Questie.db.profile.usePfQuestIcons = true

        Migration:Migrate()

        assert.is_nil(Questie.db.profile.usePfQuestIcons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    it("should remove the unused profile copy of the Isle of Quel'Danas phase and keep the global phase when upgrading from version 54", function()
        Questie.db.profile.migrationVersion = 54
        Questie.db.profile.isleOfQuelDanasPhase = 1
        Questie.db.global.isleOfQuelDanasPhase = 7

        Migration:Migrate()

        assert.is_nil(Questie.db.profile.isleOfQuelDanasPhase)
        assert.are_same(7, Questie.db.global.isleOfQuelDanasPhase)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    describe("progress sound default", function()
        before_each(function()
            Questie.db.profile.migrationVersion = 55
        end)

        it("should keep the old default for users with progress sounds enabled and no stored choice", function()
            Questie.db.profile.soundOnObjectiveProgress = true

            Migration:Migrate()

            assert.are_same("ObjectiveProgress", rawget(Questie.db.profile, "objectiveProgressSoundChoiceName"))
        end)

        it("should not change an explicitly stored choice", function()
            Questie.db.profile.soundOnObjectiveProgress = true
            Questie.db.profile.objectiveProgressSoundChoiceName = "Boat Docked"

            Migration:Migrate()

            assert.are_same("Boat Docked", Questie.db.profile.objectiveProgressSoundChoiceName)
        end)

        it("should not store a choice for users with progress sounds disabled", function()
            Questie.db.profile.soundOnObjectiveProgress = false

            Migration:Migrate()

            assert.is_nil(rawget(Questie.db.profile, "objectiveProgressSoundChoiceName"))
        end)
    end)

    it("should keep completed turn-in icons when upgrading from version 56", function()
        Questie.db.profile.migrationVersion = 56

        Migration:Migrate()

        assert.is_true(Questie.db.profile.showUntrackedTurnInIcons)
        assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
    end)

    describe("when upgrading from version 57", function()
        local function _MigrateFormerSort(formerSort)
            Questie.db.profile.migrationVersion = 57
            Questie.db.profile.trackerSortObjectives = formerSort

            Migration:Migrate()

            local profile = Questie.db.profile
            return {profile.trackerZoneSort, profile.trackerZoneSortReversed, profile.trackerQuestSort, profile.trackerQuestSortReversed}
        end

        -- Zone sort, zone sort reversed, quest sort, quest sort reversed
        local expectedSorts = {
            byZone = {"alphabetical", false, "level", false},
            byZonePlayerProximity = {"proximity", false, "proximity", false},
            byZonePlayerProximityReversed = {"proximity", true, "proximity", true},
            byLevel = {"none", false, "level", false},
            byLevelReversed = {"none", false, "level", true},
            byComplete = {"none", false, "complete", false},
            byCompleteReversed = {"none", false, "complete", true},
            byLatest = {"none", false, "latest", false},
            byLatestReversed = {"none", false, "latest", true},
            byProximity = {"none", false, "proximity", false},
            byProximityReversed = {"none", false, "proximity", true},
        }
        for formerSort, expected in pairs(expectedSorts) do
            it("should turn the former " .. formerSort .. " sort into a zone sort and a quest sort the tracker knows", function()
                dofile("Modules/Tracker/Sorter/QuestSort.lua")
                dofile("Modules/Tracker/Sorter/ZoneSort.lua")
                local zoneSort, _, questSort = unpack(expected)

                assert.are_same(expected, _MigrateFormerSort(formerSort))
                assert.is_true(zoneSort == "none" or QuestieLoader:ImportModule("ZoneSort").Get(zoneSort, false) ~= nil)
                assert.is_table(QuestieLoader:ImportModule("QuestSort").Get(questSort, false))
                assert.is_nil(Questie.db.profile.trackerSortObjectives)
                assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
            end)
        end

        it("should leave the new defaults in place for a profile that used the former default sort", function()
            assert.are_same({}, _MigrateFormerSort(nil))
        end)

        it("should drop a former sort it does not know and leave the new defaults in place", function()
            assert.are_same({}, _MigrateFormerSort("bySomethingOld"))
            assert.is_nil(Questie.db.profile.trackerSortObjectives)
        end)
    end)

    describe("when upgrading from version 58", function()
        before_each(function()
            Questie.db.profile.migrationVersion = 58
        end)

        it("should show the IDs in all the places there are for every type whose IDs were shown", function()
            Questie.db.profile.enableTooltipsQuestID = true
            Questie.db.profile.enableTooltipsNPCID = true
            Questie.db.profile.enableTooltipsObjectID = true
            Questie.db.profile.enableTooltipsItemID = true

            Migration:Migrate()

            assert.are_same({tooltip = true, journey = true, tracker = true}, Questie.db.profile.showQuestIDs)
            assert.are_same({tooltip = true, journey = true}, Questie.db.profile.showNPCIDs)
            assert.are_same({tooltip = true, journey = true}, Questie.db.profile.showObjectIDs)
            assert.are_same({tooltip = true, journey = true}, Questie.db.profile.showItemIDs)
            assert.are_same(LATEST_VERSION, Questie.db.profile.migrationVersion)
        end)

        it("should show spell IDs only in tooltips, where spells are, when they were shown", function()
            Questie.db.profile.enableTooltipsSpellID = true

            Migration:Migrate()

            assert.are_same({tooltip = true}, Questie.db.profile.showSpellIDs)
        end)

        it("should leave the defaults in place for every type whose IDs were not shown", function()
            Questie.db.profile.enableTooltipsItemID = false

            Migration:Migrate()

            assert.is_nil(Questie.db.profile.showItemIDs)
            assert.is_nil(Questie.db.profile.showObjectIDs)
        end)

        it("should remove the former settings", function()
            Questie.db.profile.enableTooltipsItemID = true
            Questie.db.profile.enableTooltipsSpellID = false

            Migration:Migrate()

            assert.is_nil(Questie.db.profile.enableTooltipsItemID)
            assert.is_nil(Questie.db.profile.enableTooltipsSpellID)
        end)
    end)

    describe("By Relevance", function()
        it("updates saved header and row defaults from version 62", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 62
            profile.trackerRowsProto = {headerOffset = -8, headerAlpha = 1, alpha = 1, offset = 14}

            Migration:Migrate()

            assert.are.same({headerOffset = -7, headerAlpha = 0.8, alpha = 0.75, offset = 14}, profile.trackerRowsProto)
        end)

        it("keeps customized header and row values when updating the defaults", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 62
            profile.trackerRowsProto = {headerOffset = -3, headerAlpha = 0.9, alpha = 0.4}

            Migration:Migrate()

            assert.are.same({headerOffset = -3, headerAlpha = 0.9, alpha = 0.4}, profile.trackerRowsProto)
        end)

        it("updates saved copies of the old bar defaults without disturbing other tuning", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 61
            profile.trackerRowsProto = {
                expandedDividerPosition = "below", alpha = 0.75, offset = 17, headerOffset = 17, length = 0.85, barOffset = -12,
            }

            Migration:Migrate()

            assert.are.same({
                expandedDividerPosition = "above", alpha = 0.75, offset = 18, headerOffset = -7, length = 0.85, barOffset = -12,
            }, profile.trackerRowsProto)
        end)

        it("preserves individual adjustments when other bar defaults change", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 61
            profile.trackerRowsProto = {offset = 9, headerOffset = -2, alpha = 0.6, expandedDividerPosition = "below"}

            Migration:Migrate()

            assert.are.same({offset = 9, headerOffset = -2, alpha = 0.6, expandedDividerPosition = "above"}, profile.trackerRowsProto)
        end)

        it("updates the former compact line default without changing other tuning", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 60
            profile.trackerRowsProto = {length = 0.7, barOffset = -27}

            Migration:Migrate()

            assert.are.same({length = 1, barOffset = -27}, profile.trackerRowsProto)
        end)

        it("keeps a custom compact line length", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 60
            profile.trackerRowsProto = {length = 0.85}

            Migration:Migrate()

            assert.are.equal(0.85, profile.trackerRowsProto.length)
        end)

        it("preserves both former sorts and their tuning across a profile switch", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 59
            profile.trackerZoneSort = "lazyScoreOpen"
            profile.trackerDistantQuestStyle = "dots"
            profile.trackerLazyBehindBarOrder = "questSort"
            profile.trackerRowsProto = {barOffset = -27, alpha = 1}
            local other = {trackerZoneSort = "lazyScoreBar", trackerQuestSort = "proximitySteady"}
            Questie.db.profiles = {active = profile, other = other}

            Migration:Migrate()

            assert.are.equal(LATEST_VERSION, profile.migrationVersion)
            assert.are.equal("relevance", profile.trackerZoneSort)
            assert.is_false(profile.trackerSummarizeDistantQuests)
            assert.are.equal("dots", profile.trackerDistantQuestStyle)
            assert.are.equal("questSort", profile.trackerDistantQuestOrder)
            assert.is_nil(profile.trackerLazyBehindBarOrder)
            assert.are.same({barOffset = -27, alpha = 1}, profile.trackerRowsProto)
            assert.are.equal("relevance", other.trackerZoneSort)
            assert.is_true(other.trackerSummarizeDistantQuests)
            assert.are.equal("proximitySteady", other.trackerQuestSort)
        end)

        it("keeps an unrelated zone sort and its saved distant quest order", function()
            local profile = Questie.db.profile
            profile.migrationVersion = 59
            profile.trackerZoneSort = "proximity"
            profile.trackerLazyBehindBarOrder = "questSort"

            Migration:Migrate()

            assert.are.equal("proximity", profile.trackerZoneSort)
            assert.is_nil(profile.trackerSummarizeDistantQuests)
            assert.are.equal("questSort", profile.trackerDistantQuestOrder)
        end)
    end)
end)
