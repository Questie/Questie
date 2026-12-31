dofile("setupTests.lua")
dofile("Modules/Quest/ActiveQuests.lua")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")

describe("QuestieLink", function()
    ---@type QuestieLink
    local QuestieLink

    ---@type QuestieDB
    local QuestieDB
    ---@type QuestieLib
    local QuestieLib
    ---@type QuestieEvent
    local QuestieEvent
    ---@type ZoneDB
    local ZoneDB
    ---@type QuestieReputation
    local QuestieReputation

    local tooltipLines
    local originalItemSetHyperlink, originalGetUILocale

    before_each(function()
        Questie.started = true
        Questie.db.profile = WithIdSettings({})
        Questie.db.char = {
            complete = {},
        }

        tooltipLines = {}

        originalItemSetHyperlink = function() end
        _G.ItemRefTooltip = {
            AddLine = function(_, text)
                table.insert(tooltipLines, text)
            end,
            SetHyperlink = originalItemSetHyperlink,
        }

        _G.Questie.Colorize = function(_, text)
            return text
        end

        _G.HaveQuestData = function() return false end
        _G.GetQuestLink = nil
        _G.C_QuestLog.GetQuestObjectives = function() return nil end

        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        QuestieDB.DoableStates = {AVAILABLE = "AVAILABLE"}
        QuestieDB.IsComplete = function() return 0 end
        QuestieDB.IsRepeatable = function() return false end
        QuestieDB.IsPvPQuest = function() return false end
        QuestieDB.QueryNPCSingle = spy.new(function() return nil end)
        QuestieDB.QueryObjectSingle = spy.new(function() return nil end)
        QuestieDB.QueryItemSingle = spy.new(function() return nil end)
        ActiveQuests.Reset()
        QuestieLoader:ImportModule("QuestLogCache").TryGetQuest = function() return nil end

        QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
        QuestieReputation.GetFactionName = spy.new(function() return nil end)

        dofile("Modules/Libs/QuestieLib.lua")
        QuestieLib = QuestieLoader:ImportModule("QuestieLib")
        QuestieLib.GetEffectiveQuestLevel = function() return 10 end
        QuestieLib.GetLevelString = function() return "[10] " end
        QuestieLib.PrintDifficultyColor = spy.new(function() return "|cffffffff" end)

        QuestieEvent = QuestieLoader:ImportModule("QuestieEvent")
        QuestieEvent.IsEventQuest = function() return false end

        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
        dofile("Localization/l10n.lua")
        originalGetUILocale = QuestieLoader:ImportModule("l10n").GetUILocale

        dofile("Modules/QuestLinks/Link.lua")
        QuestieLink = QuestieLoader:ImportModule("QuestieLink")
        QuestieLink.Initialize()
    end)

    after_each(function()
        QuestieLoader:ImportModule("l10n").GetUILocale = originalGetUILocale
        Questie.IsForever = nil
        _G.LinkUtil = nil
    end)

    describe("GetQuestLinkStringById", function()
        it("should return a formatted link string with level and name from the database when trackerShowQuestLevel is true", function()
            Questie.db.profile.trackerShowQuestLevel = true
            QuestieDB.QueryQuestSingle = function()
                return "Test Quest"
            end
            QuestieLib.GetEffectiveQuestLevel = function()
                return 15
            end

            local result = QuestieLink.GetQuestLinkStringById(1234)

            assert.are_same("[[15] Test Quest (1234)]", result)
        end)

        it("should return a formatted link string without level when trackerShowQuestLevel is false", function()
            Questie.db.profile.trackerShowQuestLevel = false
            QuestieDB.QueryQuestSingle = function()
                return "Test Quest"
            end
            QuestieLib.GetEffectiveQuestLevel = function()
                return 15
            end

            local result = QuestieLink.GetQuestLinkStringById(1234)

            assert.are_same("[Test Quest (1234)]", result)
        end)

        it("should return nil when the quest is not in the database", function()
            QuestieDB.QueryQuestSingle = function()
                return nil
            end

            local result = QuestieLink.GetQuestLinkStringById(91899)

            assert.is_nil(result)
        end)

        it("should return a level 0 native quest link on Forever, where every channel keeps it", function()
            Questie.IsForever = true
            Questie.db.profile.trackerShowQuestLevel = true
            QuestieDB.QueryQuestSingle = function()
                return "Test Quest"
            end
            QuestieLib.GetEffectiveQuestLevel = function()
                return 15
            end

            local result = QuestieLink.GetQuestLinkStringById(1234)

            assert.are_same("|cffffff00|Hquest:1234:0|h[Test Quest]|h|r", result)
        end)
    end)

    describe("BuildNativeLink", function()
        it("should link the real quest level outside Forever, because the server checks it", function()
            assert.are_same("|cffffff00|Hquest:74:28|h[The Legend of Stalvan]|h|r", QuestieLink.BuildNativeLink(74, "The Legend of Stalvan", 28))
        end)

        it("should link level 0 on Forever, the only level Forever handles properly", function()
            Questie.IsForever = true

            assert.are_same("|cffffff00|Hquest:74:0|h[The Legend of Stalvan]|h|r", QuestieLink.BuildNativeLink(74, "The Legend of Stalvan", 28))
        end)
    end)

    describe("GetQuestHyperLink", function()
        it("should return nil when the quest is not in the database", function()
            QuestieDB.QueryQuestSingle = function()
                return nil
            end

            local result = QuestieLink:GetQuestHyperLink(91899, "Player-1234")

            assert.is_nil(result)
        end)

        it("colors both brackets using the linked quest ID", function()
            QuestieDB.QueryQuestSingle = function() return "Test Quest" end
            QuestieLib.GetColoredQuestName = function() return "Test Quest" end

            QuestieLink:GetQuestHyperLink(1234, "Player-1234")

            assert.spy(QuestieLib.PrintDifficultyColor).was.called_with(QuestieLib, 10, "[", false, false, false, 1234)
            assert.spy(QuestieLib.PrintDifficultyColor).was.called_with(QuestieLib, 10, "]", false, false, false, 1234)
        end)
    end)

    describe("GetNativeQuestLinkStringById", function()
        it("should return the native link when GetQuestLink API is available", function()
            _G.GetQuestLink = function()
                return "Test Link"
            end

            local result = QuestieLink.GetNativeQuestLinkStringById(1234)

            assert.are_same("Test Link", result)
        end)

        it("should fall back to Questie format when GetQuestLink returns nil (quest not in quest log)", function()
            _G.GetQuestLink = function()
                return nil
            end
            Questie.db.profile.trackerShowQuestLevel = true
            QuestieDB.QueryQuestSingle = function()
                return "Test Quest"
            end
            QuestieLib.GetEffectiveQuestLevel = function()
                return 15
            end

            local result = QuestieLink.GetNativeQuestLinkStringById(1234)

            assert.are_same("[[15] Test Quest (1234)]", result)
        end)

        it("should fall back to Questie format when GetQuestLink API is not available", function()
            _G.GetQuestLink = nil
            Questie.db.profile.trackerShowQuestLevel = false
            QuestieDB.QueryQuestSingle = function()
                return "Test Quest"
            end
            QuestieLib.GetEffectiveQuestLevel = function()
                return 15
            end

            local result = QuestieLink.GetNativeQuestLinkStringById(1234)

            assert.are_same("[Test Quest (1234)]", result)
        end)

        it("should build a level 0 native link on Forever instead of asking GetQuestLink", function()
            Questie.IsForever = true
            _G.GetQuestLink = function()
                return "|cffffff00|Hquest:1234:15|h[Test Quest]|h|r"
            end
            QuestieDB.QueryQuestSingle = function()
                return "Test Quest"
            end
            QuestieLib.GetEffectiveQuestLevel = function()
                return 15
            end

            local result = QuestieLink.GetNativeQuestLinkStringById(1234)

            assert.are_same("|cffffff00|Hquest:1234:0|h[Test Quest]|h|r", result)
        end)

        it("should fall back to GetQuestLink on Forever when the quest is not in the database", function()
            Questie.IsForever = true
            _G.GetQuestLink = function()
                return "|cffffff00|Hquest:91899:0|h[Unknown Quest]|h|r"
            end
            QuestieDB.QueryQuestSingle = function()
                return nil
            end

            local result = QuestieLink.GetNativeQuestLinkStringById(91899)

            assert.are_same("|cffffff00|Hquest:91899:0|h[Unknown Quest]|h|r", result)
        end)

        it("should return nil when GetQuestLink returns nil and the quest is not in the database", function()
            _G.GetQuestLink = function()
                return nil
            end
            QuestieDB.QueryQuestSingle = function()
                return nil
            end

            local result = QuestieLink.GetNativeQuestLinkStringById(91899)

            assert.is_nil(result)
        end)
    end)

    describe("hyperlink click hook", function()
        local clickHandler, chatWindow, originals

        before_each(function()
            originals = {
                hooksecurefunc = _G.hooksecurefunc, split = string.split, shift = _G.IsShiftKeyDown,
                getWindow = _G.ChatEdit_GetActiveWindow, insert = _G.ChatEdit_InsertLink,
            }
            string.split = function(delimiter, str) return _G.strsplit(delimiter, str) end
            _G.hooksecurefunc = function(name, fn)
                if name == "ChatFrame_OnHyperlinkShow" then clickHandler = fn end
            end
            _G.IsShiftKeyDown = function() return true end
            chatWindow = {text = "existing text", GetText = function(self) return self.text end,
                SetText = function(self, text) self.text = text end}
            _G.ChatEdit_GetActiveWindow = function() return chatWindow end
            _G.ChatEdit_InsertLink = spy.new(function() end)
            QuestieLink.Initialize()
        end)

        after_each(function()
            _G.hooksecurefunc = originals.hooksecurefunc
            string.split = originals.split
            _G.IsShiftKeyDown = originals.shift
            _G.ChatEdit_GetActiveWindow = originals.getWindow
            _G.ChatEdit_InsertLink = originals.insert
        end)

        it("should keep the existing chat text when the quest is not in the database", function()
            QuestieDB.QueryQuestSingle = function() return nil end

            clickHandler(nil, "questie:91899", nil, "LeftButton")

            assert.are_same("existing text", chatWindow.text)
            assert.spy(_G.ChatEdit_InsertLink).was.not_called()
        end)

        it("should insert the quest link when the quest is in the database", function()
            Questie.db.profile.trackerShowQuestLevel = false
            QuestieDB.QueryQuestSingle = function() return "Test Quest" end

            clickHandler(nil, "questie:1234", nil, "LeftButton")

            assert.spy(_G.ChatEdit_InsertLink).was.called_with("[Test Quest (1234)]")
        end)

        it("should keep the typed chat text and only drop the link Blizzard already inserted", function()
            Questie.db.profile.trackerShowQuestLevel = false
            QuestieDB.QueryQuestSingle = function() return "Test Quest" end
            local clickedText = "|cffffff00|Hquestie:1234:Player-1-ABC|h[Test Quest]|h|r"
            chatWindow.text = "hello " .. clickedText

            clickHandler(nil, "questie:1234:Player-1-ABC", clickedText, "LeftButton")

            assert.are_same("hello ", chatWindow.text)
            assert.spy(_G.ChatEdit_InsertLink).was.called_with("[Test Quest (1234)]")
        end)

        it("should leave no text behind when the chat box only holds the link Blizzard inserted", function()
            Questie.db.profile.trackerShowQuestLevel = false
            QuestieDB.QueryQuestSingle = function() return "Test Quest" end
            local clickedText = "|cffffff00|Hquestie:1234:Player-1-ABC|h[Test Quest]|h|r"
            chatWindow.text = clickedText

            clickHandler(nil, "questie:1234:Player-1-ABC", clickedText, "LeftButton")

            assert.are_same("", chatWindow.text)
            assert.spy(_G.ChatEdit_InsertLink).was.called_with("[Test Quest (1234)]")
        end)

        it("should not touch the chat box during chat lockdown, which would block the player's message", function()
            local originalChatInfo, originalPrint = _G.C_ChatInfo, Questie.Print
            _G.C_ChatInfo = {InChatMessagingLockdown = function() return true end}
            Questie.Print = spy.new(function() end)
            QuestieDB.QueryQuestSingle = function() return "Test Quest" end
            local clickedText = "|cffffff00|Hquestie:1234:Player-1-ABC|h[Test Quest]|h|r"
            chatWindow.text = "hello " .. clickedText
            chatWindow.SetText = spy.new(function() end)

            clickHandler(nil, "questie:1234:Player-1-ABC", clickedText, "LeftButton")

            assert.spy(chatWindow.SetText).was.not_called()
            assert.spy(_G.ChatEdit_InsertLink).was.not_called()
            assert.spy(Questie.Print).was.called(1)
            _G.C_ChatInfo, Questie.Print = originalChatInfo, originalPrint
        end)

        it("should not touch the typed chat text when the inserted link cannot be found in it", function()
            Questie.db.profile.trackerShowQuestLevel = false
            QuestieDB.QueryQuestSingle = function() return "Test Quest" end
            chatWindow.text = "hello"

            clickHandler(nil, "questie:1234:Player-1-ABC", "|Hquestie:1234:Player-1-ABC|h[Test Quest]|h", "LeftButton")

            assert.are_same("hello", chatWindow.text)
            assert.spy(_G.ChatEdit_InsertLink).was.called_with("[Test Quest (1234)]")
        end)
    end)

    describe("ItemRefTooltip:SetHyperlink wiring", function()
        it("should delegate to HandleSetHyperlink.Run with self, the original fallback handler, and the link", function()
            local HandleSetHyperlink = QuestieLoader:ImportModule("HandleSetHyperlink")
            HandleSetHyperlink.Run = spy.new(function() end)

            local link = "questie:74:GUID-0-1234"
            ItemRefTooltip:SetHyperlink(link)

            assert.spy(HandleSetHyperlink.Run).was.called_with(ItemRefTooltip, originalItemSetHyperlink, link)
        end)

        it("should register link handlers instead of replacing SetHyperlink on Forever", function()
            local HandleSetHyperlink = QuestieLoader:ImportModule("HandleSetHyperlink")
            local originalSetHyperlink = function() end
            _G.ItemRefTooltip.SetHyperlink = originalSetHyperlink
            _G.LinkUtil = {RegisterLinkHandler = spy.new(function() end)}
            Questie.IsForever = true

            QuestieLink.Initialize()

            assert.are_equal(originalSetHyperlink, ItemRefTooltip.SetHyperlink)
            assert.spy(LinkUtil.RegisterLinkHandler).was.called_with("questie", HandleSetHyperlink.ProcessLink)
            assert.spy(LinkUtil.RegisterLinkHandler).was.called_with("quest", HandleSetHyperlink.ProcessLink)
        end)
    end)

    describe("CreateQuestTooltip", function()
        it("should show quest requirements including reputation when quest is not in the player quest log", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Test Quest",
                    Description = {"Kill some stuff and gain reputation."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {
                        {
                            Type = "monster",
                            Id = 101,
                            Text = nil,
                        },
                        {
                            Type = "reputation",
                            Id = 201,
                            Text = nil,
                        },
                    },
                    Objectives = {},
                    Starts = nil,
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end

            QuestieDB.IsDoableVerbose = function()
                return "You have not done this quest", nil, "AVAILABLE"
            end
            QuestieDB.QueryNPCSingle = spy.new(function()
                return "Fierce Boar"
            end)
            QuestieReputation.GetFactionName = spy.new(function()
                return "Argent Dawn"
            end)
            ZoneDB.GetZoneName = function()
                return "Test Zone"
            end

            local questId = 1234
            QuestieLink:CreateQuestTooltip("questie:" .. questId .. ":GUID-0-1234", ItemRefTooltip)

            assert.are_same({
                "Test Quest",
                "You have not done this quest",
                " ",
                "Kill some stuff and gain reputation.",
                " ",
                "Objectives",
                " - Fierce Boar",
                " - Argent Dawn",
            }, tooltipLines)
            assert.spy(QuestieLib.PrintDifficultyColor).was.called_with(QuestieLib, 10, "", false, false, false, 1234)
            assert.spy(QuestieDB.QueryNPCSingle).was.called_with(101, "name")
            assert.spy(QuestieReputation.GetFactionName).was.called_with(201)
        end)

        it("uses database requirements when quest data exists but the objective response is unavailable", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId, name = "Agitators", Description = {"Destroy the winds."}, zoneOrSort = 0,
                    ObjectiveData = {{Type = "monster", Id = 101, Text = "Destroy Roiling Winds"}},
                    Objectives = {}, Finisher = {},
                }
            end
            QuestieDB.IsDoableVerbose = function() return "Available", nil, "AVAILABLE" end
            ZoneDB.GetZoneName = function() return "Test Zone" end
            _G.HaveQuestData = function() return true end
            _G.C_QuestLog.GetQuestObjectives = function() return nil end

            QuestieLink:CreateQuestTooltip("questie:92409:GUID-0-1234", ItemRefTooltip)

            assert.are.same({
                "Agitators", "You have not done this quest", " ", "Destroy the winds.", " ", "Objectives",
                " - Destroy Roiling Winds",
            }, tooltipLines)
        end)

        it("should show Blizzard objective text when HaveQuestData returns true", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Test Quest",
                    Description = {"Kill some stuff and gain reputation."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {
                        {Type = "monster", Id = 101, Text = nil},
                        {Type = "reputation", Id = 201, Text = nil},
                    },
                    Objectives = {},
                    Starts = nil,
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end
            _G.HaveQuestData = function() return true end
            _G.C_QuestLog.GetQuestObjectives = function()
                return {
                    {text = "Fierce Boar slain: 0/8", type = "monster"},
                    {text = "Argent Dawn reputation: 0/1000", type = "reputation"},
                }
            end

            QuestieDB.IsDoableVerbose = function()
                return "You have not done this quest", nil, "AVAILABLE"
            end
            ZoneDB.GetZoneName = function() return "Test Zone" end

            local questId = 1234
            QuestieLink:CreateQuestTooltip("questie:" .. questId .. ":GUID-0-1234", ItemRefTooltip)

            assert.are_same({
                "Test Quest",
                "You have not done this quest",
                " ",
                "Kill some stuff and gain reputation.",
                " ",
                "Objectives",
                " - Fierce Boar slain: 0/8",
                " - Argent Dawn reputation: 0/1000",
            }, tooltipLines)
            assert.spy(QuestieDB.QueryNPCSingle).was.not_called()
            assert.spy(QuestieReputation.GetFactionName).was.not_called()
        end)

        it("preserves loaded Chinese sentences with interior spaces instead of substituting database names", function()
            QuestieLoader:ImportModule("l10n").GetUILocale = function() return "zhCN" end
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId, name = "Agitators", Description = {"Destroy the winds."}, zoneOrSort = 0,
                    ObjectiveData = {{Type = "monster", Id = 101}}, Objectives = {}, Finisher = {},
                }
            end
            QuestieDB.IsDoableVerbose = function() return "Available", nil, "AVAILABLE" end
            QuestieDB.QueryNPCSingle = spy.new(function() return "Database name" end)
            ZoneDB.GetZoneName = function() return "Test Zone" end
            _G.HaveQuestData = function() return true end
            local objectives = {{text = "4/6 烈风 已摧毁", type = "monster"}}
            _G.C_QuestLog.GetQuestObjectives = function() return objectives end

            QuestieLink:CreateQuestTooltip("questie:92409:GUID-0-1234", ItemRefTooltip)

            assert.are.same({
                "Agitators", "You have not done this quest", " ", "Destroy the winds.", " ", "Objectives",
                " - 4/6 烈风 已摧毁",
            }, tooltipLines)
            assert.are.equal("4/6 烈风 已摧毁", objectives[1].text)
            assert.spy(QuestieDB.QueryNPCSingle).was.not_called()
        end)

        it("uses database requirements instead of incomplete native rows without modifying the response", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId, name = "Agitators", Description = {"Destroy the winds."}, zoneOrSort = 0,
                    ObjectiveData = {{Type = "monster", Id = 101, Text = "Destroy Roiling Winds"}, {Type = "monster", Id = 102}},
                    Objectives = {}, Finisher = {},
                }
            end
            QuestieDB.IsDoableVerbose = function() return "Available", nil, "AVAILABLE" end
            QuestieDB.QueryNPCSingle = spy.new(function() return "烈风" end)
            ZoneDB.GetZoneName = function() return "Test Zone" end
            _G.HaveQuestData = function() return true end
            local objectives = {
                {text = "0/6   destroyed", type = "monster"},
                {text = "0/6   已摧毁", type = "monster"},
                {text = "0/6   unknown", type = "monster"}, -- No database fallback for this row.
                {text = "", type = "event"},
            }
            _G.C_QuestLog.GetQuestObjectives = function() return objectives end

            QuestieLink:CreateQuestTooltip("questie:92409:GUID-0-1234", ItemRefTooltip)

            assert.are.same({
                "Agitators", "You have not done this quest", " ", "Destroy the winds.", " ", "Objectives",
                " - Destroy Roiling Winds", " - 烈风",
            }, tooltipLines)
            assert.spy(QuestieDB.QueryNPCSingle).was.called_with(102, "name")
            assert.are.equal("0/6   destroyed", objectives[1].text)
            assert.are.equal("0/6   已摧毁", objectives[2].text)

            -- An update can lose either the name or the type without losing the whole quest response.
            objectives[1].text = "0/6  "
            objectives[2] = {text = "4/6 烈风已摧毁"}
            tooltipLines = {}
            QuestieLink:CreateQuestTooltip("questie:92409:GUID-0-1234", ItemRefTooltip)

            assert.are.same({
                "Agitators", "You have not done this quest", " ", "Destroy the winds.", " ", "Objectives",
                " - Destroy Roiling Winds", " - 烈风",
            }, tooltipLines)
            assert.are.equal("0/6  ", objectives[1].text)
            assert.is_nil(objectives[2].type)
        end)

        it("should use NPC names from DB when Blizzard objective is missing it", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Test Quest",
                    Description = {"Kill some stuff."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {
                        {Type = "monster", Id = 101, Text = nil},
                        {Type = "monster", Id = 102, Text = nil},
                    },
                    Objectives = {},
                    Starts = nil,
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end
            _G.HaveQuestData = function() return true end
            _G.C_QuestLog.GetQuestObjectives = function()
                return {
                    {text = "Fierce Boar slain: 3/8", type = "monster"},
                    {text = " : 0/1", type = "monster"},
                }
            end

            QuestieDB.IsDoableVerbose = function()
                return "You have not done this quest", nil, "AVAILABLE"
            end
            QuestieDB.QueryNPCSingle = spy.new(function() return "Kobold Miner" end)
            ZoneDB.GetZoneName = function() return "Test Zone" end

            local questId = 1234
            QuestieLink:CreateQuestTooltip("questie:" .. questId .. ":GUID-0-1234", ItemRefTooltip)

            assert.are_same({
                "Test Quest",
                "You have not done this quest",
                " ",
                "Kill some stuff.",
                " ",
                "Objectives",
                " - Fierce Boar slain: 3/8",
                " - Kobold Miner",
            }, tooltipLines)
        end)

        it("should use object names from DB when Blizzard objective is missing it", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Test Quest",
                    Description = {"Click some stuff."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {
                        {Type = "object", Id = 101, Text = nil},
                        {Type = "object", Id = 102, Text = nil},
                    },
                    Objectives = {},
                    Starts = nil,
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end
            _G.HaveQuestData = function() return true end
            _G.C_QuestLog.GetQuestObjectives = function()
                return {
                    {text = " : 0/1", type = "object"},
                    {text = "Orb clicked: 0/1", type = "object"},
                }
            end

            QuestieDB.IsDoableVerbose = function()
                return "You have not done this quest", nil, "AVAILABLE"
            end
            QuestieDB.QueryObjectSingle = spy.new(function() return "Different Orb" end)
            ZoneDB.GetZoneName = function() return "Test Zone" end

            local questId = 1234
            QuestieLink:CreateQuestTooltip("questie:" .. questId .. ":GUID-0-1234", ItemRefTooltip)

            assert.are_same({
                "Test Quest",
                "You have not done this quest",
                " ",
                "Click some stuff.",
                " ",
                "Objectives",
                " - Different Orb",
                " - Orb clicked: 0/1",
            }, tooltipLines)
        end)

        it("should use item names from DB when Blizzard objective is missing it", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Test Quest",
                    Description = {"Collect some stuff."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {
                        {Type = "item", Id = 101, Text = nil},
                        {Type = "item", Id = 102, Text = nil},
                        {Type = "item", Id = 103, Text = nil},
                    },
                    Objectives = {},
                    Starts = nil,
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end
            _G.HaveQuestData = function() return true end
            _G.C_QuestLog.GetQuestObjectives = function()
                return {
                    {text = "Linen Cloth: 5/10", type = "item"},
                    {text = "Wool Cloth: 3/10", type = "item"},
                    {text = " : 0/10", type = "item"},
                }
            end

            QuestieDB.IsDoableVerbose = function()
                return "You have not done this quest", nil, "AVAILABLE"
            end
            QuestieDB.QueryItemSingle = spy.new(function() return "Silk Cloth" end)
            ZoneDB.GetZoneName = function() return "Test Zone" end

            local questId = 1234
            QuestieLink:CreateQuestTooltip("questie:" .. questId .. ":GUID-0-1234", ItemRefTooltip)

            assert.are_same({
                "Test Quest",
                "You have not done this quest",
                " ",
                "Collect some stuff.",
                " ",
                "Objectives",
                " - Linen Cloth: 5/10",
                " - Wool Cloth: 3/10",
                " - Silk Cloth",
            }, tooltipLines)
        end)

        local nativeProgressCases = {
            {name = "Classic counter placement", text = "Windstone Cluster: 9/15", needed = 15},
            {name = "Forever counter placement and punctuation", text = "9/15 Windstone Cluster.", needed = 15},
            {name = "action instruction without a counter", text = "Use Walk on Air", needed = 0},
        }
        for _, case in ipairs(nativeProgressCases) do
            it("preserves " .. case.name .. " in active quest-link progress", function()
                QuestieDB.GetQuest = function()
                    return {
                        Id = 5678, name = "Progress Quest", Description = {"Quest description."},
                        ObjectiveData = {}, Finisher = {}, zoneOrSort = 0,
                        Objectives = {{Index = 3, Description = "Fallback wording", Collected = 9, Needed = case.needed}},
                    }
                end
                ActiveQuests.Add(5678)
                QuestieDB.IsDoableVerbose = function() return "On quest", nil, "AVAILABLE" end
                local cached = {objectives = {[3] = {text = case.text}}}
                QuestieLoader:ImportModule("QuestLogCache").TryGetQuest = function(id)
                    assert.are.equal(5678, id)
                    return cached
                end
                _G.C_QuestLog.GetQuestObjectives = spy.new(function() error("Rendering must not fetch objectives") end)

                QuestieLink:CreateQuestTooltip("questie:5678:GUID", ItemRefTooltip)

                assert.are.same({
                    "Progress Quest", "You are on this quest", " ", "Quest description.", " ", "Your progress: ",
                    " - |cFFEEEEEE" .. case.text .. "|r",
                }, tooltipLines)
                assert.are.equal(case.text, cached.objectives[3].text)
                assert.spy(_G.C_QuestLog.GetQuestObjectives).was.not_called()
            end)
        end

        it("keeps synthetic quest-link progress separate from a coinciding native index", function()
            QuestieDB.GetQuest = function()
                return {
                    Id = 5678, name = "Progress Quest", Description = {"Quest description."},
                    ObjectiveData = {}, Finisher = {}, zoneOrSort = 0,
                    Objectives = {{Index = 1, Description = "Quest item", Collected = 0, Needed = 1, IsSourceItem = true}},
                }
            end
            ActiveQuests.Add(5678)
            QuestieDB.IsDoableVerbose = function() return "On quest", nil, "AVAILABLE" end
            QuestieLoader:ImportModule("QuestLogCache").TryGetQuest = function()
                return {objectives = {{text = "Unrelated native objective"}}}
            end

            QuestieLink:CreateQuestTooltip("questie:5678:GUID", ItemRefTooltip)

            assert.are.same({
                "Progress Quest", "You are on this quest", " ", "Quest description.", " ", "Your progress: ",
                " - |cFFEEEEEEQuest item: 0/1|r",
            }, tooltipLines)
        end)

        it("should show player progress when quest is in the player quest log", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Progress Quest",
                    Description = {"Collect some items."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {
                        {
                            Type = "item",
                            Id = 301,
                            Text = nil,
                        },
                    },
                    Objectives = {
                        [1] = {
                            Description = "Wool Cloth",
                            Collected = 3,
                            Needed = 10,
                        },
                    },
                    Starts = nil,
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end

            QuestieDB.IsDoableVerbose = function()
                return "You are on this quest", nil, "AVAILABLE"
            end

            local questId = 5678
            ActiveQuests.Reset()
            ActiveQuests.Add(questId)

            QuestieLink:CreateQuestTooltip("questie:" .. questId .. ":GUID-0-5678", ItemRefTooltip)

            assert.are_same({
                "Progress Quest",
                "You are on this quest",
                " ",
                "Collect some items.",
                " ",
                "Your progress: ",
                " - |cFFEEEEEEWool Cloth: 3/10|r",
            }, tooltipLines)
        end)
    end)

    describe("hover tooltip via CreateQuestTooltip", function()
        it("should show quest title, status, description, and starter info", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Hover Quest",
                    Description = {"Do something."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {},
                    Objectives = {},
                    Starts = {NPC = {500}},
                    Finisher = {NPC = {600}, GameObject = nil},
                }
            end
            QuestieDB.IsDoableVerbose = function()
                return "You have not done this quest", nil, "AVAILABLE"
            end
            QuestieDB.GetNPC = function(_, npcId)
                if npcId == 500 then return {name = "Quest Giver", zoneID = 0} end
                if npcId == 600 then return {name = "Quest Finisher", zoneID = 0} end
                return nil
            end
            ZoneDB.GetZoneName = function() return "Test Zone" end

            QuestieLink:CreateQuestTooltip("questie:1234:GUID", ItemRefTooltip)

            assert.are_same({
                "Hover Quest",
                "You have not done this quest",
                " ",
                "Do something.",
                " ",
                "Started by: Quest Giver",
                "Found in: Test Zone",
            }, tooltipLines)
        end)

        it("should not show Started by when quest is in the player quest log", function()
            QuestieDB.GetQuest = function(questId)
                return {
                    Id = questId,
                    name = "Active Quest",
                    Description = {"Fight things."},
                    zoneOrSort = 0,
                    specialFlags = 0,
                    ObjectiveData = {},
                    Objectives = {},
                    Starts = {NPC = {500}},
                    Finisher = {NPC = nil, GameObject = nil},
                }
            end
            QuestieDB.IsDoableVerbose = function()
                return "You are on this quest", nil, "AVAILABLE"
            end
            ActiveQuests.Reset()
            ActiveQuests.Add(1234)

            QuestieLink:CreateQuestTooltip("questie:1234:GUID", ItemRefTooltip)

            assert.are_same({
                "Active Quest",
                "You are on this quest",
                " ",
                "Fight things.",
                " ",
                "Your progress: ",
            }, tooltipLines)
        end)
    end)
end)
