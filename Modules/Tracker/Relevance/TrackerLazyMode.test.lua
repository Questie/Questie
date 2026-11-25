dofile("setupTests.lua")
local match = require("luassert.match")

describe("TrackerLazyMode", function()
    ---@type TrackerLazyMode
    local TrackerLazyMode
    ---@type TrackerCollapse
    local TrackerCollapse
    local QuestRelevance, ZoneAdjacency, QuestiePlayer, TrackerUtils, TrackerQuestFrame, QuestieTracker, QuestieCombatQueue, ZoneDB
    local originals, originalDb, originalUnitOnTaxi, originalUnitIsDeadOrGhost

    local ELWYNN, WESTFALL, DUSKWOOD = 12, 40, 10
    -- A sub-area of Elwynn Forest that has a name of its own.
    local NORTHSHIRE = 9
    local zoneNames = {[ELWYNN] = "Elwynn Forest", [WESTFALL] = "Westfall", [DUSKWOOD] = "Duskwood"}
    local CLASS_CATEGORY = -81

    local playerZoneId, isOnTaxi, isDead
    local tiers, questDetails
    -- The zone the mode last asked QuestRelevance about.
    local evaluatedZoneId

    ---Adds a tracked quest that the tracker draws.
    ---@param tier QuestTier What QuestRelevance says about the quest; change `tiers[questId]` to move it.
    ---@param zoneOrSort number? A zone by default; a negative ID for a category.
    local function _AddQuest(questId, groupName, tier, zoneOrSort)
        tiers[questId] = tier
        questDetails[questId] = {
            quest = {Id = questId, Objectives = {{Collected = 0, Completed = false}}, zoneOrSort = zoneOrSort or ELWYNN},
            zoneName = groupName,
            isShown = true,
        }
        return questDetails[questId]
    end

    local function _EnterZone(zoneId)
        playerZoneId = zoneId
        TrackerLazyMode.UpdatePlayerZone()
    end

    before_each(function()
        QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
        ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        TrackerQuestFrame = QuestieLoader:ImportModule("TrackerQuestFrame")
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        originals = {
            GetParentZoneId = ZoneDB.GetParentZoneId,
            GetTier = QuestRelevance.GetTier, BuildPlayerContinent = ZoneAdjacency.BuildPlayerContinent,
            GetCurrentZoneId = QuestiePlayer.GetCurrentZoneId, GetZoneNameByID = TrackerUtils.GetZoneNameByID,
            questFrame = TrackerQuestFrame.questFrame, Update = QuestieTracker.Update, Queue = QuestieCombatQueue.Queue,
        }
        originalDb, originalUnitOnTaxi, originalUnitIsDeadOrGhost = Questie.db, _G.UnitOnTaxi, _G.UnitIsDeadOrGhost

        Questie.db = {
            profile = {trackerZoneSort = "lazy"},
            char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}},
        }
        playerZoneId, isOnTaxi, isDead = ELWYNN, false, false
        tiers, questDetails = {}, {}
        _G.UnitOnTaxi = function() return isOnTaxi end
        _G.UnitIsDeadOrGhost = function() return isDead end
        evaluatedZoneId = nil
        QuestRelevance.GetTier = function(quest, zoneId)
            evaluatedZoneId = zoneId
            return tiers[quest.Id]
        end
        ZoneDB.GetParentZoneId = function(_, areaId) return areaId == NORTHSHIRE and ELWYNN or nil end
        ZoneAdjacency.BuildPlayerContinent = spy.new(function() end)
        QuestiePlayer.GetCurrentZoneId = function() return playerZoneId end
        TrackerUtils.GetZoneNameByID = function(_, zoneId) return zoneNames[zoneId] end
        TrackerQuestFrame.questFrame = {ScrollFrame = {SetVerticalScroll = spy.new(function() end)}}
        QuestieTracker.Update = spy.new(function() end)
        QuestieCombatQueue.Queue = function(_, callback) callback() end

        dofile("Modules/Tracker/TrackerCollapse.lua")
        dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
        TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
        TrackerLazyMode = QuestieLoader:ImportModule("TrackerLazyMode")
    end)

    after_each(function()
        QuestRelevance.GetTier, ZoneAdjacency.BuildPlayerContinent = originals.GetTier, originals.BuildPlayerContinent
        ZoneDB.GetParentZoneId = originals.GetParentZoneId
        QuestiePlayer.GetCurrentZoneId, TrackerUtils.GetZoneNameByID = originals.GetCurrentZoneId, originals.GetZoneNameByID
        TrackerQuestFrame.questFrame, QuestieTracker.Update, QuestieCombatQueue.Queue = originals.questFrame, originals.Update, originals.Queue
        Questie.db, _G.UnitOnTaxi, _G.UnitIsDeadOrGhost = originalDb, originalUnitOnTaxi, originalUnitIsDeadOrGhost
    end)

    describe("quests", function()
        it("show their objectives in the player's zone and without a location, and only their title further away", function()
            _AddQuest(1, "Elwynn Forest", "current")
            _AddQuest(2, "Warrior", "noLocation")
            _AddQuest(3, "Westfall", "neighbour")
            _AddQuest(4, "Duskwood", "far")

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(1))
            assert.is_false(TrackerCollapse.IsQuestCollapsed(2))
            assert.is_true(TrackerCollapse.IsQuestCollapsed(3))
            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))
        end)

        it("tell the sorter their tier and whether they are collapsed", function()
            _AddQuest(1, "Elwynn Forest", "current")
            _AddQuest(4, "Duskwood", "far")

            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal("current", questDetails[1].tier)
            assert.is_false(questDetails[1].isCollapsed)
            assert.are.equal("far", questDetails[4].tier)
            assert.is_true(questDetails[4].isCollapsed)
        end)

        it("stay collapsed for good when the player collapsed them outside the mode", function()
            _AddQuest(1, "Elwynn Forest", "current")
            Questie.db.char.collapsedQuests[1] = true

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(questDetails[1].isCollapsed)
        end)

        it("are left alone while the mode is not chosen", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            Questie.db.profile.trackerZoneSort = "alphabetical"

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
        end)

        it("show their objectives far away while they are timed or focused", function()
            _AddQuest(4, "Duskwood", "far").quest.trackTimedQuest = true
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(6, "Duskwood", "far")
            Questie.db.char.TrackerFocus = 5

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_false(TrackerCollapse.IsQuestCollapsed(5))
            assert.is_true(TrackerCollapse.IsQuestCollapsed(6))
        end)

        it("show their objectives after being accepted, until the player enters another zone", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)
            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))

            _AddQuest(5, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(5))
            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))

            _EnterZone(WESTFALL)
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(5))
        end)

        it("show their objectives after progress the mode did not expect, until their tier changes", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            questDetails[4].quest.Objectives[1].Collected = 1
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))

            TrackerLazyMode.Evaluate(questDetails)
            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))

            tiers[4] = "neighbour"
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))
        end)
    end)

    describe("achievements", function()
        it("are not folded away, also when a far quest has the same ID", function()
            _AddQuest(1050, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(1050))
            assert.is_false(TrackerCollapse.IsAchievementCollapsed(1050))
        end)

        it("are collapsed for good by a click", function()
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleAchievement(1050, "Achievements")

            assert.is_true(TrackerCollapse.IsAchievementCollapsed(1050))
            assert.is_true(Questie.db.char.collapsedQuests[1050])
        end)
    end)

    describe("groups", function()
        it("show only their header when every quest the tracker draws is far and collapsed", function()
            _AddQuest(1, "Duskwood", "far")
            _AddQuest(2, "Duskwood", "far")
            _AddQuest(3, "Duskwood", "current").isShown = false
            _AddQuest(4, "Westfall", "far")
            _AddQuest(5, "Westfall", "neighbour")
            _AddQuest(6, "Redridge Mountains", "far")
            _AddQuest(7, "Redridge Mountains", "far")
            Questie.db.char.TrackerFocus = 7

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsGroupCollapsed("Duskwood"))
            -- A quest next door lists its title, and a focused quest shows its objectives.
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Westfall"))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Redridge Mountains"))
        end)

        it("without quests are never collapsed by the mode", function()
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsGroupCollapsed("Achievements"))
        end)
    end)

    describe("clicks on a quest", function()
        it("expand a far quest until its tier changes, without saving anything", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(4, "Duskwood")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_nil(Questie.db.char.collapsedQuests[4])

            tiers[4] = "neighbour"
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))
        end)

        it("collapse a quest in the player's zone for good", function()
            _AddQuest(1, "Elwynn Forest", "current")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(1, "Elwynn Forest")

            assert.is_true(Questie.db.char.collapsedQuests[1])

            tiers[1] = "far"
            TrackerLazyMode.Evaluate(questDetails)
            tiers[1] = "current"
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(1))
        end)

        it("collapse a far quest that is shown open until its tier changes, without saving anything", function()
            _AddQuest(4, "Duskwood", "far")
            Questie.db.char.TrackerFocus = 4
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(4, "Duskwood")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_nil(Questie.db.char.collapsedQuests[4])

            tiers[4] = "neighbour"
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
        end)

        it("expand a far quest that was collapsed for good, and forget the lasting collapse", function()
            _AddQuest(4, "Duskwood", "far")
            Questie.db.char.collapsedQuests[4] = true
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(4, "Duskwood")

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_nil(Questie.db.char.collapsedQuests[4])
        end)

        it("collapse a quest without a location for good", function()
            _AddQuest(2, "Warrior", "noLocation", CLASS_CATEGORY)
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(2, "Warrior")

            assert.is_true(Questie.db.char.collapsedQuests[2])
        end)

        it("leave a quest alone that already shows the wanted state, as when a whole group is collapsed", function()
            _AddQuest(3, "Westfall", "neighbour")
            _AddQuest(4, "Westfall", "far")
            Questie.db.char.collapsedQuests[4] = true
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.SetQuestCollapsed(3, true)
            TrackerCollapse.SetQuestCollapsed(4, true)

            -- Nothing is saved for the quest the mode folds, and the lasting collapse of the other one stays.
            assert.is_nil(Questie.db.char.collapsedQuests[3])
            assert.is_true(Questie.db.char.collapsedQuests[4])
        end)

        it("expand a folded quest when a whole group is expanded", function()
            _AddQuest(3, "Westfall", "neighbour")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.SetQuestCollapsed(3, false)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(3))
        end)

        it("return a quest to what the mode shows on the second click", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(4, "Duskwood")
            TrackerCollapse.ToggleQuest(4, "Duskwood")

            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_nil(Questie.db.char.collapsedQuests[4])
        end)
    end)

    describe("clicks on a group header", function()
        it("expand a group that shows only its header until the group gets nearer", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleGroup("Duskwood")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsGroupCollapsed("Duskwood"))
            assert.is_nil(Questie.db.char.collapsedZones["Duskwood"])

            tiers[4] = "neighbour"
            TrackerLazyMode.Evaluate(questDetails)
            tiers[4] = "far"
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsGroupCollapsed("Duskwood"))
        end)

        it("collapse the group of the player's zone for good", function()
            _AddQuest(1, "Elwynn Forest", "current")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleGroup("Elwynn Forest")

            assert.is_true(Questie.db.char.collapsedZones["Elwynn Forest"])
        end)

        it("collapse another group with quests nearby until its tier changes, without saving anything", function()
            _AddQuest(3, "Westfall", "neighbour")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleGroup("Westfall")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsGroupCollapsed("Westfall"))
            assert.is_nil(Questie.db.char.collapsedZones["Westfall"])

            _EnterZone(WESTFALL)
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsGroupCollapsed("Westfall"))
        end)
    end)

    describe("the player's zone", function()
        before_each(function()
            _AddQuest(1, "Elwynn Forest", "current")
        end)

        it("is taken over with the first evaluation, which also asks for the borders of the continent", function()
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(1)
        end)

        it("redraws the tracker from the top when the player enters another zone, and asks for its borders", function()
            TrackerLazyMode.Evaluate(questDetails)

            _EnterZone(WESTFALL)

            assert.spy(QuestieTracker.Update).was.called(1)
            assert.spy(TrackerQuestFrame.questFrame.ScrollFrame.SetVerticalScroll).was.called_with(match._, 0)

            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(WESTFALL, evaluatedZoneId)
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(2)
        end)

        it("does nothing when the zone has not changed", function()
            TrackerLazyMode.Evaluate(questDetails)

            TrackerLazyMode.UpdatePlayerZone()
            TrackerLazyMode.Evaluate(questDetails)

            assert.spy(QuestieTracker.Update).was.not_called()
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(1)
        end)

        it("counts a sub-area with a name of its own as its zone", function()
            TrackerLazyMode.Evaluate(questDetails)

            _EnterZone(NORTHSHIRE)
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(QuestieTracker.Update).was.not_called()
        end)

        it("stays as it was during a flight and while the player is dead", function()
            TrackerLazyMode.Evaluate(questDetails)

            isOnTaxi = true
            _EnterZone(WESTFALL)
            TrackerLazyMode.Evaluate(questDetails)
            assert.are.equal(ELWYNN, evaluatedZoneId)

            isOnTaxi, isDead = false, true
            _EnterZone(DUSKWOOD)
            TrackerLazyMode.Evaluate(questDetails)
            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(QuestieTracker.Update).was.not_called()

            -- Landing or resurrecting takes over the zone the player is in by then.
            isDead = false
            TrackerLazyMode.UpdatePlayerZone()
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(DUSKWOOD, evaluatedZoneId)
            assert.spy(QuestieTracker.Update).was.called(1)
        end)

        it("is caught up by the next tracker update when no event follows a flight", function()
            TrackerLazyMode.Evaluate(questDetails)
            isOnTaxi = true
            _EnterZone(WESTFALL)

            isOnTaxi = false
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(WESTFALL, evaluatedZoneId)
        end)

        it("is not looked up again by tracker updates while the player walks inside a zone", function()
            TrackerLazyMode.Evaluate(questDetails)

            -- Without an event the player is assumed to still be where the last event left them.
            playerZoneId = WESTFALL
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(ELWYNN, evaluatedZoneId)
        end)

        it("is followed without redrawing while the mode is not chosen, so it is right when the mode is switched on", function()
            TrackerLazyMode.Evaluate(questDetails)
            Questie.db.profile.trackerZoneSort = "alphabetical"

            _EnterZone(WESTFALL)

            assert.spy(QuestieTracker.Update).was.not_called()
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(1)

            Questie.db.profile.trackerZoneSort = "lazy"
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(WESTFALL, evaluatedZoneId)
        end)

        it("stays as it was when the zone cannot be read, and the tracker still draws", function()
            TrackerLazyMode.Evaluate(questDetails)
            QuestiePlayer.GetCurrentZoneId = function() error("No AreaId found for UiMapId: 999") end

            TrackerLazyMode.UpdatePlayerZone()
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.equal(ELWYNN, evaluatedZoneId)
        end)
    end)

    describe("OrderGroups", function()
        local function _OrderedNames()
            TrackerLazyMode.Evaluate(questDetails)
            local groups, seen = {}, {}
            for _, details in pairs(questDetails) do
                if not seen[details.zoneName] then
                    seen[details.zoneName] = true
                    groups[#groups + 1] = {name = details.zoneName, questIds = {}}
                end
            end

            TrackerLazyMode.OrderGroups(groups)

            local names = {}
            for index, group in ipairs(groups) do
                names[index] = group.name
            end
            return names
        end

        it("lists the player's zone first, then the nearest groups, then categories, then far zones", function()
            _EnterZone(WESTFALL)
            _EnterZone(ELWYNN)
            _AddQuest(1, "Elwynn Forest", "current")
            _AddQuest(2, "Stormwind City", "current")
            _AddQuest(3, "Stormwind City", "current")
            _AddQuest(4, "Stormwind City", "far")
            _AddQuest(5, "Westfall", "neighbour")
            _AddQuest(6, "Redridge Mountains", "neighbour")
            _AddQuest(7, "Warrior", "noLocation", CLASS_CATEGORY)
            _AddQuest(8, "Blacksmithing", "far", CLASS_CATEGORY)
            _AddQuest(9, "The Deadmines", "far")
            _AddQuest(10, "Loch Modan", "far")

            assert.are.same({
                "Elwynn Forest",
                "Stormwind City", -- two quests with work in Elwynn Forest
                "Westfall", -- as near as Redridge Mountains, but the player just came from there
                "Redridge Mountains",
                "Warrior", -- a category with something to show
                "Blacksmithing", -- a category that shows only its header
                "Loch Modan",
                "The Deadmines",
            }, _OrderedNames())
        end)

        it("ranks groups with equal work in the player's zone by their work next door, then by name", function()
            _AddQuest(1, "Zulu", "neighbour")
            _AddQuest(2, "Zulu", "neighbour")
            _AddQuest(3, "Mike", "neighbour")
            _AddQuest(4, "Alpha", "neighbour")

            assert.are.same({"Zulu", "Alpha", "Mike"}, _OrderedNames())
        end)

        it("ranks a category with work in the player's zone like a zone", function()
            _AddQuest(1, "Westfall", "neighbour")
            _AddQuest(2, "Warrior", "current", CLASS_CATEGORY)

            assert.are.same({"Warrior", "Westfall"}, _OrderedNames())
        end)

        it("keeps a group in place when the player expands or collapses it", function()
            _AddQuest(1, "Alpha", "far")
            _AddQuest(2, "Mike", "neighbour")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleGroup("Alpha")
            TrackerCollapse.ToggleGroup("Mike")

            assert.are.same({"Mike", "Alpha"}, _OrderedNames())
        end)

        it("keeps a far group in place and open when the player expands one of its quests and collapses it again", function()
            _AddQuest(1, "Loch Modan", "far")
            _AddQuest(2, "Loch Modan", "far")
            _AddQuest(3, "Warrior", "far", CLASS_CATEGORY)
            TrackerLazyMode.Evaluate(questDetails)
            TrackerCollapse.ToggleGroup("Loch Modan")

            TrackerCollapse.ToggleQuest(1, "Loch Modan")

            -- Categories come before zones that show only their header.
            assert.are.same({"Warrior", "Loch Modan"}, _OrderedNames())
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Loch Modan"))

            TrackerCollapse.ToggleQuest(1, "Loch Modan")

            assert.are.same({"Warrior", "Loch Modan"}, _OrderedNames())
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Loch Modan"))
        end)
    end)
end)
