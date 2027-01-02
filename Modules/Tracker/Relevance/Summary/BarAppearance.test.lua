dofile("setupTests.lua")
dofile("Modules/Tracker/Relevance/Summary/BarAppearance.lua")
---@type BarAppearance
local BarAppearance = QuestieLoader:ImportModule("BarAppearance")

describe("BarAppearance", function()
    local original
    before_each(function()
        original = Questie.db.profile.trackerRowsProto
        Questie.db.profile.trackerRowsProto = nil
    end)

    after_each(function()
        Questie.db.profile.trackerRowsProto = original
    end)

    it("defaults to a 70% divider at 80% opacity and full-length rows at 75% opacity", function()
        local appearance = BarAppearance.Get()
        assert.are.equal(-7, appearance.headerOffset)
        assert.are.equal(18, appearance.offset)
        assert.are.equal(0.7, appearance.dividerLength)
        assert.are.equal(0.8, appearance.headerAlpha)
        assert.are.equal(1, appearance.length)
        assert.are.equal(0.75, appearance.alpha)
    end)

    it("keeps the divider above the quests when opening the summary", function()
        local appearance = BarAppearance.Get()
        assert.are.equal("above", appearance.dividerPosition)
        assert.are.equal("above", appearance.expandedDividerPosition)
        assert.are.equal(5, appearance.maxDots)
        assert.are.equal(10, appearance.maxRows)
    end)

    it("uses the current profile and keeps the collapse control available for older prototypes", function()
        Questie.db.profile.trackerRowsProto = {expandedDividerPosition = "none", barOffset = -12}
        assert.are.equal("above", BarAppearance.Get().expandedDividerPosition)
        assert.are.equal(-12, BarAppearance.Get().barOffset)
        assert.are.equal("none", Questie.db.profile.trackerRowsProto.expandedDividerPosition)

        Questie.db.profile.trackerRowsProto = {expandedDividerPosition = "below"}
        assert.are.equal("below", BarAppearance.Get().expandedDividerPosition)
    end)
end)
