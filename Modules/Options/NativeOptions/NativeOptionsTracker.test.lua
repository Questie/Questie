dofile("setupTests.lua")
local stub = require("luassert.stub")

describe("native tracker options", function()
    local originals
    local QuestieOptionsEngine, tracker, compat, visibility, trackerUtils
    local isVoiceOverLoadedStub, isSpokenLoadedStub

    -- Addon checks use static visibility. Sort and debug controls recheck their conditions on the same tab.
    local function LoadTab()
        dofile("Modules/Options/NativeOptions/NativeOptionsTracker.lua")
        return QuestieOptionsEngine.tabs.tracker:Initialize().items
    end

    before_each(function()
        originals = {
            LibStub = _G.LibStub,
            QuestLogExFrame = _G.QuestLogExFrame,
            ClassicQuestLog = _G.ClassicQuestLog,
            QuestLogFrame = _G.QuestLogFrame,
            QuestMapFrame = _G.QuestMapFrame,
        }
        _G.QuestLogExFrame = nil
        _G.ClassicQuestLog = nil
        _G.QuestLogFrame = nil
        _G.QuestMapFrame = {IsShown = function() return true end}
        _G.LibStub = function() return {HashTable = function() return {} end} end
        Questie.db = {profile = {}, char = {}}
        QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
        QuestieOptionsEngine.tabs = {}
        tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.Update = spy.new(function() end)
        tracker.UpdateFormatting = spy.new(function() end)
        compat = QuestieLoader:ImportModule("QuestieCompat")
        compat.QuestLog_Update = spy.new(function() end)
        visibility = QuestieLoader:ImportModule("CommsVisibility")
        visibility.ScheduleSnapshot = spy.new(function() end)
        trackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        trackerUtils.IsTomTomAvailable = function() return false end
        trackerUtils.IsVoiceOverLoaded = trackerUtils.IsVoiceOverLoaded or function() end
        trackerUtils.IsSpokenLoaded = trackerUtils.IsSpokenLoaded or function() end
        isVoiceOverLoadedStub = stub(trackerUtils, "IsVoiceOverLoaded", function() return false end)
        isSpokenLoadedStub = stub(trackerUtils, "IsSpokenLoaded", function() return false end)
        dofile("Modules/Tracker/Relevance/Summary/BarAppearance.lua")
        dofile("Modules/Options/NativeOptions/TrackerBarPrototype.lua")
        dofile("Modules/Tracker/TrackerShortcuts.lua")
        dofile("Localization/l10n.lua")
        -- The sort panes use the real sort definitions to decide which controls to show.
        dofile("Modules/Tracker/Sorter/QuestSort.lua")
        dofile("Modules/Tracker/Sorter/ZoneSort.lua")
        dofile("Modules/Tracker/Relevance/RelevanceSort.lua")
    end)

    after_each(function()
        isVoiceOverLoadedStub:revert()
        isSpokenLoadedStub:revert()
        _G.LibStub = originals.LibStub
        _G.QuestLogExFrame = originals.QuestLogExFrame
        _G.ClassicQuestLog = originals.ClassicQuestLog
        _G.QuestLogFrame = originals.QuestLogFrame
        _G.QuestMapFrame = originals.QuestMapFrame
    end)

    it("shows TomTom integration options only while TomTom is available", function()
        trackerUtils.IsTomTomAvailable = function() return false end
        assert.is_false(LoadTab().group_quests.items.group_shortcuts.items.setTomTom.visible)

        trackerUtils.IsTomTomAvailable = function() return true end

        assert.is_true(LoadTab().group_quests.items.group_shortcuts.items.setTomTom.visible)
    end)

    it("should show the follow super tracking option only when super tracking is supported", function()
        local isSuperTrackingSupportedStub = stub(compat, "IsSuperTrackingSupported", function() return false end)
        local visibleWithoutSupport = LoadTab().followSuperTracking.visible
        isSuperTrackingSupportedStub.invokes(function() return true end)
        local visibleWithSupport = LoadTab().followSuperTracking.visible
        isSuperTrackingSupportedStub:revert()

        assert.is_false(visibleWithoutSupport)
        assert.is_true(visibleWithSupport)
    end)

    it("should change the follow super tracking setting", function()
        Questie.db.profile.trackerFollowSuperTracking = false
        local followSuperTracking = LoadTab().followSuperTracking

        followSuperTracking.set(nil, true)

        assert.is_true(followSuperTracking.get())
        assert.is_true(Questie.db.profile.trackerFollowSuperTracking)
    end)

    it("should keep the follow super tracking option enabled while the tracker is disabled", function()
        Questie.db.profile.trackerEnabled = false

        local followSuperTracking = LoadTab().followSuperTracking

        assert.is_nil(followSuperTracking.enabled)
    end)

    it("should show the sticky VoiceOver frame option only when VoiceOver is used", function()
        assert.is_false(LoadTab().group_tracker_window.items.stickyVoiceOverFrame.visible)

        isVoiceOverLoadedStub.returns(true)

        assert.is_true(LoadTab().group_tracker_window.items.stickyVoiceOverFrame.visible)
    end)

    it("should show the play buttons option only when VoiceOver or Spoken is used", function()
        assert.is_false(LoadTab().group_tracker_window.items.showPlayButtons.visible)

        isSpokenLoadedStub.returns(true)

        assert.is_true(LoadTab().group_tracker_window.items.showPlayButtons.visible)
    end)

    it("should show the play buttons option when only VoiceOver is used", function()
        isVoiceOverLoadedStub.returns(true)

        assert.is_true(LoadTab().group_tracker_window.items.showPlayButtons.visible)
    end)

    it("should change the play buttons setting and update the tracker", function()
        Questie.db.profile.trackerShowPlayButtons = true
        local showPlayButtons = LoadTab().group_tracker_window.items.showPlayButtons

        showPlayButtons.set(nil, false)

        assert.is_false(showPlayButtons.get())
        assert.is_false(Questie.db.profile.trackerShowPlayButtons)
        assert.spy(tracker.Update).was.called_with(tracker)
    end)

    it("offers compact rows by default and switches to horizontal dots without a reload", function()
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        Questie.db.profile = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load().profile
        local appearance = LoadTab().group_sorting.items.zoneSortPane.items.distantQuestStyle

        assert.are.same({"rows", "dots"}, appearance.sortOrder)
        assert.are.equal("rows", appearance.get())
        for _, style in ipairs(appearance.sortOrder) do
            assert.is_string(appearance.options()[style])
        end
        appearance.set("dots")
        assert.are.equal("dots", Questie.db.profile.trackerDistantQuestStyle)
        assert.spy(tracker.Update).was.called(1)
    end)

    it("offers summaries, appearance and ordering without enabling debug", function()
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        Questie.db.profile = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load().profile
        local tab = LoadTab()
        local sorting = tab.group_sorting.items.zoneSortPane.items

        assert.is_false(sorting.summarizeDistantQuests.shown())
        sorting.zoneSort.set("relevance")

        assert.is_true(sorting.summarizeDistantQuests.shown())
        assert.is_true(sorting.summarizeDistantQuests.get())
        assert.is_true(sorting.distantQuestStyle.shown())
        assert.is_true(sorting.behindBarOrder.shown())
        assert.is_false(tab.group_rows_prototype.shown())
    end)

    it("restores the selected style, order and tuning when summaries are re-enabled in debug", function()
        dofile("Modules/Tracker/TrackerLayout.lua")
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        Questie.db.profile = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load().profile
        Questie.db.profile.debugEnabled = true
        local tab = LoadTab()
        local sorting = tab.group_sorting.items.zoneSortPane.items
        local panel = tab.group_rows_prototype

        assert.is_false(panel.shown())
        sorting.zoneSort.set("relevance")
        assert.is_true(panel.shown())
        assert.are.equal(7.5, panel.items.firstRowGap.get())
        sorting.distantQuestStyle.set("dots")
        assert.are.equal(0, panel.items.firstRowGap.get())
        sorting.behindBarOrder.set("questSort")
        panel.items.firstRowGap.set(nil, 5)
        sorting.summarizeDistantQuests.set(nil, false)
        assert.is_false(panel.shown())
        assert.is_true(sorting.summarizeDistantQuests.shown())
        assert.is_false(sorting.distantQuestStyle.shown())
        assert.is_false(sorting.behindBarOrder.shown())
        assert.are.equal("relevance", sorting.zoneSort.get())
        sorting.summarizeDistantQuests.set(nil, true)
        assert.is_true(panel.shown())
        assert.are.equal("dots", sorting.distantQuestStyle.get())
        assert.are.equal("questSort", sorting.behindBarOrder.get())
        assert.are.equal(5, panel.items.firstRowGap.get())
    end)

    describe("tracker sorting", function()
        local fakeUI

        after_each(function()
            if fakeUI then
                fakeUI.Restore()
                fakeUI = nil
            end
        end)

        ---@return table<string, table> items The sort settings of both panes, by key
        local function _SortItems()
            local sorting = LoadTab().group_sorting.items
            local items = {}
            for _, pane in ipairs({sorting.zoneSortPane, sorting.questSortPane}) do
                for key, item in pairs(pane.items) do
                    items[key] = item
                end
            end
            return items
        end

        local sortSettings = {
            {item = "zoneSort", setting = "trackerZoneSort", value = "proximity", set = function(item, value) item.set(value) end},
            {item = "zoneSortReversed", setting = "trackerZoneSortReversed", value = true, set = function(item, value) item.set(nil, value) end},
            {item = "questSort", setting = "trackerQuestSort", value = "complete", set = function(item, value) item.set(value) end},
            {item = "questSortReversed", setting = "trackerQuestSortReversed", value = true, set = function(item, value) item.set(nil, value) end},
        }
        for _, sortSetting in ipairs(sortSettings) do
            it("should change the " .. sortSetting.setting .. " setting and update the tracker", function()
                local item = _SortItems()[sortSetting.item]

                sortSetting.set(item, sortSetting.value)

                assert.are.equal(sortSetting.value, item.get())
                assert.are.equal(sortSetting.value, Questie.db.profile[sortSetting.setting])
                assert.spy(tracker.Update).was.called_with(tracker)
            end)
        end

        local function _CountKeys(tbl)
            local count = 0
            for _ in pairs(tbl) do
                count = count + 1
            end
            return count
        end

        it("should offer only sorts the tracker knows, plus no zone sort, and show each of them", function()
            local QuestSort = QuestieLoader:ImportModule("QuestSort")
            local ZoneSort = QuestieLoader:ImportModule("ZoneSort")
            local items = _SortItems()

            -- The dropdown only shows options that are listed in sortOrder
            assert.are.same({"none", "alphabetical", "level", "proximity", "relevance"}, items.zoneSort.sortOrder)
            assert.are.equal(5, _CountKeys(items.zoneSort.options()))
            for _, sortName in ipairs(items.zoneSort.sortOrder) do
                assert.is_string(items.zoneSort.options()[sortName])
                if sortName ~= "none" then
                    assert.is_table(ZoneSort.Get(sortName, false))
                end
            end
            assert.is_nil(ZoneSort.Get("none", false))

            assert.are.same({"level", "complete", "latest", "proximity", "proximitySteady"}, items.questSort.sortOrder)
            assert.are.equal(5, _CountKeys(items.questSort.options()))
            for _, sortName in ipairs(items.questSort.sortOrder) do
                assert.is_string(items.questSort.options()[sortName])
                assert.is_table(QuestSort.Get(sortName, false))
            end
        end)

        it("should offer every sort the tracker knows", function()
            local items = _SortItems()

            local function _Offers(item, sortName)
                for _, offeredName in ipairs(item.sortOrder) do
                    if offeredName == sortName then
                        return true
                    end
                end
                return false
            end

            for _, sortName in ipairs(QuestieLoader:ImportModule("ZoneSort").GetNames()) do
                assert.is_true(_Offers(items.zoneSort, sortName), "zone sort " .. sortName .. " is missing from the dropdown")
            end
            for _, sortName in ipairs(QuestieLoader:ImportModule("QuestSort").GetNames()) do
                assert.is_true(_Offers(items.questSort, sortName), "quest sort " .. sortName .. " is missing from the dropdown")
            end
        end)

        it("should select an offered sort by default", function()
            dofile("Modules/Options/QuestieOptionsDefaults.lua")
            local defaults = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load().profile
            local items = _SortItems()

            assert.is_string(items.zoneSort.options()[defaults.trackerZoneSort])
            assert.is_string(items.questSort.options()[defaults.trackerQuestSort])
            assert.is_false(defaults.trackerZoneSortReversed)
            assert.is_false(defaults.trackerQuestSortReversed)
        end)

        it("should lay the zone sort and the quest sort out side by side, the zone sort on the left", function()
            fakeUI = dofile("cli/testData/options/FakeUI.lua").Install()
            dofile("Modules/Options/QuestieOptionsUtils.lua")
            dofile("Modules/Options/QuestieOptionsControls.lua")
            dofile("Modules/Libs/utf8.lua")
            dofile("Modules/Options/QuestieOptionsLayout.lua")
            local QuestieOptionsLayout = QuestieLoader:ImportModule("QuestieOptionsLayout")
            local sorting = LoadTab().group_sorting.items
            local panes = {}

            local area = QuestieOptionsLayout.Build(CreateFrame("Frame", nil, UIParent), sorting, 585, 2, function(control)
                if control.itemData.items == sorting.zoneSortPane.items then panes.zone = control end
                if control.itemData.items == sorting.questSortPane.items then panes.quest = control end
            end)
            QuestieOptionsLayout.Place(area)

            local zonePoint, questPoint = panes.zone.points[#panes.zone.points], panes.quest.points[#panes.quest.points]
            assert.are.equal(zonePoint[5], questPoint[5])
            -- The zone pane ends before the quest pane begins
            assert.is_true(zonePoint[4] + panes.zone:GetWidth() < questPoint[4])
        end)

        it("should only offer to reverse a sort that has a reversed order", function()
            Questie.db.profile.trackerZoneSort = "none"
            Questie.db.profile.trackerQuestSort = "level"
            local items = _SortItems()

            assert.is_false(items.zoneSortReversed.shown())
            assert.is_true(items.questSortReversed.shown())

            Questie.db.profile.trackerZoneSort = "relevance"
            assert.is_false(items.zoneSortReversed.shown())

            Questie.db.profile.trackerZoneSort = "alphabetical"

            assert.is_true(items.zoneSortReversed.shown())
        end)

        it("only offers distant quest controls for By Relevance", function()
            local items = _SortItems()

            Questie.db.profile.trackerSummarizeDistantQuests = true
            for zoneSort, isShown in pairs({relevance = true, alphabetical = false, none = false}) do
                Questie.db.profile.trackerZoneSort = zoneSort

                assert.are.equal(isShown, items.summarizeDistantQuests.shown(), zoneSort)
                assert.are.equal(isShown, items.behindBarOrder.shown(), zoneSort)
                assert.are.equal(isShown, items.distantQuestStyle.shown(), zoneSort)
            end
        end)

        it("should save the order behind the bar and update the tracker", function()
            local setting = _SortItems().behindBarOrder

            setting.set("questSort")

            assert.are.equal("questSort", Questie.db.profile.trackerDistantQuestOrder)
            assert.are.equal("questSort", setting.get())
            assert.spy(tracker.Update).was.called_with(tracker)
            for _, order in ipairs(setting.sortOrder) do
                assert.is_string(setting.options()[order])
            end
        end)

        it("should disable the sort settings while the tracker is off", function()
            Questie.db.profile.trackerEnabled = false
            local items = _SortItems()

            for key, item in pairs(items) do
                assert.is_false(item.enabled(), key)
            end
        end)
    end)

    it("should change the share quest shortcut", function()
        local shareQuest = LoadTab().group_quests.items.group_shortcuts.items.shareQuest

        shareQuest.set("altleft")

        assert.are_same("altleft", shareQuest.get())
        assert.are_same("altleft", Questie.db.profile.trackerbindShareQuest)
    end)

    it("offers a chain diagram shortcut without taking a saved click", function()
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        Questie.db.profile = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load().profile
        local shortcuts = LoadTab().group_quests.items.group_shortcuts.items
        local diagram = shortcuts.showChainDiagram
        assert.are_same("disabled", diagram.get())
        Questie.db.profile.trackerbindOpenQuestLog = "altleft"
        assert.are_same("altleft", shortcuts.openQuestLog.get())
        assert.are_same("disabled", diagram.get())
        assert.are_same("disabled", Questie.db.profile.trackerbindShowChainDiagram)

        diagram.set("altright")
        assert.are_same("Show chain diagram", diagram.title)
        assert.are_same("altright", diagram.get())
        assert.are_same("ctrlleft", Questie.db.profile.trackerbindSetTomTom)
        assert.are_same("altleft", Questie.db.profile.trackerbindOpenQuestLog)
    end)

    it("disables the diagram shortcut control while preserving its saved binding with the default tracker", function()
        local quests = LoadTab().group_quests
        local shortcuts = quests.items.group_shortcuts
        local diagram = shortcuts.items.showChainDiagram
        diagram.set("right")
        Questie.db.profile.trackerEnabled = false
        assert.is_false(quests.enabled())
        assert.is_false(shortcuts.enabled())
        assert.is_false(diagram.enabled())
        assert.are.equal("right", diagram.get())
        Questie.db.profile.trackerEnabled = true
        assert.is_true(diagram.enabled())
        assert.are.equal("right", diagram.get())
    end)

    it("disables the other action when a shortcut dropdown takes its click", function()
        local shortcutDropdowns = {
            openQuestLog = "trackerbindOpenQuestLog",
            untrackQuest = "trackerbindUntrack",
            shareQuest = "trackerbindShareQuest",
            setTomTom = "trackerbindSetTomTom",
            showChainDiagram = "trackerbindShowChainDiagram",
        }
        local items = LoadTab().group_quests.items.group_shortcuts.items

        for dropdown, setting in pairs(shortcutDropdowns) do
            for _, otherSetting in pairs(shortcutDropdowns) do
                Questie.db.profile[otherSetting] = otherSetting == setting and "disabled" or "altright"
            end

            items[dropdown].set("altright")

            for _, otherSetting in pairs(shortcutDropdowns) do
                assert.are_same(otherSetting == setting and "altright" or "disabled", Questie.db.profile[otherSetting], dropdown)
            end
        end
    end)

    it("updates the tracker and publishes visibility when only the modern log exists", function()
        LoadTab().group_quests.items.autoTrackQuests.set(nil, true)

        assert.is_true(Questie.db.profile.autoTrackQuests)
        assert.are.same({}, Questie.db.char.TrackedQuests)
        assert.spy(tracker.Update).was.called_with(tracker)
        assert.spy(visibility.ScheduleSnapshot).was.called_with(visibility, "AUTO_TRACK_QUESTS")
        assert.spy(compat.QuestLog_Update).was.not_called()
    end)

    it("limits the tracker to the current zone when enabled", function()
        local option = LoadTab().group_quests.items.showOnlyCurrentZoneQuests

        option.set(nil, true)

        assert.is_true(Questie.db.profile.trackerShowOnlyCurrentZoneQuests)
        assert.is_true(option.get())
        assert.spy(tracker.Update).was.called_with(tracker)
    end)

    it("offers Slug outlines after the plain ones and passes the chosen flags to the tracker", function()
        dofile("Localization/l10n.lua")
        dofile("Localization/Translations/Options/Tracker.lua")
        local l10n = QuestieLoader:ImportModule("l10n")
        local option = LoadTab().group_fonts.items.fontOutline
        l10n:SetUILocale("enUS")
        local englishLabels = option.options()
        l10n:SetUILocale("deDE")
        local germanLabels = option.options()
        l10n:SetUILocale("enUS")

        assert.are.same({"", "OUTLINE", "OUTLINE, SLUG", "THICKOUTLINE, SLUG"}, option.sortOrder)
        assert.are.equal("Slug Outline", englishLabels["OUTLINE, SLUG"])
        assert.are.equal("Slug Thick Outline", englishLabels["THICKOUTLINE, SLUG"])
        assert.are.equal("Slug-Kontur", germanLabels["OUTLINE, SLUG"])
        assert.are.equal("Dicke Slug-Kontur", germanLabels["THICKOUTLINE, SLUG"])

        option.set("THICKOUTLINE, SLUG")

        assert.are.equal("THICKOUTLINE, SLUG", Questie.db.profile.trackerFontOutline)
        assert.are.equal("THICKOUTLINE, SLUG", option.get())
        assert.spy(tracker.Update).was.called_with(tracker)
    end)

    -- Quest-log checks skip unchanged quests, so this setting must request the quest lines itself.
    it("lays out the tracker when always showing it expands a minimized tracker", function()
        Questie.db.char.isTrackerExpanded = false

        LoadTab().group_tracker_window.items.group_header.items.alwaysShowTracker.set(nil, true)

        assert.is_true(Questie.db.char.isTrackerExpanded)
        assert.spy(tracker.Update).was.called_with(tracker)
        assert.spy(tracker.UpdateFormatting).was.called_with(tracker)
    end)

    -- The sliders call the setter with userInput during a drag, and without it when the drag ended.
    describe("tracker size ratios", function()
        local TrackerBaseFrame

        before_each(function()
            TrackerBaseFrame = QuestieLoader:ImportModule("TrackerBaseFrame")
            Questie.db.profile = {
                TrackerHeight = 0,
                TrackerWidth = 0,
                trackerBackdropEnabled = false,
                currentBackdropEnabled = false,
                trackerBorderEnabled = false,
                currentBorderEnabled = false,
                trackerBackdropFader = true,
                currentBackdropFader = true,
            }
        end)

        for key, profileKey in pairs({trackerHeightRatio = "trackerHeightRatio", trackerWidthRatio = "trackerWidthRatio"}) do
            it("should show the sizing backdrop while dragging " .. key, function()
                LoadTab().group_tracker_window.items[key].set(nil, 50, true)

                assert.are.equal(0.5, Questie.db.profile[profileKey])
                assert.is_true(TrackerBaseFrame.isSizing)
                assert.is_true(Questie.db.profile.trackerBackdropEnabled)
                assert.is_true(Questie.db.profile.trackerBorderEnabled)
                assert.is_false(Questie.db.profile.trackerBackdropFader)
            end)

            it("should restore the user's backdrop when dragging " .. key .. " ended", function()
                local option = LoadTab().group_tracker_window.items[key]
                option.set(nil, 50, true)

                option.set(nil, 50, false)

                assert.is_false(TrackerBaseFrame.isSizing)
                assert.is_false(Questie.db.profile.trackerBackdropEnabled)
                assert.is_false(Questie.db.profile.trackerBorderEnabled)
                assert.is_true(Questie.db.profile.trackerBackdropFader)
            end)
        end
    end)
end)
