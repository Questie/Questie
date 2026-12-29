dofile("setupTests.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
dofile("Modules/Tracker/Relevance/Summary/DistantQuestSummary.lua")
---@type DistantQuestSummary
local DistantQuestSummary = QuestieLoader:ImportModule("DistantQuestSummary")
local match = require("luassert.match")

describe("QuestSection", function()
    ---@type QuestSection
    local QuestSection
    local TrackerLinePool, TrackerLayout, TrackerUtils, TrackerData, TrackerQuestTimers, QuestiePlayer, QuestieDB, ZoneDB

    local texts, availableLines, drawnLines
    local appearance

    local function _FakeLine()
        local label = {
            SetText = function(_, text) texts[#texts + 1] = text end,
            GetUnboundedStringWidth = function() return 10 end,
            GetWidth = function() return 300 end,
            GetHeight = function() return 10 end,
        }
        setmetatable(label, {__index = function() return function() end end})
        local button = {}
        setmetatable(button, {__index = function() return function() end end})
        local line = {label = label, expandZone = button, expandQuest = button, playButton = button, questFocus = button, criteriaMark = button}
        setmetatable(line, {__index = function() return function() end end})
        return line
    end

    local function _GetLine()
        if availableLines == 0 then
            return nil
        end
        availableLines = availableLines - 1
        local line = _FakeLine()
        drawnLines[#drawnLines + 1] = line
        return line
    end

    local function _Quest(id, complete, objectives, zoneOrSort)
        return {
            Id = id,
            Objectives = objectives or {},
            IsComplete = function() return complete end,
            zoneOrSort = zoneOrSort,
        }
    end

    ---@param quests {quest: table, zoneName: string, isBehindBar: boolean?}[] In tracker order, a group's quests next to each other.
    ---@return QuestGroup[] groups, table questDetails
    local function _Groups(quests)
        local groups, questDetails = {}, {}
        for _, entry in ipairs(quests) do
            local group = groups[#groups]
            if (not group) or group.name ~= entry.zoneName then
                group = {name = entry.zoneName, questIds = {}}
                groups[#groups + 1] = group
            end
            local questIds = group.questIds
            if entry.isBehindBar then
                group.summary = group.summary or DistantQuestSummary.Create(group.name)
                questIds = group.summary.questIds
            end
            questIds[#questIds + 1] = entry.quest.Id
            questDetails[entry.quest.Id] = {quest = entry.quest, zoneName = entry.zoneName}
        end
        return groups, questDetails
    end

    before_each(function()
        texts = {}
        drawnLines = {}
        availableLines = 100
        -- Bars opened by an earlier test must not carry over
        DistantQuestSummary.CloseAll()

        Questie.db.char.collapsedZones = {}
        Questie.db.char.collapsedQuests = {}
        Questie.db.char.minAllQuestsInZone = {}
        Questie.db.char.AutoUntrackedQuests = {}
        Questie.db.char.TrackedQuests = {}
        appearance = {dividerPosition = "above", expandedDividerPosition = "below", maxRows = 10}
        Questie.db.profile.autoTrackQuests = true
        Questie.db.profile.trackerShowCompleteQuests = true
        Questie.db.profile.hideCompletedQuestObjectives = false
        Questie.db.profile.collapseCompletedQuests = false
        Questie.db.profile.hideBlizzardCompletionText = false
        Questie.db.profile.trackerColorObjectives = "white"
        Questie.db.profile.trackerQuestPadding = 2
        Questie.db.profile.trackerDistantQuestStyle = "rows"
        Questie.db.profile.trackerShowQuestLevel = true
        Questie.db.profile.showQuestIDs.tracker = false
        Questie.db.profile.trackerShowOnlyCurrentZoneQuests = false

        Questie.Colorize = function(_, text) return text end

        TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
        QuestieLoader:ImportModule("BarAppearance").Get = function() return appearance end
        TrackerLayout.GetMargins = function() return {left = 14, right = 30, quest = 20, objective = 30, itemButtonSize = 24, buttonSize = 15, playButtonRight = 13, playButtonSize = 17} end
        TrackerLayout.UpdateWidth = function() end
        TrackerLayout.GetBaseFrame = function() return {} end
        TrackerLayout.GetBaseFrameWidth = function() return 400 end
        TrackerLayout.TrackLineWidth = function() end
        TrackerLayout.UpdateLineWidth = spy.new(function() end)

        TrackerLinePool = QuestieLoader:ImportModule("TrackerLinePool")
        TrackerLinePool.GetNextLine = spy.new(_GetLine)
        TrackerLinePool.GetLastLine = _FakeLine

        TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        TrackerUtils.GetCompletionText = function() return nil end
        TrackerUtils.AddQuestItemButtons = spy.new(function() return true end)

        TrackerData = QuestieLoader:ImportModule("TrackerData")
        TrackerData.GetColoredQuestName = function(quest) return "Quest " .. quest.Id end
        TrackerData.GetObjectiveText = function(objective) return objective.Description end
        TrackerData.GetQuestColor = function(quest) return "color of " .. quest.Id end

        ---@type TrackerBar
        local bar = QuestieLoader:ImportModule("TrackerBar")
        bar.SetWidth = function() end
        ---@param _ TrackerLineFrame
        ---@param options BarLineOptions
        bar.Draw = function(_, options)
            if options.kind == "rows" or options.kind == "dots" then
                texts[#texts + 1] = "bar: " .. table.concat(options.questColors, ", ")
            else
                texts[#texts + 1] = options.kind .. " " .. options.dividerPosition
            end
            return 0, 14
        end

        TrackerQuestTimers = QuestieLoader:ImportModule("TrackerQuestTimers")
        TrackerQuestTimers.UpdateAndGetRemainingTime = function() end

        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestiePlayer.GetCurrentZoneId = spy.new(function() return 12 end)

        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.GetNPC = function() return nil end
        QuestieDB.GetObject = function() return nil end

        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        ZoneDB.GetAreaIdByName = function(_, name)
            return ({["Elwynn Forest"] = 12, ["Westfall"] = 40, ["Mount Hyjal"] = 616})[name]
        end

        dofile("Localization/l10n.lua")
        dofile("Modules/Tracker/LinePool/LineBuilder.lua")
        dofile("Modules/Tracker/Sections/QuestSection.lua")
        QuestSection = QuestieLoader:ImportModule("QuestSection")
    end)

    it("should draw the zone header, the quest and its objectives", function()
        local quest = _Quest(1, 0, {{Description = "Wolf slain: 1/5", Completed = false}})

        QuestSection.Draw(_Groups({{quest = quest, zoneName = "Elwynn Forest"}}))

        assert.are_same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1", "Wolf slain: 1/5"}, texts)
        assert.spy(TrackerUtils.AddQuestItemButtons).was.called(1)
    end)

    it("should indent the objectives of a quest with a secondary item button", function()
        local withButtons = _Quest(1, 0, {{Description = "Wolf slain: 1/5", Completed = false}})
        local withoutButtons = _Quest(2, 0, {{Description = "Bear slain: 1/5", Completed = false}})
        TrackerUtils.AddQuestItemButtons = spy.new(function(quest, _, _, _, _, _, rePositionLine)
            if quest.Id == 1 then
                rePositionLine(1)
            end
            return true
        end)

        QuestSection.Draw(_Groups({
            {quest = withButtons, zoneName = "Elwynn Forest"},
            {quest = withoutButtons, zoneName = "Elwynn Forest"},
        }))

        assert.spy(TrackerLayout.UpdateLineWidth).was.called_with(drawnLines[3], 54)
        assert.spy(TrackerLayout.UpdateLineWidth).was.called_with(drawnLines[5], 30)
        assert.is_true(drawnLines[3].questHasSecondaryQIB)
        assert.is_false(drawnLines[5].questHasSecondaryQIB)
    end)

    it("should draw the quest title with its own color", function()
        TrackerData.GetColoredQuestName = spy.new(function(quest) return "|cFFFFFF00Quest " .. quest.Id .. "|r" end)
        Questie.db.profile.showQuestIDs.tracker = true

        QuestSection.Draw(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}}))

        assert.are_same("|cFFFFFF00Quest 1|r", texts[2])
        assert.spy(TrackerData.GetColoredQuestName).was.called_with(match._, match._, false, true)
    end)

    it("should show the state of a collapsed quest in its title, since its objectives are hidden", function()
        TrackerData.GetColoredQuestName = spy.new(function(quest) return "Quest " .. quest.Id end)
        Questie.db.char.collapsedQuests[1] = true

        QuestSection.Draw(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}}))

        assert.spy(TrackerData.GetColoredQuestName).was.called_with(match._, match._, true, false)
    end)

    it("should not show the state in the title of a quest that an earlier version saved as expanded", function()
        TrackerData.GetColoredQuestName = spy.new(function(quest) return "Quest " .. quest.Id end)
        -- The tracker menu used to save false for "Maximize Quest".
        Questie.db.char.collapsedQuests[1] = false

        QuestSection.Draw(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}}))

        assert.spy(TrackerData.GetColoredQuestName).was.called_with(match._, match._, false, false)
    end)

    it("should auto collapse a complete quest when configured", function()
        Questie.db.profile.collapseCompletedQuests = true

        QuestSection.Draw(_Groups({{quest = _Quest(1, 1), zoneName = "Elwynn Forest"}}))

        assert.is_true(Questie.db.char.collapsedQuests[1])
        assert.are_same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1"}, texts)
    end)

    it("should not indent the title of a collapsed quest for a secondary item button", function()
        Questie.db.char.collapsedQuests = {[1] = true}
        local LineBuilder = QuestieLoader:ImportModule("LineBuilder")
        LineBuilder.IndentTitle = spy.new(function() end)
        TrackerUtils.AddQuestItemButtons = function(_, _, _, _, _, _, rePositionLine)
            rePositionLine()
            return true
        end

        QuestSection.Draw(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}}))

        assert.spy(LineBuilder.IndentTitle).was.not_called()
    end)

    it("should draw the remaining time of a timed quest", function()
        local quest = _Quest(1, 0, {{Description = "Escort: 0/1", Completed = false}})
        quest.trackTimedQuest = true
        TrackerQuestTimers.GetRemainingTimeByQuestId = function() return "14 Minutes", 840 end
        TrackerQuestTimers.UpdateAndGetRemainingTime = spy.new(function() end)

        QuestSection.Draw(_Groups({{quest = quest, zoneName = "Elwynn Forest"}}))

        assert.are_same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1", "14 Minutes", "Escort: 0/1"}, texts)
        assert.is_true(drawnLines[3].label.activeTimer)
        assert.spy(TrackerQuestTimers.UpdateAndGetRemainingTime).was.called(1)
        assert.spy(TrackerQuestTimers.UpdateAndGetRemainingTime).was.called_with(match._, quest, drawnLines[3], false)
    end)

    it("keeps a completed timed quest expanded until its timer ends", function()
        Questie.db.profile.collapseCompletedQuests = true
        local quest = _Quest(1, 1)
        quest.trackTimedQuest = true
        TrackerQuestTimers.GetRemainingTimeByQuestId = function() return "1 Minute", 60 end

        QuestSection.Draw(_Groups({{quest = quest, zoneName = "Elwynn Forest"}}))

        assert.are.same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1", "1 Minute"}, texts)
        assert.is_nil(Questie.db.char.collapsedQuests[1])

        quest.trackTimedQuest = false
        QuestSection.Draw(_Groups({{quest = quest, zoneName = "Elwynn Forest"}}))
        assert.is_true(Questie.db.char.collapsedQuests[1])
    end)

    it("should draw an inactive timer when the time is up", function()
        local quest = _Quest(1, 0)
        quest.trackTimedQuest = true
        TrackerQuestTimers.GetRemainingTimeByQuestId = function() return "0 Seconds", 0 end

        QuestSection.Draw(_Groups({{quest = quest, zoneName = "Elwynn Forest"}}))

        assert.are_same("Time's up!", texts[3])
        assert.is_false(drawnLines[3].label.activeTimer)
    end)

    it("should draw one zone header per zone", function()
        local first = _Quest(1, 0)
        local second = _Quest(2, 0)
        local third = _Quest(3, 0)

        QuestSection.Draw(_Groups({
            {quest = first, zoneName = "Elwynn Forest"},
            {quest = second, zoneName = "Elwynn Forest"},
            {quest = third, zoneName = "Westfall"},
        }))

        local headers = {}
        for _, text in ipairs(texts) do
            if text:find("|cFFC0C0C0", 1, true) then
                headers[#headers + 1] = text
            end
        end
        assert.are_same({"|cFFC0C0C0Elwynn Forest|r", "|cFFC0C0C0Westfall|r"}, headers)
    end)

    it("should only draw the zone header when the zone is collapsed", function()
        Questie.db.char.collapsedZones = {["Elwynn Forest"] = true}

        QuestSection.Draw(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}}))

        assert.are_same({"|cFFC0C0C0Elwynn Forest +|r"}, texts)
    end)

    it("should hide completed objectives when configured", function()
        Questie.db.profile.hideCompletedQuestObjectives = true
        local quest = _Quest(1, 0, {
            {Description = "Wolf slain: 5/5", Completed = true},
            {Description = "Bear slain: 0/5", Completed = false},
        })

        QuestSection.Draw(_Groups({{quest = quest, zoneName = "Elwynn Forest"}}))

        assert.are_same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1", "Bear slain: 0/5"}, texts)
    end)

    ---A quest with Questie's original quest behind it: one objective whose spawns are in `objectiveZone`,
    ---and a finisher NPC (id 500) the QuestieDB stub places in `finisherZone`.
    local function _LocatedQuest(id, complete, zoneOrSort, objectiveZone, finisherZone)
        local quest = _Quest(id, complete, {
            {Description = "Bear slain: 0/5", enrichment = {spawnList = {[1] = {Spawns = {[objectiveZone] = {{10, 20}}}}}}},
        }, zoneOrSort)
        quest.enrichment = {Finisher = {NPC = {500}}, SpecialObjectives = {}}
        QuestieDB.GetNPC = function(_, npcId)
            return npcId == 500 and {spawns = {[finisherZone] = {{30, 40}}}} or nil
        end
        return quest
    end

    -- TrackerUtils groups only the quests this rule shows, and drawing trusts the groups
    describe("IsQuestShown", function()
        local function _IsShown(quest)
            return QuestSection.IsQuestShown(quest.Id, quest, quest:IsComplete(), QuestSection.GetShownZoneId())
        end

        it("should not show an untracked quest", function()
            Questie.db.char.AutoUntrackedQuests = {[1] = true}

            assert.is_false(_IsShown(_Quest(1, 0)))
        end)

        it("should show a complete quest the options hide only while its timer runs", function()
            Questie.db.profile.trackerShowCompleteQuests = false
            local quest = _Quest(1, 1)

            assert.is_false(_IsShown(quest))
            quest.trackTimedQuest = true
            assert.is_true(_IsShown(quest))
        end)

        describe("with only the current zone shown", function()
            before_each(function()
                Questie.db.profile.trackerShowOnlyCurrentZoneQuests = true
            end)

            it("should show a quest of the current zone, but not one of another zone or a category quest located elsewhere", function()
                assert.is_true(_IsShown(_Quest(1, 0, nil, 12)))
                assert.is_false(_IsShown(_Quest(2, 0, nil, 40)))
                assert.is_false(_IsShown(_LocatedQuest(3, 0, -81, 40, 40)))
            end)

            it("should show a quest of another zone whose open objective is in the current zone", function()
                assert.is_true(_IsShown(_LocatedQuest(1, 0, 1519, 12, 1519)))
            end)

            it("should show a complete quest of another zone whose finisher is in the current zone", function()
                local quest = _LocatedQuest(1, 1, 40, 40, 12)
                quest.isComplete = true

                assert.is_true(_IsShown(quest))
            end)

            it("should not show a complete quest whose finisher is in another zone, even with its objectives here", function()
                local quest = _LocatedQuest(1, 1, 40, 12, 40)
                quest.isComplete = true

                assert.is_false(_IsShown(quest))
            end)

            it("should show a category quest without any known location", function()
                local quest = _Quest(1, 0, {{Description = "Talk to your trainer"}}, -81)
                quest.enrichment = {Finisher = {}, SpecialObjectives = {}}

                assert.is_true(_IsShown(quest))
            end)

            it("should show a quest of another zone whose special objective is in the current zone", function()
                local quest = _Quest(1, 0, nil, 40)
                quest.enrichment = {Finisher = {}, SpecialObjectives = {{spawnList = {[7] = {Spawns = {[12] = {{1, 2}}}}}}}}

                assert.is_true(_IsShown(quest))
            end)

            it("should show a category quest whose objective has no spawn area", function()
                local quest = _Quest(1, 0, {{Description = "Rat slain: 0/5", enrichment = {spawnList = {[9] = {Spawns = {}}}}}}, -81)
                quest.enrichment = {Finisher = {}, SpecialObjectives = {{spawnList = {[7] = {}}}}}

                assert.is_true(_IsShown(quest))
            end)

            it("should not show a quest of another zone whose only objectives here are finished", function()
                local quest = _Quest(1, 0, {
                    {Description = "Wolf slain: 5/5", Completed = true, enrichment = {spawnList = {[1] = {Spawns = {[12] = {{1, 2}}}}}}},
                    {Description = "Bear slain: 0/5", Completed = false, enrichment = {spawnList = {[2] = {Spawns = {[40] = {{3, 4}}}}}}},
                }, 40)
                quest.enrichment = {Finisher = {}, SpecialObjectives = {{Completed = true, spawnList = {[7] = {Spawns = {[12] = {{1, 2}}}}}}}}

                assert.is_false(_IsShown(quest))
            end)

            it("should go by the quest log header for a quest unknown to the database", function()
                local hyjalQuest = _Quest(1, 0, {{Description = "Ember Worg slain: 0/8"}})
                hyjalQuest.zoneName = "Mount Hyjal"
                local classQuest = _Quest(2, 0, {{Description = "Talk to your trainer"}})
                classQuest.zoneName = "Warrior"

                assert.is_false(_IsShown(hyjalQuest))
                -- A header that is no zone tells nothing, so the quest is shown
                assert.is_true(_IsShown(classQuest))

                QuestiePlayer.GetCurrentZoneId = function() return 616 end
                assert.is_true(_IsShown(hyjalQuest))
            end)
        end)
    end)

    describe("GetShownZoneId", function()
        it("should not limit the zones, nor ask for the player's zone, while the current zone filter is off", function()
            assert.is_nil(QuestSection.GetShownZoneId())
            assert.spy(QuestiePlayer.GetCurrentZoneId).was.not_called()
        end)

        it("should limit the tracker to the player's zone while the current zone filter is on", function()
            Questie.db.profile.trackerShowOnlyCurrentZoneQuests = true

            assert.are_same(12, QuestSection.GetShownZoneId())
        end)

        it("should not limit the zones while the player's zone is unknown", function()
            Questie.db.profile.trackerShowOnlyCurrentZoneQuests = true
            QuestiePlayer.GetCurrentZoneId = function() return nil end

            assert.is_nil(QuestSection.GetShownZoneId())
        end)
    end)

    it("should show complete quests as complete", function()
        QuestSection.Draw(_Groups({{quest = _Quest(1, 1), zoneName = "Elwynn Forest"}}))

        assert.is_truthy(texts[3]:find("Quest Complete!", 1, true))
    end)

    it("should size the complete line like an objective", function()
        QuestSection.Draw(_Groups({{quest = _Quest(1, 1), zoneName = "Elwynn Forest"}}))

        assert.spy(TrackerLayout.UpdateLineWidth).was.called(1)
        assert.spy(TrackerLayout.UpdateLineWidth).was.called_with(drawnLines[3], 30)
    end)

    it("should size the failed line behind a secondary item button", function()
        TrackerUtils.AddQuestItemButtons = function(_, _, _, _, _, _, rePositionLine)
            rePositionLine()
            return true
        end

        QuestSection.Draw(_Groups({{quest = _Quest(1, -1), zoneName = "Elwynn Forest"}}))

        assert.spy(TrackerLayout.UpdateLineWidth).was.called_with(drawnLines[3], 54)
    end)

    it("should show failed quests as failed", function()
        QuestSection.Draw(_Groups({{quest = _Quest(1, -1), zoneName = "Elwynn Forest"}}))

        assert.is_truthy(texts[3]:find("Quest Failed!", 1, true))
    end)

    it("should show the completion text of a complete quest", function()
        _G.strfind = string.find
        TrackerUtils.GetCompletionText = function() return "Return to Marshal Dughan" end

        QuestSection.Draw(_Groups({{quest = _Quest(1, 1), zoneName = "Elwynn Forest"}}))

        assert.is_truthy(texts[3]:find("Return to Marshal Dughan", 1, true))
    end)

    it("should stop drawing when the line pool is exhausted", function()
        availableLines = 0

        QuestSection.Draw(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}}))

        assert.are_same({}, texts)
    end)

    it("should stop drawing when the item button pool is exhausted", function()
        TrackerUtils.AddQuestItemButtons = spy.new(function() return false end)

        QuestSection.Draw(_Groups({
            {quest = _Quest(1, 0), zoneName = "Elwynn Forest"},
            {quest = _Quest(2, 0), zoneName = "Elwynn Forest"},
        }))

        assert.spy(TrackerUtils.AddQuestItemButtons).was.called(1)
        assert.are_same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1"}, texts)
    end)

    describe("with quests behind a bar", function()
        local objectives = {{Description = "Wolf slain: 1/5", Completed = false}}

        it("passes only visible titles for rows and skips formatting titles for dots", function()
            local bar = QuestieLoader:ImportModule("TrackerBar")
            bar.Draw = spy.new(function() return 20, 14 end)
            TrackerData.GetColoredQuestName = spy.new(function(quest) return "Quest " .. quest.Id end)
            local quests = {
                {quest = _Quest(2, 0), zoneName = "Duskwood", isBehindBar = true},
                {quest = _Quest(3, 0), zoneName = "Duskwood", isBehindBar = true},
            }
            appearance.maxRows = 1
            Questie.db.profile.trackerDistantQuestStyle = "rows"
            Questie.db.profile.showQuestIDs.tracker = true
            QuestSection.Draw(_Groups(quests))
            assert.spy(TrackerData.GetColoredQuestName).was.called_with(quests[1].quest, true, false, true)
            assert.spy(bar.Draw).was.called_with(match._, {
                key = "Duskwood", kind = "rows", questIds = {2, 3}, dividerPosition = "above",
                questColors = {"color of 2", "color of 3"}, questNames = {"Quest 2"},
            }, TrackerLayout.GetMargins())

            Questie.db.profile.trackerShowQuestLevel = false
            QuestSection.Draw(_Groups(quests))
            assert.spy(TrackerData.GetColoredQuestName).was.called_with(quests[1].quest, false, false, true)

            Questie.db.profile.showQuestIDs.tracker = false
            QuestSection.Draw(_Groups(quests))
            assert.spy(TrackerData.GetColoredQuestName).was.called_with(quests[1].quest, false, false, false)

            Questie.db.profile.trackerDistantQuestStyle = "dots"
            QuestSection.Draw(_Groups(quests))
            assert.spy(bar.Draw).was.called_with(match._, {
                key = "Duskwood", kind = "dots", questIds = {2, 3}, dividerPosition = "above", questColors = {"color of 2", "color of 3"},
            }, TrackerLayout.GetMargins())
            assert.spy(TrackerData.GetColoredQuestName).was.called(3)
        end)

        it("includes the same state suffix as the title when a minimized quest is behind a closed bar", function()
            local complete, failed = _Quest(1, 1), _Quest(2, -1)
            local quests = {
                {quest = complete, zoneName = "Duskwood", isBehindBar = true},
                {quest = failed, zoneName = "Duskwood", isBehindBar = true},
            }
            Questie.db.char.collapsedQuests[2] = true
            TrackerData.GetColoredQuestName = spy.new(function(quest) return "Quest " .. quest.Id end)

            QuestSection.Draw(_Groups(quests))
            assert.spy(TrackerData.GetColoredQuestName).was.called_with(complete, true, false, false)
            assert.spy(TrackerData.GetColoredQuestName).was.called_with(failed, true, true, false)

            Questie.db.profile.collapseCompletedQuests = true
            QuestSection.Draw(_Groups(quests))
            assert.spy(TrackerData.GetColoredQuestName).was.called_with(complete, true, true, false)
            assert.is_nil(Questie.db.char.collapsedQuests[1])
        end)

        it("should draw a bar in the colors of the quests behind it, in their order, but not those quests", function()
            QuestSection.Draw(_Groups({
                {quest = _Quest(1, 0, objectives), zoneName = "Thousand Needles"},
                {quest = _Quest(2, 0, objectives), zoneName = "Thousand Needles", isBehindBar = true},
                {quest = _Quest(3, 0, objectives), zoneName = "Thousand Needles", isBehindBar = true},
                {quest = _Quest(4, 0), zoneName = "Duskwood", isBehindBar = true},
            }))

            assert.are_same({
                "|cFFC0C0C0Thousand Needles|r", "Quest 1", "Wolf slain: 1/5", "bar: color of 2, color of 3",
                "|cFFC0C0C0Duskwood|r", "bar: color of 4",
            }, texts)
        end)

        it("puts the expanded divider before the first distant quest when positioned above", function()
            appearance.expandedDividerPosition = "above"
            DistantQuestSummary.Toggle("Duskwood")
            QuestSection.Draw(_Groups({
                {quest = _Quest(1, 0), zoneName = "Duskwood"},
                {quest = _Quest(2, 0, objectives), zoneName = "Duskwood", isBehindBar = true},
                {quest = _Quest(3, 0), zoneName = "Duskwood", isBehindBar = true},
            }))

            assert.are.same({
                "|cFFC0C0C0Duskwood|r", "Quest 1", "expanded above", "Quest 2", "Wolf slain: 1/5", "Quest 3",
            }, texts)
        end)

        it("keeps the expanded controls in their own zone when the next zone is collapsed", function()
            DistantQuestSummary.Toggle("Thousand Needles")

            QuestSection.Draw(_Groups({
                {quest = _Quest(1, 0), zoneName = "Thousand Needles"},
                {quest = _Quest(2, 0, objectives), zoneName = "Thousand Needles", isBehindBar = true},
                {quest = _Quest(3, 0), zoneName = "Duskwood", isBehindBar = true},
            }))

            assert.are_same({
                "|cFFC0C0C0Thousand Needles|r", "Quest 1",
                "Quest 2", "Wolf slain: 1/5", "expanded below",
                "|cFFC0C0C0Duskwood|r", "bar: color of 3",
            }, texts)
        end)

        it("should draw neither the quests nor the bar of a collapsed group", function()
            Questie.db.char.collapsedZones = {["Thousand Needles"] = true}

            QuestSection.Draw(_Groups({
                {quest = _Quest(1, 0), zoneName = "Thousand Needles"},
                {quest = _Quest(2, 0), zoneName = "Thousand Needles", isBehindBar = true},
            }))

            assert.are_same({"|cFFC0C0C0Thousand Needles +|r"}, texts)
        end)

    end)

    describe("HasVisibleQuestItems", function()
        before_each(function()
            TrackerUtils.GetQuestItemIds = function(quest) return quest.Id == 1 and {5} or {} end
        end)

        it("should return true when a shown quest has a quest item", function()
            assert.is_true(QuestSection.HasVisibleQuestItems(_Groups({
                {quest = _Quest(2, 0), zoneName = "Elwynn Forest"},
                {quest = _Quest(1, 0), zoneName = "Elwynn Forest"},
            })))
        end)

        it("should return false when no quest has a quest item", function()
            assert.is_false(QuestSection.HasVisibleQuestItems(_Groups({{quest = _Quest(2, 0), zoneName = "Elwynn Forest"}})))
        end)

        it("should return false when the quest with a quest item is in a collapsed zone", function()
            Questie.db.char.collapsedZones["Elwynn Forest"] = true

            assert.is_false(QuestSection.HasVisibleQuestItems(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}})))
        end)

        it("should return false when the quest with a quest item is collapsed", function()
            Questie.db.char.collapsedQuests[1] = true

            assert.is_false(QuestSection.HasVisibleQuestItems(_Groups({{quest = _Quest(1, 0), zoneName = "Elwynn Forest"}})))
        end)

        it("should return false when the quest with a quest item is behind a closed bar", function()
            assert.is_false(QuestSection.HasVisibleQuestItems(_Groups({
                {quest = _Quest(2, 0), zoneName = "Elwynn Forest"},
                {quest = _Quest(1, 0), zoneName = "Elwynn Forest", isBehindBar = true},
            })))
        end)

        it("uses the same expansion decision for the item column and the displayed quests", function()
            local quests = {{quest = _Quest(1, 0), zoneName = "Elwynn Forest", isBehindBar = true}}
            local groups, details = _Groups(quests)
            DistantQuestSummary.Toggle("Elwynn Forest")

            -- The queued click takes effect on the next layout.
            assert.is_false(QuestSection.HasVisibleQuestItems(groups, details))
            QuestSection.Draw(groups, details)
            assert.are.same({"|cFFC0C0C0Elwynn Forest|r", "bar: color of 1"}, texts)

            texts = {}
            groups, details = _Groups(quests)
            assert.is_true(QuestSection.HasVisibleQuestItems(groups, details))
            QuestSection.Draw(groups, details)
            assert.are.same({"|cFFC0C0C0Elwynn Forest|r", "Quest 1", "expanded below"}, texts)
        end)

        it("should return true when the quest with a quest item is behind an open bar", function()
            DistantQuestSummary.Toggle("Elwynn Forest")

            assert.is_true(QuestSection.HasVisibleQuestItems(_Groups({
                {quest = _Quest(1, 0), zoneName = "Elwynn Forest", isBehindBar = true},
            })))
        end)

        it("should return false when the quest with a quest item is behind an open bar in a collapsed zone", function()
            DistantQuestSummary.Toggle("Elwynn Forest")
            Questie.db.char.collapsedZones["Elwynn Forest"] = true

            assert.is_false(QuestSection.HasVisibleQuestItems(_Groups({
                {quest = _Quest(1, 0), zoneName = "Elwynn Forest", isBehindBar = true},
            })))
        end)

        it("should return false when the quest with a quest item gets collapsed as completed", function()
            Questie.db.profile.collapseCompletedQuests = true

            assert.is_false(QuestSection.HasVisibleQuestItems(_Groups({{quest = _Quest(1, 1), zoneName = "Elwynn Forest"}})))
        end)

    end)
end)
