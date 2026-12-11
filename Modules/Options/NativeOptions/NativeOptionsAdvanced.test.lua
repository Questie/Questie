dofile("setupTests.lua")
dofile("Database/Corrections/ContentPhases/ContentPhases.lua")

describe("native advanced options", function()
    local ContentPhases, QuestieQuest
    local originalTbcPhase, originalIsTBC
    local originalDb
    local phaseSelector, reminderToggle

    before_each(function()
        originalDb = Questie.db
        originalIsTBC = Questie.IsTBC
        ContentPhases = QuestieLoader:ImportModule("ContentPhases")
        originalTbcPhase = ContentPhases.activePhases.TBC
        Questie.IsTBC = true
        Questie.db = {profile = {}, char = {}, global = {}}
        QuestieLoader:ImportModule("QuestiePopup").Dialogs = {}
        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieQuest.SmoothReset = spy.new(function() end)
        local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
        QuestieOptionsEngine.tabs = {}
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        dofile("Modules/Options/NativeOptions/NativeOptionsAdvanced.lua")
        local items = QuestieOptionsEngine.tabs.advanced:Initialize().items
        phaseSelector = items.npcrules_group.items.isleOfQuelDanasPhase
        reminderToggle = items.npcrules_group.items.isleOfQuelDanasPhaseReminder
    end)

    after_each(function()
        ContentPhases.activePhases.TBC = originalTbcPhase
        Questie.IsTBC = originalIsTBC
        Questie.db = originalDb
    end)

    describe("Isle of Quel'Danas phase selector", function()
        it("is unavailable before TBC content phase 5", function()
            ContentPhases.activePhases.TBC = 4

            assert.is_false(phaseSelector.enabled())
        end)

        it("is available from TBC content phase 5 onward", function()
            ContentPhases.activePhases.TBC = 5
            assert.is_true(phaseSelector.enabled())

            ContentPhases.activePhases.TBC = 6
            assert.is_true(phaseSelector.enabled())
        end)

        it("reads the global phase and ignores a stale profile value", function()
            Questie.db.profile.isleOfQuelDanasPhase = 1
            Questie.db.global.isleOfQuelDanasPhase = 6

            assert.are_equal(6, phaseSelector.get())
        end)

        it("stores the selected phase in the global scope and redraws the quests", function()
            Questie.db.global.isleOfQuelDanasPhase = 1

            phaseSelector.set(7)

            assert.are_equal(7, Questie.db.global.isleOfQuelDanasPhase)
            assert.is_nil(Questie.db.profile.isleOfQuelDanasPhase)
            assert.spy(QuestieQuest.SmoothReset).was.called(1)
        end)

        it("does not define a profile default for the phase", function()
            local QuestieOptionsDefaults = QuestieLoader:ImportModule("QuestieOptionsDefaults")

            assert.is_nil(QuestieOptionsDefaults:Load().profile.isleOfQuelDanasPhase)
        end)
    end)

    describe("party icon sliders", function()
        local items

        before_each(function()
            items = QuestieLoader:ImportModule("QuestieOptionsEngine").tabs.advanced:Initialize().items
        end)

        it("should be disabled when party quest objectives are hidden", function()
            Questie.db.profile.showPartyQuestObjectives = false

            assert.is_false(items.partyIconLimit.enabled())
            assert.is_false(items.partyObjectiveFilterDistance.enabled())
        end)

        it("should be enabled when party quest objectives are shown", function()
            Questie.db.profile.showPartyQuestObjectives = true

            assert.is_true(items.partyIconLimit.enabled())
            assert.is_true(items.partyObjectiveFilterDistance.enabled())
        end)

        it("should store the party values in the profile", function()
            QuestieLoader:ImportModule("QuestieOptionsUtils").Delay = function() end
            setmetatable(QuestieLoader:ImportModule("l10n"), {__call = function(_, key) return key end})
            items.partyIconLimit.set(nil, 200)
            items.partyObjectiveFilterDistance.set(nil, 4)

            assert.are_equal(200, items.partyIconLimit.get())
            assert.are_equal(4, items.partyObjectiveFilterDistance.get())
        end)
    end)

    describe("show ID options", function()
        local ids

        before_each(function()
            ids = QuestieLoader:ImportModule("QuestieOptionsEngine").tabs.advanced:Initialize().items.showIDs.items
            Questie.db.profile.showItemIDs = {}
            Questie.db.profile.showQuestIDs = {}
        end)

        it("should disable only the tooltip place when tooltips are disabled", function()
            Questie.db.profile.enableTooltips = false

            assert.is_false(ids.showQuestIDsInTooltip.enabled())
            assert.is_nil(ids.showQuestIDsInJourney.enabled)
            assert.is_nil(ids.showQuestIDsInTracker.enabled)
        end)

        it("should enable the tooltip place when tooltips are enabled", function()
            Questie.db.profile.enableTooltips = true

            assert.is_true(ids.showQuestIDsInTooltip.enabled())
        end)

        it("should store the places of a type together", function()
            ids.showItemIDsInTooltip.set(nil, false)
            ids.showItemIDsInJourney.set(nil, true)

            assert.are_same({tooltip = false, journey = true}, Questie.db.profile.showItemIDs)
        end)

        it("should only offer the places the IDs of a type can be shown in", function()
            local offered = {}
            for _, id in ipairs({"Quest", "NPC", "Object", "Item", "Spell"}) do
                offered[id] = {}
                for _, place in ipairs({"Tooltip", "Journey", "Tracker"}) do
                    offered[id][place] = ids["show" .. id .. "IDsIn" .. place] ~= nil
                end
            end

            assert.are_same({Tooltip = true, Journey = true, Tracker = true}, offered.Quest)
            assert.are_same({Tooltip = true, Journey = true, Tracker = false}, offered.NPC)
            assert.are_same({Tooltip = true, Journey = true, Tracker = false}, offered.Object)
            assert.are_same({Tooltip = true, Journey = true, Tracker = false}, offered.Item)
            assert.are_same({Tooltip = true, Journey = false, Tracker = false}, offered.Spell)
        end)

        it("should list the types in the order quest, NPC, object, item, spell", function()
            local labels = {ids.showQuestIDs, ids.showNPCIDs, ids.showObjectIDs, ids.showItemIDs, ids.showSpellIDs}
            for index = 2, #labels do
                assert.is_true(labels[index - 1].order < labels[index].order)
            end
        end)

        it("should update the tracker when toggling quest IDs in tooltips", function()
            local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
            local originalUpdate = QuestieTracker.Update
            QuestieTracker.Update = spy.new(function() end)

            ids.showQuestIDsInTooltip.set(nil, true)

            local updateSpy = QuestieTracker.Update
            QuestieTracker.Update = originalUpdate
            assert.is_true(Questie.db.profile.showQuestIDs.tooltip)
            assert.spy(updateSpy).was.called(1)
        end)

        it("should update the tracker when toggling quest IDs in the tracker, after storing the value", function()
            local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
            local originalUpdate = QuestieTracker.Update
            local valueWhenUpdated
            QuestieTracker.Update = function()
                valueWhenUpdated = Questie.db.profile.showQuestIDs.tracker
            end

            ids.showQuestIDsInTracker.set(nil, true)

            QuestieTracker.Update = originalUpdate
            assert.is_true(valueWhenUpdated)
        end)
    end)

    describe("Reset Questie", function()
        it("should give the profile copies of the default tables, so changing them later keeps the defaults", function()
            _G.ReloadUI = function() end
            local QuestieOptionsDefaults = QuestieLoader:ImportModule("QuestieOptionsDefaults")
            local Popup = QuestieLoader:ImportModule("QuestiePopup")
            Questie.db.profile.minimap = {}

            Popup.Dialogs["QUESTIE_RESET_CONFIRM_NATIVE"].OnAccept()
            Questie.db.profile.showNPCIDs.tooltip = true
            Popup.Dialogs["QUESTIE_RESET_CONFIRM_NATIVE"].OnAccept()

            assert.is_false(Questie.db.profile.showNPCIDs.tooltip)
            assert.are_same(QuestieOptionsDefaults:Load().profile.showNPCIDs, Questie.db.profile.showNPCIDs)
        end)
    end)

    describe("Disable Phase reminder toggle", function()
        it("is enabled on TBC", function()
            local Expansions = QuestieLoader:ImportModule("Expansions")
            local originalCurrent = Expansions.Current
            Expansions.Current = Expansions.Tbc

            local isEnabled = reminderToggle.enabled == nil or reminderToggle.enabled()
            Expansions.Current = originalCurrent

            assert.is_true(isEnabled)
        end)
    end)

    describe("update notification toggle", function()
        it("defaults to enabled and stores the selected value", function()
            local engine = QuestieLoader:ImportModule("QuestieOptionsEngine")
            local toggle = engine.tabs.advanced:Initialize().items.showUpdateNotifications

            assert.is_true(toggle.get())
            toggle.set(nil, false)
            assert.is_false(toggle.get())
            assert.is_false(Questie.db.profile.showUpdateNotifications)
        end)
    end)
end)
