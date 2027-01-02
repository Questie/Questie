dofile("setupTests.lua")
local match = require("luassert.match")
dofile("Modules/Quest/ActiveQuests.lua")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")

describe("TrackerData", function()
    local TrackerData, QuestieLib, QuestieDB, QuestiePlayer, QuestLogCache, compat
    local entries, cached, completion
    local originalGetNumEntries, originalGetTitle, originalGetIndex, originalGetQuestSortIndex, originalGetInfo

    before_each(function()
        compat = QuestieLoader:ImportModule("QuestieCompat")
        originalGetNumEntries = compat.GetNumQuestLogEntries
        originalGetTitle = compat.GetQuestLogTitle
        originalGetIndex = compat.GetQuestLogIndexByID
        originalGetQuestSortIndex = _G.GetQuestSortIndex
        originalGetInfo = C_QuestLog.GetInfo
        _G.GetQuestSortIndex = nil
        C_QuestLog.GetInfo = nil
        Questie.db.profile = WithIdSettings({trackerColorObjectives = "minimal"})
        entries = {
            {title = "Northshire Abbey", isHeader = true},
            {title = "Nibbled-On Book", id = 91741, level = 2},
        }
        cached = {}
        completion = 0
        compat.GetNumQuestLogEntries = function() return #entries end
        compat.GetQuestLogTitle = function(index)
            local entry = entries[index]
            if not entry then return nil end
            return entry.title, entry.level, nil, entry.isHeader, nil, entry.complete, nil, entry.id
        end
        compat.GetQuestLogIndexByID = function(id)
            for index, entry in ipairs(entries) do
                if entry.id == id then return index end
            end
        end
        QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
        QuestLogCache.TryGetQuest = function(id) return cached[id] end
        QuestLogCache.GetQuest = spy.new(function() error("Reporting getter must not be used for optional reads") end)
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        ActiveQuests.Reset()
        QuestiePlayer.GetPlayerLevel = function() return 2 end
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.IsComplete = function() return completion end
        QuestieDB.QueryNPCSingle = function() return "Wolf" end
        QuestieDB.QueryItemSingle = function() return "Note" end
        QuestieDB.IsPvPQuest = function() return false end
        QuestieDB.GetQuestTagInfo = function() return nil end
        local trackerUtils = QuestieLoader:ImportModule("TrackerUtils")
        trackerUtils.GetQuestItemIds = function() return {} end
        trackerUtils.GetCompletionText = function() return nil end
        QuestieLoader:ImportModule("QuestieEvent").IsEventQuest = function() return false end
        dofile("Localization/l10n.lua")
        dofile("Modules/Libs/QuestieLib.lua")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetLoadedQuestObjectives = spy.new(function() error("Tracker must not load objectives") end)
        QuestieLib.GetLevelString = function(_, _, level) return "[" .. level .. "] " end
        dofile("Modules/Tracker/TrackerQuestieBehavior.lua")
        dofile("Modules/QuestLinks/Link.lua")
        dofile("Modules/Tracker/TrackerData.lua")
        TrackerData = QuestieLoader:ImportModule("TrackerData")
    end)

    after_each(function()
        compat.GetNumQuestLogEntries = originalGetNumEntries
        compat.GetQuestLogTitle = originalGetTitle
        compat.GetQuestLogIndexByID = originalGetIndex
        _G.GetQuestSortIndex = originalGetQuestSortIndex
        C_QuestLog.GetInfo = originalGetInfo
        Questie.IsForever = nil
    end)

    describe("modern native headers", function()
        local originalGetCVarBool

        before_each(function()
            originalGetCVarBool = _G.GetCVarBool
            _G.GetCVarBool = function() return false end
            -- Forever report: legacy sort index 3 names Zephras in the modern list, not the Shaman header at 6.
            entries = {
                {title = "Mulgore", isHeader = true},
                {title = "The Longwalkers", id = 98430},
                {title = "Zephras Isle", isHeader = true},
                {title = "The Anchors of Zephras", id = 94414},
                {title = "The Earthen Ring", id = 95349},
                {title = "Shaman", isHeader = true},
                {title = "Call of Earth", id = 1521},
                {title = "Call of Fire", id = 1523},
            }
            C_QuestLog.GetInfo = function(index)
                local entry = entries[index]
                if entry then
                    return {title = entry.title, questID = entry.id or 0, isHeader = entry.isHeader, level = 10}
                end
            end
            -- Exercise the real compatibility wrapper's modern API selection.
            compat.GetQuestLogTitle = originalGetTitle
            _G.GetQuestSortIndex = spy.new(function() return 3 end)
        end)

        after_each(function()
            _G.GetCVarBool = originalGetCVarBool
        end)

        it("does not interpret legacy sort indices as modern headers in a full refresh", function()
            local snapshot = TrackerData.Refresh()

            assert.are.equal("Shaman", snapshot[1521].zoneName)
            assert.are.equal("Shaman", snapshot[1523].zoneName)
            assert.are.equal("Mulgore", snapshot[98430].zoneName)
            assert.are.equal("Zephras Isle", snapshot[94414].zoneName)
            assert.spy(_G.GetQuestSortIndex).was.not_called()
        end)

        it("uses the modern preceding header for a single quest refresh", function()
            local quest = TrackerData.RefreshQuest(1523)

            assert.are.equal("Call of Fire", quest.name)
            assert.are.equal("Shaman", quest.zoneName)
            assert.spy(_G.GetQuestSortIndex).was.not_called()
        end)
    end)

    describe("Era header ordinals", function()
        local captures = dofile("test/fixtures/eraQuestHeaders.lua")
        local expectedGroups = {
            [317] = "Dun Morogh", [313] = "Dun Morogh", [2158] = "Elwynn Forest",
            [54] = "Northshire Valley", [332] = "Stormwind City",
        }

        local function UseCapture(capture)
            entries = capture.entries
            compat.GetNumQuestLogEntries = function() return capture.numEntries, 5 end
            _G.GetQuestSortIndex = function(index) return entries[index].sortOrdinal end
        end

        for _, case in ipairs({
            {name = "expanded", capture = captures.expanded},
            {name = "middle collapsed", capture = captures.middleCollapsed},
            {name = "first and last collapsed", capture = captures.firstAndLastCollapsed},
            {name = "all collapsed", capture = captures.allCollapsed},
        }) do
            it("groups the " .. case.name .. " log using header ordinals, not log indices", function()
                UseCapture(case.capture)

                local snapshot = TrackerData.Refresh()

                assert.are.equal(5, QuestieLib:Count(snapshot))
                for id, zone in pairs(expectedGroups) do
                    assert.are.equal(zone, snapshot[id].zoneName)
                end
            end)

            it("resolves single quests in the " .. case.name .. " log before any bulk refresh", function()
                UseCapture(case.capture)

                for id, zone in pairs(expectedGroups) do
                    assert.are.equal(zone, TrackerData.RefreshQuest(id).zoneName)
                end
            end)
        end

        it("does not need a sort ordinal for quests inside the visible entry count", function()
            UseCapture(captures.expanded)
            _G.GetQuestSortIndex = spy.new(function() error("Expanded quests use their preceding header") end)

            assert.are.equal("Stormwind City", TrackerData.Refresh()[332].zoneName)
            assert.are.equal("Stormwind City", TrackerData.RefreshQuest(332).zoneName)
            assert.spy(_G.GetQuestSortIndex).was.not_called()
        end)

        it("keeps a hidden quest's known header when the sort API is unavailable", function()
            UseCapture(captures.expanded)
            local quest = TrackerData.Refresh()[332]
            UseCapture(captures.firstAndLastCollapsed)
            _G.GetQuestSortIndex = nil

            assert.are.equal(quest, TrackerData.Refresh()[332])
            assert.are.equal("Stormwind City", quest.zoneName)
            assert.are.equal("Stormwind City", TrackerData.RefreshQuest(332).zoneName)
        end)

        it("keeps a hidden quest's known header when the ordinal is out of range", function()
            UseCapture(captures.expanded)
            TrackerData.Refresh()
            UseCapture(captures.firstAndLastCollapsed)
            _G.GetQuestSortIndex = function() return 99 end

            assert.are.equal("Stormwind City", TrackerData.RefreshQuest(332).zoneName)
            assert.are.equal("Stormwind City", TrackerData.Refresh()[332].zoneName)
        end)

        it("does not assign an unrelated preceding header to a new hidden quest without an ordinal", function()
            UseCapture(captures.firstAndLastCollapsed)
            _G.GetQuestSortIndex = function() return nil end

            assert.is_nil(TrackerData.RefreshQuest(332).zoneName)
            assert.is_nil(TrackerData.Refresh()[332].zoneName)
        end)
    end)

    describe("collapsed native headers", function()
        before_each(function()
            -- Observed on MoP: collapsed headers precede every quest, rather than enclosing their own quests.
            entries = {
                {title = "Hellfire Peninsula", isHeader = true},
                {title = "Molten Core", isHeader = true},
                {title = "Attunement to the Core", id = 7848, level = 60},
                {title = "The Legion Reborn", id = 10141, level = 61},
                {title = "Know your Enemy", id = 10160, level = 61},
            }
            compat.GetNumQuestLogEntries = function() return 2, 3 end
            local headerOrdinals = {[3] = 2, [4] = 1, [5] = 1}
            _G.GetQuestSortIndex = spy.new(function(index) return headerOrdinals[index] end)
        end)

        it("groups all quests under their explicit native header during a full refresh", function()
            local snapshot = TrackerData.Refresh()

            assert.are.equal("Molten Core", snapshot[7848].zoneName)
            assert.are.equal("Hellfire Peninsula", snapshot[10141].zoneName)
            assert.are.equal("Hellfire Peninsula", snapshot[10160].zoneName)
            assert.spy(_G.GetQuestSortIndex).was.called_with(3)
            assert.spy(_G.GetQuestSortIndex).was.called_with(4)
            assert.spy(_G.GetQuestSortIndex).was.called_with(5)
        end)

        it("preserves the correct header when refreshing one quest after a full layout", function()
            local snapshot = TrackerData.Refresh()
            local quest = snapshot[10141]

            local refreshed = TrackerData.RefreshQuest(10141)

            assert.are.equal(quest, refreshed)
            assert.are.equal("Hellfire Peninsula", refreshed.zoneName)
            assert.are.equal("Molten Core", snapshot[7848].zoneName)
        end)
    end)

    describe("quest log index", function()
        local trackerUtils

        before_each(function()
            trackerUtils = QuestieLoader:ImportModule("TrackerUtils")
            trackerUtils.GetQuestItemIds = spy.new(function() return {} end)
            trackerUtils.GetCompletionText = spy.new(function() return nil end)
        end)

        it("should pass the log index of a visible quest to the item and completion text lookups", function()
            TrackerData.Refresh()

            assert.spy(trackerUtils.GetQuestItemIds).was.called_with(match._, 0, 2)
            assert.spy(trackerUtils.GetCompletionText).was.called_with(trackerUtils, match._, 2)
        end)

        it("should not pass the log index of a quest beyond the visible entries of a legacy log", function()
            compat.GetNumQuestLogEntries = function() return 1 end

            TrackerData.Refresh()

            assert.spy(trackerUtils.GetQuestItemIds).was.called_with(match._, 0, nil)
            assert.spy(trackerUtils.GetCompletionText).was.called_with(trackerUtils, match._, nil)
        end)
    end)

    it("enumerates quest titles beyond Titan's underreported entry count", function()
        -- Reproduce the reported counts (4 entries, 6 quests) without assuming the title API shares that limit.
        entries = {
            {title = "Header A", isHeader = true},
            {title = "Header B", isHeader = true},
            {title = "Header C", isHeader = true},
            {title = "Header D", isHeader = true},
            {title = "First quest", id = 101, level = 2},
            {title = "Second quest", id = 102, level = 2},
            {title = "Third quest", id = 103, level = 2},
            {title = "Fourth quest", id = 104, level = 2},
            {title = "Fifth quest", id = 105, level = 2},
            {title = "Sixth quest", id = 106, level = 2},
        }
        compat.GetNumQuestLogEntries = function() return 4, 6 end

        local snapshot = TrackerData.Refresh()

        assert.are.equal(6, QuestieLib:Count(snapshot))
        assert.are.equal("First quest", snapshot[101].name)
        assert.are.equal("Sixth quest", snapshot[106].name)
        -- Membership remains readable even when the hidden quest's header association is unavailable.
        assert.is_nil(snapshot[106].zoneName)
        assert.are.equal(snapshot[101], TrackerData.Refresh()[101])
        assert.spy(QuestieLib.GetLoadedQuestObjectives).was.not_called()
    end)

    it("builds native objective data and delegates quest completion without a temporary result", function()
        entries[2].complete = 1
        cached[91741] = {isComplete = 1, objectives = {
            [3] = {text = "Return the book.", type = "log",
                numFulfilled = 1, numRequired = 1, finished = true},
        }}
        local behavior = QuestieLoader:ImportModule("TrackerQuestieBehavior")
        local appliedQuest
        behavior.Apply = spy.new(function(displayQuest, snapshot, nativeComplete)
            appliedQuest = displayQuest
            assert.are.equal("Nibbled-On Book", displayQuest.name)
            assert.are.equal("Northshire Abbey", displayQuest.zoneName)
            assert.is_nil(displayQuest.completionState)
            assert.is_nil(displayQuest.isComplete)
            assert.are.equal(1, nativeComplete)
            assert.are.equal("Return the book.", displayQuest.Objectives[1].Description)
            assert.are.equal(3, displayQuest.Objectives[1].NativeIndex)
            assert.are.equal(cached[91741], snapshot)
        end)
        QuestieDB.IsComplete = spy.new(function() error("Baseline must not query QuestieDB") end)
        QuestieDB.QueryNPCSingle = spy.new(function() error("Baseline must not query entities") end)

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(displayQuest, appliedQuest)
        assert.spy(behavior.Apply).was.called(1)
        assert.spy(QuestieDB.IsComplete).was.not_called()
        assert.spy(QuestieDB.QueryNPCSingle).was.not_called()
    end)

    it("renders the live Nibbled-On Book objective without a database quest", function()
        cached[91741] = {objectives = {
            {text = "Return the book to Brother Paxton.",
                type = "log", numFulfilled = 1, numRequired = 1, finished = true},
        }}
        completion = 1

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal("Nibbled-On Book", displayQuest.name)
        assert.are.equal("Northshire Abbey", displayQuest.zoneName)
        assert.are.equal(2, displayQuest.level)
        assert.are.equal(1, displayQuest:IsComplete())
        assert.is_true(displayQuest.isComplete)
        assert.is_nil(displayQuest.enrichment)
        assert.are.equal("|cFFEEEEEE" .. "Return the book to Brother Paxton.", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
        assert.is_nil(ActiveQuests.Get(91741))
    end)

    it("keeps unfamiliar objective types readable rather than treating their numbers as counters", function()
        cached[91741] = {objectives = {{text = "Follow the apparition.",
            type = "futureType", numFulfilled = 0, numRequired = 100, finished = false}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.are.equal("futureType", objective.Type)
        assert.are.equal("|cFFEEEEEEFollow the apparition.", TrackerData.GetObjectiveText(objective))
    end)

    it("respects completion for unfamiliar types without interpreting their numeric fields", function()
        cached[91741] = {objectives = {{text = "Follow the apparition.",
            type = "futureType", numFulfilled = 0, numRequired = 100, finished = true}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.is_true(objective.Completed)
    end)

    it("uses the normalized cache instead of overwriting it with another client read", function()
        cached[91741] = {objectives = {{text = "Wolf: 3/5", type = "monster", numFulfilled = 3, numRequired = 5}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.are.equal(3, objective.Collected)
        assert.spy(QuestieLib.GetLoadedQuestObjectives).was.not_called()
    end)

    it("keeps objectives after omitted cache rows in native order with their original enrichment", function()
        local original = {Id = 10, Index = 3, Type = "monster", spawnList = {}}
        local otherOriginal = {Id = 20, Index = 1, Type = "monster", spawnList = {}}
        -- Empty native rows are omitted from the cache. Lua 5.1's pairs visits these sparse keys as 1, 5, 9, 7, 3,
        -- so this fails unless the native indices are sorted.
        cached[91741] = {objectives = {
            [1] = {text = "Bear slain: 0/2", type = "monster", numFulfilled = 0, numRequired = 2},
            [3] = {text = "Wolf slain: 2/5", type = "monster", numFulfilled = 2, numRequired = 5},
            [5] = {text = "Read the book.", type = "log", finished = false},
            [7] = {text = "Boar slain: 1/4", type = "monster", numFulfilled = 1, numRequired = 4},
            [9] = {text = "Return to Marshal Dughan.", type = "log", finished = false},
        }}
        ActiveQuests.Add(91741, {
            Objectives = {[1] = otherOriginal, [3] = original},
            ObjectiveData = {[1] = {Id = 20, Type = "monster"}, [3] = {Id = 10, Type = "monster"}},
        })

        local displayQuest = TrackerData.RefreshQuest(91741)

        local nativeIndices = {}
        for displayIndex, displayObjective in ipairs(displayQuest.Objectives) do
            assert.are.equal(displayIndex, displayObjective.Index)
            nativeIndices[displayIndex] = displayObjective.NativeIndex
        end
        assert.are.same({1, 3, 5, 7, 9}, nativeIndices)
        assert.are.equal(original, displayQuest.Objectives[2].enrichment)
        assert.are.equal("Read the book.", displayQuest.Objectives[3].Description)
    end)

    it("preserves native counter placement and punctuation", function()
        cached[91741] = {objectives = {{text = "9/15 Windstone Cluster.",
            type = "item", numFulfilled = 9, numRequired = 15, finished = false}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.are.equal("9/15 Windstone Cluster.", objective.Description)
        assert.are.equal("|cFFEEEEEE9/15 Windstone Cluster.", TrackerData.GetObjectiveText(objective))
    end)

    describe("bank counts", function()
        local objective, bank, getItemCount, colorize, chest
        local plain = "|cFFEEEEEEClam Meat: 5/10"

        before_each(function()
            getItemCount, colorize, chest = compat.GetItemCount, Questie.Colorize, Questie.icons.chest
            Questie.db.profile.trackerShowBankCounts = true
            Questie.icons.chest = "chest"
            Questie.Colorize = function(_, text, color) return color .. text end
            objective = {Type = "item", Id = 7974, Description = "Clam Meat: 5/10", Collected = 5, Needed = 10, Completed = false}
            bank = 5
            compat.GetItemCount = spy.new(function(id, includeBank)
                assert.are.equal(7974, id)
                return includeBank and 5 + bank or 5
            end)
        end)

        after_each(function()
            compat.GetItemCount, Questie.Colorize, Questie.icons.chest = getItemCount, colorize, chest
            TrackerData.bankItemCountProvider = nil
        end)

        it("only colors the bank quantity and drops it when the bank is empty", function()
            assert.are.equal(plain .. " |Tchest:0|tgreen5", TrackerData.GetObjectiveText(objective))
            assert.is_false(objective.Completed)
            assert.are.equal(5, objective.Collected)
            bank = 4
            assert.are.equal(plain .. " |Tchest:0|tgray4", TrackerData.GetObjectiveText(objective))
            bank = 0
            assert.are.equal(plain, TrackerData.GetObjectiveText(objective))
        end)

        it("skips inventory reads for disabled, completed, unmapped and non-item rows", function()
            Questie.db.profile.trackerShowBankCounts = false
            assert.are.equal(plain, TrackerData.GetObjectiveText(objective))
            Questie.db.profile.trackerShowBankCounts = true
            objective.Completed = true
            assert.are.equal(plain, TrackerData.GetObjectiveText(objective))
            objective.Completed, objective.Type = false, "monster"
            assert.are.equal(plain, TrackerData.GetObjectiveText(objective))
            objective.Type, objective.Id = "item", nil
            assert.are.equal(plain, TrackerData.GetObjectiveText(objective))
            assert.spy(compat.GetItemCount).was.not_called()
        end)

        it("uses a provider instead of adding it to the native bank count", function()
            TrackerData.bankItemCountProvider = function(id) return id == 7974 and 2 or nil end
            assert.are.equal(plain .. " |Tchest:0|tgray2", TrackerData.GetObjectiveText(objective))
            assert.spy(compat.GetItemCount).was.called(1)
            TrackerData.bankItemCountProvider = function() return 0 end
            assert.are.equal(plain, TrackerData.GetObjectiveText(objective))
            TrackerData.bankItemCountProvider = function() return nil end
            assert.are.equal(plain .. " |Tchest:0|tgreen5", TrackerData.GetObjectiveText(objective))
        end)
    end)

    it("keeps partial-progress colors without rebuilding the text from counts", function()
        Questie.db.profile.trackerColorObjectives = "redToGreen"
        cached[91741] = {objectives = {{text = "Wolf slain: 1/4", type = "monster",
            numFulfilled = 1, numRequired = 4, finished = false}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.are.equal("|cFFfe7f00Wolf slain: 1/4", TrackerData.GetObjectiveText(objective))
    end)

    it("uses cached completion for counted objectives even when their counts disagree", function()
        Questie.db.profile.trackerColorObjectives = "whiteAndGreen"
        cached[91741] = {objectives = {{text = "Wolf slain: 3/5", type = "monster",
            numFulfilled = 3, numRequired = 5, finished = true, raw_finished = false}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.is_true(objective.Completed)
        assert.are.equal("|cFF28ff28Wolf slain: 3/5", TrackerData.GetObjectiveText(objective))
    end)

    it("shows the title while the initial cache load is pending", function()
        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal("Nibbled-On Book", displayQuest.name)
        assert.is_false(displayQuest.objectivesLoaded)
        assert.are.equal(0, displayQuest:IsComplete())
        assert.are.same({}, displayQuest.Objectives)
    end)

    it("uses the first cached objectives without replacing the quest record", function()
        local displayQuest = TrackerData.RefreshQuest(91741)
        cached[91741] = {objectives = {{text = "Inspect the book.",
            type = "event", numFulfilled = 0, numRequired = 0, finished = false}}}

        assert.are.equal(displayQuest, TrackerData.RefreshQuest(91741))
        assert.is_true(displayQuest.objectivesLoaded)
        assert.are.equal("Inspect the book.", displayQuest.Objectives[1].Description)
        assert.are.equal("|cFFEEEEEEInspect the book.", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
    end)

    it("refreshes native text and progress without replacing the display row", function()
        cached[91741] = {objectives = {{text = "9/15 Windstone Cluster", type = "item",
            numFulfilled = 9, numRequired = 15, finished = false}}}
        local displayQuest = TrackerData.RefreshQuest(91741)
        local objective = displayQuest.Objectives[1]
        cached[91741].objectives[1] = {text = "10/15 Windstone Cluster", type = "item",
            numFulfilled = 10, numRequired = 15, finished = false}

        TrackerData.Refresh()

        assert.are.equal(objective, displayQuest.Objectives[1])
        assert.is_true(displayQuest.objectivesLoaded)
        assert.are.equal(10, objective.Collected)
        assert.are.equal("|cFFEEEEEE10/15 Windstone Cluster", TrackerData.GetObjectiveText(objective))
    end)

    it("uses existing completion behavior rather than inferring completion from an empty list", function()
        cached[91741] = {objectives = {}}

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.is_true(displayQuest.objectivesLoaded)
        assert.are.equal(0, displayQuest:IsComplete())
        assert.is_false(displayQuest.isComplete)
    end)

    it("uses native membership even if a removed quest remains in the objective cache", function()
        cached[91741] = {objectives = {}}
        TrackerData.Refresh()
        entries = {}

        assert.is_false(TrackerData.ContainsQuest(91741))
        assert.is_nil(TrackerData.RefreshQuest(91741))
        assert.are.same({}, TrackerData.GetQuests())
    end)

    it("forgets an explicitly removed snapshot before the quest is accepted again", function()
        cached[91741] = {objectives = {{text = "Inspect the book.", type = "event", finished = true}}}
        local previous = TrackerData.RefreshQuest(91741)
        TrackerData.RemoveQuest(91741)
        assert.is_nil(TrackerData.GetQuest(91741))
        cached[91741] = nil

        local current = TrackerData.RefreshQuest(91741)

        assert.are_not.equal(previous, current)
        assert.is_false(current.objectivesLoaded)
        assert.are.same({}, current.Objectives)
    end)

    it("preserves Questie's additional completion boolean independently of the numeric state", function()
        cached[91741] = {objectives = {}}
        ActiveQuests.Add(91741, {isComplete = true, Objectives = {}})

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(0, displayQuest:IsComplete())
        assert.is_true(displayQuest.isComplete)
    end)

    it("gives failure precedence over the additional completion boolean", function()
        cached[91741] = {objectives = {}}
        completion = -1
        ActiveQuests.Add(91741, {isComplete = true, Objectives = {}})

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(-1, displayQuest:IsComplete())
        assert.is_false(displayQuest.isComplete)
    end)

    it("updates failure even while objectives are unavailable", function()
        entries[2].complete = -1

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(-1, displayQuest:IsComplete())
        assert.is_false(displayQuest.isComplete)
    end)

    it("retains indexed objective enrichment without mutating its original map object", function()
        local original = {Id = 10, Type = "monster", Description = "Wolf", spawnList = {{name = "Wolf"}}}
        ActiveQuests.Add(91741, {
            Objectives = {original}, ObjectiveData = {{Id = 10, Type = "monster"}}, SpecialObjectives = {},
        })
        cached[91741] = {objectives = {{text = "Wolf: 2/5", type = "monster", numFulfilled = 2, numRequired = 5}}}

        local displayQuest = TrackerData.RefreshQuest(91741)
        local objective = displayQuest.Objectives[1]

        assert.are.equal(original, objective.enrichment)
        assert.are.equal(original.spawnList, objective.spawnList)
        assert.are.equal(2, objective.Collected)
        assert.is_nil(original.Collected)
        assert.are.equal("|cFFEEEEEEWolf: 2/5", TrackerData.GetObjectiveText(objective))

        dofile("Modules/Libs/DistanceUtils.lua")
        local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
        DistanceUtils.GetNearestObjective = spy.new(function() return {10, 20}, 12, "Wolf", 100 end)

        local spawn = DistanceUtils.GetNearestSpawnForQuest(displayQuest)

        assert.are.same({10, 20}, spawn)
        assert.spy(DistanceUtils.GetNearestObjective).was.called_with(original.spawnList)
    end)

    it("keeps native wording and progress when the indexed database objective has different wording", function()
        local original = {Id = 10, Type = "monster", Description = "Database wording"}
        local metadata = {Id = 10, Type = "monster", Text = "Database wording"}
        local specialObjectives = {{Id = 99}}
        ActiveQuests.Add(91741, {
            Objectives = {original}, ObjectiveData = {metadata}, SpecialObjectives = specialObjectives,
        })
        cached[91741] = {objectives = {{text = "Boar: 1/4", type = "monster", numFulfilled = 1, numRequired = 4}}}

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(original, displayQuest.Objectives[1].enrichment)
        assert.are.equal(10, displayQuest.Objectives[1].Id)
        assert.are.equal(metadata, displayQuest.ObjectiveData[1])
        assert.are.equal(specialObjectives, displayQuest.SpecialObjectives)
        assert.are.equal("|cFFEEEEEEBoar: 1/4", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
    end)

    it("renders new live objectives absent from an otherwise known database quest", function()
        ActiveQuests.Add(91741, {Objectives = {}, ObjectiveData = {}})
        cached[91741] = {objectives = {{text = "Read the note.", type = "log", numFulfilled = 0, numRequired = 1}}}

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(1, #displayQuest.Objectives)
        assert.is_nil(displayQuest.Objectives[1].enrichment)
        assert.are.equal("Read the note.", displayQuest.Objectives[1].Description)
    end)

    it("preserves the existing missing-source-item synthetic objective", function()
        local original = {
            Id = 44, Type = "item", Description = "Note",
            Needed = 1, Collected = 0, Completed = false, spawnList = {},
        }
        ActiveQuests.Add(91741, {sourceItemId = 44, Objectives = {original}})
        cached[91741] = {objectives = {}}

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(original, displayQuest.Objectives[1].enrichment)
        assert.are.equal(1, displayQuest.Objectives[1].Index)
        assert.are.equal(91741, displayQuest.Objectives[1].questId)
        assert.is_nil(original.Index)
        assert.are.equal(original.spawnList, displayQuest.Objectives[1].spawnList)
        assert.is_false(displayQuest.Objectives[1].Completed)
        assert.are.equal("|cFFEEEEEENote: 0/1", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
    end)

    it("does not infer unfamiliar objective completion from equal numeric fields", function()
        cached[91741] = {objectives = {{text = "Follow the apparition.",
            type = "futureType", numFulfilled = 1, numRequired = 1, finished = false}}}

        local objective = TrackerData.RefreshQuest(91741).Objectives[1]

        assert.is_false(objective.Completed)
        assert.are.equal("|cFFEEEEEEFollow the apparition.", TrackerData.GetObjectiveText(objective))
    end)

    it("does not let additional completion hide a live objective whose database metadata is missing", function()
        ActiveQuests.Add(91741, {
            isComplete = true, Objectives = {{Id = 10, Type = "monster"}},
            ObjectiveData = {},
        })
        cached[91741] = {objectives = {{text = "Boar: 0/4", type = "monster", numFulfilled = 0, numRequired = 4, finished = false}}}

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(0, displayQuest:IsComplete())
        assert.is_false(displayQuest.isComplete)
        assert.is_false(displayQuest.Objectives[1].Completed)
    end)

    it("keeps additional completion for objectives with indexed enrichment", function()
        ActiveQuests.Add(91741, {
            isComplete = true, Objectives = {{Id = 10, Type = "monster"}},
            ObjectiveData = {{Id = 10, Type = "monster"}},
        })
        cached[91741] = {objectives = {{text = "Wolf: 4/4", type = "monster", numFulfilled = 4, numRequired = 4, finished = true}}}

        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal(0, displayQuest:IsComplete())
        assert.is_true(displayQuest.isComplete)
    end)

    it("does not report an error for an initial objective cache miss", function()
        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.is_false(displayQuest.objectivesLoaded)
        assert.spy(QuestLogCache.GetQuest).was.not_called()
        assert.spy(QuestieLib.GetLoadedQuestObjectives).was.not_called()
    end)

    it("reads individual and full snapshots without fetching or checking native membership", function()
        assert.is_nil(TrackerData.GetQuest(91741)) -- A getter does not initialize a native quest.
        local snapshot = TrackerData.Refresh()
        local displayQuest = snapshot[91741]
        compat.GetNumQuestLogEntries = spy.new(function() return #entries end)
        compat.GetQuestLogTitle = spy.new(compat.GetQuestLogTitle)
        compat.GetQuestLogIndexByID = spy.new(compat.GetQuestLogIndexByID)
        QuestieDB.IsComplete = spy.new(function() return completion end)
        entries = {} -- Only an explicit refresh or lifecycle removal can change the snapshot.

        assert.are.equal(displayQuest, TrackerData.GetQuest(91741))
        assert.is_nil(TrackerData.GetQuest(123))
        assert.are.equal(snapshot, TrackerData.GetQuests())
        assert.are.equal(snapshot, TrackerData.GetQuests())
        assert.spy(compat.GetNumQuestLogEntries).was.not_called()
        assert.spy(compat.GetQuestLogTitle).was.not_called()
        assert.spy(compat.GetQuestLogIndexByID).was.not_called()
        assert.spy(QuestieLib.GetLoadedQuestObjectives).was.not_called()
        assert.spy(QuestieDB.IsComplete).was.not_called()
    end)

    it("only applies new progress and metadata when explicitly refreshed", function()
        cached[91741] = {objectives = {{text = "Wolf: 1/5", type = "monster", numFulfilled = 1, numRequired = 5}}}
        local displayQuest = TrackerData.RefreshQuest(91741)
        entries[2].title = "A new chapter"
        cached[91741].objectives[1].numFulfilled = 3

        assert.are.equal(displayQuest, TrackerData.GetQuest(91741))
        assert.are.equal("Nibbled-On Book", displayQuest.name)
        assert.are.equal(1, displayQuest.Objectives[1].Collected)
        assert.are.equal(displayQuest, TrackerData.RefreshQuest(91741))
        assert.are.equal("A new chapter", displayQuest.name)
        assert.are.equal(3, displayQuest.Objectives[1].Collected)
    end)

    it("refreshes a single quest without refreshing another quest's objectives or completion", function()
        entries[3] = {title = "Another quest", id = 123, level = 2}
        cached[91741] = {objectives = {{text = "Read the book.", type = "log", finished = false}}}
        cached[123] = {objectives = {{text = "Speak to the librarian.", type = "log", finished = false}}}
        TrackerData.Refresh()
        QuestieDB.IsComplete = spy.new(function() return 0 end)
        compat.GetNumQuestLogEntries = spy.new(function() return #entries end)
        local otherObjective = TrackerData.GetQuests()[123].Objectives[1]

        TrackerData.RefreshQuest(91741)

        assert.spy(QuestieDB.IsComplete).was.called(1)
        assert.spy(QuestieDB.IsComplete).was.called_with(91741)
        assert.spy(QuestieLib.GetLoadedQuestObjectives).was.not_called()
        assert.are.equal(otherObjective, TrackerData.GetQuests()[123].Objectives[1])
    end)

    it("includes pending quests in a full snapshot without fetching their objectives", function()
        entries[3] = {title = "Another quest", id = 123, level = 2}

        local snapshot = TrackerData.Refresh()

        assert.is_not_nil(snapshot[91741])
        assert.is_not_nil(snapshot[123])
        assert.spy(QuestieLib.GetLoadedQuestObjectives).was.not_called()
        entries = {}
        assert.are.same({}, TrackerData.Refresh())
    end)

    it("drops stale map references when enrichment disappears but cached progress remains", function()
        local original = {Id = 10, Type = "monster", Description = "Wolf", spawnList = {{name = "Wolf"}}}
        ActiveQuests.Add(91741, {
            Objectives = {original}, ObjectiveData = {{Id = 10, Type = "monster"}}, SpecialObjectives = {{Id = 99}},
        })
        cached[91741] = {objectives = {{text = "Wolf: 2/5", type = "monster", numFulfilled = 2, numRequired = 5}}}
        local displayQuest = TrackerData.RefreshQuest(91741)
        ActiveQuests.Remove(91741)

        TrackerData.RefreshQuest(91741)

        assert.is_nil(displayQuest.enrichment)
        assert.is_nil(displayQuest.Objectives[1].enrichment)
        assert.are.same({}, displayQuest.Objectives[1].spawnList)
        assert.are.same({}, displayQuest.ObjectiveData)
        assert.are.same({}, displayQuest.SpecialObjectives)
        assert.are.equal("|cFFEEEEEEWolf: 2/5", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
    end)

    describe("loading through the real quest cache and event handler", function()
        local QuestEventHandler, QuestLifecycle
        local originalQuestLog, originalHaveData, originalTimer, originalTime, originalForever
        local nativeObjectives, haveData, callbacks, retryTimers, now

        before_each(function()
            originalQuestLog, originalHaveData = _G.C_QuestLog, _G.HaveQuestData
            originalTimer, originalTime, originalForever = _G.C_Timer, _G.GetTime, Questie.IsForever
            nativeObjectives, haveData, callbacks, retryTimers, now = nil, true, {}, {}, 100
            _G.C_QuestLog = {GetQuestObjectives = spy.new(function() return nativeObjectives end)}
            _G.HaveQuestData = function() return haveData end
            _G.GetTime = function() return now end
            _G.C_Timer = {
                After = function(_, callback) callbacks[#callbacks + 1] = callback end,
                NewTicker = function() return {Cancel = function() end} end,
                NewTimer = function(delay, callback)
                    local timer = {delay = delay, callback = callback, Cancel = spy.new(function() end)}
                    retryTimers[#retryTimers + 1] = timer
                    return timer
                end,
            }
            Questie.IsForever = true
            Questie.db.profile.autoAccept = {enabled = false}
            Questie.db.char.complete = {}
            local sounds = QuestieLoader:ImportModule("Sounds")
            sounds.PlayQuestComplete = function() end
            sounds.PlayObjectiveComplete = function() end
            sounds.PlayObjectiveProgress = function() end

            dofile("Modules/Quest/QuestLogCache.lua")
            QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
            QuestieDB.IsComplete = function(id) return QuestLogCache.GetQuest(id).isComplete end
            QuestieDB.GetQuest = function() return nil end
            QuestieLib.RepairMissingItemNames = function() end
            local questModule = QuestieLoader:ImportModule("QuestieQuest")
            questModule.SetObjectivesDirty = function() end
            QuestLifecycle = QuestieLoader:ImportModule("QuestLifecycle")
            QuestLifecycle.AcceptQuest = spy.new(function() end)
            QuestLifecycle.UpdateQuest = function() end
            QuestieLoader:ImportModule("QuestieJourney").AcceptQuest = function() end
            QuestieLoader:ImportModule("QuestieAnnounce").AcceptedQuest = function() end
            QuestieLoader:ImportModule("QuestieNameplate").UpdateNameplate = function() end
            QuestieLoader:ImportModule("QuestiePartyObjectives").ScheduleUpdate = function() end
            QuestieLoader:ImportModule("BreadcrumbQuests").CheckQuestAcceptance = function() end
            QuestieLoader:ImportModule("CompletedQuests").ScheduleUpdate = function() end
            dofile("Public/Enums.lua")
            QuestieLoader:ImportModule("QuestieAPI").PropagateQuestUpdate = function() end
            QuestieLoader:ImportModule("QuestieCombatQueue").Queue = function(_, callback) callback() end
            local tracker = QuestieLoader:ImportModule("QuestieTracker")
            tracker.Update = function() TrackerData.Refresh() end
            tracker.QueueUpdate = function() tracker:Update() end
            tracker.UpdateQuestLines = function(id) TrackerData.RefreshQuest(id) end
            QuestieLoader:ImportModule("JourneyWindow").Refresh = function() end
            dofile("Modules/EventHandler/QuestEventHandler.lua")
            QuestEventHandler = QuestieLoader:ImportModule("QuestEventHandler")
        end)

        after_each(function()
            _G.C_QuestLog, _G.HaveQuestData = originalQuestLog, originalHaveData
            _G.C_Timer, _G.GetTime, Questie.IsForever = originalTimer, originalTime, originalForever
        end)

        it("keeps Falling With Style unfinished at 1/1 until the cached finished flag changes", function()
            entries[2] = {title = "Falling With Style", id = 92474, level = 2}
            Questie.db.profile.trackerColorObjectives = "whiteAndGreen"
            nativeObjectives = {{text = "Use Walk on Air", type = "object", numFulfilled = 1, numRequired = 1, finished = false}}
            QuestLogCache.CheckForChanges(nil)

            local displayQuest = TrackerData.RefreshQuest(92474)
            local objective = displayQuest.Objectives[1]

            assert.is_false(objective.Completed)
            assert.are.equal(0, displayQuest:IsComplete())
            assert.are.equal("|cFFedededUse Walk on Air", TrackerData.GetObjectiveText(objective))
            assert.is_false(QuestLogCache.GetQuest(92474).objectives[1].finished)

            nativeObjectives[1].finished = true
            QuestLogCache.CheckForChanges(nil)
            TrackerData.RefreshQuest(92474)

            assert.are.equal(objective, displayQuest.Objectives[1])
            assert.is_true(objective.Completed)
            assert.are.equal("|cFF28ff28Use Walk on Air", TrackerData.GetObjectiveText(objective))
        end)

        it("recovers an unknown login quest without another Blizzard event", function()
            haveData = false
            local cacheMiss, _, checked = QuestLogCache.CheckForChanges(nil)
            assert.is_true(cacheMiss)
            -- Initialization records every checked quest, even when its first cache fill missed.
            QuestEventHandler.InitQuestLogStates(checked)
            local displayQuest = TrackerData.Refresh()[91741]
            assert.are.equal("Nibbled-On Book", displayQuest.name)
            assert.is_false(displayQuest.objectivesLoaded)

            QuestEventHandler.QuestWatchUpdate(91741)
            now = 130 -- Timer delivery may be late; its callback must refresh the expired marker.
            haveData = true
            nativeObjectives = {{text = " ", type = "log", numFulfilled = 0, numRequired = 1, finished = false}}
            retryTimers[1].callback()
            assert.is_false(displayQuest.objectivesLoaded)
            assert.are.equal(2, #retryTimers)

            now = 160
            nativeObjectives = {{text = "Read the book.", type = "log", numFulfilled = 0, numRequired = 1, finished = false}}
            retryTimers[2].callback()
            assert.are.equal(2, #retryTimers)

            assert.is_true(displayQuest.objectivesLoaded)
            assert.are.equal("|cFFEEEEEERead the book.", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
            assert.is_nil(displayQuest.enrichment)
            assert.is_nil(ActiveQuests.Get(91741))
            _G.C_QuestLog.GetQuestObjectives:clear()
            TrackerData.Refresh()
            TrackerData.RefreshQuest(91741)
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.not_called()
        end)

        it("finishes acceptance after both initial reads miss and the fallback loads the objectives", function()
            QuestEventHandler.QuestAccepted(2, 91741)
            callbacks[1]()
            local displayQuest = TrackerData.GetQuests()[91741]
            assert.is_false(displayQuest.objectivesLoaded)
            assert.spy(QuestLifecycle.AcceptQuest).was.not_called()

            now = 130
            entries[2].complete = 1
            nativeObjectives = {{text = "Return the book.", type = "log", numFulfilled = 1, numRequired = 1, finished = true}}
            retryTimers[1].callback()
            assert.are.equal(1, #retryTimers)

            assert.is_true(displayQuest.objectivesLoaded)
            assert.are.equal(1, displayQuest:IsComplete())
            assert.is_true(displayQuest.Objectives[1].Completed)
            assert.spy(QuestLifecycle.AcceptQuest).was.called(1)
            assert.is_nil(ActiveQuests.Get(91741))
        end)

        it("renders cached progress through unavailable responses and loading-screen regressions", function()
            nativeObjectives = {{text = "Wolf slain: 3/5", type = "monster", numFulfilled = 3, numRequired = 5, finished = false}}
            QuestLogCache.CheckForChanges(nil)
            local displayQuest = TrackerData.Refresh()[91741]
            local cachedQuest = QuestLogCache.GetQuest(91741)
            QuestLogCache.OnLoadingScreenEnabled()
            nativeObjectives = nil
            assert.is_true(QuestLogCache.CheckForChanges(nil))
            TrackerData.Refresh()
            assert.are.equal(3, displayQuest.Objectives[1].Collected)
            assert.are.equal(cachedQuest, QuestLogCache.GetQuest(91741))
            assert.are.equal("|cFFEEEEEEWolf slain: 3/5", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))

            nativeObjectives = {{text = " ", type = "monster", numFulfilled = 0, numRequired = 5, finished = false}}
            assert.is_true(QuestLogCache.CheckForChanges(nil))
            TrackerData.Refresh()
            assert.are.equal(3, displayQuest.Objectives[1].Collected)

            nativeObjectives = {{text = "Wolf slain: 0/5", numFulfilled = 0, numRequired = 5, finished = false}}
            assert.is_true(QuestLogCache.CheckForChanges(nil))
            TrackerData.Refresh()
            assert.are.equal(3, displayQuest.Objectives[1].Collected)

            nativeObjectives = {{text = "Wolf slain: 0/5", type = "monster", numFulfilled = 0, numRequired = 5, finished = false}}
            assert.is_true(QuestLogCache.CheckForChanges(nil))
            TrackerData.Refresh()
            assert.are.equal(3, displayQuest.Objectives[1].Collected)
            assert.are.equal("|cFFEEEEEEWolf slain: 3/5", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))

            nativeObjectives = {{text = "Wolf slain: 4/5", type = "monster", numFulfilled = 4, numRequired = 5, finished = false}}
            assert.is_false(QuestLogCache.CheckForChanges(nil))
            TrackerData.Refresh()
            assert.are.equal(4, displayQuest.Objectives[1].Collected)
            assert.are.equal("|cFFEEEEEEWolf slain: 4/5", TrackerData.GetObjectiveText(displayQuest.Objectives[1]))
        end)

        it("does not load or redisplay a pending quest removed before its retry", function()
            QuestEventHandler.QuestAccepted(2, 91741)
            QuestEventHandler.QuestRemoved(91741)
            entries = {}
            nativeObjectives = {{text = "Return the book.", type = "log", numFulfilled = 1, numRequired = 1, finished = true}}
            _G.C_QuestLog.GetQuestObjectives:clear()

            callbacks[1]()
            now = 130
            retryTimers[1].callback()

            assert.are.equal(1, #retryTimers)
            assert.is_nil(QuestLogCache.questLog_DO_NOT_MODIFY[91741])
            assert.is_nil(TrackerData.GetQuests()[91741])
            assert.spy(QuestLifecycle.AcceptQuest).was.not_called()
            assert.spy(_G.C_QuestLog.GetQuestObjectives).was.not_called()
        end)
    end)

    it("uses the player level for the native scaling-level sentinel", function()
        entries[2].level = -1
        QuestiePlayer.GetPlayerLevel = function() return 42 end

        assert.are.equal(42, TrackerData.RefreshQuest(91741).level)
    end)

    it("formats titles and chat links from the live name and level", function()
        local displayQuest = TrackerData.RefreshQuest(91741)
        Questie.db.profile.trackerShowQuestLevel = true

        assert.are.equal("|cFFFFFF00[2] Nibbled-On Book|r", TrackerData.GetColoredQuestName(displayQuest, true, false))
        assert.are.equal("[[2] Nibbled-On Book (91741)]", TrackerData.GetQuestLink(displayQuest))
    end)

    it("adds the quest ID to a name only when asked to", function()
        local displayQuest = TrackerData.RefreshQuest(91741)

        assert.are.equal("|cFFFFFF00Nibbled-On Book (91741)|r", TrackerData.GetColoredQuestName(displayQuest, false, false, true))
        assert.are.equal("|cFFFFFF00Nibbled-On Book|r", TrackerData.GetColoredQuestName(displayQuest, false, false, false))
    end)

    it("links the live name as a level 0 native quest link on Forever", function()
        local displayQuest = TrackerData.RefreshQuest(91741)
        Questie.IsForever = true

        assert.are.equal("|cffffff00|Hquest:91741:0|h[Nibbled-On Book]|h|r", TrackerData.GetQuestLink(displayQuest))
    end)

    describe("layout revision", function()
        local trackerUtils, originalTagIds, originalGetQuestTimers

        before_each(function()
            trackerUtils = QuestieLoader:ImportModule("TrackerUtils")
            originalTagIds = QuestieDB.questTagIds
            originalGetQuestTimers = compat.GetQuestTimers
            cached[91741] = {objectives = {{text = "9/15 Windstone Cluster", type = "item",
                numFulfilled = 9, numRequired = 15, finished = false}}}
            TrackerData.Refresh()
        end)

        after_each(function()
            QuestieDB.questTagIds = originalTagIds
            compat.GetQuestTimers = originalGetQuestTimers
        end)

        it("stays the same when a refresh finds nothing changed", function()
            local revision = TrackerData.GetLayoutRevision()

            TrackerData.Refresh()
            TrackerData.RefreshQuest(91741)

            assert.are.equal(revision, TrackerData.GetLayoutRevision())
        end)

        -- Text-only updates use RefreshQuest. The next quest-log check must still see the change.
        it("advances when a single-quest refresh changes progress", function()
            local revision = TrackerData.GetLayoutRevision()
            cached[91741].objectives[1] = {text = "10/15 Windstone Cluster", type = "item",
                numFulfilled = 10, numRequired = 15, finished = false}

            TrackerData.RefreshQuest(91741)

            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)

        it("redraws when an item mapping arrives without a progress change", function()
            Questie.db.profile.trackerShowBankCounts = true
            local item = {Type = "item"}
            ActiveQuests.Add(91741, {Objectives = {item}, ObjectiveData = {{Type = "item"}}})
            TrackerData.Refresh()
            local revision = TrackerData.GetLayoutRevision()
            item.Id = 7974
            TrackerData.Refresh()
            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)

        it("advances when a quest tag loads after the quest", function()
            local revision = TrackerData.GetLayoutRevision()
            QuestieDB.questTagIds = {}
            QuestieDB.GetQuestTagInfo = function() return 81, "Dungeon" end

            TrackerData.Refresh()

            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)

        it("advances when completion text loads after the quest", function()
            local revision = TrackerData.GetLayoutRevision()
            trackerUtils.GetCompletionText = function() return "Return to Brother Paxton." end

            TrackerData.Refresh()

            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)

        -- Non-English clients get no looted-item trigger, so the next quest-log check must show the button.
        it("advances when a usable quest item enters the bags", function()
            local revision = TrackerData.GetLayoutRevision()
            trackerUtils.GetQuestItemIds = function() return {2558} end

            TrackerData.Refresh()

            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)

        -- Only a layout creates the timer row. Some timers start after acceptance without changing quest data.
        it("advances when a quest timer starts, but not while it counts down", function()
            local seconds = 300
            compat.GetQuestTimers = function() return seconds end
            local revision = TrackerData.GetLayoutRevision()

            TrackerData.Refresh()
            local started = TrackerData.GetLayoutRevision()
            seconds = 299
            TrackerData.Refresh()

            assert.are_not.equal(revision, started)
            assert.are.equal(started, TrackerData.GetLayoutRevision())
        end)

        it("advances when a quest leaves the log", function()
            local revision = TrackerData.GetLayoutRevision()
            entries[2] = nil

            TrackerData.Refresh()

            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)

        it("advances when a quest is removed", function()
            local revision = TrackerData.GetLayoutRevision()

            TrackerData.RemoveQuest(91741)

            assert.are_not.equal(revision, TrackerData.GetLayoutRevision())
        end)
    end)
end)
