dofile("setupTests.lua")

describe("UnavailableQuests", function()
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieLib
    local QuestieLib
    ---@type QuestieCompat
    local QuestieCompat
    ---@type QuestStartItems
    local QuestStartItems
    ---@type UnavailableQuests
    local UnavailableQuests

    local originals
    local questData
    local itemCounts

    before_each(function()
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        QuestStartItems = QuestieLoader:ImportModule("QuestStartItems")
        originals = {
            QueryQuestSingle = QuestieDB.QueryQuestSingle,
            IsDoable = QuestieDB.IsDoable,
            IsPreQuestSingleFulfilled = QuestieDB.IsPreQuestSingleFulfilled,
            GetEffectiveQuestLevel = QuestieLib.GetEffectiveQuestLevel,
            GetItemCount = QuestieCompat.GetItemCount,
            GetQuestGreenRange = QuestieCompat.GetQuestGreenRange,
            startItems = QuestStartItems.startItems,
        }

        questData = {}
        itemCounts = {}
        Questie.db.char.complete = {}
        QuestieDB.QueryQuestSingle = function(questId, key)
            return questData[questId] and questData[questId][key]
        end
        QuestieDB.IsPreQuestSingleFulfilled = function(_, preQuestSingle)
            for _, preQuestId in ipairs(preQuestSingle) do
                if Questie.db.char.complete[preQuestId] then
                    return true
                end
            end
            return false
        end
        QuestieDB.IsDoable = function() return true end
        QuestieCompat.GetItemCount = function(itemId) return itemCounts[itemId] or 0 end
        QuestieCompat.GetQuestGreenRange = function() return 5 end
        QuestStartItems.startItems = {}

        dofile("Modules/Quest/AvailableQuests/UnavailableQuests.lua")
        UnavailableQuests = QuestieLoader:ImportModule("UnavailableQuests")
    end)

    after_each(function()
        QuestieDB.QueryQuestSingle = originals.QueryQuestSingle
        QuestieDB.IsDoable = originals.IsDoable
        QuestieDB.IsPreQuestSingleFulfilled = originals.IsPreQuestSingleFulfilled
        QuestieLib.GetEffectiveQuestLevel = originals.GetEffectiveQuestLevel
        QuestieCompat.GetItemCount = originals.GetItemCount
        QuestieCompat.GetQuestGreenRange = originals.GetQuestGreenRange
        QuestStartItems.startItems = originals.startItems
    end)

    describe("GetMissingStartItems", function()
        it("should return nil for a quest without start items", function()
            assert.is_nil(UnavailableQuests.GetMissingStartItems(1))
        end)

        it("should return the start items the player carries too few of", function()
            QuestStartItems.startItems = {[1] = {{100, 1}, {200, 3}}}
            itemCounts = {[100] = 1, [200] = 2}

            assert.are_same({{200, 3}}, UnavailableQuests.GetMissingStartItems(1))
        end)

        it("should return nil once the player carries every start item", function()
            QuestStartItems.startItems = {[1] = {{100, 1}}}
            itemCounts = {[100] = 1}

            assert.is_nil(UnavailableQuests.GetMissingStartItems(1))
        end)
    end)

    describe("GetLevelReason", function()
        local PLAYER_LEVEL = 10

        it("should return the required level of a quest a few levels above the player", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 14, 12, 0 end

            assert.are_same({kind = "level", requiredLevel = 12}, UnavailableQuests.GetLevelReason(1, PLAYER_LEVEL, 5))
        end)

        it("should return nil for a quest beyond the player's green range", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 18, 16, 0 end

            assert.is_nil(UnavailableQuests.GetLevelReason(1, PLAYER_LEVEL, 5))
        end)

        it("should return nil for a quest the player has the level for", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 4, 4, 0 end

            assert.is_nil(UnavailableQuests.GetLevelReason(1, PLAYER_LEVEL, 1))
        end)

        it("should return nil for a quest below the lowest level the player chose to show", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 4, 12, 0 end

            assert.is_nil(UnavailableQuests.GetLevelReason(1, PLAYER_LEVEL, 5))
        end)

        it("should return nil for a quest the player is too high for", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 14, 12, 9 end

            assert.is_nil(UnavailableQuests.GetLevelReason(1, PLAYER_LEVEL, 5))
        end)

        it("should use the quest level when the required level is missing", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 12, 0, 0 end

            assert.are_same({kind = "level", requiredLevel = 12}, UnavailableQuests.GetLevelReason(1, PLAYER_LEVEL, 5))
        end)
    end)

    describe("GetPreQuestReason", function()
        local reachable

        local function IsReachable(questId)
            return reachable[questId] == true
        end

        before_each(function()
            reachable = {}
        end)

        it("should return the missing pre-quest the player can do now", function()
            questData[1] = {preQuestSingle = {2}}
            reachable[2] = true

            assert.are_same({kind = "preQuest", questIds = {2}}, UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return nil when the missing pre-quest is out of reach itself", function()
            questData[1] = {preQuestSingle = {2}}

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return only the reachable ones when one of several pre-quests is enough", function()
            questData[1] = {preQuestSingle = {2, 3}}
            reachable[3] = true

            assert.are_same({kind = "preQuest", questIds = {3}}, UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return nil when the pre-quest is already done", function()
            questData[1] = {preQuestSingle = {2}}
            Questie.db.char.complete[2] = true

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return every missing quest of a pre-quest group when all are reachable", function()
            questData[1] = {preQuestGroup = {2, 3, 4}}
            Questie.db.char.complete[2] = true
            reachable[3], reachable[4] = true, true

            assert.are_same({kind = "preQuest", questIds = {3, 4}}, UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return nil when one missing quest of a pre-quest group is out of reach", function()
            questData[1] = {preQuestGroup = {3, 4}}
            reachable[3] = true

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should count a group entry as done when a quest exclusive to it is done", function()
            questData[1] = {preQuestGroup = {3, 4}}
            questData[3] = {exclusiveTo = {5}}
            Questie.db.char.complete[5] = true
            reachable[4] = true

            assert.are_same({kind = "preQuest", questIds = {4}}, UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return a reachable quest exclusive to a missing group entry", function()
            questData[1] = {preQuestGroup = {3, 4}}
            questData[3] = {exclusiveTo = {5}}
            reachable[4], reachable[5] = true, true
            local seenCompleted
            QuestieDB.IsDoable = function()
                seenCompleted = Questie.db.char.complete[5]
                return true
            end

            assert.are_same({kind = "preQuest", questIds = {5, 4}}, UnavailableQuests.GetPreQuestReason(1, IsReachable))
            assert.is_true(seenCompleted)
        end)

        it("should prefer a group entry's own quest over one exclusive to it", function()
            questData[1] = {preQuestGroup = {3}}
            questData[3] = {exclusiveTo = {5}}
            reachable[3], reachable[5] = true, true

            assert.are_same({kind = "preQuest", questIds = {3}}, UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should not take an exclusive quest for a negative group entry", function()
            questData[1] = {preQuestGroup = {-3}}
            questData[3] = {exclusiveTo = {5}}
            reachable[5] = true

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should return nil for a quest without pre-quests", function()
            questData[1] = {}

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should check the other requirements as if the pre-quests were done", function()
            questData[1] = {preQuestSingle = {2}}
            reachable[2] = true
            local seenCompleted
            QuestieDB.IsDoable = function()
                seenCompleted = Questie.db.char.complete[2]
                return true
            end

            UnavailableQuests.GetPreQuestReason(1, IsReachable)

            assert.is_true(seenCompleted)
            -- The real completed quests are back afterwards
            assert.is_nil(Questie.db.char.complete[2])
        end)

        it("should return nil when the quest is blocked for good apart from its pre-quests", function()
            questData[1] = {preQuestSingle = {2}}
            reachable[2] = true
            QuestieDB.IsDoable = function() return false end

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
        end)

        it("should restore the completed quests when IsDoable fails", function()
            questData[1] = {preQuestSingle = {2}}
            reachable[2] = true
            local completed = Questie.db.char.complete
            QuestieDB.IsDoable = function() error("broken") end

            assert.is_nil(UnavailableQuests.GetPreQuestReason(1, IsReachable))
            assert.are_equal(completed, Questie.db.char.complete)
        end)
    end)
end)
