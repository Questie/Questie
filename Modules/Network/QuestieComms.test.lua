dofile("setupTests.lua")

describe("QuestieComms", function()
    ---@type QuestieComms
    local QuestieComms
    ---@type QuestiePartyObjectives
    local QuestiePartyObjectives
    ---@type QuestieSerializer
    local QuestieSerializer
    local originalQuestieSerializerDeserialize

    local playerName = "OtherPlayer-FancyRealm"
    local isPlayerInGroup
    local currentTime

    local function groupQuestPacket(questId, objectiveId)
        return {
            id = questId,
            objectives = {
                {
                    id = objectiveId,
                    typ = "m",
                    fin = false,
                    ful = 0,
                    req = 1,
                },
            },
        }
    end

    local function groupQuestPacketV2(questId, objectiveId)
        return {
            questId,
            1,
            objectiveId,
            string.byte("m"),
            0,
            1,
        }
    end

    before_each(function()
        isPlayerInGroup = true
        currentTime = 1000
        _G.IsInRaid = function() return false end
        _G.UnitInParty = spy.new(function(name)
            return isPlayerInGroup and name == playerName
        end)
        _G.UnitInRaid = function() return false end
        _G.UnitName = function() return "LocalPlayer" end
        _G.GetTime = function() return currentTime end

        QuestiePartyObjectives = QuestieLoader:ImportModule("QuestiePartyObjectives")
        QuestiePartyObjectives.ScheduleUpdate = spy.new(function() end)
        QuestieSerializer = QuestieLoader:ImportModule("QuestieSerializer")
        originalQuestieSerializerDeserialize = QuestieSerializer.Deserialize

        dofile("Modules/Network/QuestieComms.lua")
        QuestieComms = QuestieLoader:ImportModule("QuestieComms")
        QuestieComms.remoteQuestLogs = {}
        QuestieComms.remotePlayerClasses = {}
        QuestieComms.remotePlayerEnabled = {}
        QuestieComms.data.RegisterTooltip = spy.new(function() end)
        QuestieComms.data.RemoveQuestFromPlayer = spy.new(function() end)
        QuestieComms.data.RemovePlayer = spy.new(function() end)
        QuestieComms.data.ResetAll = spy.new(function() end)
    end)

    after_each(function()
        QuestieSerializer.Deserialize = originalQuestieSerializerDeserialize
    end)

    it("keeps the full-log request off the shared message bus", function()
        local messages = {}
        Questie.RegisterComm = function() end
        Questie.RegisterMessage = function(_, name, callback) messages[name] = callback end
        QuestieComms:Initialize()

        assert.is_nil(messages.QC_ID_REQUEST_FULL_QUESTLIST)
        assert.is_function(messages.QC_ID_BROADCAST_QUEST_UPDATE)
        assert.is_function(messages.QC_ID_BROADCAST_QUEST_REMOVE)
    end)

    it("still sends packet 11 to the current group channel", function()
        local player = QuestieLoader:ImportModule("QuestiePlayer")
        QuestieLoader:ImportModule("QuestieLib").GetAddonVersionInfo = function() return 12, 21, 0 end
        local packet
        QuestieComms.private.Broadcast = function(_, data) packet = data end
        for group, channel in pairs({party = "PARTY", instance = "INSTANCE_CHAT", raid = "RAID"}) do
            player.GetGroupType = function() return group end
            QuestieComms.RequestQuestLog()
            assert.are_equal(11, packet.msgId)
            assert.are_equal(channel, packet.writeMode)
            assert.are_equal("NORMAL", packet.priority)
        end
    end)

    describe("remote group quests", function()
        it("should remove group-only data for a cross-realm player who left", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)
            isPlayerInGroup = false

            local changed = QuestieComms:PruneRemotePlayers()

            assert.is_true(changed)
            assert.is_nil(QuestieComms.remoteQuestLogs[42])
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.called_with(QuestieComms.data, 42, playerName)
            assert.spy(_G.UnitInParty).was.called_with(playerName)
            assert.is_false(QuestieComms:PruneRemotePlayers())
        end)

        it("should keep a tracked player who is still in the group", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)

            local changed = QuestieComms:PruneRemotePlayers()

            assert.is_false(changed)
            assert.are_equal(123, QuestieComms.remoteQuestLogs[42][playerName][1].id)
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.not_called()
        end)

        it("should not store a group packet from a player outside the group", function()
            isPlayerInGroup = false

            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)

            assert.is_nil(QuestieComms.remoteQuestLogs[42])
            assert.spy(QuestieComms.data.RegisterTooltip).was.not_called()
            assert.is_false(QuestieComms:PruneRemotePlayers())
        end)

        it("should remove all group snapshots on GROUP_LEFT", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(43, 456), playerName)

            QuestieComms:RemoveAllRemoteGroupPlayers()

            assert.is_nil(next(QuestieComms.remoteQuestLogs))
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.called_with(QuestieComms.data, 42, playerName)
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.called_with(QuestieComms.data, 43, playerName)
            assert.spy(QuestiePartyObjectives.ScheduleUpdate).was.called_with(QuestiePartyObjectives)
            assert.is_false(QuestieComms:PruneRemotePlayers())
        end)

        it("should parse but not store a V2 group packet from a departed player", function()
            isPlayerInGroup = false

            local offset = QuestieComms:InsertQuestDataPacketV2(
                groupQuestPacketV2(42, 123),
                playerName,
                1,
                false
            )

            assert.are_equal(7, offset)
            assert.is_nil(QuestieComms.remoteQuestLogs[42])
        end)

        it("should accumulate group quest-list blocks", function()
            QuestieComms.private.packets[12].read({
                playerName = playerName,
                {1, unpack(groupQuestPacketV2(42, 123))},
            })
            QuestieComms.private.packets[12].read({
                playerName = playerName,
                {1, unpack(groupQuestPacketV2(43, 456))},
            })

            assert.are_equal(123, QuestieComms.remoteQuestLogs[42][playerName][1].id)
            assert.are_equal(456, QuestieComms.remoteQuestLogs[43][playerName][1].id)
        end)

        it("should remove a quest and its tooltip keys when the group removes it", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)

            QuestieComms.private.packets[2].read({
                playerName = playerName,
                id = 42,
            })

            assert.is_nil(QuestieComms.remoteQuestLogs[42])
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.called_with(QuestieComms.data, 42, playerName)
        end)

        it("should keep a current member's data through the public removal API", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)

            QuestieComms:RemoveRemotePlayer(playerName)

            assert.are_equal(123, QuestieComms.remoteQuestLogs[42][playerName][1].id)
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.not_called()
            assert.is_false(QuestieComms:PruneRemotePlayers())
        end)

        it("should remove a departed player's data through the public removal API", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)
            isPlayerInGroup = false

            QuestieComms:RemoveRemotePlayer(playerName)

            assert.is_nil(QuestieComms.remoteQuestLogs[42])
            assert.spy(QuestieComms.data.RemoveQuestFromPlayer).was.called_with(QuestieComms.data, 42, playerName)
            assert.is_false(QuestieComms:PruneRemotePlayers())
        end)

        it("should reset remote quest data and the group registry", function()
            QuestieComms:InsertQuestDataPacket(groupQuestPacket(42, 123), playerName)

            QuestieComms:ResetAll()

            assert.is_nil(next(QuestieComms.remoteQuestLogs))
            assert.spy(QuestieComms.data.ResetAll).was.called_with(QuestieComms.data)

            isPlayerInGroup = false
            assert.is_false(QuestieComms:PruneRemotePlayers())
        end)
    end)

    describe("PopulateQuestDataPacket", function()
        it("should send a row the database has no objective data for with id 0", function()
            QuestieLoader:ImportModule("QuestieDB").GetQuest = function()
                return {Objectives = {[1] = {Id = 100}}}
            end
            QuestieLoader:ImportModule("QuestLogCache").GetQuestObjectives = function()
                return {
                    {type = "monster", numFulfilled = 2, numRequired = 5},
                    {type = "event", numFulfilled = 0, numRequired = 1},
                }
            end
            local packet = {}

            local offset, count = QuestieComms:PopulateQuestDataPacket(42, packet, 1)

            assert.are_same({42, 2, 100, string.byte("m"), 2, 5, 0, string.byte("e"), 0, 1}, packet)
            assert.are_same(11, offset)
            assert.are_same(2, count)
        end)
    end)

    describe("OnCommReceived_unsafe", function()
        it("should reject group transports from a player who already left", function()
            local deserializeCalls = 0
            QuestieSerializer.Deserialize = function()
                deserializeCalls = deserializeCalls + 1
                return {}
            end
            isPlayerInGroup = false

            for _, distribution in ipairs({"PARTY", "RAID", "INSTANCE_CHAT", "WHISPER"}) do
                QuestieComms.private:OnCommReceived_unsafe("payload", distribution, playerName)
            end

            assert.are_equal(0, deserializeCalls)
        end)

        it("should accept group transports from a current party member", function()
            local deserializeCalls = 0
            QuestieSerializer.Deserialize = function()
                deserializeCalls = deserializeCalls + 1
                return {}
            end

            for _, distribution in ipairs({"PARTY", "RAID", "INSTANCE_CHAT", "WHISPER"}) do
                QuestieComms.private:OnCommReceived_unsafe("payload", distribution, playerName)
            end

            assert.are_equal(4, deserializeCalls)
        end)

        it("should leave non-group transports unchanged", function()
            local deserializeCalls = 0
            QuestieSerializer.Deserialize = function()
                deserializeCalls = deserializeCalls + 1
                return {}
            end
            isPlayerInGroup = false

            for _, distribution in ipairs({"GUILD", "CHANNEL"}) do
                QuestieComms.private:OnCommReceived_unsafe("payload", distribution, playerName)
            end

            assert.are_equal(2, deserializeCalls)
        end)
    end)
end)
