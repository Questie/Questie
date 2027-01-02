dofile("setupTests.lua")

describe("QuestieCompat", function()
    ---@type QuestieDB
    local QuestieDB

    ---@type QuestieCompat
    local QuestieCompat

    before_each(function()
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")

        _G.C_GossipInfo = nil
        _G.GetGossipAvailableQuests = nil
        _G.GetGossipActiveQuests = nil

        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    describe("OpenWorldMap", function()
        local match = require("luassert.match")
        local originalCMap, originalInCombatLockdown, originalWorldMapFrame

        before_each(function()
            originalCMap, originalInCombatLockdown, originalWorldMapFrame = _G.C_Map, _G.InCombatLockdown, _G.WorldMapFrame
            _G.C_Map = {OpenWorldMap = spy.new(function() end)}
            _G.InCombatLockdown = function() return false end
        end)

        after_each(function()
            _G.C_Map, _G.InCombatLockdown, _G.WorldMapFrame = originalCMap, originalInCombatLockdown, originalWorldMapFrame
        end)

        it("should let the client open the map on the given zone", function()
            local opened = QuestieCompat.OpenWorldMap(1429)

            assert.spy(C_Map.OpenWorldMap).was.called_with(1429)
            assert.is_true(opened)
        end)

        it("should do nothing in combat", function()
            _G.InCombatLockdown = function() return true end

            local opened = QuestieCompat.OpenWorldMap(1429)

            assert.spy(C_Map.OpenWorldMap).was_not.called()
            assert.is_false(opened)
        end)

        it("should open and set the map itself when the client lacks C_Map.OpenWorldMap", function()
            _G.C_Map = {}
            _G.WorldMapFrame = {
                IsShown = function() return false end,
                Show = spy.new(function() end),
                SetMapID = spy.new(function() end),
            }

            local opened = QuestieCompat.OpenWorldMap(1429)

            assert.spy(WorldMapFrame.Show).was.called()
            assert.spy(WorldMapFrame.SetMapID).was.called_with(match.is_ref(WorldMapFrame), 1429)
            assert.is_true(opened)
        end)

        it("should only set the map when it is already open and the client lacks C_Map.OpenWorldMap", function()
            _G.C_Map = {}
            _G.WorldMapFrame = {
                IsShown = function() return true end,
                Show = spy.new(function() end),
                SetMapID = spy.new(function() end),
            }

            QuestieCompat.OpenWorldMap(1429)

            assert.spy(WorldMapFrame.Show).was_not.called()
            assert.spy(WorldMapFrame.SetMapID).was.called_with(match.is_ref(WorldMapFrame), 1429)
        end)

        it("should still set the map in combat when the client lacks C_Map.OpenWorldMap", function()
            _G.C_Map = {}
            _G.InCombatLockdown = function() return true end
            _G.WorldMapFrame = {
                IsShown = function() return true end,
                SetMapID = spy.new(function() end),
            }

            QuestieCompat.OpenWorldMap(1429)

            assert.spy(WorldMapFrame.SetMapID).was.called_with(match.is_ref(WorldMapFrame), 1429)
        end)
    end)

    describe("GetItemCooldown", function()
        local originalCContainer, originalCItem, originalGetItemCooldown

        before_each(function()
            originalCContainer, originalCItem, originalGetItemCooldown = _G.C_Container, _G.C_Item, _G.GetItemCooldown
            _G.C_Container = nil
            _G.GetItemCooldown = nil
        end)

        after_each(function()
            _G.C_Container, _G.C_Item, _G.GetItemCooldown = originalCContainer, originalCItem, originalGetItemCooldown
        end)

        it("should pass on C_Container's numeric enabled flag", function()
            _G.C_Container = {GetItemCooldown = spy.new(function() return 10, 30, 1 end)}
            _G.C_Item = {GetItemCooldown = spy.new(function() return 0, 0, false end)}

            assert.are.same({10, 30, 1}, {QuestieCompat.GetItemCooldown(123)})
            assert.spy(C_Container.GetItemCooldown).was.called_with(123)
            assert.spy(C_Item.GetItemCooldown).was.not_called()
        end)

        it("should turn C_Item's boolean enabled flag into C_Container's number", function()
            _G.C_Item = {GetItemCooldown = spy.new(function() return 10, 30, true end)}

            assert.are.same({10, 30, 1}, {QuestieCompat.GetItemCooldown(123)})
            assert.spy(C_Item.GetItemCooldown).was.called_with(123)
        end)

        it("should report a disabled C_Item cooldown timer as 0", function()
            _G.C_Item = {GetItemCooldown = function() return 0, 0, false end}

            assert.are.same({0, 0, 0}, {QuestieCompat.GetItemCooldown(123)})
        end)

        it("should fall back to the global API", function()
            _G.C_Item = nil
            _G.GetItemCooldown = spy.new(function() return 5, 15, 1 end)

            assert.are.same({5, 15, 1}, {QuestieCompat.GetItemCooldown(123)})
            assert.spy(GetItemCooldown).was.called_with(123)
        end)
    end)

    describe("IsItemLootable", function()
        local originalNumSlots, originalItemInfo

        before_each(function()
            originalNumSlots, originalItemInfo = QuestieCompat.GetContainerNumSlots, QuestieCompat.GetContainerItemInfo
            QuestieCompat.GetContainerNumSlots = function() return 2 end
        end)

        after_each(function()
            QuestieCompat.GetContainerNumSlots, QuestieCompat.GetContainerItemInfo = originalNumSlots, originalItemInfo
        end)

        it("should return true when the bag item is lootable", function()
            QuestieCompat.GetContainerItemInfo = function(_, slot)
                if slot == 2 then
                    return nil, 1, false, 1, false, true, nil, false, false, 1001
                end
            end

            assert.is_true(QuestieCompat.IsItemLootable(1001))
        end)

        it("should return false when the bag item is not lootable", function()
            QuestieCompat.GetContainerItemInfo = function(_, slot)
                if slot == 1 then
                    return nil, 1, false, 1, false, false, nil, false, false, 1002
                end
            end

            assert.is_false(QuestieCompat.IsItemLootable(1002))
        end)

        it("should not cache when the item is not in the bags", function()
            local inBag = false
            QuestieCompat.GetContainerItemInfo = function(_, slot)
                if inBag and slot == 1 then
                    return nil, 1, false, 1, false, true, nil, false, false, 1003
                end
            end

            assert.is_false(QuestieCompat.IsItemLootable(1003))
            inBag = true
            assert.is_true(QuestieCompat.IsItemLootable(1003))
        end)

        it("should not scan the bags again for a cached item", function()
            local getInfo = spy.new(function(_, slot)
                if slot == 1 then
                    return nil, 1, false, 1, false, true, nil, false, false, 1004
                end
            end)
            QuestieCompat.GetContainerItemInfo = getInfo

            QuestieCompat.IsItemLootable(1004)
            QuestieCompat.IsItemLootable(1004)

            assert.spy(getInfo).was.called(1)
        end)
    end)

    describe("IsQuestSequenced", function()
        local originalIsQuestSequenced

        before_each(function()
            originalIsQuestSequenced = _G.IsQuestSequenced
        end)

        after_each(function()
            _G.IsQuestSequenced = originalIsQuestSequenced
        end)

        it("forwards the quest ID and returns a positive native classification", function()
            local classify = spy.new(function() return true end)
            _G.IsQuestSequenced = function(questId) return classify(questId) end
            assert.is_true(QuestieCompat.IsQuestSequenced(93927))
            assert.spy(classify).was.called_with(93927)
        end)

        it("returns false for a negative classification", function()
            _G.IsQuestSequenced = function() return false end
            assert.is_false(QuestieCompat.IsQuestSequenced(93927))
        end)

        it("returns false when the client has no sequencing API", function()
            _G.IsQuestSequenced = nil
            assert.is_false(QuestieCompat.IsQuestSequenced(93927))
        end)
    end)

    describe("GetAvailableQuests", function()
        it("should error when no function is available", function()
            _G.C_GossipInfo = nil
            _G.GetGossipAvailableQuests = nil

            assert.has_error(function()
                QuestieCompat.GetAvailableQuests()
            end)
        end)

        it("should return an empty table when C_GossipInfo.GetAvailableQuests returns an empty table", function()
            _G.C_GossipInfo = {
                GetAvailableQuests = spy.new(function() return {} end)
            }

            local availableQuests = QuestieCompat.GetAvailableQuests()

            assert.are_same({}, availableQuests)
        end)

        it("should return values from C_GossipInfo.GetAvailableQuests", function()
            local expected = {
                {
                    title = "Test Quest",
                    questLevel = 1,
                    questID = 0,
                    isTrivial = false,
                    frequency = 1,
                    repeatable = false,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                },
                {
                    title = "Test Quest 2",
                    questLevel = 2,
                    questID = 0,
                    isTrivial = true,
                    frequency = 1,
                    repeatable = true,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                },
            }
            _G.C_GossipInfo = {
                GetAvailableQuests = spy.new(function() return expected end)
            }

            local availableQuests = QuestieCompat.GetAvailableQuests()

            assert.are_same(expected, availableQuests)
        end)

        it("should return an empty table when GetGossipAvailableQuests returns nil", function()
            _G.GetGossipAvailableQuests = spy.new(function() return nil end)

            local availableQuests = QuestieCompat.GetAvailableQuests()

            assert.are_same({}, availableQuests)
        end)

        it("should map return values from GetGossipAvailableQuests", function()
            _G.GetGossipAvailableQuests = spy.new(function() return
                "Test Quest", 1, false, 1, false, false, false, "Test Quest 2", 2, true, 1, true, false, false
            end)

            local availableQuests = QuestieCompat.GetAvailableQuests()

            assert.are_same({
                {
                    title = "Test Quest",
                    questLevel = 1,
                    questID = 0,
                    isTrivial = false,
                    frequency = 1,
                    repeatable = false,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                },
                {
                    title = "Test Quest 2",
                    questLevel = 2,
                    questID = 0,
                    isTrivial = true,
                    frequency = 1,
                    repeatable = true,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                },
            }, availableQuests)
        end)
    end)

    describe("GetActiveQuests", function()
        it("should error when no function is available", function()
            _G.C_GossipInfo = nil
            _G.GetGossipActiveQuests = nil

            assert.has_error(function()
                QuestieCompat.GetActiveQuests()
            end)
        end)

        it("should return an empty table when C_GossipInfo.GetActiveQuests returns an empty table", function()
            _G.C_GossipInfo = {
                GetActiveQuests = spy.new(function() return {} end)
            }

            local activeQuests = QuestieCompat.GetActiveQuests()

            assert.are_same({}, activeQuests)
        end)

        it("should return values from C_GossipInfo.GetActiveQuests", function()
            QuestieDB.IsComplete = spy.new(function() return 0 end)
            local expected = {
                {
                    title = "Test Quest",
                    questLevel = 1,
                    isTrivial = true,
                    frequency = 1,
                    repeatable = false,
                    isComplete = false,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                    questID = 123,
                },
                {
                    title = "Test Quest",
                    questLevel = 1,
                    isTrivial = false,
                    frequency = 1,
                    repeatable = true,
                    isComplete = true,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                    questID = 456,
                },
            }
            _G.C_GossipInfo = {
                GetActiveQuests = spy.new(function() return expected end)
            }

            local activeQuests = QuestieCompat.GetActiveQuests()

            assert.are_same(expected, activeQuests)
            assert.spy(QuestieDB.IsComplete).was.called_with(123)
            assert.spy(QuestieDB.IsComplete).was.not_called_with(456)
        end)

        it("should override isComplete with QuestieDB.IsComplete for C_GossipInfo.GetActiveQuests", function()
            QuestieDB.IsComplete = spy.new(function() return 1 end)
            local expected = {
                {
                    title = "Test Quest",
                    questLevel = 1,
                    isTrivial = false,
                    frequency = 1,
                    repeatable = false,
                    isComplete = false,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                    questID = 123,
                },
            }
            _G.C_GossipInfo = {
                GetActiveQuests = spy.new(function() return expected end)
            }

            local activeQuests = QuestieCompat.GetActiveQuests()

            assert.is_true(activeQuests[1].isComplete)
            assert.spy(QuestieDB.IsComplete).was.called_with(123)
        end)

        it("should map return values from GetGossipActiveQuests", function()
            _G.GetGossipActiveQuests = spy.new(function()
                return "Test Quest 1", 1, false, false, false, true, "Test Quest 2", 2, true, false, false, false
            end)

            local activeQuests = QuestieCompat.GetActiveQuests()

            assert.are_same({
                {
                    title = "Test Quest 1",
                    questLevel = 1,
                    isTrivial = false,
                    frequency = nil,
                    repeatable = false,
                    isComplete = false,
                    isLegendary = false,
                    isIgnored = true,
                    isImportant = false,
                    isMeta = false,
                    questID = 0,
                },
                {
                    title = "Test Quest 2",
                    questLevel = 2,
                    isTrivial = true,
                    frequency = nil,
                    repeatable = false,
                    isComplete = false,
                    isLegendary = false,
                    isIgnored = false,
                    isImportant = false,
                    isMeta = false,
                    questID = 0,
                },
            }, activeQuests)
        end)
    end)

    describe("quest greeting", function()
        local originals
        local originalResolveName, originalButtonLimit
        local globalNames = {
            "GetActiveQuestID", "GetAvailableQuestInfo", "GetActiveTitle", "GetAvailableTitle",
            "QuestFrameGreetingPanel", "QuestTitleButton1", "QuestTitleButton2",
            "QuestTitleButton1QuestIcon", "QuestTitleButton2QuestIcon", "issecretvalue",
        }
        local npcGuid = "Creature-0-0-0-0-123-0"

        before_each(function()
            originals = {}
            for _, name in ipairs(globalNames) do
                originals[name] = _G[name]
                _G[name] = nil
            end
            originalResolveName = QuestieDB.GetQuestIDFromName
            originalButtonLimit = QuestieCompat.MAX_NUM_QUESTS
            QuestieCompat.MAX_NUM_QUESTS = 2
            QuestieDB.GetQuestIDFromName = spy.new(function() return 456 end)
            _G.GetActiveTitle = spy.new(function() return "Accepted Quest" end)
            _G.GetAvailableTitle = spy.new(function() return "Offered Quest" end)
        end)

        after_each(function()
            for _, name in ipairs(globalNames) do
                _G[name] = originals[name]
            end
            QuestieDB.GetQuestIDFromName = originalResolveName
            QuestieCompat.MAX_NUM_QUESTS = originalButtonLimit
        end)

        it("uses native IDs without depending on quest names or rendered buttons", function()
            _G.GetActiveQuestID = spy.new(function() return 783 end)
            _G.GetAvailableQuestInfo = spy.new(function() return false, 0, false, false, 33 end)

            assert.are.equal(783, QuestieCompat.GetQuestGreetingQuestID(2, true, npcGuid))
            assert.are.equal(33, QuestieCompat.GetQuestGreetingQuestID(3, false, npcGuid))
            assert.spy(_G.GetActiveQuestID).was.called_with(2)
            assert.spy(_G.GetAvailableQuestInfo).was.called_with(3)
            assert.spy(GetActiveTitle).was.not_called()
            assert.spy(GetAvailableTitle).was.not_called()
            assert.spy(QuestieDB.GetQuestIDFromName).was.not_called()
        end)

        it("resolves Classic available titles when the native tuple has no quest ID", function()
            _G.GetAvailableQuestInfo = function() return false, false, false, false end

            assert.are.equal(456, QuestieCompat.GetQuestGreetingQuestID(3, false, npcGuid))
            assert.spy(GetAvailableTitle).was.called_with(3)
            assert.spy(QuestieDB.GetQuestIDFromName).was.called_with("Offered Quest", npcGuid, true)
        end)

        it("uses native greeting IDs even when NPC identity is secret", function()
            _G.issecretvalue = function(value) return value == npcGuid end
            _G.GetAvailableQuestInfo = function() return false, 0, false, false, 33 end

            assert.are.equal(33, QuestieCompat.GetQuestGreetingQuestID(1, false, npcGuid))
            assert.spy(QuestieDB.GetQuestIDFromName).was.not_called()
        end)

        it("does not guess a quest by title without a readable NPC when native IDs are missing", function()
            _G.issecretvalue = function(value) return value == npcGuid end

            assert.are.equal(0, QuestieCompat.GetQuestGreetingQuestID(1, false, npcGuid))
            assert.are.equal(0, QuestieCompat.GetQuestGreetingQuestID(1, true, nil))
            assert.spy(GetActiveTitle).was.not_called()
            assert.spy(GetAvailableTitle).was.not_called()
            assert.spy(QuestieDB.GetQuestIDFromName).was.not_called()
        end)

        it("resolves Classic active titles in the finisher context", function()
            assert.are.equal(456, QuestieCompat.GetQuestGreetingQuestID(2, true, npcGuid))
            assert.spy(GetActiveTitle).was.called_with(2)
            assert.spy(QuestieDB.GetQuestIDFromName).was.called_with("Accepted Quest", npcGuid, false)
        end)

        it("returns zero when neither a native ID nor a resolvable title is available", function()
            _G.GetActiveQuestID = function() return 0 end
            QuestieDB.GetQuestIDFromName = function() return 0 end

            assert.are.equal(0, QuestieCompat.GetQuestGreetingQuestID(1, true, npcGuid))
        end)

        it("does not resolve missing or empty titles", function()
            _G.GetActiveTitle = function() return nil end
            _G.GetAvailableTitle = function() return "" end

            assert.are.equal(0, QuestieCompat.GetQuestGreetingQuestID(1, true, npcGuid))
            assert.are.equal(0, QuestieCompat.GetQuestGreetingQuestID(1, false, npcGuid))
            assert.spy(QuestieDB.GetQuestIDFromName).was.not_called()
        end)

        it("visits unnamed pooled buttons without acquiring frames or using legacy globals", function()
            local button = {Icon = {}, IsShown = function() return true end}
            local hiddenButton = {Icon = {}, IsShown = function() return false end}
            local buttons = {[button] = true, [hiddenButton] = true}
            _G.QuestFrameGreetingPanel = {titleButtonPool = {
                EnumerateActive = function() return next, buttons end,
                Acquire = spy.new(function() error("Must not acquire native buttons") end),
            }}
            _G.QuestTitleButton1 = {IsShown = function() error("Must prefer the pool") end}
            local visit = spy.new(function() end)

            QuestieCompat.ForEachQuestGreetingButton(visit)

            assert.spy(visit).was.called(1)
            assert.spy(visit).was.called_with(button, button.Icon)
            assert.spy(QuestFrameGreetingPanel.titleButtonPool.Acquire).was.not_called()
        end)

        it("visits only shown Classic buttons with their named icon textures", function()
            _G.QuestTitleButton1 = {IsShown = function() return true end}
            _G.QuestTitleButton2 = {IsShown = function() return false end}
            _G.QuestTitleButton1QuestIcon = {}
            _G.QuestTitleButton2QuestIcon = {}
            local visit = spy.new(function() end)

            QuestieCompat.ForEachQuestGreetingButton(visit)

            assert.spy(visit).was.called(1)
            assert.spy(visit).was.called_with(_G.QuestTitleButton1, _G.QuestTitleButton1QuestIcon)
        end)

        it("does nothing when the greeting layout is unavailable", function()
            local visit = spy.new(function() end)

            QuestieCompat.ForEachQuestGreetingButton(visit)

            assert.spy(visit).was.not_called()
        end)
    end)

    describe("GetCurrentCalendarTime", function()
        it("should error when no known function is available", function()
            _G.C_DateAndTime = {}

            assert.has_error(function()
                QuestieCompat.GetCurrentCalendarTime()
            end)
        end)

        it("should return values from C_DateAndTime.GetCurrentCalendarTime", function()
            local expected = {
                monthDay = 2,
                month = 12,
                year = 2025,
                weekday = 3,
                hour = 8,
                minute = 47,
            }
            _G.C_DateAndTime = {
                GetCurrentCalendarTime = function() return expected end
            }

            local currentTime = QuestieCompat.GetCurrentCalendarTime()

            assert.are_same(expected, currentTime)
        end)

        it("should map values from C_DateAndTime.GetTodaysDate", function()
            _G.C_DateAndTime = {
                GetTodaysDate = function()
                    return {
                        weekDay = 3,
                        day = 2,
                        month = 12,
                        year = 2025,
                    }
                end
            }

            local currentTime = QuestieCompat.GetCurrentCalendarTime()

            assert.are_same({
                monthDay = 2,
                month = 12,
                year = 2025,
                weekday = 3,
                hour = 0,
                minute = 0,
            }, currentTime)
        end)
    end)
end)

describe("QuestieCompat.SendPlayerChat", function()
    ---@type QuestieCompat
    local QuestieCompat
    local originalChatInfo, originalSend, originalCombatLockdown
    local originalDebug, originalDevelopLevel

    before_each(function()
        originalChatInfo, originalSend, originalCombatLockdown = _G.C_ChatInfo, _G.SendChatMessage, _G.InCombatLockdown
        originalDebug, originalDevelopLevel = Questie.Debug, Questie.DEBUG_DEVELOP
        _G.C_ChatInfo = nil
        _G.SendChatMessage = spy.new(function() end)

        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        _G.C_ChatInfo, _G.SendChatMessage, _G.InCombatLockdown = originalChatInfo, originalSend, originalCombatLockdown
        Questie.Debug, Questie.DEBUG_DEVELOP = originalDebug, originalDevelopLevel
    end)

    it("logs the trigger and outgoing text at developer level even when chat is locked", function()
        local locked = true
        _G.C_ChatInfo = {InChatMessagingLockdown = function() return locked end}
        Questie.DEBUG_DEVELOP = 8
        Questie.Debug = spy.new(function() end)

        QuestieCompat.SendPlayerChat("Boss slain", "PARTY", "objective")
        locked = false
        QuestieCompat.SendPlayerChat("Quest accepted", "RAID", "accepted")

        assert.spy(Questie.Debug).was.called_with(8, "[QuestieCompat.SendPlayerChat]", "objective", "Boss slain")
        assert.spy(Questie.Debug).was.called_with(8, "[QuestieCompat.SendPlayerChat]", "accepted", "Quest accepted")
        assert.spy(SendChatMessage).was.called(1)
        assert.spy(SendChatMessage).was.called_with("Quest accepted", "RAID")
    end)

    it("checks chat lockdown independently of combat and realm policy for every send", function()
        local locked, combat = true, false
        _G.C_ChatInfo = {
            InChatMessagingLockdown = function() return locked end,
            AreOutgoingAddonChatMessagesRestricted = function() return true end,
        }
        _G.InCombatLockdown = function() return combat end

        for _, channel in ipairs({"PARTY", "INSTANCE_CHAT", "RAID", "EMOTE"}) do
            local trigger = channel == "EMOTE" and "flex" or "objective"
            locked, combat = true, false
            assert.is_false(QuestieCompat.SendPlayerChat("early", channel, trigger))
            combat = true
            assert.is_false(QuestieCompat.SendPlayerChat("locked", channel, trigger))
            locked = false
            assert.is_true(QuestieCompat.SendPlayerChat("fresh", channel, trigger))
            assert.spy(SendChatMessage).was.called_with("fresh", channel)
        end
        assert.spy(SendChatMessage).was.called(4)
    end)

    it("checks lockdown before sending when only the namespaced sender exists", function()
        local locked = true
        _G.SendChatMessage = nil
        _G.C_ChatInfo = {
            InChatMessagingLockdown = function() return locked end,
            SendChatMessage = spy.new(function() end),
        }

        assert.is_false(QuestieCompat.SendPlayerChat("blocked", "PARTY", "objective"))
        assert.spy(C_ChatInfo.SendChatMessage).was.not_called()
        locked = false
        assert.is_true(QuestieCompat.SendPlayerChat("fresh", "EMOTE", "flex"))
        assert.spy(C_ChatInfo.SendChatMessage).was.called(1)
        assert.spy(C_ChatInfo.SendChatMessage).was.called_with("fresh", "EMOTE")
    end)

    it("prefers the namespaced sender even when the lockdown query is absent", function()
        _G.C_ChatInfo = {SendChatMessage = spy.new(function() end)}

        QuestieCompat.SendPlayerChat("ready", "RAID", "completed")

        assert.spy(C_ChatInfo.SendChatMessage).was.called_with("ready", "RAID")
        assert.spy(SendChatMessage).was.not_called()
    end)

    it("propagates the original send error without retrying", function()
        local failure = {}
        local attempts = 0
        _G.SendChatMessage = function()
            attempts = attempts + 1
            error(failure)
        end

        local ok, err = pcall(QuestieCompat.SendPlayerChat, "message", "PARTY", "accepted")

        assert.is_false(ok)
        assert.are.equal(failure, err)
        assert.are.equal(1, attempts)
    end)

    it("keeps the existing sender when the chat namespace or predicate is missing", function()
        assert.is_true(QuestieCompat.SendPlayerChat("one", "PARTY", "accepted"))
        _G.C_ChatInfo = {}
        assert.is_true(QuestieCompat.SendPlayerChat("two", "RAID", "completed"))
        assert.spy(SendChatMessage).was.called_with("one", "PARTY")
        assert.spy(SendChatMessage).was.called_with("two", "RAID")
    end)
end)

describe("QuestieCompat chat links", function()
    ---@type QuestieCompat
    local QuestieCompat
    local originals
    local activeWindow

    before_each(function()
        originals = {
            C_ChatInfo = _G.C_ChatInfo, getActiveWindow = _G.ChatEdit_GetActiveWindow,
            insertLink = _G.ChatEdit_InsertLink, openChat = _G.ChatFrame_OpenChat, print = Questie.Print,
        }
        activeWindow = nil
        _G.C_ChatInfo = {InChatMessagingLockdown = function() return false end}
        _G.ChatEdit_GetActiveWindow = function() return activeWindow end
        _G.ChatEdit_InsertLink = spy.new(function() end)
        _G.ChatFrame_OpenChat = spy.new(function() end)
        Questie.Print = spy.new(function() end)

        dofile("Localization/l10n.lua")
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        _G.C_ChatInfo, _G.ChatEdit_GetActiveWindow = originals.C_ChatInfo, originals.getActiveWindow
        _G.ChatEdit_InsertLink, _G.ChatFrame_OpenChat = originals.insertLink, originals.openChat
        Questie.Print = originals.print
    end)

    it("inserts a link into the active chat box", function()
        activeWindow = {}

        QuestieCompat.InsertChatLink("[Wolves]", true)

        assert.spy(ChatEdit_InsertLink).was.called_with("[Wolves]")
        assert.spy(ChatFrame_OpenChat).was.not_called()
        assert.spy(Questie.Print).was.not_called()
    end)

    it("opens the chat box with the link only when asked to", function()
        QuestieCompat.InsertChatLink("[Wolves]")
        assert.spy(ChatFrame_OpenChat).was.not_called()

        QuestieCompat.InsertChatLink("[Wolves]", true)
        assert.spy(ChatFrame_OpenChat).was.called(1)
        assert.spy(ChatFrame_OpenChat).was.called_with("[Wolves]")
    end)

    it("leaves the chat box alone and says why during chat lockdown", function()
        _G.C_ChatInfo.InChatMessagingLockdown = function() return true end
        activeWindow = {}
        QuestieCompat.InsertChatLink("[Wolves]", true)
        activeWindow = nil
        QuestieCompat.InsertChatLink("[Wolves]", true)

        assert.spy(ChatEdit_InsertLink).was.not_called()
        assert.spy(ChatFrame_OpenChat).was.not_called()
        assert.spy(Questie.Print).was.called(2)
        assert.spy(Questie.Print).was.called_with(Questie, "Chat is currently restricted.")
    end)

    it("inserts links on clients without the lockdown query", function()
        activeWindow = {}
        _G.C_ChatInfo = nil
        QuestieCompat.InsertChatLink("[Wolves]")
        _G.C_ChatInfo = {}
        QuestieCompat.InsertChatLink("[Wolves]")

        assert.spy(ChatEdit_InsertLink).was.called(2)
    end)
end)

describe("QuestieCompat shared API selection", function()
    local QuestieCompat
    local originals
    local globalNames = {
        "C_AddOns", "IsAddOnLoaded", "C_Item", "GetItemSpell", "IsEquippableItem",
        "ChatFrameUtil", "ChatFrame_AddMessageEventFilter", "ChatFrame_RemoveMessageEventFilter",
    }

    before_each(function()
        originals = {}
        for _, name in ipairs(globalNames) do
            originals[name] = _G[name]
            _G[name] = nil
        end
        -- Compat loads early; resolve these APIs when called, not when the module is loaded.
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do
            _G[name] = originals[name]
        end
    end)

    it("prefers the namespaced addon query and preserves both loading flags", function()
        _G.C_AddOns = {IsAddOnLoaded = spy.new(function() return true, false end)}
        _G.IsAddOnLoaded = spy.new(function() return false end)

        assert.are.same({true, false}, {QuestieCompat.IsAddOnLoaded("TomTom")})
        assert.spy(C_AddOns.IsAddOnLoaded).was.called_with("TomTom")
        assert.spy(IsAddOnLoaded).was.not_called()
    end)

    it("does not fall back when the namespaced addon query returns false", function()
        _G.C_AddOns = {IsAddOnLoaded = function() return false, false end}
        _G.IsAddOnLoaded = spy.new(function() return true end)

        assert.are.same({false, false}, {QuestieCompat.IsAddOnLoaded("TomTom")})
        assert.spy(IsAddOnLoaded).was.not_called()
    end)

    it("uses the legacy addon query without inventing a second return value", function()
        _G.IsAddOnLoaded = spy.new(function() return true end)

        assert.are.same({true}, {QuestieCompat.IsAddOnLoaded(2)})
        assert.are.equal(1, select("#", QuestieCompat.IsAddOnLoaded(2)))
        assert.spy(IsAddOnLoaded).was.called_with(2)
    end)

    it("preserves the item spell name and ID from the namespaced API", function()
        _G.C_Item = {GetItemSpell = spy.new(function() return "Shoot", 123 end)}
        _G.GetItemSpell = spy.new(function() return "Legacy spell", 456 end)

        assert.are.same({"Shoot", 123}, {QuestieCompat.GetItemSpell(789)})
        assert.spy(C_Item.GetItemSpell).was.called_with(789)
        assert.spy(GetItemSpell).was.not_called()
    end)

    it("preserves no return values without falling back when item spell information is unavailable", function()
        _G.C_Item = {GetItemSpell = function() end}
        _G.GetItemSpell = spy.new(function() return "Legacy spell", 456 end)

        assert.are.equal(0, select("#", QuestieCompat.GetItemSpell(789)))
        assert.spy(GetItemSpell).was.not_called()
    end)

    it("uses the legacy item spell query when the namespace lacks the function", function()
        _G.C_Item = {}
        _G.GetItemSpell = spy.new(function() return "Heal", 2050 end)

        assert.are.same({"Heal", 2050}, {QuestieCompat.GetItemSpell("item:789")})
        assert.spy(GetItemSpell).was.called_with("item:789")
    end)

    it("preserves a false namespaced equippability result without falling back", function()
        _G.C_Item = {IsEquippableItem = spy.new(function() return false end)}
        _G.IsEquippableItem = spy.new(function() return true end)

        assert.is_false(QuestieCompat.IsEquippableItem(789))
        assert.spy(C_Item.IsEquippableItem).was.called_with(789)
        assert.spy(IsEquippableItem).was.not_called()
    end)

    it("uses legacy equippability when the item namespace is absent", function()
        _G.IsEquippableItem = spy.new(function() return true end)

        assert.is_true(QuestieCompat.IsEquippableItem("item:789"))
        assert.spy(IsEquippableItem).was.called_with("item:789")
    end)

    it("passes the same event and filter to modern registration and removal", function()
        local filter = function() return true end
        _G.ChatFrameUtil = {
            AddMessageEventFilter = spy.new(function() end),
            RemoveMessageEventFilter = spy.new(function() end),
        }
        _G.ChatFrame_AddMessageEventFilter = spy.new(function() end)
        _G.ChatFrame_RemoveMessageEventFilter = spy.new(function() end)

        QuestieCompat.AddMessageEventFilter("CHAT_MSG_PARTY", filter)
        QuestieCompat.RemoveMessageEventFilter("CHAT_MSG_PARTY", filter)

        assert.spy(ChatFrameUtil.AddMessageEventFilter).was.called_with("CHAT_MSG_PARTY", filter)
        assert.spy(ChatFrameUtil.RemoveMessageEventFilter).was.called_with("CHAT_MSG_PARTY", filter)
        assert.spy(ChatFrame_AddMessageEventFilter).was.not_called()
        assert.spy(ChatFrame_RemoveMessageEventFilter).was.not_called()
    end)

    it("uses legacy chat registration and removal when ChatFrameUtil is absent", function()
        local filter = function() return true end
        _G.ChatFrame_AddMessageEventFilter = spy.new(function() end)
        _G.ChatFrame_RemoveMessageEventFilter = spy.new(function() end)

        QuestieCompat.AddMessageEventFilter("CHAT_MSG_PARTY", filter)
        QuestieCompat.RemoveMessageEventFilter("CHAT_MSG_PARTY", filter)

        assert.spy(ChatFrame_AddMessageEventFilter).was.called_with("CHAT_MSG_PARTY", filter)
        assert.spy(ChatFrame_RemoveMessageEventFilter).was.called_with("CHAT_MSG_PARTY", filter)
    end)

    it("selects chat registration and removal capabilities independently", function()
        local filter = function() return true end
        _G.ChatFrameUtil = {AddMessageEventFilter = spy.new(function() end)}
        _G.ChatFrame_RemoveMessageEventFilter = spy.new(function() end)

        QuestieCompat.AddMessageEventFilter("CHAT_MSG_PARTY", filter)
        QuestieCompat.RemoveMessageEventFilter("CHAT_MSG_PARTY", filter)

        assert.spy(ChatFrameUtil.AddMessageEventFilter).was.called_with("CHAT_MSG_PARTY", filter)
        assert.spy(ChatFrame_RemoveMessageEventFilter).was.called_with("CHAT_MSG_PARTY", filter)
    end)

    it("leaves chat initialization errors visible to the consumer's retry handler", function()
        _G.ChatFrameUtil = {AddMessageEventFilter = function() error("CreateSecureFiltersArray", 0) end}
        _G.ChatFrame_AddMessageEventFilter = spy.new(function() end)

        assert.has_error(function()
            QuestieCompat.AddMessageEventFilter("CHAT_MSG_PARTY", function() end)
        end, "CreateSecureFiltersArray")
        assert.spy(ChatFrame_AddMessageEventFilter).was.not_called()
    end)
end)

describe("QuestieCompat status messages", function()
    local QuestieCompat, originalDisplayMessage, originalErrorsFrame

    before_each(function()
        originalDisplayMessage = _G.ActionStatus_DisplayMessage
        originalErrorsFrame = _G.UIErrorsFrame
        _G.ActionStatus_DisplayMessage = nil
        _G.UIErrorsFrame = {AddMessage = spy.new(function() end)}
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        _G.ActionStatus_DisplayMessage = originalDisplayMessage
        _G.UIErrorsFrame = originalErrorsFrame
    end)

    it("forwards the caller's force-show choice to the native status helper", function()
        _G.ActionStatus_DisplayMessage = spy.new(function() end)

        QuestieCompat.ActionStatus_DisplayMessage("Copied URL", true)
        QuestieCompat.ActionStatus_DisplayMessage("Normal feedback", false)

        assert.spy(ActionStatus_DisplayMessage).was.called_with("Copied URL", true)
        assert.spy(ActionStatus_DisplayMessage).was.called_with("Normal feedback", false)
        assert.spy(UIErrorsFrame.AddMessage).was.not_called()
    end)

    it("retains white error-frame feedback when the native helper is absent", function()
        QuestieCompat.ActionStatus_DisplayMessage("Copied URL", true)

        assert.spy(UIErrorsFrame.AddMessage).was.called_with(UIErrorsFrame, "Copied URL", 1, 1, 1)
    end)
end)

describe("QuestieCompat.GetQuestGreenRange", function()
    local FOREVER_PROJECT_ID = 18
    local MISTS_PROJECT_ID = 19
    local QuestieCompat
    local originals
    -- Loading as Forever also creates the tracker visibility frame.
    local globalNames = {"WOW_PROJECT_ID", "CreateFrame", "C_QuestLog", "GetQuestGreenRange", "print"}

    ---isForever is resolved from the project ID when the module loads.
    ---@param projectID number
    local function loadCompat(projectID)
        _G.WOW_PROJECT_ID = projectID
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end

    before_each(function()
        originals = {}
        for _, name in ipairs(globalNames) do
            originals[name] = _G[name]
        end
        _G.CreateFrame = function() return {SetScript = function() end} end
        _G.C_QuestLog = {}
        _G.GetQuestGreenRange = nil
        _G.print = spy.new(function() end)
    end)

    after_each(function()
        for _, name in ipairs(globalNames) do
            _G[name] = originals[name]
        end
    end)

    describe("on Forever", function()
        before_each(function()
            loadCompat(FOREVER_PROJECT_ID)
        end)

        it("returns C_QuestLog.GetTrivialRange unchanged instead of the legacy helper", function()
            -- Both APIs report the same range on Forever; the spies show which one was read.
            _G.C_QuestLog.GetTrivialRange = spy.new(function() return 5 end)
            _G.GetQuestGreenRange = spy.new(function() return 5 end)

            assert.are.equal(5, QuestieCompat.GetQuestGreenRange())
            assert.spy(C_QuestLog.GetTrivialRange).was.called(1)
            assert.spy(GetQuestGreenRange).was.not_called()
        end)

        it("falls back to the legacy helper when C_QuestLog.GetTrivialRange is missing", function()
            _G.GetQuestGreenRange = spy.new(function() return 5 end)

            assert.are.equal(5, QuestieCompat.GetQuestGreenRange())
        end)

        it("reports the missing APIs and returns the level 50 green range", function()
            assert.are.equal(10, QuestieCompat.GetQuestGreenRange())
            assert.spy(print).was.called(1)
        end)
    end)

    describe("on Classic", function()
        before_each(function()
            loadCompat(MISTS_PROJECT_ID)
        end)

        it("keeps the legacy helper even when C_QuestLog.GetTrivialRange exists", function()
            _G.C_QuestLog.GetTrivialRange = spy.new(function() return 5 end)
            _G.GetQuestGreenRange = spy.new(function() return 5 end)

            assert.are.equal(5, QuestieCompat.GetQuestGreenRange())
            assert.spy(GetQuestGreenRange).was.called(1)
            assert.spy(C_QuestLog.GetTrivialRange).was.not_called()
        end)

        it("uses C_QuestLog.GetTrivialRange when the legacy helper is missing", function()
            _G.C_QuestLog.GetTrivialRange = function() return 5 end

            assert.are.equal(5, QuestieCompat.GetQuestGreenRange())
        end)

        it("reports the missing APIs and returns the level 50 green range", function()
            assert.are.equal(10, QuestieCompat.GetQuestGreenRange())
            assert.spy(print).was.called(1)
        end)
    end)
end)

describe("QuestieCompat modern quest log boundary", function()
    local QuestieCompat
    local originalQuestLog
    local originalGetCVarBool

    before_each(function()
        originalQuestLog = _G.C_QuestLog
        originalGetCVarBool = _G.GetCVarBool
        _G.GetCVarBool = spy.new(function() return false end)
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        _G.C_QuestLog = {
            GetInfo = spy.new(function() return {questID = 783, title = "A Threat Within"} end),
            GetQuestTagInfo = spy.new(function() return {tagName = "Group"} end),
            IsComplete = spy.new(function() return false end),
            IsFailed = spy.new(function() return true end),
            SetSelectedQuest = spy.new(function() end),
            RemoveQuestWatch = spy.new(function() end),
            GetLogIndexForQuestID = function() return nil end,
            GetSelectedQuest = function() return 783 end,
        }
    end)

    after_each(function()
        _G.C_QuestLog = originalQuestLog
        _G.GetCVarBool = originalGetCVarBool
    end)

    it("registers through the loader without publishing a global", function()
        assert.is_nil(_G.QuestieCompat)
        assert.are.equal(QuestieLoader:ImportModule("QuestieCompat"), QuestieCompat)
    end)

    it("keeps the quest tag and failed status in the legacy tuple", function()
        local _, _, tag, _, _, complete, _, questID = QuestieCompat.GetQuestLogTitle(2)
        assert.are.equal("Group", tag)
        assert.are.equal(-1, complete)
        assert.are.equal(783, questID)
        assert.spy(C_QuestLog.IsComplete).was.not_called()
    end)

    it("keeps the quest ID display flag false without shifting the other return values", function()
        C_QuestLog.GetInfo = function()
            return {
                title = "A Threat Within", level = 1, isHeader = false, isCollapsed = false,
                frequency = 1, questID = 783, startEvent = false, isOnMap = true,
                hasLocalPOI = false, isTask = true, isBounty = false, isStory = true,
                isHidden = false, isScaling = true,
            }
        end

        local info = {QuestieCompat.GetQuestLogTitle(2)}

        assert.are.same({
            "A Threat Within", 1, "Group", false, false, -1, 1, 783,
            false, false, true, false, true, false, true, false, true,
        }, info)
        assert.spy(GetCVarBool).was.called_with("displayQuestID")
    end)

    it("sets the quest ID display flag when the setting is enabled", function()
        _G.GetCVarBool = spy.new(function() return true end)

        local info = {QuestieCompat.GetQuestLogTitle(2)}

        assert.are.equal(783, info[8])
        assert.is_true(info[10])
        assert.spy(GetCVarBool).was.called_with("displayQuestID")
    end)

    it("does not query quest-only fields, select a header or remove its watch", function()
        C_QuestLog.GetInfo = function() return {title = "Elwynn", isHeader = true, questID = 0} end
        local _, _, tag, _, _, complete = QuestieCompat.GetQuestLogTitle(1)
        assert.is_nil(tag)
        assert.is_nil(complete)
        QuestieCompat.SelectQuestLogEntry(1)
        QuestieCompat.RemoveQuestWatch(1)
        assert.spy(C_QuestLog.GetQuestTagInfo).was.not_called()
        assert.spy(C_QuestLog.IsFailed).was.not_called()
        assert.spy(C_QuestLog.SetSelectedQuest).was.not_called()
        assert.spy(C_QuestLog.RemoveQuestWatch).was.not_called()
    end)

    it("preserves zero for an absent log index and refuses invalid indices", function()
        assert.are.equal(0, QuestieCompat.GetQuestLogIndexByID(999))
        assert.are.equal(0, QuestieCompat.GetQuestLogSelection())
        assert.is_nil(QuestieCompat.GetQuestLogTitle(nil))
        QuestieCompat.SelectQuestLogEntry(0)
        QuestieCompat.RemoveQuestWatch(0)
        assert.spy(C_QuestLog.GetInfo).was.not_called()
    end)
end)

describe("QuestieCompat legacy return shapes", function()
    local QuestieCompat
    local originals

    before_each(function()
        originals = {
            C_QuestLog = _G.C_QuestLog,
            C_Item = _G.C_Item,
            GetAbandonQuestItems = _G.GetAbandonQuestItems,
        }
        _G.GetAbandonQuestItems = nil
        _G.C_QuestLog = {GetAbandonQuestItems = function() return {} end}
        _G.C_Item = {GetItemInfo = function(id) return ({[10] = "Letter", [20] = "Key"})[id] end}
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        _G.C_QuestLog = originals.C_QuestLog
        _G.C_Item = originals.C_Item
        _G.GetAbandonQuestItems = originals.GetAbandonQuestItems
    end)

    it("returns nil for no abandonment items so the ordinary popup is selected", function()
        assert.is_nil(QuestieCompat.GetAbandonQuestItems())
    end)

    it("formats modern item IDs as names for the destruction warning", function()
        C_QuestLog.GetAbandonQuestItems = function() return {10, 20} end
        assert.are.equal("Letter, Key", QuestieCompat.GetAbandonQuestItems())
    end)

    it("omits uncached item names as Blizzard's abandonment dialog does", function()
        C_QuestLog.GetAbandonQuestItems = function() return {10, 99, 20} end
        assert.are.equal("Letter, Key", QuestieCompat.GetAbandonQuestItems())
    end)

    it("retains the legacy abandonment string unchanged", function()
        _G.GetAbandonQuestItems = function() return "Legacy letter" end
        assert.are.equal("Legacy letter", QuestieCompat.GetAbandonQuestItems())
    end)
end)

describe("QuestieCompat pet food types", function()
    local QuestieCompat
    local originals

    before_each(function()
        originals = {
            C_PetInfo = _G.C_PetInfo, C_StableInfo = _G.C_StableInfo, GetPetFoodTypes = _G.GetPetFoodTypes,
            GetStablePetInfo = _G.GetStablePetInfo, GetStablePetFoodTypes = _G.GetStablePetFoodTypes,
        }
        for name in pairs(originals) do
            _G[name] = nil
        end
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        for _, name in ipairs({"C_PetInfo", "C_StableInfo", "GetPetFoodTypes", "GetStablePetInfo", "GetStablePetFoodTypes"}) do
            _G[name] = originals[name]
        end
    end)

    describe("on Forever", function()
        it("should return the food types of the pet that is out", function()
            _G.C_PetInfo = {GetPetFoodTypes = function() return {"Meat", "Fish"} end}

            assert.are_same({"Meat", "Fish"}, QuestieCompat.GetPetFoodTypes())
        end)

        it("should read the current pet from the first stable slot", function()
            local pets = {{level = 23}, {level = 7}}
            local diets = {{"Meat"}, {"Fruit"}}
            _G.C_StableInfo = {
                GetStablePetInfo = function(slot) return pets[slot] end,
                GetStablePetFoodTypes = function(slot) return diets[slot] end,
            }

            local names, level = QuestieCompat.GetCurrentStablePetFoodTypes()

            assert.are_same({"Meat"}, names)
            assert.are_equal(23, level)
        end)

        it("should return nothing without a current pet", function()
            -- The documentation gives both a luaIndex, which starts at 1
            local function luaIndex(slot) assert(slot >= 1, "invalid index") end
            _G.C_StableInfo = {
                GetStablePetInfo = function(slot) luaIndex(slot) end,
                GetStablePetFoodTypes = function(slot) luaIndex(slot) return {} end,
            }

            local names, level = QuestieCompat.GetCurrentStablePetFoodTypes()

            assert.is_nil(names)
            assert.is_nil(level)
        end)
    end)

    describe("on Era, TBC and Wrath", function()
        local pets, diets

        before_each(function()
            pets, diets = {}, {}
            -- These clients have the namespace, but not these functions in it
            _G.C_StableInfo = {GetNumStablePets = function() return 0 end}
            _G.C_PetInfo = {}
            _G.GetStablePetInfo = function(slot)
                if pets[slot] then return 132203, "Snarl", pets[slot], "Wolf", "Loyal" end
            end
            _G.GetStablePetFoodTypes = function(slot) return unpack(diets[slot] or {}) end
        end)

        it("should return the food types of the pet that is out as a list", function()
            _G.GetPetFoodTypes = function() return "Meat", "Fish" end
            assert.are_same({"Meat", "Fish"}, QuestieCompat.GetPetFoodTypes())

            _G.GetPetFoodTypes = function() end
            assert.are_same({}, QuestieCompat.GetPetFoodTypes())
        end)

        it("should read the current pet from slot 1 when slot 0 has no details", function()
            pets[1], diets[1] = 23, {"Meat", "Fish"}
            pets[2], diets[2] = 7, {"Fruit"}

            local names, level = QuestieCompat.GetCurrentStablePetFoodTypes()

            assert.are_same({"Meat", "Fish"}, names)
            assert.are_equal(23, level)
        end)

        it("should read the details from slot 0 when it has them, like the stable window", function()
            pets[0], diets[0] = 23, {"Meat"}
            pets[1], diets[1] = 7, {"Fruit"}

            local names, level = QuestieCompat.GetCurrentStablePetFoodTypes()

            assert.are_same({"Meat"}, names)
            assert.are_equal(23, level)
        end)

        it("should find no current pet when slot 1 is empty, like the stable window", function()
            pets[0], diets[0] = 23, {"Meat"}

            local names, level = QuestieCompat.GetCurrentStablePetFoodTypes()

            assert.is_nil(names)
            assert.is_nil(level)
        end)

        it("should not mistake a stabled pet for the current one", function()
            pets[1] = 23 -- known, but not what it eats
            pets[2], diets[2] = 7, {"Fruit"}

            local names, level = QuestieCompat.GetCurrentStablePetFoodTypes()

            assert.is_nil(names)
            assert.is_nil(level)
        end)
    end)
end)

describe("QuestieCompat Classic paths", function()
    local QuestieCompat
    local originals
    local names = {
        "WOW_PROJECT_ID", "Questie", "QuestWatchFrame", "WatchFrame", "CreateFrame",
        "IsQuestWatched", "MouseIsOver", "GetQuestTimers", "C_PlayerInfo", "HaveQuestData",
    }
    local watchFrame

    before_each(function()
        originals = {}
        for _, name in ipairs(names) do originals[name] = _G[name] end
        _G.WOW_PROJECT_ID = 2
        _G.Questie = {IsTitanReforged = false}
        watchFrame = {
            Hide = spy.new(function() end),
            Show = spy.new(function() end),
            SetAlpha = spy.new(function() end),
            GetPoint = function() return "TOP", "parent", "BOTTOM", 1, 2 end,
        }
        _G.QuestWatchFrame = watchFrame
        _G.CreateFrame = spy.new(function() error("Classic must not allocate the Forever visibility frame") end)
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        for _, name in ipairs(names) do _G[name] = originals[name] end
    end)

    it("retains legacy tracker visibility and anchors across Classic expansions", function()
        -- Era, TBC, Wrath, Cataclysm and Mists must not use Forever's visibility policy.
        for index, projectID in ipairs({2, 5, 11, 14, 19}) do
            _G.WOW_PROJECT_ID = projectID
            dofile("Modules/QuestieCompat.lua")
            ---@type QuestieCompat
            QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
            QuestieCompat.HideWatchFrame()
            QuestieCompat.ShowWatchFrame()
            assert.spy(watchFrame.Hide).was.called(index)
            assert.spy(watchFrame.Show).was.called(index)
            assert.are.same({"TOP", "parent", "BOTTOM", 1, 2}, {QuestieCompat.GetWatchFramePoint()})
        end
        assert.spy(CreateFrame).was.not_called()
    end)

    it("preserves Titan's alpha-based visibility workaround", function()
        Questie.IsTitanReforged = true
        QuestieCompat.HideWatchFrame()
        QuestieCompat.ShowWatchFrame()
        assert.spy(watchFrame.SetAlpha).was.called_with(watchFrame, 0)
        assert.spy(watchFrame.SetAlpha).was.called_with(watchFrame, 1)
        assert.spy(watchFrame.Hide).was.not_called()
        assert.spy(watchFrame.Show).was.not_called()
    end)

    it("preserves Classic's legacy watch, mouse and timer calls", function()
        _G.IsQuestWatched = spy.new(function() return true end)
        _G.MouseIsOver = spy.new(function() return true end)
        _G.GetQuestTimers = spy.new(function() return 80, 120 end)
        local frame = {}
        assert.is_true(QuestieCompat.IsQuestWatched(2))
        assert.is_true(QuestieCompat.MouseIsOver(frame, 1, 2, 3, 4))
        assert.are.same({80, 120}, {QuestieCompat.GetQuestTimers(783)})
        assert.spy(IsQuestWatched).was.called_with(2)
        assert.spy(MouseIsOver).was.called_with(frame, 1, 2, 3, 4)
        assert.spy(GetQuestTimers).was.called_with(783)
    end)

    it("leaves Classic difficulty coloring level-based even when the native API exists", function()
        _G.C_PlayerInfo = {GetContentDifficultyQuestForPlayer = spy.new(function() return 0 end)}
        _G.HaveQuestData = spy.new(function() return true end)

        assert.is_nil(QuestieCompat.GetQuestDifficulty(94414))
        assert.spy(C_PlayerInfo.GetContentDifficultyQuestForPlayer).was.not_called()
        assert.spy(HaveQuestData).was.not_called()
    end)

    it("should not treat Retail's project ID as Forever", function()
        _G.WOW_PROJECT_ID = 1
        dofile("Modules/QuestieCompat.lua")
        assert.spy(CreateFrame).was.not_called()
    end)
end)

describe("QuestieCompat Forever paths", function()
    local QuestieCompat
    local aliases = {
        "GetQuestGreenRange", "GetQuestsCompleted", "GetQuestLogTitle", "GetNumQuestLogEntries",
        "GetQuestLogIndexByID", "GetQuestIDFromLogIndex", "SelectQuestLogEntry", "GetQuestLogSelection",
        "GetQuestIndexForWatch", "IsQuestWatched", "AddQuestWatch", "RemoveQuestWatch", "GetQuestTagInfo",
        "GetNumQuestWatches", "GetFactionInfo", "GetFactionInfoByID", "GetNumFactions", "ExpandFactionHeader",
        "GetAddOnMetadata", "UnitAura", "MouseIsOver", "GetQuestTimers",
    }
    local dependencies = {
        "QuestieLoader", "QuestieCompat", "C_QuestLog", "C_Reputation", "Enum", "CreateFrame",
        "ObjectiveTrackerFrame", "InCombatLockdown", "WOW_PROJECT_ID", "Questie", "C_UnitAuras", "AuraUtil",
        "GetCVarBool", "C_PlayerInfo", "HaveQuestData",
    }
    local savedGlobals
    local questInfo
    local visibilityFrame
    local onRegen

    before_each(function()
        savedGlobals = {}
        for _, name in ipairs(aliases) do
            savedGlobals[name] = _G[name]
            _G[name] = nil
        end
        for _, name in ipairs(dependencies) do
            savedGlobals[name] = _G[name]
        end
        -- Compatibility must work at TOC load, before Questie and VersionCheck exist.
        _G.Questie = nil
        _G.WOW_PROJECT_ID = 18
        _G.GetCVarBool = function() return false end
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Modules/TaintWatch/TaintWatch.lua")
        _G.C_Reputation = {}
        _G.Enum = {QuestWatchType = {Manual = 1}}
        visibilityFrame = {
            RegisterEvent = spy.new(function() end),
            UnregisterEvent = spy.new(function() end),
            SetScript = function(_, _, callback) onRegen = callback end,
        }
        _G.CreateFrame = function() return visibilityFrame end
        _G.InCombatLockdown = function() return false end
        _G.ObjectiveTrackerFrame = {
            HookScript = function() end,
            IsProtected = function() return false end,
            Hide = spy.new(function() end),
            Show = spy.new(function() end),
            SetAlpha = spy.new(function() end),
            Update = spy.new(function() end),
        }
        questInfo = {title = "A Threat Within", level = 1, suggestedGroup = 0, questID = 783, isHeader = false}
        _G.C_QuestLog = {
            GetInfo = spy.new(function() return questInfo end),
            GetQuestTagInfo = function() return {tagName = "Group"} end,
            IsFailed = spy.new(function() return false end),
            IsComplete = spy.new(function() return false end),
            GetNumQuestWatches = function() return 1 end,
        }
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        for _, name in ipairs(aliases) do
            _G[name] = savedGlobals[name]
        end
        for _, name in ipairs(dependencies) do
            _G[name] = savedGlobals[name]
        end
    end)

    describe("GetQuestDifficulty", function()
        before_each(function()
            _G.C_PlayerInfo = {GetContentDifficultyQuestForPlayer = spy.new(function() return 0 end)}
            _G.HaveQuestData = spy.new(function() return true end)
        end)

        it("returns the quest-ID difficulty including the zero-valued Trivial category", function()
            assert.are.equal(0, QuestieCompat.GetQuestDifficulty(94414))
            assert.spy(HaveQuestData).was.called_with(94414)
            assert.spy(C_PlayerInfo.GetContentDifficultyQuestForPlayer).was.called_with(94414)
        end)

        it("falls back while data is uncached and reads native difficulty once it is cached", function()
            _G.HaveQuestData = function() return false end

            assert.is_nil(QuestieCompat.GetQuestDifficulty(94414))
            assert.spy(C_PlayerInfo.GetContentDifficultyQuestForPlayer).was.not_called()

            _G.HaveQuestData = function() return true end

            assert.are.equal(0, QuestieCompat.GetQuestDifficulty(94414))
            assert.spy(C_PlayerInfo.GetContentDifficultyQuestForPlayer).was.called_with(94414)
        end)

        it("does not query native data without a valid quest ID", function()
            assert.is_nil(QuestieCompat.GetQuestDifficulty(nil))
            assert.is_nil(QuestieCompat.GetQuestDifficulty(0))
            assert.is_nil(QuestieCompat.GetQuestDifficulty(-1))
            assert.spy(HaveQuestData).was.not_called()
            assert.spy(C_PlayerInfo.GetContentDifficultyQuestForPlayer).was.not_called()
        end)

        it("falls back when the native difficulty API is unavailable", function()
            _G.C_PlayerInfo = {}
            assert.is_nil(QuestieCompat.GetQuestDifficulty(94414))

            _G.C_PlayerInfo = nil
            assert.is_nil(QuestieCompat.GetQuestDifficulty(94414))
        end)
    end)

    it("keeps the full Forever aura tuple without calling an existing legacy global", function()
        local aura = {spellId = 1126}
        _G.C_UnitAuras = {GetAuraDataByIndex = spy.new(function() return aura end)}
        _G.AuraUtil = {UnpackAuraData = spy.new(function()
            return "Mark", 136078, 0, "Magic", 3600, 5000, "player", false, false, 1126, false, false, true, false, 1
        end)}
        _G.UnitAura = function() error("broken legacy aura") end
        assert.are.same({"Mark", 136078, 0, "Magic", 3600, 5000, "player", false, false, 1126, false, false, true, false, 1},
            {QuestieCompat.UnitAura("player", 1, "HELPFUL")})
        assert.spy(C_UnitAuras.GetAuraDataByIndex).was.called_with("player", 1, "HELPFUL")
        assert.spy(AuraUtil.UnpackAuraData).was.called_with(aura)
    end)

    it("preserves optional quest-tag fields after the ID and name", function()
        C_QuestLog.GetQuestTagInfo = function()
            return {tagID = 1, tagName = "Group", worldQuestType = 2, quality = 3, isElite = false,
                tradeskillLineID = 171, displayExpiration = true}
        end
        assert.are.same({1, "Group", 2, 3, false, 171, true}, {QuestieCompat.GetQuestTagInfo(783)})
    end)

    it("uses frame mouse-over even when the broken legacy global is present", function()
        _G.MouseIsOver = function() error("removed legacy dependency") end
        local frame = {IsMouseOver = spy.new(function() return true end)}
        assert.is_true(QuestieCompat.MouseIsOver(frame, 1, 2, 3, 4))
        assert.spy(frame.IsMouseOver).was.called_with(frame, 1, 2, 3, 4)
        assert.has_error(function() MouseIsOver(frame) end, "removed legacy dependency")
    end)

    it("leaves Blizzard quest and watch globals untouched", function()
        assert.is_nil(_G.GetQuestLogTitle)
        assert.is_nil(_G.GetQuestTimers)
        assert.is_nil(_G.AddQuestWatch)
        assert.is_nil(_G.GetNumQuestWatches)
        assert.are.equal(1, QuestieCompat.GetNumQuestWatches())
    end)

    it("does not take ownership of Blizzard visibility when the tracker was never hidden", function()
        QuestieCompat.ShowWatchFrame()

        assert.spy(visibilityFrame.RegisterEvent).was.not_called()
        assert.spy(ObjectiveTrackerFrame.Hide).was.not_called()
        assert.spy(ObjectiveTrackerFrame.Show).was.not_called()
        assert.spy(ObjectiveTrackerFrame.Update).was.not_called()
    end)

    it("should defer a combat-time release and then show the tracker without running Blizzard's layout", function()
        QuestieCompat.HideWatchFrame()
        assert.spy(ObjectiveTrackerFrame.Hide).was.called(1)

        _G.InCombatLockdown = function() return true end
        QuestieCompat.ShowWatchFrame()
        assert.spy(visibilityFrame.RegisterEvent).was.called_with(visibilityFrame, "PLAYER_REGEN_ENABLED")
        assert.spy(ObjectiveTrackerFrame.Show).was.not_called()

        _G.InCombatLockdown = function() return false end
        onRegen()
        assert.spy(ObjectiveTrackerFrame.Show).was.called(1)
        assert.spy(ObjectiveTrackerFrame.Update).was.not_called()
        assert.spy(visibilityFrame.UnregisterEvent).was.called_with(visibilityFrame, "PLAYER_REGEN_ENABLED")
    end)

    it("keeps the unprotected tracker hidden when Blizzard shows it during combat", function()
        local shown = true
        local onShow
        ObjectiveTrackerFrame.HookScript = spy.new(function(_, _, callback) onShow = callback end)
        ObjectiveTrackerFrame.Hide = function() shown = false end
        ObjectiveTrackerFrame.Show = function()
            shown = true
            onShow()
        end

        QuestieCompat.HideWatchFrame()
        assert.is_false(shown)
        _G.InCombatLockdown = function() return true end
        ObjectiveTrackerFrame:Show()
        assert.is_false(shown)
        ObjectiveTrackerFrame:Show()
        assert.is_false(shown)
        assert.spy(ObjectiveTrackerFrame.Update).was.not_called()
        assert.spy(visibilityFrame.RegisterEvent).was.not_called()

        _G.InCombatLockdown = function() return false end
        QuestieCompat.ShowWatchFrame()
        assert.is_true(shown)
        assert.spy(ObjectiveTrackerFrame.Update).was.not_called()
        assert.spy(ObjectiveTrackerFrame.HookScript).was.called(1)
    end)

    it("hides an unprotected tracker when suppression is first requested in combat", function()
        _G.InCombatLockdown = function() return true end
        QuestieCompat.HideWatchFrame()

        assert.spy(ObjectiveTrackerFrame.Hide).was.called(1)
        assert.spy(visibilityFrame.RegisterEvent).was.not_called()
        assert.spy(ObjectiveTrackerFrame.Update).was.not_called()
    end)

    it("cancels a deferred release when hiding is requested again during combat", function()
        local waitingForCombat = false
        visibilityFrame.RegisterEvent = function() waitingForCombat = true end
        visibilityFrame.UnregisterEvent = function() waitingForCombat = false end

        QuestieCompat.HideWatchFrame()
        _G.InCombatLockdown = function() return true end
        QuestieCompat.ShowWatchFrame()
        assert.is_true(waitingForCombat)
        QuestieCompat.HideWatchFrame()

        assert.is_false(waitingForCombat)
        assert.spy(ObjectiveTrackerFrame.Hide).was.called(2)
        assert.spy(ObjectiveTrackerFrame.Update).was.not_called()
    end)

    it("defers hiding a protected tracker in combat and reuses one OnShow hook", function()
        local onShow
        ObjectiveTrackerFrame.IsProtected = function() return true end
        ObjectiveTrackerFrame.HookScript = spy.new(function(_, _, callback) onShow = callback end)
        _G.InCombatLockdown = function() return true end
        QuestieCompat.HideWatchFrame()
        assert.spy(ObjectiveTrackerFrame.Hide).was.not_called()
        assert.spy(visibilityFrame.RegisterEvent).was.called_with(visibilityFrame, "PLAYER_REGEN_ENABLED")
        onRegen()
        assert.spy(ObjectiveTrackerFrame.Hide).was.not_called()

        _G.InCombatLockdown = function() return false end
        onRegen()
        assert.spy(ObjectiveTrackerFrame.Hide).was.called(1)
        QuestieCompat.HideWatchFrame()
        assert.spy(ObjectiveTrackerFrame.HookScript).was.called(1)
        onShow()
        assert.spy(ObjectiveTrackerFrame.Hide).was.called(3)
        QuestieCompat.ShowWatchFrame()
        onShow()
        assert.spy(ObjectiveTrackerFrame.Hide).was.called(3)
    end)

    it("should make a protected tracker invisible while Blizzard shows it during combat", function()
        local onShow
        ObjectiveTrackerFrame.IsProtected = function() return true end
        ObjectiveTrackerFrame.HookScript = function(_, _, callback) onShow = callback end
        QuestieCompat.HideWatchFrame()
        ObjectiveTrackerFrame.SetAlpha:clear()

        _G.InCombatLockdown = function() return true end
        onShow()
        assert.spy(ObjectiveTrackerFrame.SetAlpha).was.called_with(ObjectiveTrackerFrame, 0)
        assert.spy(ObjectiveTrackerFrame.Hide).was.called(1)

        QuestieCompat.ShowWatchFrame()
        assert.spy(ObjectiveTrackerFrame.SetAlpha).was.not_called_with(ObjectiveTrackerFrame, 1)

        _G.InCombatLockdown = function() return false end
        onRegen()
        assert.spy(ObjectiveTrackerFrame.SetAlpha).was.called_with(ObjectiveTrackerFrame, 1)
        assert.spy(ObjectiveTrackerFrame.Show).was.called(1)
    end)

    it("keeps the legacy tuple positions and nil completion for an incomplete quest", function()
        local title, level, group, header, _, complete, _, questID = QuestieCompat.GetQuestLogTitle(2)

        assert.are.equal("A Threat Within", title)
        assert.are.equal(1, level)
        assert.are.equal("Group", group)
        assert.is_false(header)
        assert.is_nil(complete)
        assert.are.equal(783, questID)
        assert.spy(C_QuestLog.GetInfo).was.called_with(2)
        assert.spy(C_QuestLog.IsComplete).was.called_with(783)
        assert.spy(C_QuestLog.IsFailed).was.called_with(783)
    end)

    it("translates completed and failed states to the legacy numeric values", function()
        C_QuestLog.IsComplete = function() return true end
        assert.are.equal(1, select(6, QuestieCompat.GetQuestLogTitle(2)))

        C_QuestLog.IsFailed = function() return true end
        assert.are.equal(-1, select(6, QuestieCompat.GetQuestLogTitle(2)))
    end)

    it("does not query completion for headers or missing entries", function()
        questInfo = {title = "Elwynn Forest", isHeader = true, questID = 0}
        assert.is_nil(select(6, QuestieCompat.GetQuestLogTitle(1)))

        questInfo = nil
        assert.is_nil(QuestieCompat.GetQuestLogTitle(99))
        assert.spy(C_QuestLog.IsComplete).was.not_called()
        assert.spy(C_QuestLog.IsFailed).was.not_called()
    end)

    it("translates watch indices and log indices without confusing them with quest IDs", function()
        C_QuestLog.GetQuestIDForQuestWatchIndex = spy.new(function() return 783 end)
        C_QuestLog.GetLogIndexForQuestID = spy.new(function() return 2 end)
        C_QuestLog.GetQuestWatchType = spy.new(function() return 0 end)
        _G.IsQuestWatched = function() error("synthetic legacy watch state must not be queried") end
        C_QuestLog.RemoveQuestWatch = spy.new(function() return true end)

        assert.are.equal(2, QuestieCompat.GetQuestIndexForWatch(1))
        assert.is_true(QuestieCompat.IsQuestWatched(2))
        assert.is_true(QuestieCompat.RemoveQuestWatch(2))

        assert.spy(C_QuestLog.GetQuestIDForQuestWatchIndex).was.called_with(1)
        assert.spy(C_QuestLog.GetLogIndexForQuestID).was.called_with(783)
        assert.spy(C_QuestLog.GetQuestWatchType).was.called_with(783)
        assert.spy(C_QuestLog.RemoveQuestWatch).was.called_with(783)
    end)

    it("translates selection to quest IDs and absent log entries back to zero", function()
        C_QuestLog.SetSelectedQuest = spy.new(function() end)
        C_QuestLog.GetSelectedQuest = function() return 783 end
        C_QuestLog.GetLogIndexForQuestID = spy.new(function() return nil end)

        QuestieCompat.SelectQuestLogEntry(2)
        assert.spy(C_QuestLog.SetSelectedQuest).was.called_with(783)
        assert.are.equal(0, QuestieCompat.GetQuestLogSelection())
        assert.are.equal(0, QuestieCompat.GetQuestLogIndexByID(999))
        assert.spy(C_QuestLog.GetLogIndexForQuestID).was.called_with(783)
        assert.spy(C_QuestLog.GetLogIndexForQuestID).was.called_with(999)
    end)

    it("returns legacy timer varargs rather than modern timer records", function()
        C_QuestLog.GetQuestTimers = function()
            return {{questID = 33, questTimer = 81}, {questID = 783, questTimer = 120}}
        end
        assert.are.same({81, 120}, {QuestieCompat.GetQuestTimers()})

        C_QuestLog.GetQuestTimers = function() return {} end
        assert.is_nil(QuestieCompat.GetQuestTimers())
    end)

    it("converts completed IDs into a set and populates a caller-provided table", function()
        C_QuestLog.GetAllCompletedQuestIDs = function() return {783, 7} end
        local completed = {[42] = true}

        assert.are.same({[783] = true, [7] = true}, QuestieCompat.GetQuestsCompleted())
        assert.are.equal(completed, QuestieCompat.GetQuestsCompleted(completed))
        assert.are.same({[42] = true, [783] = true, [7] = true}, completed)
    end)

    it("preserves the faction tuple including header reputation and bonus flags", function()
        local faction = {
            name = "Alliance", description = "Alliance reputation", reaction = 5,
            currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 3300,
            atWarWith = false, canToggleAtWar = true, isHeader = true, isCollapsed = false,
            isHeaderWithRep = true, isWatched = false, isChild = false, factionID = 469,
            hasBonusRepGain = true, canSetInactive = false,
        }
        C_Reputation.GetFactionDataByIndex = spy.new(function() return faction end)
        C_Reputation.GetFactionDataByID = spy.new(function() return faction end)
        local expected = {
            "Alliance", "Alliance reputation", 5, 3000, 9000, 3300,
            false, true, true, false, true, false, false, 469, true, false,
        }

        assert.are.same(expected, {QuestieCompat.GetFactionInfo(1)})
        assert.are.same(expected, {QuestieCompat.GetFactionInfoByID(469)})
        assert.spy(C_Reputation.GetFactionDataByIndex).was.called_with(1)
        assert.spy(C_Reputation.GetFactionDataByID).was.called_with(469)
    end)

    it("should return nil without querying the API when the faction ID is not a number", function()
        C_Reputation.GetFactionDataByID = spy.new(function() return {} end)

        assert.is_nil(QuestieCompat.GetFactionInfoByID(nil))
        assert.is_nil(QuestieCompat.GetFactionInfoByID("469"))
        assert.spy(C_Reputation.GetFactionDataByID).was.not_called()
    end)
end)

describe("QuestieCompat super tracking", function()
    ---@type QuestieCompat
    local QuestieCompat
    local originalSuperTrack

    before_each(function()
        originalSuperTrack = _G.C_SuperTrack
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        _G.C_SuperTrack = originalSuperTrack
    end)

    describe("without C_SuperTrack", function()
        before_each(function()
            _G.C_SuperTrack = nil
        end)

        it("should report super tracking as unsupported", function()
            assert.is_false(QuestieCompat.IsSuperTrackingSupported())
        end)

        it("should return no super tracked quest", function()
            assert.is_nil(QuestieCompat.GetSuperTrackedQuestID())
        end)

        it("should ignore setting and clearing the super tracked quest", function()
            QuestieCompat.SetSuperTrackedQuestID(123)
            QuestieCompat.ClearSuperTrackedQuest()
        end)
    end)

    describe("with C_SuperTrack", function()
        local superTrackedQuestId

        before_each(function()
            superTrackedQuestId = nil
            _G.C_SuperTrack = {
                GetSuperTrackedQuestID = function() return superTrackedQuestId end,
                SetSuperTrackedQuestID = spy.new(function(questId) superTrackedQuestId = questId end),
            }
        end)

        it("should report super tracking as supported", function()
            assert.is_true(QuestieCompat.IsSuperTrackingSupported())
        end)

        it("should set the super tracked quest", function()
            QuestieCompat.SetSuperTrackedQuestID(123)

            assert.spy(C_SuperTrack.SetSuperTrackedQuestID).was.called_with(123)
            assert.are_same(123, QuestieCompat.GetSuperTrackedQuestID())
        end)

        it("should treat quest ID 0 as no super tracked quest", function()
            superTrackedQuestId = 0

            assert.is_nil(QuestieCompat.GetSuperTrackedQuestID())
        end)

        it("should clear the super tracked quest", function()
            superTrackedQuestId = 123

            QuestieCompat.ClearSuperTrackedQuest()

            assert.spy(C_SuperTrack.SetSuperTrackedQuestID).was.called_with(0)
            assert.is_nil(QuestieCompat.GetSuperTrackedQuestID())
        end)
    end)
end)

describe("QuestieCompat.GetQuestUiMapID", function()
    ---@type QuestieCompat
    local QuestieCompat
    local originalGetQuestUiMapID, originalCQuestLog

    before_each(function()
        originalGetQuestUiMapID, originalCQuestLog = _G.GetQuestUiMapID, _G.C_QuestLog
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        _G.GetQuestUiMapID, _G.C_QuestLog = originalGetQuestUiMapID, originalCQuestLog
    end)

    it("should return the quest's map from GetQuestUiMapID", function()
        _G.GetQuestUiMapID = spy.new(function() return 1436 end)

        assert.are_same(1436, QuestieCompat.GetQuestUiMapID(123))
        assert.spy(GetQuestUiMapID).was.called_with(123)
    end)

    it("should fall back to the next waypoint's map", function()
        _G.GetQuestUiMapID = nil
        _G.C_QuestLog = {GetNextWaypoint = spy.new(function() return 1436, 0.5, 0.5 end)}

        assert.are_same(1436, QuestieCompat.GetQuestUiMapID(123))
        assert.spy(C_QuestLog.GetNextWaypoint).was.called_with(123)
    end)

    it("should fall back to the next waypoint's map when GetQuestUiMapID knows no map", function()
        _G.GetQuestUiMapID = function() return 0 end
        _G.C_QuestLog = {GetNextWaypoint = function() return 1436, 0.5, 0.5 end}

        assert.are_same(1436, QuestieCompat.GetQuestUiMapID(123))
    end)

    it("should treat map ID 0 as no map", function()
        _G.GetQuestUiMapID = function() return 0 end
        _G.C_QuestLog = {GetNextWaypoint = function() return nil end}

        assert.is_nil(QuestieCompat.GetQuestUiMapID(123))
    end)

    it("should return nil when the client has neither API", function()
        _G.GetQuestUiMapID = nil
        _G.C_QuestLog = {}

        assert.is_nil(QuestieCompat.GetQuestUiMapID(123))
    end)
end)

describe("QuestieCompat skill lines", function()
    ---@type QuestieCompat
    local QuestieCompat
    local saved

    before_each(function()
        saved = {
            C_SkillInfo = _G.C_SkillInfo,
            GetNumSkillLines = _G.GetNumSkillLines,
            GetSkillLineInfo = _G.GetSkillLineInfo,
            ExpandSkillHeader = _G.ExpandSkillHeader,
            CollapseSkillHeader = _G.CollapseSkillHeader,
        }
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        for name, value in pairs(saved) do
            _G[name] = value
        end
    end)

    describe("with C_SkillInfo", function()
        local skillLines

        before_each(function()
            _G.GetNumSkillLines, _G.GetSkillLineInfo, _G.ExpandSkillHeader = nil, nil, nil
            skillLines = {
                {skillID = 0, name = "Secondary Skills", isHeader = true, isCollapsed = true, rank = 0},
                {skillID = 762, name = "Riding", isHeader = false, isCollapsed = false, rank = 75},
            }
            _G.C_SkillInfo = {
                GetNumSkillLines = function() return #skillLines end,
                GetSkillLineInfo = function(index) return skillLines[index] end,
                ExpandSkillHeader = spy.new(function(index) skillLines[index].isCollapsed = false end),
                CollapseSkillHeader = spy.new(function(index) skillLines[index].isCollapsed = true end),
            }
        end)

        it("should return the skill line with its skill line ID", function()
            assert.are.same({"Riding", false, 75, 762}, {QuestieCompat.GetSkillLineInfo(2)})
        end)

        it("should return nothing for a missing skill line", function()
            assert.is_nil(QuestieCompat.GetSkillLineInfo(3))
        end)

        it("should count the skill lines", function()
            assert.are.equal(2, QuestieCompat.GetNumSkillLines())
        end)

        it("should expand collapsed headers", function()
            QuestieCompat.ExpandAllSkillHeaders()

            assert.spy(C_SkillInfo.ExpandSkillHeader).was.called(1)
            assert.spy(C_SkillInfo.ExpandSkillHeader).was.called_with(1)
        end)

        it("should collapse the headers that were expanded again", function()
            local collapsedHeaders = QuestieCompat.ExpandAllSkillHeaders()

            QuestieCompat.CollapseSkillHeaders(collapsedHeaders)

            assert.spy(C_SkillInfo.CollapseSkillHeader).was.called(1)
            assert.spy(C_SkillInfo.CollapseSkillHeader).was.called_with(1)
            assert.is_true(skillLines[1].isCollapsed)
        end)

        it("should not scan the skill lines when there is nothing to collapse", function()
            local getNumSkillLines = spy.new(function() return #skillLines end)
            C_SkillInfo.GetNumSkillLines = getNumSkillLines

            QuestieCompat.CollapseSkillHeaders({})

            assert.spy(getNumSkillLines).was.not_called()
            assert.spy(C_SkillInfo.CollapseSkillHeader).was.not_called()
        end)

        it("should leave headers that were expanded before expanding alone", function()
            skillLines[1].isCollapsed = false

            QuestieCompat.CollapseSkillHeaders(QuestieCompat.ExpandAllSkillHeaders())

            assert.spy(C_SkillInfo.ExpandSkillHeader).was.not_called()
            assert.spy(C_SkillInfo.CollapseSkillHeader).was.not_called()
        end)
    end)

    describe("with the Classic skill line API", function()
        before_each(function()
            _G.C_SkillInfo = nil
            _G.GetNumSkillLines = function() return 3 end
            _G.GetSkillLineInfo = function() return "Riding", false, nil, 75 end
            _G.ExpandSkillHeader = spy.new(function() end)
            _G.CollapseSkillHeader = spy.new(function() end)
        end)

        it("should return the skill line without a skill line ID", function()
            assert.are.same({"Riding", false, 75}, {QuestieCompat.GetSkillLineInfo(1)})
        end)

        it("should count the skill lines", function()
            assert.are.equal(3, QuestieCompat.GetNumSkillLines())
        end)

        it("should expand all headers at once when a header is collapsed", function()
            _G.GetSkillLineInfo = function(index) return "Header", index == 2, false end

            QuestieCompat.ExpandAllSkillHeaders()

            assert.spy(ExpandSkillHeader).was.called(1)
            assert.spy(ExpandSkillHeader).was.called_with(0)
        end)

        it("should collapse only the headers that were collapsed before expanding", function()
            local headers = {"Class Skills", "Professions", "Weapon Skills"}
            _G.GetNumSkillLines = function() return 3 end
            _G.GetSkillLineInfo = function(index) return headers[index], true, index ~= 2 end

            local collapsedHeaders = QuestieCompat.ExpandAllSkillHeaders()
            _G.GetSkillLineInfo = function(index) return headers[index], true, true end
            QuestieCompat.CollapseSkillHeaders(collapsedHeaders)

            assert.spy(CollapseSkillHeader).was.called(1)
            assert.spy(CollapseSkillHeader).was.called_with(2)
        end)

        it("should use the global collapse when C_SkillInfo lacks CollapseSkillHeader", function()
            _G.C_SkillInfo = {}
            _G.GetNumSkillLines = function() return 1 end
            _G.GetSkillLineInfo = function() return "Professions", true, true end

            QuestieCompat.CollapseSkillHeaders({Professions = true})

            assert.spy(CollapseSkillHeader).was.called_with(1)
        end)

        it("should not expand headers when all headers are expanded", function()
            _G.GetSkillLineInfo = function() return "Header", true, true end

            QuestieCompat.ExpandAllSkillHeaders()

            assert.spy(ExpandSkillHeader).was.not_called()
        end)
    end)
end)

describe("QuestieCompat quest sharing", function()
    ---@type QuestieCompat
    local QuestieCompat
    local originals, selectedIndex
    local replacedGlobals = {"C_QuestLog", "GetQuestLogIndexByID", "GetQuestLogSelection", "SelectQuestLogEntry",
        "GetQuestLogPushable", "QuestLogPushQuest"}

    before_each(function()
        originals = {}
        for _, name in ipairs(replacedGlobals) do
            originals[name] = _G[name]
        end
        selectedIndex = 1
        _G.C_QuestLog = nil
        _G.GetQuestLogIndexByID = function(questId) return questId == 783 and 4 or 0 end
        _G.GetQuestLogSelection = function() return selectedIndex end
        _G.SelectQuestLogEntry = function(index) selectedIndex = index end
        _G.GetQuestLogPushable = function() return selectedIndex == 4 end
        _G.QuestLogPushQuest = spy.new(function() assert.are.equal(4, selectedIndex) end)
        dofile("Modules/QuestieCompat.lua")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
    end)

    after_each(function()
        for _, name in ipairs(replacedGlobals) do
            _G[name] = originals[name]
        end
    end)

    describe("IsQuestPushable", function()
        it("should check the quest selected in the quest log and restore the selection", function()
            assert.is_true(QuestieCompat.IsQuestPushable(783))
            assert.are.equal(1, selectedIndex)
        end)

        it("should return false for a quest that is not in the quest log", function()
            assert.is_false(QuestieCompat.IsQuestPushable(999))
        end)

        it("should restore an empty quest log selection", function()
            selectedIndex = 0

            QuestieCompat.IsQuestPushable(783)

            assert.are.equal(0, selectedIndex)
        end)

        it("should use C_QuestLog.IsPushableQuest when available", function()
            _G.C_QuestLog = {IsPushableQuest = function(questId) return questId == 783 end}

            assert.is_true(QuestieCompat.IsQuestPushable(783))
            assert.is_false(QuestieCompat.IsQuestPushable(999))
        end)
    end)

    describe("PushQuest", function()
        it("should push the quest and restore the quest log selection", function()
            QuestieCompat.PushQuest(783)

            assert.spy(_G.QuestLogPushQuest).was.called(1)
            assert.are.equal(1, selectedIndex)
        end)

        it("should clear the selection again on the modern client when nothing was selected", function()
            local selectedQuestId = 0
            _G.C_QuestLog = {
                GetSelectedQuest = function() return selectedQuestId end,
                SetSelectedQuest = spy.new(function(questId) selectedQuestId = questId end),
                GetLogIndexForQuestID = function(questId) return questId == 783 and 4 or nil end,
                GetInfo = function(index) return index == 4 and {questID = 783, isHeader = false} or nil end,
            }
            _G.QuestLogPushQuest = spy.new(function() assert.are.equal(783, selectedQuestId) end)

            QuestieCompat.PushQuest(783)

            assert.spy(_G.QuestLogPushQuest).was.called(1)
            assert.are.equal(0, selectedQuestId)
        end)

        it("should restore an empty quest log selection after pushing", function()
            selectedIndex = 0

            QuestieCompat.PushQuest(783)

            assert.are.equal(0, selectedIndex)
        end)

        it("should not push a quest that is not in the quest log", function()
            QuestieCompat.PushQuest(999)

            assert.spy(_G.QuestLogPushQuest).was.not_called()
        end)
    end)
end)
