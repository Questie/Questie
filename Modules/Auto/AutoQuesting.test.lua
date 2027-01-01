dofile("setupTests.lua")
dofile("Modules/Quest/ActiveQuests.lua")
dofile("Modules/Quest/DailyQuests/DailyQuests.lua")
dofile("Modules/Quest/BreadcrumbQuests.lua")

local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@param override GossipQuestUIInfo
local function getAvailableTestQuest(override)
    return {
        title = override.title or "Test Quest",
        questLevel = override.questLevel or 1,
        isTrivial = override.isTrivial or false,
        frequency = override.frequency or 1,
        repeatable = override.repeatable or false,
        isLegendary = override.isLegendary or false,
        isIgnored = override.isIgnored or false,
        isImportant = override.isImportant or false,
        isMeta = override.isMeta or false,
        questID = override.questID or 0,
    }
end

---@param override GossipQuestUIInfo
local function getActiveTestQuest(override)
    return {
        title = override.title or "Test Quest",
        questLevel = override.questLevel or 1,
        isTrivial = override.isTrivial or false,
        frequency = override.frequency or 1,
        repeatable = override.repeatable or false,
        isComplete = override.isComplete or false,
        isLegendary = override.isLegendary or false,
        isIgnored = override.isIgnored or false,
        questID = override.questID or 0,
    }
end

