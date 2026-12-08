dofile("setupTests.lua")

describe("JourneyHints", function()
    ---@type JourneyHints
    local JourneyHints
    local shown, hidden, timers
    local anchors

    local function Anchor(isVisible)
        return {IsVisible = function() return isVisible end}
    end

    ---@return table? info The hint that was shown last
    local function LastShown()
        return shown[#shown] and shown[#shown].info
    end

    before_each(function()
        shown, hidden, timers = {}, {}, {}
        _G.C_Timer = {After = function(seconds, callback) table.insert(timers, {seconds = seconds, callback = callback}) end}
        _G.HelpTip = {
            ButtonStyle = {GotIt = 4},
            Point = {BottomEdgeCenter = 5, LeftEdgeCenter = 11},
            Show = function(_, anchor, info) table.insert(shown, {anchor = anchor, info = info}) end,
            Hide = function(_, anchor, text) table.insert(hidden, {anchor = anchor, text = text}) end,
        }

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        dofile("Modules/Journey/JourneyHints.lua")
        JourneyHints = QuestieLoader:ImportModule("JourneyHints")

        anchors = {minimap = Anchor(true), zone = Anchor(true), plus = Anchor(true), history = Anchor(true)}
        for key, anchor in pairs(anchors) do
            JourneyHints.Register(key, function() return anchor end)
        end
    end)

    after_each(function()
        _G.HelpTip, _G.C_Timer = nil, nil
    end)

    it("should show the hint of the first step first", function()
        JourneyHints.Update()

        assert.are.equal(1, #shown)
        assert.are.equal(anchors.minimap, shown[1].anchor)
        assert.are.equal("The Journey has been rebuilt! Click the Questie icon to take a look.", shown[1].info.text)
    end)

    it("should not show a hint whose anchor is hidden", function()
        anchors.minimap = Anchor(false)
        JourneyHints.Register("minimap", function() return anchors.minimap end)

        JourneyHints.Update()

        assert.are.equal(0, #shown)
    end)

    it("should not show a hint without an anchor", function()
        JourneyHints.Register("minimap", function() return nil end)

        JourneyHints.Update()

        assert.are.equal(0, #shown)
    end)

    it("should show the next hint when the current one is acknowledged", function()
        JourneyHints.Update()
        JourneyHints.Acknowledge("minimap")

        assert.are.equal(2, #shown)
        assert.are.equal(anchors.zone, shown[2].anchor)
    end)

    it("should hide the current hint when its step is acknowledged by what the player did", function()
        JourneyHints.Update()
        JourneyHints.Acknowledge("minimap")

        assert.are.equal(1, #hidden)
        assert.are.equal(anchors.minimap, hidden[1].anchor)
    end)

    it("should show the next hint when the player clicks Got it", function()
        JourneyHints.Update()

        shown[1].info.onAcknowledgeCallback()

        assert.are.equal(anchors.zone, shown[2].anchor)
    end)

    it("should ignore steps that are not up", function()
        JourneyHints.Update()
        JourneyHints.Acknowledge("history")

        assert.are.equal(1, #shown)
        assert.are.equal(0, #hidden)
        assert.are.equal(anchors.minimap, shown[1].anchor)
    end)

    it("should wait with the next hint until its anchor is visible", function()
        anchors.zone = Anchor(false)
        JourneyHints.Register("zone", function() return anchors.zone end)
        JourneyHints.Update()
        JourneyHints.Acknowledge("minimap")

        assert.are.equal(1, #shown)

        anchors.zone = Anchor(true)
        JourneyHints.Update()

        assert.are.equal(anchors.zone, shown[2].anchor)
    end)

    it("should only ever point at the anchor of the step that is up", function()
        JourneyHints.Update()
        JourneyHints.Update()
        JourneyHints.Acknowledge("minimap")
        JourneyHints.Acknowledge("zone")
        JourneyHints.Acknowledge("plus")
        timers[1].callback()

        local last = shown[#shown]
        assert.are.equal(anchors.history, last.anchor)
        assert.are.equal("Your History moved here.", last.info.text)
    end)

    it("should show nothing once all steps are done", function()
        for _, key in ipairs({"minimap", "zone", "plus", "history"}) do
            JourneyHints.Update()
            JourneyHints.Acknowledge(key)
            if timers[1] then
                timers[1].callback()
                timers = {}
            end
        end
        local count = #shown

        JourneyHints.Update()

        assert.are.equal(count, #shown)
    end)

    it("should place the hint of the minimap button at its left", function()
        JourneyHints.Update()

        assert.are.equal(11, LastShown().targetPoint)
    end)

    it("should place the hints with an arrow and a Got it button", function()
        JourneyHints.Update()
        JourneyHints.Acknowledge("minimap")

        local info = LastShown()
        assert.are.equal(4, info.buttonStyle)
        assert.are.equal(5, info.targetPoint)
        assert.is_true(info.autoEdgeFlipping)
    end)

    describe("the delay before the last hint", function()
        local function AcknowledgeUntilHistory()
            JourneyHints.Update()
            for _, key in ipairs({"minimap", "zone", "plus"}) do
                JourneyHints.Acknowledge(key)
            end
        end

        it("should wait 2 seconds before showing the last hint", function()
            AcknowledgeUntilHistory()

            assert.are.equal(3, #shown)
            assert.are.equal(1, #timers)
            assert.are.equal(2, timers[1].seconds)
        end)

        it("should show the last hint when the delay is over", function()
            AcknowledgeUntilHistory()

            timers[1].callback()

            assert.are.equal(anchors.history, shown[4].anchor)
        end)

        it("should not show the last hint before the delay is over, whatever triggers an update", function()
            AcknowledgeUntilHistory()

            JourneyHints.Update()

            assert.are.equal(3, #shown)
        end)

        it("should not delay the hints before it", function()
            JourneyHints.Update()
            JourneyHints.Acknowledge("minimap")

            assert.are.equal(0, #timers)
            assert.are.equal(anchors.zone, shown[2].anchor)
        end)
    end)
end)
