dofile("setupTests.lua")

describe("QuestieQuestPrivates", function()
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieQuestPrivate
    local _QuestieQuest

    before_each(function()
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieLoader:ImportModule("QuestieCorrections").questNPCBlacklist = {}
        QuestieLoader:ImportModule("NpcReputationFactions").GetFactionId = function() return nil end
        QuestieLoader:ImportModule("QuestieReputation").CanAttackFaction = function() return true end
        dofile("Modules/Quest/QuestieQuestPrivates.lua")
        _QuestieQuest = QuestieLoader:ImportModule("QuestieQuest").private
    end)

    describe("monster", function()
        local PATROL = {[12] = {{{10, 10}, {20, 20}}}}

        ---@param rank number
        ---@return SpawnListNPC
        local function MonsterOfRank(rank)
            local npc = {name = "Gruff Swiftbite", spawns = {[12] = {{30, 40}}}, rank = rank, waypoints = PATROL}
            QuestieDB.QueryNPCSingle = function(_, key) return npc[key] end
            return _QuestieQuest.objectiveSpawnListCallTable.monster(100, {Description = "Gruff Swiftbite slain"})[100]
        end

        it("should keep the patrol of a rare or a rare elite and mark it rare, for map drawing to decide", function()
            for _, rank in ipairs({4, 2}) do
                local monster = MonsterOfRank(rank)
                assert.are.equal(PATROL, monster.Waypoints, "rank " .. rank)
                assert.is_true(monster.IsRare, "rank " .. rank)
            end
        end)

        it("should not mark an elite or a boss rare", function()
            for _, rank in ipairs({1, 3}) do
                local monster = MonsterOfRank(rank)
                assert.are.equal(PATROL, monster.Waypoints, "rank " .. rank)
                assert.is_nil(monster.IsRare, "rank " .. rank)
            end
        end)

        it("should mark a rare dropping an objective's item rare", function()
            QuestieDB.GetItem = function() return {Id = 10, Sources = {{Type = "monster", Id = 100}}} end
            MonsterOfRank(4)

            local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(10, {Description = "Gruff's Pelt"})

            assert.is_true(spawnList[100].IsRare)
        end)
    end)

    describe("item", function()
        it("should mark monsters dropping the item hostile, and vendors selling it and objects holding it not", function()
            QuestieDB.GetItem = function()
                return {Id = 10, Sources = {{Type = "monster", Id = 1}, {Type = "monster", Id = 3, Vendor = true}, {Type = "object", Id = 2}}}
            end
            QuestieDB.QueryNPCSingle = function(_, key) return key == "name" and "Kobold" or nil end
            QuestieDB.QueryObjectSingle = function(_, key) return key == "name" and "Crate" or nil end

            local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(10, {Description = "Candles"})

            assert.is_true(spawnList[1].Hostile)
            assert.is_nil(spawnList[3].Hostile)
            assert.is_nil(spawnList[2].Hostile)
        end)

        it("should not mark a vendor hostile that is also listed as dropping the item", function()
            QuestieDB.GetItem = function() return {Id = 10, Sources = {{Type = "monster", Id = 1}, {Type = "monster", Id = 1, Vendor = true}}} end
            QuestieDB.QueryNPCSingle = function(_, key) return key == "name" and "Innkeeper" or nil end

            local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(10, {Description = "Malt"})

            assert.is_nil(spawnList[1].Hostile)
        end)

        it("should keep a creature and an object with the same ID as separate sources", function()
            QuestieDB.GetItem = function()
                return {Id = 10, Sources = {{Type = "monster", Id = 5}, {Type = "object", Id = 5}}}
            end
            QuestieDB.QueryNPCSingle = function(_, key) return key == "name" and "Kobold" or nil end
            QuestieDB.QueryObjectSingle = function(_, key) return key == "name" and "Crate" or nil end

            local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(10, {Description = "Candles"})

            local sources = {}
            for _, source in pairs(spawnList) do
                sources[source.TooltipKey] = source
            end
            assert.is_not_nil(sources.m_5)
            assert.is_not_nil(sources.o_5)
            assert.are_same("Kobold", sources.m_5.Name)
            assert.are_same(Questie.ICON_TYPE_LOOT, sources.m_5.Icon)
            assert.are_same("Crate", sources.o_5.Name)
            assert.are_same(Questie.ICON_TYPE_OBJECT, sources.o_5.Icon)
        end)
    end)

    describe("NPCs of a reputation faction", function()
        ---@type QuestieReputation
        local QuestieReputation

        local GELKIS = 92
        local MAGRAM = 93

        local GELKIS_OUTRUNNER, KHAN_SHAKA, GELKIS_CAPTIVE = 4646, 5602, 253431
        local MAGRAM_SCOUT = 4638
        local KOLKAR_CENTAUR, OUTCAST_NECROMANCER = 4632, 11559

        local CENTAUR_EAR = 6067
        local centaurEar
        ---@type table<FactionId, true> @The factions the player cannot attack
        local unattackableFactions

        ---@param spawnList table<number|string, SpawnListItem>
        ---@return number[] @The IDs of the spawn list's NPCs, ascending
        local function _GetNpcIds(spawnList)
            local npcIds = {}
            for _, spawn in pairs(spawnList) do
                if spawn.TooltipKey == "m_" .. spawn.Id then
                    npcIds[#npcIds + 1] = spawn.Id
                end
            end
            table.sort(npcIds)
            return npcIds
        end

        before_each(function()
            local factionByNpcId = {
                [GELKIS_OUTRUNNER] = GELKIS, [KHAN_SHAKA] = GELKIS, [GELKIS_CAPTIVE] = GELKIS, [MAGRAM_SCOUT] = MAGRAM,
            }
            QuestieLoader:ImportModule("NpcReputationFactions").GetFactionId = function(npcId) return factionByNpcId[npcId] end
            unattackableFactions = {}
            QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
            QuestieReputation.CanAttackFaction = spy.new(function(factionId) return (not unattackableFactions[factionId]) end)

            centaurEar = {Id = CENTAUR_EAR, Sources = {
                {Type = "monster", Id = GELKIS_OUTRUNNER},
                {Type = "monster", Id = KHAN_SHAKA},
                {Type = "monster", Id = MAGRAM_SCOUT},
                {Type = "monster", Id = KOLKAR_CENTAUR},
                {Type = "monster", Id = OUTCAST_NECROMANCER},
            }}
            QuestieDB.GetItem = function() return centaurEar end
            QuestieDB.QueryNPCSingle = function(npcId, key) return key == "name" and ("NPC " .. npcId) or nil end
            QuestieDB.QueryObjectSingle = function(objectId, key) return key == "name" and ("Object " .. objectId) or nil end
        end)

        describe("item", function()
            it("should leave out the Gelkis centaurs while the player cannot attack the Gelkis", function()
                unattackableFactions = {[GELKIS] = true}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.are_same({KOLKAR_CENTAUR, MAGRAM_SCOUT, OUTCAST_NECROMANCER}, _GetNpcIds(spawnList))
            end)

            it("should leave out the Magram centaurs while the player cannot attack the Magram", function()
                unattackableFactions = {[MAGRAM] = true}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.are_same({KOLKAR_CENTAUR, GELKIS_OUTRUNNER, KHAN_SHAKA, OUTCAST_NECROMANCER}, _GetNpcIds(spawnList))
            end)

            -- Neutral with a clan, at war with it or not having discovered it: all of that is CanAttackFaction's to tell
            it("should keep all centaurs while the player can attack both clans", function()
                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.are_same({KOLKAR_CENTAUR, MAGRAM_SCOUT, GELKIS_OUTRUNNER, KHAN_SHAKA, OUTCAST_NECROMANCER}, _GetNpcIds(spawnList))
                assert.spy(QuestieReputation.CanAttackFaction).was.called_with(GELKIS)
                assert.spy(QuestieReputation.CanAttackFaction).was.called_with(MAGRAM)
            end)

            it("should not ask about the reputation for an item no NPC of a reputation faction drops", function()
                centaurEar.Sources = {
                    {Type = "monster", Id = KOLKAR_CENTAUR},
                    {Type = "monster", Id = GELKIS_OUTRUNNER, Vendor = true},
                    {Type = "object", Id = GELKIS_OUTRUNNER},
                }

                _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.spy(QuestieReputation.CanAttackFaction).was.not_called()
            end)

            it("should keep the NPCs the player cannot attack when the item has no other source", function()
                unattackableFactions = {[GELKIS] = true}
                centaurEar.Sources = {{Type = "monster", Id = GELKIS_OUTRUNNER}, {Type = "monster", Id = KHAN_SHAKA}}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.are_same({GELKIS_OUTRUNNER, KHAN_SHAKA}, _GetNpcIds(spawnList))
            end)

            it("should keep vendors and objects, also when they are the only other sources", function()
                unattackableFactions = {[GELKIS] = true}
                centaurEar.Sources = {
                    {Type = "monster", Id = GELKIS_OUTRUNNER},
                    {Type = "monster", Id = 3, Vendor = true},
                    {Type = "object", Id = 2},
                }

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.is_nil(spawnList[GELKIS_OUTRUNNER])
                assert.are_same("m_3", spawnList[3].TooltipKey)
                assert.are_same("o_2", spawnList[2].TooltipKey)
            end)

            it("should keep an NPC of the faction which sells the item", function()
                unattackableFactions = {[GELKIS] = true}
                centaurEar.Sources = {
                    {Type = "monster", Id = GELKIS_OUTRUNNER},
                    {Type = "monster", Id = GELKIS_OUTRUNNER, Vendor = true},
                    {Type = "monster", Id = KHAN_SHAKA},
                }

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.are_same({GELKIS_OUTRUNNER}, _GetNpcIds(spawnList))
                assert.is_nil(spawnList[GELKIS_OUTRUNNER].Hostile)
            end)

            it("should not change the sources of the item, which is cached", function()
                unattackableFactions = {[GELKIS] = true}
                local sources = centaurEar.Sources

                _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

                assert.are_equal(sources, centaurEar.Sources)
                assert.are_equal(5, #centaurEar.Sources)

                unattackableFactions = {}
                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})
                assert.are_equal(5, #_GetNpcIds(spawnList))
            end)

            it("should keep all sources for the objective of a party member", function()
                unattackableFactions = {[GELKIS] = true}

                local objective = {Description = "Centaur Ear", IsPartyObjective = true}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, objective)

                assert.are_equal(5, #_GetNpcIds(spawnList))
            end)

            -- QuestiePartyObjectives draws the spawn list of a special objective for party members as well
            it("should keep all sources for a special objective", function()
                unattackableFactions = {[GELKIS] = true}

                local objective = {Type = "item", Id = CENTAUR_EAR, Description = "Centaur Ear", isSpecial = true}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, objective)

                assert.are_same({KOLKAR_CENTAUR, MAGRAM_SCOUT, GELKIS_OUTRUNNER, KHAN_SHAKA, OUTCAST_NECROMANCER}, _GetNpcIds(spawnList))
            end)
        end)

        describe("spell", function()
            it("should leave out the NPCs the player cannot attack for the item of the spell", function()
                unattackableFactions = {[GELKIS] = true}

                local objectiveData = {Type = "spell", ItemSourceId = CENTAUR_EAR}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.spell(1, {Description = "Ear cut"}, objectiveData)

                assert.are_same({KOLKAR_CENTAUR, MAGRAM_SCOUT, OUTCAST_NECROMANCER}, _GetNpcIds(spawnList))
            end)
        end)

        describe("monster", function()
            it("should keep an NPC the player cannot attack: it is talked to, escorted or rescued", function()
                unattackableFactions = {[GELKIS] = true}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.monster(GELKIS_CAPTIVE, {Description = "Gelkis Captive"})

                assert.are_same({GELKIS_CAPTIVE}, _GetNpcIds(spawnList))
            end)
        end)

        describe("killcredit", function()
            it("should keep the NPCs the player cannot attack", function()
                unattackableFactions = {[GELKIS] = true}

                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.killcredit(nil, {Description = "Gelkis freed"},
                    {IdList = {GELKIS_CAPTIVE, GELKIS_OUTRUNNER}})

                assert.are_same({GELKIS_OUTRUNNER, GELKIS_CAPTIVE}, _GetNpcIds(spawnList))
            end)
        end)

        describe("IsLootedFromFactions", function()
            it("should be true for an item objective NPCs of one of the factions drop", function()
                assert.is_true(_QuestieQuest.IsLootedFromFactions({Id = CENTAUR_EAR}, {Type = "item"}, {[GELKIS] = true}))
                assert.is_true(_QuestieQuest.IsLootedFromFactions({Id = CENTAUR_EAR}, {Type = "item"}, {[529] = true, [MAGRAM] = true}))
            end)

            it("should be true for an objective without objective data, which is its own", function()
                local objective = {Type = "item", Id = CENTAUR_EAR}

                assert.is_true(_QuestieQuest.IsLootedFromFactions(objective, objective, {[GELKIS] = true}))
            end)

            it("should be true for a spell objective whose item NPCs of one of the factions drop", function()
                local objectiveData = {Type = "spell", ItemSourceId = CENTAUR_EAR}

                assert.is_true(_QuestieQuest.IsLootedFromFactions({Id = 1}, objectiveData, {[GELKIS] = true}))
            end)

            it("should be false when only NPCs of other factions or of no faction drop the item", function()
                centaurEar.Sources = {{Type = "monster", Id = GELKIS_OUTRUNNER}, {Type = "monster", Id = KOLKAR_CENTAUR}}

                assert.is_false(_QuestieQuest.IsLootedFromFactions({Id = CENTAUR_EAR}, {Type = "item"}, {[MAGRAM] = true}))
                assert.is_false(_QuestieQuest.IsLootedFromFactions({Id = CENTAUR_EAR}, {Type = "item"}, {[529] = true}))
            end)

            it("should be false for an NPC of the faction which only sells the item, and for objects", function()
                centaurEar.Sources = {{Type = "monster", Id = GELKIS_OUTRUNNER, Vendor = true}, {Type = "object", Id = GELKIS_OUTRUNNER}}

                assert.is_false(_QuestieQuest.IsLootedFromFactions({Id = CENTAUR_EAR}, {Type = "item"}, {[GELKIS] = true}))
            end)

            it("should be false for an objective no item is looted for", function()
                for _, objectiveType in pairs({"monster", "killcredit", "object", "event"}) do
                    local isLooted = _QuestieQuest.IsLootedFromFactions({Id = GELKIS_CAPTIVE}, {Type = objectiveType}, {[GELKIS] = true})

                    assert.is_false(isLooted, objectiveType)
                end
            end)

            it("should be false for an item the database lacks", function()
                QuestieDB.GetItem = function() return nil end

                assert.is_false(_QuestieQuest.IsLootedFromFactions({Id = CENTAUR_EAR}, {Type = "item"}, {[GELKIS] = true}))
            end)
        end)

        describe("ResetSpawnListsLootedFromFactions", function()
            local KOLKAR_PELT = 10
            local quest, earObjective, killObjective, peltObjective, requiredSourceItem

            before_each(function()
                QuestieDB.GetItem = function(_, itemId)
                    if itemId == CENTAUR_EAR then
                        return centaurEar
                    end
                    return {Id = itemId, Sources = {{Type = "monster", Id = KOLKAR_CENTAUR}}}
                end
                -- Shaped as QuestieQuest:PopulateQuestLogInfo leaves a logged quest
                earObjective = {Index = 1, Id = CENTAUR_EAR, questId = 1366, spawnList = {[KOLKAR_CENTAUR] = {}, [MAGRAM_SCOUT] = {}}}
                killObjective = {Index = 2, Id = GELKIS_OUTRUNNER, questId = 1366, spawnList = {[GELKIS_OUTRUNNER] = {}}}
                peltObjective = {Index = 3, Id = KOLKAR_PELT, questId = 1366, spawnList = {[KOLKAR_CENTAUR] = {}}}
                -- A required source item: listed by its item ID, with the index of a special objective and no objective data
                requiredSourceItem = {
                    Type = "item", Id = CENTAUR_EAR, questId = 1366, isSpecial = true, Index = 64 + CENTAUR_EAR,
                    spawnList = {[KOLKAR_CENTAUR] = {}},
                }
                quest = {
                    Id = 1366,
                    ObjectiveData = {
                        {Type = "item", Id = CENTAUR_EAR}, {Type = "monster", Id = GELKIS_OUTRUNNER}, {Type = "item", Id = KOLKAR_PELT},
                    },
                    Objectives = {earObjective, killObjective, peltObjective},
                    SpecialObjectives = {[CENTAUR_EAR] = requiredSourceItem},
                }
            end)

            it("should empty the spawn lists of the objectives NPCs of the faction drop the item of, and of no other", function()
                local killSpawnList, peltSpawnList = killObjective.spawnList, peltObjective.spawnList

                assert.is_true(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true}))

                assert.are_same({}, earObjective.spawnList)
                assert.are_equal(killSpawnList, killObjective.spawnList)
                assert.are_equal(peltSpawnList, peltObjective.spawnList)
            end)

            it("should empty the spawn list of an objective without objective data, which is its own", function()
                -- As QuestieQuest:CheckQuestSourceItem makes it for a missing source item
                local sourceItemObjective = {Type = "item", Id = CENTAUR_EAR, questId = 1366, spawnList = {[KOLKAR_CENTAUR] = {}}}
                quest.ObjectiveData = {}
                quest.Objectives = {sourceItemObjective}

                assert.is_true(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[MAGRAM] = true}))

                assert.are_same({}, sourceItemObjective.spawnList)
            end)

            -- item() keeps all sources for a special objective, so nothing is to build again
            it("should leave the special objectives alone", function()
                local specialSpawnList = requiredSourceItem.spawnList
                requiredSourceItem.Icon, requiredSourceItem.hasIconOfSpawn = Questie.ICON_TYPE_OBJECT, true

                _QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true})

                assert.are_equal(specialSpawnList, requiredSourceItem.spawnList)
                assert.are_equal(Questie.ICON_TYPE_OBJECT, requiredSourceItem.Icon)
                assert.is_true(requiredSourceItem.hasIconOfSpawn)
            end)

            it("should leave a quest alone when NPCs of the faction only drop the item of a special objective", function()
                quest.Objectives = {killObjective, peltObjective}

                assert.is_false(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true}))
            end)

            it("should leave a quest alone no NPC of the factions drops an item for", function()
                local earSpawnList = earObjective.spawnList

                assert.is_false(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[529] = true}))

                assert.are_equal(earSpawnList, earObjective.spawnList)
            end)

            it("should leave a quest alone whose objectives are not populated yet", function()
                quest.Objectives = {}
                quest.SpecialObjectives = {}

                assert.is_false(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true}))
            end)

            -- Drawing an objective without an icon gives it the icon of its first spawn, which item() prefers for each source
            it("should forget the icon an objective took over from its first spawn", function()
                earObjective.Icon, earObjective.hasIconOfSpawn = Questie.ICON_TYPE_LOOT, true
                peltObjective.Icon, peltObjective.hasIconOfSpawn = Questie.ICON_TYPE_LOOT, true

                _QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true})

                assert.is_nil(earObjective.Icon)
                assert.is_nil(earObjective.hasIconOfSpawn)
                -- Its spawn list stays, and so does its icon
                assert.are_equal(Questie.ICON_TYPE_LOOT, peltObjective.Icon)
            end)

            it("should keep the icon a correction gave an objective", function()
                earObjective.Icon = Questie.ICON_TYPE_EVENT

                _QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true})

                assert.are_equal(Questie.ICON_TYPE_EVENT, earObjective.Icon)
            end)

            it("should give objects and NPCs their own icon again when the spawn list is built again", function()
                centaurEar.Sources = {
                    {Type = "object", Id = 2}, {Type = "monster", Id = GELKIS_OUTRUNNER}, {Type = "monster", Id = KOLKAR_CENTAUR},
                }
                earObjective.Description = "Centaur Ear"
                -- As QuestieQuest draws it: the object came first
                earObjective.Icon, earObjective.hasIconOfSpawn = Questie.ICON_TYPE_OBJECT, true

                _QuestieQuest.ResetSpawnListsLootedFromFactions(quest, {[GELKIS] = true})
                local spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, earObjective)

                assert.are_equal(Questie.ICON_TYPE_OBJECT, spawnList[2].Icon)
                assert.are_equal(Questie.ICON_TYPE_LOOT, spawnList[GELKIS_OUTRUNNER].Icon)
                assert.are_equal(Questie.ICON_TYPE_LOOT, spawnList[KOLKAR_CENTAUR].Icon)
            end)
        end)
    end)
