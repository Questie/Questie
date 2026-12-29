dofile("setupTests.lua")

describe("RelevanceSort", function()
    ---@type TrackerCollapse
    local TrackerCollapse
    ---@type DistantQuestSummary
    local DistantQuestSummary
    local QuestRelevance, ZoneAdjacency, QuestiePlayer, ZoneDB, ZoneHistory, Sorter
    local HBD, DistanceUtils
    local queueUpdate, scrollToTop
    local originals, originalDb

    local ELWYNN, WESTFALL, DUSKWOOD = 12, 40, 10
    -- Maps of their own, which ZoneDB lists among the dungeons
    local DEEPRUN_TRAM, THE_DEADMINES = 2257, 1581
    local zoneNames = {[ELWYNN] = "Elwynn Forest", [WESTFALL] = "Westfall", [DUSKWOOD] = "Duskwood"}
    local CLASS_CATEGORY = -81

    local playerZoneId, isOnTaxi
    -- Targets lie along the x-axis in the Eastern Kingdoms (0) or Kalimdor (1).
    local worldPosition, targets
    local EASTERN_KINGDOMS_ZONE, KALIMDOR_ZONE = 1001, 1002
    local continentByZoneId = {[EASTERN_KINGDOMS_ZONE] = 0, [KALIMDOR_ZONE] = 1}
    local tiers, scores, hereScores, justLeftScores
    ---@type table<QuestId, QuestSortDetails>
    local questDetails
    local evaluatedZoneId

    ---Use the quest ID as its level to make the default order predictable.
    ---@param questId QuestId
    ---@param groupName string
    ---@param tier QuestTier Change `tiers[questId]` to simulate a change in the remaining work.
    ---@param zoneOrSort? number A negative ID marks a category.
    ---@return QuestSortDetails
    local function _AddQuest(questId, groupName, tier, zoneOrSort)
        tiers[questId] = tier
        questDetails[questId] = {
            quest = {Id = questId, level = questId, Objectives = {{Collected = 0, Completed = false}}, zoneOrSort = zoneOrSort or ELWYNN},
            zoneName = groupName,
            isShown = true,
        }
        return questDetails[questId]
    end

    ---@param zoneId AreaId
    local function _EnterZone(zoneId)
        playerZoneId = zoneId
        ZoneHistory.UpdatePlayerZone()
    end

    local function _Reload()
        dofile("Modules/Tracker/Relevance/Summary/DistantQuestSummary.lua")
        DistantQuestSummary = QuestieLoader:ImportModule("DistantQuestSummary")
        dofile("Modules/Tracker/Relevance/ZoneHistory.lua")
        dofile("Modules/Tracker/Relevance/RelevanceSort.lua")
        ---@type RelevanceSort
        local RelevanceSort = QuestieLoader:ImportModule("RelevanceSort")
        RelevanceSort.Initialize(queueUpdate, scrollToTop)
    end

    ---@return QuestGroup[]
    local function _Sort()
        return Sorter.Sort(questDetails, Sorter.GetSorts())
    end

    before_each(function()
        QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
        ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        ZoneHistory = QuestieLoader:ImportModule("ZoneHistory")
        Sorter = QuestieLoader:ImportModule("Sorter")
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        HBD = QuestieLoader:ImportModule("HBD")
        DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
        originals = {
            GetServerTime = _G.GetServerTime, UnitOnTaxi = _G.UnitOnTaxi, UnitIsDeadOrGhost = _G.UnitIsDeadOrGhost,
            IsInInstance = _G.IsInInstance,
            GetParentZoneId = ZoneDB.GetParentZoneId, GetUiMapIdByAreaId = ZoneDB.GetUiMapIdByAreaId, IsDungeonZone = ZoneDB.IsDungeonZone,
            GetPlayerWorldPosition = HBD.GetPlayerWorldPosition, GetWorldCoordinatesFromZone = HBD.GetWorldCoordinatesFromZone,
            GetNearestSpawnForQuest = DistanceUtils.GetNearestSpawnForQuest,
            Rate = QuestRelevance.Rate, BuildPlayerContinent = ZoneAdjacency.BuildPlayerContinent,
            GetCurrentZoneId = QuestiePlayer.GetCurrentZoneId, GetZoneName = ZoneDB.GetZoneName,
        }
        originalDb = Questie.db

        Questie.db = {
            profile = {trackerZoneSort = "relevance", trackerQuestSort = "level", trackerSummarizeDistantQuests = false},
            char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}, trackerLazyZones = {}},
        }
        playerZoneId, isOnTaxi = ELWYNN, false
        tiers, scores, hereScores, justLeftScores, questDetails = {}, {}, {}, {}, {}
        _G.GetServerTime = function() return 0 end
        _G.UnitOnTaxi = function() return isOnTaxi end
        _G.UnitIsDeadOrGhost = function() return false end
        _G.IsInInstance = function() return false end
        evaluatedZoneId = nil
        ---@param quest TrackerQuest
        ---@param zoneId AreaId?
        QuestRelevance.Rate = function(quest, zoneId)
            evaluatedZoneId = zoneId
            return tiers[quest.Id], scores[quest.Id] or 0, hereScores[quest.Id] or 0, justLeftScores[quest.Id] or 0
        end
        ZoneDB.GetParentZoneId = function() end
        ---@param areaId AreaId
        ZoneDB.IsDungeonZone = function(areaId) return areaId == DEEPRUN_TRAM or areaId == THE_DEADMINES end
        ZoneAdjacency.BuildPlayerContinent = spy.new(function() end)
        QuestiePlayer.GetCurrentZoneId = function() return playerZoneId end
        ---@param zoneId AreaId
        ZoneDB.GetZoneName = function(zoneId) return zoneNames[zoneId] end
        queueUpdate, scrollToTop = spy.new(function() end), spy.new(function() end)
        worldPosition, targets = {x = 0, y = 0, instance = 0}, {}
        HBD.GetPlayerWorldPosition = function() return worldPosition.x, worldPosition.y, worldPosition.instance end
        -- Like DistanceUtils: a target on another continent comes after all others, by a made-up distance.
        ---@param quest TrackerQuest
        ---@param from WorldPosition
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
        ---@param _ ZoneDB
        ---@param zoneId AreaId
        ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
        ---@param _self HBD
        ---@param _x number
        ---@param _y number
        ---@param uiMapId UiMapId
        HBD.GetWorldCoordinatesFromZone = function(_self, _x, _y, uiMapId) return 0, 0, continentByZoneId[uiMapId] end

        dofile("Modules/Tracker/TrackerCollapse.lua")
        dofile("Modules/Tracker/Sorter/Sorter.lua")
        dofile("Modules/Tracker/Sorter/QuestSort.lua")
        dofile("Modules/Tracker/Sorter/ZoneSort.lua")
        TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
        _Reload()
    end)

    after_each(function()
        QuestRelevance.Rate, ZoneAdjacency.BuildPlayerContinent = originals.Rate, originals.BuildPlayerContinent
        _G.GetServerTime, _G.IsInInstance = originals.GetServerTime, originals.IsInInstance
        _G.UnitOnTaxi, _G.UnitIsDeadOrGhost = originals.UnitOnTaxi, originals.UnitIsDeadOrGhost
        ZoneDB.GetParentZoneId, ZoneDB.GetUiMapIdByAreaId = originals.GetParentZoneId, originals.GetUiMapIdByAreaId
        ZoneDB.IsDungeonZone = originals.IsDungeonZone
        HBD.GetPlayerWorldPosition, HBD.GetWorldCoordinatesFromZone = originals.GetPlayerWorldPosition, originals.GetWorldCoordinatesFromZone
        DistanceUtils.GetNearestSpawnForQuest = originals.GetNearestSpawnForQuest
        QuestiePlayer.GetCurrentZoneId, ZoneDB.GetZoneName = originals.GetCurrentZoneId, originals.GetZoneName
        Questie.db = originalDb
    end)

    describe("tracker updates after travel", function()
        before_each(function()
            _AddQuest(1, "Elwynn Forest", "current")
        end)

        it("uses the current zone and requests its continent's borders on the first sort", function()
            _Sort()

            assert.are.equal(ELWYNN, evaluatedZoneId)
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(1)
        end)

        it("redraws the tracker from the top when the player enters another zone, and asks for its borders", function()
            _Sort()

            _EnterZone(WESTFALL)

            assert.spy(queueUpdate).was.called(1)
            assert.spy(scrollToTop).was.called_with()

            _Sort()

            assert.are.equal(WESTFALL, evaluatedZoneId)
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(2)
        end)

        it("skips the redraw and border lookup when the zone stays the same", function()
            _Sort()

            ZoneHistory.UpdatePlayerZone()
            _Sort()

            assert.spy(queueUpdate).was.not_called()
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(1)
        end)

        it("picks up travel during another sort without scrolling or redrawing that sort", function()
            _Sort()
            Questie.db.profile.trackerZoneSort = "alphabetical"

            _EnterZone(WESTFALL)

            assert.spy(queueUpdate).was.not_called()
            assert.spy(scrollToTop).was.not_called()
            assert.spy(ZoneAdjacency.BuildPlayerContinent).was.called(1)

            Questie.db.profile.trackerZoneSort = "relevance"
            _Sort()

            assert.are.equal(WESTFALL, evaluatedZoneId)
        end)

        it("ignores a pending border callback after switching to another sort", function()
            _Sort()
            local onBuilt = ZoneAdjacency.BuildPlayerContinent.calls[1].vals[1]
            Questie.db.profile.trackerZoneSort = "alphabetical"
            onBuilt()
            assert.spy(queueUpdate).was.not_called()
        end)

        it("redraws when the borders are ready without resetting the scroll position", function()
            _Sort()

            local onBuilt = ZoneAdjacency.BuildPlayerContinent.calls[1].vals[1]
            onBuilt()

            assert.spy(queueUpdate).was.called(1)
            assert.spy(scrollToTop).was.not_called()
        end)
    end)

    describe("group order", function()
        local function _OrderedNames()
            local groups = _Sort()
            local names = {}
            for index, group in ipairs(groups) do
                names[index] = group.name
            end
            return names
        end

        it("lists the player's zone first, then groups with work nearby, then categories, then far zones", function()
            _AddQuest(1, "Elwynn Forest", "current")
            _AddQuest(2, "Stormwind City", "current")
            _AddQuest(3, "Stormwind City", "far")
            _AddQuest(4, "Redridge Mountains", "neighbour")
            _AddQuest(5, "Warrior", "noLocation", CLASS_CATEGORY)
            _AddQuest(6, "Blacksmithing", "far", CLASS_CATEGORY)
            _AddQuest(7, "The Deadmines", "far")
            _AddQuest(8, "Loch Modan", "far")
            -- Stormwind City has more specific work in Elwynn Forest than the player's own zone's group
            scores[1], scores[2], scores[4] = 0.5, 1, 0.5
            hereScores[1], hereScores[2] = 0.5, 1

            assert.are.same({
                "Elwynn Forest",
                "Stormwind City",
                "Redridge Mountains",
                "Warrior", -- a category with a quest in view
                "Blacksmithing",
                "Loch Modan",
                "The Deadmines",
            }, _OrderedNames())
        end)

        it("adds the scores of nearby quests when no group has specific work here or in the zone just left", function()
            -- Two neighbouring quests together outrank one, even when its group would come first alphabetically.
            _AddQuest(1, "Zulu", "neighbour")
            _AddQuest(2, "Zulu", "neighbour")
            _AddQuest(3, "Alpha", "neighbour")
            scores[1], scores[2], scores[3] = 0.5, 0.5, 0.5

            assert.are.same({"Zulu", "Alpha"}, _OrderedNames())
        end)

        it("lists groups with specific work in the player's zone first, whatever is nearby", function()
            -- Two turn-ins here outrank seven quests in the zone just left.
            _AddQuest(1, "Stormwind City", "current")
            _AddQuest(2, "Stormwind City", "current")
            _AddQuest(3, "Stormwind City", "neighbour")
            for questId = 4, 10 do
                _AddQuest(questId, "Wetlands", "recent")
                scores[questId] = 0.5
                justLeftScores[questId] = 1
            end
            -- Spider legs drop in six zones, so they contribute only to the total score.
            _AddQuest(11, "Duskwood", "current")
            _AddQuest(12, "Badlands", "far")
            scores[1], scores[2], scores[3], scores[11] = 1, 1, 0.5, 1 / 6
            hereScores[1], hereScores[2] = 1, 1

            assert.are.same({"Stormwind City", "Wetlands", "Duskwood", "Badlands"}, _OrderedNames())
        end)

        it("prefers the smaller group on a positive tie here, before comparing work in the zone just left", function()
            _AddQuest(1, "Westfall", "current")
            _AddQuest(2, "Duskwood", "current")
            _AddQuest(3, "Duskwood", "recent")
            scores[1], scores[2], scores[3] = 1, 1, 0.5
            hereScores[1], hereScores[2], justLeftScores[3] = 1, 1, 1

            assert.are.same({"Westfall", "Duskwood"}, _OrderedNames())
        end)

        it("counts quests behind the bar but leaves untracked quests out of a tie", function()
            Questie.db.profile.trackerSummarizeDistantQuests = true
            _AddQuest(1, "Westfall", "current")
            _AddQuest(2, "Westfall", "far").isShown = false
            _AddQuest(3, "Duskwood", "current")
            _AddQuest(4, "Duskwood", "far")
            scores[1], scores[3], hereScores[1], hereScores[3] = 1, 1, 1, 1

            assert.are.same({
                {name = "Westfall", questIds = {1}},
                {name = "Duskwood", questIds = {3}, summary = {questIds = {4}, expanded = false}},
            }, _Sort())
        end)

        it("lists groups with specific work in the zone just left next, after work here", function()
            -- Two turn-ins in the zone just left outrank six quests from two zones back.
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

            assert.are.same({"Alterac Mountains", "Stormwind City", "Wetlands"}, _OrderedNames())
        end)

        it("ranks a category with work nearby among the zones", function()
            _AddQuest(1, "Westfall", "neighbour")
            _AddQuest(2, "Warrior", "current", CLASS_CATEGORY)
            scores[1], scores[2], hereScores[2] = 0.5, 1, 1

            assert.are.same({"Warrior", "Westfall"}, _OrderedNames())
        end)

        it("lists groups without work nearby that keep a quest in view before the others, categories and zones alike", function()
            _AddQuest(1, "Alpha", "far")
            _AddQuest(2, "Zulu", "far")
            _AddQuest(3, "Mage", "far", CLASS_CATEGORY)
            _AddQuest(4, "Warrior", "noLocation", CLASS_CATEGORY)
            -- Alpha's target is nearer, but the player focused a quest of Zulu
            targets[1], targets[2] = {x = 100, continent = 0}, {x = 9000, continent = 0}
            Questie.db.char.TrackerFocus = 2

            assert.are.same({"Warrior", "Mage", "Zulu", "Alpha"}, _OrderedNames())
        end)

        it("orders distant groups by nearest target and puts those without a target last by name", function()
            _EnterZone(WESTFALL)
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            _AddQuest(3, "Stranglethorn Vale", "far")
            _AddQuest(4, "Zulu", "far")
            _AddQuest(5, "Alpha", "far")
            targets[1], targets[2], targets[3] = {x = 3000, continent = 0}, {x = 5000, continent = 0}, {x = -1000, continent = 0}

            local expected = {"Stranglethorn Vale", "Badlands", "Alpha", "Zulu"}
            assert.are.same(expected, _OrderedNames())
            Questie.db.profile.trackerSummarizeDistantQuests = true
            assert.are.same(expected, _OrderedNames())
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

        it("measures from the inn after a hearthstone trip within the same zone", function()
            _EnterZone(WESTFALL)
            _AddQuest(1, "Badlands", "far")
            _AddQuest(2, "Stranglethorn Vale", "far")
            targets[1], targets[2] = {x = 2000, continent = 0}, {x = -1000, continent = 0}

            ZoneHistory.OnLoadingScreenStarted()
            worldPosition.x = 1900
            ZoneHistory.OnLoadingScreenEnded()

            assert.are.same({"Badlands", "Stranglethorn Vale"}, _OrderedNames())
        end)

        ---The player walks from where they entered Westfall to a door, and a loading screen takes them inside.
        ---@param zoneId AreaId
        ---@param isInInstance boolean
        ---@param positionInside {x: number?, y: number?, instance: number?} Empty where the game gives no position.
        local function _GoThroughDoor(zoneId, isInInstance, positionInside)
            _EnterZone(WESTFALL)
            worldPosition.x = 1900
            ZoneHistory.OnLoadingScreenStarted()
            _G.IsInInstance = function() return isInInstance end
            worldPosition = positionInside
            _EnterZone(zoneId)
            ZoneHistory.OnLoadingScreenEnded()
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

            _Reload()

            assert.are.same({"Stranglethorn Vale", "Badlands"}, _OrderedNames())
        end)

        it("keeps a focused quest's group in place when the player collapses the quest", function()
            _AddQuest(1, "Alpha", "far")
            _AddQuest(2, "Zulu", "far")
            targets[1], targets[2] = {x = 100, continent = 0}, {x = 9000, continent = 0}
            Questie.db.char.TrackerFocus = 2
            assert.are.same({"Zulu", "Alpha"}, _OrderedNames())

            TrackerCollapse.ToggleQuest(2, "Zulu")

            assert.are.same({"Zulu", "Alpha"}, _OrderedNames())
            assert.is_true(TrackerCollapse.IsQuestCollapsed(2))
        end)

        it("preserves header order and the player's choice across collapse and expansion", function()
            _AddQuest(1, "Alpha", "far")
            _AddQuest(2, "Mike", "neighbour")
            scores[2] = 0.5
            assert.are.same({"Mike", "Alpha"}, _OrderedNames())

            TrackerCollapse.ToggleGroup("Mike")
            assert.are.same({"Mike", "Alpha"}, _OrderedNames())
            assert.is_true(TrackerCollapse.IsGroupCollapsed("Mike"))

            TrackerCollapse.ToggleGroup("Mike")
            assert.are.same({"Mike", "Alpha"}, _OrderedNames())
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Mike"))
        end)
    end)

    describe("with summaries disabled", function()
        it("sorts distant quests with the others and respects manual collapse on the next sort", function()
            _AddQuest(4, "Duskwood", "far")
            _AddQuest(5, "Duskwood", "current")

            assert.are.same({{name = "Duskwood", questIds = {4, 5}}}, _Sort())
            assert.is_false(TrackerCollapse.IsQuestCollapsed(4))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Duskwood"))

            TrackerCollapse.ToggleQuest(4, "Duskwood")

            assert.are.same({{name = "Duskwood", questIds = {5, 4}}}, _Sort())
            assert.are.same({[4] = true}, Questie.db.char.collapsedQuests)
        end)
    end)

    describe("with summaries enabled", function()
        before_each(function()
            Questie.db.profile.trackerSummarizeDistantQuests = true
        end)

        it("only moves distant quests behind the bar and leaves manual collapse untouched", function()
            _AddQuest(1, "Duskwood", "current")
            _AddQuest(2, "Duskwood", "noLocation")
            _AddQuest(3, "Duskwood", "neighbour")
            _AddQuest(4, "Duskwood", "recent")
            _AddQuest(5, "Duskwood", "far")

            assert.are.same({{name = "Duskwood", questIds = {1, 2, 3, 4}, summary = {questIds = {5}, expanded = false}}}, _Sort())
            assert.is_false(TrackerCollapse.IsQuestCollapsed(5))
            assert.is_false(TrackerCollapse.IsGroupCollapsed("Duskwood"))
        end)

        it("leaves an entirely distant group open even if a hidden quest is nearby", function()
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(6, "Duskwood", "far")
            _AddQuest(7, "Duskwood", "neighbour").isShown = false

            assert.are.same({{name = "Duskwood", questIds = {5, 6}}}, _Sort())
        end)

        it("keeps the other distant quests visible when one makes unexpected progress", function()
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(6, "Duskwood", "far")
            _Sort()

            questDetails[5].quest.Objectives[1].Collected = 1

            assert.are.same({{name = "Duskwood", questIds = {5, 6}}}, _Sort())
        end)

        it("keeps the bar in the player's own zone even when all its quests are distant", function()
            _AddQuest(1, "Elwynn Forest", "far")
            _AddQuest(2, "Elwynn Forest", "far")

            assert.are.same({{name = "Elwynn Forest", questIds = {}, summary = {questIds = {1, 2}, expanded = false}}}, _Sort())
        end)

        it("omits a hidden quest from the bar and an entirely hidden group from the tracker", function()
            _AddQuest(1, "Westfall", "neighbour")
            _AddQuest(2, "Westfall", "far").isShown = false
            _AddQuest(5, "Duskwood", "far").isShown = false

            assert.are.same({{name = "Westfall", questIds = {1}}}, _Sort())
        end)

        it("still separates distant quests when the saved quest sort is unknown", function()
            Questie.db.profile.trackerQuestSort = "unknown"
            Questie.db.profile.trackerDistantQuestOrder = "questSort"
            _AddQuest(1, "Westfall", "neighbour")
            _AddQuest(2, "Westfall", "far")

            assert.are.same({{name = "Westfall", questIds = {1}, summary = {questIds = {2}, expanded = false}}}, _Sort())
        end)

        it("keeps far quests in front of the bar while they are timed, focused, just accepted or progressed", function()
            _AddQuest(9, "Duskwood", "neighbour")
            _AddQuest(4, "Duskwood", "far").quest.trackTimedQuest = true
            _AddQuest(5, "Duskwood", "far")
            _AddQuest(7, "Duskwood", "far")
            _AddQuest(8, "Duskwood", "far")
            Questie.db.char.TrackerFocus = 5
            _Sort()

            _AddQuest(6, "Duskwood", "far")
            questDetails[7].quest.Objectives[1].Collected = 1

            assert.are.same({{name = "Duskwood", questIds = {4, 5, 6, 7, 9}, summary = {questIds = {8}, expanded = false}}}, _Sort())
        end)

        it("keeps a newly accepted distant quest visible until the player changes zones", function()
            _AddQuest(9, "Duskwood", "neighbour")
            _AddQuest(4, "Duskwood", "far")
            _Sort()

            _AddQuest(5, "Duskwood", "far")
            assert.are.same({{name = "Duskwood", questIds = {5, 9}, summary = {questIds = {4}, expanded = false}}}, _Sort())

            _EnterZone(WESTFALL)
            assert.are.same({{name = "Duskwood", questIds = {9}, summary = {questIds = {4, 5}, expanded = false}}}, _Sort())
        end)

        it("does not treat a quest picked up before a zone change under another sort as newly accepted here", function()
            _AddQuest(9, "Duskwood", "neighbour")
            _Sort()
            Questie.db.profile.trackerZoneSort = "alphabetical"
            _AddQuest(4, "Duskwood", "far")
            _Sort()
            _EnterZone(WESTFALL)

            Questie.db.profile.trackerZoneSort = "relevance"
            local group = _Sort()[1]
            assert.are.same({9}, group.questIds)
            assert.are.same({4}, group.summary.questIds)

            _AddQuest(5, "Duskwood", "far")
            assert.are.same({5, 9}, _Sort()[1].questIds)
        end)

        it("still recognizes a new quest when switching sorts within the same zone", function()
            _AddQuest(9, "Duskwood", "neighbour")
            _Sort()
            Questie.db.profile.trackerZoneSort = "alphabetical"
            _AddQuest(4, "Duskwood", "far")
            _Sort()
            Questie.db.profile.trackerZoneSort = "relevance"

            assert.are.same({4, 9}, _Sort()[1].questIds)
        end)

        it("keeps a distant quest visible after unexpected progress until its tier changes", function()
            _AddQuest(9, "Duskwood", "neighbour")
            _AddQuest(4, "Duskwood", "far")
            assert.are.same({4}, _Sort()[1].summary.questIds)

            questDetails[4].quest.Objectives[1].Collected = 1
            _Sort()
            assert.are.same({4, 9}, _Sort()[1].questIds)

            tiers[4] = "neighbour"
            _Sort()
            tiers[4] = "far"
            assert.are.same({4}, _Sort()[1].summary.questIds)
        end)

        it("retains a bar click across summary toggles and a trip within the zone", function()
            _AddQuest(4, "Duskwood", "neighbour")
            _AddQuest(5, "Duskwood", "far")
            _Sort()
            DistantQuestSummary.Toggle("Duskwood")

            Questie.db.profile.trackerSummarizeDistantQuests = false
            assert.are.same({{name = "Duskwood", questIds = {4, 5}}}, _Sort())
            isOnTaxi = true
            ZoneHistory.UpdatePlayerZone()
            isOnTaxi = false
            ZoneHistory.UpdatePlayerZone()
            Questie.db.profile.trackerSummarizeDistantQuests = true

            assert.are.same({5}, _Sort()[1].summary.questIds)
            assert.is_true(_Sort()[1].summary.expanded)
        end)

        it("keeps a bar the player opened until they enter another zone", function()
            _AddQuest(4, "Duskwood", "neighbour")
            _AddQuest(5, "Duskwood", "far")
            _Sort()

            DistantQuestSummary.Toggle("Duskwood")
            _Sort()
            -- The zone is also checked after every stun and on resurrection
            _EnterZone(ELWYNN)
            assert.is_true(_Sort()[1].summary.expanded)

            _EnterZone(WESTFALL)
            assert.is_false(_Sort()[1].summary.expanded)
        end)
    end)

    describe("quest order on each side of the bar", function()
        before_each(function()
            -- Reverse the level sort so following it differs from the default low-to-high order behind the bar.
            Questie.db.profile.trackerQuestSortReversed = true
            Questie.db.profile.trackerSummarizeDistantQuests = true
            for id = 1, 5 do
                _AddQuest(id, "Duskwood", id <= 2 and "current" or "far")
            end
        end)

        it("keeps distant quests in ascending level order by default", function()
            local group = _Sort()[1]

            assert.are.same({2, 1}, group.questIds)
            assert.are.same({3, 4, 5}, group.summary.questIds)
        end)

        it("applies the selected sort direction behind the bar when requested", function()
            Questie.db.profile.trackerDistantQuestOrder = "questSort"

            local group = _Sort()[1]

            assert.are.same({2, 1}, group.questIds)
            assert.are.same({5, 4, 3}, group.summary.questIds)
        end)

        it("puts manually collapsed quests last on both sides without changing the saved choices", function()
            Questie.db.char.collapsedQuests = {[2] = true, [3] = true}

            local group = _Sort()[1]

            assert.are.same({1, 2}, group.questIds)
            assert.are.same({4, 5, 3}, group.summary.questIds)
            assert.are.same({[2] = true, [3] = true}, Questie.db.char.collapsedQuests)
        end)
    end)
end)
