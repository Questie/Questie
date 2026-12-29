-- Exercise the full path from the quest log through visibility, timer checks and both sorting modes.
-- Fixed location ratings keep these tests independent of world data and continent loading.
dofile("setupTests.lua")
dofile("Localization/l10n.lua")
dofile("Modules/Libs/QuestieLib.lua")
dofile("Modules/Tracker/Sections/QuestSection.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
dofile("Modules/Tracker/Sorter/Sorter.lua")
dofile("Modules/Tracker/Sorter/ZoneSort.lua")
dofile("Modules/Tracker/TrackerUtils.lua")

---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type QuestRelevance
local QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
---@type RelevanceSort
local RelevanceSort = QuestieLoader:ImportModule("RelevanceSort")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type ZoneAdjacency
local ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")

describe("By Relevance in the tracker", function()
    ---@type table<QuestId, TrackerQuest>
    local trackerQuests
    local originalDb, originalMap, originalGetZoneName
    local ELWYNN_FOREST = 12
    local originalRate, originalGetCurrentZoneId, originalBuildPlayerContinent, originalGetParentZoneId, originalIsDungeonZone
    local originalUnitOnTaxi, originalUnitIsDeadOrGhost, originalQuestLog, originalSecondsToTime
    local originalGetPlayerWorldPosition
    local tiers

    local function _LoadRelevance()
        dofile("Modules/Tracker/Relevance/ZoneHistory.lua")
        dofile("Modules/Tracker/Relevance/Summary/DistantQuestSummary.lua")
        dofile("Modules/Tracker/Relevance/RelevanceSort.lua")
        RelevanceSort.Initialize(function() end, function() end)
    end

    ---@param id QuestId
    ---@param zoneName string
    ---@param level number
    ---@param tier QuestTier
    local function _NewQuest(id, zoneName, level, tier)
        tiers[id] = tier
        return {Id = id, level = level, zoneName = zoneName, zoneOrSort = 1, Objectives = {}, IsComplete = function() return 0 end}
    end

    before_each(function()
        originalDb, originalMap, originalGetZoneName = Questie.db, _G.C_Map, ZoneDB.GetZoneName
        Questie.db = {
            profile = {autoTrackQuests = true, trackerShowCompleteQuests = true, trackerZoneSort = "relevance",
                trackerQuestSort = "level", trackerSummarizeDistantQuests = false},
            char = {AutoUntrackedQuests = {}, collapsedQuests = {}, collapsedZones = {}, trackerLazyZones = {}},
        }
        trackerQuests = {}
        TrackerData.GetQuests = function() return trackerQuests end
        QuestieLib.GetQuestTypeSuffix = function() return "" end
        dofile("Modules/Tracker/Sorter/QuestSort.lua")
        dofile("Modules/Tracker/QuestAcceptOrder.lua")
        originalRate, originalGetCurrentZoneId = QuestRelevance.Rate, QuestiePlayer.GetCurrentZoneId
        originalBuildPlayerContinent = ZoneAdjacency.BuildPlayerContinent
        originalGetParentZoneId, originalIsDungeonZone = ZoneDB.GetParentZoneId, ZoneDB.IsDungeonZone
        ---@param id AreaId
        ZoneDB.GetZoneName = function(id) return id == ELWYNN_FOREST and "Elwynn Forest" or "Other zone" end
        ZoneDB.GetParentZoneId = function() return nil end
        ZoneDB.IsDungeonZone = function() return false end
        -- The player's position is unknown, so far groups keep the order of their names.
        originalGetPlayerWorldPosition = HBD.GetPlayerWorldPosition
        HBD.GetPlayerWorldPosition = function() return nil end
        originalUnitOnTaxi, originalUnitIsDeadOrGhost = _G.UnitOnTaxi, _G.UnitIsDeadOrGhost
        originalQuestLog, originalSecondsToTime = _G.C_QuestLog, _G.SecondsToTime
        _G.C_QuestLog = {GetQuestTimers = function() return {} end}
        ---@param seconds number
        _G.SecondsToTime = function(seconds) return tostring(seconds) end
        dofile("Modules/Tracker/TrackerQuestTimers.lua")

        tiers = {}
        -- Work here counts in full and as specific work here, work next door by half: enough for the order
        ---@param quest TrackerQuest
        QuestRelevance.Rate = function(quest)
            local tier = tiers[quest.Id]
            local score = ({current = 1, neighbour = 0.5})[tier] or 0
            return tier, score, tier == "current" and score or 0, 0
        end
        QuestiePlayer.GetCurrentZoneId = function() return ELWYNN_FOREST end
        ZoneAdjacency.BuildPlayerContinent = function() end
        _G.UnitOnTaxi = function() return false end
        _G.UnitIsDeadOrGhost = function() return false end
        -- Module state of an earlier test must not carry over
        _LoadRelevance()
    end)

    after_each(function()
        Questie.db, _G.C_Map, ZoneDB.GetZoneName = originalDb, originalMap, originalGetZoneName
        QuestRelevance.Rate, QuestiePlayer.GetCurrentZoneId = originalRate, originalGetCurrentZoneId
        ZoneAdjacency.BuildPlayerContinent = originalBuildPlayerContinent
        ZoneDB.GetParentZoneId, ZoneDB.IsDungeonZone = originalGetParentZoneId, originalIsDungeonZone
        HBD.GetPlayerWorldPosition = originalGetPlayerWorldPosition
        _G.UnitOnTaxi, _G.UnitIsDeadOrGhost = originalUnitOnTaxi, originalUnitIsDeadOrGhost
        _G.C_QuestLog, _G.SecondsToTime = originalQuestLog, originalSecondsToTime
    end)

    it("lists the player's zone first, far zones last, and open quests before the ones the player collapsed by level", function()
        trackerQuests = {
            -- Its name sorts before Durotar's, so only being far puts it last
            [1] = _NewQuest(1, "Ashenvale", 80, "far"),
            [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
            [4] = _NewQuest(4, "Elwynn Forest", 7, "current"),
            [5] = _NewQuest(5, "Durotar", 3, "neighbour"),
            [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
        }
        Questie.db.char.collapsedQuests[3] = true
        -- Timed, the far quest is kept in view like the one next door, so only the work nearby puts Durotar first
        _G.C_QuestLog.GetQuestTimers = function() return {{questID = 1, questTimer = 60}} end

        local groups = TrackerUtils.GetShownQuestGroups()

        assert.are.same({6, 4, 2, 3}, groups[1].questIds)
        assert.are.same({5}, groups[2].questIds)
        assert.are.same({1}, groups[3].questIds)
        assert.are.same({[3] = true}, Questie.db.char.collapsedQuests)
    end)

    it("orders auto-minimized quests last from the first layout without saving a collapse during sorting", function()
        Questie.db.profile.collapseCompletedQuests = true
        Questie.db.profile.trackerSummarizeDistantQuests = true
        trackerQuests = {
            [1] = _NewQuest(1, "Elwynn Forest", 4, "current"),
            [2] = _NewQuest(2, "Elwynn Forest", 7, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 2, "far"),
            [4] = _NewQuest(4, "Elwynn Forest", 9, "far"),
        }
        trackerQuests[1].IsComplete = function() return 1 end
        trackerQuests[3].IsComplete = function() return -1 end

        local first = TrackerUtils.GetShownQuestGroups()
        assert.are.same({2, 1}, first[1].questIds)
        assert.are.same({4, 3}, first[1].summary.questIds)
        assert.are.same({}, Questie.db.char.collapsedQuests)

        -- Drawing the visible title saves its collapse. The closed summary only measures its quests.
        Questie.db.char.collapsedQuests[1] = true
        local second = TrackerUtils.GetShownQuestGroups()
        assert.are.same(first, second)
        assert.is_nil(Questie.db.char.collapsedQuests[3])
    end)

    it("distinguishes quests accepted on either side of a border while another sort is active", function()
        Questie.db.profile.trackerSummarizeDistantQuests = true
        trackerQuests[1] = _NewQuest(1, "Duskwood", 4, "current")
        TrackerUtils.GetShownQuestGroups()

        Questie.db.profile.trackerZoneSort = "alphabetical"
        trackerQuests[2] = _NewQuest(2, "Duskwood", 5, "far")
        RelevanceSort.OnQuestAccepted(2)
        TrackerUtils.GetShownQuestGroups()
        QuestiePlayer.GetCurrentZoneId = function() return 40 end -- Westfall
        QuestieLoader:ImportModule("ZoneHistory").UpdatePlayerZone()

        trackerQuests[3] = _NewQuest(3, "Duskwood", 6, "far")
        RelevanceSort.OnQuestAccepted(3)
        TrackerUtils.GetShownQuestGroups()
        Questie.db.profile.trackerZoneSort = "relevance"

        local groups = TrackerUtils.GetShownQuestGroups()
        assert.are.same({1, 3}, groups[1].questIds)
        assert.are.same({2}, groups[1].summary.questIds)
    end)

    it("shows a timed distant quest on the first layout after login", function()
        Questie.db.profile.trackerSummarizeDistantQuests = true
        trackerQuests = {
            [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
            [4] = _NewQuest(4, "Elwynn Forest", 7, "far"),
        }
        _G.C_QuestLog.GetQuestTimers = function() return {{questID = 3, questTimer = 60}} end

        local groups = TrackerUtils.GetShownQuestGroups()

        assert.are.same({3, 2}, groups[1].questIds)
        assert.are.same({4}, groups[1].summary.questIds)
    end)

    it("brings an incomplete distant quest out of a closed summary as soon as its timer starts", function()
        Questie.db.profile.trackerSummarizeDistantQuests = true
        trackerQuests = {
            [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
        }
        trackerQuests[3].Objectives = {{Collected = 0, Needed = 1}}
        ---@type {questID: QuestId, questTimer: number}[]
        local timers = {}
        _G.C_QuestLog.GetQuestTimers = function() return timers end
        local before = TrackerUtils.GetShownQuestGroups()
        assert.are.same({3}, before[1].summary.questIds)

        timers = {{questID = 3, questTimer = 100}}
        local running = TrackerUtils.GetShownQuestGroups()
        assert.is_true(trackerQuests[3].trackTimedQuest)
        assert.are.same({3, 2}, running[1].questIds)
        assert.is_nil(running[1].summary)

        timers = {}
        local stopped = TrackerUtils.GetShownQuestGroups()
        assert.is_false(trackerQuests[3].trackTimedQuest)
        assert.are.same({3}, stopped[1].summary.questIds)
    end)

    it("lists the far quests behind the bar of their group when summaries are enabled", function()
        Questie.db.profile.trackerSummarizeDistantQuests = true
        trackerQuests = {
            [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
            [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
        }

        local groups = TrackerUtils.GetShownQuestGroups()

        assert.are.same({{name = "Elwynn Forest", questIds = {2}, summary = {questIds = {6, 3}, expanded = false}}}, groups)
    end)

    it("keeps a far quest behind the bar after it was untracked and tracked again, not taking it for a new one", function()
        Questie.db.profile.trackerSummarizeDistantQuests = true
        trackerQuests = {
            [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
        }
        TrackerUtils.GetShownQuestGroups()
        Questie.db.char.AutoUntrackedQuests[3] = true
        TrackerUtils.GetShownQuestGroups()
        Questie.db.char.AutoUntrackedQuests[3] = nil

        local groups = TrackerUtils.GetShownQuestGroups()

        assert.are.same({{name = "Elwynn Forest", questIds = {2}, summary = {questIds = {3}, expanded = false}}}, groups)
    end)

    describe("with a quest sort other than by level", function()
        before_each(function()
            Questie.db.profile.trackerSummarizeDistantQuests = true
            Questie.db.profile.trackerQuestSort = "latest"
            trackerQuests = {
                [2] = _NewQuest(2, "Elwynn Forest", 7, "current"),
                [4] = _NewQuest(4, "Elwynn Forest", 9, "current"),
                [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
                [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
                [7] = _NewQuest(7, "Elwynn Forest", 3, "far"),
            }
            -- Accepted in the order 6, 3, 2, 7, 4. On both sides of the bar, by latest gives another order than by
            -- level: in front 4, 2 against 2, 4, and behind it 7, 3, 6 against 6, 7, 3.
            Questie.db.char.journey = {}
            for _, questId in ipairs({6, 3, 2, 7, 4}) do
                table.insert(Questie.db.char.journey, {Event = "Quest", SubType = "Accept", Quest = questId})
            end
        end)

        it("sorts the whole group together with summaries off and restores the split when enabled again", function()
            local profile = Questie.db.profile
            profile.trackerDistantQuestOrder = "level"
            local split = TrackerUtils.GetShownQuestGroups()

            profile.trackerSummarizeDistantQuests = false
            local full = TrackerUtils.GetShownQuestGroups()
            assert.are.same({4, 7, 2, 3, 6}, full[1].questIds)
            assert.is_nil(full[1].summary)

            profile.trackerSummarizeDistantQuests = true
            local restored = TrackerUtils.GetShownQuestGroups()
            assert.are.same(split, restored)
        end)

        it("orders the quests in front of the bar by the quest sort and the ones behind it by level", function()
            local groups = TrackerUtils.GetShownQuestGroups()

            assert.are.same({{name = "Elwynn Forest", questIds = {4, 2}, summary = {questIds = {6, 7, 3}, expanded = false}}}, groups)
        end)

        it("orders the quests behind the bar by the quest sort too when the player chose so", function()
            Questie.db.profile.trackerDistantQuestOrder = "questSort"

            local groups = TrackerUtils.GetShownQuestGroups()

            assert.are.same({{name = "Elwynn Forest", questIds = {4, 2}, summary = {questIds = {7, 3, 6}, expanded = false}}}, groups)
        end)
    end)

    -- Rules every combination of the tracker's sort settings keeps, whatever order it gives. Each sort is tested
    -- for its order on its own; this catches a combination that breaks, also one with a sort added later.
    describe("every combination of sorts", function()
        local originalDistanceQuery, originalMapLookup, originalIsInInstance

        -- Ties in level and distance, quests without a location or an accept in the journey, and two hidden ones
        local QUESTS = {
            {id = 1, group = "Elwynn Forest", level = 10, tier = "current", accepted = 3, distance = 40, progress = 2},
            {id = 2, group = "Elwynn Forest", level = 10, tier = "far", distance = 900},
            {id = 3, group = "Elwynn Forest", level = 5, tier = "far", accepted = 1, progress = 1},
            {id = 4, group = "Westfall", level = 12, tier = "neighbour", accepted = 4, distance = 120},
            {id = 5, group = "Westfall", level = 12, tier = "far", accepted = 2, distance = 120, progress = 3},
            {id = 6, group = "Duskwood", level = 25, tier = "far", distance = 2000},
            {id = 7, group = "Warrior", level = 10, tier = "noLocation", accepted = 5},
            {id = 8, group = "Elwynn Forest", level = 8, tier = "current", accepted = 6, distance = 15, isUntracked = true},
            {id = 9, group = "Duskwood", level = 20, tier = "far", accepted = 7, distance = 1500, isComplete = true},
        }
        -- Not tracked, and complete while the options hide complete quests
        local HIDDEN = {[8] = true, [9] = true}

        before_each(function()
            originalDistanceQuery, originalMapLookup = DistanceUtils.GetNearestSpawnForQuest, ZoneDB.GetUiMapIdByAreaId
            originalIsInInstance = _G.IsInInstance
            ---@param quest table
            DistanceUtils.GetNearestSpawnForQuest = function(quest)
                if quest.distance then
                    return {50, 50}, 1, "Target", quest.distance
                end
                return nil, nil, nil, 999999999
            end
            ---@param _ ZoneDB
            ---@param zoneId AreaId
            ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId end
            -- No movement ticker
            _G.IsInInstance = function() return true end
            _G.C_Map = {GetBestMapForUnit = function() return 1 end}
            _G.C_Map.GetMapInfo = function() return {name = "Eastern Kingdoms", mapType = 2} end

            Questie.db.profile.trackerShowCompleteQuests = false
            Questie.db.char.journey = {}
            trackerQuests = {}
            for _, entry in ipairs(QUESTS) do
                local quest = _NewQuest(entry.id, entry.group, entry.level, entry.tier)
                quest.distance = entry.distance
                quest.isComplete = entry.isComplete
                quest.IsComplete = function() return entry.isComplete and 1 or 0 end
                if entry.progress then
                    quest.Objectives = {{Collected = entry.progress, Needed = 4}}
                end
                trackerQuests[entry.id] = quest
                Questie.db.char.AutoUntrackedQuests[entry.id] = entry.isUntracked
                if entry.accepted then
                    Questie.db.char.journey[entry.accepted] = {Event = "Quest", SubType = "Accept", Quest = entry.id}
                end
            end
            -- The journey holds other entries between the accepts
            for position = 1, 7 do
                Questie.db.char.journey[position] = Questie.db.char.journey[position] or {Event = "Level", NewLevel = 10}
            end
        end)

        after_each(function()
            DistanceUtils.GetNearestSpawnForQuest, ZoneDB.GetUiMapIdByAreaId = originalDistanceQuery, originalMapLookup
            _G.IsInInstance = originalIsInInstance
        end)

        -- Keep both summary choices in the matrix even though they now share one zone sort.
        ---@param check fun(groups: QuestGroup[], combination: string)
        local function _ForEveryCombination(check)
            local zoneSorts = QuestieLoader:ImportModule("ZoneSort").GetNames()
            zoneSorts[#zoneSorts + 1] = "none"
            local questSorts = QuestieLoader:ImportModule("QuestSort").GetNames()
            local profile = Questie.db.profile

            local function _CheckOrder()
                -- Steady ranks, recent zones and the cached accept order would carry over.
                dofile("Modules/Tracker/Sorter/QuestSort.lua")
                _LoadRelevance()
                dofile("Modules/Tracker/QuestAcceptOrder.lua")
                local combination = string.format("%s%s, %s%s, distant quests: %s", profile.trackerZoneSort,
                    profile.trackerZoneSortReversed and " reversed" or "", profile.trackerQuestSort,
                    profile.trackerQuestSortReversed and " reversed" or "",
                    profile.trackerSummarizeDistantQuests and profile.trackerDistantQuestOrder or "no summary")
                local ok, groups = pcall(TrackerUtils.GetShownQuestGroups)
                assert.is_true(ok, combination .. ": " .. tostring(groups))
                check(groups, combination)
            end

            for _, zoneSort in ipairs(zoneSorts) do
                for _, questSort in ipairs(questSorts) do
                    profile.trackerZoneSort, profile.trackerQuestSort = zoneSort, questSort
                    for _, zoneReversed in ipairs({false, true}) do
                        for _, questReversed in ipairs({false, true}) do
                            profile.trackerZoneSortReversed, profile.trackerQuestSortReversed = zoneReversed, questReversed
                            for _, order in ipairs({"level", "questSort"}) do
                                profile.trackerDistantQuestOrder = order
                                profile.trackerSummarizeDistantQuests = true
                                _CheckOrder()
                                if zoneSort == "relevance" then
                                    profile.trackerSummarizeDistantQuests = false
                                    _CheckOrder()
                                end
                            end
                        end
                    end
                end
            end
        end

        it("lists every shown quest exactly once and no hidden quest", function()
            ---@param groups QuestGroup[]
            ---@param combination string
            _ForEveryCombination(function(groups, combination)
                local listed = {}
                for _, group in ipairs(groups) do
                    for _, questIds in ipairs({group.questIds, group.summary and group.summary.questIds}) do
                        for _, questId in ipairs(questIds) do
                            assert.is_nil(listed[questId], combination .. ": quest " .. questId .. " listed twice")
                            listed[questId] = true
                        end
                    end
                end
                for _, entry in ipairs(QUESTS) do
                    assert.are.equal(not HIDDEN[entry.id], listed[entry.id] == true, combination .. ": quest " .. entry.id)
                end
            end)
        end)

        it("puts only quests with nothing left to do near the player behind a bar, and only when summaries are enabled", function()
            local behindBarCount = 0
            ---@param groups QuestGroup[]
            ---@param combination string
            _ForEveryCombination(function(groups, combination)
                for _, group in ipairs(groups) do
                    for _, questId in ipairs(group.summary and group.summary.questIds or {}) do
                        assert.are.equal("relevance", Questie.db.profile.trackerZoneSort, combination)
                        assert.is_true(Questie.db.profile.trackerSummarizeDistantQuests, combination)
                        assert.are.equal("far", tiers[questId], combination .. ": quest " .. questId)
                        behindBarCount = behindBarCount + 1
                    end
                end
            end)

            -- At least one combination used a bar, so the rule was really checked
            assert.is_true(behindBarCount > 0)
        end)
    end)

    it("keeps every quest open and in level order when summaries are off", function()
        trackerQuests = {
            [2] = _NewQuest(2, "Elwynn Forest", 9, "current"),
            [3] = _NewQuest(3, "Elwynn Forest", 5, "far"),
            [6] = _NewQuest(6, "Elwynn Forest", 1, "far"),
        }

        local groups = TrackerUtils.GetShownQuestGroups()

        assert.are.same({6, 3, 2}, groups[1].questIds)
        assert.is_nil(groups[1].summary)
        assert.is_nil(Questie.db.char.collapsedQuests[3])
    end)
end)
