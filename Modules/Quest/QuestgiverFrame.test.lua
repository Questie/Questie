dofile("setupTests.lua")
local stub = require("luassert.stub")

local QuestieDB = QuestieLoader:ImportModule("QuestieDB")

---@param index number
---@param isActive number
---@return table button
local function GreetingButton(index, isActive)
    return {
        Icon = {SetTexture = spy.new(function() end)},
        IsShown = function() return true end,
        GetID = function() return index end,
        isActive = isActive,
    }
end

describe("QuestgiverFrame greeting icons", function()
    local QuestgiverFrame
    local originals, mocks, rebuildGreeting
    local originalIcons, originalStarted, originalEnabled
    local globals = {
        "QuestFrameGreetingPanel", "QuestFrameGreetingPanel_OnShow", "hooksecurefunc",
        "GossipAvailableQuestButtonMixin", "UnitGUID", "GetActiveQuestID", "GetAvailableQuestInfo",
        "GetActiveTitle", "GetAvailableTitle", "GetNumActiveQuests", "GetNumAvailableQuests",
        "QuestTitleButton1", "QuestTitleButton2", "QuestTitleButton3", "QuestTitleButton4",
        "QuestTitleButton1QuestIcon", "QuestTitleButton2QuestIcon", "QuestTitleButton3QuestIcon", "QuestTitleButton4QuestIcon",
    }
    local npcGuid = "Creature-0-0-0-0-123-0"

    before_each(function()
        originals = {}
        for _, name in ipairs(globals) do
            originals[name] = _G[name]
            _G[name] = nil
        end
        originalIcons = Questie.icons
        originalStarted = Questie.started
        originalEnabled = Questie.db.profile.enableQuestFrameIcons
        Questie.icons = {available = "available", incomplete = "incomplete", complete = "complete"}
        Questie.started = true
        Questie.db.profile.enableQuestFrameIcons = true
        mocks = {
            stub(QuestieDB, "IsComplete", function() return 1 end),
            stub(QuestieDB, "IsPvPQuest", function() return false end),
            stub(QuestieDB, "IsActiveEventQuest", function() return false end),
            stub(QuestieDB, "IsRepeatable", function() return false end),
            stub(QuestieDB, "GetQuestIDFromName", function() return 33 end),
            stub(Questie, "Error"),
            stub(QuestieDB, "IsDungeonQuest", function() return false end),
        }
        _G.UnitGUID = spy.new(function() return npcGuid end)
        _G.GetNumActiveQuests = function() return 2 end
        _G.GetNumAvailableQuests = function() return 3 end
        _G.GetActiveQuestID = spy.new(function() return 783 end)
        _G.GetAvailableQuestInfo = spy.new(function() return false, 0, false, false, 33 end)
        rebuildGreeting = function() end
        _G.QuestFrameGreetingPanel_OnShow = function() rebuildGreeting() end

        -- XML binds OnShow before Questie loads. Replacing the global must not replace that saved script.
        local nativeOnShow = _G.QuestFrameGreetingPanel_OnShow
        local scripts = {}
        _G.QuestFrameGreetingPanel = {
            HookScript = function(_, name, callback) scripts[name] = callback end,
            Show = function()
                nativeOnShow()
                if scripts.OnShow then scripts.OnShow() end
            end,
        }
        _G.hooksecurefunc = function(name, callback)
            local original = _G[name]
            _G[name] = function(...)
                original(...)
                callback(...)
            end
        end
        dofile("Modules/Quest/QuestgiverFrame.lua")
        QuestgiverFrame = QuestieLoader:ImportModule("QuestgiverFrame")
    end)

    after_each(function()
        for _, mock in ipairs(mocks) do
            mock:revert()
        end
        for _, name in ipairs(globals) do
            _G[name] = originals[name]
        end
        Questie.icons = originalIcons
        Questie.started = originalStarted
        Questie.db.profile.enableQuestFrameIcons = originalEnabled
    end)

    it("decorates the XML-bound OnShow after Blizzard populates native pooled buttons", function()
        -- Questie's event may arrive before Blizzard has built the greeting.
        QuestgiverFrame.GreetingMark()
        assert.spy(Questie.Error).was.not_called()
        local active = GreetingButton(2, 1)
        local available = GreetingButton(3, 0)
        local buttons = {[active] = true, [available] = true}
        rebuildGreeting = function()
            QuestFrameGreetingPanel.titleButtonPool = {EnumerateActive = function() return next, buttons end}
            active.Icon:SetTexture("blizzard")
            available.Icon:SetTexture("blizzard")
        end

        QuestFrameGreetingPanel:Show()

        assert.spy(active.Icon.SetTexture).was.called(2)
        assert.are.equal("complete", active.Icon.SetTexture.calls[2].vals[2])
        assert.are.equal("available", available.Icon.SetTexture.calls[2].vals[2])
        assert.spy(_G.GetActiveQuestID).was.called_with(2)
        assert.spy(_G.GetAvailableQuestInfo).was.called_with(3)
        assert.spy(QuestieDB.GetQuestIDFromName).was.not_called()
        assert.spy(UnitGUID).was.called_with("npc")
    end)

    it("decorates explicit rebuilds and uses a pooled button's current list identity", function()
        local button = GreetingButton(1, 1)
        local buttons = {[button] = true}
        QuestFrameGreetingPanel.titleButtonPool = {EnumerateActive = function() return next, buttons end}
        rebuildGreeting = function() button.Icon:SetTexture("blizzard") end
        _G.QuestFrameGreetingPanel_OnShow()
        assert.are.equal("complete", button.Icon.SetTexture.calls[2].vals[2])
        button.Icon.SetTexture:clear()

        button.isActive = 0
        _G.QuestFrameGreetingPanel_OnShow()

        assert.spy(button.Icon.SetTexture).was.called(2)
        assert.are.equal("available", button.Icon.SetTexture.calls[2].vals[2])
        assert.spy(_G.GetAvailableQuestInfo).was.called_with(1)
    end)

    it("refreshes completion icons when the quest log changes", function()
        local button = GreetingButton(1, 1)
        local buttons = {[button] = true}
        QuestFrameGreetingPanel.titleButtonPool = {EnumerateActive = function() return next, buttons end}
        _G.GetActiveTitle = function() return "Accepted Quest" end
        _G.GetAvailableTitle = function() return nil end
        mocks[1].returns(0)
        QuestgiverFrame.RecheckGreeting()
        assert.spy(button.Icon.SetTexture).was.called_with(button.Icon, "incomplete")
        button.Icon.SetTexture:clear()

        mocks[1].returns(1)
        QuestgiverFrame.RecheckGreeting()

        assert.spy(button.Icon.SetTexture).was.called_with(button.Icon, "complete")
    end)

    it("ignores stale buttons until Blizzard rebuilds a shorter greeting list", function()
        local button = GreetingButton(3, 0)
        local buttons = {[button] = true}
        QuestFrameGreetingPanel.titleButtonPool = {EnumerateActive = function() return next, buttons end}
        _G.GetNumAvailableQuests = function() return 1 end

        QuestgiverFrame.GreetingMark()

        assert.spy(_G.GetAvailableQuestInfo).was.not_called()
        assert.spy(button.Icon.SetTexture).was.not_called()
    end)

    it("keeps Classic numbered-button icons and title-based resolution", function()
        _G.GetActiveQuestID = nil
        _G.GetAvailableQuestInfo = function() return false, false, false, false end
        _G.GetAvailableTitle = function() return "Offered Quest" end
        local button = GreetingButton(2, 0)
        local icon = button.Icon
        button.Icon = nil
        _G.QuestTitleButton1 = button
        _G.QuestTitleButton1QuestIcon = icon

        QuestgiverFrame.GreetingMark()

        assert.spy(QuestieDB.GetQuestIDFromName).was.called_with("Offered Quest", npcGuid, true)
        assert.spy(icon.SetTexture).was.called_with(icon, "available")
        assert.spy(Questie.Error).was.not_called()
    end)

    describe("Classic numbered buttons", function()
        local activeTitles = {"Active Done", "Active Open"}
        local availableTitles = {"Offered One", "Offered Two"}
        local questIds = {["Active Done"] = 101, ["Active Open"] = 102, ["Offered One"] = 201, ["Offered Two"] = 202}
        local completedQuests

        -- Blizzard's Classic QuestFrameGreetingPanel_OnShow names buttons 1..n, active quests first.
        -- Active buttons get ID i, available buttons get ID i - numActiveQuests (classic_era 1.15.9 QuestFrame.lua).
        local function SetUpClassicGreeting(numActive, numAvailable)
            local icons = {}
            for i = 1, numActive + numAvailable do
                local isActive = i <= numActive
                local button = GreetingButton(isActive and i or i - numActive, isActive and 1 or 0)
                icons[i] = button.Icon
                button.Icon = nil
                _G["QuestTitleButton" .. i] = button
                _G["QuestTitleButton" .. i .. "QuestIcon"] = icons[i]
            end
            _G.GetNumActiveQuests = function() return numActive end
            _G.GetNumAvailableQuests = function() return numAvailable end
            return icons
        end

        ---@param icon table
        ---@return string texture
        local function LastTexture(icon)
            local calls = icon.SetTexture.calls
            return calls[#calls].vals[2]
        end

        before_each(function()
            _G.GetActiveQuestID = nil
            _G.GetAvailableQuestInfo = function() return false, false, false, false end
            _G.GetActiveTitle = spy.new(function(index) return activeTitles[index] end)
            _G.GetAvailableTitle = spy.new(function(index) return availableTitles[index] end)
            completedQuests = {[101] = true}
            mocks[1].invokes(function(questId) return completedQuests[questId] and 1 or 0 end)
            mocks[5].invokes(function(title) return questIds[title] end)
        end)

        it("resolves active and available buttons by their own list index", function()
            local icons = SetUpClassicGreeting(2, 2)

            QuestgiverFrame.GreetingMark()

            assert.spy(icons[1].SetTexture).was.called_with(icons[1], "complete")
            assert.spy(icons[2].SetTexture).was.called_with(icons[2], "incomplete")
            assert.spy(icons[3].SetTexture).was.called_with(icons[3], "available")
            assert.spy(icons[4].SetTexture).was.called_with(icons[4], "available")
            assert.spy(_G.GetActiveTitle).was.called_with(1)
            assert.spy(_G.GetActiveTitle).was.called_with(2)
            assert.spy(_G.GetAvailableTitle).was.called_with(1)
            assert.spy(_G.GetAvailableTitle).was.called_with(2)
            assert.spy(_G.GetAvailableTitle).was.not_called_with(3)
            assert.spy(QuestieDB.GetQuestIDFromName).was.called_with("Active Done", npcGuid, false)
            assert.spy(QuestieDB.GetQuestIDFromName).was.called_with("Offered Two", npcGuid, true)
            assert.spy(Questie.Error).was.not_called()
        end)

        it("keeps Questie's icons after the XML-bound OnShow and later native rebuilds", function()
            local icons = SetUpClassicGreeting(1, 1)
            completedQuests[101] = nil
            rebuildGreeting = function()
                for _, icon in ipairs(icons) do
                    icon:SetTexture("blizzard")
                end
            end

            QuestFrameGreetingPanel:Show()

            assert.are.equal("incomplete", LastTexture(icons[1]))
            assert.are.equal("available", LastTexture(icons[2]))

            -- The quest log update completes the active quest, then Blizzard rebuilds the open greeting.
            completedQuests[101] = true
            _G.QuestFrameGreetingPanel_OnShow()

            assert.are.equal("complete", LastTexture(icons[1]))
            assert.are.equal("available", LastTexture(icons[2]))
        end)
    end)

    it("leaves native icons alone when the option is disabled", function()
        local button = GreetingButton(1, 0)
        local buttons = {[button] = true}
        QuestFrameGreetingPanel.titleButtonPool = {EnumerateActive = function() return next, buttons end}
        Questie.db.profile.enableQuestFrameIcons = false

        QuestgiverFrame.GreetingMark()
        QuestFrameGreetingPanel:Show()
        _G.QuestFrameGreetingPanel_OnShow()

        assert.spy(button.Icon.SetTexture).was.not_called()
    end)

    it("does not decorate Blizzard's greeting before Questie has started", function()
        Questie.started = false

        QuestFrameGreetingPanel:Show()
        _G.QuestFrameGreetingPanel_OnShow()

        assert.spy(UnitGUID).was.not_called()
    end)

end)

describe("QuestgiverFrame gossip icons", function()
    local QuestgiverFrame
    local originals, mocks, nextFrame
    local originalAvailableSetup, originalActiveSetup
    local availableButton, activeButton
    local globals = {
        "GossipAvailableQuestButtonMixin", "GossipActiveQuestButtonMixin", "GossipFrame", "C_Timer",
        "QuestFrameGreetingPanel", "QuestFrameGreetingPanel_OnShow", "UnitGUID",
    }

    local function GossipButton(elementData)
        return {
            Icon = {SetTexture = spy.new(function() end)},
            GetElementData = function() return elementData end,
        }
    end

    before_each(function()
        originals = {IsForever = Questie.IsForever, started = Questie.started, icons = Questie.icons,
            enabled = Questie.db.profile.enableQuestFrameIcons}
        for _, name in ipairs(globals) do
            originals[name] = _G[name]
            _G[name] = nil
        end
        Questie.icons = {available = "available", incomplete = "incomplete", complete = "complete"}
        Questie.started = true
        Questie.db.profile.enableQuestFrameIcons = true
        mocks = {
            stub(QuestieDB, "IsComplete", function() return 1 end),
            stub(QuestieDB, "IsPvPQuest", function() return false end),
            stub(QuestieDB, "IsActiveEventQuest", function() return false end),
            stub(QuestieDB, "IsRepeatable", function() return false end),
            stub(QuestieDB, "IsDungeonQuest", function() return false end),
        }

        originalAvailableSetup = function() end
        originalActiveSetup = function() end
        _G.GossipAvailableQuestButtonMixin = {Setup = originalAvailableSetup}
        _G.GossipActiveQuestButtonMixin = {Setup = originalActiveSetup}
        availableButton = GossipButton({availableQuestButton = {}, info = {questID = 783}})
        activeButton = GossipButton({activeQuestButton = {}, info = {questID = 784}})
        _G.GossipFrame = {
            IsShown = function() return true end,
            GreetingPanel = {ScrollBox = {ForEachFrame = function(_, func)
                func(availableButton)
                func(activeButton)
                func(GossipButton({greetingTextFrame = {}}))
            end}},
        }
        nextFrame = nil
        _G.C_Timer = {After = function(_, callback) nextFrame = callback end}
    end)

    after_each(function()
        for _, mock in ipairs(mocks) do
            mock:revert()
        end
        for _, name in ipairs(globals) do
            _G[name] = originals[name]
        end
        Questie.IsForever = originals.IsForever
        Questie.started = originals.started
        Questie.icons = originals.icons
        Questie.db.profile.enableQuestFrameIcons = originals.enabled
    end)

    local function Load()
        dofile("Modules/Quest/QuestgiverFrame.lua")
        QuestgiverFrame = QuestieLoader:ImportModule("QuestgiverFrame")
    end

    it("never replaces Blizzard's gossip button Setup on Forever", function()
        Questie.IsForever = true
        Load()

        assert.are.equal(originalAvailableSetup, GossipAvailableQuestButtonMixin.Setup)
        assert.are.equal(originalActiveSetup, GossipActiveQuestButtonMixin.Setup)
    end)

    it("sets the icons on the next frame on Forever", function()
        Questie.IsForever = true
        Load()

        QuestgiverFrame.GossipMark()
        assert.spy(availableButton.Icon.SetTexture).was.not_called()
        nextFrame()

        assert.spy(availableButton.Icon.SetTexture).was.called_with(availableButton.Icon, "available")
        assert.spy(activeButton.Icon.SetTexture).was.called_with(activeButton.Icon, "complete")
    end)

    it("re-applies the icons when the quest log changes while the dialog is open on Forever", function()
        Questie.IsForever = true
        Load()

        QuestgiverFrame.RecheckGossip()
        nextFrame()

        assert.spy(availableButton.Icon.SetTexture).was.called(1)
    end)

    it("leaves the icons alone when the option is disabled", function()
        Questie.IsForever = true
        Questie.db.profile.enableQuestFrameIcons = false
        Load()

        QuestgiverFrame.GossipMark()

        assert.is_nil(nextFrame)
    end)

    it("keeps the existing Setup decoration on other flavors", function()
        Questie.IsForever = false
        Load()

        assert.are_not.equal(originalAvailableSetup, GossipAvailableQuestButtonMixin.Setup)
        QuestgiverFrame.GossipMark()
        assert.is_nil(nextFrame)
    end)
end)
