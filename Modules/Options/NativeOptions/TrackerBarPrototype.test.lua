dofile("setupTests.lua")

describe("TrackerBarPrototype", function()
    local engine, tracker, panel, tuning
    ---@type BarAppearance
    local BarAppearance

    before_each(function()
        dofile("Localization/l10n.lua")
        dofile("Modules/Options/QuestieOptionsDefaults.lua")
        dofile("Modules/Tracker/Relevance/RelevanceSort.lua")
        dofile("Modules/Tracker/Relevance/Summary/BarAppearance.lua")
        dofile("Modules/Options/NativeOptions/TrackerBarPrototype.lua")
        BarAppearance = QuestieLoader:ImportModule("BarAppearance")
        engine = QuestieLoader:ImportModule("QuestieOptionsEngine")
        tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.Update = spy.new(function() end)

        local defaults = QuestieLoader:ImportModule("QuestieOptionsDefaults"):Load().profile
        -- AceDB gives each profile a copy. Editing or resetting it must leave the baseline intact.
        Questie.db.profile = {
            trackerZoneSort = "relevance",
            trackerSummarizeDistantQuests = true,
            debugEnabled = true,
            trackerDistantQuestStyle = defaults.trackerDistantQuestStyle,
            trackerRowsProto = CopyTable(defaults.trackerRowsProto),
        }
        panel = QuestieLoader:ImportModule("TrackerBarPrototype").GetOptions()
        tuning = panel.items
    end)

    it("keeps the saved layout when debug hides the tuning controls", function()
        assert.is_true(panel.shown())
        tuning.rowsMaxRows.set(nil, 3)

        Questie.db.profile.debugEnabled = false
        assert.is_false(panel.shown())
        assert.are.equal(3, BarAppearance.Get().maxRows)

        Questie.db.profile.debugEnabled = true
        assert.is_true(panel.shown())
        assert.are.equal(3, tuning.rowsMaxRows.get())
    end)

    it("edits the current profile even when the window was built for a different one", function()
        local first = Questie.db.profile
        local second = {
            trackerZoneSort = "relevance", trackerSummarizeDistantQuests = true, debugEnabled = false,
            trackerDistantQuestStyle = "dots", trackerRowsProto = {dotRowGap = 2},
        }
        Questie.db.profile = second
        assert.is_false(panel.shown())
        second.debugEnabled = true
        assert.is_true(panel.shown())
        assert.are.equal(2, tuning.firstRowGap.get())
        tuning.firstRowGap.set(nil, 6)
        assert.are.equal(6, BarAppearance.Get().dotRowGap)
        Questie.db.profile = first
        assert.are.equal(7.5, tuning.firstRowGap.get())
        assert.are.equal(0, BarAppearance.Get().dotRowGap)
    end)

    it("switches between compact rows and dots without losing the prototype adjustments", function()
        assert.are.equal(-27, tuning.barOffset.get())
        assert.are.equal(18, tuning.rowsOffset.get())
        assert.are.equal("above", tuning.dividerPosition.get())
        assert.is_true(tuning.rowsGap.shown())
        assert.is_false(tuning.dotSpacing.shown())
        tuning.rowsGap.set(nil, 5)
        tuning.dividerPosition.set("below")
        Questie.db.profile.trackerDistantQuestStyle = "dots"

        assert.is_false(tuning.rowsGap.shown())
        assert.is_true(tuning.dotSpacing.shown())
        assert.are.equal(3, tuning.dotSpacing.get())
        assert.are.equal("below", tuning.dividerPosition.get())
        tuning.dotSpacing.set(nil, 7)
        Questie.db.profile.trackerDistantQuestStyle = "rows"
        assert.are.equal(5, tuning.rowsGap.get())
        assert.spy(tracker.Update).was.called(3)
    end)

    it("lets a dot layout change the limit without changing the compact row limit", function()
        local limit = tuning.maxDots
        assert.is_false(limit.shown())
        Questie.db.profile.trackerDistantQuestStyle = "dots"
        assert.is_true(limit.shown())
        assert.are.same({1, 8, 1}, {limit.min, limit.max, limit.step})
        limit.set(nil, 2)
        assert.are.equal(2, BarAppearance.Get().maxDots)
        assert.are.equal(10, tuning.rowsMaxRows.get())
        assert.spy(tracker.Update).was.called(1)
    end)

    it("keeps the compact header, quest rows and horizontal dots independently positioned", function()
        assert.is_true(tuning.headerOffset.shown())
        assert.is_false(tuning.barOffset.shown())
        assert.are.equal(-7, tuning.headerOffset.get())

        tuning.headerOffset.set(nil, 6)
        assert.are.equal(18, tuning.rowsOffset.get())
        tuning.rowsOffset.set(nil, 12)
        assert.are.equal(6, tuning.headerOffset.get())

        Questie.db.profile.trackerDistantQuestStyle = "dots"
        assert.is_false(tuning.headerOffset.shown())
        assert.is_true(tuning.barOffset.shown())
        assert.are.equal(-27, tuning.barOffset.get())
        tuning.barOffset.set(nil, -12)
        Questie.db.profile.trackerDistantQuestStyle = "rows"
        assert.are.equal(6, tuning.headerOffset.get())
        assert.are.equal(12, tuning.rowsOffset.get())
        assert.spy(tracker.Update).was.called(3)
    end)

    it("adjusts the divider and row lengths separately for compact rows", function()
        assert.is_true(tuning.dividerLength.shown())
        assert.are.equal(0.7, tuning.dividerLength.get())
        assert.are.equal(1, tuning.rowsLength.get())
        tuning.dividerLength.set(nil, 0.6)
        assert.are.equal(1, tuning.rowsLength.get())
        tuning.rowsLength.set(nil, 0.9)
        assert.are.equal(0.6, tuning.dividerLength.get())
        assert.spy(tracker.Update).was.called(2)

        Questie.db.profile.trackerDistantQuestStyle = "dots"
        assert.is_false(tuning.dividerLength.shown())
        assert.is_false(tuning.rowsLength.shown())
    end)

    it("adjusts header opacity independently of the rows and keeps it when switching to dots", function()
        local header = tuning.headerOpacity
        assert.are.equal(0.8, header.get())
        assert.is_true(header.isPercent)
        assert.are.same({0.1, 1, 0.05}, {header.min, header.max, header.step})

        header.set(nil, 0.4)
        assert.are.equal(0.75, tuning.rowsOpacity.get())
        tuning.rowsOpacity.set(nil, 0.65)
        Questie.db.profile.trackerDistantQuestStyle = "dots"

        assert.are.equal(0.4, header.get())
        assert.are.equal(0.4, BarAppearance.Get().headerAlpha)
        assert.spy(tracker.Update).was.called(2)
    end)

    it("keeps a separate gap below the divider for each appearance", function()
        local gap = tuning.firstRowGap

        assert.is_true(gap.shown())
        assert.are.equal(7.5, gap.get())
        gap.set(nil, 4)
        assert.are.equal(4, gap.get())
        assert.are.equal(3, tuning.rowsGap.get())
        assert.spy(tracker.Update).was.called(1)
        Questie.db.profile.trackerDistantQuestStyle = "dots"
        assert.is_true(gap.shown())
        assert.are.equal(0, gap.get())
        gap.set(nil, 5.5)
        assert.spy(tracker.Update).was.called(2)
        assert.are.equal(3, tuning.dotSpacing.get())
        Questie.db.profile.trackerDistantQuestStyle = "rows"
        assert.are.equal(4, gap.get())
        Questie.db.profile.trackerDistantQuestStyle = "dots"
        assert.are.equal(5.5, gap.get())

        tuning.dividerPosition.set("below")
        assert.is_false(gap.shown())
        tuning.dividerPosition.set("none")
        assert.is_false(gap.shown())
        Questie.db.profile.trackerDistantQuestStyle = "rows"
        assert.is_false(gap.shown())
    end)

    it("only allows hiding the collapsed divider and keeps the expanded minus with its divider", function()
        assert.are.same({"above", "below", "none"}, tuning.dividerPosition.sortOrder)
        assert.are.same({"above", "below"}, tuning.expandedDividerPosition.sortOrder)
        assert.is_nil(tuning.expandedDividerPosition.options().none)
        assert.is_nil(tuning.collapseButtonPosition)
        assert.are.equal("above", tuning.expandedDividerPosition.get())

        tuning.dividerPosition.set("none")
        tuning.expandedDividerPosition.set("below")
        assert.are.equal("none", tuning.dividerPosition.get())
        assert.are.equal("below", tuning.expandedDividerPosition.get())
        assert.spy(tracker.Update).was.called(2)
    end)

    it("resets the prototype controls while keeping the selected appearance", function()
        Questie.db.profile.trackerDistantQuestStyle = "dots"
        Questie.db.profile.trackerRowsProto.dotSpacing = 8
        Questie.db.profile.trackerRowsProto.maxDots = 7
        Questie.db.profile.trackerRowsProto.dividerPosition = "below"
        Questie.db.profile.trackerRowsProto.expandedDividerPosition = "below"
        Questie.db.profile.trackerRowsProto.alpha = 0.4
        Questie.db.profile.trackerRowsProto.headerAlpha = 0.6
        Questie.db.profile.trackerRowsProto.offset = 9
        Questie.db.profile.trackerRowsProto.headerOffset = -4
        Questie.db.profile.trackerRowsProto.style = "pill"
        engine.RefreshStates = spy.new(function() end)

        tuning.rowsReset.func()

        assert.are.equal("dots", Questie.db.profile.trackerDistantQuestStyle)
        assert.is_nil(Questie.db.profile.trackerRowsProto.style)
        assert.are.equal(5, tuning.maxDots.get())
        assert.are.equal(3, tuning.dotSpacing.get())
        assert.are.equal("above", tuning.dividerPosition.get())
        assert.are.equal("above", tuning.expandedDividerPosition.get())
        assert.are.equal(0.75, tuning.rowsOpacity.get())
        assert.are.equal(0.8, tuning.headerOpacity.get())
        assert.are.equal(18, tuning.rowsOffset.get())
        assert.are.equal(-7, tuning.headerOffset.get())
        assert.are.equal(3, BarAppearance.Get().dotSpacing)
        assert.spy(engine.RefreshStates).was.called(1)
        assert.spy(tracker.Update).was.called(1)
        tuning.dotSpacing.set(nil, 6)
        assert.are.equal(3, BarAppearance.DEFAULTS.dotSpacing)
    end)
end)
