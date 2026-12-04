dofile("setupTests.lua")

describe("Hooks", function()
    ---@type QuestieCompat
    local QuestieCompat
    ---@type Expansions
    local Expansions
    ---@type QuestiePlayer
    local QuestiePlayer

    local baseOnClick, questLog
    local originalGetQuestIDFromLogIndex, originalGetQuestLogTitle, originalGetPlayerLevel, originalExpansion

    -- The third title button of a quest log scrolled down by two entries shows quest log entry 5.
    -- Its text carries Blizzard's padding and the "<questId> - " prefix of the displayQuestID CVar.
    local titleButton = {
        isHeader = false,
        GetID = function() return 3 end,
        GetText = function() return "  1234 - Test Quest" end,
    }

    before_each(function()
        Questie.db.profile = {trackerShowQuestLevel = true}

        baseOnClick = spy.new(function() end)
        _G.QuestLogTitleButton_OnClick = baseOnClick
        _G.QuestLogListScrollFrame = {}
        _G.FauxScrollFrame_GetOffset = function() return 2 end
        _G.IsShiftKeyDown = function() return true end
        _G.IsModifiedClick = function() return true end
        _G.ChatEdit_GetActiveWindow = function() return {} end
        _G.ChatEdit_InsertLink = spy.new(function() end)

        -- Forever runs Era content, which uses the scroll offset like every client before Wotlk.
        Expansions = QuestieLoader:ImportModule("Expansions")
        originalExpansion = Expansions.Current
        Expansions.Current = Expansions.Era

        QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        originalGetQuestIDFromLogIndex = QuestieCompat.GetQuestIDFromLogIndex
        originalGetQuestLogTitle = QuestieCompat.GetQuestLogTitle
        questLog = {[5] = {questId = 1234, title = "Test Quest", level = 15}}
        QuestieCompat.GetQuestIDFromLogIndex = function(index)
            return questLog[index] and questLog[index].questId
        end
        QuestieCompat.GetQuestLogTitle = function(index)
            local entry = questLog[index]
            if entry then
                return entry.title, entry.level
            end
        end

        QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
        originalGetPlayerLevel = QuestiePlayer.GetPlayerLevel
        QuestiePlayer.GetPlayerLevel = function() return 42 end

        dofile("Modules/QuestLinks/Link.lua")
        dofile("Modules/QuestLinks/Hooks.lua")
        QuestieLoader:ImportModule("Hooks"):HookQuestLogTitle()
    end)

    after_each(function()
        QuestieCompat.GetQuestIDFromLogIndex = originalGetQuestIDFromLogIndex
        QuestieCompat.GetQuestLogTitle = originalGetQuestLogTitle
        QuestiePlayer.GetPlayerLevel = originalGetPlayerLevel
        Expansions.Current = originalExpansion
        Questie.IsForever = nil
    end)

    it("links the clicked quest by its quest log title and level, not by the button text", function()
        QuestLogTitleButton_OnClick(titleButton, "LeftButton")

        assert.spy(ChatEdit_InsertLink).was.called_with("[[15] Test Quest (1234)]")
        assert.spy(baseOnClick).was.not_called()
    end)

    it("links a quest whose level follows the player with the player's level", function()
        questLog[5].level = -1

        QuestLogTitleButton_OnClick(titleButton, "LeftButton")

        assert.spy(ChatEdit_InsertLink).was.called_with("[[42] Test Quest (1234)]")
    end)

    it("links the clicked quest as a level 0 native quest link on Forever", function()
        Questie.IsForever = true

        QuestLogTitleButton_OnClick(titleButton, "LeftButton")

        assert.spy(ChatEdit_InsertLink).was.called_with("|cffffff00|Hquest:1234:0|h[Test Quest]|h|r")
    end)
end)
