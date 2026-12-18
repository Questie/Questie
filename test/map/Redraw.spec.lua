-- Run explicitly against a candidate with cli/test-map.sh. Some cases expose existing bugs on master.
local Fixture = dofile("test/fixtures/MapDraw.lua")

---@param name string
local function Module(name)
    return QuestieLoader:ImportModule(name)
end

local function Noop() end

describe("Map ownership across frames", function()
    ---@type MapDrawFixture
    local fixture
    before_each(function() dofile("setupTests.lua") end)
    after_each(function() fixture:Finish() end)

    for _, hardcore in ipairs({false, true}) do
        it("preserves replacement spawns after a yielding unload, Hardcore = " .. tostring(hardcore), function()
            fixture = Fixture.New(hardcore)
            local clock, map = fixture.clock, fixture.map
            local count = hardcore and 2 or 16
            local quest = fixture:AddQuest(11, count)
            local objective = {Id = 111, Index = 65, Type = "monster", isSpecial = true, Color = {}, AlreadySpawned = {},
                Update = Noop, spawnList = quest.ObjectiveData[1].spawnList}
            quest.SpecialObjectives[1] = objective
            local acceptance = Module("ActiveQuests").Add(11, quest)
            fixture.party.ScheduleUpdate = Noop
            local function Draw()
                coroutine.wrap(function() fixture.quests:PopulateObjective(quest, 0, objective, true, acceptance) end)()
            end
            Draw()
            fixture:ExpectPairs(11, count)
            Module("ThreadLib").ThreadInstant(function() map:UnloadQuestFrames(11) end)
            clock:Advance()
            -- One old batch is gone. Replace the same target before the rest of the unload runs.
            assert.is_not_nil(next(map.questIdFrames[11]))
            assert.is_nil(objective.AlreadySpawned[111])
            Draw()
            clock:Drain()
            Draw()
            fixture:ExpectPairs(11, count)
            objective.Completed = true
            Draw()
            fixture:ExpectPairs(11, 0)
        end)
    end
end)
