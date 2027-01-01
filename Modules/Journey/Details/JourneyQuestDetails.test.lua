dofile("setupTests.lua")

local match = require("luassert.match")
local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("JourneyQuestDetails", function()
    ---@type JourneyQuestDetails
    local JourneyQuestDetails
    ---@type JourneyIcon
    local JourneyIcon
    local QuestieDB, QuestieCorrections
    local originalQuestie, originalUnitLevel, originalStrtrim
    -- Blizzard's texts, in English
    local GLOBAL_STRINGS = {
        COMBAT_XP_GAIN = "Experience", ITEM_MIN_LEVEL = "Requires Level %d", QUEST_TOOLTIP_ACTIVE = "You are on this quest",
        QUEST_WATCH_QUEST_READY = "Ready for turn-in", REWARDS = "Rewards",
    }
    local originalStrings, originalLibQuestieDB = {}, nil
    local questFields, hidden, opened, itemsWaitedFor, unmet, originalCSpell, originalBreakUp
    local diagram
    local questFrames, flashedQuests, nearestSpawnZone, nearestStarterZone
    ---@type table<QuestId, {category: JourneyQuestCategory, reason: string?, stateName: string?}> What the quests are
    local categories

    before_each(function()
        originalQuestie, originalUnitLevel, originalStrtrim = _G.Questie, _G.UnitLevel, _G.strtrim
        originalLibQuestieDB = _G.LibQuestieDB
        for name, text in pairs(GLOBAL_STRINGS) do
            originalStrings[name] = _G[name]
            _G[name] = text
        end
        _G.strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
        _G.UnitLevel = function() return 5 end
        hidden, opened = {}, {}
        _G.Questie = {
            db = {char = {complete = {}, hidden = hidden, journey = {}}, profile = WithIdSettings({})},
            icons = {checkmark = "checkmark", cross = "cross"},
            Colorize = function(_, text) return text end,
        }

        dofile("Modules/Libs/QuestieLoader.lua")
        LoadQuestieDBMock()
        dofile("Localization/l10n.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
        QuestieCorrections.hiddenQuests = {}
        QuestieDB.raceKeys = {ALL_ALLIANCE = 77, ALL_HORDE = 178}
        QuestieDB.QuestPointers = {}
        for id = 1, 100 do QuestieDB.QuestPointers[id] = true end
        for _, id in ipairs({92517, 94568, 93036}) do QuestieDB.QuestPointers[id] = true end
        questFields = {[93036] = {requiredLevel = 5, questLevel = 8}}
        QuestieDB.QueryQuestSingle = function(id, field) return questFields[id] and questFields[id][field] end
        -- The player's next quest is the one nextQuestInChain names
        QuestieDB.GetNextQuestInChain = function(id) return QuestieDB.QueryQuestSingle(id, "nextQuestInChain") end
        QuestieDB.IsRepeatable = function() return false end
        QuestieDB.IsDailyQuest = function() return false end
        QuestieDB.IsWeeklyQuest = function() return false end
        QuestieDB.IsMonthlyQuest = function() return false end
        QuestieDB.IsDungeonQuest = function() return false end
        QuestieDB.IsRaidQuest = function() return false end
        QuestieDB.IsPvPQuest = function() return false end
        QuestieDB.IsComplete = function() return 0 end
        QuestieLoader:ImportModule("QuestXP").GetQuestLogRewardXP = function() return 0 end
        -- Every requirement of the quest's fields, like QuestieDB has them. Those are met unless a test says otherwise.
        unmet = {}
        QuestieLoader:ImportModule("QuestiePlayer").HasRequiredClass = function() return not unmet.requiredClasses end
        QuestieDB.IsDoableVerbose = function(id, _, _, withRequirements)
            if not withRequirements then
                return "Unavailable: Level too low", true, 0
            end
            local requirements = {}
            for _, field in ipairs({"requiredRaces", "requiredClasses", "requiredSkill", "requiredRanks", "requiredSpecialization",
                "requiredMaxLevel", "requiredLevel", "requiredMinRep", "requiredMaxRep", "preQuestSingle", "preQuestGroup",
                "parentQuest", "requiredSpell", "availableStartingWith"}) do
                local value = QuestieDB.QueryQuestSingle(id, field)
                if value and value ~= 0 then
                    table.insert(requirements, {field = field, value = value, isMet = not unmet[field]})
                end
            end
            return "Unavailable: Level too low", true, 0, requirements
        end
        local npcs = {
            [197] = {id = 197, name = "Marshal McBride", spawns = {[12] = {{48.92, 41.6}}}, questStarts = {93036, 7}, questEnds = {9}},
            [240] = {id = 240, name = "Marshal Dughan", spawns = {[12] = {{42.1, 65.9}}}, questStarts = {10}, questEnds = {93036, 8}},
        }
        QuestieDB.GetNPC = function(_, id) return npcs[id] end
        QuestieDB.GetObject = function(_, id)
            return id == 55 and {id = 55, name = "Half-eaten body", spawns = {[12] = {{72.6, 60.3}}}, questEnds = {11}} or nil
        end
        QuestieDB.GetItem = function(_, id) return id == 725 and {Id = 725, name = "Gnoll Paw"} or nil end
        QuestieLoader:ImportModule("QuestieReputation").GetReputationReward = function() end
        QuestieLoader:ImportModule("QuestieCompat").GetItemIcon = function(id) return "icon of " .. id end

        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetEffectiveQuestLevel = function() return 9 end
        QuestieLib.GetRaceString = function(_, races) return ({[77] = "Alliance", [178] = "Horde", [1] = "Human"})[races] or "" end
        QuestieLib.GetClassString = function(_, classes) return classes and "Mage" or "" end
        QuestieLib.GetColoredQuestName = function(_, id) return "Quest " .. id end
        QuestieLoader:ImportModule("QuestieJourneyUtils").CreateObjectiveText = function(description) return description[1] .. "\n" end
        QuestieLoader:ImportModule("ZoneDB").GetZoneName = function() return "Elwynn Forest" end
        local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        ZoneDB.GetDungeonLocation = function() end
        ZoneDB.GetUiMapIdByAreaId = function() return 1429 end
        local Expansions = QuestieLoader:ImportModule("Expansions")
        Expansions.Era, Expansions.Tbc, Expansions.Current = 1, 2, 1
        originalCSpell = _G.C_Spell
        _G.C_Spell = {GetSpellName = function(id) return id == 3365 and "Opening" or nil end}
        local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
        QuestieReputation.GetFactionName = function(id) return ({[72] = "Stormwind", [87] = "Bloodsail Buccaneers"})[id] end
        -- The standings are tested with JourneyFactions. Of these, the Tillers are a friendship.
        local JourneyFactions = QuestieLoader:ImportModule("JourneyFactions")
        JourneyFactions.GetStandingAt = function(reputation)
            local name, start = "Unfriendly", -3000
            if reputation >= 3000 then
                name, start = "Friendly", 3000
            elseif reputation >= 0 then
                name, start = "Neutral", 0
            end
            return {name = name, value = reputation - start}
        end
        JourneyFactions.IsFriendship = function(id) return id == 1272 end
        originalBreakUp = _G.BreakUpLargeNumbers
        _G.BreakUpLargeNumbers = function(number)
            return ({[1500] = "1,500", [4500] = "4,500"})[number] or tostring(number)
        end
        local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
        QuestieProfessions.GetProfessionName = function(_, id) return ({[164] = "Blacksmithing", [186] = "Mining"})[id] end
        QuestieProfessions.GetSpecializationName = function(_, id) return id == 9787 and "Weaponsmithing" or nil end
        QuestieProfessions.GetRankName = function(_, rank) return ({"Apprentice", "Journeyman"})[rank] end
        local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
        QuestieQuest.HideQuest = function(_, id) hidden[id] = true end
        QuestieQuest.UnhideQuest = function(_, id) hidden[id] = nil end
        QuestieLoader:ImportModule("JourneyWindow").MAP_ICON = 137195
        QuestieLoader:ImportModule("JourneyWindow").OpenLink = function(kind, id) table.insert(opened, {kind, id}) end

        dofile("Modules/Journey/Window/JourneyIcon.lua")
        dofile("Modules/Journey/Details/JourneyDetails.lua")
        dofile("Modules/Journey/Details/JourneyLinks.lua")
        questFrames, flashedQuests, nearestSpawnZone, nearestStarterZone = {}, {}, nil, nil
        QuestieLoader:ImportModule("QuestieMap").GetFramesForQuest = function(_, id) return questFrames[id] or {} end
        QuestieLoader:ImportModule("MapIconFlash").FlashManual = function() end
        QuestieLoader:ImportModule("MapIconFlash").IsFlashable = function(frame) return (not frame.miniMapIcon) and (not frame.hidden) end
        QuestieLoader:ImportModule("MapIconFlash").FlashQuest = function(id) table.insert(flashedQuests, id) end
        local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
        DistanceUtils.GetNearestSpawnForQuest = function() return {1, 1}, nearestSpawnZone end
        DistanceUtils.GetNearestFinisherOrStarter = function() return {1, 1}, nearestStarterZone end
        dofile("Modules/Journey/Details/ManualNotes.lua")
        dofile("Modules/Journey/Data/QuestieSearch.lua")
        dofile("Modules/Journey/Data/JourneyPrerequisites.lua")
        dofile("Modules/Journey/Details/JourneyRawData.lua")
        -- The colors of names are tested with JourneyNameColors
        local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
        JourneyNameColors.Npc = function(_, name) return name end
        JourneyNameColors.Object = function(name) return name end
        -- What waits for each item, which the page is shown again with once it is loaded (see JourneyNameColors)
        itemsWaitedFor = {}
        JourneyNameColors.Item = function(id, name, onLoaded)
            itemsWaitedFor[id] = onLoaded
            return name
        end
        -- What the quests are, and their icons, are tested with JourneyQuestCategories
        categories = {}
        local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
        JourneyQuestCategories.Get = function(id)
            local quest = categories[id] or {category = "later", reason = "Level 5", stateName = "LEVEL_TOO_LOW"}
            return quest.category, quest.reason, quest.stateName
        end
        JourneyQuestCategories.GetIcon = function(_, category) return category and "icon of " .. category or nil end
        -- Which of the quests the chain goes through is tested with JourneyQuestCategories
        JourneyQuestCategories.ChoosePrerequisite = function(questIds) return questIds[1] end
        JourneyQuestCategories.GetKindIcon = function() return "available" end
        JourneyQuestCategories.GetStartIcon = function() return "available" end
        JourneyQuestCategories.GetCompleteIcon = function() return "complete" end
        JourneyQuestCategories.GetProgress = function() return "1/2" end
        JourneyQuestCategories.GetShortDate = function() return "Nov 27" end
        JourneyQuestCategories.GetStatus = function(id) return "status of " .. id end
        dofile("Modules/Journey/Details/JourneyEntityDetails.lua")
        diagram = QuestieLoader:ImportModule("JourneyChainDiagram")
        diagram.HasRelatedQuest = function() return false end
        diagram.CanShow = function() return true end
        diagram.Show = spy.new(function() end)
        dofile("Modules/Journey/Details/JourneyQuestDetails.lua")
        JourneyQuestDetails = QuestieLoader:ImportModule("JourneyQuestDetails")
        JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
    end)

    after_each(function()
        _G.Questie, _G.UnitLevel, _G.strtrim, _G.C_Spell = originalQuestie, originalUnitLevel, originalStrtrim, originalCSpell
        _G.BreakUpLargeNumbers = originalBreakUp
        _G.LibQuestieDB = originalLibQuestieDB
        for name in pairs(GLOBAL_STRINGS) do
            _G[name] = originalStrings[name]
        end
    end)

    ---@param fields table?
    ---@return JourneyDetails.Row[]
    local function GetRows(fields)
        local quest = {Id = 93036, name = "Infiltrating the Cult", Description = {"Speak with Sania."}}
        for key, value in pairs(fields or {}) do
            quest[key] = value
        end
        return JourneyQuestDetails.GetRows(quest)
    end

    ---@param rows JourneyDetails.Row[]
    ---@param text string The exact text
    ---@return JourneyDetails.Row?
    local function Find(rows, text)
        for _, row in ipairs(rows) do
            if row.text == text then
                return row
            end
        end
    end

    ---@param rows JourneyDetails.Row[]
    ---@param caption string Without what follows it, like the count of a chain
    ---@return string[]? texts Of the rows under the caption, an entity's as "title, text". Nil without the caption.
    local function Section(rows, caption)
        local texts
        for _, row in ipairs(rows) do
            if row.type == "caption" or row.type == "footer" then
                if texts then
                    return texts
                end
                texts = row.type == "caption" and (row.text:match("^(.-)   ") or row.text) == caption and {} or nil
            elseif texts then
                table.insert(texts, row.title and (row.title .. ", " .. row.text) or row.text)
            end
        end
        return texts
    end

    ---@param rows JourneyDetails.Row[]
    ---@return string status Without its icon
    local function Status(rows)
        for _, row in ipairs(rows) do
            if row.type == "status" then
                return (row.text:gsub("|T.-|t ", ""))
            end
        end
    end

    ---@param rows JourneyDetails.Row[]
    ---@return table<string, JourneyDetails.Row> rows Of the entities, by title
    local function Entities(rows)
        local entities = {}
        for _, row in ipairs(rows) do
            if row.type == "entity" then
                entities[row.title] = row
            end
        end
        return entities
    end

    it("should show the name, and the objective under the status", function()
        local rows = GetRows()

        assert.are_same({"page", "Quest 93036"}, {rows[1].type, rows[1].text})
        assert.are.equal("text", Find(rows, "Speak with Sania.").type)
    end)

    it("should say at the top what the player can do with it", function()
        categories[93036] = {category = "available"}

        assert.are.equal("status of 93036", Status(GetRows()))
    end)

    -- The requirements say why
    it("should not say at the top that it is unavailable", function()
        for _, category in ipairs({"later", "unobtainable"}) do
            categories[93036] = {category = category}

            assert.are.equal("", Status(GetRows()), category)
        end
    end)

    describe("a quest that can't be done yet", function()
        before_each(function()
            questFields[93036].preQuestSingle = {92517}
            questFields[92517] = {preQuestSingle = {94568}}
        end)

        -- The start of its chain isn't the quest it needs, and it can need several. Its sections name those.
        it("should not name a quest of its chain above the objective", function()
            Questie.db.char.complete[94568] = true
            local rows = GetRows()

            local objective
            for index, row in ipairs(rows) do
                if row.text == "Speak with Sania." then objective = index end
            end
            assert.is_not_nil(objective)
            for index = 1, objective do
                assert.are_not.equal("step", rows[index].type)
            end
        end)
    end)

    it("should show facts about the quest, without what it requires", function()
        questFields[93036].requiredRaces = 77
        questFields[93036].requiredClasses = 128

        local facts = Section(GetRows(), "Quest Information")

        assert.is_truthy(tContains(facts, "Level: 9"))
        assert.is_truthy(tContains(facts, "Quest ID: 93036"))
        for _, fact in ipairs(facts) do
            assert.is_nil(fact:find("Required", 1, true), fact)
        end
    end)

    describe("a repeatable quest", function()
        ---@param isDaily boolean?
        ---@param isWeekly boolean?
        ---@param isMonthly boolean?
        local function Repeatable(isDaily, isWeekly, isMonthly)
            QuestieDB.IsRepeatable = function() return true end
            QuestieDB.IsDailyQuest = function() return isDaily == true end
            QuestieDB.IsWeeklyQuest = function() return isWeekly == true end
            QuestieDB.IsMonthlyQuest = function() return isMonthly == true end
        end

        it("should say so in the facts about the quest", function()
            Repeatable()

            assert.is_truthy(tContains(Section(GetRows(), "Quest Information"), "Repeatable"))
        end)

        it("should say how often it can be done, when it is daily, weekly or monthly", function()
            Repeatable(true)
            assert.is_truthy(tContains(Section(GetRows(), "Quest Information"), "Repeatable: Daily"))

            Repeatable(false, true)
            assert.is_truthy(tContains(Section(GetRows(), "Quest Information"), "Repeatable: Weekly"))

            Repeatable(false, false, true)
            assert.is_truthy(tContains(Section(GetRows(), "Quest Information"), "Repeatable: Monthly"))
        end)

        it("should come after the level and before the ID of the quest", function()
            Repeatable(true)

            local facts = Section(GetRows(), "Quest Information")

            assert.are.equal("Repeatable: Daily", facts[#facts - 1])
            assert.are.equal("Quest ID: 93036", facts[#facts])
        end)

        it("should not be said of a quest that can only be done once", function()
            for _, fact in ipairs(Section(GetRows(), "Quest Information")) do
                assert.is_nil(fact:find("Repeatable", 1, true), fact)
            end
        end)
    end)

    describe("the requirements", function()
        ---@param text string
        ---@return string? icon Behind the requirement
        local function Icon(text)
            local row = Find(GetRows(), text)
            return row and (row.leadingIcon or row.trailingIcon)
        end

        it("should be the quests, the levels, the professions, the reputations, the race and the class, in that order", function()
            questFields[93036].preQuestGroup = {92517}
            questFields[93036].preQuestSingle = {94568}
            questFields[93036].requiredMaxLevel = 20
            questFields[93036].requiredSkill = {164, 210}
            questFields[93036].requiredMinRep = {72, 3000}
            questFields[93036].requiredMaxRep = {87, -3000}
            questFields[93036].requiredRaces = 77
            questFields[93036].requiredClasses = 128
            unmet.requiredRaces = true

            assert.are_same({
                "Quest 92517", "Quest 94568", "Level: 5", "Maximum Level: 20", "Profession: Blacksmithing (210)",
                "Stormwind: Friendly", "Bloodsail Buccaneers: below Unfriendly", "Faction: Alliance", "Class: Mage",
            }, Section(GetRows(), "Requirements"))
        end)

        -- What QuestieDB.IsDoableVerbose says, which decides whether the quest can be done too
        it("should mark what the player has with a checkmark, and what is missing with a cross", function()
            questFields[93036].requiredMaxLevel = 20
            questFields[93036].requiredSkill = {164, 210}
            questFields[93036].requiredMinRep = {72, 3000}
            questFields[93036].requiredMaxRep = {87, -3000}
            questFields[93036].requiredRaces = 77
            questFields[93036].requiredClasses = 128
            local texts = {"Level: 5", "Maximum Level: 20", "Profession: Blacksmithing (210)", "Stormwind: Friendly",
                "Bloodsail Buccaneers: below Unfriendly", "Class: Mage"}
            for _, text in ipairs(texts) do
                assert.are.equal("checkmark", Icon(text), text)
            end
            assert.is_nil(Find(GetRows(), "Faction: Alliance"))

            for _, field in ipairs({"requiredLevel", "requiredMaxLevel", "requiredSkill", "requiredMinRep", "requiredMaxRep",
                "requiredRaces", "requiredClasses"}) do
                unmet[field] = true
            end
            table.insert(texts, "Faction: Alliance")
            for _, text in ipairs(texts) do
                assert.are.equal("cross", Icon(text), text)
            end
        end)

        -- Quests too, so they come right after the quests that are to be finished
        it("should name the quest that is to be in the quest log, and the one to be there or finished, after the quests", function()
            questFields[93036].preQuestGroup = {92517}
            questFields[93036].parentQuest = 10
            questFields[93036].availableStartingWith = 11
            local rows = GetRows()

            assert.are_same({"Quest 92517", "Quest 10", "Quest 11", "Level: 5"}, Section(rows, "Requirements"))
            assert.are.equal("in your quest log", Find(rows, "Quest 10").tag)
            assert.are.equal("in your quest log or finished", Find(rows, "Quest 11").tag)
            Find(rows, "Quest 10").onClick()
            assert.are_same({{"quest", 10}}, opened)
        end)

        -- What the quest is in the Journey doesn't tell whether the requirement is met: a parent that is completed isn't in the log
        it("should mark the quest that is to be in the quest log with whether it is, not with what the player did with it", function()
            questFields[93036].parentQuest = 10
            questFields[93036].availableStartingWith = 11
            categories[10] = {category = "completed"}
            categories[11] = {category = "available"}
            unmet.parentQuest, unmet.availableStartingWith = true, true
            assert.are.equal("cross", Icon("Quest 10"))
            assert.are.equal("cross", Icon("Quest 11"))

            unmet.parentQuest, unmet.availableStartingWith = nil, nil
            assert.are.equal("checkmark", Icon("Quest 10"))
            assert.are.equal("checkmark", Icon("Quest 11"))
        end)

        it("should mark the required quests by whether they are finished", function()
            questFields[93036].preQuestGroup = {92517}
            questFields[93036].preQuestSingle = {94568}
            categories[92517] = {category = "available"}
            categories[94568] = {category = "available"}
            Questie.db.char.complete[94568] = true

            assert.are.equal("cross", Icon("Quest 92517"))
            assert.are.equal("checkmark", Icon("Quest 94568"))
        end)

        -- A step is one line high, which cuts off a long text like several professions
        it("should be rows of text that wrap, with the mark in front of it, except for the quests", function()
            questFields[93036].preQuestGroup = {92517}
            questFields[93036].requiredRanks = {{164, 2}, {186, -1}}
            local rows = GetRows()

            assert.are.equal("step", Find(rows, "Quest 92517").type)
            for _, text in ipairs({"Level: 5", "Profession: Blacksmithing (Journeyman), Not Mining (Apprentice)"}) do
                assert.are.equal("text", Find(rows, text).type, text)
                assert.is_not_nil(Find(rows, text).leadingIcon, text)
            end
        end)

        it("should name the spell that is to be learned, after the reputations", function()
            questFields[93036].requiredSpell = 3365
            questFields[93036].requiredMinRep = {72, 3000}

            assert.are_same({"Level: 5", "Stormwind: Friendly", "Spell: Opening"}, Section(GetRows(), "Requirements"))
            assert.are.equal("checkmark", Icon("Spell: Opening"))
            unmet.requiredSpell = true
            assert.are.equal("cross", Icon("Spell: Opening"))
        end)

        it("should name the spell that isn't to be learned yet", function()
            questFields[93036].requiredSpell = -3365

            assert.are.equal("checkmark", Icon("Spell: Not Opening"))
            unmet.requiredSpell = true
            assert.are.equal("cross", Icon("Spell: Not Opening"))
        end)

        -- Like the reputation bar shows it, not rounded to the standing
        it("should name the reputation as the standing and how far into it", function()
            questFields[93036].requiredMinRep = {72, 4500}
            questFields[93036].requiredMaxRep = {87, 500}

            local requirements = Section(GetRows(), "Requirements")

            assert.is_truthy(tContains(requirements, "Stormwind: Friendly + 1,500"))
            assert.is_truthy(tContains(requirements, "Bloodsail Buccaneers: below Neutral + 500"))
        end)

        -- Its ranks aren't Hated to Exalted
        it("should name the reputation of a friendship as it is", function()
            questFields[93036].requiredMinRep = {1272, 4500}

            assert.is_not_nil(Find(GetRows(), "1272: 4,500"))
        end)

        it("should name a faction the player doesn't know by its ID", function()
            questFields[93036].requiredMinRep = {404, 3000}

            assert.is_not_nil(Find(GetRows(), "404: Friendly"))
        end)

        it("should say which quests only one of is needed, when there are several", function()
            questFields[93036].preQuestGroup = {10}
            questFields[93036].preQuestSingle = {92517, 94568}

            assert.are_same({"Quest 10", "One of these quests", "Quest 92517", "Quest 94568", "Level: 5"},
                Section(GetRows(), "Requirements"))
        end)

        it("should not list a level every player has", function()
            questFields[93036].requiredLevel = 1

            assert.is_nil(Section(GetRows(), "Requirements"))
        end)

        it("should not list the race or class when the quest is for every one", function()
            questFields[93036].requiredLevel = 1
            questFields[93036].requiredRaces = 0

            assert.is_nil(Section(GetRows(), "Requirements"))
        end)

        it("should list a race the player is of, but not a faction", function()
            questFields[93036].requiredRaces = 1
            assert.are.equal("checkmark", Icon("Race: Human"))

            questFields[93036].requiredRaces = 178
            assert.is_nil(Find(GetRows(), "Faction: Horde"))
        end)

        it("should tell a faction from a single race", function()
            unmet.requiredRaces = true
            questFields[93036].requiredRaces = 1
            assert.is_not_nil(Find(GetRows(), "Race: Human"))

            questFields[93036].requiredRaces = 178
            assert.is_not_nil(Find(GetRows(), "Faction: Horde"))
        end)

        it("should miss the professions when any of what they need is missing", function()
            questFields[93036].requiredSkill = {164, 210}
            questFields[93036].requiredSpecialization = 9787
            assert.are.equal("checkmark", Icon("Profession: Weaponsmithing (210)"))

            unmet.requiredSpecialization = true

            assert.are.equal("cross", Icon("Profession: Weaponsmithing (210)"))
        end)
    end)

    describe("the required professions", function()
        it("should be shown with the skill that is needed", function()
            questFields[93036].requiredSkill = {164, 210}

            assert.is_not_nil(Find(GetRows(), "Profession: Blacksmithing (210)"))
        end)

        it("should be shown without a skill of 0", function()
            questFields[93036].requiredSkill = {164, 0}

            assert.is_not_nil(Find(GetRows(), "Profession: Blacksmithing"))
        end)

        it("should be the specialization when there is one", function()
            questFields[93036].requiredSkill = {164, 210}
            questFields[93036].requiredSpecialization = 9787

            assert.is_not_nil(Find(GetRows(), "Profession: Weaponsmithing (210)"))
        end)

        it("should be listed when there are several, also those that aren't allowed", function()
            questFields[93036].requiredRanks = {{164, 2}, {186, -1}}

            assert.is_not_nil(Find(GetRows(), "Profession: Blacksmithing (Journeyman), Not Mining (Apprentice)"))
        end)
    end)

    describe("the difficulty", function()
        ---@return string
        local function Difficulty(questLevel, requiredLevel)
            questFields[93036].questLevel, questFields[93036].requiredLevel = questLevel, requiredLevel
            for _, row in ipairs(GetRows()) do
                if row.text and row.text:find("Difficulty Range", 1, true) then
                    return (row.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
                end
            end
        end

        -- Worked out by hand: red from the required level on, orange 4 below the level of the quest, yellow 2 below, green
        -- 3 above, and gray 11 above at level 55 and 6 above at level 12. Never below the required level.
        it("should be the levels at which the color of the quest changes", function()
            assert.are.equal("Difficulty Range: [45] [51] [53] [58] [66] ", Difficulty(55, 45))
            assert.are.equal("Difficulty Range: [10] [15] [18] ", Difficulty(12, 10))
        end)

        it("should be the range of levels for a quest that has the level of the player", function()
            assert.are.equal("Difficulty Range: [1-5] ", Difficulty(-1, 1))
            assert.are.equal("Difficulty Range: [10] ", Difficulty(-1, 10))
        end)

        it("should be different on later expansions, where quests get gray earlier", function()
            QuestieLoader:ImportModule("Expansions").Current = 2

            assert.are.equal("Difficulty Range: [45] [51] [53] [58] [64] ", Difficulty(55, 45))
        end)
    end)

    it("should show the experience and the reputation it rewards", function()
        QuestieLoader:ImportModule("QuestXP").GetQuestLogRewardXP = function(_, id) return id == 93036 and 1250 or 0 end
        _G.BreakUpLargeNumbers = function(number) return number == 1250 and "1,250" or tostring(number) end
        local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
        QuestieReputation.GetReputationReward = function(id) return id == 93036 and {{72, 50}} or nil end
        QuestieReputation.GetReputationRewardString = function(rewards) return "+" .. rewards[1][2] .. " Stormwind" end

        local rewards = Section(GetRows(), "Rewards")
        _G.BreakUpLargeNumbers = nil

        assert.are_same({"Experience: 1,250", "Reputation Reward: +50 Stormwind"}, rewards)
    end)

    it("should label the experience with Blizzard's text as it is, and translate the labels of Questie", function()
        _G.COMBAT_XP_GAIN = "Erfahrung" -- Blizzard's, translated already
        QuestieLoader:ImportModule("QuestXP").GetQuestLogRewardXP = function() return 1250 end
        local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
        QuestieReputation.GetReputationReward = function() return {{72, 50}} end
        QuestieReputation.GetReputationRewardString = function() return "+50 Sturmwind" end
        local l10n = QuestieLoader:ImportModule("l10n")
        l10n.translations["Reputation Reward"] = {["deDE"] = "Rufbelohnung"}
        l10n.translations["Quest ID"] = {["deDE"] = "Quest-ID"}
        l10n:SetUILocale("deDE")
        -- Where l10n reports a text it has no translation for. This test loads only the translations above.
        local debugMessages = {}
        Questie.db.profile.debugEnabled = true
        Questie.Debug = function(_, message) table.insert(debugMessages, message) end
        QuestieDB.questKeys = {} -- Debugging also shows the raw data
        local originalDebugstack = _G.debugstack
        _G.debugstack = function() return "" end
        _G.BreakUpLargeNumbers = tostring

        local rows = GetRows()
        _G.debugstack, _G.BreakUpLargeNumbers = originalDebugstack, nil

        assert.are_same({"Erfahrung: 1250", "Rufbelohnung: +50 Sturmwind"}, Section(rows, "Rewards"))
        assert.is_not_nil(Find(rows, "Quest-ID: 93036"))
        for _, message in ipairs(debugMessages) do
            assert.is_nil(message:find("Erfahrung", 1, true), message)
        end
    end)

    describe("a hidden quest", function()
        it("should say so when Questie hides it, also when that is only on the map", function()
            assert.is_nil(Find(GetRows(), "Hidden by Questie "))

            for _, reason in ipairs({true, "HIDE_ON_MAP"}) do
                QuestieCorrections.hiddenQuests[93036] = reason
                assert.are.equal(JourneyIcon.HIDDEN, Find(GetRows(), "Hidden by Questie ").trailingIcon)
            end
        end)

        it("should say that the user hid it, rather than Questie", function()
            QuestieCorrections.hiddenQuests[93036] = true
            hidden[93036] = true

            local rows = GetRows()

            assert.is_nil(Find(rows, "Hidden by Questie "))
            assert.are.equal(JourneyIcon.HIDDEN, Find(rows, "You hid it from the map ").trailingIcon)
        end)

        -- Questie doesn't hide it while it is in the quest log, and it may stop doing so
        it("should be able to be hidden by the user and shown again, also when Questie hides it", function()
            for _, isHiddenByQuestie in ipairs({false, true}) do
                QuestieCorrections.hiddenQuests[93036] = isHiddenByQuestie or nil
                local button = GetRows()[#GetRows()].buttons[1]
                assert.are.equal("Hide from map", button.text)

                button.onClick()
                assert.is_true(hidden[93036])
                button = GetRows()[#GetRows()].buttons[1]
                assert.are.equal("Show on map again", button.text)

                button.onClick()
                assert.is_nil(hidden[93036])
            end
        end)
    end)

    describe("related quests", function()
        it("opens and refocuses diagrams with the selected quest's previous and following steps", function()
            questFields[93036].preQuestSingle = {92517}
            questFields[94568] = {preQuestSingle = {93036}}
            QuestieDB.GetNextQuestInChain = function(id) return id == 93036 and 94568 or nil end
            QuestieDB.QuestPointers[94568] = true

            JourneyQuestDetails.OpenChainDiagram(93036)

            local selectQuest = diagram.Show.calls[1].vals[5]
            assert.spy(diagram.Show).was.called_with(93036, {92517}, {94568}, match.is_function(), selectQuest, nil)

            local anchor = {x = 80, y = 200}
            selectQuest(94568, anchor)

            assert.spy(diagram.Show).was.called_with(94568, {92517, 93036}, {}, match.is_function(), selectQuest, anchor)
            assert.are_same({}, opened)
        end)

        it("defers status lookups and omits the link prompt on every diagram tooltip", function()
            local status = spy.on(QuestieLoader:ImportModule("JourneyQuestCategories"), "Get")
            local tooltip = spy.new(function() end)
            QuestieLoader:ImportModule("JourneyLinks").FillTooltip = tooltip
            JourneyQuestDetails.OpenChainDiagram(93036, {}, {})
            local makeStep = diagram.Show.calls[1].vals[4]
            local current, other = makeStep(93036), makeStep(92517)
            assert.spy(status).was.not_called()
            current.showTooltip()
            other.showTooltip()
            assert.spy(tooltip).was.called_with("quest", 93036, nil, false)
            assert.spy(tooltip).was.called_with("quest", 92517, nil, false)
        end)

        it("skips a direct request for a quest unavailable to the diagram", function()
            diagram.CanShow = function() return false end
            JourneyQuestDetails.OpenChainDiagram(404404)
            assert.spy(diagram.Show).was.not_called()
        end)

        it("keeps the chain text without an action when the diagram cannot open", function()
            questFields[93036].preQuestSingle = {92517}
            diagram.CanShow = function() return false end
            local rows = GetRows()
            assert.are_same({"Quest 92517", "Quest 93036"}, Section(rows, "Chain"))
            for _, row in ipairs(rows) do
                assert.is_nil(row.onShowChain)
                if row.isCurrent then assert.is_nil(row.showTooltip) end
            end
        end)

        it("opens the diagram when the index supplies the only relationship", function()
            diagram.HasRelatedQuest = function(id) return id == 93036 end
            local rows = GetRows()
            assert.are_same({"Quest 93036"}, Section(rows, "Chain"))
            for _, row in ipairs(rows) do
                if row.onShowChain then row.onShowChain() end
            end
            assert.spy(diagram.Show).was.called_with(93036, {}, {}, match.is_function(), match.is_function(), nil)
        end)

        it("opens the clicked quest in Journey while leaving the diagram open", function()
            local canOpen = false
            local journey = QuestieLoader:ImportModule("QuestieJourney")
            journey.OpenTab = spy.new(function() return canOpen end)
            local journeyWindow = QuestieLoader:ImportModule("JourneyWindow")
            journeyWindow.IsShown = function() return false end
            diagram.Hide = spy.new(function() end)
            JourneyQuestDetails.OpenChainDiagram(93036, {}, {})
            local makeStep = diagram.Show.calls[1].vals[4]
            local current, other = makeStep(93036), makeStep(92517)

            current.onClick()
            assert.spy(journey.OpenTab).was.called_with("quests")
            assert.spy(diagram.Hide).was.not_called()
            assert.are.same({}, opened)

            canOpen = true
            current.onClick()
            journeyWindow.IsShown = function() return true end
            other.onClick()
            assert.spy(journey.OpenTab).was.called(2)
            assert.spy(diagram.Hide).was.not_called()
            assert.spy(diagram.Show).was.called(1)
            assert.are.same({{"quest", 93036}, {"quest", 92517}}, opened)
        end)

        it("should open the diagram for a quest with only an incoming breadcrumb", function()
            questFields[93036].breadcrumbs = {92517}
            diagram.Show = spy.new(function(id, previous, following, makeStep)
                assert.are.equal(93036, id)
                assert.are.same({}, previous)
                assert.are.same({}, following)
                assert.are.equal("Quest 92517", makeStep(92517).text)
            end)
            local caption
            for _, row in ipairs(GetRows()) do
                if row.onShowChain then caption = row end
            end
            assert.is_not_nil(caption)
            caption.onShowChain()
            assert.spy(diagram.Show).was.called(1)
        end)

        it("should lead to the quest before it in its chain", function()
            questFields[93036].preQuestSingle = {92517}
            local rows = GetRows()

            assert.are_same({"Quest 92517", "Quest 93036"}, Section(rows, "Chain"))
            Find(rows, "Quest 92517").onClick()
            assert.are_same({{"quest", 92517}}, opened)
        end)

        it("should leave the other faction's quest out of the chain, when only one of them is required", function()
            questFields[92517] = {requiredRaces = QuestieDB.raceKeys.ALL_HORDE}
            questFields[94568] = {requiredRaces = QuestieDB.raceKeys.ALL_ALLIANCE}
            questFields[93036].requiredRaces = QuestieDB.raceKeys.ALL_HORDE
            questFields[93036].preQuestSingle = {92517, 94568}

            assert.are_same({"Quest 92517", "Quest 93036"}, Section(GetRows(), "Chain"))
        end)

        -- The chain went through the first one, and so ended at the quest itself
        it("should leave out a quest of which one is required that isn't in the database", function()
            questFields[93036].preQuestSingle = {404404, 92517}
            local rows = GetRows()

            assert.are_same({"Quest 92517", "Quest 93036"}, Section(rows, "Chain"))
            assert.are_same({"Quest 92517", "Level: 5"}, Section(rows, "Requirements"))
        end)

        -- GetShown shows all when the race masks would leave out every one, which they are wrong for then
        it("should still show the other faction's quest when the only other one isn't in the database", function()
            questFields[94568] = {requiredRaces = QuestieDB.raceKeys.ALL_ALLIANCE}
            unmet.requiredRaces = true
            questFields[93036].requiredRaces = QuestieDB.raceKeys.ALL_HORDE
            questFields[93036].preQuestSingle = {404404, 94568}

            assert.are_same({"Quest 94568", "Level: 5", "Faction: Horde"}, Section(GetRows(), "Requirements"))
        end)

        it("should lead the chain through the quest of which one is required that is chosen", function()
            questFields[93036].preQuestSingle = {92517, 94568}
            QuestieLoader:ImportModule("JourneyQuestCategories").ChoosePrerequisite = function(questIds) return questIds[2] end

            assert.are_same({"Quest 94568", "Quest 93036"}, Section(GetRows(), "Chain"))
        end)

        it("should list every prerequisite the quest's faction can finish, when only one of them is required", function()
            questFields[92517] = {requiredRaces = QuestieDB.raceKeys.ALL_HORDE}
            questFields[94568] = {requiredRaces = QuestieDB.raceKeys.ALL_ALLIANCE}
            questFields[10] = {}
            unmet.requiredRaces = true
            questFields[93036].requiredRaces = QuestieDB.raceKeys.ALL_HORDE
            questFields[93036].preQuestSingle = {92517, 94568, 10}

            -- The chain goes through only one of them
            assert.are_same({"One of these quests", "Quest 92517", "Quest 10", "Level: 5", "Faction: Horde"},
                Section(GetRows(), "Requirements"))
        end)

        it("should lead to the breadcrumbs of the quest, without the other faction's and those not in the database", function()
            questFields[92517] = {requiredRaces = QuestieDB.raceKeys.ALL_HORDE}
            questFields[94568] = {requiredRaces = QuestieDB.raceKeys.ALL_ALLIANCE}
            questFields[93036].requiredRaces = QuestieDB.raceKeys.ALL_HORDE
            questFields[93036].breadcrumbs = {92517, 94568, 404}
            local rows = GetRows()

            assert.are_same({"Quest 92517"}, Section(rows, "Breadcrumb Quests"))
            Find(rows, "Quest 92517").onClick()
            assert.are_same({{"quest", 92517}}, opened)
        end)

        it("should show no breadcrumbs when only the other faction has them, or Questie hides them", function()
            questFields[94568] = {requiredRaces = QuestieDB.raceKeys.ALL_ALLIANCE}
            questFields[93036].requiredRaces = QuestieDB.raceKeys.ALL_HORDE
            questFields[93036].breadcrumbs = {94568, 10}
            QuestieCorrections.hiddenQuests[10] = true

            assert.is_nil(Section(GetRows(), "Breadcrumb Quests"))
        end)

        it("should lead to each grouped prerequisite, of which some have a negative ID", function()
            questFields[93036].preQuestGroup = {-92517, 94568}
            local rows = GetRows()

            assert.are_same({"Quest 92517", "Quest 94568", "Level: 5"}, Section(rows, "Requirements"))
            Find(rows, "Quest 92517").onClick()
            Find(rows, "Quest 94568").onClick()
            assert.are_same({{"quest", 92517}, {"quest", 94568}}, opened)
        end)

        it("should name the exclusive quest the player finished instead of a grouped prerequisite", function()
            questFields[93036].preQuestGroup = {94568}
            questFields[94568] = {exclusiveTo = {92517}}
            Questie.db.char.complete[92517] = true

            assert.are_same({"Quest 92517", "Level: 5"}, Section(GetRows(), "Requirements"))
        end)

        it("should show the whole chain, also a breadcrumb after it", function()
            questFields[93036].nextQuestInChain = 10
            questFields[10] = {nextQuestInChain = 0, breadcrumbForQuestId = 11}
            questFields[11] = {nextQuestInChain = 0}

            assert.are_same({"Quest 93036", "Quest 10", "Quest 11"}, Section(GetRows(), "Chain"))
        end)

        it("should lead the chain through the player's quests, which QuestieDB.GetNextQuestInChain gives", function()
            -- nextQuestInChain names quests 5 and 8, which are for another class. The player's alternatives are 7 and 9.
            questFields[93036].nextQuestInChain = 5
            questFields[5] = {nextQuestInChain = 6}
            questFields[7] = {nextQuestInChain = 8}
            questFields[8] = {nextQuestInChain = 10}
            local playersAlternative = {[5] = 7, [8] = 9}
            QuestieDB.GetNextQuestInChain = function(id)
                local nextId = QuestieDB.QueryQuestSingle(id, "nextQuestInChain")
                return playersAlternative[nextId] or nextId
            end

            assert.are_same({"Quest 93036", "Quest 7", "Quest 9"}, Section(GetRows(), "Chain"))
        end)

        it("should not follow a chain in circles", function()
            questFields[93036].nextQuestInChain = 10
            questFields[10] = {nextQuestInChain = 11}
            questFields[11] = {nextQuestInChain = 10}

            assert.are_same({"Quest 93036", "Quest 10", "Quest 11"}, Section(GetRows(), "Chain"))
        end)

        it("should end the chain at a hidden quest", function()
            questFields[93036].nextQuestInChain = 10
            questFields[10] = {nextQuestInChain = 11}
            QuestieCorrections.hiddenQuests[11] = true

            assert.are_same({"Quest 93036", "Quest 10"}, Section(GetRows(), "Chain"))
        end)

        it("should end the chain before a quest that isn't in the database", function()
            questFields[93036].nextQuestInChain = 10
            questFields[10] = {nextQuestInChain = 404}
            questFields[404] = {nextQuestInChain = 11}

            assert.are_same({"Quest 93036", "Quest 10"}, Section(GetRows(), "Chain"))
        end)

        it("should not show a caption without anything under it", function()
            questFields[93036].requiredLevel = 1
            local rows = GetRows()

            for index, row in ipairs(rows) do
                if row.type == "caption" then
                    assert.is_truthy(rows[index + 1].type ~= "caption" and rows[index + 1].type ~= "footer", row.text)
                end
            end
            assert.is_nil(Section(rows, "Chain"))
            assert.is_nil(Section(rows, "Requirements"))
            assert.is_nil(Section(rows, "Breadcrumb Quests"))
        end)
    end)

    it("should show who starts and ends the quest, where they are, and their other available quests", function()
        categories[7] = {category = "available"}

        local rows = GetRows({Starts = {NPC = {197, 240}}, Finisher = {NPC = {240}}})

        assert.are_same({
            "Marshal McBride, Starts this quest\nElwynn Forest  48.9, 41.6",
            "Also available there",
            "Quest 7",
            "Marshal Dughan, Starts and ends this quest\nElwynn Forest  42.1, 65.9",
        }, Section(rows, "Where"))
    end)

    it("should show the other quests in the log that end at the same place", function()
        categories[93036] = {category = "log"}
        categories[8] = {category = "log"}
        categories[9] = {category = "available"}
        local GetNPC = QuestieDB.GetNPC
        QuestieDB.GetNPC = function(self, id)
            local npc = GetNPC(self, id)
            if id == 240 then npc.questEnds = {93036, 8, 9} end
            return npc
        end

        assert.are_same({
            "Marshal Dughan, Ends this quest\nElwynn Forest  42.1, 65.9",
            "Also turned in there",
            "Quest 8",
        }, Section(GetRows({Finisher = {NPC = {240}}}), "Where"))
    end)

    it("should list the quests to take where the quest is taken, and those to turn in where it is turned in", function()
        categories[7], categories[9] = {category = "available"}, {category = "log"} -- Of Marshal McBride
        categories[10], categories[8] = {category = "available"}, {category = "log"} -- Of Marshal Dughan

        assert.are_same({
            "Marshal McBride, Starts this quest\nElwynn Forest  48.9, 41.6",
            "Also available there",
            "Quest 7",
            "Marshal Dughan, Ends this quest\nElwynn Forest  42.1, 65.9",
            "Also turned in there",
            "Quest 8",
        }, Section(GetRows({Starts = {NPC = {197}}, Finisher = {NPC = {240}}}), "Where"))
    end)

    it("should show objects and items that start the quest, and objects that end it", function()
        local rows = GetRows({Starts = {GameObject = {55}, Item = {725}}, Finisher = {GameObject = {55}}})

        assert.are_same({
            "Gnoll Paw, Starts this quest",
            "Half-eaten body, Starts and ends this quest\nElwynn Forest  72.6, 60.3",
        }, Section(rows, "Where"))
    end)

    it("should show everyone who ends the quest, but nobody who isn't in the database", function()
        assert.are_same({
            "Marshal Dughan, Ends this quest\nElwynn Forest  42.1, 65.9",
            "Marshal McBride, Ends this quest\nElwynn Forest  48.9, 41.6",
        }, Section(GetRows({Finisher = {NPC = {240, 404, 197}}}), "Where"))
    end)

    it("should show every object that starts the quest, also one without a place", function()
        local GetObject = QuestieDB.GetObject
        QuestieDB.GetObject = function(self, id) return id == 56 and {id = 56, name = "Grave"} or GetObject(self, id) end

        assert.are_same({
            "Half-eaten body, Starts this quest\nElwynn Forest  72.6, 60.3",
            "Grave, Starts this quest",
        }, Section(GetRows({Starts = {GameObject = {55, 56}}}), "Where"))
    end)

    it("should open the map at an object, and not at the NPC with the same ID", function()
        local shown, QuestieMap = {}, QuestieLoader:ImportModule("QuestieMap")
        QuestieMap.manualFrames = {}
        QuestieMap.ShowNPC = function(_, id) table.insert(shown, "npc " .. id) end
        QuestieMap.ShowObject = function(_, id) table.insert(shown, "object " .. id) end
        QuestieLoader:ImportModule("QuestieCompat").OpenWorldMap = function(uiMapId)
            table.insert(shown, "map " .. uiMapId)
            return true
        end
        QuestieLoader:ImportModule("JourneyWindow").Hide = function() end

        Entities(GetRows({Starts = {GameObject = {55}}}))["Half-eaten body"].action.onClick()

        assert.are_same({"object 55", "map 1429"}, shown)
    end)

    describe("Show Map", function()
        local shown, mapsOpened, canOpenMap, messages

        before_each(function()
            shown, mapsOpened, canOpenMap, messages = {}, {}, true, {}
            local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
            QuestieMap.manualFrames = {}
            QuestieMap.ShowNPC = function(_, id) table.insert(shown, "npc " .. id) end
            QuestieMap.ShowObject = function(_, id) table.insert(shown, "object " .. id) end
            QuestieLoader:ImportModule("QuestieCompat").OpenWorldMap = function(uiMapId)
                if canOpenMap then table.insert(mapsOpened, uiMapId) end
                return canOpenMap
            end
            _G.Questie.Print = function(_, message) table.insert(messages, message) end
            nearestStarterZone, nearestSpawnZone = 12, 12
        end)

        local function ShowMap(fields)
            GetRows(fields)[3].onShowMap()
        end

        it("should open the map and flash the quest without adding a note when the quest has icons", function()
            questFrames[93036] = {QuestieIcon = {}}

            ShowMap({Starts = {NPC = {197}}})

            assert.are_same({1429}, mapsOpened)
            assert.are_same({93036}, flashedQuests)
            assert.are_same({}, shown)
        end)

        it("should lead to who starts a quest that isn't in the log", function()
            questFrames[93036] = {QuestieIcon = {}}
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId == 40 and 1436 or 1429 end
            nearestStarterZone, nearestSpawnZone = 40, 12

            ShowMap({Starts = {NPC = {197}}})

            assert.are_same({1436}, mapsOpened)
        end)

        it("should lead to the nearest icon of a quest in the log", function()
            questFrames[93036] = {QuestieIcon = {}}
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId == 40 and 1436 or 1429 end
            categories[93036] = {category = "log"}
            nearestStarterZone, nearestSpawnZone = 12, 40

            ShowMap({Starts = {NPC = {197}}, Finisher = {NPC = {240}}})

            assert.are_same({1436}, mapsOpened)
        end)

        it("should not count minimap icons", function()
            questFrames[93036] = {QuestieMinimapIcon = {miniMapIcon = true}}

            ShowMap({Starts = {NPC = {197}}})

            assert.are_same({"npc 197"}, shown)
            assert.are_same({}, flashedQuests)
        end)

        it("should not count icons that are hidden, as flashing them shows nothing", function()
            questFrames[93036] = {QuestieIcon = {hidden = true}}

            ShowMap({Starts = {NPC = {197}}})

            assert.are_same({"npc 197"}, shown)
            assert.are_same({}, flashedQuests)
        end)

        it("should look up the map when it is clicked, as the player moves meanwhile", function()
            questFrames[93036] = {QuestieIcon = {}}
            local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
            ZoneDB.GetUiMapIdByAreaId = function(_, zoneId) return zoneId == 40 and 1436 or 1429 end
            local onShowMap = GetRows({Starts = {NPC = {197}}})[3].onShowMap

            nearestStarterZone = 40
            onShowMap()

            assert.are_same({1436}, mapsOpened)
        end)

        it("should add a note for who starts the quest when it has no icons", function()
            ShowMap({Starts = {NPC = {197}}})

            assert.are_same({"npc 197"}, shown)
            assert.are_same({1429}, mapsOpened)
            assert.are_same({}, flashedQuests)
        end)

        it("should say so and not flash when combat prevents opening the map", function()
            questFrames[93036] = {QuestieIcon = {}}
            canOpenMap = false

            ShowMap({Starts = {NPC = {197}}})

            assert.are_same({"Can't open the map while in combat. Open it manually."}, messages)
            assert.are_same({}, flashedQuests)
            assert.are_same({}, shown)
        end)
    end)

    it("should be shown again once the item that starts it is loaded, to show it in its color", function()
        local function OnChanged() end

        JourneyQuestDetails.GetRows({Id = 93036, name = "Infiltrating the Cult", Description = {"Speak with Sania."}, Starts = {Item = {725}}}, OnChanged)

        assert.are.equal(OnChanged, itemsWaitedFor[725])
    end)

    it("should lead to the NPCs, objects and items, and show what they look like", function()
        local rows = GetRows({Starts = {NPC = {197}, GameObject = {55}, Item = {725}}})

        local pictures = {}
        for _, row in ipairs(rows) do
            if row.type == "entity" then
                row.onClick()
                table.insert(pictures, row.npcId or row.icon or "none")
            end
        end
        assert.are_same({{"item", 725}, {"npc", 197}, {"object", 55}}, opened)
        assert.are_same({"icon of 725", 197, "none"}, pictures)
    end)

    it("should show the tooltip of the item that starts it", function()
        local ui = dofile("cli/testData/options/FakeUI.lua").Install()
        Entities(GetRows({Starts = {Item = {725}}}))["Gnoll Paw"].showTooltip()
        local itemId = GameTooltip.itemId
        ui.Restore()

        assert.are.equal(725, itemId)
    end)

    it("should offer TomTom for where to go", function()
        local originalTomTom, targets = _G.TomTom, {}
        _G.TomTom = {AddWaypoint = function() end}
        QuestieLoader:ImportModule("TrackerUtils").SetTomTomTarget = function(_, ...) table.insert(targets, {...}) end

        local rows = GetRows({Starts = {NPC = {197}}})
        rows[#rows].buttons[2].onClick()
        _G.TomTom = originalTomTom

        assert.are_same({{"Marshal McBride", 12, 48.92, 41.6}}, targets)
    end)

    it("should lead to whoever ends a quest that is in the quest log", function()
        local originalTomTom, targets = _G.TomTom, {}
        _G.TomTom = {AddWaypoint = function() end}
        QuestieLoader:ImportModule("TrackerUtils").SetTomTomTarget = function(_, name) table.insert(targets, name) end
        categories[93036] = {category = "log"}

        local rows = GetRows({Starts = {NPC = {197}}, Finisher = {NPC = {240}}})
        rows[#rows].buttons[2].onClick()
        _G.TomTom = originalTomTom

        assert.are_same({"Marshal Dughan"}, targets)
    end)

    for situation, given in pairs({
        -- Marshal Dughan, who ends it, can be found as well, but the quest isn't taken yet
        ["who starts the quest"] = {category = "later", quest = {Starts = {GameObject = {56, 55}}, Finisher = {NPC = {240}}}},
        ["who ends a quest in the log"] = {category = "log", quest = {Starts = {NPC = {197}}, Finisher = {GameObject = {56, 55}}}},
    }) do
        it("should lead to the next one " .. situation .. " when the first can't be found", function()
            local originalTomTom, targets = _G.TomTom, {}
            _G.TomTom = {AddWaypoint = function() end}
            QuestieLoader:ImportModule("TrackerUtils").SetTomTomTarget = function(_, name) table.insert(targets, name) end
            local GetObject = QuestieDB.GetObject
            QuestieDB.GetObject = function(self, id) return id == 56 and {id = 56, name = "Grave"} or GetObject(self, id) end
            categories[93036] = {category = given.category}

            local rows = GetRows(given.quest)
            local buttons = rows[#rows].buttons
            if buttons[2] then buttons[2].onClick() end
            _G.TomTom = originalTomTom

            assert.is_not_nil(rows[3].onShowMap)
            assert.are_same({"Half-eaten body"}, targets)
        end)
    end

    it("should not fail for NPCs, objects and items that aren't in the database", function()
        local rows = GetRows({Starts = {NPC = {404}, GameObject = {404}, Item = {404}}, Finisher = {NPC = {404}}})

        assert.is_nil(Section(rows, "Where"))
    end)

    for period, tag in pairs({Daily = "Daily", Weekly = "Weekly", Monthly = "Monthly", none = "Repeatable"}) do
        it("should say how often the quest can be repeated: " .. period, function()
            QuestieDB.IsRepeatable = function() return true end
            for _, candidate in ipairs({"Daily", "Weekly", "Monthly"}) do
                QuestieDB["Is" .. candidate .. "Quest"] = function() return candidate == period end
            end

            assert.are.equal(tag, GetRows()[1].tag)
        end)
    end

    it("should say that it is a dungeon, raid or PvP quest, after how often it can be repeated", function()
        QuestieDB.IsDailyQuest = function() return true end
        QuestieDB.IsDungeonQuest = function() return true end
        QuestieDB.IsPvPQuest = function() return true end

        assert.are.equal("Daily, Dungeon, PvP", GetRows()[1].tag)
    end)

    -- Pending while the objectives are turned off, see SHOWS_OBJECTIVES
    describe("the objectives", function()
        before_each(function()
            local npcs = {
                [197] = {name = "Marshal McBride", spawns = {[12] = {{48.92, 41.6}}}},
                [198] = {name = "Summoned Imp"},
            }
            QuestieDB.QueryNPCSingle = function(id, field) return npcs[id] and npcs[id][field] end
            QuestieDB.QueryItemSingle = function(id, field) return id == 725 and field == "name" and "Gnoll Paw" or nil end
            QuestieDB.QueryObjectSingle = function() return nil end
            QuestieLoader:ImportModule("QuestieMap").manualFrames = {}
        end)

        local OBJECTIVES = {{Type = "monster", Id = 197}, {Type = "item", Id = 725}, {Type = "object", Id = 404}}

        pending("should lead to what is to be killed or collected, and leave out what isn't in the database", function()
            local rows = GetRows({ObjectiveData = OBJECTIVES})

            Find(rows, "Marshal McBride").onClick()
            Find(rows, "Gnoll Paw").onClick()
            assert.are_same({{"npc", 197}, {"item", 725}}, opened)
        end)

        pending("should offer to show what is to be killed on the map, unless it is nowhere on it", function()
            local rows = GetRows({ObjectiveData = {{Type = "monster", Id = 197}, {Type = "monster", Id = 198}, {Type = "item", Id = 725}}})

            assert.are.equal("Show on Map", Find(rows, "Marshal McBride").action.tooltip)
            assert.is_nil(Find(rows, "Summoned Imp").action)
            assert.is_nil(Find(rows, "Gnoll Paw").action)
        end)

        pending("should show how far the player is while the quest is in the log", function()
            categories[93036] = {category = "log"}

            local rows = GetRows({ObjectiveData = OBJECTIVES, Objectives = {{Collected = 3, Needed = 8}, {Collected = 0, Needed = 1}}})

            assert.are.equal("3/8", Find(rows, "Marshal McBride").tag)
            assert.are.equal("0/1", Find(rows, "Gnoll Paw").tag)
        end)
    end)

    it("should show the history of the quest, and only of this quest", function()
        Questie.db.char.journey = {
            {Event = "Quest", SubType = "Accept", Quest = 93036, Level = 5, Timestamp = 0},
            {Event = "Quest", SubType = "Accept", Quest = 1, Level = 5, Timestamp = 0},
            {Event = "Level", NewLevel = 6, Timestamp = 0},
            {Event = "Quest", SubType = "Complete", Quest = 93036, Timestamp = 0},
        }

        assert.are_same({"Accepted   Level 5", "Completed"}, Section(GetRows(), "Your history"))
    end)

    it("should show its raw data while debugging", function()
        Questie.db.profile.debugEnabled = true
        Questie.Debug = function() end
        -- l10n adds a stack to its debug print of a missing translation, and this test loads none
        _G.debugstack = function() return "" end
        QuestieDB.questKeys = {name = 1}

        assert.is_not_nil(Find(GetRows(), "name: Infiltrating the Cult"))
    end)
end)
