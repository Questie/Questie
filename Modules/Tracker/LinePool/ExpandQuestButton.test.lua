dofile("setupTests.lua")

describe("ExpandQuestButton", function()
    ---@type ExpandQuestButton
    local ExpandQuestButton
    local originalCreateFrame, originalForever

    local function _Button()
        return ExpandQuestButton.New(1, CreateFrame("Button"))
    end

    before_each(function()
        Questie.db.profile.trackerFontSizeQuest = 12
        Questie.db.profile.trackerFadeMinMaxButtons = false

        originalCreateFrame = _G.CreateFrame
        originalForever = Questie.IsForever
        Questie.IsForever = false
        -- The texture mock lacks the sizing functions of the expand button texture
        _G.CreateFrame = setmetatable({}, {
            __index = originalCreateFrame,
            __call = function(_, ...)
                local frame = originalCreateFrame(...)
                function frame:SetHighlightAtlas(atlas, blend)
                    self.highlightAtlas, self.highlightBlend = atlas, blend
                end
                frame.CreateTexture = function()
                    local texture = {}
                    function texture:SetAtlas(atlas) self.atlas = atlas end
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
        Questie.IsForever = originalForever
    end)

    it("uses Journey's Forever artwork for both the icon and the hover highlight", function()
        Questie.IsForever = true
        local button = _Button()
        assert.are.equal("common-button-dropdown-open", button.texture.atlas)
        assert.are.equal(button.texture.atlas, button.highlightAtlas)
        assert.are.equal("ADD", button.highlightBlend)

        button:SetMode(0)
        assert.are.equal("common-button-dropdown-closed", button.texture.atlas)
        assert.are.equal(button.texture.atlas, button.highlightAtlas)
        assert.are.equal("ADD", button.highlightBlend)
    end)

    it("expands a single quest in a minimized zone and requests a redraw", function()
        local tracker = QuestieLoader:ImportModule("QuestieTracker")
        tracker.QueueUpdate = spy.new(function() end)
        Questie.db.char.collapsedQuests = {[11] = true, [112] = true}
        Questie.db.char.minAllQuestsInZone = {Elwynn = {[11] = true, [112] = true}}
        local button = _Button()
        button.questId, button.zoneId = 11, "Elwynn"
        button:SetMode(0)

        button.scripts.OnClick(button)

        assert.are_same({[112] = true}, Questie.db.char.collapsedQuests)
        assert.are_same({[112] = true}, Questie.db.char.minAllQuestsInZone.Elwynn)
        assert.spy(tracker.QueueUpdate).was.called_with()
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
