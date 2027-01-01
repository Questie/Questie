dofile("setupTests.lua")

local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("QuestieDB", function()
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type QuestieLib
    local QuestieLib
    ---@type QuestieCorrections
    local QuestieCorrections
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieDBMock
    local mock

    ---@type Quest
    local testQuest

    before_each(function()
        QuestieLoader:ImportModule("SupportValidation").ValidateFactionTemplates = function() return true end
        mock = LoadQuestieDBMock()
        Questie.db.char.complete = {}
        Questie.IsTitanReforged = false
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
        QuestieCorrections.hiddenQuests = {}
        QuestieCorrections.questItemBlacklist = {}

        dofile("Database/QuestieDB.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.killCreditObjectiveFirst = {}
        QuestieDB.objectObjectiveFirst = {}
        QuestieDB.itemObjectiveFirst = {}
        QuestieDB.eventObjectiveFirst = {}
        QuestieDB.spellObjectiveFirst = {}
        QuestieDB.QueryNPCSingle = function() return nil end
        QuestieDB.private.questCache = {}
        QuestieDB.private.itemCache = {}
        dofile("Localization/l10n.lua")
        dofile("Database/Corrections/titanReforgedQuestTags.lua")
        dofile("Database/Corrections/questTagInfoCorrections.lua")
        QuestieDB.private.InitializeQuestTagInfoCorrections()

        local questKeys = QuestieDB.questKeys
        testQuest = {
            [questKeys.name] = "Test Quest",
            [questKeys.startedBy] = {{100, 200}},
            [questKeys.finishedBy] = {{300, 400}},
            [questKeys.requiredLevel] = 60,
            [questKeys.questLevel] = 60,
            [questKeys.requiredRaces] = QuestieDB.raceKeys.ALL_HORDE,
            [questKeys.requiredClasses] = QuestieDB.classKeys.MAGE,
            [questKeys.objectivesText] = "Finish him!",
            [questKeys.objectives] = {{{1000}}}
        }
    end)

    describe("raceKeys", function()
        it("binds the provider's active faction masks without selecting a flavor again", function()
            mock.lib.Enum.factionRaceMasks = {Alliance = 4294967373, Horde = 8589934770}

            dofile("Database/QuestieDB.lua")
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")

            assert.are_same(4294967373, QuestieDB.raceKeys.ALL_ALLIANCE)
            assert.are_same(8589934770, QuestieDB.raceKeys.ALL_HORDE)
        end)

        it("leaves missing faction masks unset until the startup capability check", function()
            mock.lib.Enum.factionRaceMasks = nil

            dofile("Database/QuestieDB.lua")
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")

            assert.is_nil(QuestieDB.raceKeys.ALL_ALLIANCE)
            assert.is_nil(QuestieDB.raceKeys.ALL_HORDE)
        end)
    end)

    describe("GetQuest", function()
        it("should return a quest", function()
            QuestieDB.QueryQuest = spy.new(function() return testQuest end)
            QuestieLib.GetEffectiveQuestLevel = function() return 60, 60 end

            local quest = QuestieDB.GetQuest(123)

            assert.are_same(123, quest.Id)
            assert.are_same("Test Quest", quest.name)

            local starter = quest.Starts
            assert.are_same({100, 200}, starter.NPC)
            assert.is_nil(starter.GameObject)
            assert.is_nil(starter.Item)

            local finisher = quest.Finisher
            assert.are_same({300, 400}, finisher.NPC)
            assert.is_nil(finisher.GameObject)

            assert.are_same(60, quest.requiredLevel)
            assert.are_same(60, quest.questLevel)
            assert.are_same(QuestieDB.raceKeys.ALL_HORDE, quest.requiredRaces)
            assert.are_same(QuestieDB.classKeys.MAGE, quest.requiredClasses)
            assert.are_same("Finish him!", quest.Description)

            assert.are_same({{Type = "monster", Id = 1000}}, quest.ObjectiveData)
        end)

        it("should return a spell objective once as structured objective data", function()
            local questKeys = QuestieDB.questKeys
            testQuest[questKeys.objectives] = {
                [6] = {{12345, "Cast the spell", 67890}}
            }
            QuestieDB.QueryQuest = spy.new(function() return testQuest end)
            QuestieLib.GetEffectiveQuestLevel = function() return 60, 60 end

            local quest = QuestieDB.GetQuest(123)

            assert.are_same({{
                Type = "spell",
                Id = 12345,
                Text = "Cast the spell",
                ItemSourceId = 67890,
            }}, quest.ObjectiveData)
        end)

        it("should move a structured spell objective first when corrected", function()
            local questKeys = QuestieDB.questKeys
            testQuest[questKeys.objectives] = {
                [1] = {{1000, "Slay the target"}},
                [6] = {{12345, "Cast the spell", 67890}}
            }
            QuestieDB.spellObjectiveFirst[123] = true
            QuestieDB.QueryQuest = spy.new(function() return testQuest end)
            QuestieLib.GetEffectiveQuestLevel = function() return 60, 60 end

            local quest = QuestieDB.GetQuest(123)

            assert.are_same({
                {
                    Type = "spell",
                    Id = 12345,
                    Text = "Cast the spell",
                    ItemSourceId = 67890,
                },
                {
                    Type = "monster",
                    Id = 1000,
                    Text = "Slay the target",
                },
            }, quest.ObjectiveData)
        end)

        it("should add required source items as special objectives when quest has no objectives", function()
            local questKeys = QuestieDB.questKeys
            testQuest[questKeys.objectives] = nil
            testQuest[questKeys.requiredSourceItems] = {67890}
            QuestieDB.QueryQuest = spy.new(function() return testQuest end)
            QuestieDB.QueryItemSingle = spy.new(function() return "Required Item" end)
            QuestieLib.GetEffectiveQuestLevel = function() return 60, 60 end

            local quest = QuestieDB.GetQuest(123)

            assert.are_same({
                [67890] = {
                    Type = "item",
                    Id = 67890,
                    isSpecial = true,
                    Description = "Required Item",
                },
            }, quest.SpecialObjectives)
        end)

        describe("extra objectives", function()
            local EVENT_ICON = 3
            local towerSpawns = {[1519] = {{40.5, 60.5}}}
            local questiePrivate, originalCallTable

            before_each(function()
                QuestieDB.QueryQuest = spy.new(function() return testQuest end)
                QuestieLib.GetEffectiveQuestLevel = function() return 60, 60 end
                questiePrivate = QuestieLoader:ImportModule("QuestieQuest").private
                originalCallTable = questiePrivate.objectiveSpawnListCallTable
            end)

            after_each(function()
                questiePrivate.objectiveSpawnListCallTable = originalCallTable
            end)

            it("should describe the quest log row right after the database's rows", function()
                testQuest[QuestieDB.questKeys.extraObjectives] = {{towerSpawns, EVENT_ICON, nil, 2}}

                local quest = QuestieDB.GetQuest(123)

                assert.are_same(2, #quest.ObjectiveData)
                local row = quest.ObjectiveData[2]
                assert.are_same("event", row.Type)
                assert.is_nil(row.Id)
                assert.is_nil(row.Text)
                assert.are_same(EVENT_ICON, row.Icon)
                assert.are_same(towerSpawns, row.spawnList[1].Spawns)
                assert.are_same({}, quest.SpecialObjectives)
            end)

            it("should describe consecutive rows in list order and keep extra objectives for described rows", function()
                testQuest[QuestieDB.questKeys.extraObjectives] = {
                    {towerSpawns, EVENT_ICON, "Scout the tower", 2},
                    {towerSpawns, EVENT_ICON, "Light the beacon", 1},
                    {towerSpawns, EVENT_ICON, "Scout the bridge", 3},
                }

                local quest = QuestieDB.GetQuest(123)

                assert.are_same(3, #quest.ObjectiveData)
                assert.are_same("Scout the tower", quest.ObjectiveData[2].Text)
                assert.are_same("Scout the bridge", quest.ObjectiveData[3].Text)
                -- Keyed by list position, which the tracker's hidden objectives are stored by
                assert.is_nil(quest.SpecialObjectives[1])
                assert.are_same("Light the beacon", quest.SpecialObjectives[2].Description)
                assert.are_same(1, quest.SpecialObjectives[2].RealObjectiveIndex)
                assert.is_nil(quest.SpecialObjectives[3])
            end)

            it("should not describe a row that would leave a gap after the database's rows", function()
                testQuest[QuestieDB.questKeys.extraObjectives] = {{towerSpawns, EVENT_ICON, "Scout the tower", 3}}

                local quest = QuestieDB.GetQuest(123)

                assert.are_same({{Type = "monster", Id = 1000}}, quest.ObjectiveData)
                assert.are_same(3, quest.SpecialObjectives[1].RealObjectiveIndex)
            end)

            it("should keep extra objectives with index 0 or none apart from the quest log rows", function()
                testQuest[QuestieDB.questKeys.objectives] = nil
                testQuest[QuestieDB.questKeys.extraObjectives] = {
                    {towerSpawns, EVENT_ICON, "Look around", 0},
                    {towerSpawns, EVENT_ICON, "Look around"},
                }

                local quest = QuestieDB.GetQuest(123)

                assert.are_same({}, quest.ObjectiveData)
                assert.are_same("Look around", quest.SpecialObjectives[1].Description)
                assert.are_same("Look around", quest.SpecialObjectives[2].Description)
            end)

            it("should take a described row's type and id from its first reference", function()
                local TALK_ICON = 9
                questiePrivate.objectiveSpawnListCallTable = {
                    monster = function(npcId) return {[npcId] = {Id = npcId, Icon = 1}} end,
                }
                testQuest[QuestieDB.questKeys.extraObjectives] = {{nil, TALK_ICON, nil, 2, {{"monster", 2000}, {"monster", 2001}}}}

                local quest = QuestieDB.GetQuest(123)

                local row = quest.ObjectiveData[2]
                assert.are_same("monster", row.Type)
                assert.are_same(2000, row.Id)
                assert.are_same(TALK_ICON, row.spawnList[2000].Icon)
                assert.are_same(TALK_ICON, row.spawnList[2001].Icon)
            end)
        end)
    end)

    describe("GetItem", function()
        it("should add vendors when they are friendly", function()
            QuestiePlayer.faction = "Alliance"
            local itemKeys = QuestieDB.itemKeys
            QuestieDB.QueryItem = spy.new(function() return {[itemKeys.name] = "Test NPC", [itemKeys.vendors] = {555}} end)
            QuestieDB.QueryNPCSingle = spy.new(function() return "A" end)

            local item = QuestieDB:GetItem(12345)

            assert.are_same(12345, item.Id)
            assert.is_nil(item.Hidden)
            assert.are_same({555}, item.vendors)
            assert.are_same("Test NPC", item.name)
            assert.are_same({{Id = 555, Type = "monster", Vendor = true}}, item.Sources)
        end)

        it("should not add vendors when they are hostile", function()
            QuestiePlayer.faction = "Alliance"
            local itemKeys = QuestieDB.itemKeys
            QuestieDB.QueryItem = spy.new(function() return {[itemKeys.name] = "Test NPC", [itemKeys.vendors] = {555}} end)
            QuestieDB.QueryNPCSingle = spy.new(function() return "H" end)

            local item = QuestieDB:GetItem(12345)

            assert.are_same(12345, item.Id)
            assert.is_nil(item.Hidden)
            assert.are_same({555}, item.vendors)
            assert.are_same("Test NPC", item.name)
            assert.are_same({}, item.Sources)
        end)
    end)

    describe("GetQuestTagInfo", function()
        it("should return the API value", function()
            _G.GetQuestTagInfo = spy.new(function() return 81, "Dungeon" end)

            local questTagId, questTagName = QuestieDB.GetQuestTagInfo(123)

            assert.are_same(81, questTagId)
            assert.are_same("Dungeon", questTagName)
            assert.spy(_G.GetQuestTagInfo).was.called_with(123)
        end)

        it("should return the corrected value", function()
            _G.GetQuestTagInfo = spy.new(function() return 81, "Dungeon" end)

            local questTagId, questTagName = QuestieDB.GetQuestTagInfo(6846)

            assert.are_same(41, questTagId)
            assert.are_same("PvP", questTagName)
            assert.spy(_G.GetQuestTagInfo).was.not_called()
        end)

        it("tags the Forever Ruins of Lordaeron and Excavation Site: Wetlands quests as dungeon quests", function()
            _G.GetQuestTagInfo = spy.new(function() return 0, "Normal" end)
            local questIds = {92421, 92422, 95189, 95204, 95216, 95647, 97288, 98815}

            for _, questId in pairs(questIds) do
                local questTagId, questTagName = QuestieDB.GetQuestTagInfo(questId)

                assert.are_same(QuestieDB.questTagIds.DUNGEON, questTagId)
                assert.are_same("Dungeon", questTagName)
            end
            assert.spy(_G.GetQuestTagInfo).was.not_called()
        end)

        it("uses the API for Titan quest IDs outside Titan Reforged", function()
            _G.GetQuestTagInfo = spy.new(function() return 41, "PvP" end)

            local questTagId, questTagName = QuestieDB.GetQuestTagInfo(93975)

            assert.are_same(41, questTagId)
            assert.are_same("PvP", questTagName)
            assert.spy(_G.GetQuestTagInfo).was.called_with(93975)
        end)

        it("uses Titan quest tag corrections on Titan Reforged", function()
            Questie.IsTitanReforged = true
            QuestieDB.private.InitializeQuestTagInfoCorrections()
            _G.GetQuestTagInfo = spy.new(function() return 41, "PvP" end)

            local questTagId, questTagName = QuestieDB.GetQuestTagInfo(93975)

            assert.are_same(62, questTagId)
            assert.are_same("Raid", questTagName)
            assert.spy(_G.GetQuestTagInfo).was.not_called()
        end)

        it("should cache", function()
            _G.GetQuestTagInfo = spy.new(function() return 81, "Dungeon" end)

            local questTagId, questTagName = QuestieDB.GetQuestTagInfo(600)
            local questTagId2, questTagName2 = QuestieDB.GetQuestTagInfo(600)

            assert.are_same(81, questTagId)
            assert.are_same("Dungeon", questTagName)
            assert.are_same(81, questTagId2)
            assert.are_same("Dungeon", questTagName2)
            assert.spy(_G.GetQuestTagInfo).was.called(1)
        end)

        it("should update cache", function()
            local callback
            _G.C_Timer = {
                After = function(_, cb) callback = cb end
            }
            local isFirstCall = true
            _G.HaveQuestData = function() return true end
            _G.GetQuestTagInfo = spy.new(function()
                if isFirstCall then
                    isFirstCall = false
                    return nil, nil
                end
                return 81, "Dungeon"
            end)

            local questTagId, questTagName = QuestieDB.GetQuestTagInfo(700)
            assert.is_nil(questTagId)
            assert.is_nil(questTagName)

            callback()

            local questTagId2, questTagName2 = QuestieDB.GetQuestTagInfo(700)
            assert.are_same(81, questTagId2)
            assert.are_same("Dungeon", questTagName2)

            assert.spy(_G.GetQuestTagInfo).was.called(2)
        end)

        it("should cache a nil tag when the quest data is loaded", function()
            _G.C_Timer = {After = function() end}
            _G.HaveQuestData = function() return true end
            _G.GetQuestTagInfo = spy.new(function() return nil, nil end)

            QuestieDB.GetQuestTagInfo(800)
            QuestieDB.GetQuestTagInfo(800)

            assert.spy(_G.GetQuestTagInfo).was.called(1)
        end)

        it("should not cache a nil tag while the quest data is not loaded", function()
            _G.C_Timer = {After = function() end}
            _G.HaveQuestData = function() return false end
            local tagLoaded = false
            _G.GetQuestTagInfo = spy.new(function()
                if tagLoaded then
                    return 81, "Dungeon"
                end
                return nil, nil
            end)

            local questTagId = QuestieDB.GetQuestTagInfo(900)
            tagLoaded = true
            local questTagId2, questTagName2 = QuestieDB.GetQuestTagInfo(900)

            assert.is_nil(questTagId)
            assert.are_same(81, questTagId2)
            assert.are_same("Dungeon", questTagName2)
            assert.spy(_G.GetQuestTagInfo).was.called(2)
        end)

        it("should not cache a nil tag from the retry while the quest data is not loaded", function()
            local callback
            _G.C_Timer = {After = function(_, cb) callback = cb end}
            _G.HaveQuestData = function() return false end
            _G.GetQuestTagInfo = spy.new(function() return nil, nil end)

            QuestieDB.GetQuestTagInfo(901)
            callback()
            QuestieDB.GetQuestTagInfo(901)

            assert.spy(_G.GetQuestTagInfo).was.called(3)
        end)
    end)

    describe("IsTrivial", function()
        it("should return false for nil quest level", function()
            assert.is_false(QuestieDB.IsTrivial(nil))
        end)

        it("should return false for scaling quests", function()
            QuestiePlayer.GetPlayerLevel = spy.new(function() return 60 end)

            assert.is_false(QuestieDB.IsTrivial(-1))
            assert.spy(QuestiePlayer.GetPlayerLevel).was.not_called()
        end)

        it("should return false for red quests", function()
            QuestiePlayer.GetPlayerLevel = spy.new(function() return 60 end)

            assert.is_false(QuestieDB.IsTrivial(66))
            assert.is_false(QuestieDB.IsTrivial(65))
        end)

        it("should return false for orange quests", function()
            QuestiePlayer.GetPlayerLevel = spy.new(function() return 60 end)

            assert.is_false(QuestieDB.IsTrivial(64))
            assert.is_false(QuestieDB.IsTrivial(63))
        end)

        it("should return false for green quests", function()
            QuestiePlayer.GetPlayerLevel = spy.new(function() return 60 end)
            _G.GetQuestGreenRange = spy.new(function() return 12 end)

            assert.is_false(QuestieDB.IsTrivial(48))
            assert.is_false(QuestieDB.IsTrivial(49))
        end)

        it("should return true for grey quests", function()
            QuestiePlayer.GetPlayerLevel = spy.new(function() return 60 end)
            _G.GetQuestGreenRange = spy.new(function() return 12 end)

            assert.is_true(QuestieDB.IsTrivial(47))
            assert.is_true(QuestieDB.IsTrivial(46))
        end)
    end)

    describe("IsFriendlyToPlayer", function()
        it("should return true for unset friendlyToFaction and Alliance players", function()
            QuestiePlayer.faction = "Alliance"
            assert.is_true(QuestieDB.IsFriendlyToPlayer(nil))
        end)

        it("should return true for unset friendlyToFaction and Horde players", function()
            QuestiePlayer.faction = "Horde"
            assert.is_true(QuestieDB.IsFriendlyToPlayer(nil))
        end)

        it("should return true for neutral NPCs and Alliance players", function()
            QuestiePlayer.faction = "Alliance"
            assert.is_true(QuestieDB.IsFriendlyToPlayer("AH"))
        end)

        it("should return true for neutral NPCs and Horde players", function()
            QuestiePlayer.faction = "Horde"
            assert.is_true(QuestieDB.IsFriendlyToPlayer("AH"))
        end)

        it("should return true for NPCs friendly to Alliance and Alliance players", function()
            QuestiePlayer.faction = "Alliance"
            assert.is_true(QuestieDB.IsFriendlyToPlayer("A"))
        end)

        it("should return false for NPCs friendly to Alliance and Horde players", function()
            QuestiePlayer.faction = "Horde"
            assert.is_false(QuestieDB.IsFriendlyToPlayer("A"))
        end)

        it("should return true for NPCs friendly to Horde and Horde players", function()
            QuestiePlayer.faction = "Horde"
            assert.is_true(QuestieDB.IsFriendlyToPlayer("H"))
        end)

        it("should return false for NPCs friendly to Horde and Alliance players", function()
            QuestiePlayer.faction = "Alliance"
            assert.is_false(QuestieDB.IsFriendlyToPlayer("H"))
        end)

        it("should return false for invalid DB entry", function()
            QuestiePlayer.faction = "Alliance"
            assert.is_false(QuestieDB.IsFriendlyToPlayer("X"))
        end)
    end)

    describe("IsPreQuestGroupFulfilled", function()
        it("should return true for no preQuestGroup", function()
            assert.is_true(QuestieDB:IsPreQuestGroupFulfilled(nil))
        end)

        it("should return true for empty preQuestGroup", function()
            assert.is_true(QuestieDB:IsPreQuestGroupFulfilled({}))
        end)

        it("should return true for fulfilled preQuestGroup", function()
            Questie.db.char.complete = {[1] = true, [2] = true, [3] = true}
            assert.is_true(QuestieDB:IsPreQuestGroupFulfilled({1, 2, 3}))
        end)

        it("should return false for unfulfilled preQuestGroup without an exclusiveTo quest", function()
            Questie.db.char.complete = {[1] = true, [2] = true}
            QuestieDB.QueryQuestSingle = spy.new(function() return nil end)
            assert.is_false(QuestieDB:IsPreQuestGroupFulfilled({1, 2, 3}))
        end)

        it("should return true for unfulfilled preQuestGroup when an exclusiveTo quest is fulfilled", function()
            Questie.db.char.complete = {[1] = true, [2] = true, [4] = true}
            QuestieDB.QueryQuestSingle = spy.new(function() return {4} end)
            assert.is_true(QuestieDB:IsPreQuestGroupFulfilled({1, 2, 3}))
        end)

        it("should return false for unfulfilled preQuestGroup when ID is negative and exclusiveTo is not checked", function()
            Questie.db.char.complete = {[1] = true, [2] = true}
            assert.is_false(QuestieDB:IsPreQuestGroupFulfilled({1, -2, -3}))
        end)

        it("should return true for fulfilled preQuestGroup when ID is negative", function()
            Questie.db.char.complete = {[1] = true, [2] = true}
            assert.is_true(QuestieDB:IsPreQuestGroupFulfilled({1, -2}))
        end)
    end)

    describe("IsPreQuestSingleFulfilled", function()
        it("should return true for no preQuestSingle", function()
            assert.is_true(QuestieDB:IsPreQuestSingleFulfilled(nil))
        end)

        it("should return true for empty preQuestSingle", function()
            assert.is_true(QuestieDB:IsPreQuestSingleFulfilled({}))
        end)

        it("should return true for fulfilled preQuestSingle", function()
            Questie.db.char.complete = {[1] = true}
            assert.is_true(QuestieDB:IsPreQuestSingleFulfilled({1}))
        end)

        it("should return false for unfulfilled preQuestSingle", function()
            Questie.db.char.complete = {[2] = true}
            assert.is_false(QuestieDB:IsPreQuestSingleFulfilled({1}))
        end)
    end)

    describe("PreloadEntityData", function()
        it("gives every entity type its own resume, with Npc before Quest", function()
            local readPosition, readCount, readsThisResume = {}, 0, 0
            for _, datatype in ipairs({"Quest", "Npc", "Item", "Object"}) do
                local entity = LibQuestieDB[datatype]
                local originalGetAllIds = entity.GetAllIds
                entity.GetAllIds = function(...)
                    readCount = readCount + 1
                    readPosition[datatype] = readCount
                    readsThisResume = readsThisResume + 1
                    return originalGetAllIds(...)
                end
            end

            local preload = coroutine.create(QuestieDB.PreloadEntityData)
            repeat
                readsThisResume = 0
                assert.is_true(coroutine.resume(preload))
                assert.is_true(readsThisResume <= 1)
            until coroutine.status(preload) == "dead"

            -- No read in the last resume, so Stage 1's next step cannot share the last type's frame.
            assert.are_equal(0, readsThisResume)
            assert.are_equal(4, readCount)
            assert.is_number(readPosition.Item)
            assert.is_number(readPosition.Object)
            assert.is_true(readPosition.Npc < readPosition.Quest)
        end)
    end)

    describe("Initialize", function()
        local LibQuestieDB

        before_each(function()
            LibQuestieDB = mock.lib
            QuestieLib.TableMemoizeFunction = function() return {} end
            Questie.db.char.hidden = {}

            local questKeys, npcKeys, itemKeys, objectKeys = QuestieDB.questKeys, QuestieDB.npcKeys, QuestieDB.itemKeys, QuestieDB.objectKeys
            mock.SetBaseRow("Quest", 2, {
                [questKeys.name] = "Sharptalon's Claw",
                [questKeys.startedBy] = {{100}},
                [questKeys.finishedBy] = {{200}},
                [questKeys.requiredLevel] = 20,
            })
            mock.SetBaseRow("Npc", 30, {
                [npcKeys.name] = "Forest Spider",
                [npcKeys.zoneID] = 12,
                [npcKeys.friendlyToFaction] = "H",
            })
            mock.SetBaseRow("Item", 5, {
                [itemKeys.name] = "Sharptalon's Claw",
                [itemKeys.npcDrops] = {30},
            })
            mock.SetBaseRow("Object", 31, {
                [objectKeys.name] = "Old Lion Statue",
                [objectKeys.zoneID] = 1519,
            })
        end)

        it("binds the provider schema, query functions, and Objective Order tables at file load", function()
            LibQuestieDB.ObjectiveFirst.spellObjectiveFirst[2] = true
            mock.supportModules.QuestieDB.factionTemplate = {[35] = 12}
            -- The outer before_each stubs some of these after loading; a fresh load shows the bindings.
            dofile("Database/QuestieDB.lua")
            QuestieDB = QuestieLoader:ImportModule("QuestieDB")

            assert.are_equal(LibQuestieDB.Meta.QuestMeta.questKeys, QuestieDB.questKeys)
            assert.are_equal(LibQuestieDB.Meta.NpcMeta.npcKeys, QuestieDB.npcKeys)
            assert.are_equal(LibQuestieDB.Meta.ItemMeta.itemKeys, QuestieDB.itemKeys)
            assert.are_equal(LibQuestieDB.Meta.ObjectMeta.objectKeys, QuestieDB.objectKeys)
            assert.are_same("name", QuestieDB._npcAdapterQueryOrder[QuestieDB.npcKeys.name])
            assert.are_same("zoneID", QuestieDB._objectAdapterQueryOrder[QuestieDB.objectKeys.zoneID])

            assert.are_equal(LibQuestieDB.Quest.Get, QuestieDB.QueryQuestSingle)
            assert.are_equal(LibQuestieDB.Npc.Get, QuestieDB.QueryNPCSingle)
            assert.are_equal(LibQuestieDB.Item.Get, QuestieDB.QueryItemSingle)
            assert.are_equal(LibQuestieDB.Object.Get, QuestieDB.QueryObjectSingle)
            assert.are_equal(LibQuestieDB.Quest.GetAll, QuestieDB.QueryQuest)
            assert.are_equal(LibQuestieDB.Npc.GetAll, QuestieDB.QueryNPC)
            assert.are_equal(LibQuestieDB.Item.GetAll, QuestieDB.QueryItem)
            assert.are_equal(LibQuestieDB.Object.GetAll, QuestieDB.QueryObject)

            assert.are_equal(LibQuestieDB.ObjectiveFirst.killCreditObjectiveFirst, QuestieDB.killCreditObjectiveFirst)
            assert.are_equal(LibQuestieDB.ObjectiveFirst.objectObjectiveFirst, QuestieDB.objectObjectiveFirst)
            assert.are_equal(LibQuestieDB.ObjectiveFirst.itemObjectiveFirst, QuestieDB.itemObjectiveFirst)
            assert.are_equal(LibQuestieDB.ObjectiveFirst.eventObjectiveFirst, QuestieDB.eventObjectiveFirst)
            assert.are_equal(LibQuestieDB.ObjectiveFirst.spellObjectiveFirst, QuestieDB.spellObjectiveFirst)
            assert.is_true(QuestieDB.spellObjectiveFirst[2])
            assert.are_equal(mock.supportModules.QuestieDB.factionTemplate, QuestieDB.factionTemplate)
            assert.are_equal(12, QuestieDB.factionTemplate[35])
        end)

        it("binds the composed ID maps", function()
            QuestieDB.Initialize()

            assert.are_equal(LibQuestieDB.Quest.GetAllIds(true), QuestieDB.QuestPointers)
            assert.are_equal(LibQuestieDB.Npc.GetAllIds(true), QuestieDB.NPCPointers)
            assert.are_equal(LibQuestieDB.Item.GetAllIds(true), QuestieDB.ItemPointers)
            assert.are_equal(LibQuestieDB.Object.GetAllIds(true), QuestieDB.ObjectPointers)
            assert.is_true(QuestieDB.QuestPointers[2])
            assert.is_true(QuestieDB.NPCPointers[30])
            assert.is_true(QuestieDB.ItemPointers[5])
            assert.is_true(QuestieDB.ObjectPointers[31])
        end)

        it("projects composed rows through the adapter query orders", function()
            QuestieLib.GetEffectiveQuestLevel = function() return 20, 20 end
            QuestiePlayer.faction = "Horde"

            QuestieDB.Initialize()

            local quest = QuestieDB.GetQuest(2)
            assert.are_same("Sharptalon's Claw", quest.name)
            assert.are_same({100}, quest.Starts.NPC)
            assert.are_same({200}, quest.Finisher.NPC)
            assert.are_same({}, quest.ObjectiveData)

            local npc = QuestieDB:GetNPC(30)
            assert.are_same("Forest Spider", npc.name)
            assert.are_same(12, npc.zoneID)
            assert.is_true(npc.friendly)

            local item = QuestieDB:GetItem(5)
            assert.are_same("Sharptalon's Claw", item.name)
            assert.are_same({{Id = 30, Type = "monster"}}, item.Sources)

            local object = QuestieDB:GetObject(31)
            assert.are_same("Old Lion Statue", object.name)
            assert.are_same(1519, object.zoneID)
        end)

        it("clears semantic caches filled before initialization", function()
            QuestieDB.private.questCache[2] = {}
            QuestieDB.private.itemCache[5] = {}
            QuestieDB.private.npcCache[30] = {}
            QuestieDB.private.zoneCache[1] = {}
            QuestieDB._CreatureLevelCache[2] = {}

            QuestieDB.Initialize()

            assert.are_same({}, QuestieDB.private.questCache)
            assert.are_same({}, QuestieDB.private.itemCache)
            assert.are_same({}, QuestieDB.private.npcCache)
            assert.are_same({}, QuestieDB.private.zoneCache)
            assert.are_same({}, QuestieDB._CreatureLevelCache)
        end)
    end)

    describe("RefreshAfterCorrectionApply", function()
        local LibQuestieDB

        before_each(function()
            LibQuestieDB = mock.lib
            QuestieLib.TableMemoizeFunction = function() return {} end
            Questie.db.char.hidden = {}
            QuestieDB.Initialize()
        end)

        it("rebinds only the written datatype's ID map", function()
            LibQuestieDB.Corrections.Set("Questie", "Item", "RuntimeItemRepair", {[999] = {[QuestieDB.itemKeys.name] = "Repaired Item"}})
            assert.are_not_equal(LibQuestieDB.Item.GetAllIds(true), QuestieDB.ItemPointers)
            -- A sentinel carries the "only": a rebind-all implementation would overwrite it with
            -- the provider's Quest map, which a kept map identity could not distinguish.
            local questPointersSentinel = {}
            QuestieDB.QuestPointers = questPointersSentinel

            QuestieDB.RefreshAfterCorrectionApply("Item", {[999] = true})

            assert.are_equal(LibQuestieDB.Item.GetAllIds(true), QuestieDB.ItemPointers)
            assert.are_equal(questPointersSentinel, QuestieDB.QuestPointers)
        end)

        it("makes a slot-added Item visible and a withdrawn Item disappear", function()
            LibQuestieDB.Corrections.Set("Questie", "Item", "RuntimeItemRepair", {[999] = {[QuestieDB.itemKeys.name] = "Repaired Item"}})
            QuestieDB.RefreshAfterCorrectionApply("Item", {[999] = true})

            assert.is_true(QuestieDB.ItemPointers[999])
            assert.are_same("Repaired Item", QuestieDB:GetItem(999).name)

            LibQuestieDB.Corrections.Set("Questie", "Item", "RuntimeItemRepair", nil)
            QuestieDB.RefreshAfterCorrectionApply("Item", {[999] = true})

            assert.is_nil(QuestieDB.ItemPointers[999])
            assert.is_nil(QuestieDB:GetItem(999))
        end)

        it("evicts exactly the changed Quests and their derived creature levels", function()
            local changedQuest = {Id = 2}
            local untouchedQuest = {Id = 3}
            QuestieDB.private.questCache[2] = changedQuest
            QuestieDB.private.questCache[3] = untouchedQuest
            QuestieDB.private.itemCache[5] = {}
            QuestieDB._CreatureLevelCache[2] = {}
            QuestieDB._CreatureLevelCache[3] = {}

            QuestieDB.RefreshAfterCorrectionApply("Quest", {[2] = true})

            assert.is_nil(QuestieDB.private.questCache[2])
            assert.are_equal(untouchedQuest, QuestieDB.private.questCache[3])
            assert.is_nil(QuestieDB._CreatureLevelCache[2])
            assert.is_not_nil(QuestieDB._CreatureLevelCache[3])
            assert.is_not_nil(QuestieDB.private.itemCache[5])

            -- The documented caveat, concretely: a lifecycle holder keeps the old object while a
            -- fresh read builds a replacement. A post-initialization Quest writer must reconcile
            -- the two through the quest lifecycle.
            mock.SetBaseRow("Quest", 2, {
                [QuestieDB.questKeys.name] = "Changed Quest",
                [QuestieDB.questKeys.startedBy] = {{100}},
            })
            QuestieLib.GetEffectiveQuestLevel = function() return 60, 60 end
            local rebuilt = QuestieDB.GetQuest(2)
            assert.are_not_equal(changedQuest, rebuilt)
            assert.are_same("Changed Quest", rebuilt.name)
        end)

        it("evicts changed NPCs and the whole derived creature-level cache on an NPC write", function()
            QuestieDB.private.npcCache[30] = {}
            QuestieDB.private.npcCache[31] = {}
            QuestieDB._CreatureLevelCache[2] = {}
            QuestieDB.private.questCache[2] = {Id = 2}

            QuestieDB.RefreshAfterCorrectionApply("Npc", {[30] = true})

            assert.is_nil(QuestieDB.private.npcCache[30])
            assert.is_not_nil(QuestieDB.private.npcCache[31])
            assert.are_same({}, QuestieDB._CreatureLevelCache)
            assert.is_not_nil(QuestieDB.private.questCache[2])
        end)

        it("wipes the derived creature-level cache on an Item write, since levels derive from npcDrops", function()
            QuestieDB._CreatureLevelCache[2] = {}

            QuestieDB.RefreshAfterCorrectionApply("Item", {[999] = true})

            assert.are_same({}, QuestieDB._CreatureLevelCache)
        end)

        it("fails fast on an unknown datatype instead of silently skipping the refresh", function()
            assert.has_error(function()
                QuestieDB.RefreshAfterCorrectionApply("npc", {[30] = true})
            end, "RefreshAfterCorrectionApply: unknown datatype npc")
        end)
    end)
    it("validates the bound faction template before initializing consumer state with debug disabled", function()
        Questie.db.profile.debugEnabled = false
        local bound = {[1] = 99}
        QuestieDB.factionTemplate = bound
        local validator = spy.new(function() return false, "faction report" end)
        QuestieLoader:ImportModule("SupportValidation").ValidateFactionTemplates = validator
        local initTags = spy.new(function() end)
        QuestieDB.private.InitializeQuestTagInfoCorrections = initTags
        local valid, report = QuestieDB.Initialize()
        assert.is_false(valid)
        assert.are_equal("faction report", report)
        assert.spy(validator).was.called_with(bound, QuestieLoader:ImportModule("Expansions").Current)
        assert.spy(initTags).was.not_called()
        assert.are_same({[1] = 99}, bound)
        assert.are_not_equal(bound, mock.supportModules.QuestieDB.factionTemplate)
    end)

    describe("IsComplete", function()
        local QuestLogCache, QuestieQuest, originalQuestLog, originalCheckQuestSourceItem

        before_each(function()
            QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
            QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
            originalQuestLog = QuestLogCache.questLog_DO_NOT_MODIFY
            originalCheckQuestSourceItem = QuestieQuest.CheckQuestSourceItem
            QuestieQuest.CheckQuestSourceItem = spy.new(function() return false end)
        end)

        after_each(function()
            QuestLogCache.questLog_DO_NOT_MODIFY = originalQuestLog
            QuestieQuest.CheckQuestSourceItem = originalCheckQuestSourceItem
        end)

        it("should return 0 without checking the source item when the quest is not in the log", function()
            QuestLogCache.questLog_DO_NOT_MODIFY = {}

            assert.are.equal(0, QuestieDB.IsComplete(1))
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.not_called()
        end)

        it("should return 0 without checking the source item when the quest has objectives", function()
            QuestLogCache.questLog_DO_NOT_MODIFY = {[1] = {objectives = {{}}}}

            assert.are.equal(0, QuestieDB.IsComplete(1))
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.not_called()
        end)

        it("should return the log state without checking the source item when it is set", function()
            QuestLogCache.questLog_DO_NOT_MODIFY = {[1] = {isComplete = -1, objectives = {}}}

            assert.are.equal(-1, QuestieDB.IsComplete(1))
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.not_called()
        end)

        it("should return 0 when a quest without objectives misses its source item", function()
            QuestLogCache.questLog_DO_NOT_MODIFY = {[1] = {objectives = {}}}

            assert.are.equal(0, QuestieDB.IsComplete(1))
            assert.spy(QuestieQuest.CheckQuestSourceItem).was.called_with(QuestieQuest, 1, false)
        end)

        it("should return 1 when a quest without objectives has its source item", function()
            QuestLogCache.questLog_DO_NOT_MODIFY = {[1] = {objectives = {}}}
            QuestieQuest.CheckQuestSourceItem = function() return true end

            assert.are.equal(1, QuestieDB.IsComplete(1))
        end)
    end)

    describe("next quest in chain", function()
        -- Class and race bits as quest masks use them. 0 allows everyone.
        local WARRIOR, HUNTER, PRIEST, DRUID = 1, 4, 16, 1024
        local HUMAN, TAUREN, SKYBORNE_ALLIANCE = 1, 32, 4294967296
        local playerClass, playerRace
        local activeQuests

        ---Seeds a quest row with fields by name, and binds the quest IDs again as Login Initialization does.
        ---@param questId QuestId
        ---@param fields table<string, unknown>
        local function GivenQuest(questId, fields)
            local row = {}
            for field, value in pairs(fields) do row[QuestieDB.questKeys[field]] = value end
            mock.SetBaseRow("Quest", questId, row)
            QuestieDB.Initialize()
        end

        -- Real Questie data, Era and Forever: a Tier 0.5 step split into one version per class group
        local function GivenComponentsOfImportance()
            GivenQuest(8961, {name = "Three Kings of Flame", nextQuestInChain = 8962})
            -- Warrior, Mage
            GivenQuest(8962, {name = "Components of Importance", requiredClasses = 129, exclusiveTo = {8963, 8964, 8965}})
            GivenQuest(8963, {name = "Components of Importance", requiredClasses = 1280}) -- Druid, Warlock
            GivenQuest(8964, {name = "Components of Importance", requiredClasses = 12}) -- Hunter, Rogue
            GivenQuest(8965, {name = "Components of Importance", requiredClasses = 82}) -- Paladin, Priest, Shaman
        end

        -- Real Questie data, Forever: one Druid step split by race, where the versions' names differ
        local function GivenGreatCatSpirits()
            -- Windshaper Skyborne, Tauren
            GivenQuest(98340, {name = "The Great Cat Spirit", requiredClasses = DRUID, requiredRaces = 8589934624,
                nextQuestInChain = 98341})
            -- Both Skyborne
            GivenQuest(98341, {name = "The Great Windborne Cat Spirit", requiredClasses = DRUID, requiredRaces = 12884901888,
                exclusiveTo = {98394, 98405}})
            -- High Order Skyborne, Night Elf
            GivenQuest(98393, {name = "The Great Cat Spirit", requiredClasses = DRUID, requiredRaces = 4294967304,
                nextQuestInChain = 98394})
            -- Night Elf
            GivenQuest(98394, {name = "The Great Cat Spirit", requiredClasses = DRUID, requiredRaces = 8,
                exclusiveTo = {98341, 98405}})
            -- Tauren
            GivenQuest(98405, {name = "The Great Cat Spirit", requiredClasses = DRUID, requiredRaces = 32})
        end

        before_each(function()
            -- QuestiePlayer tests a mask for the player's bit like this
            QuestiePlayer.HasRequiredClass = function(requiredClasses)
                return requiredClasses == 0 or requiredClasses % (2 * playerClass) >= playerClass
            end
            QuestiePlayer.HasRequiredRace = function(requiredRaces)
                return requiredRaces == 0 or requiredRaces % (2 * playerRace) >= playerRace
            end
            QuestieLib.TableMemoizeFunction = function(_, func)
                return setmetatable({}, {__index = function(_, key) return func(key) end})
            end
            playerClass, playerRace = DRUID, TAUREN
            Questie.db.char.hidden = {}
            activeQuests = {}
            QuestieLoader:ImportModule("ActiveQuests").GetAll = function() return activeQuests end
            GivenComponentsOfImportance()
            QuestieDB.Initialize()
        end)

        describe("GetNextQuestInChain", function()
            it("should give each class group its Components of Importance after Three Kings of Flame", function()
                for className, case in pairs({
                    Druid = {class = DRUID, expected = 8963},
                    Hunter = {class = HUNTER, expected = 8964},
                    Priest = {class = PRIEST, expected = 8965}, -- past the versions for other classes
                    Warrior = {class = WARRIOR, expected = 8962}, -- 8962 is the Warrior's own
                }) do
                    playerClass = case.class

                    assert.are.equal(case.expected, QuestieDB.GetNextQuestInChain(8961), className)
                end
            end)

            it("should give a Tauren Druid The Great Cat Spirit after The Great Windborne Cat Spirit, whatever their names", function()
                -- 98394 comes first, but it is for Night Elves
                GivenGreatCatSpirits()

                assert.are.equal(98405, QuestieDB.GetNextQuestInChain(98340))
            end)

            it("should give a High Order Skyborne Druid The Great Windborne Cat Spirit after The Great Cat Spirit", function()
                playerRace = SKYBORNE_ALLIANCE
                GivenGreatCatSpirits()

                assert.are.equal(98341, QuestieDB.GetNextQuestInChain(98393))
            end)

            it("should keep the chain of a quest for another race, as the Journey shows any quest", function()
                -- 98393 is for Night Elf and High Order Skyborne Druids, not for this Tauren
                GivenGreatCatSpirits()

                assert.are.equal(98394, QuestieDB.GetNextQuestInChain(98393))
            end)

            it("should not take a hidden alternative", function()
                QuestieCorrections.hiddenQuests[8963] = true

                assert.are.equal(8962, QuestieDB.GetNextQuestInChain(8961))
            end)

            it("should pass a hidden version that fits the player for the next one that does", function()
                -- Real Questie IDs, Forever: it hides the Era hand-in 8906, which its own 84148 replaced, and both are
                -- for Alliance Hunters. Quest 1 is synthetic and 84147's exclusiveTo is trimmed to the quests that matter.
                playerClass, playerRace = HUNTER, HUMAN
                QuestieCorrections.hiddenQuests[8906] = true
                local ALLIANCE = QuestieDB.raceKeys.ALL_ALLIANCE
                GivenQuest(1, {name = "Leads on", nextQuestInChain = 84147})
                GivenQuest(84147, {name = "An Earnest Proposition", requiredClasses = DRUID, requiredRaces = ALLIANCE,
                    exclusiveTo = {8906, 84148}})
                GivenQuest(8906, {name = "An Earnest Proposition", requiredClasses = HUNTER, requiredRaces = ALLIANCE})
                GivenQuest(84148, {name = "An Earnest Proposition", requiredClasses = HUNTER, requiredRaces = ALLIANCE})

                assert.are.equal(84148, QuestieDB.GetNextQuestInChain(1))
            end)

            it("should take the first fitting alternative in exclusiveTo order", function()
                GivenQuest(8962, {name = "Components of Importance", requiredClasses = 129, exclusiveTo = {8964, 8966, 8963}})
                GivenQuest(8966, {name = "Components of Importance", requiredClasses = DRUID})

                assert.are.equal(8966, QuestieDB.GetNextQuestInChain(8961))
            end)

            it("should skip an exclusive quest missing from the data", function()
                GivenQuest(8962, {name = "Components of Importance", requiredClasses = 129, exclusiveTo = {404, 8963}})

                assert.are.equal(8963, QuestieDB.GetNextQuestInChain(8961))
            end)

            it("should return what nextQuestInChain reads when there is no next quest", function()
                assert.are.equal(0, QuestieDB.GetNextQuestInChain(8963))
                assert.is_nil(QuestieDB.GetNextQuestInChain(404))
            end)
        end)

        describe("IsDoable", function()
            before_each(function()
                QuestieLoader:ImportModule("DailyQuests").ShouldBeHidden = function() return false end
            end)

            it("should be doable while the player's next quest is neither completed nor active", function()
                assert.is_true(QuestieDB.IsDoable(8961))
            end)

            it("uses the protection snapshot for any active parent, including when an abandonment is simulated", function()
                GivenQuest(101, {name = "Child", parentQuest = 100})
                local state = {completed = {}, active = {[100] = true}}
                assert.is_false(QuestieDB.IsDoable(101))
                assert.is_true(QuestieDB.IsDoable(101, false, true, nil, state))
                assert.is_false(QuestieDB.IsDoable(101, false, true, 100, state))
                activeQuests[100], state.active[100] = true, false
                assert.is_false(QuestieDB.IsDoable(101, false, true, nil, state))
                assert.is_true(QuestieDB.IsDoable(101))
            end)

            it("ignores manually hidden quests only when requested", function()
                Questie.db.char.hidden[8961] = true

                assert.is_false(QuestieDB.IsDoable(8961))
                assert.is_true(QuestieDB.IsDoable(8961, false, true))
            end)

            it("rechecks eligibility before accepting one specific active blocker", function()
                GivenQuest(239, {preQuestSingle = {76}, exclusiveTo = {11, 12}})
                activeQuests[11] = true
                assert.is_false(QuestieDB.IsDoable(239, false, true, 11))
                Questie.db.char.complete[76] = true
                assert.is_false(QuestieDB.IsDoable(239, false, true))
                assert.is_true(QuestieDB.IsDoable(239, false, true, 11))
                activeQuests[12] = true
                assert.is_false(QuestieDB.IsDoable(239, false, true, 11))
                activeQuests[12] = nil
                Questie.db.char.complete[11] = true
                assert.is_false(QuestieDB.IsDoable(239, false, true, 11))
            end)

            it("keeps eligibility checks when ignoring manually hidden quests", function()
                GivenQuest(8961, {name = "Test quest", preQuestSingle = {8963}})
                Questie.db.char.hidden[8961] = true

                assert.is_false(QuestieDB.IsDoable(8961, false, true))

                Questie.db.char.complete[8963] = true
                assert.is_true(QuestieDB.IsDoable(8961, false, true))
            end)

            it("should not be doable once the player's alternative to its next quest is completed", function()
                Questie.db.char.complete[8963] = true

                assert.is_false(QuestieDB.IsDoable(8961))
            end)

            it("should not be doable while the player's alternative to its next quest is active", function()
                activeQuests[8963] = true

                assert.is_false(QuestieDB.IsDoable(8961))
            end)
        end)

        describe("GetQuestIDFromName", function()
            local NPC_GUID = "Creature-0-0-0-0-100-0000000000"

            before_each(function()
                QuestieLoader:ImportModule("DailyQuests").ShouldBeHidden = function() return false end
                QuestieLoader:ImportModule("ActiveQuests").Get = function(questId) return activeQuests[questId] end
                QuestieDB.QueryNPCSingle = function() return {8961} end
            end)

            it("should resolve a manually hidden quest offered by the quest giver", function()
                Questie.db.char.hidden[8961] = true

                assert.are.equal(8961, QuestieDB.GetQuestIDFromName("Three Kings of Flame", NPC_GUID, true))
            end)

            it("should resolve a manually hidden quest which is active", function()
                Questie.db.char.hidden[8961] = true
                activeQuests[8961] = true

                assert.are.equal(8961, QuestieDB.GetQuestIDFromName("Three Kings of Flame", NPC_GUID, false))
            end)

            it("should not resolve a completed quest", function()
                Questie.db.char.complete[8961] = true

                assert.are.equal(0, QuestieDB.GetQuestIDFromName("Three Kings of Flame", NPC_GUID, true))
            end)
        end)

        describe("IsDoableVerbose", function()
            local originalIsOnQuest, originalUnitLevel, originalGlobalDb

            before_each(function()
                originalIsOnQuest, originalUnitLevel, originalGlobalDb = _G.C_QuestLog.IsOnQuest, _G.UnitLevel, Questie.db.global
                _G.C_QuestLog.IsOnQuest = function() return false end
                _G.UnitLevel = function() return 60 end
                Questie.db.global = {unavailableQuestsDeterminedByTalking = {[GetRealmName()] = {}}}
                QuestieLoader:ImportModule("DailyQuests").ShouldBeHidden = function() return false end
                local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
                QuestieQuestBlacklist.AQWarEffortQuests = {}
                QuestieQuestBlacklist.InvasionQuests, QuestieQuestBlacklist.WotlkInvasionQuests = {}, {}
            end)

            after_each(function()
                _G.C_QuestLog.IsOnQuest, _G.UnitLevel, Questie.db.global = originalIsOnQuest, originalUnitLevel, originalGlobalDb
            end)

            describe("invasion quests", function()
                local ContentPhases, originalIsActive, hiddenQuests, QuestieEvent, originalIsEventQuest

                before_each(function()
                    dofile("Database/Corrections/ContentPhases/ContentPhases.lua")
                    ContentPhases = QuestieLoader:ImportModule("ContentPhases")
                    originalIsActive = ContentPhases.IsInvasionActiveForCurrentFlavor
                    -- Inactive invasion quests are in the automatic blacklist
                    hiddenQuests = QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests
                    hiddenQuests[1] = true
                    QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
                    originalIsEventQuest = QuestieEvent.IsEventQuest
                    QuestieEvent.IsEventQuest = function() return false end
                end)

                after_each(function()
                    ContentPhases.IsInvasionActiveForCurrentFlavor = originalIsActive
                    hiddenQuests[1] = nil
                    QuestieEvent.IsEventQuest = originalIsEventQuest
                end)

                for _, listName in ipairs({"InvasionQuests", "WotlkInvasionQuests"}) do
                    it("should give the event as inactive for a quest of " .. listName .. " while the invasion is inactive", function()
                        GivenQuest(1, {name = "Invasion"})
                        QuestieLoader:ImportModule("QuestieQuestBlacklist")[listName] = {[1] = true}
                        ContentPhases.IsInvasionActiveForCurrentFlavor = function() return false end

                        local _, _, returnReason = QuestieDB.IsDoableVerbose(1, true, true)

                        assert.are.equal(QuestieDB.DoableStates.EVENT_INACTIVE, returnReason)
                    end)
                end

                it("should not give the event as inactive while the invasion is active", function()
                    GivenQuest(1, {name = "Invasion"})
                    QuestieLoader:ImportModule("QuestieQuestBlacklist").InvasionQuests = {[1] = true}
                    ContentPhases.IsInvasionActiveForCurrentFlavor = function() return true end

                    local _, _, returnReason = QuestieDB.IsDoableVerbose(1, true, true)

                    assert.are.equal(QuestieDB.DoableStates.BLACKLISTED, returnReason)
                end)
            end)

            it("should give the later quest as the reason once the player's alternative is completed", function()
                Questie.db.char.complete[8963] = true

                local _, _, returnReason = QuestieDB.IsDoableVerbose(8961, true, true)

                assert.are.equal(QuestieDB.DoableStates.NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED, returnReason)
            end)

            describe("the requirements", function()
                local spellKnown

                before_each(function()
                    spellKnown = true
                    QuestieLoader:ImportModule("QuestieCompat").IsSpellKnown = function() return spellKnown end
                end)

                ---@param requirements QuestieDB.Requirement[]
                ---@return table<string, QuestieDB.Requirement> requirements By their field
                local function ByField(requirements)
                    local byField = {}
                    for _, requirement in ipairs(requirements) do byField[requirement.field] = requirement end
                    return byField
                end

                it("should be every one the quest has, with whether the player meets it", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62, requiredMaxLevel = 70, requiredClasses = HUNTER,
                        requiredSpell = -3365})

                    local _, _, _, requirements = QuestieDB.IsDoableVerbose(1, true, true, true)

                    assert.are_same({
                        requiredClasses = {field = "requiredClasses", value = HUNTER, isMet = false},
                        requiredMaxLevel = {field = "requiredMaxLevel", value = 70, isMet = true},
                        requiredLevel = {field = "requiredLevel", value = 62, isMet = false},
                        requiredSpell = {field = "requiredSpell", value = -3365, isMet = false},
                    }, ByField(requirements))
                end)

                -- Also when a requirement after it isn't met either
                it("should leave the text and the reason those of the first requirement that isn't met", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62, requiredClasses = HUNTER})

                    for _, withRequirements in ipairs({false, true}) do
                        local text, isUnavailable, reason = QuestieDB.IsDoableVerbose(1, true, true, withRequirements)

                        assert.are_same({"Unavailable: Class requirement", true, QuestieDB.DoableStates.WRONG_CLASS},
                            {text, isUnavailable, reason})
                    end
                end)

                it("should all be met for a quest the player can do", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 60, requiredClasses = DRUID})

                    local text, _, reason, requirements = QuestieDB.IsDoableVerbose(1, true, true, true)

                    assert.are_same({"Available", QuestieDB.DoableStates.AVAILABLE}, {text, reason})
                    assert.is_true(ByField(requirements).requiredLevel.isMet)
                    assert.is_true(ByField(requirements).requiredClasses.isMet)
                end)

                it("should still be listed when the quest can't be done for another reason, like its next quest", function()
                    GivenQuest(8961, {name = "Three Kings of Flame", nextQuestInChain = 8962, requiredLevel = 60})
                    -- The Druid's alternative to 8962, which GetNextQuestInChain gives
                    Questie.db.char.complete[8963] = true

                    local _, _, reason, requirements = QuestieDB.IsDoableVerbose(8961, true, true, true)

                    assert.are.equal(QuestieDB.DoableStates.NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED, reason)
                    assert.are_same({{field = "requiredLevel", value = 60, isMet = true}}, requirements)
                end)

                -- Only the details of a quest show them. Many quests are checked without them, which stop at what decides.
                it("should only be listed when they are asked for", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62})

                    local _, _, _, requirements = QuestieDB.IsDoableVerbose(1, true, true)

                    assert.is_nil(requirements)
                end)

                it("should not be checked further once the first one decides, unless they are asked for", function()
                    GivenQuest(1, {name = "Requirements", requiredClasses = HUNTER, requiredSpell = 3365})
                    local spellChecks = 0
                    QuestieLoader:ImportModule("QuestieCompat").IsSpellKnown = function() spellChecks = spellChecks + 1 end

                    QuestieDB.IsDoableVerbose(1, true, true)
                    assert.are.equal(0, spellChecks)

                    QuestieDB.IsDoableVerbose(1, true, true, true)
                    assert.are.equal(1, spellChecks)
                end)

                -- Like before, as nothing decides without a text
                it("should leave a quest available without a text, also with a requirement that isn't met", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62})

                    local text, isUnavailable, reason, requirements = QuestieDB.IsDoableVerbose(1, false, false, true)

                    assert.are_same({"", false, QuestieDB.DoableStates.AVAILABLE}, {text, isUnavailable, reason})
                    assert.is_false(requirements[1].isMet)
                end)

                it("should leave a child quest available while its parent is active, also with a requirement after it that isn't met", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62})
                    QuestieDB.activeChildQuests[1] = true

                    local _, _, reason = QuestieDB.IsDoableVerbose(1, true, true)
                    QuestieDB.activeChildQuests[1] = nil

                    assert.are.equal(QuestieDB.DoableStates.PARENT_ACTIVE, reason)
                end)

                it("should give the verbose text of the first requirement that isn't met", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62, requiredClasses = HUNTER})

                    assert.are.equal("Class requirement not fulfilled for quest 1", QuestieDB.IsDoableVerbose(1, true, false))
                end)

                -- Like those the quest details show
                it("should also be listed for a quest that is completed, which stays the reason", function()
                    GivenQuest(1, {name = "Requirements", requiredLevel = 62})
                    Questie.db.char.complete[1] = true

                    local _, _, reason, requirements = QuestieDB.IsDoableVerbose(1, true, true, true)

                    assert.are.equal(QuestieDB.DoableStates.COMPLETED, reason)
                    assert.are_same({{field = "requiredLevel", value = 62, isMet = false}}, requirements)
                end)
            end)
        end)
    end)
end)
