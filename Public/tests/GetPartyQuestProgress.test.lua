dofile("setupTests.lua")

describe("Party quest snapshots", function()
    local api = Questie.API
    local comms, party, raid
    local member = "Mage-OtherRealm"

    before_each(function()
        party, raid = {[member] = true}, {}
        _G.IsInRaid = function() return next(raid) ~= nil end
        _G.UnitInRaid = function(name) return raid[name] end
        _G.UnitInParty = function(name) return party[name] end
        QuestieLoader:ImportModule("QuestiePartyObjectives").ScheduleUpdate = function() end
        dofile("Modules/Network/QuestieComms.lua")
        comms = QuestieLoader:ImportModule("QuestieComms")
        comms.data.RegisterTooltip = function() end
        dofile("Public/GetPartyQuestProgress.lua")
        api.isReady = true
    end)

    it("distinguishes startup from no reports and validates IDs only once ready", function()
        api.isReady = false
        assert.is_nil(api.GetPartyQuestProgress())
        assert.is_nil(api.GetPartyQuestLog())
        api.isReady = true
        assert.are_same({}, api.GetPartyQuestProgress(42))
        assert.are_same({}, api.GetPartyQuestLog())
        for _, invalid in ipairs({"42", 0, -1, 1.5, math.huge, 0 / 0}) do
            assert.has_error(function() api.GetPartyQuestProgress(invalid) end,
                "Questie.API.GetPartyQuestProgress: questId must be a positive integer")
        end
    end)

    it("keeps sparse indices and reported completion when combining full logs and updates", function()
        party.Healer = true
        comms:InsertQuestDataPacketV2({42, 1, 123, string.byte("m"), 4, 10}, member, 1, false)
        comms:InsertQuestDataPacket({id = 42, objectives = {
            [3] = {typ = "e", fin = false, ful = 0, req = 0},
        }}, "Healer")

        assert.are_same({
            [member] = {{fulfilled = 4, required = 10, finished = false}},
            Healer = {[3] = {fulfilled = 0, required = 0, finished = false}},
        }, api.GetPartyQuestProgress(42))
        assert.are_same({}, api.GetPartyQuestProgress(43))
    end)

    it("isolates edits at every level and leaves old snapshots unchanged on updates", function()
        comms:InsertQuestDataPacketV2({42, 1, 123, string.byte("m"), 4, 10}, member, 1, false)
        local edited = api.GetPartyQuestProgress(42)
        edited[member][1].fulfilled = 99
        edited[member][2] = {}
        edited[member] = nil
        local previous = api.GetPartyQuestProgress(42)
        assert.are_same({{fulfilled = 4, required = 10, finished = false}}, previous[member])

        comms:InsertQuestDataPacketV2({42, 1, 123, string.byte("m"), 10, 10}, member, 1, false)
        assert.is_true(api.GetPartyQuestProgress(42)[member][1].finished)
        assert.are_equal(4, previous[member][1].fulfilled)
    end)

    it("keeps unexpected nested values from peer messages out of snapshots", function()
        comms:InsertQuestDataPacket({id = 42, objectives = {
            [1] = {typ = "m", fin = {}, ful = {}, req = 10},
        }}, member)
        assert.are_same({{required = 10}}, api.GetPartyQuestProgress(42)[member])
    end)

    it("keeps empty reports from raid members and drops departed players before roster pruning", function()
        raid.Rogue = 2
        comms:InsertQuestDataPacket({id = 42, objectives = {}}, "Rogue")
        assert.are_same({Rogue = {}}, api.GetPartyQuestProgress(42))
        raid.Rogue = nil
        assert.are_same({}, api.GetPartyQuestProgress(42))
    end)

    describe("Questie.API.GetPartyQuestLog", function()
        it("lists quests reported only by peers and isolates the result from other snapshots", function()
            party.Healer = true
            comms:InsertQuestDataPacketV2({42, 1, 123, string.byte("m"), 4, 10}, member, 1, false)
            comms:InsertQuestDataPacket({id = 42, objectives = {}}, "Healer")
            comms:InsertQuestDataPacket({id = 77, objectives = {
                [3] = {typ = "e", fin = true, ful = 1, req = 1},
            }}, "Healer")

            local log = api.GetPartyQuestLog()
            assert.are_same({
                [42] = {[member] = {{fulfilled = 4, required = 10, finished = false}}, Healer = {}},
                [77] = {Healer = {[3] = {fulfilled = 1, required = 1, finished = true}}},
            }, log)
            log[42][member][1].fulfilled = 99
            log[77] = nil
            assert.are_equal(4, api.GetPartyQuestProgress(42)[member][1].fulfilled)
            assert.are_same(api.GetPartyQuestProgress(77), api.GetPartyQuestLog()[77])
        end)

        it("omits a departed member's quests but keeps other reports on shared quests", function()
            party.Healer = true
            comms:InsertQuestDataPacket({id = 42, objectives = {}}, member)
            comms:InsertQuestDataPacket({id = 42, objectives = {}}, "Healer")
            comms:InsertQuestDataPacket({id = 77, objectives = {}}, member)
            local before = api.GetPartyQuestLog()
            party[member] = nil
            assert.are_same({[42] = {Healer = {}}}, api.GetPartyQuestLog())
            assert.are_same({[member] = {}}, before[77])
        end)

        it("only exposes quest IDs that the single-quest query accepts", function()
            for _, id in ipairs({"42", 0, -1, 1.5, math.huge, {}}) do
                comms:InsertQuestDataPacket({id = id, objectives = {}}, member)
            end
            assert.are_same({}, api.GetPartyQuestLog())
        end)
    end)
end)