describe("AutoQuesting", function()
    ---@type AutoQuesting
    local AutoQuesting
    ---@type QuestieDB
    local QuestieDB

    before_each(function()
        Questie.db.profile.autocomplete = true
        Questie.db.profile.autoAccept = {
            enabled = true,
            abandonBreadcrumbFollowup = false,
            trivial = false,
            repeatable = true,
            pvp = true,
            dungeon = true,
            rejectSharedInBattleground = false
        }
        Questie.db.profile.autoModifier = "disabled"
        Questie.Print = spy.new(function() end)
        QuestieCompat.GetAvailableQuests = spy.new(function() return {} end)
        QuestieCompat.SelectAvailableQuest = spy.new(function() end)
        QuestieCompat.GetActiveQuests = spy.new(function() return {} end)
        QuestieCompat.SelectActiveQuest = spy.new(function() end)

        _G.GossipFrame = nil
        _G.GossipFrameGreetingPanel = nil
        _G.QuestFrameGreetingPanel = nil
        _G.QuestFrameDetailPanel = nil
        _G.QuestFrameProgressPanel = nil
        _G.QuestFrameRewardPanel = nil
        _G.ImmersionFrame = nil
        _G.ImmersionContentFrame = nil

        _G.AcceptQuest = spy.new(function() end)
        _G.DeclineQuest = spy.new(function() end)
        _G.ConfirmAcceptQuest = spy.new(function() end)
        _G.SelectAvailableQuest = spy.new(function() end)
        _G.CompleteQuest = spy.new(function() end)
        _G.GetQuestID = function() return 0 end
        _G.IsQuestCompletable = spy.new(function() return true end)
        _G.GetNumQuestChoices = function() return 1 end
        _G.GetQuestReward = spy.new(function() end)
        _G.IsShiftKeyDown = function() return false end
        _G.UnitGUID = spy.new(function() end)

        _G.C_Timer = {
            After = function(_, callback)
                callback()
            end
        }

        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.questTagIds = {ESCORT = 84}
        QuestieDB.GetQuestTagInfo = function() end
        QuestieDB.IsDungeonQuest = function() return false end
        QuestieDB.IsRaidQuest = function() return false end
        QuestieDB.IsHeroicQuest = function() return false end
        _G.HaveQuestData = function() return true end
        dofile("Localization/l10n.lua")

        dofile("Modules/Auto/AutoQuesting.lua")
        AutoQuesting = QuestieLoader:ImportModule("AutoQuesting")
        AutoQuesting.private.disallowedNPCs = {}
        AutoQuesting.private.disallowedQuests = {
            accept = {},
            turnIn = {},
        }
        AutoQuesting.Reset()
    end)

    describe("NPC GUID restrictions", function()
        local originalIsSecretValue, originalUnitGUID, originalStrsplit
        local originalActiveCount, originalAvailableCount
        local npcGuid = "Creature-0-0-0-0-456-0"
        local guidIsSecret

        before_each(function()
            originalIsSecretValue, originalUnitGUID, originalStrsplit = _G.issecretvalue, _G.UnitGUID, _G.strsplit
            originalActiveCount, originalAvailableCount = _G.GetNumActiveQuests, _G.GetNumAvailableQuests
            guidIsSecret = true
            -- A public string tests guard routing; native secret restrictions require in-client verification.
            _G.issecretvalue = function(value) return value == npcGuid and guidIsSecret end
            _G.UnitGUID = function() return npcGuid end
            _G.strsplit = spy.new(originalStrsplit)
            _G.GetQuestID = spy.new(function() return 123 end)
            _G.GetNumActiveQuests = spy.new(function() return 0 end)
            _G.GetNumAvailableQuests = spy.new(function() return 1 end)
            QuestieCompat.GetAvailableQuests = spy.new(function() return {getAvailableTestQuest({questID = 123})} end)
            Questie.db.profile.autoAccept.trivial = true
        end)

        after_each(function()
            _G.issecretvalue, _G.UnitGUID, _G.strsplit = originalIsSecretValue, originalUnitGUID, originalStrsplit
            _G.GetNumActiveQuests, _G.GetNumAvailableQuests = originalActiveCount, originalAvailableCount
        end)

        for _, case in ipairs({
            {"OnQuestDetail", true},
            {"OnGossipShow", true},
            {"OnGossipShow", false},
            {"OnQuestGreeting", true},
            {"OnQuestGreeting", false},
        }) do
            local methodName, enabled = unpack(case)
            it(methodName .. " skips secret NPCs with automation " .. (enabled and "enabled" or "disabled"), function()
                Questie.db.profile.autoAccept.enabled = enabled
                Questie.db.profile.autocomplete = enabled

                AutoQuesting[methodName]()

                assert.spy(_G.strsplit).was.not_called()
                assert.spy(_G.GetQuestID).was.not_called()
                assert.spy(_G.GetNumActiveQuests).was.not_called()
                assert.spy(_G.GetNumAvailableQuests).was.not_called()
                assert.spy(QuestieCompat.GetAvailableQuests).was.not_called()
                assert.spy(QuestieCompat.GetActiveQuests).was.not_called()
                assert.spy(_G.AcceptQuest).was.not_called()
                assert.spy(_G.SelectAvailableQuest).was.not_called()
                assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
                assert.spy(QuestieCompat.SelectActiveQuest).was.not_called()
            end)
        end

        for _, methodName in ipairs({"OnGossipShow", "OnQuestGreeting"}) do
            it(methodName .. " resumes automation after the secret NPC's dialog closes", function()
                AutoQuesting[methodName]()
                guidIsSecret = false
                AutoQuesting.OnQuestDetail()
                assert.spy(_G.AcceptQuest).was.not_called()

                AutoQuesting.OnGossipClosed()
                AutoQuesting.OnQuestDetail()

                assert.spy(_G.AcceptQuest).was.called(1)
                assert.spy(_G.strsplit).was.called_with("-", npcGuid)
            end)
        end

        it("still accepts quests without a target when the secret-value API exists", function()
            _G.UnitGUID = function() return nil end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called(1)
            assert.spy(_G.strsplit).was.not_called()
        end)

        it("still honors public NPC exclusions without the secret-value API", function()
            _G.issecretvalue = nil

            AutoQuesting.OnQuestDetail()
            assert.spy(_G.AcceptQuest).was.called(1)

            AutoQuesting.private.disallowedNPCs[456] = true
            AutoQuesting.OnQuestDetail()
            assert.spy(_G.AcceptQuest).was.called(1)
        end)
    end)

    describe("dialog giver instead of selected target", function()
        local originalIsSecretValue, originalActiveCount, originalAvailableCount
        local secretGuid = "RESTRICTED_TARGET_GUID"
        local dialogGuid

        before_each(function()
            originalIsSecretValue = _G.issecretvalue
            originalActiveCount, originalAvailableCount = _G.GetNumActiveQuests, _G.GetNumAvailableQuests
            _G.issecretvalue = function(value) return value == secretGuid end
            dialogGuid = "Creature-0-0-0-0-456-0"
            _G.UnitGUID = spy.new(function(unit)
                if unit == "target" then return secretGuid end
                return dialogGuid
            end)
            _G.GetQuestID = function() return 123 end
            _G.GetNumActiveQuests = function() return 0 end
            _G.GetNumAvailableQuests = function() return 1 end
            Questie.db.profile.autoAccept.trivial = true
            QuestieCompat.GetAvailableQuests = function() return {getAvailableTestQuest({questID = 123})} end
        end)

        after_each(function()
            _G.issecretvalue = originalIsSecretValue
            _G.GetNumActiveQuests, _G.GetNumAvailableQuests = originalActiveCount, originalAvailableCount
        end)

        for _, case in ipairs({
            {"OnQuestDetail", "questnpc", "AcceptQuest"},
            {"OnQuestGreeting", "npc", "SelectAvailableQuest"},
            {"OnQuestProgress", "questnpc", "CompleteQuest"},
            {"OnQuestComplete", "questnpc", "GetQuestReward"},
        }) do
            local methodName, unit, action = unpack(case)
            it(methodName .. " retains automation with a readable giver and secret selected target", function()
                AutoQuesting[methodName]()
                assert.spy(_G.UnitGUID).was.called_with(unit)
                assert.spy(_G.UnitGUID).was.not_called_with("target")
                assert.spy(_G[action]).was.called(1)
            end)

            it(methodName .. " still honors the actual giver's exclusion", function()
                AutoQuesting.private.disallowedNPCs[456] = true
                AutoQuesting[methodName]()
                assert.spy(_G.UnitGUID).was.called_with(unit)
                assert.spy(_G[action]).was.not_called()
            end)

            it(methodName .. " does not substitute a readable target for a secret giver", function()
                _G.UnitGUID = function(token)
                    if token == "target" then return dialogGuid end
                    return secretGuid
                end
                AutoQuesting[methodName]()
                assert.spy(_G[action]).was.not_called()
            end)
        end

        it("keeps gossip selection working with a secret selected target", function()
            AutoQuesting.OnGossipShow()
            assert.spy(_G.UnitGUID).was.called_with("npc")
            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("accepts an item-started quest with no NPC even when the selected target is secret", function()
            dialogGuid = nil
            AutoQuesting.OnQuestDetail()
            assert.spy(_G.AcceptQuest).was.called(1)
            assert.spy(_G.UnitGUID).was.not_called_with("target")
        end)

        it("does not apply an NPC exclusion to a quest object with the same numeric ID", function()
            dialogGuid = "GameObject-0-0-0-0-456-0"
            AutoQuesting.private.disallowedNPCs[456] = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called(1)
        end)
    end)

    describe("OnQuestDetail", function()
        it("should accept quest", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            _G.GetQuestID = function() return 123 end
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
        end)

        it("should not accept quest when auto accept is disabled", function()
            Questie.db.profile.autoAccept.enabled = false

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept quest when auto modifier is held", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept quest when NPC is not allowed to accept quests from", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            AutoQuesting.private.disallowedNPCs[123] = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept quest when quest is not allowed to accept", function()
            _G.GetQuestID = function() return 123 end
            AutoQuesting.private.disallowedQuests.accept[123] = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept escort quest that is not in the disallowed list", function()
            _G.GetQuestID = function() return 123 end
            QuestieDB.questTagIds = {ESCORT = 84}
            QuestieDB.GetQuestTagInfo = function() return 84, "Escort" end
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should accept quest with a non-escort tag", function()
            _G.GetQuestID = function() return 123 end
            QuestieDB.questTagIds = {ESCORT = 84}
            QuestieDB.GetQuestTagInfo = function() return 1, "Elite" end
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called(1)
        end)

        it("should accept quest without tag info", function()
            _G.GetQuestID = function() return 123 end
            QuestieDB.questTagIds = {ESCORT = 84}
            QuestieDB.GetQuestTagInfo = function() end
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called(1)
        end)

        it("should not accept quest when questId is 0 - happens when some other addon is faster", function()
            _G.GetQuestID = function() return 0 end
            QuestieDB.QueryQuestSingle = spy.new()
            QuestieDB.IsRepeatable = spy.new()
            QuestieDB.IsPvPQuest = spy.new()

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
            assert.spy(QuestieDB.IsRepeatable).was.not_called()
            assert.spy(QuestieDB.IsRepeatable).was.not_called()
            assert.spy(QuestieDB.IsPvPQuest).was.not_called()
        end)

        it("should accept trivial quest when setting is enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            _G.GetQuestID = function() return 123 end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
        end)

        it("should not accept trivial quest when setting is disabled", function()
            _G.GetQuestID = function() return 123 end
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return true end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not re-allow trivial quest when repeatable and PvP checks pass", function()
            Questie.db.profile.autoAccept.repeatable = false
            Questie.db.profile.autoAccept.pvp = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return true end)
            QuestieDB.IsRepeatable = spy.new(function() return false end)
            QuestieDB.IsPvPQuest = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should accept repeatable quest when setting is enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.repeatable = true
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsRepeatable = spy.new()

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
            assert.spy(QuestieDB.IsRepeatable).was.not_called()
        end)

        it("should not accept repeatable quest when setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.repeatable = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsRepeatable = spy.new(function() return true end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
            assert.spy(QuestieDB.IsRepeatable).was.called_with(123)
        end)

        it("should not re-allow repeatable quest when PvP check passes", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.repeatable = false
            Questie.db.profile.autoAccept.pvp = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsRepeatable = spy.new(function() return true end)
            QuestieDB.IsPvPQuest = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should accept PvP quest when setting is enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.pvp = true
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsPvPQuest = spy.new()

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
            assert.spy(QuestieDB.IsPvPQuest).was.not_called()
        end)

        it("should not accept PvP quest when setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.pvp = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsPvPQuest = spy.new(function() return true end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
            assert.spy(QuestieDB.IsPvPQuest).was.called_with(123)
        end)

        it("should not accept dungeon quest when setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsDungeonQuest = spy.new(function() return true end)
            QuestieDB.IsRaidQuest = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept raid quest when dungeon setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsDungeonQuest = spy.new(function() return false end)
            QuestieDB.IsRaidQuest = spy.new(function() return true end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should accept dungeon quest when setting is enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = true
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsDungeonQuest = spy.new(function() return true end)
            QuestieDB.IsRaidQuest = spy.new(function() return false end)

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
        end)

        it("should not accept heroic quest when dungeon setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            _G.GetQuestID = function() return 123 end
            QuestieDB.IsHeroicQuest = function() return true end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept quest with unloaded data when dungeon setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            _G.GetQuestID = function() return 123 end
            _G.HaveQuestData = function() return false end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should accept untagged quest with loaded data when dungeon setting is disabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            _G.GetQuestID = function() return 123 end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
        end)

        it("should accept quest with unloaded data when dungeon setting is enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = true
            _G.GetQuestID = function() return 123 end
            _G.HaveQuestData = function() return false end

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
        end)

        it("should not accept PvP quests when setting is enabled but questId is 0 - happens when some other addon is faster", function()
            Questie.db.profile.autoAccept.pvp = false
            _G.GetQuestID = function() return 0 end
            QuestieDB.IsPvPQuest = spy.new()

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
            assert.spy(QuestieDB.IsPvPQuest).was.not_called()
        end)

        it("should accept an item quest without a giver in a battleground when shared quest rejection is enabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = function() return true end
            _G.UnitGUID = function() return nil end
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called(1)
            assert.spy(_G.DeclineQuest).was.not_called()
        end)

        it("should decline quest if player is in battleground and quest was shared by another player when setting is enabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = spy.new(function() return true end)
            _G.UnitGUID = spy.new(function() return "Player-0-0-0-0-0-0" end)
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.DeclineQuest).was.called()
            assert.spy(Questie.Print).was.called()
            assert.spy(_G.AcceptQuest).was.not_called()
            assert.spy(_G.UnitGUID).was.called_with("questnpc")
            assert.spy(_G.UnitInBattleground).was.called_with("player")
        end)

        it("should accept quest if player is in battleground and quest was shared by another player when setting is not enabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = spy.new(function() return true end)
            _G.UnitGUID = spy.new(function() return "Player-0-0-0-0-0-0" end)
            QuestieDB.QueryQuestSingle = spy.new(function() return 10 end)
            QuestieDB.IsTrivial = spy.new(function() return false end)
            Questie.db.profile.autoAccept.rejectSharedInBattleground = false

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
            assert.spy(_G.DeclineQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
            assert.spy(_G.UnitGUID).was.called(1)
            assert.spy(_G.UnitInBattleground).was.not_called()
        end)

        it("should accept quest if player is in battleground and quest was not shared by another player when setting is enabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = spy.new(function() return true end)
            _G.UnitGUID = spy.new(function() return "Creature-0-0-0-0-0-0" end)
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
            assert.spy(_G.DeclineQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
            assert.spy(_G.UnitGUID).was.called_with("questnpc")
            assert.spy(_G.UnitInBattleground).was.called_with("player")
        end)

        it("should accept quest if player is not in battleground and quest was shared by another player when setting is enabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = spy.new(function() return nil end)
            _G.UnitGUID = spy.new(function() return "Player-0-0-0-0-0-0" end)
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.called()
            assert.spy(_G.DeclineQuest).was.not_called()
            assert.spy(Questie.Print).was.not_called()
            assert.spy(_G.UnitGUID).was.called(1)
            assert.spy(_G.UnitInBattleground).was.called_with("player")
        end)

        it("should decline quest shared by another player in a battleground when auto accept is disabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = function() return true end
            _G.UnitGUID = function() return "Player-0-0-0-0-0-0" end
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.DeclineQuest).was.called(1)
            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept quest from a non-player in a battleground when auto accept is disabled", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = function() return true end
            _G.UnitGUID = function() return "Creature-0-0-0-0-0-0" end
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.DeclineQuest).was.not_called()
            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not decline quest shared by another player in a battleground when auto modifier is held", function()
            _G.GetQuestID = function() return 123 end
            _G.UnitInBattleground = function() return true end
            _G.UnitGUID = function() return "Player-0-0-0-0-0-0" end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autoAccept.rejectSharedInBattleground = true

            AutoQuesting.OnQuestDetail()

            assert.spy(_G.DeclineQuest).was.not_called()
            assert.spy(_G.AcceptQuest).was.not_called()
        end)
    end)

    describe("OnQuestGreeting", function()
        local originalGetQuestGreetingQuestID

        -- questLevels[i] is the Questie DB level of the greeting entry i; apiFlags[i] is what the client reports as trivial.
        local function setupGreeting(questLevels, apiFlags)
            _G.GetNumAvailableQuests = function() return #questLevels end
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            _G.GetAvailableQuestInfo = function(index) return apiFlags[index] end
            QuestieCompat.GetQuestGreetingQuestID = function(index) return 1000 + index end
            QuestieDB.QueryQuestSingle = function(questId) return questLevels[questId - 1000] end
            -- Stand-in for a low player level where level 0 or lower is grey and a level 1 quest is still green.
            QuestieDB.IsTrivial = function(questLevel) return questLevel ~= nil and questLevel < 1 end
        end

        before_each(function()
            originalGetQuestGreetingQuestID = QuestieCompat.GetQuestGreetingQuestID
            setupGreeting({5, 5}, {})
        end)

        after_each(function()
            QuestieCompat.GetQuestGreetingQuestID = originalGetQuestGreetingQuestID
            _G.GetAvailableQuestInfo = nil
        end)

        it("should accept quests", function()
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
        end)

        it("should skip a trivial quest and select the first non-trivial quest when trivial quests are not accepted", function()
            setupGreeting({0, 5}, {})
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called(1)
            assert.spy(_G.SelectAvailableQuest).was.called_with(2)
        end)

        it("should not select a quest when all available quests are trivial and trivial quests are not accepted", function()
            setupGreeting({0, -3}, {})
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should select the first quest even when trivial when trivial quests are accepted", function()
            setupGreeting({0, 5}, {})
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called(1)
            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
        end)

        it("should select a low-level quest the client flags as trivial when Questie does not consider it trivial", function()
            setupGreeting({1, 5}, {true, false})
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called(1)
            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
        end)

        it("should skip a quest Questie considers trivial when the client does not flag it", function()
            setupGreeting({0, 5}, {false, false})
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called(1)
            assert.spy(_G.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip a dungeon quest and select the next quest when dungeon quests are not accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            QuestieDB.IsDungeonQuest = function(questId) return questId == 1001 end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called(1)
            assert.spy(_G.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip a raid quest when dungeon quests are not accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            QuestieDB.IsRaidQuest = function(questId) return questId == 1001 end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(2)
        end)

        it("should not select a quest when all quests are dungeon quests and dungeon quests are not accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            QuestieDB.IsDungeonQuest = function() return true end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should select a dungeon quest when dungeon quests are accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = true
            QuestieDB.IsDungeonQuest = function() return true end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
        end)

        it("should accept a quest without a questId when dungeon quests are not accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            QuestieCompat.GetQuestGreetingQuestID = function() return 0 end
            QuestieDB.IsDungeonQuest = spy.new(function() return true end)

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
            assert.spy(QuestieDB.IsDungeonQuest).was.not_called()
        end)

        it("should skip a heroic quest when dungeon quests are not accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            QuestieDB.IsHeroicQuest = function(questId) return questId == 1001 end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip a quest with unloaded data when dungeon quests are not accepted", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.dungeon = false
            _G.HaveQuestData = function(questId) return questId ~= 1001 end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(2)
        end)

        it("should treat quests missing from the database as not trivial", function()
            setupGreeting({}, {})
            Questie.db.profile.autocomplete = false
            _G.GetNumAvailableQuests = function() return 2 end
            QuestieCompat.GetQuestGreetingQuestID = function() return 0 end
            Questie.db.profile.autoAccept.trivial = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
        end)

        it("should not accept quest when auto accept is disabled", function()
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should not accept quest when auto modifier is held", function()
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should not accept quest when NPC not allowed", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            AutoQuesting.private.disallowedNPCs[123] = true
            _G.SelectAvailableQuest = spy.new()
            Questie.db.profile.autoAccept.enabled = true
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should turn in quest", function()
            _G.GetNumActiveQuests = function() return 2 end
            _G.GetActiveTitle = function() return "Test Quest", true end
            _G.SelectActiveQuest = spy.new()
            _G.GetNumAvailableQuests = spy.new()

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectActiveQuest).was.called_with(1)
            assert.spy(_G.GetNumAvailableQuests).was.not_called()
        end)

        it("should turn in second quest when first is not complete", function()
            local isFirst = true
            _G.GetActiveTitle = function()
                if isFirst then
                    isFirst = false
                    return "Incomplete Quest", false
                else
                    return "Complete Quest", true
                end
            end
            _G.SelectActiveQuest = spy.new()

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectActiveQuest).was.called_with(2)
        end)

        it("should not turn in quest when auto turn in is disabled", function()
            _G.GetNumActiveQuests = function() return 2 end
            _G.SelectActiveQuest = spy.new()
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectActiveQuest).was.not_called()
        end)

        it("should not turn in quest when NPC not allowed", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            AutoQuesting.private.disallowedNPCs[123] = true
            _G.SelectAvailableQuest = spy.new()
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autocomplete = true

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectActiveQuest).was.not_called()
        end)
    end)

    describe("OnGossipShow", function()
        before_each(function()
            -- Stand-in for a low player level where quest level 0 or lower is grey and everything else is not trivial.
            QuestieDB.IsTrivial = function(questLevel) return questLevel ~= nil and questLevel <= 0 end
            QuestieDB.QueryQuestSingle = function() return nil end
        end)

        it("should accept available quest", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("should accept available quest when active quests are not complete", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            QuestieCompat.GetActiveQuests = function()
                return {getActiveTestQuest({})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
            assert.spy(QuestieCompat.SelectActiveQuest).was.not_called()
        end)

        it("should not accept available quest when auto accept is disabled", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            Questie.db.profile.autoAccept.enabled = false

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)

        it("should not accept available quest when auto modifier is held", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)

        it("should not accept available quest when NPC is not allowed to accept quests from", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            AutoQuesting.private.disallowedNPCs[123] = true
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)

        it("should accept trivial quest when setting is enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({isTrivial = true})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("should not accept trivial quest when setting is disabled", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({isTrivial = true, questLevel = 0})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)

        it("should skip trivial quest when setting is disabled and accept non-trivial", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({isTrivial = true, questLevel = 0}), getAvailableTestQuest({})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should select a quest the client flags as trivial when Questie does not consider it trivial", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({isTrivial = true, questLevel = 5}), getAvailableTestQuest({questLevel = 5})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called(1)
            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("should skip a quest Questie considers trivial when the client does not flag it", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({isTrivial = false, questLevel = 0}), getAvailableTestQuest({questLevel = 5})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called(1)
            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should use the database level of the quest over the level in the gossip entry", function()
            QuestieDB.QueryQuestSingle = function(questId) return questId == 11 and 0 or 5 end
            QuestieCompat.GetAvailableQuests = function()
                return {
                    getAvailableTestQuest({questID = 11, questLevel = 5}),
                    getAvailableTestQuest({questID = 12, questLevel = 0}),
                }
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called(1)
            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should fall back to the client flag when the gossip entry has no level", function()
            QuestieCompat.GetAvailableQuests = function()
                return {{questID = 0, isTrivial = true}, {questID = 0, isTrivial = false}}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called(1)
            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should accept repeatable quest when setting is enabled", function()
            Questie.db.profile.autoAccept.repeatable = true
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({repeatable = true})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("should not accept repeatable quest when setting is disabled", function()
            Questie.db.profile.autoAccept.repeatable = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({repeatable = true})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)

        it("should skip repeatable quest when setting is disabled and accept non-repeatable", function()
            Questie.db.profile.autoAccept.repeatable = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({repeatable = true}), getAvailableTestQuest({})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should accept PvP quest when setting is enabled", function()
            Questie.db.profile.autoAccept.pvp = true
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            QuestieDB.IsPvPQuest = spy.new(function() return true end)

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("should not accept PvP quest when setting is disabled", function()
            Questie.db.profile.autoAccept.pvp = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            QuestieDB.IsPvPQuest = spy.new(function() return true end)

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)

        it("should skip PvP quest when setting is disabled and accept non-PvP", function()
            Questie.db.profile.autoAccept.pvp = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({questID = 1}), getAvailableTestQuest({questID = 2})}
            end
            QuestieDB.IsPvPQuest = spy.new(function(questId) return questId == 1 end)

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip PvP quest when trivial and repeatable settings are enabled", function()
            Questie.db.profile.autoAccept.trivial = true
            Questie.db.profile.autoAccept.repeatable = true
            Questie.db.profile.autoAccept.pvp = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({questID = 1}), getAvailableTestQuest({questID = 2})}
            end
            QuestieDB.IsPvPQuest = spy.new(function(questId) return questId == 1 end)

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called_with(1)
            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip dungeon quest when setting is disabled and accept other quest", function()
            Questie.db.profile.autoAccept.dungeon = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({questID = 1}), getAvailableTestQuest({questID = 2})}
            end
            QuestieDB.IsDungeonQuest = spy.new(function(questId) return questId == 1 end)
            QuestieDB.IsRaidQuest = spy.new(function() return false end)

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip raid quest when dungeon setting is disabled and accept other quest", function()
            Questie.db.profile.autoAccept.dungeon = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({questID = 1}), getAvailableTestQuest({questID = 2})}
            end
            QuestieDB.IsDungeonQuest = function() return false end
            QuestieDB.IsRaidQuest = function(questId) return questId == 1 end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip heroic quest when dungeon setting is disabled and accept other quest", function()
            Questie.db.profile.autoAccept.dungeon = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({questID = 1}), getAvailableTestQuest({questID = 2})}
            end
            QuestieDB.IsHeroicQuest = function(questId) return questId == 1 end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should skip quest with unloaded data when dungeon setting is disabled and accept other quest", function()
            Questie.db.profile.autoAccept.dungeon = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({questID = 1}), getAvailableTestQuest({questID = 2})}
            end
            _G.HaveQuestData = function(questId) return questId ~= 1 end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(2)
        end)

        it("should accept gossip quest without questId when dungeon setting is disabled", function()
            Questie.db.profile.autoAccept.dungeon = false
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            _G.HaveQuestData = function() return false end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectAvailableQuest).was.called_with(1)
        end)

        it("should not turn in quest when no quest is complete", function()
            QuestieCompat.GetActiveQuests = function()
                return {getActiveTestQuest({})}
            end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.SelectActiveQuest).was.not_called()
        end)

        it("should not turn in quest when auto turn in is disabled", function()
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.GetActiveQuests).was.not_called()
            assert.spy(QuestieCompat.SelectActiveQuest).was.not_called()
        end)

        it("should not turn in quest when auto modifier is held", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.GetActiveQuests).was.not_called()
            assert.spy(QuestieCompat.GetAvailableQuests).was.not_called()
            assert.spy(QuestieCompat.SelectActiveQuest).was.not_called()
        end)

        it("should not turn in or accept quest when auto accept and turn in are disabled", function()
            Questie.db.profile.autoAccept.enabled = false
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnGossipShow()

            assert.spy(QuestieCompat.GetActiveQuests).was.not_called()
            assert.spy(QuestieCompat.SelectActiveQuest).was.not_called()
            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)
    end)

    describe("OnQuestProgress", function()
        it("should not complete quest when manual mode is active", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestProgress()

            assert.spy(_G.CompleteQuest).was.not_called()
        end)

        it("should not complete quest when auto turn in is disabled", function()
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnQuestProgress()

            assert.spy(_G.CompleteQuest).was.not_called()
        end)

        it("should not complete quest when quest is not completable", function()
            _G.IsQuestCompletable = function() return false end

            AutoQuesting.OnQuestProgress()

            assert.spy(_G.CompleteQuest).was.not_called()
        end)

        it("should not complete quest when NPC is not allowed for quest completion", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            AutoQuesting.private.disallowedNPCs[123] = true

            AutoQuesting.OnQuestProgress()

            assert.spy(_G.CompleteQuest).was.not_called()
        end)

        it("should not complete quest when quest is not allowed", function()
            _G.GetQuestID = function() return 123 end
            AutoQuesting.private.disallowedQuests.turnIn[123] = true

            AutoQuesting.OnQuestProgress()

            assert.spy(_G.CompleteQuest).was.not_called()
        end)
    end)

    describe("Protecting missable quests at turn-in and training", function()
        local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        local QuestieLink = QuestieLoader:ImportModule("QuestieLink")
        local originalCloseQuest, originalFlagged, originalLogIndex, originalQuestieLink
        local originalQuery, originalDoable, originalRepeatable, originalDaily, originalWeekly, originalPointers
        local originalLevel, originalEffectiveLevel
        local originalHasRace, originalHasClass, originalHidden, originalComplete
        local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")

        local function SetQuestFields(fields)
            QuestieDB.QuestPointers = fields
            QuestieDB.QueryQuestSingle = function(id, key) return (fields[id] or {})[key] end
        end

        before_each(function()
            originalCloseQuest = _G.CloseQuest
            originalFlagged, originalLogIndex = QuestieCompat.IsQuestFlaggedCompleted, QuestieCompat.GetQuestLogIndexByID
            originalQuestieLink = QuestieLink.GetQuestHyperLink
            originalQuery, originalDoable = QuestieDB.QueryQuestSingle, QuestieDB.IsDoable
            originalRepeatable, originalDaily, originalWeekly = QuestieDB.IsRepeatable, QuestieDB.IsDailyQuest, QuestieDB.IsWeeklyQuest
            originalPointers = QuestieDB.QuestPointers
            originalLevel, originalEffectiveLevel = QuestiePlayer.GetPlayerLevel, QuestieLib.GetEffectiveQuestLevel
            originalHasRace, originalHasClass = QuestiePlayer.HasRequiredRace, QuestiePlayer.HasRequiredClass
            originalHidden = QuestieCorrections.hiddenQuests
            originalComplete = Questie.db.char.complete
            Questie.db.char.complete = {}
            QuestieCorrections.hiddenQuests = {}
            QuestiePlayer.HasRequiredRace = function() return true end
            QuestiePlayer.HasRequiredClass = function() return true end

            Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = true
            _G.GetQuestID = function() return 94373 end
            _G.CloseQuest = spy.new(function() end)
            QuestieCompat.GetQuestLogIndexByID = function() return 0 end
            QuestieCompat.IsQuestFlaggedCompleted = function() return false end
            QuestieDB.QuestPointers = {[96243] = true, [960] = true}
            QuestieDB.QueryQuestSingle = function(questId, key)
                if key == "availableUntilCompleted" then
                    if questId == 96243 then return 94373 end
                    if questId == 960 then return 949 end
                elseif key == "name" then
                    return questId == 960 and "Onu is meditating" or "Call of Earth"
                end
            end
            QuestieLink.GetQuestHyperLink = function(_, questId)
                local name = QuestieDB.QueryQuestSingle(questId, "name")
                return name and "<" .. name .. " (" .. questId .. ")>"
            end
            QuestieDB.IsRepeatable = function(questId) return questId == 960 end
            QuestieDB.IsDailyQuest = function() return false end
            QuestieDB.IsWeeklyQuest = function() return false end
            QuestieDB.IsDoable = function() return true end
            QuestiePlayer.GetPlayerLevel = function() return 4 end
            QuestieLib.GetEffectiveQuestLevel = function() return 4, 4, 0 end
        end)

        after_each(function()
            _G.CloseQuest = originalCloseQuest
            QuestieCompat.IsQuestFlaggedCompleted, QuestieCompat.GetQuestLogIndexByID = originalFlagged, originalLogIndex
            QuestieLink.GetQuestHyperLink = originalQuestieLink
            QuestieDB.QueryQuestSingle, QuestieDB.IsDoable = originalQuery, originalDoable
            QuestieDB.IsRepeatable, QuestieDB.IsDailyQuest, QuestieDB.IsWeeklyQuest = originalRepeatable, originalDaily, originalWeekly
            QuestieDB.QuestPointers = originalPointers
            QuestiePlayer.GetPlayerLevel, QuestieLib.GetEffectiveQuestLevel = originalLevel, originalEffectiveLevel
            QuestiePlayer.HasRequiredRace, QuestiePlayer.HasRequiredClass = originalHasRace, originalHasClass
            QuestieCorrections.hiddenQuests = originalHidden
            Questie.db.char.complete = originalComplete
        end)

        describe("trainer purchases", function()
            local originalBuy, originalInfo, originalTooltip, originalEnum, originalSpell
            local purchases, tooltip
            local spellLink = "|cff71d5ff|Hspell:1229745|h[Pecera]|h|r"
            before_each(function()
                originalBuy, originalInfo = _G.BuyTrainerService, _G.GetTrainerServiceInfo
                originalTooltip, originalEnum, originalSpell = _G.C_TooltipInfo, _G.Enum, _G.C_Spell
                SetQuestFields({
                    [97904] = {name = "Camping 101: Fishing", requiredSpell = -1229745},
                    [12] = {requiredSpell = 99},
                })
                purchases = {}
                _G.BuyTrainerService = function(index)
                    purchases[#purchases + 1] = index
                    return index
                end
                _G.GetTrainerServiceInfo = function(index)
                    return index == 2 and "Pecera" or "Other", "available"
                end
                _G.Enum = {TooltipDataType = {Spell = 1, Item = 2}}
                tooltip = {type = 1, id = 1229745}
                _G.C_TooltipInfo = {GetTrainerService = function(index)
                    if index == 2 then return tooltip end
                    return {type = 1, id = 99}
                end}
                _G.C_Spell = {
                    GetSpellName = function(id) if id == 1229745 then return "Pecera" end end,
                    GetSpellLink = function(id) if id == 1229745 then return spellLink end end,
                }
                Questie.db.profile.autoAccept.enabled = false
                AutoQuesting.OnTrainerShow()
            end)

            after_each(function()
                AutoQuesting.OnTrainerClosed()
                _G.BuyTrainerService, _G.GetTrainerServiceInfo = originalBuy, originalInfo
                _G.C_TooltipInfo, _G.Enum, _G.C_Spell = originalTooltip, originalEnum, originalSpell
            end)

            it("skips only the risky service in Train All, even after repeated show events", function()
                AutoQuesting.OnTrainerShow()
                for index = 1, 3 do BuyTrainerService(index) end
                assert.are.same({1, 3}, purchases)
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Automatically prevented learning " .. spellLink
                    .. " because it would make <Camping 101: Fishing (97904)> unavailable.")
            end)

            it("matches localized recipes with an item tooltip and allows training after acceptance", function()
                tooltip = {type = 2, id = 279967}
                BuyTrainerService(2)
                assert.are.same({}, purchases)
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Automatically prevented learning " .. spellLink
                    .. " because it would make <Camping 101: Fishing (97904)> unavailable.")
                QuestieCompat.GetQuestLogIndexByID = function(id) return id == 97904 and 1 or 0 end
                assert.are.equal(2, BuyTrainerService(2))
                assert.are.same({2}, purchases)
            end)

            it("does not guess from the name when another spell is identified", function()
                tooltip = {type = 1, id = 99}
                BuyTrainerService(2)
                assert.are.same({2}, purchases)
            end)

            it("prints the localized trainer name when the client cannot provide a spell link", function()
                _G.C_Spell.GetSpellLink = function() return nil end
                BuyTrainerService(2)
                assert.are.same({}, purchases)
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Automatically prevented learning Pecera because it would make <Camping 101: Fishing (97904)> unavailable.")
            end)

            it("can identify a recipe by name while its tooltip is loading", function()
                tooltip = nil
                BuyTrainerService(2)
                assert.are.same({}, purchases)
                _G.GetTrainerServiceInfo = function() return nil, "available" end
                BuyTrainerService(2)
                assert.are.same({2}, purchases)
            end)

            it("allows completed, repeatable and ineligible quests and honors disabling protection", function()
                Questie.db.char.complete[97904] = true
                BuyTrainerService(2)
                Questie.db.char.complete[97904] = nil
                QuestieDB.IsRepeatable = function() return true end
                BuyTrainerService(2)
                QuestieDB.IsRepeatable = function() return false end
                QuestieDB.IsDoable = function() return false end
                BuyTrainerService(2)
                QuestieDB.IsDoable = function() return true end
                Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false
                BuyTrainerService(2)
                assert.are.same({2, 2, 2, 2}, purchases)
                assert.spy(Questie.Print).was.not_called()
            end)

            it("protects an attainable prerequisite route for an unrelated spell", function()
                SetQuestFields({[11] = {requiredSpell = -99, preQuestSingle = {12}}, [12] = {}})
                QuestieDB.IsDoable = function(id, _, _, _, state)
                    return id == 12 or (state.canFinishPrerequisites and state.canFinishPrerequisites({12}, false))
                end
                BuyTrainerService(1)
                assert.are.same({}, purchases)
            end)

            it("restores the previous buyer on close without overwriting a later addon", function()
                local cached = BuyTrainerService
                AutoQuesting.OnTrainerClosed()
                assert.are.equal(1, cached(1))
                assert.are.equal(2, BuyTrainerService(2))
                AutoQuesting.OnTrainerShow()
                local replacement = function() end
                _G.BuyTrainerService = replacement
                AutoQuesting.OnTrainerClosed()
                assert.are.equal(replacement, BuyTrainerService)
            end)
        end)

        it("closes the reward interaction before Questie can claim the reward", function()
            AutoQuesting.OnQuestComplete()

            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.not_called()
            assert.spy(Questie.Print).was.called_with(Questie,
                "Automatically prevented turning in quest <Call of Earth (94373)> because it would make these quests unavailable: <Call of Earth (96243)>. Accept them first.")
        end)

        it("protects manual turn-ins when autocomplete is off", function()
            Questie.db.profile.autocomplete = false
            Questie.db.profile.autoAccept.enabled = false
            _G.GetNumQuestChoices = function() return 2 end

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.CloseQuest).was.called(1)
        end)

        it("allows turn-ins when breadcrumb protection is off", function()
            Questie.db.profile.autoAccept.abandonBreadcrumbFollowup = false

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.CloseQuest).was.not_called()
            assert.spy(_G.GetQuestReward).was.called_with(1)
        end)

        it("protects eligible quests that the player manually hid", function()
            QuestieDB.IsDoable = function(questId, _, ignoreManuallyHidden)
                return questId == 96243 and ignoreManuallyHidden == true
            end

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.not_called()
        end)

        it("leaves repeatable Onu is meditating out of the protection", function()
            _G.GetQuestID = function() return 949 end

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.CloseQuest).was.not_called()
            assert.spy(_G.GetQuestReward).was.called_with(1)
        end)

        it("allows turn-in when the protected quest is already in the log", function()
            QuestieCompat.GetQuestLogIndexByID = function() return 5 end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.not_called()
            assert.spy(_G.GetQuestReward).was.called_with(1)
        end)

        it("allows turn-in when the protected quest is already completed", function()
            QuestieCompat.IsQuestFlaggedCompleted = function() return true end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.not_called()
            assert.spy(_G.GetQuestReward).was.called_with(1)
        end)

        it("allows turn-in below the minimum required level", function()
            QuestiePlayer.GetPlayerLevel = function() return 3 end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.not_called()
        end)

        it("allows turn-in when Questie considers the protected quest unavailable", function()
            QuestieDB.IsDoable = function() return false end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.not_called()
        end)

        it("blocks retries until the protected quest is accepted", function()
            AutoQuesting.OnQuestComplete()
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(2)
            assert.spy(_G.GetQuestReward).was.not_called()

            QuestieCompat.GetQuestLogIndexByID = function() return 5 end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(2)
            assert.spy(_G.GetQuestReward).was.called_with(1)
        end)

        it("protects each faction's Imperial Plate Armor before awarding A Blue Light Bargain", function()
            SetQuestFields({[7652] = {}, [10891] = {requiredRaces = 1, exclusiveTo = {7652}},
                [10892] = {requiredRaces = 2, exclusiveTo = {7652}}})
            _G.GetQuestID = function() return 7652 end
            for faction, introduction in ipairs({10891, 10892}) do
                QuestiePlayer.HasRequiredRace = function(mask) return not mask or mask == faction end
                QuestieCompat.IsQuestFlaggedCompleted = function() return false end
                _G.CloseQuest:clear()
                _G.GetQuestReward:clear()
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.not_called()

                QuestieCompat.IsQuestFlaggedCompleted = function(id) return id == introduction end
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.called(1)
            end
        end)

        it("protects the matching faction's provider breadcrumbs at reward time", function()
            local expansions = QuestieLoader:ImportModule("Expansions")
            local saved = expansions.Current
            expansions.Current = expansions.Wotlk
            local fields = {[13036] = {}, [11313] = {}, [11999] = {}}
            local leads = {{13226, 13036, 1}, {13227, 13036, 2}, {11302, 11313, 1}, {11312, 11313, 2}, {11996, 11999, 2}}
            for _, entry in ipairs(leads) do
                fields[entry[1]] = {requiredRaces = entry[3], breadcrumbForQuestId = entry[2]}
            end
            SetQuestFields(fields)
            for _, entry in ipairs(leads) do
                local lead, target, faction = unpack(entry)
                _G.GetQuestID = function() return target end
                QuestieDB.IsDoable = function(id) return fields[id].requiredRaces == faction end
                QuestieCompat.IsQuestFlaggedCompleted = function() return false end
                _G.CloseQuest:clear()
                _G.GetQuestReward:clear()
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.not_called()
                QuestieCompat.IsQuestFlaggedCompleted = function(id) return id == lead end
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.called(1)
            end
            expansions.Current = saved
        end)

        it("does not protect opposing routes at a direct Brood of Nozdormu ring turn-in", function()
            SetQuestFields({[8747] = {exclusiveTo = {8752, 8757}}, [8752] = {exclusiveTo = {8747, 8757}},
                [8757] = {exclusiveTo = {8747, 8752}}, [8748] = {preQuestSingle = {8747}, exclusiveTo = {8752, 8757}}})
            for _, id in ipairs({8747, 8752, 8757}) do
                _G.GetQuestID = function() return id end
                AutoQuesting.OnQuestComplete()
            end
            assert.spy(_G.CloseQuest).was.not_called()
            assert.spy(_G.GetQuestReward).was.called(3)
        end)

        it("protects optional active-parent quests Valik and Cultists Among Us", function()
            SetQuestFields({[533] = {childQuests = {535}}, [535] = {parentQuest = 533},
                [11789] = {childQuests = {11920}}, [11920] = {parentQuest = 11789},
                [800] = {}, [801] = {parentQuest = 800}})
            for _, pair in ipairs({{533, 535}, {11789, 11920}}) do
                local parent, child = unpack(pair)
                _G.GetQuestID = function() return parent end
                QuestieCompat.GetQuestLogIndexByID = function(id) return id == parent and 5 or 0 end
                QuestieCompat.IsQuestFlaggedCompleted = function() return false end
                _G.CloseQuest:clear()
                _G.GetQuestReward:clear()
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.not_called()

                QuestieCompat.IsQuestFlaggedCompleted = function(id) return id == child end
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.called(1)
            end
            _G.GetQuestID = function() return 800 end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.called(2)
        end)

        it("protects both Anglers introductions until a daily has completed the tracking quest", function()
            dofile("Modules/Quest/DailyQuests/QuestHubs.lua")
            local DailyQuests = QuestieLoader:ImportModule("DailyQuests")
            DailyQuests.Initialize()
            SetQuestFields({[31369] = {requiredRaces = 1, exclusiveTo = {31371}},
                [31370] = {requiredRaces = 2, exclusiveTo = {31371}}})
            for faction, introduction in ipairs({31369, 31370}) do
                QuestiePlayer.HasRequiredRace = function(mask) return not mask or mask == faction end
                QuestieCompat.IsQuestFlaggedCompleted = function() return false end
                _G.CloseQuest:clear()
                _G.GetQuestReward:clear()
                for _, daily in ipairs(DailyQuests.hubs.THE_ANGLERS.quests) do
                    _G.GetQuestID = function() return daily end
                    AutoQuesting.OnQuestComplete()
                end
                assert.spy(_G.CloseQuest).was.called(14)
                assert.spy(_G.GetQuestReward).was.not_called()

                _G.GetQuestID = function() return 30613 end
                QuestieCompat.IsQuestFlaggedCompleted = function(id) return id == introduction end
                AutoQuesting.OnQuestComplete()
                QuestieCompat.IsQuestFlaggedCompleted = function(id) return id == 31371 end
                AutoQuesting.OnQuestComplete()
                assert.spy(_G.CloseQuest).was.called(14)
                assert.spy(_G.GetQuestReward).was.called(2)
            end
        end)

        describe("quests turned in directly", function()
            local questFields

            before_each(function()
                _G.GetQuestID = function() return 6383 end
                Questie.db.char.complete[882] = true
                questFields = {
                    [235] = {name = "The Ashenvale Hunt", exclusiveTo = {742, 6382}},
                    [742] = {name = "The Ashenvale Hunt", exclusiveTo = {235, 6382}},
                    [6382] = {name = "The Ashenvale Hunt", exclusiveTo = {235, 742}, preQuestSingle = {882},
                        availableUntilCompleted = 6383},
                    [6383] = {name = "The Ashenvale Hunt", breadcrumbs = {235, 742}},
                }
                QuestieDB.QuestPointers = questFields
                QuestieDB.QueryQuestSingle = function(questId, key) return questFields[questId][key] end
                QuestieDB.IsDoable = function(id)
                    local quest = questFields[id]
                    for _, prerequisite in ipairs(quest.preQuestSingle or {}) do
                        if not Questie.db.char.complete[prerequisite] then return false end
                    end
                    for _, other in ipairs(quest.exclusiveTo or {}) do
                        if QuestieCompat.GetQuestLogIndexByID(other) > 0 or QuestieCompat.IsQuestFlaggedCompleted(other) then
                            return false
                        end
                    end
                    return true
                end
            end)

            it("ignores breadcrumbs without provider records", function()
                questFields[6383].breadcrumbs = {99999}
                questFields[6382].availableUntilCompleted = nil

                AutoQuesting.OnQuestComplete()

                assert.spy(_G.CloseQuest).was.not_called()
                assert.spy(_G.GetQuestReward).was.called_with(1)
            end)

            it("asks for one of the three mutually exclusive Ashenvale Hunt leads", function()
                Questie.db.profile.autocomplete = false

                AutoQuesting.OnQuestComplete()

                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.not_called()
                local expected = "Automatically prevented turning in quest <The Ashenvale Hunt (6383)>. Accept one of these quests first: <The Ashenvale Hunt (235)>, <The Ashenvale Hunt (6382)>, <The Ashenvale Hunt (742)>."
                assert.spy(Questie.Print).was.called_with(Questie, expected)
            end)

            it("allows the turn-in once any Ashenvale Hunt lead is accepted", function()
                for _, id in ipairs({235, 742, 6382}) do
                    QuestieCompat.GetQuestLogIndexByID = function(questId) return questId == id and 5 or 0 end
                    AutoQuesting.OnQuestComplete()
                end

                assert.spy(_G.CloseQuest).was.not_called()
                assert.spy(_G.GetQuestReward).was.called(3)
            end)

            it("keeps the plural instruction when the Ashenvale Hunt locks are independent", function()
                for _, id in ipairs({235, 742, 6382}) do questFields[id].exclusiveTo = nil end
                AutoQuesting.OnQuestComplete()
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Automatically prevented turning in quest <The Ashenvale Hunt (6383)> because it would make these quests unavailable: <The Ashenvale Hunt (235)>, <The Ashenvale Hunt (6382)>, <The Ashenvale Hunt (742)>. Accept them first.")
            end)

            it("describes a mix of independent and mutually exclusive quests without asking for all of them", function()
                questFields[235].exclusiveTo, questFields[742].exclusiveTo, questFields[6382].exclusiveTo = {742}, {235}, nil
                local names = "<The Ashenvale Hunt (235)>, <The Ashenvale Hunt (6382)>, <The Ashenvale Hunt (742)>."
                AutoQuesting.OnQuestComplete()
                assert.spy(Questie.Print).was.called_with(Questie,
                    "Automatically prevented turning in quest <The Ashenvale Hunt (6383)> because it would close these quest routes: " .. names)

                questFields[6383].breadcrumbs = {235, 742, 6382}
                QuestieCompat.GetQuestLogIndexByID = function(id) return id == 6383 and 1 or 0 end
                QuestieDB.IsDoable = function(_, _, _, ignored) return ignored == 6383 end
                AutoQuesting.OnQuestComplete()
                assert.spy(Questie.Print).was.called_with(Questie, "Abandon <The Ashenvale Hunt (6383)> first to reopen these quest routes: " .. names)
            end)

            it("allows the turn-in once an eligible breadcrumb is completed", function()
                QuestieCompat.IsQuestFlaggedCompleted = function(questId) return questId == 742 end
                QuestieDB.IsDoable = function(questId) return questId == 742 end

                AutoQuesting.OnQuestComplete()

                assert.spy(_G.CloseQuest).was.not_called()
                assert.spy(_G.GetQuestReward).was.called_with(1)
            end)

            it("checks outstanding breadcrumbs even when the quest was already in the log", function()
                QuestieCompat.GetQuestLogIndexByID = function(questId) return questId == 6383 and 5 or 0 end

                AutoQuesting.OnQuestComplete()

                assert.spy(_G.CloseQuest).was.called(1)
                assert.spy(_G.GetQuestReward).was.not_called()
            end)
        end)

        it("blocks an adopted Riverpaw Gnoll Bounty and explains how to reopen Westbrook", function()
            SetQuestFields({[11] = {name = "Riverpaw Gnoll Bounty"},
                [239] = {name = "Westbrook Garrison Needs Help!", exclusiveTo = {11}}})
            _G.GetQuestID = function() return 11 end
            QuestieCompat.GetQuestLogIndexByID = function(id) return id == 11 and 5 or 0 end
            QuestieDB.IsDoable = function(id, _, _, ignoredActiveBlocker) return id == 239 and ignoredActiveBlocker == 11 end

            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.not_called()
            assert.spy(Questie.Print).was.called_with(Questie,
                "Abandon <Riverpaw Gnoll Bounty (11)> first to make these quests available again: <Westbrook Garrison Needs Help! (239)>.")

            QuestieCompat.IsQuestFlaggedCompleted = function(id) return id == 239 end
            AutoQuesting.OnQuestComplete()
            assert.spy(_G.CloseQuest).was.called(1)
            assert.spy(_G.GetQuestReward).was.called(1)
        end)
    end)

    describe("OnQuestComplete", function()
        it("should not complete quest when manual mode is active", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.GetQuestReward).was.not_called()
        end)

        it("should not complete quest when manual mode is active and coming from gossip", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnGossipShow()
            _G.IsShiftKeyDown = function() return false end

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.GetQuestReward).was.not_called()
        end)

        it("should not complete quest when auto turn in is disabled", function()
            Questie.db.profile.autocomplete = false

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.GetQuestReward).was.not_called()
        end)

        it("should not complete quest when NPC is not allowed for quest completion", function()
            _G.UnitGUID = function() return "Creature-0-0-0-0-123-0" end
            AutoQuesting.private.disallowedNPCs[123] = true

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.GetQuestReward).was.not_called()
        end)

        it("should not complete quest when quest is not allowed", function()
            _G.GetQuestID = function() return 123 end
            AutoQuesting.private.disallowedQuests.turnIn[123] = true

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.GetQuestReward).was.not_called()
        end)

        it("should not complete quest when quest has multiple rewards", function()
            _G.GetNumQuestChoices = function() return 2 end

            AutoQuesting.OnQuestComplete()

            assert.spy(_G.GetQuestReward).was.not_called()
        end)
    end)

    describe("OnQuestAcceptConfirm", function()
        it("should confirm quest accept", function()
            AutoQuesting.OnQuestAcceptConfirm()

            assert.spy(_G.ConfirmAcceptQuest).was.called()
        end)

        it("should not confirm quest accept when auto accept is disabled", function()
            Questie.db.profile.autoAccept.enabled = false

            AutoQuesting.OnQuestAcceptConfirm()

            assert.spy(_G.ConfirmAcceptQuest).was.not_called()
        end)
    end)

    describe("OnQuestFinished", function()
        it("should reset when no frame exists", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.called()
        end)

        it("should not reset when auto run is active", function()
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when GossipFrame is visible", function()
            _G.GossipFrame = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when GossipFrameGreetingPanel is visible", function()
            _G.GossipFrameGreetingPanel = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when QuestFrameGreetingPanel is visible", function()
            _G.QuestFrameGreetingPanel = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when QuestFrameDetailPanel is visible", function()
            _G.QuestFrameDetailPanel = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when QuestFrameProgressPanel is visible", function()
            _G.QuestFrameProgressPanel = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when QuestFrameRewardPanel is visible", function()
            _G.QuestFrameRewardPanel = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when ImmersionFrame.TitleButtons is visible", function()
            _G.ImmersionFrame = {
                TitleButtons = {
                    IsVisible = function() return true end
                }
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)

        it("should not reset when ImmersionContentFrame is visible", function()
            _G.ImmersionContentFrame = {
                IsVisible = function() return true end
            }
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnQuestFinished()

            assert.spy(resetSpy).was.not_called()
        end)
    end)

    describe("OnGossipClosed", function()
        it("should reset when no frame exists", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipShow()
            AutoQuesting.OnGossipClosed()

            assert.spy(resetSpy).was.called()
        end)

        it("should not reset when auto run is active", function()
            local resetSpy = spy.on(AutoQuesting, "Reset")

            AutoQuesting.OnGossipClosed()

            assert.spy(resetSpy).was.not_called()
        end)
    end)

    describe("IsModifierHeld", function()
        it("should return true when auto modifier is shift and held", function()
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            assert.is_true(AutoQuesting.IsModifierHeld())
        end)

        it("should return true when auto modifier is ctrl and held", function()
            Questie.db.profile.autoModifier = "ctrl"
            _G.IsControlKeyDown = function() return true end

            assert.is_true(AutoQuesting.IsModifierHeld())
        end)

        it("should return true when auto modifier is alt and held", function()
            Questie.db.profile.autoModifier = "alt"
            _G.IsAltKeyDown = function() return true end

            assert.is_true(AutoQuesting.IsModifierHeld())
        end)

        it("should return false when auto modifier is disabled", function()
            Questie.db.profile.autoModifier = "disabled"

            assert.is_false(AutoQuesting.IsModifierHeld())
        end)

        it("should return false when auto modifier is nil", function()
            Questie.db.profile.autoModifier = nil

            assert.is_false(AutoQuesting.IsModifierHeld())
        end)
    end)

    describe("Accept Flow", function()
        it("should not accept quest from details when coming from greetings and auto modifier was held", function()
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestGreeting()
            assert.spy(_G.SelectAvailableQuest).was.not_called()

            _G.IsShiftKeyDown = function() return false end
            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()
        end)

        it("should not accept quest from greetings when auto modifier was held and manually accepting a quest", function()
            _G.C_Timer.After = function() end
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestGreeting()
            assert.spy(_G.SelectAvailableQuest).was.not_called()

            _G.IsShiftKeyDown = function() return false end
            AutoQuesting.OnQuestDetail()
            AutoQuesting.OnQuestFinished()

            AutoQuesting.OnQuestGreeting()

            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should not select available quest from greetings when coming from details and auto modifier was held", function()
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestGreeting()
            assert.spy(_G.SelectAvailableQuest).was.not_called()

            _G.IsShiftKeyDown = function() return false end
            AutoQuesting.OnQuestDetail()

            assert.spy(_G.AcceptQuest).was.not_called()

            AutoQuesting.OnQuestGreeting()
            assert.spy(_G.SelectAvailableQuest).was.not_called()
        end)

        it("should select available quest from greetings when re-talking to an NPC after auto modifier was held", function()
            _G.GetNumAvailableQuests = function() return 2 end
            Questie.db.profile.autoModifier = "shift"
            Questie.db.profile.autocomplete = false
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnQuestGreeting()
            assert.spy(_G.SelectAvailableQuest).was.not_called()

            AutoQuesting.OnQuestFinished()

            _G.IsShiftKeyDown = function() return false end
            AutoQuesting.OnQuestGreeting()
            assert.spy(_G.SelectAvailableQuest).was.called_with(1)
        end)

        it("should not accept available quest from gossip when coming from progress and auto modifier was held", function()
            QuestieCompat.GetAvailableQuests = function()
                return {getAvailableTestQuest({})}
            end
            Questie.db.profile.autoModifier = "shift"
            _G.IsShiftKeyDown = function() return true end

            AutoQuesting.OnGossipShow()
            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()

            _G.IsShiftKeyDown = function() return false end
            AutoQuesting.OnQuestProgress()

            AutoQuesting.OnGossipShow()
            assert.spy(QuestieCompat.SelectAvailableQuest).was.not_called()
        end)
    end)

    describe("Turn-in Flow", function()
        it("should turn in quest from gossip show", function()
            QuestieCompat.GetActiveQuests = function()
                return {getActiveTestQuest({isComplete = true})}
            end

            AutoQuesting.OnGossipShow()
            assert.spy(QuestieCompat.SelectActiveQuest).was.called_with(1)
            assert.spy(QuestieCompat.GetAvailableQuests).was.not_called()

            AutoQuesting.OnQuestProgress()
            assert.spy(_G.CompleteQuest).was.called()

            AutoQuesting.OnQuestComplete()
            assert.spy(_G.GetQuestReward).was.called()
        end)

        it("should turn in second quest from gossip show when first is not complete", function()
            QuestieCompat.GetActiveQuests = function()
                return {getActiveTestQuest({}), getActiveTestQuest({isComplete = true})}
            end

            AutoQuesting.OnGossipShow()
            assert.spy(QuestieCompat.SelectActiveQuest).was.called_with(2)

            AutoQuesting.OnQuestProgress()
            assert.spy(_G.CompleteQuest).was.called()

            AutoQuesting.OnQuestComplete()
            assert.spy(_G.GetQuestReward).was.called()
        end)
    end)
end)
