dofile("setupTests.lua")

describe("objective rendering presets", function()
    local engine, utils, quest, expansions, defaults
    local originals
    local nativeObjectives

    before_each(function()
        engine = QuestieLoader:ImportModule("QuestieOptionsEngine")
        utils = QuestieLoader:ImportModule("QuestieOptionsUtils")
        quest = QuestieLoader:ImportModule("QuestieQuest")
        expansions = QuestieLoader:ImportModule("Expansions")
        originals = {
            db = Questie.db,
            icons = Questie.icons,
            SetIcons = Questie.SetIcons,
            engineTabs = engine.tabs,
            DetermineTheme = utils.DetermineTheme,
            ExecuteTheme = utils.ExecuteTheme,
            SmoothReset = quest.SmoothReset,
            expansion = expansions.Current,
            GetCVar = _G.GetCVar,
            SetCVar = _G.SetCVar,
            WorldMapQuestShowObjectives = _G.WorldMapQuestShowObjectives,
        }
        dofile("Localization/l10n.lua")
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        defaults = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load()
        Questie.db = defaults
        Questie.icons = {
            slay = "slay", loot = "loot", event = "event", object = "object",
            talk = "talk", interact = "interact", node = "node", complete = "complete",
        }
        Questie.SetIcons = spy.new(function() end)
        quest.SmoothReset = spy.new(function() end)
        engine.tabs = {}
        nativeObjectives = "1"
        _G.GetCVar = function() return nativeObjectives end
        _G.SetCVar = spy.new(function(_, value) nativeObjectives = value end)
        _G.WorldMapQuestShowObjectives = nil
        expansions.Current = expansions.Wotlk
        dofile("Modules/Options/NativeOptions/NativeOptionsIcons.lua")
    end)

    after_each(function()
        Questie.db = originals.db
        Questie.icons = originals.icons
        Questie.SetIcons = originals.SetIcons
        engine.tabs = originals.engineTabs
        utils.DetermineTheme = originals.DetermineTheme
        utils.ExecuteTheme = originals.ExecuteTheme
        quest.SmoothReset = originals.SmoothReset
        expansions.Current = originals.expansion
        _G.GetCVar = originals.GetCVar
        _G.SetCVar = originals.SetCVar
        _G.WorldMapQuestShowObjectives = originals.WorldMapQuestShowObjectives
    end)

    it("leaves new profiles on ordinary Questie objectives", function()
        assert.is_false(defaults.profile.enableQuestiePolygons)
        assert.are_same("questie", defaults.profile.iconTheme)
    end)

    it("selects generated map areas without changing minimap visibility", function()
        Questie.db.profile.enableObjectives = false
        Questie.db.profile.enableMiniMapIcons = false

        utils.ExecuteTheme(nil, "polygon")

        assert.is_true(Questie.db.profile.enableQuestiePolygons)
        assert.is_true(Questie.db.profile.enableObjectives)
        assert.is_false(Questie.db.profile.enableMiniMapIcons)
        assert.are_same("polygon", Questie.db.profile.iconTheme)
        assert.are_same("slay", Questie.db.profile.ICON_SLAY)
        assert.are_same("loot", Questie.db.profile.ICON_LOOT)
        assert.are_same("0", nativeObjectives)
        assert.spy(_G.SetCVar).was.called_with("questPOI", "0")
        assert.spy(Questie.SetIcons).was.called_with(Questie)
        assert.spy(quest.SmoothReset).was.called_with(quest)
    end)

    it("allows the polygon preset on clients without native quest POIs", function()
        nativeObjectives = nil

        utils.ExecuteTheme(nil, "polygon")

        assert.is_true(Questie.db.profile.enableQuestiePolygons)
        assert.spy(_G.SetCVar).was.not_called()
        assert.spy(quest.SmoothReset).was.called_with(quest)
    end)

    it("keeps polygon mode selected after an icon preference changes", function()
        utils.ExecuteTheme(nil, "polygon")
        Questie.db.profile.ICON_SLAY = "custom-icon"
        Questie.db.profile.alwaysGlowMap = false

        utils.DetermineTheme()

        assert.are_same("polygon", Questie.db.profile.iconTheme)
        assert.is_true(Questie.db.profile.enableQuestiePolygons)
    end)

    local otherPresets = {
        {name = "Questie", value = "questie", objectives = true, native = "0"},
        {name = "pfQuest", value = "pfquest", objectives = true, native = "0"},
        {name = "Blizzard", value = "blizzard", objectives = false, native = "1"},
    }
    for _, preset in ipairs(otherPresets) do
        it("disables polygons and resets drawing when selecting " .. preset.name, function()
            Questie.db.profile.enableQuestiePolygons = true

            utils.ExecuteTheme(nil, preset.value)

            assert.is_false(Questie.db.profile.enableQuestiePolygons)
            assert.are_same(preset.objectives, Questie.db.profile.enableObjectives)
            assert.are_same(preset.native, nativeObjectives)
            assert.are_same(preset.value, Questie.db.profile.iconTheme)
            assert.spy(quest.SmoothReset).was.called_with(quest)
        end)
    end

    it("leaves polygon mode for Custom without overwriting customized icons", function()
        Questie.db.profile.enableQuestiePolygons = true
        Questie.db.profile.ICON_SLAY = "custom-icon"

        utils.ExecuteTheme(nil, "custom")

        assert.is_false(Questie.db.profile.enableQuestiePolygons)
        assert.are_same("custom-icon", Questie.db.profile.ICON_SLAY)
        assert.are_same("1", nativeObjectives)
        assert.spy(quest.SmoothReset).was.called_with(quest)
    end)

    it("does not redraw when selecting Custom outside polygon mode", function()
        utils.ExecuteTheme(nil, "custom")

        assert.is_false(Questie.db.profile.enableQuestiePolygons)
        assert.spy(quest.SmoothReset).was.not_called()
    end)

    describe("icons tab", function()
        local function _IconOptions()
            return engine.tabs.icons:Initialize().items.icon_options_group.items
        end

        it("offers Questie blobs in Era options without offering Blizzard objectives", function()
            expansions.Current = expansions.Era
            local picker = _IconOptions().iconThemePicker

            assert.are_same("|TInterface\\Addons\\Questie\\Icons\\blobs\\BlobPOI.png:14|t Questie blobs", picker.options().polygon)
            assert.is_nil(picker.options().blizzard)
            assert.are_same({"questie", "polygon", "pfquest", "custom"}, picker.sortOrder())
        end)

        it("keeps existing themes alongside Questie blobs on WotLK and later", function()
            local picker = _IconOptions().iconThemePicker

            assert.are_same("|TInterface\\Addons\\Questie\\Icons\\blobs\\BlobPOI.png:14|t Questie blobs", picker.options().polygon)
            assert.are_same({"questie", "polygon", "blizzard", "pfquest", "custom"}, picker.sortOrder())
        end)
    end)
end)

describe("native icon options", function()
    local QuestieQuest, QuestieTooltips, MapIconVisibility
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
