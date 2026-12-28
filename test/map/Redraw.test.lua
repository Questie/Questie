local Fixture = dofile("test/fixtures/MapDraw.lua")

---@param name string
local function Module(name)
    return QuestieLoader:ImportModule(name)
end

local function Noop() end
local function Yes() return true end

describe("Party updates across frames", function()
    ---@type MapDrawFixture
    local fixture
    before_each(function()
        dofile("setupTests.lua")
        fixture = Fixture.New()
    end)
    after_each(function() fixture:Finish() end)

    it("retries a still-visible quest rejected while a hide-only snapshot waits", function()
        local clock, party = fixture.clock, fixture.party
        local routing, codec = Module("CommsRouting"), Module("CommsEncoding")
        routing.IsSelf = function() return false end
        routing.IsMessageFromGroupMember = Yes
        codec.hasCodecSupport = true
        codec.DecodePayload = function() return {[12] = true} end
        C_QuestLog.GetMaxNumQuestsCanAccept = function() return 25 end
        Questie.RegisterComm = Noop
        dofile("Modules/Network/CommsVisibility.lua")
        local visibility = Module("CommsVisibility")
        visibility:Initialize()
        visibility.remoteQuestVisibility.Peer = {[11] = true, [12] = true}

        fixture:AddQuest(11, 8)
        party:ScheduleUpdate(11)
        clock:Drain()
        fixture:AddQuest(12, 3)
        party:ScheduleUpdate(12)
        clock:Advance(1.5)
        visibility.OnCommReceived("QuestieV1", "hide", "PARTY", "Peer")
        -- The pending three-icon draw fails before the hide frees eight slots.
        clock:Advance(0.2)
        clock:Advance()
        fixture:ExpectPairs(11, 8)
        fixture:ExpectPairs(12, 0)
        clock:Drain() -- No further packet.
        fixture:ExpectPairs(11, 0)
        fixture:ExpectPairs(12, 3)
    end)

    it("releases only the finished row's slots and preserves the other row through a capacity retry", function()
        local clock, party = fixture.clock, fixture.party
        fixture:AddQuest(11, 5, 2)
        fixture:AddQuest(12, 5)
        party:ScheduleUpdate(11)
        clock:Drain()
        party:ScheduleUpdate(12)
        clock:Drain()
        fixture:ExpectPairs(11, 10)
        fixture:ExpectPairs(12, 0)

        ---@type table<string, IconData>
        local kept = {}
        for name, frame in pairs(fixture.map:GetFramesForQuest(11)) do
            if frame.data.ObjectiveIndex == 2 then kept[name] = frame.data end
        end
        local before = fixture.registrations
        fixture.logs[11].Peer[1].finished = true
        party:ScheduleUpdate(11)
        clock:Drain()

        fixture:ExpectPairs(11, 5)
        fixture:ExpectPairs(12, 5)
        assert.are.equal(5, fixture.registrations - before, "only the waiting quest should animate")
        for name, frame in pairs(fixture.map:GetFramesForQuest(11)) do
            assert.are.equal(kept[name], frame.data)
        end
    end)

    it("moves both pins when a fallback target changes from a monster to an object with the same ID", function()
        local quest = fixture:AddQuest(11, 1, 2)
        quest.ObjectiveData[2] = nil -- Only the peer knows what this row targets.
        Module("QuestieDB").GetNPC = function() return {name = "Wolf"} end
        Module("QuestieDB").QueryObjectSingle = function() return "Trap" end

        ---@param x number
        local function spawnAt(x)
            ---@param id number
            return function(id)
                return {[id] = {Id = id, Icon = 6, Name = "Target", Spawns = {[12] = {{x, 20}}}, GetIconScale = function() return 1 end}}
            end
        end
        fixture.quests.private.objectiveSpawnListCallTable = {monster = spawnAt(10), object = spawnAt(50)}
        local rows = fixture.logs[11].Peer
        fixture.party:ScheduleUpdate(11)
        fixture.clock:Drain()
        rows[1].finished = true
        fixture.party:ScheduleUpdate(11)
        fixture.clock:Drain()
        fixture:ExpectPairs(11, 1)
        for _, frame in pairs(fixture.map:GetFramesForQuest(11)) do
            assert.are.equal(10, frame.x)
        end

        rows[2].type = "o"
        fixture.party:ScheduleUpdate(11)
        fixture.clock:Drain()
        fixture:ExpectPairs(11, 1)
        for _, frame in pairs(fixture.map:GetFramesForQuest(11)) do
            assert.are.equal("object", frame.data.Type)
            assert.are.equal(50, frame.x)
        end
    end)

    it("keeps a partial draw when a competing quest claims the slots before retry", function()
        local clock, map, party = fixture.clock, fixture.map, fixture.party
        fixture:AddQuest(11, 5)
        fixture:AddQuest(12, 5, 2)
        party:ScheduleUpdate(11)
        clock:Drain()
        party:ScheduleUpdate(12)
        clock:Drain()
        fixture:ExpectPairs(12, 5)
        ---@type table<string, IconData>
        local original = {}
        for name, frame in pairs(map:GetFramesForQuest(12)) do original[name] = frame.data end
        local before = fixture.registrations
        -- Quest 13 takes the five slots that looked free when the retry was scheduled.
        fixture.logs[11] = nil
        fixture:AddQuest(13, 5)
        party:ScheduleUpdate(11)
        party:ScheduleUpdate(13)
        clock:Drain()
        fixture:ExpectPairs(12, 5)
        fixture:ExpectPairs(13, 5)
        assert.are.equal(5, fixture.registrations - before, "only the arriving quest should register HUD markers")
        local current = map:GetFramesForQuest(12)
        for name, data in pairs(original) do assert.are.equal(data, current[name] and current[name].data) end
        -- When those slots really are free, the retry must still run.
        fixture.logs[13] = nil
        party:ScheduleUpdate(13)
        clock:Drain()
        fixture:ExpectPairs(12, 10)
    end)

    it("restores objectives toggled off during a draw and on before the debounce", function()
        local clock, party = fixture.clock, fixture.party
        local options = Module("QuestieOptionsEngine")
        options.tabs = {}
        Module("QuestieOptionsDefaults").Load = function() return {profile = {}} end
        fixture.quests.ToggleNotes = Noop
        dofile("Modules/Options/NativeOptions/NativeOptionsIcons.lua")
        Module("QuestieOptionsUtils").DetermineTheme = Noop
        local toggle = options.tabs.icons:Initialize().items.icon_toggles_group.items.showObjectivesToggle.set
        fixture:AddQuest(11, 3)
        party:ScheduleUpdate(11)
        clock:Advance(1.5)
        clock:Advance(0.2)
        toggle(nil, false)
        clock:Advance()
        fixture:ExpectPairs(11, 0)
        toggle(nil, true)
        clock:Drain()
        fixture:ExpectPairs(11, 3)
        fixture.logs[11].Peer[1].fulfilled = 1
        party:ScheduleUpdate(11)
        clock:Drain()
        fixture:ExpectPairs(11, 3)
    end)

    it("recovers after the first party draw of a smooth reset throws", function()
        local clock, party = fixture.clock, fixture.party
        Module("QuestLogCache").TestGameCache = Yes
        Module("MapDrawQueue").IsEmpty = Yes
        Module("QuestieDBMIntegration").ClearAll = Noop
        Module("QuestieMenu").OnLogin = Noop
        Module("QuestieCompat").GetQuestsCompleted = function() return {} end
        Module("QuestieProfessions").Update = Noop
        Module("QuestieReputation").Update = Noop
        Module("QuestieCombatQueue").Queue = Noop
        ---@param done fun()
        Module("AvailableQuests").CalculateAndDrawAll = function(done) done() end
        fixture.quests.ClearAllToolTips = Noop
        fixture.quests.GetAllQuestIdsNoObjectives = Noop
        fixture:AddQuest(11, 3)
        clock:FailNext(Module("QuestieLib"), "ContinueOnQuestObjectivesLoad", "injected load failure")
        fixture.quests:SmoothReset()
        -- Even if the first batch lets the error escape, check that later requests can still make progress.
        local ok, err = pcall(function() clock:Drain() end)
        if not ok then fixture.errors[#fixture.errors + 1] = err end
        assert.matches("injected load failure", table.remove(fixture.errors, 1))
        party:ScheduleUpdate(11)
        assert.has_no.errors(function() clock:Drain(10) end)
        fixture:ExpectPairs(11, 3)
    end)
end)
