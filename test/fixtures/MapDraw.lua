local assert = require("luassert")
local Clock = dofile("test/fixtures/AsyncClock.lua")

---@param name string
local function Module(name)
    return QuestieLoader:ImportModule(name)
end

local function Noop() end
local function Yes() return true end

---@class MapDrawFixture
---@field clock AsyncClock
---@field map QuestieMap
---@field quests QuestieQuest
---@field party QuestiePartyObjectives
---@field database table<QuestId, Quest>
---@field logs table<QuestId, table<string, table>>
---@field errors string[] Unexpected failures are checked at teardown.
---@field registrations integer Calls at the HUD registration boundary.
local Fixture = {}
Fixture.__index = Fixture

---Install the real scheduler, frame pool and draw pipeline in a fresh setupTests environment.
---Call Finish in after_each. Native buttons, map publication and the network are simulated.
---@param hardcore? boolean Choose the smaller unload batch before the map module reads the setting.
---@return MapDrawFixture
function Fixture.New(hardcore)
    local clock = Clock.Install()
    local state = setmetatable({clock = clock, database = {}, logs = {}, errors = {}, registrations = 0}, Fixture)
    Questie.IsHardcore = hardcore or false

    ---@param message any
    ---@param cause? any ThreadLib passes the original failure after its own prefix.
    local function CaptureError(message, cause)
        state.errors[#state.errors + 1] = tostring(cause or message)
    end

    -- Real checkout, unload and recycling. Only the native button and canvas operations are inert.
    ---@param id number
    local function Button(id)
        local name = "TestMapFrame" .. id
        local texture = {SetVertexColor = Noop, GetVertexColor = function() return 1, 1, 1 end, Hide = Noop}
        local frame = {
            frameId = id, GetName = function() return name end, texture = texture, glowTexture = texture, overlayTexture = texture,
            SetAlpha = Noop, SetScript = Noop, SetFlattensRenderLayers = Noop, UpdateTexture = Noop, Hide = Noop,
            ShouldBeHidden = function() return false end, Unload = Module("QuestieFrame").private.Unload,
        }
        clock:Replace(_G, name, frame)
        return frame
    end

    clock:Replace(_G, "tremove", table.remove)
    clock:Replace(_G, "tinsert", table.insert)
    clock:Replace(_G, "debugstack", function() return "" end)
    clock:Replace(_G, "CallErrorHandler", CaptureError)
    clock:Replace(_G, "UnitIsConnected", Yes)
    clock:Replace(_G, "GetNumGroupMembers", function() return 2 end)
    Questie.Error = CaptureError
    Questie.usedIcons = {[6] = "marker"}
    Questie.db.profile = {enableObjectives = true, partyIconLimit = 10, showPartyQuestObjectives = true,
        objectiveFilterDistance = 0, partyObjectiveFilterDistance = 0}
    -- Load after installing the clock so ThreadLib captures the simulated ticker.
    Module("QuestiePopup").Dialogs = {}
    dofile("Modules/Libs/ThreadLib.lua")
    dofile("Modules/Libs/QuestieLib.lua")
    dofile("Modules/Quest/ActiveQuests.lua")
    dofile("Modules/FramePool/QuestieFramePool.lua")
    dofile("Modules/FramePool/QuestieFrame.lua")
    dofile("Modules/Map/QuestieMap.lua")
    dofile("Modules/Quest/QuestieQuest.lua")
    dofile("Modules/Network/QuestiePartyObjectives.lua")
    state.map, state.quests, state.party = Module("QuestieMap"), Module("QuestieQuest"), Module("QuestiePartyObjectives")

    -- Make publication immediate. The real pool still owns every checkout and release.
    Module("QuestieFrame").CreateIconFrame = Button
    Module("QuestieFrame").EnsureRightClickPassThrough = Noop
    ---@param _self QuestieMap
    ---@param _kind string
    ---@param _owner table
    ---@param frame IconFrame
    state.map.QueueDraw = function(_self, _kind, _owner, frame) frame._loaded = true end
    Module("ZoneDB").GetUiMapIdByAreaId = function() return 1429 end
    Module("ZoneDB").GetDungeonLocation = Noop
    Module("HBD").GetWorldCoordinatesFromZone = function() return 0, 0 end
    Module("Phasing").IsSpawnVisible = Yes
    Module("HBDPins").RemoveMinimapIcon = Noop
    Module("HBDPins").RemoveWorldMapIcon = Noop
    Module("IconHighlight").Forget = Noop
    Module("ObjectiveColors").Get = function() return {1, 1, 1} end
    Module("QuestiePolygon").IsChosen = function() return false end
    Module("QuestiePolygon").Reset = Noop
    Module("QuestiePolygon").RemoveQuest = Noop

    -- Simulate one online peer. Text arrives on a later frame, as it does even for a client cache hit.
    Module("QuestiePlayer").GetGroupType = function() return "party" end
    Module("QuestieComms").remoteQuestLogs = state.logs
    Module("CommsVisibility").ShouldShowPartyObjective = Yes
    Module("QuestLogCache").questLog_DO_NOT_MODIFY = {}
    Module("MapIconTooltip").RefreshQuest = Noop
    Module("QuestieLib").ColorWheel = function() return {1, 1, 1} end
    ---@param id QuestId
    Module("QuestieDB").GetQuest = function(id) return state.database[id] end
    ---@param _id QuestId
    ---@param ready fun(rows: table)
    Module("QuestieLib").ContinueOnQuestObjectivesLoad = function(_id, ready)
        C_Timer.After(0.2, function() ready({}) end)
    end
    -- Count registration attempts on either side of the change that delayed party HUD publication.
    local hud = Module("QuestieDBMIntegration")
    hud.private.hudEnabled = true
    hud.RegisterHudQuestIcon = function() state.registrations = state.registrations + 1 end
    hud.RegisterMapIcon = hud.RegisterHudQuestIcon
    hud.UnregisterHudQuestIcon = Noop

    return state
end

---Restore the test globals even when a protected callback caught a failure.
function Fixture:Finish()
    self.clock:Restore()
    assert.are.same({}, self.errors)
end

---Supply one party member's unfinished quest, with distinct targets and known locations.
---@param id QuestId
---@param count integer Locations per objective.
---@param rows? integer Number of objectives.
---@return Quest
function Fixture:AddQuest(id, count, rows)
    local quest = {Id = id, Color = {1, 1, 1}, ObjectiveData = {}, Objectives = {}, SpecialObjectives = {}}
    self.database[id] = quest
    self.logs[id] = {Peer = {}}
    for index = 1, rows or 1 do
        local target = id * 10 + index
        ---@type CoordPair[]
        local coords = {}
        for i = 1, count do coords[i] = {i, index} end
        local spawn = {Id = target, Icon = 6, Name = "Wolf", Spawns = {[12] = coords}, GetIconScale = function() return 1 end}
        quest.ObjectiveData[index] = {Type = "monster", Id = target, Text = "Slay", spawnList = {[target] = spawn}}
        self.logs[id].Peer[index] = {finished = false, type = "m", id = target}
    end
    return quest
end

---Check the live registry after an update, including the identity of every paired icon.
---@param id QuestId
---@param expected integer Number of complete world and minimap pairs.
function Fixture:ExpectPairs(id, expected)
    local world, mini = 0, 0
    local registered = self.map:GetFramesForQuest(id)
    ---@type table<IconFrame, boolean>
    local paired = {}
    for _, frame in pairs(registered) do
        assert.are.equal(id, frame.data.Id)
        if frame.miniMapIcon then
            mini = mini + 1
        else
            world = world + 1
            local twin = frame.minimapTwin
            assert.are.equal(frame.data, twin.data)
            assert.are.equal(twin, registered[twin:GetName()])
            assert.is_nil(paired[twin])
            paired[twin] = true
        end
    end
    assert.are.same({expected, expected}, {world, mini})
end

return Fixture
