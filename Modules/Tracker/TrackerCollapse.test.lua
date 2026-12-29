dofile("setupTests.lua")

describe("TrackerCollapse", function()
    ---@type TrackerCollapse
    local TrackerCollapse
    local originalChar

    before_each(function()
        originalChar = Questie.db.char
        Questie.db.char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}}

        dofile("Modules/Tracker/TrackerCollapse.lua")
        TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
    end)

    after_each(function()
        Questie.db.char = originalChar
    end)

    describe("quests", function()
        it("predicts automatic collapse without persisting it and keeps live timers visible", function()
            local profile = Questie.db.profile
            local before = profile.collapseCompletedQuests
            local quest = {Id = 7, Objectives = {}, IsComplete = function() return 1 end}
            profile.collapseCompletedQuests = false
            assert.is_false(TrackerCollapse.ShouldAutoCollapse(quest))

            profile.collapseCompletedQuests = true
            assert.is_true(TrackerCollapse.ShouldAutoCollapse(quest))
            quest.trackTimedQuest = true
            assert.is_true(TrackerCollapse.IsMinimizable(quest))
            assert.is_false(TrackerCollapse.ShouldAutoCollapse(quest))
            assert.is_false(TrackerCollapse.IsQuestCollapsed(quest.Id))
            profile.collapseCompletedQuests = before
        end)

        it("only minimizes a quest flagged complete with neutral log status when it has no objectives", function()
            local quest = {Id = 7, isComplete = true, Objectives = {{}}, IsComplete = function() return 0 end}
            assert.is_false(TrackerCollapse.IsMinimizable(quest))
            quest.Objectives = {}
            assert.is_true(TrackerCollapse.IsMinimizable(quest))
        end)

        it("are expanded unless they were collapsed", function()
            Questie.db.char.collapsedQuests[2] = true
            -- Earlier versions saved false for a quest expanded from the tracker menu.
            Questie.db.char.collapsedQuests[3] = false

            assert.is_false(TrackerCollapse.IsQuestCollapsed(1))
            assert.is_true(TrackerCollapse.IsQuestCollapsed(2))
            assert.is_false(TrackerCollapse.IsQuestCollapsed(3))
        end)

        it("can be collapsed and expanded", function()
            TrackerCollapse.CollapseQuest(1)
            assert.is_true(TrackerCollapse.IsQuestCollapsed(1))

            TrackerCollapse.SetQuestCollapsed(1, false)
            assert.is_false(TrackerCollapse.IsQuestCollapsed(1))
            assert.is_nil(Questie.db.char.collapsedQuests[1])

            TrackerCollapse.SetQuestCollapsed(1, true)
            assert.is_true(TrackerCollapse.IsQuestCollapsed(1))
        end)

        it("toggle between collapsed and expanded", function()
            TrackerCollapse.ToggleQuest(1, "Wetlands")
            assert.is_true(TrackerCollapse.IsQuestCollapsed(1))

            TrackerCollapse.ToggleQuest(1, "Wetlands")
            assert.is_false(TrackerCollapse.IsQuestCollapsed(1))
        end)

        it("join and leave the quests their group collapsed together when toggled one by one", function()
            Questie.db.char.minAllQuestsInZone["Wetlands"] = {[1] = true}

            TrackerCollapse.ToggleQuest(2, "Wetlands")
            assert.are.same({[1] = true, [2] = true}, Questie.db.char.minAllQuestsInZone["Wetlands"])

            Questie.db.char.collapsedQuests[1] = true
            TrackerCollapse.ToggleQuest(1, "Wetlands")
            assert.are.same({[2] = true}, Questie.db.char.minAllQuestsInZone["Wetlands"])
        end)

        it("do not start a list of quests collapsed together for a group that has none", function()
            TrackerCollapse.ToggleQuest(1, "Wetlands")

            assert.is_nil(Questie.db.char.minAllQuestsInZone["Wetlands"])
        end)
    end)

    describe("achievements", function()
        it("saves a collapsed achievement with the quests and clears it on the next click", function()
            TrackerCollapse.ToggleAchievement(1050, "Achievements")

            assert.is_true(TrackerCollapse.IsAchievementCollapsed(1050))
            assert.is_true(Questie.db.char.collapsedQuests[1050])

            TrackerCollapse.ToggleAchievement(1050, "Achievements")

            assert.is_false(TrackerCollapse.IsAchievementCollapsed(1050))
            assert.is_nil(Questie.db.char.collapsedQuests[1050])
        end)
    end)

    describe("groups", function()
        it("are expanded unless they were collapsed", function()
            Questie.db.char.collapsedZones["Wetlands"] = true

            assert.is_true(TrackerCollapse.IsGroupCollapsed("Wetlands"))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Duskwood"))
        end)

        it("toggle between collapsed and expanded", function()
            TrackerCollapse.ToggleGroup("Wetlands")
            assert.is_true(TrackerCollapse.IsGroupCollapsed("Wetlands"))

            TrackerCollapse.ToggleGroup("Wetlands")
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Wetlands"))
            assert.is_nil(Questie.db.char.collapsedZones["Wetlands"])
        end)
    end)
end)
