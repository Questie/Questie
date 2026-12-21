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

    it("keeps switching views first and tracks play and stop as separate actions", function()
        local play = {mode = 19, IsShown = function() return true end, Click = spy.new(function() end)}
        row.line, row.objective, row.nativeIndex = {playButton = play}, nil, nil
        local menu = Actions.Build(row, nil, true)
        assert.are.equal("Tracked Quests", menu.entries[1].text)
        menu.index = #menu.entries
        local command = menu.entries[menu.index]
        assert.are.equal("play", command.actionId)
        command.func()
        assert.spy(play.Click).was.called(1)
        play.isQueued = true
        assert.is_nil(Actions.Build(row, menu, true))
        assert.are.equal("stop", Actions.Build(row).entries[menu.index].actionId)
    end)

    it("previews only visible locations without revealing icons or changing focus", function()
        local visible = row.objective.enrichment
        local hidden = {Index = 8, HideIcons = true, spawnList = {{}}}
        row.quest.Objectives[2] = {enrichment = hidden}
        Questie.db.char.TrackerFocus = 72
        QuestieLoader:ImportModule("TrackerData").RefreshQuest = function() return row.quest end
        utils.ShowQuestObjectivesOnMap = spy.new(function() return true end)
        assert.are.equal("objective", Actions.Destination(row))
        row.objective, row.nativeIndex = nil, nil
        assert.is_true(Actions.Preview(row, "quest"))
        assert.spy(utils.ShowQuestObjectivesOnMap).was.called_with(utils, {visible})
        assert.is_true(hidden.HideIcons)
        assert.are.equal(72, Questie.db.char.TrackerFocus)
        row.quest.enrichment.HideIcons = true
        assert.is_false(Actions.Preview(row, "quest"))
        assert.spy(utils.ShowQuestObjectivesOnMap).was.called(1)
    end)

    it("explains an objective suppressed by the player's map filters", function()
        local objective = row.objective.enrichment
        objective.AlreadySpawned = {{mapRefs = {{hidden = true}}}}
        QuestieLoader:ImportModule("MapIconFlash").IsFlashable = function(icon) return not icon.hidden end
        QuestieLoader:ImportModule("TrackerData").RefreshQuest = function() return row.quest end
        utils.ShowObjectiveOnMap = spy.new(function() return true end)
        local opened, reason = Actions.Preview(row, "objective")
        assert.is_false(opened)
        assert.are.equal("Objective icons are hidden", reason)
        assert.spy(utils.ShowObjectiveOnMap).was.not_called()
    end)

    it("cannot preview a replacement objective in the same display slot", function()
        local expected = Actions.Destination(row)
        QuestieLoader:ImportModule("TrackerData").RefreshQuest = function()
            row.objective.NativeIndex = 5
            row.objective.enrichment = {Index = 6, spawnList = {{}}}
            return row.quest
        end
        utils.ShowObjectiveOnMap = spy.new(function() return true end)
        assert.is_false(Actions.Preview(row, expected))
        assert.spy(utils.ShowObjectiveOnMap).was.not_called()
    end)

    it("refuses a preview that changed from objectives to a turn-in", function()
        row.objective, row.nativeIndex = nil, nil
        local expected = Actions.Destination(row)
        row.quest.IsComplete = function() return 1 end
        row.quest.enrichment.Finisher = {NPC = {6}}
        QuestieLoader:ImportModule("TrackerData").RefreshQuest = function() return row.quest end
        assert.are.equal("finisher", Actions.Destination(row))
        assert.is_false(Actions.Preview(row, expected))
    end)

    it("moves the same command with its new callback when another action appears above it", function()
        local menu = Actions.Build(row)
        menu.index = 3
        assert.are.equal("Hide objective icons", menu.entries[3].text)

        tomTom = true
        local rebuilt = Actions.Build(row, menu)

        assert.are.equal("All Quests", rebuilt.entries[1].text)
        assert.are.equal(4, rebuilt.index)
        assert.are.equal("Hide objective icons", rebuilt.entries[rebuilt.index].text)
        assert.are_not.equal(menu.entries[menu.index].func, rebuilt.entries[rebuilt.index].func)
    end)

    it("rejects the opposite icon action even at the same menu position", function()
        local menu = Actions.Build(row)
        menu.index = 3
        row.objective.enrichment.HideIcons = true

        assert.is_nil(Actions.Build(row, menu))
    end)

    it("rejects a replacement map objective with the same index", function()
        local menu = Actions.Build(row)
        row.objective.enrichment = {Index = 7, spawnList = {{}}}

        assert.is_nil(Actions.Build(row, menu))
    end)
end)
