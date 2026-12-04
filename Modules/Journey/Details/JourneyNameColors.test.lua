dofile("setupTests.lua")

describe("JourneyNameColors", function()
    ---@type JourneyNameColors
    local JourneyNameColors
    local npcs, items, originals

    ---@param name string
    ---@return table color Like Blizzard's colors, which wrap text in their color code
    local function Color(name)
        return {WrapTextInColorCode = function(_, text) return "<" .. name .. ">" .. text end}
    end

    before_each(function()
        originals = {}
        for _, key in ipairs({"RED_FONT_COLOR", "GREEN_FONT_COLOR", "YELLOW_FONT_COLOR", "NORMAL_FONT_COLOR", "ITEM_QUALITY_COLORS", "Item"}) do
            originals[key] = _G[key]
        end
        _G.RED_FONT_COLOR, _G.GREEN_FONT_COLOR, _G.YELLOW_FONT_COLOR = Color("red"), Color("green"), Color("yellow")
        _G.NORMAL_FONT_COLOR = Color("gold")
        _G.ITEM_QUALITY_COLORS = {[1] = {color = Color("white")}, [4] = {color = Color("epic")}}

        npcs, items = {}, {}
        QuestieLoader:ImportModule("QuestieDB").QueryNPCSingle = function(id, key)
            return npcs[id] and npcs[id][key]
        end
        QuestieLoader:ImportModule("QuestieCompat").GetItemInfo = function(id)
            if items[id] then return "Item", "link", items[id] end
        end
        QuestieLoader:ImportModule("QuestiePlayer").faction = "Alliance"

        dofile("Modules/Journey/Details/JourneyNameColors.lua")
        JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
    end)

    after_each(function()
        for key, value in pairs(originals) do
            _G[key] = value
        end
    end)

    describe("an NPC", function()
        it("should be red when it is hostile to both factions", function()
            npcs[1] = {factionID = 14}

            assert.are.equal("<red>Kobold", JourneyNameColors.Npc(1, "Kobold"))
        end)

        it("should be green when it belongs to the faction of the player, and red for the other faction", function()
            npcs[1], npcs[2] = {factionID = 12, friendlyToFaction = "A"}, {factionID = 29, friendlyToFaction = "H"}

            assert.are.equal("<green>Guard", JourneyNameColors.Npc(1, "Guard"))
            assert.are.equal("<red>Grunt", JourneyNameColors.Npc(2, "Grunt"))

            QuestieLoader:ImportModule("QuestiePlayer").faction = "Horde"
            assert.are.equal("<red>Guard", JourneyNameColors.Npc(1, "Guard"))
            assert.are.equal("<green>Grunt", JourneyNameColors.Npc(2, "Grunt"))
        end)

        it("should be yellow when it is friendly to both factions, unless it is friendly to everyone", function()
            npcs[1] = {factionID = 189, friendlyToFaction = "AH"} -- A boar
            npcs[2] = {factionID = 120, friendlyToFaction = "AH"} -- Booty Bay
            npcs[3] = {factionID = 35, friendlyToFaction = "AH"}

            assert.are.equal("<yellow>Stonetusk Boar", JourneyNameColors.Npc(1, "Stonetusk Boar"))
            assert.are.equal("<yellow>Baron Revilgaz", JourneyNameColors.Npc(2, "Baron Revilgaz"))
            assert.are.equal("<green>Greatfather Winter", JourneyNameColors.Npc(3, "Greatfather Winter"))
        end)
    end)

    it("should show objects in gold, like other names", function()
        assert.are.equal("<gold>Chest", JourneyNameColors.Object("Chest"))
    end)

    describe("an item", function()
        it("should be in the color of its quality", function()
            items[1], items[2] = 4, 1

            assert.are.equal("<epic>Thunderfury", JourneyNameColors.Item(1, "Thunderfury"))
            assert.are.equal("<white>Linen Cloth", JourneyNameColors.Item(2, "Linen Cloth"))
        end)

        it("should be as it is while the client doesn't know it yet", function()
            assert.are.equal("Unknown", JourneyNameColors.Item(3, "Unknown"))
        end)

        describe("that the client doesn't know yet", function()
            ---@type table<ItemId, fun()> What waits for the client, like Blizzard's ItemMixin keeps it
            local waiting
            local requests

            before_each(function()
                waiting, requests = {}, 0
                _G.Item = {CreateFromItemID = function(_, itemId)
                    return {
                        IsItemEmpty = function() return itemId == 404 end,
                        ContinueOnItemLoad = function(_, callback)
                            requests = requests + 1
                            waiting[itemId] = callback
                        end,
                    }
                end}
            end)

            it("should call back once the client knows it, to be shown again in its color", function()
                local loaded = 0
                JourneyNameColors.Item(3, "Unknown", function() loaded = loaded + 1 end)
                assert.are.equal(0, loaded)

                items[3] = 4
                waiting[3]()

                assert.are.equal(1, loaded)
                assert.are.equal("<epic>Unknown", JourneyNameColors.Item(3, "Unknown"))
            end)

            -- A list that is drawn again asks again for each item that is still loading
            it("should ask the client once, and call back each that waits once", function()
                local redraws, refreshes = 0, 0
                local function Redraw() redraws = redraws + 1 end
                JourneyNameColors.Item(3, "Unknown", Redraw)
                JourneyNameColors.Item(3, "Unknown", Redraw)
                JourneyNameColors.Item(3, "Unknown", function() refreshes = refreshes + 1 end)

                items[3] = 4
                waiting[3]()

                assert.are_same({1, 1, 1}, {requests, redraws, refreshes})
            end)

            -- ContinueOnItemLoad raises an error for those
            it("should not wait for an item the client doesn't have at all", function()
                JourneyNameColors.Item(404, "Removed", function() error("called back") end)

                assert.are.equal(0, requests)
            end)

            it("should not wait for one it knows already", function()
                items[1] = 4

                JourneyNameColors.Item(1, "Thunderfury", function() error("called back") end)

                assert.are.equal(0, requests)
            end)
        end)
    end)
end)
