dofile("setupTests.lua")

describe("DropAttempts", function()
    local DropAttempts
    local event
    local quest
    local item
    local corpse
    local registry
    local active
    local cached
    local changed
    local bags

    before_each(function()
        quest, item = 553, 3708
        corpse = "Creature-0-19-23-27-2249-000021"
        registry = {
            m_2249 = {{questId = quest, objective = {Id = item, Type = "item", Index = 1}}},
        }
        active = {[quest] = true}
        cached = {}
        bags = {}
        changed = spy.new(function() end)
        Questie.db.char = {}
        QuestieLoader:ImportModule("ActiveQuests").Get = function(id) return active[id] end
        QuestieLoader:ImportModule("QuestLogCache").TryGetQuest = function(id) return cached[id] end
        QuestieLoader:ImportModule("QuestieCompat").GetItemCount = function(id) return bags[id] or 0 end
        _G.CreateFrame = function()
            local registered = {}
            return {
                RegisterEvent = function(_, name) registered[name] = true end,
                SetScript = function(frame, _, handler)
                    event = function(name, ...)
                        if registered[name] then handler(frame, name, ...) end
                    end
                end,
            }
        end
        _G.GetServerTime = function() return 422050014 end
        _G.GetNumLootItems = function() return 0 end
        _G.issecretvalue = function(value) return value == "secret" end
        dofile("Modules/Tooltips/DropAttempts.lua")
        DropAttempts = QuestieLoader:ImportModule("DropAttempts")
        DropAttempts.Initialize(function(key) return registry[key] end, changed)
    end)

    it("formats the threshold for at least one drop", function()
        assert.are_same(" 0/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 1
    end)

    it("rounds the threshold up from the underlying rate", function()
        assert.are_same(" 0/2", DropAttempts.Format("m_2249", quest, item, 94.6)) -- spec 1
    end)

    it("needs only one attempt at exactly 95 percent", function()
        assert.are_same(" 0/1", DropAttempts.Format("m_2249", quest, item, 95)) -- spec 1
    end)

    it("omits a zero rate", function()
        assert.are_same("", DropAttempts.Format("m_2249", quest, item, 0)) -- spec 1
    end)

    it("omits attempts from an item tooltip", function()
        assert.are_same("", DropAttempts.Format("i_3708", quest, item, 6)) -- spec 1
    end)

    it("counts a corpse once across kill and loot signals", function()
        _G.GetNumLootItems = function() return 2 end
        _G.GetLootSourceInfo = function() return corpse, 1 end
        event("PARTY_KILL", "Player-19-307", corpse)
        event("LOOT_READY")
        event("LOOT_OPENED")
        assert.are_same(" 1/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 2
    end)

    it("counts a readable loot source when the kill GUID is restricted", function()
        _G.GetNumLootItems = function() return 1 end
        _G.GetLootSourceInfo = function() return "secret", 1, corpse, 1 end
        event("PARTY_KILL", "Player-19-307", "secret")
        event("LOOT_READY")
        assert.are_same(" 1/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 2
    end)

    it("invalidates cached tooltip text when an attempt is recorded", function()
        event("PARTY_KILL", "Player-19-307", corpse)
        assert.spy(changed).was.called(1) -- spec 2
    end)

    it("keeps the count and duplicate protection after a UI reload", function()
        event("PARTY_KILL", "Player-19-307", corpse)
        dofile("Modules/Tooltips/DropAttempts.lua")
        DropAttempts.Initialize(function(key) return registry[key] end, changed)
        event("PARTY_KILL", "Player-19-307", corpse)
        assert.are_same(" 1/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 2, 3
    end)

    it("keeps counts isolated by character, quest, source and item", function()
        event("PARTY_KILL", "Player-19-307", corpse)
        local other = {
            DropAttempts.Format("m_2248", quest, item, 6),
            DropAttempts.Format("m_2249", 573, item, 6),
            DropAttempts.Format("m_2249", quest, 3824, 6),
        }
        Questie.db.char = {}
        other[4] = DropAttempts.Format("m_2249", quest, item, 6)
        assert.are_same({" 0/49", " 0/49", " 0/49", " 0/49"}, other) -- spec 3
    end)

    it("skips completed or unaccepted objectives", function()
        active[quest] = nil
        event("PARTY_KILL", "Player-19-307", corpse)
        active[quest] = true
        cached[quest] = {objectives = {{finished = true}}}
        event("PARTY_KILL", "Player-19-307", "Creature-0-19-23-27-2249-000038")
        assert.are_same(" 0/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 3
    end)

    it("resets the count on a new quest acceptance", function()
        event("PARTY_KILL", "Player-19-307", corpse)
        event("QUEST_ACCEPTED", quest)
        assert.are_same(" 0/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 3
    end)

    it("resets the count when a quest leaves the log", function()
        event("PARTY_KILL", "Player-19-307", corpse)
        event("QUEST_REMOVED", quest, false)
        assert.are_same(" 0/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 3
    end)

    it("resets every source of the received item and preserves another item's attempts", function()
        local other = 3824
        registry.m_2248 = registry.m_2249
        registry.m_2249[2] = {questId = quest, objective = {Id = other, Type = "item", Index = 2}}
        event("PARTY_KILL", "Player-19-307", corpse)
        event("PARTY_KILL", "Player-19-307", "Creature-0-19-23-27-2248-000037")
        bags[item] = 4
        event("BAG_UPDATE_DELAYED")
        assert.are_same({" 0/49", " 0/49", " 1/49"}, {
            DropAttempts.Format("m_2249", quest, item, 6),
            DropAttempts.Format("m_2248", quest, item, 6),
            DropAttempts.Format("m_2249", quest, other, 6),
        }) -- spec 4
    end)

    it("resets after a drop even if a new kill precedes the bag event", function()
        event("PARTY_KILL", "Player-19-307", corpse)
        bags[item] = 3
        event("PARTY_KILL", "Player-19-307", "Creature-0-19-23-27-2249-000038")
        event("BAG_UPDATE_DELAYED")
        assert.are_same(" 1/49", DropAttempts.Format("m_2249", quest, item, 6)) -- spec 4
    end)

    it("allows a new drop to reset the series after a loss and a reload", function()
        bags[item] = 7
        event("PARTY_KILL", "Player-19-307", corpse)
        event("BAG_UPDATE_DELAYED")
        local before = DropAttempts.Format("m_2249", quest, item, 6)
        bags[item] = 6
        event("BAG_UPDATE_DELAYED")
        dofile("Modules/Tooltips/DropAttempts.lua")
        DropAttempts.Initialize(function(key) return registry[key] end, changed)
        local after = DropAttempts.Format("m_2249", quest, item, 6)
        bags[item] = 7
        event("BAG_UPDATE_DELAYED")
        assert.are_same({" 1/49", " 1/49", " 0/49"}, {
            before, after, DropAttempts.Format("m_2249", quest, item, 6),
        }) -- spec 5
    end)
end)
