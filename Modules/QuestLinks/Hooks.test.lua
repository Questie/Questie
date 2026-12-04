dofile("setupTests.lua")

describe("Hooks", function()
    ---@type Hooks
    local Hooks
    ---@type QuestieLink
    local QuestieLink
    ---@type QuestieCompat
    local QuestieCompat

    local baseOnClick, titleButton, originalGetQuestIDFromLogIndex

    before_each(function()
        baseOnClick = spy.new(function() end)
        _G.QuestLogTitleButton_OnClick = baseOnClick
        _G.IsShiftKeyDown = function() return true end
        _G.IsModifiedClick = function() return true end
        _G.ChatEdit_GetActiveWindow = function() return {} end
        _G.ChatEdit_InsertLink = spy.new(function() end)
        _G.FauxScrollFrame_GetOffset = function() return 0 end

        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        originalGetQuestIDFromLogIndex = QuestieCompat.GetQuestIDFromLogIndex
        QuestieCompat.GetQuestIDFromLogIndex = function() return 1234 end

        QuestieLink = QuestieLoader:ImportModule("QuestieLink")
        QuestieLink.GetNativeQuestLinkStringById = spy.new(function() return "|cffffff00|Hquest:1234:15|h[Test Quest]|h|r" end)

        titleButton = {
            isHeader = false,
            GetID = function() return 3 end,
            GetText = function() return "  Test Quest" end,
        }

        dofile("Modules/QuestLinks/Hooks.lua")
        Hooks = QuestieLoader:ImportModule("Hooks")
        Hooks:HookQuestLogTitle()
    end)

    after_each(function()
        QuestieCompat.GetQuestIDFromLogIndex = originalGetQuestIDFromLogIndex
        Questie.IsForever = nil
    end)

    it("inserts Questie's bracket link when shift-clicking a quest log title", function()
        QuestLogTitleButton_OnClick(titleButton, "LeftButton")

        assert.spy(ChatEdit_InsertLink).was.called_with("[Test Quest (1234)]")
        assert.spy(QuestieLink.GetNativeQuestLinkStringById).was.not_called()
        assert.spy(baseOnClick).was.not_called()
    end)

    it("inserts a Blizzard quest link on Forever", function()
        Questie.IsForever = true

        QuestLogTitleButton_OnClick(titleButton, "LeftButton")

        assert.spy(QuestieLink.GetNativeQuestLinkStringById).was.called_with(1234)
        assert.spy(ChatEdit_InsertLink).was.called_with("|cffffff00|Hquest:1234:15|h[Test Quest]|h|r")
    end)

    it("falls back to Questie's bracket link on Forever when no quest link can be built", function()
        Questie.IsForever = true
        QuestieLink.GetNativeQuestLinkStringById = spy.new(function() return nil end)

        QuestLogTitleButton_OnClick(titleButton, "LeftButton")

        assert.spy(ChatEdit_InsertLink).was.called_with("[Test Quest (1234)]")
    end)
end)
