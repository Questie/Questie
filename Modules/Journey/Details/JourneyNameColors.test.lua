dofile("setupTests.lua")

describe("JourneyNameColors", function()
    ---@type JourneyNameColors
    local JourneyNameColors
    local npcs, items, itemNames, originals

    ---@param name string
    ---@return table color Like Blizzard's colors, which wrap text in their color code
    local function Color(name)
        return {WrapTextInColorCode = function(_, text) return "<" .. name .. ">" .. text end}
    end

    before_each(function()
        originals = {}
        for _, key in ipairs({"RED_FONT_COLOR", "GREEN_FONT_COLOR", "YELLOW_FONT_COLOR", "NORMAL_FONT_COLOR", "ITEM_QUALITY_COLORS", "Item", "C_Timer", "CreateFrame", "CallErrorHandler"}) do
            originals[key] = {value = _G[key]} -- Wrapped, so the ones that aren't set are set back to nil as well
        end
        _G.RED_FONT_COLOR, _G.GREEN_FONT_COLOR, _G.YELLOW_FONT_COLOR = Color("red"), Color("green"), Color("yellow")
        _G.NORMAL_FONT_COLOR = Color("gold")
        _G.ITEM_QUALITY_COLORS = {[1] = {color = Color("white")}, [4] = {color = Color("epic")}}

        npcs, items, itemNames = {}, {}, {}
        QuestieLoader:ImportModule("QuestieDB").QueryNPCSingle = function(id, key)
            return npcs[id] and npcs[id][key]
        end
        QuestieLoader:ImportModule("QuestieCompat").GetItemInfo = function(id)
            if items[id] then return itemNames[id], "link", items[id] end
        end
        QuestieLoader:ImportModule("QuestiePlayer").faction = "Alliance"

        dofile("Modules/Journey/Details/JourneyNameColors.lua")
        JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
    end)

    after_each(function()
        for key, original in pairs(originals) do
            _G[key] = original.value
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

        it("should have the name of the client instead of the untranslated one of the database", function()
            items[1], itemNames[1] = 4, "Trueno furioso"

            assert.are.equal("<epic>Trueno furioso", JourneyNameColors.Item(1, "Thunderfury"))
        end)

        it("should be as it is while the client doesn't know it yet", function()
            assert.are.equal("Unknown", JourneyNameColors.Item(3, "Unknown"))
        end)

        describe("that the client doesn't know yet", function()
            ---@type table<ItemId, fun()> What waits for the client, like Blizzard's ItemMixin keeps it
            local waiting
            local requests
            ---@type fun()[] What C_Timer.After runs on the next frame
            local nextFrame
            ---@type table The frame that listens for what the client sends
            local listener

            ---Like the client, after the frame in which the items arrived
            local function RunNextFrame()
                local due = nextFrame
                nextFrame = {}
                for _, callback in ipairs(due) do callback() end
            end

            ---@param itemId ItemId
            local function Load(itemId)
                items[itemId] = 4
                local callback = waiting[itemId]
                waiting[itemId] = nil
                callback()
            end

            before_each(function()
                waiting, requests, nextFrame, listener = {}, 0, {}, nil
                _G.Item = {CreateFromItemID = function(_, itemId)
                    return {
                        IsItemEmpty = function() return itemId == 404 end,
                        ContinueOnItemLoad = function(_, callback)
                            requests = requests + 1
                            waiting[itemId] = callback
                        end,
                    }
                end}
                _G.C_Timer = {After = function(_, callback) table.insert(nextFrame, callback) end}
                _G.CreateFrame = function()
                    listener = {RegisterEvent = function(self, event) self.event = event end, SetScript = function(self, _, onEvent) self.OnEvent = onEvent end}
                    return listener
                end
            end)

            it("should call back once the client knows it, to be shown again in its color", function()
                local loaded = 0
                JourneyNameColors.Item(3, "Unknown", function() loaded = loaded + 1 end)

                Load(3)
                assert.are.equal(0, loaded)
                RunNextFrame()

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

                Load(3)
                RunNextFrame()

                assert.are_same({1, 1, 1}, {requests, redraws, refreshes})
            end)

            -- Otherwise a page with many of them is shown again once for each, while they arrive together
            it("should call back each that waits once for all the items that arrived in the same frame", function()
                local refreshes = 0
                local function Refresh() refreshes = refreshes + 1 end
                JourneyNameColors.Item(3, "Unknown", Refresh)
                JourneyNameColors.Item(5, "Also unknown", Refresh)

                Load(3)
                Load(5)
                RunNextFrame()

                assert.are.equal(1, refreshes)
            end)

            it("should call back the others when one of them fails, and say that it did", function()
                local reported, refreshes = {}, 0
                _G.CallErrorHandler = function(message) table.insert(reported, message) end
                JourneyNameColors.Item(3, "Unknown", function() error("a broken page") end)
                JourneyNameColors.Item(3, "Unknown", function() refreshes = refreshes + 1 end)

                Load(3)
                RunNextFrame()

                assert.are.equal(1, refreshes)
                assert.are.equal(1, #reported)
                assert.is_truthy(tostring(reported[1]):find("a broken page", 1, true))
            end)

            -- Like one of a later phase. Blizzard drops what waits for it without calling it.
            it("should ask the client again for an item it didn't send", function()
                JourneyNameColors.Item(3, "Unknown", function() end)
                assert.are.equal("ITEM_DATA_LOAD_RESULT", listener.event)

                listener.OnEvent(listener, "ITEM_DATA_LOAD_RESULT", 3, false)
                JourneyNameColors.Item(3, "Unknown", function() end)

                assert.are.equal(2, requests)
            end)

            it("should ask again for an item that it waited for before, when it is shown again", function()
                JourneyNameColors.Item(3, "Unknown", function() end)
                Load(3)
                RunNextFrame()
                items[3] = nil -- Its quality isn't known after all

                JourneyNameColors.Item(3, "Unknown", function() end)

                assert.are.equal(2, requests)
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
