dofile("setupTests.lua")
dofile("Modules/Quest/ActiveQuests.lua")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
local stub = require("luassert.stub")

describe("QuestFinisher", function()
    ---@type QuestieDB
    local QuestieDB
    ---@type ZoneDB
    local ZoneDB
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type QuestieTooltips
    local QuestieTooltips
    ---@type QuestieMap
    local QuestieMap
    ---@type QuestieEvent
    local QuestieEvent

    ---@type QuestFinisher
    local QuestFinisher

    local match = require("luassert.match")
    local _ = match._ -- any match
    local isQuestFlaggedCompletedMock
    local originalWarning
    local originalError

    before_each(function()
        originalWarning = Questie.Warning
        originalError = Questie.Error
        Questie.db.char.complete = {}
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")

        isQuestFlaggedCompletedMock = stub(QuestieLoader:ImportModule("QuestieCompat"), "IsQuestFlaggedCompleted",
            function() return false end)
        QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
        QuestieDB.IsActiveEventQuest = function() return false end
        QuestieDB.IsPvPQuest = function() return false end
        QuestieDB.IsDungeonQuest = function() return false end
        ZoneDB.IsDungeonZone = function() return false end
        QuestieEvent.IsEventQuest = function() return false end
        QuestieEvent.IsEventActiveForQuest = function() return false end
        QuestieEvent.CanQuestBeTurnedInOutsideOfEvent = function() return false end
        QuestieMap.DrawWorldIcon = spy.new(function() end)
        QuestieMap.DrawWaypoints = spy.new(function() end)
        QuestieMap.GetFramesForQuest = function() return {} end
        ActiveQuests.Reset()
        QuestiePlayer.GetCurrentZoneId = function()
            return 440
        end
        QuestieTooltips.lookupByKey = {}

        dofile("Modules/Quest/QuestFinisher.lua")
        QuestFinisher = QuestieLoader:ImportModule("QuestFinisher")
    end)

    after_each(function()
        isQuestFlaggedCompletedMock:revert()
        Questie.Warning = originalWarning
        Questie.Error = originalError
    end)

    it("should use the name returned by the tooltip registration for a finisher without a name", function()
        ActiveQuests.Add(1)
        QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() return "MissingName (m_123)" end)
        QuestieDB.GetNPC = spy.new(function() return {id = 123, spawns = {[1] = {{50, 50}}}} end)
        QuestieDB.GetObject = spy.new(function() end)
        local quest = {Id = 1, Finisher = {NPC = {123}}, IsComplete = function() return 1 end, IsRepeatable = false}

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, nil, 123, "m_123", "Finisher")
        assert.is_equal("MissingName (m_123)", QuestieMap.DrawWorldIcon.calls[1].vals[2].Name)
    end)

    it("should add NPC finisher", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function(_, id)
            if id == 123 then
                return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
            else
                return {id = 456, name = "Test Finisher 2", spawns = {[2] = {{60, 60}}}}
            end
        end)
        QuestieDB.GetObject = spy.new(function() end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123, 456},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher 2", 456, "m_456", "Finisher")
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 2, 60, 60, nil)

        local firstIconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_COMPLETE, firstIconData.Icon)

        local secondIconData = QuestieMap.DrawWorldIcon.calls[2].vals[2]
        assert.is_equal(Questie.ICON_TYPE_COMPLETE, secondIconData.Icon)
    end)

    it("should add object finisher", function()
        ActiveQuests.Add(1)
        QuestieDB.GetObject = spy.new(function(_, id)
            if id == 123 then
                return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
            else
                return {id = 456, name = "Test Finisher 2", spawns = {[2] = {{60, 60}}}}
            end
        end)
        QuestieDB.GetNPC = spy.new(function() end)
        local quest = {
            Id = 1,
            Finisher = {
                GameObject = {123, 456},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "o_123", "Finisher")
        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher 2", 456, "o_456", "Finisher")
        assert.spy(QuestieDB.GetNPC).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 2, 60, 60, nil)

        local firstIconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_COMPLETE, firstIconData.Icon)

        local secondIconData = QuestieMap.DrawWorldIcon.calls[2].vals[2]
        assert.is_equal(Questie.ICON_TYPE_COMPLETE, secondIconData.Icon)
    end)

    it("should add mixed finisher", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function(_, id)
            if id == 123 then
                return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
            else
                return {id = 456, name = "Test Finisher 2", spawns = {[2] = {{60, 60}}}}
            end
        end)
        QuestieDB.GetObject = spy.new(function(_, id)
            if id == 789 then
                return {id = 789, name = "Test Finisher 3", spawns = {[3] = {{70, 70}}}}
            else
                return {id = 987, name = "Test Finisher 4", spawns = {[4] = {{80, 80}}}}
            end
        end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123, 456},
                GameObject = {789, 987}
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher 2", 456, "m_456", "Finisher")
        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher 3", 789, "o_789", "Finisher")
        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher 4", 987, "o_987", "Finisher")
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 2, 60, 60, nil)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 3, 70, 70, nil)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 4, 80, 80, nil)
    end)

    it("should add finisher with waypoints", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function()
            return {
                id = 123,
                name = "Test Finisher",
                spawns = {[1] = {{50, 50}}},
                waypoints = {[1] = {{{10, 10}, {20, 20}}}}
            }
        end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 10, 10)
        assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, _, "m_123", {{{10, 10}, {20, 20}}}, 1)
    end)

    it("should add finisher for dungeon location", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function() return {id = 123, name = "Test Finisher", spawns = {[1] = {{-1, -1}}}} end)
        ZoneDB.GetDungeonLocation = spy.new(function() return {{2, 60, 60}} end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 2, 60, 60)
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()

        local iconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_COMPLETE, iconData.Icon)
    end)

    it("should add NPC finisher for PvP quests", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function()
            return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
        end)
        QuestieDB.GetObject = spy.new(function() end)
        QuestieDB.IsPvPQuest = spy.new(function() return true end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)

        local firstIconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_PVPQUEST_COMPLETE, firstIconData.Icon)
    end)

    it("should add NPC finisher for dungeon quests", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function()
            return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
        end)
        QuestieDB.GetObject = spy.new(function() end)
        QuestieDB.IsDungeonQuest = spy.new(function() return true end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = false
        }

        QuestFinisher.AddFinisher(quest)

        local firstIconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_DUNGEONQUEST_COMPLETE, firstIconData.Icon)
    end)

    it("should add NPC finisher for repeatable quests", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function()
            return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
        end)
        QuestieDB.GetObject = spy.new(function() end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
            IsRepeatable = true
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)

        local firstIconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_REPEATABLE_COMPLETE, firstIconData.Icon)
    end)

    it("should not add finisher if quest is not in the players quest log", function()
        ActiveQuests.Reset()
        local quest = {
            Id = 1,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()
    end)

    it("should not add finisher when IsQuestFlaggedCompleted is true", function()
        ActiveQuests.Add(1)
        isQuestFlaggedCompletedMock.returns(true)
        local quest = {
            Id = 1,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()
    end)

    it("should not add finisher when quest is already complete", function()
        ActiveQuests.Add(1)
        Questie.db.char.complete[1] = true
        local quest = {
            Id = 1,
            IsComplete = function()
                return 1
            end,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()
    end)

    it("should not add finisher when quest is an event quest but event is not active", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function() end)
        QuestieDB.GetObject = spy.new(function() end)
        QuestieEvent.IsEventQuest = function() return true end
        QuestieEvent.IsEventActiveForQuest = function() return false end
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
        assert.spy(QuestieDB.GetNPC).was.not_called()
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()
    end)

    it("should add finisher when quest is an event quest and event is not active but can be turned in outside of event", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function()
            return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}}
        end)
        QuestieDB.GetObject = spy.new(function() end)
        QuestieEvent.IsEventQuest = function() return true end
        QuestieEvent.IsEventActiveForQuest = function() return false end
        QuestieEvent.CanQuestBeTurnedInOutsideOfEvent = function() return true end
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, 1, "Test Finisher", 123, "m_123", "Finisher")
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)

        local iconData = QuestieMap.DrawWorldIcon.calls[1].vals[2]
        assert.is_equal(Questie.ICON_TYPE_EVENTQUEST_COMPLETE, iconData.Icon)
    end)

    it("should not add finisher when quest has no finisher", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function() end)
        QuestieDB.GetObject = spy.new(function() end)
        local quest = {
            Id = 1,
            Finisher = {},
            IsComplete = function()
                return 1
            end,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
        assert.spy(QuestieDB.GetNPC).was.not_called()
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()
    end)

    it("restores removed NPC and object tooltips without duplicating pins or registrations", function()
        local quest = {
            Id = 1, Finisher = {NPC = {123}, GameObject = {456}}, Objectives = {}, SpecialObjectives = {},
            IsComplete = function() return 1 end,
        }
        ActiveQuests.Add(1, quest)
        QuestieDB.GetQuest = function() return quest end
        QuestieDB.GetNPC = function() return {id = 123, name = "Guard", spawns = {[1] = {{50, 50}}}} end
        QuestieDB.GetObject = function() return {id = 456, name = "Chest", spawns = {[1] = {{40, 40}}}} end
        QuestieLoader:ImportModule("SecretUnitTooltipCache").Invalidate = function() end
        dofile("Modules/Tooltips/Tooltip.lua")
        QuestFinisher.AddFinisher(quest)
        QuestieMap.GetFramesForQuest = function() return {{data = {Id = 1, Type = "complete"}}} end

        -- Hiding an untracked turn-in leaves its buttons in the pool and removes its tooltips.
        QuestieTooltips:RemoveQuest(1)
        assert.is_nil(QuestieTooltips.lookupByKey.m_123)
        assert.is_nil(QuestieTooltips.lookupByKey.o_456)
        QuestFinisher.AddFinisher(quest)
        QuestFinisher.AddFinisher(quest)

        assert.is_truthy(QuestieTooltips.lookupByKey.m_123)
        assert.is_truthy(QuestieTooltips.lookupByKey.o_456)
        assert.are.equal(2, #QuestieTooltips.lookupKeysByQuestId[1])
        assert.spy(QuestieMap.DrawWorldIcon).was.called(2)
    end)

    it("should add finisher when the quest's drawn icons are not its turn-in icons", function()
        ActiveQuests.Add(1)
        QuestieDB.GetNPC = spy.new(function() return {id = 123, name = "Test Finisher", spawns = {[1] = {{50, 50}}}} end)
        QuestieMap.GetFramesForQuest = function()
            return {
                QuestieFrame1 = {data = {Id = 1, Type = "monster"}}, -- an objective icon
                QuestieFrame2 = {data = {Id = 2, Type = "complete"}}, -- another quest's turn-in
                QuestieFrame3 = {}, -- unloaded
            }
        end
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieMap.DrawWorldIcon).was.called(1)
        assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 50, 50, nil)
    end)

    it("should warn and not add a finisher when its NPC is missing in DB", function()
        ActiveQuests.Add(1)
        Questie.Warning = spy.new(function() end)
        Questie.Error = spy.new(function() end)
        QuestieDB.GetNPC = spy.new(function() return nil end)
        QuestieDB.GetObject = spy.new(function() end)
        local quest = {
            Id = 1,
            Finisher = {
                NPC = {123},
            },
            IsComplete = function()
                return 1
            end,
        }

        QuestFinisher.AddFinisher(quest)

        assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
        assert.spy(QuestieDB.GetNPC).was.called_with(QuestieDB, 123)
        assert.spy(QuestieDB.GetObject).was.not_called()
        assert.spy(QuestieMap.DrawWorldIcon).was.not_called()
        assert.spy(QuestieMap.DrawWaypoints).was.not_called()
        assert.spy(Questie.Warning).was.called_with("Finisher NPC", 123, "for quest:", 1, "is not in the DB")
        assert.spy(Questie.Error).was.not_called()
    end)

    describe("hostile faction finishers", function()
        local originalFaction

        local function _MockNpcs(npcs)
            QuestieDB.GetNPC = spy.new(function(_, id)
                return {id = id, name = "NPC " .. id, friendlyToFaction = npcs[id], spawns = {[1] = {{id, id}}}}
            end)
            QuestieDB.GetObject = spy.new(function() end)
        end

        local function _Quest(finisherNpcs)
            return {Id = 1, Finisher = {NPC = finisherNpcs}, IsComplete = function() return 1 end}
        end

        before_each(function()
            originalFaction = QuestiePlayer.faction
            ActiveQuests.Add(1)
        end)

        after_each(function()
            QuestiePlayer.faction = originalFaction
        end)

        it("should only add the friendly finisher for an Alliance player", function()
            QuestiePlayer.faction = "Alliance"
            _MockNpcs({[10] = "A", [20] = "H"})

            QuestFinisher.AddFinisher(_Quest({10, 20}))

            assert.spy(QuestieMap.DrawWorldIcon).was.called(1)
            assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 10, 10, nil)
        end)

        it("should only add the friendly finisher for a Horde player", function()
            QuestiePlayer.faction = "Horde"
            _MockNpcs({[10] = "A", [20] = "H"})

            QuestFinisher.AddFinisher(_Quest({10, 20}))

            assert.spy(QuestieMap.DrawWorldIcon).was.called(1)
            assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 20, 20, nil)
        end)

        it("should keep neutral finishers for an Alliance player", function()
            QuestiePlayer.faction = "Alliance"
            _MockNpcs({[10] = "AH", [20] = "H", [30] = nil})

            QuestFinisher.AddFinisher(_Quest({10, 20, 30}))

            assert.spy(QuestieMap.DrawWorldIcon).was.called(2)
            assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 10, 10, nil)
            assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 30, 30, nil)
        end)

        it("should still add a hostile finisher when it is the quest's only finisher", function()
            QuestiePlayer.faction = "Alliance"
            _MockNpcs({[20] = "H"})

            QuestFinisher.AddFinisher(_Quest({20}))

            assert.spy(QuestieMap.DrawWorldIcon).was.called(1)
            assert.spy(QuestieMap.DrawWorldIcon).was.called_with(QuestieMap, _, 1, 20, 20, nil)
        end)
    end)
end)