end)

-- Not in cli/integrationTests: no issue names it, and it is about item() of this file. The modules deciding which NPCs an
-- item objective shows are all real here, on the shared QuestieDB mock: a faction ID the mock or NpcReputationFactions
-- lacks, or a module disagreeing with another about the reputation, fails this test and none of the stubbed ones above.
describe("QuestieQuestPrivates with the real reputation modules", function()
    ---@type QuestieQuestPrivate
    local _QuestieQuest
    ---@type QuestieReputation
    local QuestieReputation

    local GELKIS = 92
    local FRIENDLY = 5

    local KOLKAR_CENTAUR, MAGRAM_SCOUT, GELKIS_OUTRUNNER, KHAN_SHAKA, GELKIS_GUARDIAN = 4632, 4638, 4646, 5602, 255561
    local CENTAUR_EAR = 6067

    local ALL_NPCS = {KOLKAR_CENTAUR, MAGRAM_SCOUT, GELKIS_OUTRUNNER, KHAN_SHAKA, GELKIS_GUARDIAN}

    ---@type QuestieDB
    local QuestieDB
    local originalCReputation, originalGetFactionInfoByID
    local isAtWarWithGelkis

    ---@param spawnList table<number|string, SpawnListItem>
    ---@return number[] @The IDs of the spawn list's NPCs, ascending
    local function _GetNpcIds(spawnList)
        local npcIds = {}
        for _, spawn in pairs(spawnList) do
            npcIds[#npcIds + 1] = spawn.Id
        end
        table.sort(npcIds)
        return npcIds
    end

    before_each(function()
        -- Fresh modules: the tests above leave their stubs on them
        dofile("setupTests.lua")
        local mock = dofile("test/QuestieDBMock.lua")()
        QuestieLoader:ImportModule("Expansions").Current = QuestieLoader:ImportModule("Expansions").Era
        QuestieLoader:ImportModule("QuestieCorrections").questNPCBlacklist = {}
        QuestieLoader:ImportModule("QuestieCorrections").questItemBlacklist = {}

        originalCReputation, originalGetFactionInfoByID = _G.C_Reputation, _G.GetFactionInfoByID
        _G.C_Reputation = nil
        isAtWarWithGelkis = false
        -- The Magram are not discovered
        _G.GetFactionInfoByID = function(factionId)
            if factionId == GELKIS then
                return "Gelkis Clan Centaur", "", FRIENDLY, 3000, 9000, 3500, isAtWarWithGelkis, true, false
            end
            return nil
        end

        dofile("Database/QuestieDB.lua")
        dofile("Database/Corrections/NpcReputationFactions.lua")
        dofile("Modules/QuestieReputation.lua")
        dofile("Modules/Quest/QuestieQuestPrivates.lua")
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
        _QuestieQuest = QuestieLoader:ImportModule("QuestieQuest").private

        for _, npcId in pairs(ALL_NPCS) do
            mock.SetBaseRow("Npc", npcId, {
                [QuestieDB.npcKeys.name] = "NPC " .. npcId,
                [QuestieDB.npcKeys.spawns] = {[405] = {{50, 50}}},
            })
        end
        mock.SetBaseRow("Item", CENTAUR_EAR, {
            [QuestieDB.itemKeys.name] = "Centaur Ear",
            [QuestieDB.itemKeys.npcDrops] = ALL_NPCS,
        })
    end)

    after_each(function()
        _G.C_Reputation, _G.GetFactionInfoByID = originalCReputation, originalGetFactionInfoByID
    end)

    it("should show the centaurs of a clan for an item objective only while the player can attack them", function()
        local objective = {Index = 1, Id = CENTAUR_EAR, questId = 1366, Description = "Centaur Ear", spawnList = {}}
        local quest = {Id = 1366, ObjectiveData = {{Type = "item", Id = CENTAUR_EAR}}, Objectives = {objective}, SpecialObjectives = {}}

        -- Friendly with the Gelkis
        objective.spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, objective)

        assert.are_same({KOLKAR_CENTAUR, MAGRAM_SCOUT}, _GetNpcIds(objective.spawnList))
        assert.is_nil(QuestieReputation.UpdateAttackableFactions())

        -- The player sets the Gelkis "At War"
        isAtWarWithGelkis = true
        local attackabilityChanged = QuestieReputation.UpdateAttackableFactions()

        assert.are_same({[GELKIS] = true}, attackabilityChanged)
        assert.is_true(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, attackabilityChanged))
        assert.are_same({}, objective.spawnList)

        objective.spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, objective)

        assert.are_same(ALL_NPCS, _GetNpcIds(objective.spawnList))
    end)

    -- Their spawn lists stay on the cached quest, and QuestiePartyObjectives draws them for party members as they are
    describe("special objectives of QuestieDB.GetQuest", function()
        local QUEST_ID = 1366
        local EXTRA_OBJECTIVE_INDEX = 1

        ---@param questData table @The quest's database row
        ---@return Quest
        local function _GetQuest(questData)
            questData[QuestieDB.questKeys.name] = "Centaur Bounty"
            questData[QuestieDB.questKeys.startedBy] = {{100}}
            questData[QuestieDB.questKeys.finishedBy] = {{100}}
            QuestieDB.QueryQuest = function() return questData end
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}
            QuestieLoader:ImportModule("QuestieLib").GetEffectiveQuestLevel = function() return 33, 33 end
            return QuestieDB.GetQuest(QUEST_ID)
        end

        ---@return table @An extra objective of the quest database for the item
        local function _GetExtraObjective()
            return {nil, Questie.ICON_TYPE_LOOT, "Cut off the ears", 0, {{"item", CENTAUR_EAR}}}
        end

        ---The objective QuestiePartyObjectives draws a special objective with for the party members
        ---@param special QuestObjective
        ---@return table
        local function _GetPartyObjective(special)
            return {Id = special.Id, Type = special.Type, spawnList = special.spawnList or {}, IsPartyObjective = true}
        end

        -- The player is Friendly with the Gelkis in each of these, a party member may not be

        it("should keep all sources in the spawn list an extra objective is created with", function()
            local quest = _GetQuest({[QuestieDB.questKeys.extraObjectives] = {[EXTRA_OBJECTIVE_INDEX] = _GetExtraObjective()}})

            local partyObjective = _GetPartyObjective(quest.SpecialObjectives[EXTRA_OBJECTIVE_INDEX])

            assert.are_same(ALL_NPCS, _GetNpcIds(partyObjective.spawnList))
        end)

        it("should keep all sources in the spawn list the quest of the player builds for a required source item", function()
            local quest = _GetQuest({[QuestieDB.questKeys.requiredSourceItems] = {CENTAUR_EAR}})
            local special = quest.SpecialObjectives[CENTAUR_EAR]
            -- As QuestieQuest:PopulateObjective builds it: a special objective is its own objective data
            special.spawnList = _QuestieQuest.objectiveSpawnListCallTable[special.Type](special.Id, special, special)

            assert.are_same(ALL_NPCS, _GetNpcIds(special.spawnList))

            local partyObjective = _GetPartyObjective(special)

            assert.are_equal(special.spawnList, partyObjective.spawnList)
        end)

        it("should keep the spawn lists when the player can attack the faction again", function()
            local quest = _GetQuest({
                [QuestieDB.questKeys.requiredSourceItems] = {CENTAUR_EAR},
                [QuestieDB.questKeys.extraObjectives] = {[EXTRA_OBJECTIVE_INDEX] = _GetExtraObjective()},
            })
            local requiredSourceItem = quest.SpecialObjectives[CENTAUR_EAR]
            local extraObjective = quest.SpecialObjectives[EXTRA_OBJECTIVE_INDEX]
            requiredSourceItem.spawnList = _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, requiredSourceItem)
            local requiredSpawnList, extraSpawnList = requiredSourceItem.spawnList, extraObjective.spawnList
            -- Only a regular item objective asks about the reputation, here the one of another quest
            _QuestieQuest.objectiveSpawnListCallTable.item(CENTAUR_EAR, {Description = "Centaur Ear"})

            isAtWarWithGelkis = true
            local attackabilityChanged = QuestieReputation.UpdateAttackableFactions()

            assert.are_same({[GELKIS] = true}, attackabilityChanged)
            assert.is_false(_QuestieQuest.ResetSpawnListsLootedFromFactions(quest, attackabilityChanged))
            assert.are_equal(requiredSpawnList, requiredSourceItem.spawnList)
            assert.are_equal(extraSpawnList, extraObjective.spawnList)
        end)
    end)
end)
