dofile("setupTests.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")

describe("ExpandQuestButton", function()
    ---@type ExpandQuestButton
    local ExpandQuestButton
    local originalCreateFrame

    local function _Button()
        return ExpandQuestButton.New(1, CreateFrame("Button"))
    end

    before_each(function()
        Questie.db.profile.trackerFontSizeQuest = 12
        Questie.db.profile.trackerFadeMinMaxButtons = false

        originalCreateFrame = _G.CreateFrame
        -- The texture mock lacks the sizing functions of the expand button texture
        _G.CreateFrame = setmetatable({}, {
            __index = originalCreateFrame,
            __call = function(_, ...)
                local frame = originalCreateFrame(...)
                frame.CreateTexture = function()
                    local texture = {}
                    setmetatable(texture, {__index = function() return function() end end})
                    return texture
                end
                return frame
            end,
        })

        dofile("Modules/Tracker/LinePool/ExpandQuestButton.lua")
        ExpandQuestButton = QuestieLoader:ImportModule("ExpandQuestButton")
    end)

    after_each(function()
        _G.CreateFrame = originalCreateFrame
    end)

    describe("when clicked", function()
        local QuestieTracker
        local originalChar, originalQueueUpdate

        before_each(function()
            QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
            originalChar, originalQueueUpdate = Questie.db.char, QuestieTracker.QueueUpdate
            Questie.db.char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}}
            QuestieTracker.QueueUpdate = spy.new(function() end)
        end)

        after_each(function()
            Questie.db.char, QuestieTracker.QueueUpdate = originalChar, originalQueueUpdate
        end)

        ---@param lineMode string "quest" or "achieve": what the title line of the button shows.
        local function _ButtonOnLine(lineMode)
            local button = _Button()
            button.GetParent = function() return {mode = lineMode} end
            return button
        end

        it("should collapse the achievement of its line", function()
            local button = _ButtonOnLine("achieve")
            button.questId, button.zoneId = 1050, "Achievements"

            button.scripts.OnClick(button)

            assert.is_true(Questie.db.char.collapsedQuests[1050])
        end)

        it("should collapse the quest of its line and redraw the tracker, and expand it on the next click", function()
            local button = _ButtonOnLine("quest")
            button.questId, button.zoneId = 303, "Wetlands"

            button.scripts.OnClick(button)

            assert.is_true(Questie.db.char.collapsedQuests[303])
            assert.are_same("Interface\\Buttons\\UI-PlusButton-Up", button:GetHighlightTexture():GetTexture())
            assert.spy(QuestieTracker.QueueUpdate).was.called(1)

            button.scripts.OnClick(button)

            assert.is_nil(Questie.db.char.collapsedQuests[303])
            assert.spy(QuestieTracker.QueueUpdate).was.called(2)
        end)

        it("should keep the quests its group collapsed together in step", function()
            Questie.db.char.minAllQuestsInZone["Wetlands"] = {[304] = true}
            local button = _ButtonOnLine("quest")
            button.questId, button.zoneId = 303, "Wetlands"

            button.scripts.OnClick(button)

            assert.are.same({[303] = true, [304] = true}, Questie.db.char.minAllQuestsInZone["Wetlands"])
        end)

        it("expands a single quest in a minimized zone and requests a redraw", function()
            Questie.db.char.collapsedQuests = {[11] = true, [112] = true}
            Questie.db.char.minAllQuestsInZone = {Elwynn = {[11] = true, [112] = true}}
            local button = _ButtonOnLine("quest")
            button.questId, button.zoneId = 11, "Elwynn"
            button:SetMode(0)

            button.scripts.OnClick(button)

            assert.are_same({[112] = true}, Questie.db.char.collapsedQuests)
            assert.are_same({[112] = true}, Questie.db.char.minAllQuestsInZone.Elwynn)
            assert.spy(QuestieTracker.QueueUpdate).was.called_with()
        end)
    end)

    it("should highlight the minus icon itself on hover", function()
        local button = _Button()

        assert.are_same("Interface\\Buttons\\UI-MinusButton-Up", button:GetHighlightTexture():GetTexture())
    end)

    it("should highlight the plus icon itself on hover when collapsed", function()
        local button = _Button()

        button:SetMode(0)

        assert.are_same("Interface\\Buttons\\UI-PlusButton-Up", button:GetHighlightTexture():GetTexture())
    end)
end)
