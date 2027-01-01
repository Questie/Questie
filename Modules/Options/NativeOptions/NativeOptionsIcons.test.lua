dofile("setupTests.lua")

describe("native icon options", function()
    local QuestieQuest, QuestieTooltips, MapIconVisibility
    local originalForever, originalSync
    local option, objectivesToggle, loggedQuests

    ---@param questId number
    ---@param complete number @What IsComplete returns
    ---@param derived boolean? @Whether UpdateQuest set the completion from the objectives
    local function logQuest(questId, complete, derived)
        local quest = {Id = questId, IsComplete = function() return complete end, isComplete = derived}
        loggedQuests[#loggedQuests + 1] = {questId, {quest = quest}}
        return quest
    end

    ---@param quest table
    local function isReadyToTurnIn(quest)
        local complete = quest:IsComplete()
        return complete == 1 or (complete == 0 and quest.isComplete == true)
    end

    before_each(function()
        loggedQuests = {}
        Questie.db.profile = {enabled = true, hideUntrackedQuestsMapIcons = true, showUntrackedTurnInIcons = true}

        local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
        ActiveQuests.Iterate = function()
            local index = 0
            return function()
                index = index + 1
                local entry = loggedQuests[index]
                if entry then
                    return entry[1], entry[2]
                end
            end
        end

        QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieQuest.PopulateObjectiveNotes = spy.new(function() end)
        QuestieQuest.ShouldShowQuestNotes = function() return false end
        QuestieQuest.IsReadyToTurnIn = isReadyToTurnIn
        QuestieQuest.KeepsUntrackedTurnIn = function(questId)
            if not Questie.db.profile.showUntrackedTurnInIcons then
                return false
            end
            for _, entry in ipairs(loggedQuests) do
                if entry[1] == questId then
                    return isReadyToTurnIn(entry[2].quest)
                end
            end
            return false
        end

        MapIconVisibility = QuestieLoader:ImportModule("MapIconVisibility")
        originalForever, originalSync = Questie.IsForever, MapIconVisibility.SyncBlizzardMinimap
        MapIconVisibility.ShowQuestIcons = spy.new(function() end)
        MapIconVisibility.HideQuestIcons = spy.new(function() end)

        QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
        QuestieTooltips.RemoveQuest = spy.new(function() end)

        QuestieLoader:ImportModule("ThreadLib").ThreadInstant = function(threadFunction) threadFunction() end
        QuestieLoader:ImportModule("QuestieOptionsDefaults").Load = function() return {profile = {}} end

        local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
        QuestieOptionsEngine.tabs = {}
        dofile("Modules/Options/NativeOptions/NativeOptionsIcons.lua")
        local groups = QuestieOptionsEngine.tabs.icons:Initialize().items
        option = groups.icon_options_group.items.showUntrackedTurnInIconsToggle
        objectivesToggle = groups.icon_toggles_group.items.showObjectivesToggle
    end)

    after_each(function()
        Questie.IsForever, MapIconVisibility.SyncBlizzardMinimap = originalForever, originalSync
    end)

    it("only offers Blizzard quest marker control on Forever and applies the profile change immediately", function()
        MapIconVisibility.SyncBlizzardMinimap = spy.new(function() end)
        local icons = QuestieLoader:ImportModule("QuestieOptionsEngine").tabs.icons
        Questie.IsForever = false
        assert.is_false(icons:Initialize().items.minimap_settings_group.items.hideBlizzardMinimapQuests.visible)
        Questie.IsForever = true
        local toggle = icons:Initialize().items.minimap_settings_group.items.hideBlizzardMinimapQuests
        assert.is_true(toggle.visible)
        assert.matches("gathering nodes", toggle.description)
        assert.matches("party and raid members", toggle.description)
        assert.matches("player arrow", toggle.tooltip)
        assert.matches("instance", toggle.tooltip)
        Questie.db.profile.enableMiniMapIcons = true
        assert.is_true(toggle.enabled())
        toggle.set(nil, true)
        assert.is_true(toggle.get())
        assert.spy(MapIconVisibility.SyncBlizzardMinimap).was.called(1)
        Questie.db.profile.enableMiniMapIcons = false
        assert.is_false(toggle.enabled())
    end)

    it("applies the Objectives setting to local notes and queues a party rebuild", function()
        ---@type QuestiePartyObjectives
        local party = QuestieLoader:ImportModule("QuestiePartyObjectives")
        party.ScheduleRebuild = spy.new(function() end)
        QuestieQuest.ToggleNotes = spy.new(function() end)
        QuestieLoader:ImportModule("QuestieOptionsUtils").DetermineTheme = function() end

        objectivesToggle.set(nil, false)

        assert.is_false(Questie.db.profile.enableObjectives)
        assert.spy(QuestieQuest.ToggleNotes).was.called_with(QuestieQuest, false)
        assert.spy(party.ScheduleRebuild).was.called(1)
    end)

    describe("show completed turn-in icons", function()
        it("restores the notes of untracked completed quests, derived completion included", function()
            local complete = logQuest(1, 1)
            local derived = logQuest(2, 0, true)
            logQuest(3, 0)
            logQuest(4, -1, true)
            Questie.db.profile.showUntrackedTurnInIcons = false

            option.set(nil, true)

            assert.is_true(Questie.db.profile.showUntrackedTurnInIcons)
            assert.spy(MapIconVisibility.ShowQuestIcons).was.called(1)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called(2)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, complete)
            assert.spy(QuestieQuest.PopulateObjectiveNotes).was.called_with(QuestieQuest, derived)
        end)

        it("removes the tooltips of untracked completed quests, derived completion included", function()
            logQuest(1, 1)
            logQuest(2, 0, true)
            logQuest(3, 0)
            logQuest(4, -1, true)

            option.set(nil, false)

            assert.is_false(Questie.db.profile.showUntrackedTurnInIcons)
            assert.spy(MapIconVisibility.HideQuestIcons).was.called(1)
            assert.spy(QuestieTooltips.RemoveQuest).was.called(2)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 1)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, 2)
        end)

        it("keeps the tooltips of tracked completed quests when turned off", function()
            QuestieQuest.ShouldShowQuestNotes = function() return true end
            logQuest(1, 1)

            option.set(nil, false)

            assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
        end)

        it("keeps the tooltips a newer enable restored when a disable resumes late", function()
            logQuest(1, 1)
            -- The option was turned on again while this disable callback was suspended in HideQuestIcons
            MapIconVisibility.HideQuestIcons = spy.new(function()
                Questie.db.profile.showUntrackedTurnInIcons = true
            end)

            option.set(nil, false)

            assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
        end)
    end)
end)
