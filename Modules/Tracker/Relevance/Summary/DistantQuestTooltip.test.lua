dofile("setupTests.lua")
dofile("Localization/l10n.lua")
dofile("Modules/Tracker/Relevance/Summary/DistantQuestTooltip.lua")

---@type DistantQuestTooltip
local DistantQuestTooltip = QuestieLoader:ImportModule("DistantQuestTooltip")
---@type QuestRelevance
local QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")

local match = require("luassert.match")

describe("DistantQuestTooltip", function()
    local line, tooltip, data, quests, acquire, saved
    before_each(function()
        saved = {
            width = _G.GetScreenWidth, icons = Questie.icons, getPlaces = QuestRelevance.GetPlaces, getZone = ZoneDB.GetZoneName,
            enabled = Questie.db.profile.trackerEnabled, tooltips = Questie.db.profile.enableTooltips,
        }
        Questie.db.profile.trackerEnabled, Questie.db.profile.enableTooltips = true, true
        _G.GetScreenWidth = function() return 1000 end
        Questie.icons = {complete = "turn-in"}
        local function _Visible() return true end
        line = {
            barGroupName = "Ironforge", bar = {kind = "rows", questIds = {8, 2}},
            IsVisible = _Visible, IsMouseOver = _Visible, GetCenter = function() return 900, 300 end,
        }
        tooltip = {}
        for _, name in ipairs({"SetOwner", "SetText", "AddLine", "AddDoubleLine", "ClearLines", "Show"}) do
            tooltip[name] = spy.new(function() end)
        end
        acquire = function() return tooltip end
        quests = {
            [8] = {Id = 8, places = {{405}}, source = "turnIn"},
            [2] = {Id = 2, places = {{3}, {3, 10}}, source = "objectives"},
        }
        data = {
            ---@param id QuestId
            GetQuest = function(id) return quests[id] end,
            ---@param quest TrackerQuest
            GetColoredQuestName = function(quest) return "Quest " .. quest.Id end,
        }
        ---@param quest table
        QuestRelevance.GetPlaces = spy.new(function(quest) return quest.places, quest.source end)
        ---@param id AreaId
        ZoneDB.GetZoneName = function(id) return ({[405] = "Desolace", [3] = "Badlands", [10] = "Duskwood"})[id] end
    end)

    after_each(function()
        Questie.db.profile.trackerEnabled, Questie.db.profile.enableTooltips = saved.enabled, saved.tooltips
        QuestRelevance.GetPlaces, ZoneDB.GetZoneName = saved.getPlaces, saved.getZone
        _G.GetScreenWidth, Questie.icons = saved.width, saved.icons
    end)

    it("keeps known destinations but never sends the player to a guess from the quest log header", function()
        line.GetCenter = function() return 100, 300 end
        quests[8].source = "fallback"
        quests[2].source, quests[2].places = "fallback", {{3}, {10}}
        DistantQuestTooltip.Show(line, acquire, data)
        assert.spy(tooltip.SetOwner).was.called_with(match._, match.is_ref(line), "ANCHOR_RIGHT", 8, 0)
        assert.are.equal("Unknown Zone", tooltip.AddDoubleLine.calls[2].vals[3])
        assert.are.equal("Badlands", tooltip.AddDoubleLine.calls[3].vals[3])
    end)

    it("keeps the same heading for one dot and only offers to collapse an expanded group", function()
        line.bar = {kind = "dots", questIds = {8}}
        DistantQuestTooltip.Show(line, acquire, data)
        assert.are.equal("Distant quests", tooltip.AddDoubleLine.calls[1].vals[2])
        line.bar.kind = "expanded"
        DistantQuestTooltip.Show(line, acquire, data)
        assert.spy(tooltip.SetText).was.called_with(match._, "Click to collapse distant quests")
        assert.spy(QuestRelevance.GetPlaces).was.called(1)
        assert.spy(tooltip.AddDoubleLine).was.called(2)
    end)

    it("counts additional zones once across several objectives", function()
        quests[2].places = {{3, 10}, {3, 405}, {405}}
        DistantQuestTooltip.Show(line, acquire, data)
        assert.are.equal("Badlands, Duskwood +1", tooltip.AddDoubleLine.calls[3].vals[3])
    end)

    it("limits the preview and skips removed quests while a redraw is pending", function()
        line.bar.questIds = {99}
        for id = 1, 10 do
            quests[id] = {Id = id, places = {{3}}, source = "objectives"}
            table.insert(line.bar.questIds, id)
        end
        DistantQuestTooltip.Show(line, acquire, data)
        assert.spy(tooltip.AddDoubleLine).was.called(9)
        assert.spy(QuestRelevance.GetPlaces).was.called(8)
        assert.spy(tooltip.AddLine).was.called_with(match._, "+2 more", 0.7, 0.7, 0.7)
    end)
end)
