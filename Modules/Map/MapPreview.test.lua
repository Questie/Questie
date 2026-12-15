dofile("setupTests.lua")

describe("MapPreview", function()
    ---@type MapPreview
    local MapPreview
    local QuestieFrame, QuestieMap, savedError, hovered, ended, frames
    ---@type table<table, table> Each minimap icon grown, with the holder of its mark
    local marked

    ---Registers an icon among quest 42's frames, by its frame name, as QuestieMap does.
    local function Icon(name, data, fields)
        local icon = fields or {}
        icon.data = data
        frames[name] = icon
        return icon
    end

    before_each(function()
        hovered, ended, frames, marked = {}, {}, {}, {}
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestieMap.GetFramesForQuest = function(_, questId) return questId == 42 and frames or {} end
        QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
        QuestieFrame.ApplyHoverHighlights = function(icon) hovered[icon] = icon.data end
        QuestieFrame.ResetHoverHighlights = function(icon, data) ended[#ended + 1] = {icon = icon, data = data} end
        local IconHighlight = QuestieLoader:ImportModule("IconHighlight")
        IconHighlight.Mark = function(icon, holder) marked[icon] = holder end
        IconHighlight.Unmark = function(icon, holder)
            if marked[icon] == holder then marked[icon] = nil end
        end
        savedError = Questie.Error
        dofile("Modules/Map/MapPreview.lua")
        MapPreview = QuestieLoader:ImportModule("MapPreview")
    end)

    after_each(function()
        Questie.Error = savedError
    end)

    it("hovers each world map icon of the objective and grows its minimap icons until it ends, each hover ending with its data", function()
        local first = Icon("QuestieFrame1", {Id = 42, Type = "monster", ObjectiveIndex = 1})
        local second = Icon("QuestieFrame2", {Id = 42, Type = "item", ObjectiveIndex = 1})
        local secondData = second.data
        Icon("QuestieFrame3", {Id = 42, Type = "monster", ObjectiveIndex = 2})
        local minimapIcon = Icon("QuestieFrame4", {Id = 42, Type = "monster", ObjectiveIndex = 1}, {miniMapIcon = true})
        Icon("QuestieFrame5", {Id = 42, Type = "monster", ObjectiveIndex = 1}, {hidden = true})
        Icon("QuestieFrame6", {Id = 42, Type = "complete"})
        Icon("QuestieFrame7", nil) -- Pooled.
        Icon("QuestieFrame8", {Id = 99, Type = "monster", ObjectiveIndex = 1}) -- Handed out to another quest.

        local preview = MapPreview.Start(42, 1)
        assert.are.same({[first] = first.data, [second] = secondData}, hovered)
        -- Only grown: a minimap hover would show the features' previews a second time.
        assert.are.same({[minimapIcon] = preview}, marked)

        -- The pool hands an icon out for other data before the preview ends.
        second.data = {}
        MapPreview.End(preview)
        assert.are.equal(2, #ended)
        local endedData = {}
        for _, hover in ipairs(ended) do endedData[hover.icon] = hover.data end
        assert.are.same({[first] = first.data, [second] = secondData}, endedData)
        assert.are.same({}, marked)

        -- Ending it again ends nothing more.
        MapPreview.End(preview)
        assert.are.equal(2, #ended)
    end)

    it("previews the whole quest without an objective: every objective and its turn-in, on both maps", function()
        local first = Icon("QuestieFrame1", {Id = 42, Type = "monster", ObjectiveIndex = 1})
        local other = Icon("QuestieFrame2", {Id = 42, Type = "event", ObjectiveIndex = 2})
        Icon("QuestieFrame3", {Id = 42, Type = "available"})
        local turnIn = Icon("QuestieFrame4", {Id = 42, Type = "complete"})
        local minimapTurnIn = Icon("QuestieFrame5", {Id = 42, Type = "complete"}, {miniMapIcon = true})

        local preview = MapPreview.Start(42)

        assert.are.same({[first] = first.data, [other] = other.data, [turnIn] = turnIn.data}, hovered)
        assert.are.same({[minimapTurnIn] = preview}, marked)
        -- A quest without icons hovers nothing.
        assert.are.same({}, MapPreview.Start(7).hovers)
    end)

    it("tells each listener as a preview starts and ends, and reports a failing one once", function()
        local heard = {}
        Questie.Error = spy.new(function() end)
        MapPreview.Subscribe(function() error("broken feature") end)
        MapPreview.Subscribe(function(questId, objectiveIndex, previewing) heard[#heard + 1] = {questId, objectiveIndex, previewing} end)

        local objectivePreview = MapPreview.Start(42, 3)
        local questPreview = MapPreview.Start(42)
        MapPreview.End(objectivePreview)
        MapPreview.End(questPreview)

        assert.are.same({{42, 3, true}, {42, nil, true}, {42, 3, false}, {42, nil, false}}, heard)
        assert.spy(Questie.Error).was.called(1)
    end)
end)
