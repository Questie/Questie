dofile("setupTests.lua")

describe("Available quests by starter", function()
    local api = Questie.API
    local tooltips = QuestieLoader:ImportModule("QuestieTooltips")
    local db = QuestieLoader:ImportModule("QuestieDB")

    before_each(function()
        QuestieLoader:ImportModule("SecretUnitTooltipCache").Invalidate = function() end
        dofile("Modules/Tooltips/Tooltip.lua")
        dofile("Public/GetAvailableQuests.lua")
        api.isReady = true
    end)

    it("returns nil before initialization, even for invalid IDs", function()
        api.isReady = false
        assert.is_nil(api.GetAvailableQuestsForNpc())
        assert.is_nil(api.GetAvailableQuestsForObject("31"))
    end)

    it("requires positive integer IDs once ready", function()
        for _, id in ipairs({"31", false, 0, -1, 1.5, math.huge, 0 / 0}) do
            assert.has_error(function() api.GetAvailableQuestsForNpc(id) end,
                "Questie.API.GetAvailableQuestsForNpc: npcId must be a positive integer")
            assert.has_error(function() api.GetAvailableQuestsForObject(id) end,
                "Questie.API.GetAvailableQuestsForObject: objectId must be a positive integer")
        end
    end)

    it("separates NPCs and objects with the same ID and includes their quest-starting drops without tooltip display", function()
        Questie.db.profile.showQuestsInNpcTooltip = false
        Questie.db.profile.enableTooltips = false
        Questie.db.profile.availableIconLimit = 0
        db.GetNPC = function() return {id = 31, name = "Bandit"} end
        db.GetObject = function() return {id = 31, name = "Chest"} end
        db.GetItem = function() return {npcDrops = {31}, objectDrops = {31}} end
        dofile("Modules/Quest/AvailableQuests/AvailableQuests.lua")
        local available = QuestieLoader:ImportModule("AvailableQuests")
        available.DrawAvailableQuest({Id = 42, Starts = {NPC = {31}}})
        available.DrawAvailableQuest({Id = 23, Starts = {GameObject = {31}}})
        available.DrawAvailableQuest({Id = 17, Starts = {Item = {99}}})

        assert.are_same({17, 42}, api.GetAvailableQuestsForNpc(31))
        assert.are_same({17, 23}, api.GetAvailableQuestsForObject(31))
        assert.are_same({}, api.GetAvailableQuestsForObject(99))
    end)

    it("returns each starter once, excluding objectives and turn-ins", function()
        tooltips:RegisterQuestStartTooltip(17, "Bandit", 31, "m_31", "NPC")
        tooltips:RegisterQuestStartTooltip(17, "Bandit Leader", 31, "m_31", "itemFromMonster")
        tooltips:RegisterQuestStartTooltip(18, "Bandit", 31, "m_31", "Finisher")
        tooltips:RegisterObjectiveTooltip(19, "m_31", {Index = 1})

        assert.are_same({17}, api.GetAvailableQuestsForNpc(31))
    end)

    it("isolates caller edits and reflects the removal of a starter on the next query", function()
        db.GetQuest = function() return nil end
        tooltips:RegisterQuestStartTooltip(17, "Poster", 31, "o_31", "Object")
        local ids = api.GetAvailableQuestsForObject(31)
        ids[1] = 999
        assert.are_same({17}, api.GetAvailableQuestsForObject(31))

        tooltips:RemoveQuest(17)
        assert.are_same({}, api.GetAvailableQuestsForObject(31))
        assert.are_same({999}, ids)
    end)
end)
