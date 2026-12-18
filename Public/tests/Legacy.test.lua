dofile("setupTests.lua")

describe("Legacy addon imports", function()
    local loader, public, oldLoader, oldTooltip
    local quests, cache, tips, layout, pins

    before_each(function()
        oldLoader, oldTooltip = _G.QuestieLoader, _G.GameTooltip
        _G.QuestieLoader = nil
        _G.GameTooltip = {}
        local addon = {}
        assert(loadfile("Modules/Libs/QuestieLoader.lua"))("Questie", addon)
        loader = addon.QuestieLoader
        quests = loader:CreateModule("QuestieQuest")
        cache = loader:CreateModule("QuestLogCache")
        tips = loader:CreateModule("MapIconTooltip")
        layout = loader:CreateModule("TooltipLayout")
        pins = loader:CreateModule("HBDPins")
        quests.IsQuestTracked = function(_, id) return id == 42 end
        quests.ToggleNotes = function() end
        layout.Render = function() end
        tips.gamepadTooltip = {}
        tips.ShowOnTooltip = spy.new(function() end)
        assert(loadfile("Public/Legacy.lua"))("Questie", addon)
        loader.PublishCompatibilityLoader()
        public = _G.QuestieLoader
    end)

    after_each(function()
        _G.QuestieLoader, _G.GameTooltip = oldLoader, oldTooltip
    end)

    it("isolates replacements from Questie, registry lookups and other callers", function()
        for name, field in pairs({
            QuestieQuest = "IsQuestTracked", QuestLogCache = "TryGetQuest",
            MapIconTooltip = "ShowOnTooltip", TooltipLayout = false,
        }) do
            local view = public:ImportModule(name)
            assert.is_nil(public._modules[name])
            if field then
                assert.is_function(view[field])
                assert.are_same({[field] = view[field]}, view)
            else
                assert.are_same({}, view)
            end
            local original = view[field or "Render"]
            public._modules[name] = {private = {}}
            view[field or "Render"] = function() error("replaced") end
            assert.are_equal(original, public:ImportModule(name)[field or "Render"])
        end
        assert.is_true(public:ImportModule("QuestieQuest"):IsQuestTracked(42))
        assert.is_true(quests:IsQuestTracked(42))
        assert.are_not_equal(tips.ShowOnTooltip, public:ImportModule("MapIconTooltip").ShowOnTooltip)
        assert.are_not_equal(cache.TryGetQuest, public:ImportModule("QuestLogCache").TryGetQuest)
    end)

    it("copies only display fields and preserves sparse objective indices", function()
        local row = {text = "Item: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false, raw_finished = false}
        local accepted = {title = "Collect Items", isComplete = 0, objectives = {[2] = row}, numRows = 2}
        cache.TryGetQuest = function(id) if id == 42 then return accepted end end
        local get = public:ImportModule("QuestLogCache").TryGetQuest
        assert.is_nil(get(7))
        local copy = get(42)
        assert.are_same({
            title = "Collect Items", isComplete = 0,
            objectives = {[2] = {text = "Item: 2/5", type = "item", numFulfilled = 2, numRequired = 5, finished = false}},
        }, copy)

        copy.title = "Edited"
        copy.objectives[2].finished = true
        copy.objectives[2] = nil
        assert.are_equal("Collect Items", get(42).title)
        assert.is_false(get(42).objectives[2].finished)
        assert.is_false(row.finished)
    end)

    describe("world map hover", function()
        local show, icon, other

        before_each(function()
            icon, other = {}, {}
            pins.IsWorldMapIconRegistered = function(ref, frame)
                return ref == Questie and (frame == icon or frame == other)
            end
            show = public:ImportModule("MapIconTooltip").ShowOnTooltip
        end)

        it("passes a separate cluster to each supported tooltip", function()
            local cluster = {icon, other}
            local shown = {}
            tips.ShowOnTooltip = function(primary, tooltip, owner, icons)
                assert.are_equal(icon, primary)
                assert.is_nil(owner)
                shown[tooltip] = icons
            end
            show(icon, GameTooltip, nil, cluster)
            show(icon, tips.gamepadTooltip, nil, cluster)
            cluster[2] = {}
            assert.are_equal(other, shown[GameTooltip][2])
            assert.are_equal(other, shown[tips.gamepadTooltip][2])
        end)

        it("rejects foreign owners, targets, primary icons and clusters before rendering", function()
            show(icon, GameTooltip, {}, {icon})
            show(icon, {}, nil, {icon})
            show({}, GameTooltip, nil, {icon})
            show(icon, GameTooltip, nil, {icon, {}})
            show(icon, GameTooltip, nil, false)
            tips.gamepadTooltip = nil
            show(icon, nil, nil, {icon})
            assert.spy(tips.ShowOnTooltip).was.not_called()
        end)
    end)
end)
