dofile("setupTests.lua")

describe("GamepadTrackerActions", function()
    ---@type GamepadTrackerActions
    local Actions
    ---@type TrackerUtils
    local utils
    local row, tomTom, previousChar

    before_each(function()
        previousChar = Questie.db.char
        Questie.db.char = {collapsedQuests = {}}
        tomTom = false
        utils = QuestieLoader:ImportModule("TrackerUtils")
        utils.IsTomTomAvailable = function() return tomTom end
        utils.CanShareQuest = function() return false end
        QuestieLoader:ImportModule("QuestieTracker").IsTrackedByQuestie = function() return true end
        QuestieLoader:ImportModule("QuestiePopup").Dialogs = {}
        local objective = {NativeIndex = 4, enrichment = {Index = 7, spawnList = {{}}}}
        local quest = {Id = 19, enrichment = {Id = 19}, Objectives = {objective}, IsComplete = function() return 0 end}
        row = {quest = quest, objective = objective, nativeIndex = 4}

        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/TrackerMapEligibility.lua")
        dofile("Modules/Tracker/LinePool/TrackerMenu.lua")
        dofile("Modules/Tracker/GamepadTrackerActions.lua")
        Actions = QuestieLoader:ImportModule("GamepadTrackerActions")
    end)

    after_each(function()
        Questie.db.char = previousChar
    end)

    it("moves the same command with its new callback when another action appears above it", function()
        local menu = Actions.Build(row)
        menu.index = 2
        assert.are.equal("Hide Icons", menu.entries[2].text)

        tomTom = true
        local rebuilt = Actions.Build(row, menu)

        assert.are.equal("Show on Map", rebuilt.entries[1].text)
        assert.are.equal(3, rebuilt.index)
        assert.are.equal("Hide Icons", rebuilt.entries[rebuilt.index].text)
        assert.are_not.equal(menu.entries[2].func, rebuilt.entries[3].func)
    end)

    it("rejects the opposite icon action even at the same menu position", function()
        local menu = Actions.Build(row)
        menu.index = 2
        row.objective.enrichment.HideIcons = true

        assert.is_nil(Actions.Build(row, menu))
    end)

    it("rejects a replacement map objective with the same index", function()
        local menu = Actions.Build(row)
        row.objective.enrichment = {Index = 7, spawnList = {{}}}

        assert.is_nil(Actions.Build(row, menu))
    end)
end)
