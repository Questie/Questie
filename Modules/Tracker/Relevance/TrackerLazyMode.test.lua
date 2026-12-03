dofile("setupTests.lua")
local match = require("luassert.match")

describe("TrackerLazyMode", function()
    ---@type TrackerLazyMode
    local TrackerLazyMode
    ---@type TrackerCollapse
    local TrackerCollapse
    local QuestRelevance, ZoneAdjacency, QuestiePlayer, TrackerUtils, TrackerQuestFrame, QuestieTracker, QuestieCombatQueue, ZoneDB
    local HBD, DistanceUtils
    local originals, originalDb, originalUnitOnTaxi, originalUnitIsDeadOrGhost, originalGetServerTime

    local ELWYNN, WESTFALL, DUSKWOOD = 12, 40, 10
    -- Maps of their own, which ZoneDB lists among the dungeons
    local DEEPRUN_TRAM, THE_DEADMINES = 2257, 1581
    -- A sub-area of Elwynn Forest that has a name of its own.
    local NORTHSHIRE = 9
    local zoneNames = {[ELWYNN] = "Elwynn Forest", [WESTFALL] = "Westfall", [DUSKWOOD] = "Duskwood"}
    local CLASS_CATEGORY = -81

    local playerZoneId, isOnTaxi, isDead, now
    -- Where the player stands in world coordinates, and the nearest target of each quest. Targets lie in a zone of
    -- the Eastern Kingdoms (continent 0) or of Kalimdor (1); distances are measured along x.
    local worldPosition, targets
    local EASTERN_KINGDOMS_ZONE, KALIMDOR_ZONE = 1001, 1002
    local continentByZoneId = {[EASTERN_KINGDOMS_ZONE] = 0, [KALIMDOR_ZONE] = 1}
    local tiers, scores, hereScores, justLeftScores, questDetails
    -- The zone and the recent zones the mode last asked QuestRelevance about, and whether it placed widespread items.
    local evaluatedZoneId, evaluatedRecent, evaluatedPlacesWidespreadItems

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
        HBD = QuestieLoader:ImportModule("HBD")
        DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
        originals = {
            GetParentZoneId = ZoneDB.GetParentZoneId, GetUiMapIdByAreaId = ZoneDB.GetUiMapIdByAreaId, IsDungeonZone = ZoneDB.IsDungeonZone,
            GetPlayerWorldPosition = HBD.GetPlayerWorldPosition, GetWorldCoordinatesFromZone = HBD.GetWorldCoordinatesFromZone,
            GetNearestSpawnForQuest = DistanceUtils.GetNearestSpawnForQuest,
            Rate = QuestRelevance.Rate, BuildPlayerContinent = ZoneAdjacency.BuildPlayerContinent,
            GetCurrentZoneId = QuestiePlayer.GetCurrentZoneId, GetZoneNameByID = TrackerUtils.GetZoneNameByID,
            questFrame = TrackerQuestFrame.questFrame, Update = QuestieTracker.Update, Queue = QuestieCombatQueue.Queue,
        }
        originalDb, originalUnitOnTaxi, originalUnitIsDeadOrGhost = Questie.db, _G.UnitOnTaxi, _G.UnitIsDeadOrGhost
        originalGetServerTime = _G.GetServerTime

        Questie.db = {
            profile = {trackerZoneSort = "lazy"},
            char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}, trackerLazyZones = {}},
        }
        playerZoneId, isOnTaxi, isDead, now = ELWYNN, false, false, 0
        tiers, scores, hereScores, justLeftScores, questDetails = {}, {}, {}, {}, {}
        _G.GetServerTime = function() return now end
        _G.UnitOnTaxi = function() return isOnTaxi end
        _G.UnitIsDeadOrGhost = function() return isDead end
        evaluatedZoneId, evaluatedRecent, evaluatedPlacesWidespreadItems = nil, nil, nil
        QuestRelevance.Rate = function(quest, zoneId, recent, placesWidespreadItems)
            evaluatedZoneId, evaluatedRecent, evaluatedPlacesWidespreadItems = zoneId, recent, placesWidespreadItems
            return tiers[quest.Id], scores[quest.Id] or 0, hereScores[quest.Id] or 0, justLeftScores[quest.Id] or 0
        end
        ZoneDB.GetParentZoneId = function(_, areaId) return areaId == NORTHSHIRE and ELWYNN or nil end
        ZoneDB.IsDungeonZone = function(areaId) return areaId == DEEPRUN_TRAM or areaId == THE_DEADMINES end
        ZoneAdjacency.BuildPlayerContinent = spy.new(function() end)
        QuestiePlayer.GetCurrentZoneId = function() return playerZoneId end
        TrackerUtils.GetZoneNameByID = function(_, zoneId) return zoneNames[zoneId] end
        TrackerQuestFrame.questFrame = {ScrollFrame = {SetVerticalScroll = spy.new(function() end)}}
        QuestieTracker.Update = spy.new(function() end)
        QuestieCombatQueue.Queue = function(_, callback) callback() end
        worldPosition, targets = {x = 0, y = 0, instance = 0}, {}
        HBD.GetPlayerWorldPosition = function() return worldPosition.x, worldPosition.y, worldPosition.instance end
        -- Like DistanceUtils: a target on another continent comes after all others, by a made-up distance.
        DistanceUtils.GetNearestSpawnForQuest = function(quest, from)
            local target = targets[quest.Id]
            if not target then
                return nil, nil, nil, 999999999
            end
            local yards = math.abs(target.x - from.x)
            if target.continent ~= from.instance then
                yards = 500000 + yards * 100
            end
            return {50, 50}, target.continent == 0 and EASTERN_KINGDOMS_ZONE or KALIMDOR_ZONE, "Target", yards
        end
        ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
        HBD.GetWorldCoordinatesFromZone = function(_, _, _, uiMapId) return 0, 0, continentByZoneId[uiMapId] end

        dofile("Modules/Tracker/TrackerCollapse.lua")
        dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
        TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
        TrackerLazyMode = QuestieLoader:ImportModule("TrackerLazyMode")
    end)

    after_each(function()
        QuestRelevance.Rate, ZoneAdjacency.BuildPlayerContinent = originals.Rate, originals.BuildPlayerContinent
        _G.GetServerTime = originalGetServerTime
        ZoneDB.GetParentZoneId, ZoneDB.GetUiMapIdByAreaId = originals.GetParentZoneId, originals.GetUiMapIdByAreaId
        ZoneDB.IsDungeonZone = originals.IsDungeonZone
        HBD.GetPlayerWorldPosition, HBD.GetWorldCoordinatesFromZone = originals.GetPlayerWorldPosition, originals.GetWorldCoordinatesFromZone
        DistanceUtils.GetNearestSpawnForQuest = originals.GetNearestSpawnForQuest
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

        it("collapse the group of the player's zone until it changes tier, without saving anything", function()
            _AddQuest(1, "Elwynn Forest", "current")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleGroup("Elwynn Forest")
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsGroupCollapsed("Elwynn Forest"))
            assert.is_nil(Questie.db.char.collapsedZones["Elwynn Forest"])

            _EnterZone(WESTFALL)
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsGroupCollapsed("Elwynn Forest"))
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

        it("lists groups without work nearby by how far their nearest target is, those without a target last, by name", function()
            for _, zoneSort in ipairs({"lazy", "lazyScoreBar"}) do
                Questie.db.profile.trackerZoneSort = zoneSort
                _EnterZone(WESTFALL)
                _AddQuest(1, "Badlands", "far")
                _AddQuest(2, "Stranglethorn Vale", "far")
                _AddQuest(3, "Stranglethorn Vale", "far")
                _AddQuest(4, "Zulu", "far")
                _AddQuest(5, "Alpha", "far")
                targets[1], targets[2], targets[3] = {x = 3000, continent = 0}, {x = 5000, continent = 0}, {x = -1000, continent = 0}

                assert.are.same({"Stranglethorn Vale", "Badlands", "Alpha", "Zulu"}, _OrderedNames(), zoneSort)
            end
        end)

        it("measures from where the player entered their zone, so moving inside it does not reorder", function()
            _EnterZone(WESTFALL)
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            targets[1], targets[2] = {x = 2000, continent = 0}, {x = -1000, continent = 0}

            worldPosition.x = 1900

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())

            _EnterZone(DUSKWOOD)

            assert.are.same({"Badlands", "Stranglethorn Vale"}, _OrderedNames())
        end)

        it("lists groups with targets only on another continent after the others, by name", function()
            _EnterZone(WESTFALL)
            _AddQuest(1, "Dustwallow Marsh", "far")
            _AddQuest(2, "Ashenvale", "far")
            _AddQuest(3, "Badlands", "far")
            -- On a continent of their own, Dustwallow Marsh would be nearer than Ashenvale.
            targets[1], targets[2], targets[3] = {x = 500, continent = 1}, {x = 900, continent = 1}, {x = 5000, continent = 0}

            assert.are.same({"Badlands", "Ashenvale", "Dustwallow Marsh"}, _OrderedNames())
        end)

        it("measures from where a trip within the zone arrived, as a hearthstone to an inn there", function()
            local originalIsInInstance = _G.IsInInstance
            _G.IsInInstance = function() return false end
            _EnterZone(WESTFALL)
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            targets[1], targets[2] = {x = 2000, continent = 0}, {x = -1000, continent = 0}

            TrackerLazyMode.OnLoadingScreenStarted()
            worldPosition.x = 1900
            TrackerLazyMode.OnLoadingScreenEnded()
            local names = _OrderedNames()
            _G.IsInInstance = originalIsInInstance

            assert.are.same({"Badlands", "Stranglethorn Vale"}, names)
        end)

        ---The player walks from where they entered Westfall to a door, and a loading screen takes them inside.
        ---@param positionInside {x: number?, y: number?, instance: number?} Empty where the game gives no position.
        local function _GoThroughDoor(zoneId, isInInstance, positionInside)
            local originalIsInInstance = _G.IsInInstance
            _G.IsInInstance = function() return false end
            _EnterZone(WESTFALL)
            worldPosition.x = 1900
            TrackerLazyMode.OnLoadingScreenStarted()
            _G.IsInInstance = function() return isInInstance end
            worldPosition = positionInside
            _EnterZone(zoneId)
            TrackerLazyMode.OnLoadingScreenEnded()
            _G.IsInInstance = originalIsInInstance
        end

        it("measures from where the player left the world map in the Deeprun Tram, a map of its own", function()
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            -- Stranglethorn Vale is nearer to the door, Badlands to where the player entered Westfall
            targets[1], targets[2] = {x = -1000, continent = 0}, {x = 2000, continent = 0}

            _GoThroughDoor(DEEPRUN_TRAM, false, {x = 0, y = 0, instance = 369})

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())
        end)

        it("measures from where the player left the world map in a dungeon, where the game gives no position", function()
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            targets[1], targets[2] = {x = -1000, continent = 0}, {x = 2000, continent = 0}

            _GoThroughDoor(THE_DEADMINES, true, {})

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())
        end)

        it("lists far groups by name where the player's position cannot be read, as in a dungeon", function()
            HBD.GetPlayerWorldPosition = function() return nil, nil, nil end
            _EnterZone(WESTFALL)
            _AddQuest(1, "Zulu", "far")
            _AddQuest(2, "Alpha", "far")
            targets[1], targets[2] = {x = 100, continent = 0}, {x = 9000, continent = 0}

            assert.are.same({"Alpha", "Zulu"}, _OrderedNames())
        end)

        it("keeps where the player entered their zone over a reload", function()
            _EnterZone(WESTFALL)
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            targets[1], targets[2] = {x = 2000, continent = 0}, {x = -1000, continent = 0}
            worldPosition.x = 1900

            dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())
        end)

        it("takes where the player stands as the entry point that zones saved by an older version lack, and keeps it", function()
            -- Still in the zone the older version saved, so no zone change notes a position
            playerZoneId = WESTFALL
            Questie.db.char.trackerLazyZones = {zoneId = WESTFALL, takenAt = 0, recentZoneIds = {}, seenAt = now}
            dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            targets[1], targets[2] = {x = 2000, continent = 0}, {x = -1000, continent = 0}

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())

            worldPosition.x = 1900

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())
            assert.are.same({x = 0, y = 0, instance = 0}, Questie.db.char.trackerLazyZones.enteredAt)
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
    describe("variants", function()
        local function _Order(zoneSort)
            Questie.db.profile.trackerZoneSort = zoneSort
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

        it("are all lazy modes", function()
            for _, zoneSort in ipairs({"lazy", "lazyNearOnly", "lazyScore", "lazyScoreOpen", "lazyScoreBar"}) do
                Questie.db.profile.trackerZoneSort = zoneSort
                assert.is_true(TrackerLazyMode.IsActive())
            end
            Questie.db.profile.trackerZoneSort = "alphabetical"
            assert.is_false(TrackerLazyMode.IsActive())
        end)

        it("list a group pulled up only by a quest without a location among the near ones as built, after the categories with near only", function()
            _AddQuest(1, "Zulu", "neighbour")
            _AddQuest(2, "Alpha", "noLocation")
            _AddQuest(3, "Warrior", "noLocation", CLASS_CATEGORY)
            _AddQuest(4, "Bravo", "far")

            assert.are.same({"Zulu", "Alpha", "Warrior", "Bravo"}, _Order("lazy"))
            assert.are.same({"Zulu", "Warrior", "Alpha", "Bravo"}, _Order("lazyNearOnly"))
        end)

        it("order groups by their summed score with the score variant, whatever the counts", function()
            -- Two quests next door pull Zulu up by 1; one quest in the player's zone pulls Alpha up by 1 too,
            -- and a third of a quest more (an item from three zones) puts Mike first.
            _AddQuest(1, "Zulu", "neighbour")
            _AddQuest(2, "Zulu", "neighbour")
            _AddQuest(3, "Alpha", "current")
            _AddQuest(4, "Mike", "current")
            _AddQuest(5, "Mike", "far")
            _AddQuest(6, "Bravo", "far")
            scores[1], scores[2], scores[3], scores[4], scores[5] = 0.5, 0.5, 0.9, 1, 1 / 3

            assert.are.same({"Mike", "Zulu", "Alpha", "Bravo"}, _Order("lazyScore"))
        end)

        it("list groups with specific work in the player's zone first with the score variant, whatever is nearby", function()
            -- Hillsbrad: two quests to turn in right here, against seven from the zone the player came from.
            _AddQuest(1, "Stormwind City", "current")
            _AddQuest(2, "Stormwind City", "current")
            _AddQuest(3, "Stormwind City", "neighbour")
            for questId = 4, 10 do
                _AddQuest(questId, "Wetlands", "recent")
                scores[questId] = 0.5
            end
            -- Spider legs drop here, but also in five other zones: work here, yet nothing specific.
            _AddQuest(11, "Duskwood", "current")
            _AddQuest(12, "Badlands", "far")
            scores[1], scores[2], scores[3], scores[11] = 1, 1, 0.5, 1 / 6
            hereScores[1], hereScores[2] = 1, 1

            assert.are.same({"Stormwind City", "Wetlands", "Duskwood", "Badlands"}, _Order("lazyScore"))
        end)

        it("list groups with specific work in the zone just left next with the score variant, after work here", function()
            -- Alterac Mountains after Hillsbrad: two turn-ins in Southshore, against six quests from two zones back.
            _AddQuest(1, "Stormwind City", "neighbour")
            _AddQuest(2, "Stormwind City", "neighbour")
            for questId = 3, 8 do
                _AddQuest(questId, "Wetlands", "recent")
                scores[questId] = 0.25
            end
            _AddQuest(9, "Alterac Mountains", "current")
            scores[1], scores[2], scores[9] = 0.5, 0.5, 1
            justLeftScores[1], justLeftScores[2] = 1, 1
            hereScores[9] = 1

            assert.are.same({"Alterac Mountains", "Stormwind City", "Wetlands"}, _Order("lazyScore"))
        end)

        it("place items from many zones only in the score variants", function()
            _AddQuest(1, "Duskwood", "far")

            for zoneSort, places in pairs({lazy = false, lazyNearOnly = false, lazyScore = true, lazyScoreOpen = true, lazyScoreBar = true}) do
                Questie.db.profile.trackerZoneSort = zoneSort
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.equal(places, evaluatedPlacesWidespreadItems == true, zoneSort)
            end
        end)

        it("fold a quest in a zone the player was in before like one next door", function()
            _AddQuest(1, "Westfall", "recent")
            Questie.db.profile.trackerZoneSort = "lazyScore"

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(TrackerCollapse.IsQuestCollapsed(1))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Westfall"))
        end)
    end)

    describe("recent zones", function()
        before_each(function()
            Questie.db.profile.trackerZoneSort = "lazyScore"
            _AddQuest(1, "Elwynn Forest", "current")
            TrackerLazyMode.Evaluate(questDetails)
        end)

        it("hold the zones the player stayed in before, most recent first", function()
            now = 100
            _EnterZone(WESTFALL)
            now = 300
            _EnterZone(DUSKWOOD)
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
        end)

        it("leave out a zone the player only passed through", function()
            now = 100
            _EnterZone(WESTFALL)
            now = 130
            _EnterZone(DUSKWOOD)
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.same({ELWYNN}, evaluatedRecent)
        end)

        it("drop the zone the player is in again", function()
            now = 100
            _EnterZone(WESTFALL)
            now = 300
            _EnterZone(ELWYNN)
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.same({WESTFALL}, evaluatedRecent)
        end)

        it("are not used by the other lazy modes", function()
            Questie.db.profile.trackerZoneSort = "lazy"
            now = 100
            _EnterZone(WESTFALL)
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_nil(evaluatedRecent)
        end)

        describe("after a trip", function()
            local HBD, originalGetPlayerWorldPosition, originalIsInInstance
            local worldX, worldY, inInstance

            ---A loading screen that ends with the player at the given place.
            local function _LoadingScreen(x, y, zoneId)
                TrackerLazyMode.OnLoadingScreenStarted()
                worldX, worldY, playerZoneId = x, y, zoneId
                TrackerLazyMode.OnLoadingScreenEnded()
            end

            before_each(function()
                HBD = QuestieLoader:ImportModule("HBD")
                originalGetPlayerWorldPosition, originalIsInInstance = HBD.GetPlayerWorldPosition, _G.IsInInstance
                worldX, worldY, inInstance = 0, 0, false
                HBD.GetPlayerWorldPosition = function() return worldX, worldY, 0 end
                _G.IsInInstance = function() return inInstance end
                -- In Westfall now, after a stay in Elwynn Forest
                now = 100
                _EnterZone(WESTFALL)
                now = 300
            end)

            after_each(function()
                HBD.GetPlayerWorldPosition, _G.IsInInstance = originalGetPlayerWorldPosition, originalIsInInstance
            end)

            it("forget the zones before a flight when the player lands", function()
                isOnTaxi = true
                _EnterZone(DUSKWOOD)
                isOnTaxi = false
                TrackerLazyMode.UpdatePlayerZone()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
                assert.are.equal(DUSKWOOD, evaluatedZoneId)
            end)

            it("forget them also after a flight that crosses no zone border", function()
                -- Taking off: the player loses control on the taxi
                isOnTaxi = true
                TrackerLazyMode.UpdatePlayerZone()
                isOnTaxi = false
                TrackerLazyMode.UpdatePlayerZone()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
                assert.are.equal(WESTFALL, evaluatedZoneId)
            end)

            it("forget them after a loading screen that moves the player, as a hearthstone does", function()
                _LoadingScreen(2000, 0, DUSKWOOD)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
                assert.are.equal(DUSKWOOD, evaluatedZoneId)
            end)

            it("forget them also after a trip within the zone, and save that", function()
                _LoadingScreen(1000, 0, WESTFALL)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
                assert.are.same({}, Questie.db.char.trackerLazyZones.recentZoneIds)
            end)

            it("do not bring back the zone before the trip when the client reports the new zone a moment late", function()
                _LoadingScreen(5000, 0, WESTFALL)
                now = 310
                _EnterZone(DUSKWOOD)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
            end)

            it("count again from the zone of arrival: a trip forgets once", function()
                _LoadingScreen(2000, 0, DUSKWOOD)
                now = 500
                _EnterZone(ELWYNN)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({DUSKWOOD}, evaluatedRecent)
            end)

            it("forget them after a loading screen to another continent, however near the coordinates", function()
                TrackerLazyMode.OnLoadingScreenStarted()
                HBD.GetPlayerWorldPosition = function() return 0, 50, 1 end
                playerZoneId = DUSKWOOD
                TrackerLazyMode.OnLoadingScreenEnded()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
            end)

            it("measure how far the player moved in both directions", function()
                _LoadingScreen(0, 2000, DUSKWOOD)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
            end)

            it("are kept when the position cannot be read after the loading screen", function()
                TrackerLazyMode.OnLoadingScreenStarted()
                HBD.GetPlayerWorldPosition = function() return nil, nil, nil end
                TrackerLazyMode.OnLoadingScreenEnded()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({ELWYNN}, evaluatedRecent)
            end)

            it("are kept after a loading screen that leaves the player where they stood", function()
                _LoadingScreen(100, 0, WESTFALL)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({ELWYNN}, evaluatedRecent)
            end)

            it("are kept when the player releases the spirit to a graveyard", function()
                isDead = true
                _LoadingScreen(2000, 0, DUSKWOOD)
                isDead = false
                TrackerLazyMode.UpdatePlayerZone()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)

            it("are kept when the loading screen leads into or out of a dungeon", function()
                TrackerLazyMode.OnLoadingScreenStarted()
                worldX, inInstance = 2000, true
                TrackerLazyMode.OnLoadingScreenEnded()
                TrackerLazyMode.OnLoadingScreenStarted()
                worldX, inInstance = 0, false
                TrackerLazyMode.OnLoadingScreenEnded()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({ELWYNN}, evaluatedRecent)
            end)

            it("are kept when only the end of a loading screen is seen, as after a reload", function()
                worldX, playerZoneId = 2000, DUSKWOOD
                TrackerLazyMode.OnLoadingScreenEnded()
                TrackerLazyMode.UpdatePlayerZone()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)
        end)

        describe("over a reload", function()
            local function _Reload()
                -- A reload starts the module afresh; only the saved variables stay
                dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")
            end

            it("are kept, with the zone the player is in", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 300
                _EnterZone(DUSKWOOD)

                _Reload()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
                assert.are.equal(DUSKWOOD, evaluatedZoneId)
            end)

            it("keep counting the stay in the zone the player is in", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 160
                _Reload()
                TrackerLazyMode.Evaluate(questDetails)

                now = 200
                _EnterZone(DUSKWOOD)
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)

            it("are kept after a long stay in one zone while the tracker was in use", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 300
                _EnterZone(DUSKWOOD)
                now = 300 + 60 * 60
                TrackerLazyMode.Evaluate(questDetails)

                _Reload()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({WESTFALL, ELWYNN}, evaluatedRecent)
            end)

            it("are forgotten after a break of more than half an hour", function()
                now = 100
                _EnterZone(WESTFALL)
                now = 300
                _EnterZone(DUSKWOOD)
                TrackerLazyMode.Evaluate(questDetails)

                now = 300 + 31 * 60
                _Reload()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.same({}, evaluatedRecent)
            end)

            it("keep the zone the player was in before a reload during a flight", function()
                now = 100
                _EnterZone(WESTFALL)
                isOnTaxi, playerZoneId = true, DUSKWOOD

                _Reload()
                TrackerLazyMode.Evaluate(questDetails)

                assert.are.equal(WESTFALL, evaluatedZoneId)
            end)
        end)
    end)
    describe("without folding (lazyScoreOpen)", function()
        before_each(function()
            Questie.db.profile.trackerZoneSort = "lazyScoreOpen"
        end)

        it("collapses no quest and no group, however far away", function()
            _AddQuest(1, "Elwynn Forest", "current")
            _AddQuest(4, "Duskwood", "far")

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Duskwood"))
            assert.is_false(questDetails[4].isCollapsed)
        end)

        it("still orders the groups like the score mode", function()
            _AddQuest(1, "Alpha", "far")
            _AddQuest(2, "Mike", "neighbour")
            _AddQuest(3, "Elwynn Forest", "current")
            scores[2] = 0.5
            TrackerLazyMode.Evaluate(questDetails)
            local groups = {{name = "Alpha", questIds = {}}, {name = "Mike", questIds = {}}, {name = "Elwynn Forest", questIds = {}}}

            TrackerLazyMode.OrderGroups(groups)

            assert.are.same({"Elwynn Forest", "Mike", "Alpha"}, {groups[1].name, groups[2].name, groups[3].name})
        end)

        it("saves a click on a far quest for good, as without lazy mode", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleQuest(4, "Duskwood")

            assert.is_true(Questie.db.char.collapsedQuests[4])
            assert.is_true(TrackerCollapse.IsQuestCollapsed(4))
        end)

        it("saves a click on a group header for good, as without lazy mode", function()
            _AddQuest(4, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerCollapse.ToggleGroup("Duskwood")

            assert.is_true(Questie.db.char.collapsedZones["Duskwood"])
        end)
    end)

    describe("with far quests behind a bar (lazyScoreBar)", function()
        before_each(function()
            Questie.db.profile.trackerZoneSort = "lazyScoreBar"
        end)

        it("puts only the quests far away behind the bar, and collapses nothing", function()
            _AddQuest(1, "Elwynn Forest", "current")
            _AddQuest(2, "Warrior", "noLocation")
            _AddQuest(3, "Westfall", "neighbour")
            _AddQuest(4, "Westfall", "recent")
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(6, "Duskwood", "neighbour")

            TrackerLazyMode.Evaluate(questDetails)

            assert.are.same({false, false, false, false, true}, {
                questDetails[1].isBehindBar, questDetails[2].isBehindBar, questDetails[3].isBehindBar,
                questDetails[4].isBehindBar, questDetails[5].isBehindBar,
            })
            assert.is_false(TrackerCollapse.IsQuestCollapsed(5))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Duskwood"))
        end)

        it("shows every quest of a group with only far quests, also when a hidden quest of it is near", function()
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(6, "Duskwood", "far")
            _AddQuest(7, "Duskwood", "neighbour").isShown = false

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(questDetails[5].isBehindBar)
            assert.is_false(questDetails[6].isBehindBar)
        end)

        it("does not let a far quest kept open give a group with only far quests a bar", function()
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(6, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            questDetails[5].quest.Objectives[1].Collected = 1
            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(questDetails[5].isBehindBar)
            assert.is_false(questDetails[6].isBehindBar)
        end)

        it("keeps the bar in the group of the player's zone, which is listed first, also when all its quests are far", function()
            _AddQuest(1, "Elwynn Forest", "far")
            _AddQuest(2, "Elwynn Forest", "far")

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_true(questDetails[1].isBehindBar)
            assert.is_true(questDetails[2].isBehindBar)
        end)

        it("leaves quests the tracker does not show out of the bars, also one alone in its group", function()
            _AddQuest(1, "Westfall", "neighbour")
            _AddQuest(5, "Duskwood", "far").isShown = false

            TrackerLazyMode.Evaluate(questDetails)

            assert.is_false(questDetails[1].isBehindBar)
        end)

        it("keeps far quests in front of the bar while they are timed, focused, just accepted or progressed", function()
            _AddQuest(9, "Duskwood", "neighbour")
            _AddQuest(4, "Duskwood", "far").quest.trackTimedQuest = true
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(7, "Duskwood", "far")
            _AddQuest(8, "Duskwood", "far")
            Questie.db.char.TrackerFocus = 5
            TrackerLazyMode.Evaluate(questDetails)

            _AddQuest(6, "Duskwood", "far")
            questDetails[7].quest.Objectives[1].Collected = 1
            TrackerLazyMode.Evaluate(questDetails)

            assert.are.same({false, false, false, false, true}, {
                questDetails[4].isBehindBar, questDetails[5].isBehindBar, questDetails[6].isBehindBar,
                questDetails[7].isBehindBar, questDetails[8].isBehindBar,
            })
        end)

        it("is the only lazy mode with a bar", function()
            _AddQuest(4, "Duskwood", "current")
            _AddQuest(5, "Duskwood", "far")

            for _, zoneSort in ipairs({"lazy", "lazyNearOnly", "lazyScore", "lazyScoreOpen"}) do
                Questie.db.profile.trackerZoneSort = zoneSort
                TrackerLazyMode.Evaluate(questDetails)

                assert.is_false(questDetails[5].isBehindBar, zoneSort)
            end
            Questie.db.profile.trackerZoneSort = "lazyScoreBar"
            TrackerLazyMode.Evaluate(questDetails)
            assert.is_true(questDetails[5].isBehindBar)
        end)

        it("keeps a bar the player opened until they enter another zone", function()
            _AddQuest(4, "Duskwood", "neighbour")
            _AddQuest(5, "Duskwood", "far")
            TrackerLazyMode.Evaluate(questDetails)

            TrackerLazyMode.SetBarOpen("Duskwood", true)
            TrackerLazyMode.Evaluate(questDetails)
            -- The zone is also checked after every stun and on resurrection
            _EnterZone(ELWYNN)
            assert.is_true(TrackerLazyMode.IsBarOpen("Duskwood"))

            _EnterZone(WESTFALL)
            assert.is_false(TrackerLazyMode.IsBarOpen("Duskwood"))
        end)
    end)

    describe("arranging the quests of a group", function()
        local QuestieLib, originalTypePriority, QuestSort

        ---A quest of one group, as Evaluate leaves it.
        local function _Arranged(questId, level, isBehindBar, isCollapsed)
            return {quest = {Id = questId, level = level}, isBehindBar = isBehindBar, isCollapsed = isCollapsed or false}
        end

        before_each(function()
            QuestieLib = QuestieLoader:ImportModule("QuestieLib")
            originalTypePriority = QuestieLib.GetQuestTypeSuffixPriority
            QuestieLib.GetQuestTypeSuffixPriority = function() return 0 end
            dofile("Modules/Tracker/Sorter/QuestSort.lua")
            QuestSort = QuestieLoader:ImportModule("QuestSort")

            -- In front of the bar 1 and 2, behind it 3, 4 and 5; levels and accept order disagree
            questDetails = {
                [1] = _Arranged(1, 10, false), [2] = _Arranged(2, 5, false),
                [3] = _Arranged(3, 30, true), [4] = _Arranged(4, 20, true), [5] = _Arranged(5, 25, true),
            }
            for questId, acceptOrder in pairs({[1] = 1, [2] = 2, [3] = 5, [4] = 3, [5] = 4}) do
                questDetails[questId].acceptOrder = acceptOrder
            end
        end)

        after_each(function()
            QuestieLib.GetQuestTypeSuffixPriority = originalTypePriority
        end)

        ---@return QuestGroup group The one group, arranged with the latest accepted quests first as the quest sort
        local function _ArrangeByLatest()
            local group = {name = "Duskwood", questIds = {1, 2, 3, 4, 5}, questIdsBehindBar = {}}
            TrackerLazyMode.ArrangeQuests({group}, questDetails, QuestSort.Get("latest", false))
            return group
        end

        it("splits the quests at the bar, the ones in front by the quest sort and the ones behind by level", function()
            local group = _ArrangeByLatest()

            assert.are.same({2, 1}, group.questIds)
            assert.are.same({4, 5, 3}, group.questIdsBehindBar)
        end)

        it("orders the quests behind the bar by the quest sort as well when the player chose so", function()
            Questie.db.profile.trackerLazyBehindBarOrder = "questSort"

            local group = _ArrangeByLatest()

            assert.are.same({3, 5, 4}, group.questIdsBehindBar)
        end)

        it("lists the quests that show their objectives first, on both sides of the bar", function()
            questDetails[2].isCollapsed, questDetails[4].isCollapsed = true, true

            local group = _ArrangeByLatest()

            assert.are.same({1, 2}, group.questIds)
            assert.are.same({5, 3, 4}, group.questIdsBehindBar)
        end)
    end)
end)
