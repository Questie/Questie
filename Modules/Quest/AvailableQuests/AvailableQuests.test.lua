local TestUtils = dofile("setupTests.lua")
dofile("Modules/Quest/ActiveQuests.lua")
dofile("Database/Corrections/QuestStartItems.lua") -- plain data, read when an NPC offers a quest
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
local Expansions = QuestieLoader:ImportModule("Expansions")

local match = require("luassert.match")
local LoadQuestieDBMock = dofile("test/QuestieDBMock.lua")

describe("AvailableQuests", function()
    ---@type ZoneDB
    local ZoneDB
    ---@type QuestiePlayer
    local QuestiePlayer
    ---@type QuestieLib
    local QuestieLib
    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieTooltips
    local QuestieTooltips
    ---@type QuestieMap
    local QuestieMap
    ---@type DailyQuestComms
    local DailyQuestComms
    ---@type ThreadLib
    local ThreadLib
    ---@type DailyQuestCommsBlacklist
    local DailyQuestCommsBlacklist
    ---@type IsleOfQuelDanas
    local IsleOfQuelDanas
    ---@type JourneyWindow
    local JourneyWindow

    ---@type AvailableQuests
    local AvailableQuests

    local originalThread
    local originalThreadCallbackInstant
    local originalGetPlayerLevel
    local originalGetQuestGreenRange
    local originalIsleOfQuelDanasQuests
    local originalQuestPointers
    local originalQuestIdFrames
    local QUEST_ID = 123
    local NPC_ID = 456

    before_each(function()
        _G.C_Timer = {
            After = function() end
        }

        Questie.db.global.lastKnownDailyReset = {}
        Questie.db.global.unavailableQuestsDeterminedByTalking = {}
        Questie.db.global.unavailableDailyQuestsByNpc = {}
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        ZoneDB.GetDungeons = function() return {} end
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        QuestiePlayer.GetPlayerLevel = function() return 20 end
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.DidDailyResetHappenSinceLastLogin = function() return false end
        -- Level-capable by default so existing hide-behaviour tests are unaffected.
        -- Tests for the level-range guard override this.
        QuestieLib.GetEffectiveQuestLevel = function() return 1, 1, 0 end
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.GetNPC = function() return nil end
        QuestieDB.GetQuest = function() return nil end
        QuestieDB.IsDailyQuest = function() return false end
        QuestieDB.IsWeeklyQuest = function() return false end
        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        originalGetPlayerLevel = QuestiePlayer.GetPlayerLevel
        QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        DailyQuestComms = QuestieLoader:ImportModule("DailyQuestComms")
        ThreadLib = QuestieLoader:ImportModule("ThreadLib")
        originalThreadCallbackInstant = ThreadLib.ThreadCallbackInstant
        ThreadLib.ThreadCallbackInstant = function(fun, callback)
            fun()
            callback()
        end
        DailyQuestCommsBlacklist = QuestieLoader:ImportModule("DailyQuestCommsBlacklist")
        DailyQuestCommsBlacklist.IsBlacklisted = function() return false end
        IsleOfQuelDanas = QuestieLoader:ImportModule("IsleOfQuelDanas")
        JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
        JourneyWindow.Refresh = spy.new(function() end)
        originalThread = ThreadLib.Thread
        originalIsleOfQuelDanasQuests = IsleOfQuelDanas.quests
        originalQuestPointers = QuestieDB.QuestPointers
        originalQuestIdFrames = QuestieMap.questIdFrames
        originalGetQuestGreenRange = _G.GetQuestGreenRange
        _G.GetQuestGreenRange = function() return 5 end

        Questie.db.profile.availableIconLimit = 10

        dofile("Modules/Quest/AvailableQuests/AvailableQuests.lua")
        AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
        AvailableQuests.Initialize()
        TestUtils.clearTable(AvailableQuests.__availableQuests)
        TestUtils.clearTable(AvailableQuests.__availableQuestsByNpc)
        TestUtils.clearTable(AvailableQuests.__unavailableQuestsDeterminedByTalking)

        NPC_ID = NPC_ID + 1 -- We want to make sure `lastNpcGuid` is different between tests
    end)

    after_each(function()
        ThreadLib.Thread = originalThread
        ThreadLib.ThreadCallbackInstant = originalThreadCallbackInstant
        QuestiePlayer.GetPlayerLevel = originalGetPlayerLevel
        QuestieDB.QuestPointers = originalQuestPointers
        IsleOfQuelDanas.quests = originalIsleOfQuelDanasQuests
        _G.GetQuestGreenRange = originalGetQuestGreenRange
        QuestieMap.questIdFrames = originalQuestIdFrames
    end)

    describe("Initialize", function()
        it("should correct initialize", function()
            ZoneDB.GetDungeons = spy.new(function() return {} end)
            _G.UnitFactionGroup = spy.new(function() return "Horde" end)
            _G.GetRealmName = spy.new(function() return "Ook Ook" end)
            Questie.db.global.unavailableQuestsDeterminedByTalking = {}
            Questie.db.global.unavailableDailyQuestsByNpc = {}

            AvailableQuests.Initialize()

            assert.spy(ZoneDB.GetDungeons).was.called()
            assert.spy(_G.UnitFactionGroup).was.called()
            assert.spy(_G.GetRealmName).was.called()
            assert.are_same({["Ook Ook"] = {}}, Questie.db.global.unavailableQuestsDeterminedByTalking)
            assert.are_same({["Ook Ook"] = {}}, Questie.db.global.unavailableDailyQuestsByNpc)
        end)

        it("should reset unavailableQuestsDeterminedByTalking when a daily reset happened", function()
            ZoneDB.GetDungeons = spy.new(function() return {} end)
            _G.UnitFactionGroup = spy.new(function() return "Horde" end)
            _G.GetRealmName = spy.new(function() return "Ook Ook" end)
            QuestieLib.DidDailyResetHappenSinceLastLogin = function() return true end
            Questie.db.global.unavailableQuestsDeterminedByTalking = {
                ["Ook Ook"] = {[1234] = true},
            }
            Questie.db.global.unavailableDailyQuestsByNpc = {
                ["Ook Ook"] = {[9999] = {[1234] = true}},
            }

            AvailableQuests.Initialize()

            assert.spy(ZoneDB.GetDungeons).was.called()
            assert.spy(_G.UnitFactionGroup).was.called()
            assert.spy(_G.GetRealmName).was.called()
            assert.are_same({["Ook Ook"] = {}}, Questie.db.global.unavailableQuestsDeterminedByTalking)
            assert.are_same({["Ook Ook"] = {}}, Questie.db.global.unavailableDailyQuestsByNpc)
        end)

        it("should not reset unavailableQuestsDeterminedByTalking when no daily reset happened", function()
            ZoneDB.GetDungeons = spy.new(function() return {} end)
            _G.UnitFactionGroup = spy.new(function() return "Horde" end)
            _G.GetRealmName = spy.new(function() return "Ook Ook" end)
            QuestieLib.DidDailyResetHappenSinceLastLogin = function() return false end
            Questie.db.global.unavailableQuestsDeterminedByTalking = {
                ["Ook Ook"] = {[1234] = true},
            }
            Questie.db.global.unavailableDailyQuestsByNpc = {
                ["Ook Ook"] = {[9999] = {[1234] = true}},
            }

            AvailableQuests.Initialize()

            assert.spy(ZoneDB.GetDungeons).was.called()
            assert.spy(_G.UnitFactionGroup).was.called()
            assert.spy(_G.GetRealmName).was.called()
            assert.are_same({["Ook Ook"] = {[1234] = true}}, Questie.db.global.unavailableQuestsDeterminedByTalking)
            assert.are_same({["Ook Ook"] = {[9999] = {[1234] = true}}}, Questie.db.global.unavailableDailyQuestsByNpc)
        end)
    end)

    describe("GetUnavailableDailyQuests", function()
        it("should return empty table when no quests are unavailable", function()
            local result = AvailableQuests.GetUnavailableDailyQuests()

            assert.are_same({}, result)
        end)

        it("should return quests grouped by NPC as arrays", function()
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            local result = AvailableQuests.GetUnavailableDailyQuests()

            assert.are_same({[NPC_ID] = {QUEST_ID}}, result)
        end)

        it("should return multiple quests per NPC as an array", function()
            local questId2 = QUEST_ID + 1
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {[QUEST_ID] = true, [questId2] = true}

            local result = AvailableQuests.GetUnavailableDailyQuests()

            assert.is_not_nil(result[NPC_ID])
            assert.are_equal(2, #result[NPC_ID])
            assert.is_true(result[NPC_ID][1] == QUEST_ID or result[NPC_ID][1] == questId2)
            assert.is_true(result[NPC_ID][2] == QUEST_ID or result[NPC_ID][2] == questId2)
        end)

        it("should return quests for multiple NPCs", function()
            local npcId2 = NPC_ID + 1
            local questId2 = QUEST_ID + 1
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}
            AvailableQuests.__unavailableDailyQuestsByNpc[npcId2] = {[questId2] = true}

            local result = AvailableQuests.GetUnavailableDailyQuests()

            assert.are_same({[NPC_ID] = {QUEST_ID}}, {[NPC_ID] = result[NPC_ID]})
            assert.are_same({[npcId2] = {questId2}}, {[npcId2] = result[npcId2]})
        end)

        it("should not include NPCs whose quest set is empty", function()
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {}

            local result = AvailableQuests.GetUnavailableDailyQuests()

            assert.are_same({}, result)
        end)
    end)

    describe("ClearUnavailableDailyQuests", function()
        it("should clear unavailable quest tables for the current realm", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            Questie.db.global.unavailableQuestsDeterminedByTalking[realmName] = {[QUEST_ID] = true}
            Questie.db.global.unavailableDailyQuestsByNpc[realmName] = {[NPC_ID] = {[QUEST_ID] = true}}

            AvailableQuests.ClearUnavailableDailyQuests()

            assert.are_same({}, Questie.db.global.unavailableQuestsDeterminedByTalking[realmName])
            assert.are_same({}, Questie.db.global.unavailableDailyQuestsByNpc[realmName])
            assert.are_same({}, AvailableQuests.__unavailableQuestsDeterminedByTalking)
            assert.are_same({}, AvailableQuests.__unavailableDailyQuestsByNpc)
        end)
    end)

    describe("_ScheduleDailyResetTimer (via Initialize)", function()
        it("should schedule a timer when not Era content", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return 1000 end
            _G.GetQuestResetTime = function() return 86400 end
            _G.C_Timer = {After = spy.new(function() end)}
            Expansions.Current = Expansions.Tbc
            Questie.db.global.lastKnownDailyReset[realmName] = 90000

            AvailableQuests.Initialize()

            assert.spy(_G.C_Timer.After).was.called()
        end)

        it("should not schedule a timer on Era content", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return 1000 end
            _G.GetQuestResetTime = function() return 86400 end
            _G.C_Timer = {After = spy.new(function() end)}
            Expansions.Current = Expansions.Era
            Questie.db.global.lastKnownDailyReset[realmName] = 90000

            AvailableQuests.Initialize()

            assert.spy(_G.C_Timer.After).was.not_called()
        end)

        it("should calculate correct delay when reset is in future", function()
            local realmName = "TestRealm"
            local now = 1000
            local resetTime = now + 86400
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return now end
            _G.GetQuestResetTime = function() return 86400 end
            local afterMock = spy.new(function() end)
            _G.C_Timer = {After = afterMock}
            Expansions.Current = Expansions.Tbc
            Questie.db.global.lastKnownDailyReset[realmName] = resetTime

            AvailableQuests.Initialize()

            -- Delay should be (resetTime - now + 5) = 86400 + 5 = 86405
            assert.spy(afterMock).was.called_with(86405, match.is_function())
        end)

        it("should use delay of 1 when reset time has already passed", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return 2000 end
            _G.GetQuestResetTime = function() return 86400 end
            local afterMock = spy.new(function() end)
            _G.C_Timer = {After = afterMock}
            Expansions.Current = Expansions.Tbc
            Questie.db.global.lastKnownDailyReset[realmName] = 1000 -- Already passed

            AvailableQuests.Initialize()

            assert.spy(afterMock).was.called_with(1, match.is_function())
        end)

        it("should schedule timer with GetQuestResetTime delay when lastKnownDailyReset is not set", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return 1000 end
            _G.GetQuestResetTime = function() return 86400 end
            local afterMock = spy.new(function() end)
            _G.C_Timer = {After = afterMock}
            Expansions.Current = Expansions.Tbc
            Questie.db.global.lastKnownDailyReset = {[realmName] = nil}

            AvailableQuests.Initialize()

            -- Delay should be GetQuestResetTime() + 5 = 86400 + 5 = 86405
            assert.spy(afterMock).was.called_with(86405, match.is_function())
        end)

        it("timer callback should clear unavailable quests and reschedule", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return 1000 end
            _G.GetQuestResetTime = function() return 86400 end
            Expansions.Current = Expansions.Tbc
            Questie.db.global.lastKnownDailyReset[realmName] = 90000
            Questie.db.global.unavailableQuestsDeterminedByTalking[realmName] = {[QUEST_ID] = true}
            Questie.db.global.unavailableDailyQuestsByNpc[realmName] = {[NPC_ID] = {[QUEST_ID] = true}}
            QuestieLib.UpdateLastKnownDailyReset = spy.new(function() end)
            AvailableQuests.CalculateAndDrawAll = spy.new(function() end)
            QuestieDB.QuestPointers = {}

            local capturedCallback
            _G.C_Timer = {
                After = spy.new(function(_, callback)
                    capturedCallback = callback
                end)
            }

            AvailableQuests.Initialize()

            assert.is_not_nil(capturedCallback)
            capturedCallback()

            assert.are_same({}, Questie.db.global.unavailableQuestsDeterminedByTalking[realmName])
            assert.are_same({}, Questie.db.global.unavailableDailyQuestsByNpc[realmName])
            assert.spy(QuestieLib.UpdateLastKnownDailyReset).was.called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.called()
        end)

        it("timer callback should not calculate available quests before composed Quest IDs are bound", function()
            local realmName = "TestRealm"
            _G.GetRealmName = function() return realmName end
            _G.GetServerTime = function() return 1000 end
            _G.GetQuestResetTime = function() return 86400 end
            Expansions.Current = Expansions.Tbc
            Questie.db.global.lastKnownDailyReset[realmName] = 90000
            QuestieLib.UpdateLastKnownDailyReset = spy.new(function() end)
            AvailableQuests.CalculateAndDrawAll = spy.new(function() end)
            QuestieDB.QuestPointers = nil

            local capturedCallback
            _G.C_Timer = {
                After = spy.new(function(_, callback)
                    capturedCallback = callback
                end)
            }

            AvailableQuests.Initialize()

            assert.is_not_nil(capturedCallback)
            capturedCallback()

            assert.spy(QuestieLib.UpdateLastKnownDailyReset).was.called()
            assert.spy(AvailableQuests.CalculateAndDrawAll).was.not_called()
        end)
    end)

    describe("CalculateAndDrawAll", function()
        local submittedJobs
        local originalGetFramesForQuest
        local originalGetQuestIcon
        local originalUsedIcons
        ---@type QuestieFrame
        local QuestieFrame

        ---A drawn icon with the real frame methods, and a texture that keeps its image and alpha.
        ---Tests then see what the icon shows, whichever frame method changed it.
        local function IconFrame(data, isMinimapIcon, alpha)
            local texture = {SetTexture = spy.new(function(self, file) self.file = file end)}
            function texture:SetVertexColor(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
            texture:SetVertexColor(1, 1, 1, alpha or 1)
            local overlayTexture = {}
            function overlayTexture:SetTexture(file, wrapMode) self.file, self.wrapMode = file, wrapMode end
            function overlayTexture:SetTexCoord() end
            function overlayTexture:Show() self.shown = true end
            function overlayTexture:Hide() self.shown = false end
            local unavailableBadge = {}
            function unavailableBadge:SetTexture(file) self.file = file end
            function unavailableBadge:SetTexCoord() end
            function unavailableBadge:SetVertexColor() end
            function unavailableBadge:SetAlpha() end
            function unavailableBadge:Show() self.shown = true end
            function unavailableBadge:Hide() self.shown = false end
            return {data = data, miniMapIcon = isMinimapIcon, texture = texture, overlayTexture = overlayTexture, unavailableBadge = unavailableBadge,
                SetSize = function() end, SetAlpha = function() end, SetFlattensRenderLayers = function() end,
                UpdateTexture = QuestieFrame.private.UpdateTexture, SetQuestIcon = QuestieFrame.private.SetQuestIcon}
        end

        before_each(function()
            dofile("Modules/FramePool/QuestieFrame.lua")
            QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
            submittedJobs = {}
            originalGetFramesForQuest = QuestieMap.GetFramesForQuest
            originalGetQuestIcon = QuestieLib.GetQuestIcon
            originalUsedIcons = Questie.usedIcons
            QuestieMap.GetFramesForQuest = spy.new(function() return {} end)
            QuestieLib.GetQuestIcon = spy.new(function() return 6 end)
            Questie.usedIcons = {[6] = "available-texture"}
            ThreadLib.Thread = function(threadFunction, delay, errorMessage, callbackFunction, errorCallback, threadName)
                table.insert(submittedJobs, {
                    threadFunction = threadFunction,
                    delay = delay,
                    errorMessage = errorMessage,
                    callbackFunction = callbackFunction,
                    errorCallback = errorCallback,
                    threadName = threadName,
                })
                return {Cancel = function() end}
            end
            QuestieDB.QuestPointers = {}
            QuestiePlayer.GetPlayerLevel = function() return 60 end
            IsleOfQuelDanas.quests = {}
            QuestieMap.questIdFrames = {}
            AvailableQuests.__availableQuests[QUEST_ID] = true
        end)

        after_each(function()
            QuestieMap.GetFramesForQuest = originalGetFramesForQuest
            QuestieLib.GetQuestIcon = originalGetQuestIcon
            Questie.usedIcons = originalUsedIcons
        end)

        it("should name its calculation and draw jobs for profiling", function()
            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()

            assert.are_same("AvailableQuests.CalculateAndDrawAll", submittedJobs[1].threadName)
            assert.are_same("_DrawAvailableQuest", submittedJobs[2].threadName)
            assert.spy(QuestieLib.GetQuestIcon).was.not_called()
        end)

        it("should draw missing starters without changing existing party objective icons", function()
            local objectiveFrame = IconFrame(
                {QuestData = {Id = QUEST_ID}, Type = "item", Icon = 2, ObjectiveData = {IsPartyObjective = true}})
            QuestieMap.GetFramesForQuest = spy.new(function() return {objectiveFrame} end)
            local quest = {Id = QUEST_ID, tagInfoWasCached = true}
            QuestieDB.GetQuest = function() return quest end
            AvailableQuests.DrawAvailableQuest = spy.new(function() end)

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()

            assert.spy(QuestieMap.GetFramesForQuest).was.called_with(QuestieMap, QUEST_ID)
            assert.spy(objectiveFrame.texture.SetTexture).was.not_called()
            assert.spy(QuestieLib.GetQuestIcon).was.not_called()
            assert.are_equal(2, #submittedJobs)
            submittedJobs[2].threadFunction()
            assert.spy(AvailableQuests.DrawAvailableQuest).was.called_with(quest)
        end)

        it("should not redraw existing starters when their textures are unchanged", function()
            local starterFrame = IconFrame({QuestData = {Id = QUEST_ID}, Type = "available", Icon = 6})
            QuestieMap.GetFramesForQuest = function() return {starterFrame} end

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()

            assert.spy(starterFrame.texture.SetTexture).was.not_called()
            assert.are_equal(1, #submittedJobs)
        end)

        it("should refresh both starter textures without changing other icons for the same quest", function()
            local starterData = {QuestData = {Id = QUEST_ID}, Type = "available", Icon = 7}
            local mapStarterFrame = IconFrame(starterData)
            local minimapStarterFrame = IconFrame(starterData, true)
            local objectiveFrame = IconFrame(
                {QuestData = {Id = QUEST_ID}, Type = "monster", Icon = 1, ObjectiveData = {IsPartyObjective = true}})
            local finisherFrame = IconFrame({QuestData = {Id = QUEST_ID}, Type = "complete", Icon = 5})
            QuestieMap.GetFramesForQuest = function()
                return {mapStarterFrame, minimapStarterFrame, objectiveFrame, finisherFrame}
            end

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()

            assert.are_equal("available-texture", mapStarterFrame.texture.file)
            assert.are_equal("available-texture", minimapStarterFrame.texture.file)
            assert.spy(objectiveFrame.texture.SetTexture).was.not_called()
            assert.spy(finisherFrame.texture.SetTexture).was.not_called()
            assert.are_equal(1, #submittedJobs)
        end)

        it("should keep the fade of refreshed starter icons", function()
            local starterData = {QuestData = {Id = QUEST_ID}, Type = "available", Icon = 7}
            local fadedMapStarterFrame = IconFrame(starterData, false, 0.3) -- e.g. faded by the tracker focus
            local minimapStarterFrame = IconFrame(starterData, true, 0.6) -- as the minimap fade logic left it
            QuestieMap.GetFramesForQuest = function() return {fadedMapStarterFrame, minimapStarterFrame} end

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()

            assert.are_equal("available-texture", fadedMapStarterFrame.texture.file)
            assert.are_equal("available-texture", minimapStarterFrame.texture.file)
            assert.are_equal(0.6, minimapStarterFrame.texture.a)
            assert.are_equal(0.3, fadedMapStarterFrame.texture.a)
        end)

        it("should keep the loot bag of a starter from an item and show the quest's new icon as its badge", function()
            local originalIcons = Questie.icons
            Questie.icons = {loot = "loot-bag"}
            local starterFrame = IconFrame({QuestData = {Id = QUEST_ID}, Type = "available", Icon = 7, StarterType = "itemFromMonster"})
            starterFrame:UpdateTexture("gray-texture") -- drawn while the quest was gray
            QuestieMap.GetFramesForQuest = function() return {starterFrame} end

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()
            Questie.icons = originalIcons

            assert.are_equal("loot-bag", starterFrame.texture.file)
            assert.are_equal("available-texture", starterFrame.overlayTexture.file)
            assert.are_equal("CLAMPTOBLACKADDITIVE", starterFrame.overlayTexture.wrapMode)
            assert.is_true(starterFrame.overlayTexture.shown)
        end)

        it("should refresh the starter textures of a changed quest icon only once", function()
            -- A map icon and its minimap twin share their data, as QuestieMap:DrawWorldIcon draws them
            local starterData = {QuestData = {Id = QUEST_ID}, Type = "available", Icon = 7}
            local mapStarterFrame = IconFrame(starterData)
            local minimapStarterFrame = IconFrame(starterData, true)
            QuestieMap.GetFramesForQuest = function() return {mapStarterFrame, minimapStarterFrame} end

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()
            submittedJobs[1].callbackFunction()
            -- Any later calculation, such as after accepting another quest
            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[2].threadFunction()

            assert.spy(mapStarterFrame.texture.SetTexture).was.called(1)
            assert.spy(minimapStarterFrame.texture.SetTexture).was.called(1)
        end)

        -- E.g. a daily quest after the daily reset, which Questie only learns about at the next login
        it("should keep the starters of a completed quest that its giver offers again", function()
            QuestieDB.QuestPointers = {[QUEST_ID] = true}
            QuestieDB.autoBlacklist = {}
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}
            Questie.db.char.hidden = {}
            Questie.db.char.complete = {[QUEST_ID] = true}
            QuestieMap.UnloadQuestFrames = spy.new(function() end)

            AvailableQuests.CalculateAndDrawAll()
            submittedJobs[1].threadFunction()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.are_equal(1, #submittedJobs)
        end)
    end)

    describe("DrawAvailableQuest", function()
        local originalWarning
        local originalGetItem
        local originalGetObject

        before_each(function()
            originalWarning = Questie.Warning
            originalGetItem = QuestieDB.GetItem
            originalGetObject = QuestieDB.GetObject
            Questie.Warning = spy.new(function() end)
        end)

        after_each(function()
            Questie.Warning = originalWarning
            QuestieDB.GetItem = originalGetItem
            QuestieDB.GetObject = originalGetObject
        end)

        it("should warn when a quest-starting item is missing", function()
            QuestieDB.GetItem = function() return nil end

            AvailableQuests.DrawAvailableQuest({Id = 123, Starts = {Item = {456}}})

            assert.spy(Questie.Warning).was.called_with("Item not found for quest", 123, "Item ID:", 456,
                "- Please report this on Github or Discord!")
        end)

        it("should warn when a quest-starting object is missing", function()
            QuestieDB.GetObject = function() return nil end

            AvailableQuests.DrawAvailableQuest({Id = 123, Starts = {GameObject = {456}}})

            assert.spy(Questie.Warning).was.called_with("Object not found for quest", 123, "Object ID:", 456,
                "- Please report this on Github or Discord!")
        end)

        it("should warn when a quest-starting NPC is missing", function()
            AvailableQuests.DrawAvailableQuest({Id = 123, Starts = {NPC = {456}}})

            assert.spy(Questie.Warning).was.called_with("NPC not found for quest", 123, "NPC ID:", 456,
                "- Please report this on Github or Discord!")
        end)

        it("should add a quest started by an NPC", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.GetNPC = spy.new(function() return {id = NPC_ID, name = "Test NPC"} end)
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)

            ---@type Quest
            ---@diagnostic disable-next-line: missing-fields
            local quest = {
                Id = QUEST_ID,
                Starts = {NPC = {NPC_ID}}
            }

            AvailableQuests.DrawAvailableQuest(quest)

            assert.spy(QuestieDB.GetNPC).was.called_with(QuestieDB, NPC_ID)
            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, QUEST_ID, "Test NPC", NPC_ID, "m_" .. NPC_ID, "NPC")
        end)

        it("should register a quest started by an NPC without a name using a placeholder containing its key", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.GetNPC = spy.new(function() return {id = NPC_ID} end)
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)

            ---@diagnostic disable-next-line: missing-fields
            AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {NPC = {NPC_ID}}})

            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, QUEST_ID, nil, NPC_ID, "m_" .. NPC_ID, "NPC")
        end)

        describe("starter waypoints", function()
            local ZONE = 12
            local WAYPOINTS = {{{10, 10}, {20, 20}}}
            local icon = {}
            local originalDrawWorldIcon
            local originalDrawWaypoints
            local originalGetQuestIcon

            before_each(function()
                originalDrawWorldIcon = QuestieMap.DrawWorldIcon
                originalDrawWaypoints = QuestieMap.DrawWaypoints
                originalGetQuestIcon = QuestieLib.GetQuestIcon
                QuestieMap.DrawWorldIcon = function() return icon end
                QuestieMap.DrawWaypoints = spy.new(function() end)
                QuestieLib.GetQuestIcon = function() return 6 end
                QuestieTooltips.RegisterQuestStartTooltip = function() end
                QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC", waypoints = {[ZONE] = WAYPOINTS}} end
            end)

            after_each(function()
                QuestieMap.DrawWorldIcon = originalDrawWorldIcon
                QuestieMap.DrawWaypoints = originalDrawWaypoints
                QuestieLib.GetQuestIcon = originalGetQuestIcon
            end)

            it("should draw the route of an NPC dropping the starting item as hostile", function()
                QuestieDB.GetItem = function() return {npcDrops = {NPC_ID}} end

                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {Item = {789}}})

                assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, icon, "m_" .. NPC_ID, WAYPOINTS, ZONE, true)
            end)

            describe("of an NPC listed as dropping the starting item", function()
                ---@param friendlyToFaction string?
                local function DrawDroppedBy(friendlyToFaction)
                    QuestieDB.GetItem = function() return {npcDrops = {NPC_ID}} end
                    QuestieDB.GetNPC = function()
                        return {id = NPC_ID, name = "Test NPC", waypoints = {[ZONE] = WAYPOINTS}, friendlyToFaction = friendlyToFaction}
                    end
                    AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {Item = {789}}})
                end

                -- The test player is Horde
                it("should not draw it as hostile when it is friendly to the player's faction", function()
                    DrawDroppedBy("H")

                    assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, icon, "m_" .. NPC_ID, WAYPOINTS, ZONE, false)
                end)

                it("should not draw it as hostile when it is friendly to both factions", function()
                    DrawDroppedBy("AH")

                    assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, icon, "m_" .. NPC_ID, WAYPOINTS, ZONE, false)
                end)

                it("should draw it as hostile when it is friendly only to the other faction", function()
                    DrawDroppedBy("A")

                    assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, icon, "m_" .. NPC_ID, WAYPOINTS, ZONE, true)
                end)
            end)

            it("should not draw the route of a quest giver as hostile", function()
                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {NPC = {NPC_ID}}})

                assert.spy(QuestieMap.DrawWaypoints).was.called_with(QuestieMap, icon, "m_" .. NPC_ID, WAYPOINTS, ZONE, match.is_falsy())
            end)
        end)

        describe("dropper rank", function()
            local RARE, ELITE = 4, 1
            local DUNGEON = 1581
            local drawn
            local originalDrawWorldIcon
            local originalDrawWaypoints
            local originalGetQuestIcon
            local originalGetDungeonLocation

            before_each(function()
                drawn = {}
                originalDrawWorldIcon = QuestieMap.DrawWorldIcon
                originalDrawWaypoints = QuestieMap.DrawWaypoints
                originalGetQuestIcon = QuestieLib.GetQuestIcon
                originalGetDungeonLocation = ZoneDB.GetDungeonLocation
                QuestieMap.DrawWorldIcon = function(_, data) drawn[#drawn + 1] = data; return {} end
                QuestieLib.GetQuestIcon = function() return 6 end
                QuestieTooltips.RegisterQuestStartTooltip = function() end
                QuestieDB.GetItem = function() return {npcDrops = {NPC_ID}} end
            end)

            after_each(function()
                QuestieMap.DrawWorldIcon = originalDrawWorldIcon
                QuestieMap.DrawWaypoints = originalDrawWaypoints
                QuestieLib.GetQuestIcon = originalGetQuestIcon
                ZoneDB.GetDungeonLocation = originalGetDungeonLocation
            end)

            ---@return fun(): NPC GetNPC The QuestieDB.GetNPC stub returning the NPC.
            local function GetNpcWithRank(rank, extra)
                local npc = {id = NPC_ID, name = "Test NPC", rank = rank, spawns = {[12] = {{50, 50}}}}
                for key, value in pairs(extra or {}) do npc[key] = value end
                return function() return npc end
            end

            it("should be noted for a monster dropping the starting item", function()
                QuestieDB.GetNPC = GetNpcWithRank(RARE)

                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {Item = {789}}})

                assert.are.equal(1, #drawn)
                assert.are.equal(RARE, drawn[1].DropperRank)
                assert.is_nil(drawn[1].StarterInDungeon)
            end)

            it("should be noted on the icon drawn on the route of a monster without spawns there", function()
                QuestieDB.GetNPC = GetNpcWithRank(RARE, {spawns = {}, waypoints = {[12] = {{{10, 10}, {20, 20}}}}})
                QuestieMap.DrawWaypoints = function() end

                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {Item = {789}}})

                assert.are.equal(1, #drawn)
                assert.are.equal(RARE, drawn[1].DropperRank)
            end)

            it("should not be noted for an NPC handing out the quest", function()
                QuestieDB.GetNPC = GetNpcWithRank(ELITE)

                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {NPC = {NPC_ID}}})

                assert.are.equal(1, #drawn)
                assert.is_nil(drawn[1].DropperRank)
            end)

            it("should not be noted for an NPC friendly to the player listed as dropping the starting item", function()
                QuestieDB.GetNPC = GetNpcWithRank(ELITE, {friendlyToFaction = "AH"})

                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {Item = {789}}})

                assert.are.equal(1, #drawn)
                assert.is_nil(drawn[1].DropperRank)
            end)

            it("should be noted on the entrance icons of a monster inside a dungeon, which says where it is", function()
                ZoneDB.GetDungeons = function() return {[DUNGEON] = {}} end
                ZoneDB.GetDungeonLocation = function() return {{40, 30.5, 72.8}} end
                AvailableQuests.Initialize()
                QuestieDB.GetNPC = GetNpcWithRank(ELITE, {spawns = {[DUNGEON] = {{-1, -1}}}})

                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {Item = {789}}})

                assert.are.equal(1, #drawn)
                assert.are.equal(ELITE, drawn[1].DropperRank)
                assert.is_true(drawn[1].StarterInDungeon)
            end)
        end)
    end)

    describe("NPC GUID restrictions", function()
        local originalIsSecretValue, originalUnitGUID, originalStrsplit, originalGetQuestID
        local originalActiveCount, originalAvailableCount, originalAvailableQuests, originalActiveQuests
        local npcGuid, guidIsSecret

        before_each(function()
            originalIsSecretValue, originalUnitGUID = _G.issecretvalue, _G.UnitGUID
            originalStrsplit, originalGetQuestID = _G.strsplit, _G.GetQuestID
            originalActiveCount, originalAvailableCount = _G.GetNumActiveQuests, _G.GetNumAvailableQuests
            originalAvailableQuests, originalActiveQuests = QuestieCompat.GetAvailableQuests, QuestieCompat.GetActiveQuests

            npcGuid = "Creature-0-0-0-0-" .. NPC_ID .. "-0"
            guidIsSecret = true
            -- This tests guard routing with a public string; native secret restrictions need in-client verification.
            _G.issecretvalue = function(value) return value == npcGuid and guidIsSecret end
            _G.UnitGUID = spy.new(function() return npcGuid end)
            _G.strsplit = spy.new(originalStrsplit)
            _G.GetQuestID = spy.new(function() return QUEST_ID + 1 end)
            _G.GetNumActiveQuests = spy.new(function() return 0 end)
            _G.GetNumAvailableQuests = spy.new(function() return 0 end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieDB.IsDailyQuest = function() return true end
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}
            AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID + 2] = true
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {[QUEST_ID + 2] = true}
        end)

        after_each(function()
            _G.issecretvalue, _G.UnitGUID = originalIsSecretValue, originalUnitGUID
            _G.strsplit, _G.GetQuestID = originalStrsplit, originalGetQuestID
            _G.GetNumActiveQuests, _G.GetNumAvailableQuests = originalActiveCount, originalAvailableCount
            QuestieCompat.GetAvailableQuests, QuestieCompat.GetActiveQuests = originalAvailableQuests, originalActiveQuests
        end)

        for _, handler in ipairs({
            {"ValidateAvailableQuestsFromGossipShow", "npc"},
            {"ValidateAvailableQuestsFromQuestDetail", "questnpc"},
            {"ValidateAvailableQuestsFromQuestGreeting", "npc"},
        }) do
            local methodName, unit = unpack(handler)

            it(methodName .. " defers absence inference until a later event has a readable giver", function()
                AvailableQuests[methodName]()

                assert.spy(_G.UnitGUID).was.called_with(unit)
                assert.spy(_G.strsplit).was.not_called()
                assert.spy(QuestieCompat.GetActiveQuests).was.not_called()
                assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
                assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
                assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
                assert.are_same({[QUEST_ID] = true}, AvailableQuests.__availableQuests)
                assert.are_same({[NPC_ID] = {[QUEST_ID] = true}}, AvailableQuests.__availableQuestsByNpc)
                assert.are_same({[QUEST_ID + 2] = true}, AvailableQuests.__unavailableQuestsDeterminedByTalking)
                assert.are_same({[NPC_ID] = {[QUEST_ID + 2] = true}}, AvailableQuests.__unavailableDailyQuestsByNpc)

                guidIsSecret = false
                AvailableQuests[methodName]()

                assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_ID)
                assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, QUEST_ID)
                assert.is_nil(AvailableQuests.__availableQuests[QUEST_ID])
                assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
                assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
                assert.is_true(AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID][QUEST_ID])
                assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {QUEST_ID})
            end)

            it(methodName .. " works without the secret-value API", function()
                _G.issecretvalue = nil

                AvailableQuests[methodName]()

                assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_ID)
                assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {QUEST_ID})
            end)
        end

        it("preserves gossip validation across secret GUIDs before detail for the same NPC", function()
            local secondQuestId = QUEST_ID + 1
            guidIsSecret = false
            QuestieCompat.GetAvailableQuests = spy.new(function()
                return {{questID = QUEST_ID}, {questID = secondQuestId}}
            end)
            AvailableQuests.__availableQuests[secondQuestId] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID][secondQuestId] = true
            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            guidIsSecret = true
            AvailableQuests.ValidateAvailableQuestsFromGossipShow()
            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()
            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()
            guidIsSecret = false
            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called(2)
            assert.spy(_G.GetQuestID).was.called(1)
            assert.are_same({[QUEST_ID] = true, [secondQuestId] = true}, AvailableQuests.__availableQuests)
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)
    end)

    describe("quest offers and dialog identity", function()
        local originalGlobals, originalGreetingQuestID, originalDraw
        local globalNames = {"UnitGUID", "issecretvalue", "GetQuestID", "GetNumActiveQuests", "GetNumAvailableQuests"}
        local secretGuid = "RESTRICTED_DIALOG_GUID"
        local dialogGuid, offeredQuestId, otherNpcId

        before_each(function()
            originalGlobals = {}
            for _, name in ipairs(globalNames) do originalGlobals[name] = _G[name] end
            originalGreetingQuestID = QuestieCompat.GetQuestGreetingQuestID
            originalDraw = AvailableQuests.DrawAvailableQuest
            dialogGuid = "Creature-0-0-0-0-" .. NPC_ID .. "-0"
            offeredQuestId, otherNpcId = QUEST_ID + 2, NPC_ID + 1
            _G.UnitGUID = spy.new(function(unit)
                assert.is_not.equal("target", unit, "The selected target is not the dialog giver")
                return dialogGuid
            end)
            _G.issecretvalue = function(value) return value == secretGuid end
            _G.GetQuestID = function() return offeredQuestId end
            _G.GetNumActiveQuests = function() return 0 end
            _G.GetNumAvailableQuests = function() return 1 end
            QuestieCompat.GetAvailableQuests = function() return {{questID = offeredQuestId}} end
            QuestieCompat.GetActiveQuests = function() return {} end
            QuestieCompat.GetQuestGreetingQuestID = function(_, _, guid)
                assert.is_not.equal(secretGuid, guid)
                return offeredQuestId
            end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieDB.GetQuest = function(id) return {Id = id, Starts = {NPC = {NPC_ID, otherNpcId}}} end
            AvailableQuests.DrawAvailableQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}
            AvailableQuests.__availableQuestsByNpc[otherNpcId] = {[QUEST_ID + 1] = true}
            AvailableQuests.__unavailableQuestsDeterminedByTalking[offeredQuestId] = true
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {[offeredQuestId] = true}
            AvailableQuests.__unavailableDailyQuestsByNpc[otherNpcId] = {[offeredQuestId] = true, [QUEST_ID + 3] = true}
        end)

        after_each(function()
            for _, name in ipairs(globalNames) do _G[name] = originalGlobals[name] end
            QuestieCompat.GetQuestGreetingQuestID = originalGreetingQuestID
            AvailableQuests.DrawAvailableQuest = originalDraw
        end)

        for _, case in ipairs({
            {"ValidateAvailableQuestsFromGossipShow", "npc"},
            {"ValidateAvailableQuestsFromQuestDetail", "questnpc"},
            {"ValidateAvailableQuestsFromQuestGreeting", "npc"},
        }) do
            local methodName, unit = unpack(case)
            it(methodName .. " validates the dialog giver independently of the selected target", function()
                AvailableQuests[methodName]()

                assert.spy(_G.UnitGUID).was.called_with(unit)
                assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_ID)
                assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {QUEST_ID})
                assert.is_true(AvailableQuests.__availableQuestsByNpc[otherNpcId][QUEST_ID + 1])
                assert.is_true(AvailableQuests.__availableQuests[offeredQuestId])
            end)

            it(methodName .. " restores an explicit offer with secret identity without hiding other quests", function()
                dialogGuid = secretGuid

                AvailableQuests[methodName]()
                AvailableQuests[methodName]()

                assert.is_true(AvailableQuests.__availableQuests[offeredQuestId])
                assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[offeredQuestId])
                assert.is_nil(AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID][offeredQuestId])
                assert.is_nil(AvailableQuests.__unavailableDailyQuestsByNpc[otherNpcId][offeredQuestId])
                assert.is_true(AvailableQuests.__unavailableDailyQuestsByNpc[otherNpcId][QUEST_ID + 3])
                assert.spy(AvailableQuests.DrawAvailableQuest).was.called(1)
                assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
                assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
                assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
            end)
        end

        it("restores an item-started offer without an NPC and without treating the target as its giver", function()
            dialogGuid = nil

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.is_true(AvailableQuests.__availableQuests[offeredQuestId])
            assert.spy(AvailableQuests.DrawAvailableQuest).was.called(1)
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("does not treat an object giver as an NPC with the same numeric ID", function()
            dialogGuid = "GameObject-0-0-0-0-" .. NPC_ID .. "-0"

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.is_true(AvailableQuests.__availableQuests[offeredQuestId])
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("preserves readable object identity for legacy greeting title resolution", function()
            dialogGuid = "GameObject-0-0-0-0-" .. NPC_ID .. "-0"
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return offeredQuestId end)

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called_with(1, false, dialogGuid)
            assert.is_true(AvailableQuests.__availableQuests[offeredQuestId])
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
        end)
    end)

    describe("ValidateAvailableQuestsFromGossipShow", function()
        it("should hide daily quests that are not available", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, QUEST_ID)
            assert.is_nil(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])

            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {QUEST_ID})
        end)

        it("should hide weekly quests that are not available", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsWeeklyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, QUEST_ID)
            assert.is_nil(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])

            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {QUEST_ID})
        end)

        it("should not hide available quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {{questID = QUEST_ID}} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide active quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {{questID = QUEST_ID}} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide unavailable one-time quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return false end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide any quest when re-talking to the same NPC", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {{questID = QUEST_ID}} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])

            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.not_called()
            assert.spy(QuestieCompat.GetActiveQuests).was.not_called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should re-show quests that are incorrectly marked as unavailable", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            QuestieDB.GetQuest = function() return {Id = QUEST_ID, Starts = {NPC = {NPC_ID}}} end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {{questID = QUEST_ID}} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID] = true

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, QUEST_ID, "Test NPC", NPC_ID, "m_" .. NPC_ID, "NPC")
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should handle talking to an NPC without available quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieCompat.GetAvailableQuests).was.called()
            assert.spy(QuestieCompat.GetActiveQuests).was.called()
            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
            assert.are_same(AvailableQuests.__availableQuests, {})
            assert.are_same(AvailableQuests.__availableQuestsByNpc, {})
            assert.are_same(AvailableQuests.__unavailableQuestsDeterminedByTalking, {})
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide blacklisted daily quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            DailyQuestCommsBlacklist.IsBlacklisted = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
        end)

        it("should not hide daily quests outside the player's level range", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            QuestiePlayer.GetPlayerLevel = function() return 20 end
            QuestieLib.GetEffectiveQuestLevel = function() return 60, 60, 0 end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide daily quests the player's level exceeds the maximum allowed level", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            QuestiePlayer.GetPlayerLevel = function() return 40 end
            QuestieLib.GetEffectiveQuestLevel = function() return 1, 1, 30 end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromGossipShow()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)
    end)

    describe("ValidateAvailableQuestsFromQuestDetail", function()
        it("should hide daily quests that are not available", function()
            local availableQuest = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local unavailableQuest = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            _G.GetQuestID = function() return availableQuest end
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuest] = true
            AvailableQuests.__availableQuests[unavailableQuest] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuest] = true, [unavailableQuest] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, unavailableQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, unavailableQuest)
            assert.is_nil(AvailableQuests.__availableQuests[unavailableQuest])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][unavailableQuest])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[unavailableQuest])

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, availableQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, availableQuest)
            assert.is_true(AvailableQuests.__availableQuests[availableQuest])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][availableQuest])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[availableQuest])

            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {unavailableQuest})
        end)

        it("should hide weekly quests that are not available", function()
            local availableQuest = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local unavailableQuest = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsWeeklyQuest = function() return true end
            _G.GetQuestID = function() return availableQuest end
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuest] = true
            AvailableQuests.__availableQuests[unavailableQuest] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuest] = true, [unavailableQuest] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, unavailableQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, unavailableQuest)
            assert.is_nil(AvailableQuests.__availableQuests[unavailableQuest])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][unavailableQuest])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[unavailableQuest])

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, availableQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, availableQuest)
            assert.is_true(AvailableQuests.__availableQuests[availableQuest])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][availableQuest])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[availableQuest])

            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {unavailableQuest})
        end)

        it("should not hide unavailable one-time quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return false end
            _G.GetQuestID = function() return QUEST_ID + 1 end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide any quest when dialog was closed", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            _G.GetQuestID = spy.new(function() return 0 end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should re-show quests that are incorrectly marked as unavailable", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            _G.GetQuestID = function() return QUEST_ID end
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            QuestieDB.GetQuest = function() return {Id = QUEST_ID, Starts = {NPC = {NPC_ID}}} end
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID] = true

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, QUEST_ID, "Test NPC", NPC_ID, "m_" .. NPC_ID, "NPC")
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should handle talking to an NPC without available quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            _G.GetQuestID = function() return QUEST_ID end
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.not_called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide blacklisted daily quests", function()
            local availableQuest = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local blacklistedQuest = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            _G.GetQuestID = function() return availableQuest end
            DailyQuestCommsBlacklist.IsBlacklisted = function(questId) return questId == blacklistedQuest end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuest] = true
            AvailableQuests.__availableQuests[blacklistedQuest] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuest] = true, [blacklistedQuest] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, blacklistedQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, blacklistedQuest)
            assert.is_true(AvailableQuests.__availableQuests[blacklistedQuest])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][blacklistedQuest])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[blacklistedQuest])
        end)

        it("should not hide daily quests outside the player's level range", function()
            local availableQuest = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local outOfLevelQuest = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.IsDailyQuest = function() return true end
            _G.GetQuestID = function() return availableQuest end
            QuestiePlayer.GetPlayerLevel = function() return 20 end
            QuestieLib.GetEffectiveQuestLevel = function(questId)
                if questId == outOfLevelQuest then return 60, 60, 0 end
                return 1, 1, 0
            end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuest] = true
            AvailableQuests.__availableQuests[outOfLevelQuest] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuest] = true, [outOfLevelQuest] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, outOfLevelQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, outOfLevelQuest)
            assert.is_true(AvailableQuests.__availableQuests[outOfLevelQuest])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][outOfLevelQuest])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[outOfLevelQuest])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)
    end)

    describe("ValidateAvailableQuestsFromQuestGreeting", function()
        local originalUnitGUID, originalActiveCount, originalAvailableCount, originalGreetingQuestID
        local originalFirstButton
        local activeCount, availableCount

        before_each(function()
            originalUnitGUID = _G.UnitGUID
            originalActiveCount = _G.GetNumActiveQuests
            originalAvailableCount = _G.GetNumAvailableQuests
            originalGreetingQuestID = QuestieCompat.GetQuestGreetingQuestID
            originalFirstButton = _G.QuestTitleButton1
            _G.QuestTitleButton1 = nil
            activeCount, availableCount = 0, 0
            _G.GetNumActiveQuests = function() return activeCount end
            _G.GetNumAvailableQuests = function() return availableCount end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return QUEST_ID end)
        end)

        after_each(function()
            _G.UnitGUID = originalUnitGUID
            _G.GetNumActiveQuests = originalActiveCount
            _G.GetNumAvailableQuests = originalAvailableCount
            QuestieCompat.GetQuestGreetingQuestID = originalGreetingQuestID
            _G.QuestTitleButton1 = originalFirstButton
        end)

        it("should hide daily quests that are not available", function()
            local availableQuestId = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local unavailableQuestId = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return availableQuestId end)
            availableCount = 1
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuestId] = true
            AvailableQuests.__availableQuests[unavailableQuestId] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuestId] = true, [unavailableQuestId] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called_with(1, false, "Creature-0-0-0-0-" .. NPC_ID .. "-0")
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, availableQuestId)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, availableQuestId)
            assert.is_true(AvailableQuests.__availableQuests[availableQuestId])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][availableQuestId])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[availableQuestId])

            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, unavailableQuestId)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, unavailableQuestId)
            assert.is_nil(AvailableQuests.__availableQuests[unavailableQuestId])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][unavailableQuestId])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[unavailableQuestId])

            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {unavailableQuestId})
        end)

        it("should hide weekly quests that are not available", function()
            local availableQuestId = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local unavailableQuestId = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return availableQuestId end)
            availableCount = 1
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            QuestieDB.IsWeeklyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuestId] = true
            AvailableQuests.__availableQuests[unavailableQuestId] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuestId] = true, [unavailableQuestId] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called_with(1, false, "Creature-0-0-0-0-" .. NPC_ID .. "-0")
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, availableQuestId)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, availableQuestId)
            assert.is_true(AvailableQuests.__availableQuests[availableQuestId])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][availableQuestId])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[availableQuestId])

            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, unavailableQuestId)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, unavailableQuestId)
            assert.is_nil(AvailableQuests.__availableQuests[unavailableQuestId])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][unavailableQuestId])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[unavailableQuestId])

            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {unavailableQuestId})
        end)

        it("should not hide one-time quests that are not available", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            QuestieDB.IsDailyQuest = function() return false end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide active quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return QUEST_ID end)
            activeCount = 1
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide quests when a greeting quest cannot be resolved to an ID", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return 0 end)
            availableCount = 1
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called_with(1, false, "Creature-0-0-0-0-" .. NPC_ID .. "-0")
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should re-show quests that are incorrectly marked as unavailable", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            availableCount = 1
            QuestieDB.GetQuest = function() return {Id = QUEST_ID, Starts = {NPC = {NPC_ID}}} end
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID] = true

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieTooltips.RegisterQuestStartTooltip).was.called_with(QuestieTooltips, QUEST_ID, "Test NPC", NPC_ID, "m_" .. NPC_ID, "NPC")
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should handle talking to an NPC without available quests", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.not_called()
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("should not hide blacklisted daily quests", function()
            local availableQuestId = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local blacklistedQuestId = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return availableQuestId end)
            availableCount = 1
            QuestieDB.IsDailyQuest = function() return true end
            DailyQuestCommsBlacklist.IsBlacklisted = function(questId) return questId == blacklistedQuestId end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuestId] = true
            AvailableQuests.__availableQuests[blacklistedQuestId] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuestId] = true, [blacklistedQuestId] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, blacklistedQuestId)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, blacklistedQuestId)
            assert.is_true(AvailableQuests.__availableQuests[blacklistedQuestId])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][blacklistedQuestId])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[blacklistedQuestId])
        end)

        it("should not hide daily quests outside the player's level range", function()
            local availableQuestId = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local outOfLevelQuestId = QUEST_ID
            _G.UnitGUID = function() return "Creature-0-0-0-0-" .. NPC_ID .. "-0" end
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return availableQuestId end)
            availableCount = 1
            QuestieDB.IsDailyQuest = function() return true end
            QuestiePlayer.GetPlayerLevel = function() return 20 end
            QuestieLib.GetEffectiveQuestLevel = function(questId)
                if questId == outOfLevelQuestId then return 60, 60, 0 end
                return 1, 1, 0
            end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[availableQuestId] = true
            AvailableQuests.__availableQuests[outOfLevelQuestId] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[availableQuestId] = true, [outOfLevelQuestId] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, outOfLevelQuestId)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, outOfLevelQuestId)
            assert.is_true(AvailableQuests.__availableQuests[outOfLevelQuestId])
            assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][outOfLevelQuestId])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[outOfLevelQuestId])
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)
        it("reads active and available quests without numbered buttons or a selected target", function()
            local npcGuid = "Creature-0-0-0-0-" .. NPC_ID .. "-0"
            _G.UnitGUID = spy.new(function(unit)
                if unit == "npc" then return npcGuid end
            end)
            activeCount, availableCount = 1, 1
            local questIds = {1234, 5678}
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return table.remove(questIds, 1) end)
            QuestieDB.IsDailyQuest = function() return true end
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[1234] = true
            AvailableQuests.__availableQuests[5678] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[1234] = true, [5678] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(_G.UnitGUID).was.called_with("npc")
            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called(2)
            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called_with(1, true, npcGuid)
            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called_with(1, false, npcGuid)
            assert.are_same({[1234] = true, [5678] = true}, AvailableQuests.__availableQuests)
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)

        it("re-shows known quests but waits for a complete list before hiding or caching the NPC", function()
            local npcGuid = "Creature-0-0-0-0-" .. NPC_ID .. "-0"
            _G.UnitGUID = function() return npcGuid end
            activeCount, availableCount = 1, 1
            local questIds = {1234, 0, 1234, 5678}
            QuestieCompat.GetQuestGreetingQuestID = spy.new(function() return table.remove(questIds, 1) end)
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            QuestieDB.GetQuest = function() return {Id = 1234, Starts = {NPC = {NPC_ID}}} end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RegisterQuestStartTooltip = spy.new(function() end)
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__unavailableQuestsDeterminedByTalking[1234] = true
            AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID] = {[1234] = true}
            AvailableQuests.__availableQuests[5678] = true
            AvailableQuests.__availableQuests[9999] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[5678] = true, [9999] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.is_true(AvailableQuests.__availableQuests[1234])
            assert.is_nil(AvailableQuests.__unavailableQuestsDeterminedByTalking[1234])
            assert.is_nil(AvailableQuests.__unavailableDailyQuestsByNpc[NPC_ID][1234])
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called(4)
            assert.are_same({[1234] = true, [5678] = true}, AvailableQuests.__availableQuests)
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, 9999)
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called_with(NPC_ID, {9999})

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()
            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.called(4)
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.called(1)
        end)

        it("does not query or hide quests when the greeting NPC is absent", function()
            _G.UnitGUID = spy.new(function() return nil end)
            QuestieDB.IsDailyQuest = function() return true end
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            AvailableQuests.ValidateAvailableQuestsFromQuestGreeting()

            assert.spy(_G.UnitGUID).was.called_with("npc")
            assert.spy(QuestieCompat.GetQuestGreetingQuestID).was.not_called()
            assert.is_true(AvailableQuests.__availableQuests[QUEST_ID])
            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            assert.spy(DailyQuestComms.BroadcastUnavailableDailyQuests).was.not_called()
        end)
    end)

    describe("RecreateFailedQuest", function()
        it("should reset lastNpcGuid so the same NPC can be validated again", function()
            local npcGuid = "Creature-0-0-0-0-" .. NPC_ID .. "-0"
            _G.UnitGUID = function() return npcGuid end
            QuestieDB.IsDailyQuest = function() return true end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
            QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            DailyQuestComms.BroadcastUnavailableDailyQuests = spy.new(function() end)
            AvailableQuests.__availableQuests[QUEST_ID] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}

            -- First validation caches lastNpcGuid
            AvailableQuests.ValidateAvailableQuestsFromGossipShow()
            assert.spy(QuestieCompat.GetAvailableQuests).was.called(1)

            -- RecreateFailedQuest should reset lastNpcGuid
            ---@diagnostic disable-next-line: missing-fields
            AvailableQuests.RecreateFailedQuest({Id = QUEST_ID, Starts = {}})

            -- Second validation with the same NPC GUID should now run again
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[QUEST_ID] = true}
            AvailableQuests.ValidateAvailableQuestsFromGossipShow()
            assert.spy(QuestieCompat.GetAvailableQuests).was.called(2)
        end)
    end)

    describe("RemoveQuestsForToday", function()
        it("should remove quests", function()
            local firstQuest = QUEST_ID
            QUEST_ID = QUEST_ID + 1
            local secondQuest = QUEST_ID
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            QuestieTooltips.RegisterQuestStartTooltip = function() end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            AvailableQuests.__availableQuests[firstQuest] = true
            AvailableQuests.__availableQuests[secondQuest] = true
            AvailableQuests.__availableQuestsByNpc[NPC_ID] = {[firstQuest] = true, [secondQuest] = true}

            AvailableQuests.RemoveQuestsForToday(NPC_ID, {firstQuest, secondQuest})

            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, firstQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, firstQuest)
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, secondQuest)
            assert.spy(QuestieTooltips.RemoveQuest).was.called_with(QuestieTooltips, secondQuest)
            assert.is_nil(AvailableQuests.__availableQuests[firstQuest])
            assert.is_nil(AvailableQuests.__availableQuests[secondQuest])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][firstQuest])
            assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID][secondQuest])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[firstQuest])
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[secondQuest])
        end)

        it("should mark quests as unavailable even when they are not yet available", function()
            QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Test NPC"} end
            QuestieTooltips.RegisterQuestStartTooltip = function() end
            QuestieTooltips.RemoveQuest = spy.new(function() end)
            QuestieMap.UnloadQuestFrames = spy.new(function() end)

            AvailableQuests.RemoveQuestsForToday(NPC_ID, {QUEST_ID})

            assert.spy(QuestieMap.UnloadQuestFrames).was.not_called_with(QuestieMap, QUEST_ID)
            assert.spy(QuestieTooltips.RemoveQuest).was.not_called_with(QuestieTooltips, QUEST_ID)
            assert.are_same(AvailableQuests.__availableQuests, {})
            assert.are_same(AvailableQuests.__availableQuestsByNpc, {})
            assert.is_true(AvailableQuests.__unavailableQuestsDeterminedByTalking[QUEST_ID])
        end)
    end)

    describe("CalculateAndDrawAll", function()
        it("should start a pass immediately when none is running", function()
            local passCount = 0
            ThreadLib.Thread = function()
                passCount = passCount + 1
            end

            AvailableQuests.CalculateAndDrawAll()

            assert.are_equal(1, passCount)
        end)

        it("should refresh the Journey once the available quests are calculated", function()
            local finish
            ThreadLib.Thread = function(_, _, _, callback) finish = callback end
            AvailableQuests.CalculateAndDrawAll()
            assert.spy(JourneyWindow.Refresh).was.not_called()

            finish()

            assert.spy(JourneyWindow.Refresh).was.called(1)
        end)

        it("should only refresh the Journey after the last of several passes", function()
            local finish
            ThreadLib.Thread = function(_, _, _, callback) finish = callback end
            AvailableQuests.CalculateAndDrawAll()
            AvailableQuests.CalculateAndDrawAll() -- queued

            finish()
            assert.spy(JourneyWindow.Refresh).was.not_called()

            finish()
            assert.spy(JourneyWindow.Refresh).was.called(1)
        end)

        it("should not refresh the Journey before a pass that a callback started is done", function()
            local finish
            ThreadLib.Thread = function(_, _, _, callback) finish = callback end
            AvailableQuests.CalculateAndDrawAll(function() AvailableQuests.CalculateAndDrawAll() end)

            finish()
            assert.spy(JourneyWindow.Refresh).was.not_called()

            finish()
            assert.spy(JourneyWindow.Refresh).was.called(1)
        end)

        it("should queue a second call instead of starting a new pass while one is running", function()
            local passCount = 0
            ThreadLib.Thread = function()
                passCount = passCount + 1
            end

            AvailableQuests.CalculateAndDrawAll()
            AvailableQuests.CalculateAndDrawAll()
            AvailableQuests.CalculateAndDrawAll()

            -- Only one pass started; the other two are coalesced into a single queued follow-up
            assert.are_equal(1, passCount)
            local _, queued = AvailableQuests.__getPassState()
            assert.is_true(queued)
        end)

        it("should start the queued pass once the running pass completes", function()
            local passCount = 0
            local firstCallback

            -- First call: capture callback without running the body
            ThreadLib.Thread = function(_, _, _, cb)
                passCount = passCount + 1
                firstCallback = cb
            end
            AvailableQuests.CalculateAndDrawAll()

            -- Second call while first is in flight — should queue, not start
            AvailableQuests.CalculateAndDrawAll()
            assert.are_equal(1, passCount)

            -- Complete the first pass — the queued pass should auto-start
            firstCallback()

            -- The queued pass was consumed (no longer queued) and a new pass has started
            assert.are_equal(2, passCount)
            local _, queued = AvailableQuests.__getPassState()
            assert.is_false(queued)
        end)

        it("should fire a callback after the pass it was registered with completes", function()
            local result = 0
            local firstCallback

            ThreadLib.Thread = function(_, _, _, cb)
                firstCallback = cb
            end

            AvailableQuests.CalculateAndDrawAll(function() result = result + 1 end)

            -- Callback has not fired yet (pass still running)
            assert.are_equal(0, result)

            firstCallback()

            assert.are_equal(1, result)
        end)

        it("should fire callbacks from concurrent calls each after their respective pass", function()
            local results = {}
            local firstCallback, secondCallback

            ThreadLib.Thread = function(_, _, _, cb)
                if (not firstCallback) then
                    firstCallback = cb
                else
                    secondCallback = cb
                end
            end

            -- Both calls arrive while no pass is running — first starts immediately, second queues
            AvailableQuests.CalculateAndDrawAll(function() results[#results + 1] = "first" end)
            AvailableQuests.CalculateAndDrawAll(function() results[#results + 1] = "second" end)

            assert.are_equal(0, #results)

            -- Complete the first pass; the queued pass starts and "first" callback fires
            firstCallback()
            assert.are_same({"first"}, results)

            -- Complete the second pass; "second" callback fires
            secondCallback()
            assert.are_same({"first", "second"}, results)
        end)

        it("should reset passRunning when the pass coroutine errors", function()
            local capturedErrorCallback
            ThreadLib.Thread = function(_, _, _, _, errorCb)
                capturedErrorCallback = errorCb
            end

            AvailableQuests.CalculateAndDrawAll()

            local running = AvailableQuests.__getPassState()
            assert.is_true(running)

            capturedErrorCallback()

            running = AvailableQuests.__getPassState()
            assert.is_false(running)
        end)

        it("should start queued pass after a coroutine error", function()
            local passCount = 0
            local capturedErrorCallback

            ThreadLib.Thread = function(_, _, _, _, errorCb)
                passCount = passCount + 1
                capturedErrorCallback = errorCb
            end

            AvailableQuests.CalculateAndDrawAll()
            AvailableQuests.CalculateAndDrawAll() -- queued

            assert.are_equal(1, passCount)

            capturedErrorCallback() -- first pass errors; queued pass should start

            assert.are_equal(2, passCount)
            local _, queued = AvailableQuests.__getPassState()
            assert.is_false(queued)
        end)

        it("should not fire pending callbacks when the pass errors", function()
            local callbackFired = false
            local capturedErrorCallback

            ThreadLib.Thread = function(_, _, _, _, errorCb)
                capturedErrorCallback = errorCb
            end

            AvailableQuests.CalculateAndDrawAll(function() callbackFired = true end)

            capturedErrorCallback()

            assert.is_false(callbackFired)
        end)

        it("should handle callback errors without breaking pass cleanup", function()
            local successCallback = spy.new(function() error("callback error") end)
            local capturedSuccessCallback

            Questie.Error = spy.new(function() end)

            ThreadLib.Thread = function(_, _, _, cb)
                capturedSuccessCallback = cb
            end

            AvailableQuests.CalculateAndDrawAll(successCallback)

            capturedSuccessCallback()

            -- Callback was called despite the error
            assert.spy(successCallback).was.called()
            assert.spy(Questie.Error).was.called()

            local running = AvailableQuests.__getPassState()
            assert.is_false(running)
        end)

        it("should start queued pass even if callback errors", function()
            local passCount = 0

            Questie.Error = function() end

            ThreadLib.Thread = function(_, _, _, cb)
                passCount = passCount + 1
                if passCount == 1 then
                    cb() -- first pass completes, callback errors
                end
            end

            AvailableQuests.CalculateAndDrawAll(function() error("callback error") end)
            AvailableQuests.CalculateAndDrawAll() -- queued

            assert.are_equal(2, passCount)
        end)
    end)
    describe("composed Quest enumeration", function()
        local originalExpansion
        local originalIsSoD
        local originalGetFramesForQuest
        local submittedJobs

        before_each(function()
            originalExpansion = Expansions.Current
            originalIsSoD = Questie.IsSoD
            originalGetFramesForQuest = QuestieMap.GetFramesForQuest

            -- The availability pass captures these at load, so this describe loads AvailableQuests again.
            QuestieDB.IsDoable = function() return true end
            QuestieDB.IsComplete = function() return 0 end
            QuestieLoader:ImportModule("AvailableQuests").IsLevelRequirementsFulfilled = function() return true end
            dofile("Modules/Quest/AvailableQuests/AvailableQuests.lua")
            AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
            AvailableQuests.Initialize()
            TestUtils.clearTable(AvailableQuests.__availableQuests)
            TestUtils.clearTable(AvailableQuests.__availableQuestsByNpc)
            TestUtils.clearTable(AvailableQuests.__unavailableQuestsDeterminedByTalking)

            local mock = LoadQuestieDBMock()
            local questKeys = mock.lib.Meta.QuestMeta.questKeys
            mock.SetBaseRow("Quest", 2, {[questKeys.name] = "Sharptalon's Claw"})
            mock.SetBaseRow("Quest", 3, {[questKeys.name] = "Webwood Venom"})
            mock.SetBaseRow("Quest", 4, {[questKeys.name] = "Already Complete"})
            mock.SetBaseRow("Quest", 5, {[questKeys.name] = "Blacklisted"})
            QuestieDB.QuestPointers = mock.lib.Quest.GetAllIds(true)
            QuestieDB.autoBlacklist = {}
            QuestieDB.IsRepeatable = function() return false end
            QuestieDB.IsPvPQuest = function() return false end
            QuestieDB.IsDungeonQuest = function() return false end
            QuestieDB.IsRaidQuest = function() return false end
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {[5] = true}
            QuestieLoader:ImportModule("QuestieQuestBlacklist").AQWarEffortQuests = {}
            Questie.db.char.complete = {[4] = true}
            Questie.db.char.hidden = {}
            Expansions.Current = Expansions.Tbc
            Questie.IsSoD = false
            IsleOfQuelDanas.quests = {}
            ActiveQuests.Reset()
            QuestiePlayer.GetPlayerLevel = function() return 60 end
            QuestieMap.questIdFrames = {}
            QuestieMap.GetFramesForQuest = function() return {} end

            submittedJobs = {}
            ThreadLib.Thread = function(threadFunction, _, _, _, _, threadName)
                table.insert(submittedJobs, {threadFunction = threadFunction, threadName = threadName})
                return {Cancel = function() end}
            end
        end)

        after_each(function()
            Expansions.Current = originalExpansion
            Questie.IsSoD = originalIsSoD
            QuestieMap.GetFramesForQuest = originalGetFramesForQuest
        end)

        it("marks every doable Quest from the provider-backed QuestPointers as available", function()
            AvailableQuests.CalculateAndDrawAll()
            -- The first job is the calculation pass; it submits one draw job per available quest.
            assert.are_same("AvailableQuests.CalculateAndDrawAll", submittedJobs[1].threadName)
            submittedJobs[1].threadFunction()

            assert.are_same({[2] = true, [3] = true}, AvailableQuests.__availableQuests)
            assert.are_same("_DrawAvailableQuest", submittedJobs[2].threadName)
            assert.are_same("_DrawAvailableQuest", submittedJobs[3].threadName)
            assert.is_nil(submittedJobs[4])
        end)

        describe("Isle of Quel'Danas quests on Era", function()
            local originalGlobalPhase
            local originalProfilePhase

            before_each(function()
                originalGlobalPhase = Questie.db.global.isleOfQuelDanasPhase
                originalProfilePhase = Questie.db.profile.isleOfQuelDanasPhase
                Expansions.Current = Expansions.Era
                IsleOfQuelDanas.quests = {{}, {}, {[2] = true}}
            end)

            after_each(function()
                Questie.db.global.isleOfQuelDanasPhase = originalGlobalPhase
                Questie.db.profile.isleOfQuelDanasPhase = originalProfilePhase
            end)

            it("hides the quests of the global phase and ignores a stale profile phase", function()
                Questie.db.global.isleOfQuelDanasPhase = 3
                Questie.db.profile.isleOfQuelDanasPhase = 1

                AvailableQuests.CalculateAndDrawAll()
                submittedJobs[1].threadFunction()

                assert.are_same({[3] = true}, AvailableQuests.__availableQuests)
            end)

            it("hides the phase 1 quests while the global phase is not set", function()
                IsleOfQuelDanas.quests = {{[2] = true}, {}, {}}
                Questie.db.global.isleOfQuelDanasPhase = nil
                Questie.db.profile.isleOfQuelDanasPhase = 1 -- The former default, which Era relied on

                AvailableQuests.CalculateAndDrawAll()
                submittedJobs[1].threadFunction()

                assert.are_same({[3] = true}, AvailableQuests.__availableQuests)
            end)
        end)
    end)

    describe("greyed quests", function()
        local QUEST_A, QUEST_B = 2, 3
        local UnavailableQuests, QuestStartItems
        local originalGetFramesForQuest, originalUnloadQuestFrames, originalRemoveQuest, originalLowLevelStyle
        local originalLowLevelConstants
        local originals
        local submittedJobs
        local doable, levelFulfilled

        before_each(function()
            UnavailableQuests = QuestieLoader:ImportModule("UnavailableQuests")
            QuestStartItems = QuestieLoader:ImportModule("QuestStartItems")
            originals = {
                GetMissingStartItems = UnavailableQuests.GetMissingStartItems,
                GetLevelReason = UnavailableQuests.GetLevelReason,
                GetPreQuestReason = UnavailableQuests.GetPreQuestReason,
                startItems = QuestStartItems.startItems,
                hiddenStarts = QuestStartItems.hiddenStarts,
            }
            originalGetFramesForQuest = QuestieMap.GetFramesForQuest
            originalUnloadQuestFrames = QuestieMap.UnloadQuestFrames
            originalRemoveQuest = QuestieTooltips.RemoveQuest
            originalLowLevelStyle = Questie.db.profile.lowLevelStyle
            originalLowLevelConstants = {Questie.LOWLEVEL_NONE, Questie.LOWLEVEL_ALL, Questie.LOWLEVEL_OFFSET, Questie.LOWLEVEL_RANGE}

            doable, levelFulfilled = {}, {}
            -- The availability pass captures these at load, so this describe loads AvailableQuests again.
            QuestieDB.IsDoable = function(questId) return doable[questId] ~= false end
            QuestieDB.IsComplete = function() return 0 end
            QuestieLoader:ImportModule("AvailableQuests").IsLevelRequirementsFulfilled = function(questId)
                return levelFulfilled[questId] ~= false
            end
            dofile("Modules/Quest/AvailableQuests/AvailableQuests.lua")
            AvailableQuests = QuestieLoader:ImportModule("AvailableQuests")
            AvailableQuests.Initialize()
            TestUtils.clearTable(AvailableQuests.__availableQuests)
            TestUtils.clearTable(AvailableQuests.__availableQuestsByNpc)
            TestUtils.clearTable(AvailableQuests.__unavailableQuestsDeterminedByTalking)
            TestUtils.clearTable(AvailableQuests.__greyedQuests)

            UnavailableQuests.GetMissingStartItems = spy.new(function() return nil end)
            UnavailableQuests.GetLevelReason = spy.new(function() return nil end)
            UnavailableQuests.GetPreQuestReason = spy.new(function() return nil end)
            QuestStartItems.startItems = {}
            QuestStartItems.hiddenStarts = {}

            QuestieDB.QuestPointers = {[QUEST_A] = true, [QUEST_B] = true}
            QuestieDB.autoBlacklist = {}
            QuestieDB.IsRepeatable = function() return false end
            QuestieDB.IsPvPQuest = function() return false end
            QuestieDB.IsDungeonQuest = function() return false end
            QuestieDB.IsRaidQuest = function() return false end
            QuestieLoader:ImportModule("QuestieCorrections").hiddenQuests = {}
            QuestieLoader:ImportModule("QuestieQuestBlacklist").AQWarEffortQuests = {}
            Questie.db.char.complete = {}
            Questie.db.char.hidden = {}
            -- Questie.lua defines these and tests don't load it; unset, every style would compare equal
            Questie.LOWLEVEL_NONE, Questie.LOWLEVEL_ALL, Questie.LOWLEVEL_OFFSET, Questie.LOWLEVEL_RANGE = 1, 2, 3, 4
            Questie.db.profile.lowLevelStyle = Questie.LOWLEVEL_NONE
            Questie.db.profile.showUnavailableQuestsGreyed = true
            IsleOfQuelDanas.quests = {}
            ActiveQuests.Reset()
            QuestiePlayer.GetPlayerLevel = function() return 20 end
            QuestieMap.questIdFrames = {}
            QuestieMap.GetFramesForQuest = function() return {} end
            QuestieMap.UnloadQuestFrames = spy.new(function() end)
            QuestieTooltips.RemoveQuest = function() end

            submittedJobs = {}
            ThreadLib.Thread = function(threadFunction, _, _, callbackFunction, _, threadName)
                table.insert(submittedJobs, {threadFunction = threadFunction, callbackFunction = callbackFunction, threadName = threadName})
                return {Cancel = function() end}
            end
        end)

        after_each(function()
            UnavailableQuests.GetMissingStartItems = originals.GetMissingStartItems
            UnavailableQuests.GetLevelReason = originals.GetLevelReason
            UnavailableQuests.GetPreQuestReason = originals.GetPreQuestReason
            QuestStartItems.startItems = originals.startItems
            QuestStartItems.hiddenStarts = originals.hiddenStarts
            QuestieMap.GetFramesForQuest = originalGetFramesForQuest
            QuestieMap.UnloadQuestFrames = originalUnloadQuestFrames
            QuestieTooltips.RemoveQuest = originalRemoveQuest
            Questie.db.profile.lowLevelStyle = originalLowLevelStyle
            Questie.LOWLEVEL_NONE, Questie.LOWLEVEL_ALL, Questie.LOWLEVEL_OFFSET, Questie.LOWLEVEL_RANGE = unpack(originalLowLevelConstants, 1, 4)
            Questie.db.profile.showUnavailableQuestsGreyed = false
        end)

        local function RunPass()
            AvailableQuests.CalculateAndDrawAll()
            local pass = submittedJobs[1]
            pass.threadFunction()
            pass.callbackFunction()
            submittedJobs = {}
        end

        it("should not grey anything while the option is off", function()
            Questie.db.profile.showUnavailableQuestsGreyed = false
            doable[QUEST_B] = false
            UnavailableQuests.GetPreQuestReason = spy.new(function() return {kind = "preQuest", questIds = {QUEST_A}} end)

            RunPass()

            assert.are_same({[QUEST_A] = true}, AvailableQuests.__availableQuests)
            assert.are_same({}, AvailableQuests.__greyedQuests)
            assert.spy(UnavailableQuests.GetPreQuestReason).was.not_called()
            assert.spy(UnavailableQuests.GetMissingStartItems).was.not_called()
        end)

        it("should grey a quest whose pre-quest the player can do now", function()
            local reason = {kind = "preQuest", questIds = {QUEST_A}}
            doable[QUEST_B] = false
            local reachableA
            UnavailableQuests.GetPreQuestReason = spy.new(function(_, isReachable)
                reachableA = isReachable(QUEST_A)
                return reason
            end)

            RunPass()

            assert.are_same({[QUEST_A] = true}, AvailableQuests.__availableQuests)
            assert.are_equal(reason, AvailableQuests.__greyedQuests[QUEST_B])
            assert.is_true(reachableA)
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_B)
        end)

        it("should grey a quest a few levels above the player", function()
            local reason = {kind = "level", requiredLevel = 22}
            levelFulfilled[QUEST_B] = false
            UnavailableQuests.GetLevelReason = spy.new(function() return reason end)

            RunPass()

            assert.are_equal(reason, AvailableQuests.__greyedQuests[QUEST_B])
            assert.is_nil(AvailableQuests.__availableQuests[QUEST_B])
        end)

        it("should work out a quest's level reason once while the player's level stays the same", function()
            levelFulfilled[QUEST_B] = false
            UnavailableQuests.GetLevelReason = spy.new(function() return {kind = "level", requiredLevel = 22} end)

            RunPass()
            RunPass()

            assert.spy(UnavailableQuests.GetLevelReason).was.called(1)
            assert.are_same({kind = "level", requiredLevel = 22}, AvailableQuests.__greyedQuests[QUEST_B])

            QuestiePlayer.GetPlayerLevel = function() return 21 end
            RunPass()

            assert.spy(UnavailableQuests.GetLevelReason).was.called(2)
        end)

        it("should remember that a quest has no level reason", function()
            levelFulfilled[QUEST_B] = false

            RunPass()
            RunPass()

            assert.spy(UnavailableQuests.GetLevelReason).was.called(1)
            assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
        end)

        it("should not grey a level-blocked quest that is blocked for good otherwise", function()
            levelFulfilled[QUEST_B] = false
            doable[QUEST_B] = false
            UnavailableQuests.GetLevelReason = spy.new(function() return {kind = "level", requiredLevel = 22} end)

            RunPass()

            assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
        end)

        it("should not grey quests outside a set level range", function()
            Questie.db.profile.lowLevelStyle = Questie.LOWLEVEL_RANGE
            levelFulfilled[QUEST_B] = false
            UnavailableQuests.GetLevelReason = spy.new(function() return {kind = "level", requiredLevel = 22} end)

            RunPass()

            assert.spy(UnavailableQuests.GetLevelReason).was.not_called()
            assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
        end)

        it("should grey a quest above the player's level within a set level range", function()
            Questie.db.profile.lowLevelStyle = Questie.LOWLEVEL_RANGE
            QuestieLib.GetEffectiveQuestLevel = function(questId)
                if questId == QUEST_B then
                    return 25, 0, 0 -- requiredLevel missing in the data
                end
                return 18, 15, 0
            end

            RunPass()

            assert.are_same({kind = "level", requiredLevel = 25}, AvailableQuests.__greyedQuests[QUEST_B])
            assert.are_same({[QUEST_A] = true}, AvailableQuests.__availableQuests)
        end)

        it("should grey a quest the player has to carry an item for", function()
            UnavailableQuests.GetMissingStartItems = spy.new(function(questId)
                return questId == QUEST_B and {{247824, 1}} or nil
            end)

            RunPass()

            assert.are_same({kind = "startItem", items = {{247824, 1}}}, AvailableQuests.__greyedQuests[QUEST_B])
            assert.are_same({[QUEST_A] = true}, AvailableQuests.__availableQuests)
        end)

        it("should grey a quest that is only offered after hidden steps", function()
            QuestStartItems.hiddenStarts = {[QUEST_B] = true}

            RunPass()

            assert.are_same({kind = "hiddenStart"}, AvailableQuests.__greyedQuests[QUEST_B])
            assert.are_same({[QUEST_A] = true}, AvailableQuests.__availableQuests)
        end)

        it("should draw a quest with hidden steps normally once an NPC offers it", function()
            local originalUnitGUID, originalGetQuestID = _G.UnitGUID, _G.GetQuestID
            QuestStartItems.hiddenStarts = {[QUEST_B] = true}
            RunPass()
            QuestieMap.UnloadQuestFrames = spy.new(function() end)

            _G.UnitGUID = function() return nil end
            _G.GetQuestID = function() return QUEST_B end
            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()

            assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
            assert.is_true(AvailableQuests.__availableQuests[QUEST_B])
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_B)

            submittedJobs = {} -- the redraw's draw job
            RunPass()

            assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
            assert.is_true(AvailableQuests.__availableQuests[QUEST_B])
            _G.UnitGUID, _G.GetQuestID = originalUnitGUID, originalGetQuestID
        end)

        it("should remember a hidden-start offer made while the option is off", function()
            local originalUnitGUID, originalGetQuestID = _G.UnitGUID, _G.GetQuestID
            Questie.db.profile.showUnavailableQuestsGreyed = false
            QuestStartItems.hiddenStarts = {[QUEST_B] = true}
            RunPass()

            _G.UnitGUID = function() return nil end
            _G.GetQuestID = function() return QUEST_B end
            AvailableQuests.ValidateAvailableQuestsFromQuestDetail()
            _G.UnitGUID, _G.GetQuestID = originalUnitGUID, originalGetQuestID

            Questie.db.profile.showUnavailableQuestsGreyed = true
            RunPass()

            assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
            assert.is_true(AvailableQuests.__availableQuests[QUEST_B])
        end)

        it("should not grey a quest with hidden steps while the option is off", function()
            Questie.db.profile.showUnavailableQuestsGreyed = false
            QuestStartItems.hiddenStarts = {[QUEST_B] = true}

            RunPass()

            assert.are_same({}, AvailableQuests.__greyedQuests)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_B])
        end)

        it("should draw a quest normally again once it is no longer greyed", function()
            doable[QUEST_B] = false
            UnavailableQuests.GetPreQuestReason = spy.new(function() return {kind = "preQuest", questIds = {QUEST_A}} end)
            RunPass()
            QuestieMap.UnloadQuestFrames = spy.new(function() end)

            doable[QUEST_B] = nil
            RunPass()

            assert.are_same({}, AvailableQuests.__greyedQuests)
            assert.is_true(AvailableQuests.__availableQuests[QUEST_B])
            assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_B)
        end)

        it("should remove greyed quests when the option is turned off", function()
            doable[QUEST_B] = false
            UnavailableQuests.GetPreQuestReason = spy.new(function() return {kind = "preQuest", questIds = {QUEST_A}} end)
            RunPass()

            Questie.db.profile.showUnavailableQuestsGreyed = false
            RunPass()

            assert.are_same({}, AvailableQuests.__greyedQuests)
            assert.is_nil(AvailableQuests.__availableQuests[QUEST_B])
        end)

        describe("UpdateStartItemQuests", function()
            before_each(function()
                QuestStartItems.startItems = {[QUEST_B] = {{247824, 1}}}
            end)

            it("should draw a greyed quest normally once the player carries its item", function()
                AvailableQuests.__greyedQuests[QUEST_B] = {kind = "startItem", items = {{247824, 1}}}

                AvailableQuests.UpdateStartItemQuests()

                assert.is_nil(AvailableQuests.__greyedQuests[QUEST_B])
                assert.is_true(AvailableQuests.__availableQuests[QUEST_B])
                assert.spy(QuestieMap.UnloadQuestFrames).was.called_with(QuestieMap, QUEST_B)
            end)

            it("should grey an available quest once the player no longer carries its item", function()
                AvailableQuests.__availableQuests[QUEST_B] = true
                UnavailableQuests.GetMissingStartItems = function() return {{247824, 1}} end

                AvailableQuests.UpdateStartItemQuests()

                assert.are_same({kind = "startItem", items = {{247824, 1}}}, AvailableQuests.__greyedQuests[QUEST_B])
                assert.is_nil(AvailableQuests.__availableQuests[QUEST_B])
            end)

            it("should leave quests greyed for another reason alone", function()
                local reason = {kind = "level", requiredLevel = 22}
                AvailableQuests.__greyedQuests[QUEST_B] = reason

                AvailableQuests.UpdateStartItemQuests()

                assert.are_equal(reason, AvailableQuests.__greyedQuests[QUEST_B])
                assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            end)

            ---Starts a pass and runs its calculation, but leaves it running, as before its draws finished.
            local function StartPassAndReadBags()
                AvailableQuests.CalculateAndDrawAll()
                submittedJobs[1].threadFunction()
            end

            it("should queue a pass when the bags changed after the running pass read them", function()
                StartPassAndReadBags() -- the item is carried
                UnavailableQuests.GetMissingStartItems = function() return {{247824, 1}} end

                AvailableQuests.UpdateStartItemQuests()

                local passRunning, passQueued = AvailableQuests.__getPassState()
                assert.is_true(passRunning)
                assert.is_true(passQueued)
            end)

            it("should queue a pass even when an earlier bag update saw the same as now", function()
                UnavailableQuests.GetMissingStartItems = function() return {{247824, 1}} end
                AvailableQuests.UpdateStartItemQuests() -- missing
                UnavailableQuests.GetMissingStartItems = function() return nil end
                StartPassAndReadBags() -- carried
                UnavailableQuests.GetMissingStartItems = function() return {{247824, 1}} end

                AvailableQuests.UpdateStartItemQuests() -- missing again

                local _, passQueued = AvailableQuests.__getPassState()
                assert.is_true(passQueued)
            end)

            it("should not queue a pass when the bags match what the running pass read", function()
                StartPassAndReadBags()

                AvailableQuests.UpdateStartItemQuests()

                local passRunning, passQueued = AvailableQuests.__getPassState()
                assert.is_true(passRunning)
                assert.is_false(passQueued)
            end)

            it("should not queue a pass before the running pass read the bags", function()
                AvailableQuests.CalculateAndDrawAll() -- not calculated yet
                UnavailableQuests.GetMissingStartItems = function() return {{247824, 1}} end

                AvailableQuests.UpdateStartItemQuests()

                local _, passQueued = AvailableQuests.__getPassState()
                assert.is_false(passQueued)
                assert.spy(QuestieMap.UnloadQuestFrames).was.not_called()
            end)

            it("should do nothing while the option is off", function()
                Questie.db.profile.showUnavailableQuestsGreyed = false
                AvailableQuests.__greyedQuests[QUEST_B] = {kind = "startItem", items = {{247824, 1}}}

                AvailableQuests.UpdateStartItemQuests()

                assert.is_not_nil(AvailableQuests.__greyedQuests[QUEST_B])
            end)
        end)

        describe("DrawAvailableQuest", function()
            local originalGetNPC, originalDrawWorldIcon, originalRegisterQuestStartTooltip, originalGetQuestIcon

            before_each(function()
                originalGetNPC = QuestieDB.GetNPC
                originalDrawWorldIcon = QuestieMap.DrawWorldIcon
                originalRegisterQuestStartTooltip = QuestieTooltips.RegisterQuestStartTooltip
                originalGetQuestIcon = QuestieLib.GetQuestIcon
                QuestieDB.GetNPC = function() return {id = NPC_ID, name = "Sergeant", spawns = {[12] = {{24, 73}}}} end
                QuestieMap.DrawWorldIcon = spy.new(function() return {} end)
                QuestieTooltips.RegisterQuestStartTooltip = function() return "Sergeant" end
                QuestieLib.GetQuestIcon = function() return 6 end
            end)

            after_each(function()
                QuestieDB.GetNPC = originalGetNPC
                QuestieMap.DrawWorldIcon = originalDrawWorldIcon
                QuestieTooltips.RegisterQuestStartTooltip = originalRegisterQuestStartTooltip
                QuestieLib.GetQuestIcon = originalGetQuestIcon
            end)

            it("should draw a greyed quest's icons as unavailable and keep it from its NPC's offered quests", function()
                local reason = {kind = "startItem", items = {{247824, 1}}}
                AvailableQuests.__greyedQuests[QUEST_ID] = reason

                ---@diagnostic disable-next-line: missing-fields
                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {NPC = {NPC_ID}}})

                local data = QuestieMap.DrawWorldIcon.calls[1].vals[2]
                assert.is_true(data.Unavailable)
                assert.are_same(reason, data.UnavailableReason)
                assert.is_nil(AvailableQuests.__availableQuestsByNpc[NPC_ID] and AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            end)

            describe("Alt-click on a greyed quest's icon", function()
                local JourneyWindow, QuestieCompat
                local originalOpenEntity, originalGetItemInfo

                ---@param reason UnavailableReason
                ---@return fun(reason: UnavailableReason): boolean open What the drawn icon calls on an Alt-click
                local function DrawGreyed(reason)
                    AvailableQuests.__greyedQuests[QUEST_ID] = reason
                    ---@diagnostic disable-next-line: missing-fields
                    AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {NPC = {NPC_ID}}})
                    return QuestieMap.DrawWorldIcon.calls[1].vals[2].OpenUnavailableReason
                end

                before_each(function()
                    JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
                    QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
                    originalOpenEntity, originalGetItemInfo = JourneyWindow.OpenEntity, QuestieCompat.GetItemInfo
                    JourneyWindow.OpenEntity = spy.new(function() return true end)
                    QuestieCompat.GetItemInfo = function() return "Thunder Applejack", "|Hitem:247824|h[Thunder Applejack]|h" end
                    _G.ChatEdit_GetActiveWindow = function() return nil end
                    _G.ChatEdit_InsertLink = spy.new(function() end)
                end)

                after_each(function()
                    JourneyWindow.OpenEntity, QuestieCompat.GetItemInfo = originalOpenEntity, originalGetItemInfo
                end)

                it("should open the missing quest in the Journey", function()
                    local reason = {kind = "preQuest", questIds = {33, 34}}
                    assert.is_true(DrawGreyed(reason)(reason))

                    assert.spy(JourneyWindow.OpenEntity).was.called_with("quest", 33)
                end)

                it("should open the missing item in the Journey", function()
                    local reason = {kind = "startItem", items = {{247824, 1}}}
                    DrawGreyed(reason)(reason)

                    assert.spy(JourneyWindow.OpenEntity).was.called_with("item", 247824)
                    assert.spy(_G.ChatEdit_InsertLink).was.not_called()
                end)

                it("should leave the click to the icon when the Journey can't open, as in combat", function()
                    JourneyWindow.OpenEntity = spy.new(function() return false end)

                    local reason = {kind = "preQuest", questIds = {33}}
                    assert.is_false(DrawGreyed(reason)(reason))
                    QuestieMap.DrawWorldIcon = spy.new(function() return {} end)
                    local itemReason = {kind = "startItem", items = {{247824, 1}}}
                    assert.is_false(DrawGreyed(itemReason)(itemReason))
                end)

                it("should put the missing item's link into the chat while the player types there", function()
                    _G.ChatEdit_GetActiveWindow = function() return {} end
                    local reason = {kind = "startItem", items = {{247824, 1}}}
                    assert.is_true(DrawGreyed(reason)(reason))

                    assert.spy(_G.ChatEdit_InsertLink).was.called_with("|Hitem:247824|h[Thunder Applejack]|h")
                    assert.spy(JourneyWindow.OpenEntity).was.not_called()
                end)

                it("should show nothing for a level gap or hidden steps, so the click works as on any icon", function()
                    for _, reason in ipairs({{kind = "level", requiredLevel = 22}, {kind = "hiddenStart"}}) do
                        QuestieMap.DrawWorldIcon = spy.new(function() return {} end)
                        assert.is_false(DrawGreyed(reason)(reason))
                    end

                    assert.spy(JourneyWindow.OpenEntity).was.not_called()
                    assert.spy(_G.ChatEdit_InsertLink).was.not_called()
                end)
            end)

            it("should draw an available quest's icons normally and list it for its NPC", function()
                ---@diagnostic disable-next-line: missing-fields
                AvailableQuests.DrawAvailableQuest({Id = QUEST_ID, Starts = {NPC = {NPC_ID}}})

                local data = QuestieMap.DrawWorldIcon.calls[1].vals[2]
                assert.is_nil(data.Unavailable)
                assert.is_nil(data.OpenUnavailableReason)
                assert.is_true(AvailableQuests.__availableQuestsByNpc[NPC_ID][QUEST_ID])
            end)
        end)
    end)
end)
