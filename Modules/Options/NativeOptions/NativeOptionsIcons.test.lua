dofile("setupTests.lua")

describe("native icon options", function()
    local QuestieQuest, QuestieTooltips, MapIconVisibility
    local option, minimapOptions, loggedQuests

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
        minimapOptions = groups.minimap_settings_group.items
    end)

    describe("show only quest icons on the minimap", function()
        it("is enabled only when Questie minimap icons are enabled", function()
            local questOnly = minimapOptions.minimapQuestIconsOnly
            assert.is_true(minimapOptions.enableMiniMapToggle.order < questOnly.order)
            assert.is_true(questOnly.order < minimapOptions.alwaysGlowMinimap.order)

            Questie.db.profile.enableMiniMapIcons = false
            assert.is_false(questOnly.enabled())
            Questie.db.profile.enableMiniMapIcons = true
            assert.is_true(questOnly.enabled())
            Questie.db.profile.enabled = false
            assert.is_false(questOnly.enabled())
        end)

        it("stores the setting and refreshes only manual minimap icons", function()
            MapIconVisibility.HideManualIcons = spy.new(function() end)
            MapIconVisibility.ShowManualIcons = spy.new(function() end)
            local questOnly = minimapOptions.minimapQuestIconsOnly

            questOnly.set(nil, true)
            assert.is_true(questOnly.get())
            assert.spy(MapIconVisibility.HideManualIcons).was.called_with(true)

            questOnly.set(nil, false)
            assert.is_false(questOnly.get())
            assert.spy(MapIconVisibility.ShowManualIcons).was.called_with(true)
            assert.spy(MapIconVisibility.ShowQuestIcons).was.not_called()
            assert.spy(MapIconVisibility.HideQuestIcons).was.not_called()
        end)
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
