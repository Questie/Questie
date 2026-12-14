dofile("setupTests.lua")

describe("JourneyHints", function()
    ---@type JourneyHints
    local JourneyHints
    local shown, hidden, timers
    local anchors

    local STEP_KEYS = {"entry", "zone", "plus", "search", "history"}
    local MINIMAP_TEXT = "The Journey has been rebuilt! Click the Questie icon to take a look."
    local WORLDMAP_TEXT = "The Journey has been rebuilt! Click this button to take a look."

    local function Anchor(isVisible)
        return {IsVisible = function() return isVisible end}
    end

    local function Register(key, anchor, variant)
        anchors[variant or key] = anchor
        JourneyHints.Register(key, function() return anchors[variant or key] end, variant)
    end

    ---@return table? info The hint that was shown last
    local function LastShown()
        return shown[#shown] and shown[#shown].info
    end

    ---Acknowledges the steps, and lets the delay of a step pass
    ---@param keys string[]
    local function Acknowledge(keys)
        for _, key in ipairs(keys) do
            JourneyHints.Acknowledge(key)
            if timers[1] then
                timers[1].callback()
                timers = {}
            end
        end
    end

    before_each(function()
        shown, hidden, timers, anchors = {}, {}, {}, {}
        _G.C_Timer = {After = function(seconds, callback) table.insert(timers, {seconds = seconds, callback = callback}) end}
        _G.HelpTip = {
            ButtonStyle = {GotIt = 4},
            Point = {BottomEdgeCenter = 5, LeftEdgeCenter = 11, RightEdgeCenter = 8},
            Show = function(_, anchor, info) table.insert(shown, {anchor = anchor, info = info}) end,
            Hide = function(_, anchor, text) table.insert(hidden, {anchor = anchor, text = text}) end,
        }

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        dofile("Modules/Journey/JourneyHints.lua")
        JourneyHints = QuestieLoader:ImportModule("JourneyHints")

        Register("entry", Anchor(true), "minimap")
        Register("entry", Anchor(false), "worldmap")
        for _, key in ipairs({"zone", "plus", "search", "history"}) do
            Register(key, Anchor(true))
        end
    end)

    after_each(function()
        _G.HelpTip, _G.C_Timer = nil, nil
    end)

    describe("the order", function()
        it("should show the hint of the first step first", function()
            JourneyHints.Update()

            assert.are.equal(1, #shown)
            assert.are.equal(anchors.minimap, shown[1].anchor)
            assert.are.equal(MINIMAP_TEXT, shown[1].info.text)
        end)

        it("should show the hints in the order entry, zone, plus, search, history", function()
            local texts = {}
            for _, key in ipairs(STEP_KEYS) do
                JourneyHints.Update()
                table.insert(texts, LastShown().text)
                Acknowledge({key})
            end

            assert.are_same({
                MINIMAP_TEXT,
                "Here you find the quests of your current zone.",
                "Click + to start a new tab and browse all quest categories.",
                "Search quests, NPCs, objects and items by name or ID.",
                "Your History moved here.",
            }, texts)
        end)

        it("should show the next hint when the current one is acknowledged", function()
            JourneyHints.Update()
            JourneyHints.Acknowledge("entry")

            assert.are.equal(2, #shown)
            assert.are.equal(anchors.zone, shown[2].anchor)
        end)

        it("should show the next hint when the player clicks Got it", function()
            JourneyHints.Update()

            shown[1].info.onAcknowledgeCallback()

            assert.are.equal(anchors.zone, shown[2].anchor)
        end)

        it("should hide the current hint when its step is acknowledged by what the player did", function()
            JourneyHints.Update()
            JourneyHints.Acknowledge("entry")

            assert.are.equal(1, #hidden)
            assert.are.equal(anchors.minimap, hidden[1].anchor)
        end)

        it("should ignore steps that are not up", function()
            JourneyHints.Update()
            JourneyHints.Acknowledge("history")

            assert.are.equal(1, #shown)
            assert.are.equal(0, #hidden)
        end)

        it("should only show one hint when it is updated again", function()
            JourneyHints.Update()
            JourneyHints.Update()
            Acknowledge({"entry", "zone", "plus", "search"})

            local last = shown[#shown]
            assert.are.equal(anchors.history, last.anchor)
            assert.are.equal("Your History moved here.", last.info.text)
        end)

        it("should show nothing once all steps are done", function()
            for _, key in ipairs(STEP_KEYS) do
                JourneyHints.Update()
                Acknowledge({key})
            end
            local count = #shown

            JourneyHints.Update()

            assert.are.equal(count, #shown)
        end)
    end)

    describe("anchors", function()
        it("should not show a hint whose anchor is hidden", function()
            Register("entry", Anchor(false), "minimap")

            JourneyHints.Update()

            assert.are.equal(0, #shown)
        end)

        it("should not show a hint without an anchor", function()
            JourneyHints.Register("entry", function() return nil end, "minimap")

            JourneyHints.Update()

            assert.are.equal(0, #shown)
        end)

        it("should wait with the next hint until its anchor is visible", function()
            Register("zone", Anchor(false))
            JourneyHints.Update()
            JourneyHints.Acknowledge("entry")

            assert.are.equal(1, #shown)

            Register("zone", Anchor(true))
            JourneyHints.Update()

            assert.are.equal(anchors.zone, shown[2].anchor)
        end)
    end)

    describe("the entry", function()
        it("should point at the world map button when the minimap button isn't visible", function()
            Register("entry", Anchor(false), "minimap")
            Register("entry", Anchor(true), "worldmap")

            JourneyHints.Update()

            assert.are.equal(1, #shown)
            assert.are.equal(anchors.worldmap, shown[1].anchor)
            assert.are.equal(WORLDMAP_TEXT, shown[1].info.text)
        end)

        it("should prefer the minimap button when both buttons are visible", function()
            Register("entry", Anchor(true), "worldmap")

            JourneyHints.Update()

            assert.are.equal(anchors.minimap, shown[1].anchor)
        end)

        it("should show nothing when neither button is visible", function()
            Register("entry", Anchor(false), "minimap")

            JourneyHints.Update()

            assert.are.equal(0, #shown)
        end)

        it("should move the hint to the other button when only that one is visible later", function()
            JourneyHints.Update()
            Register("entry", Anchor(false), "minimap")
            Register("entry", Anchor(true), "worldmap")

            JourneyHints.Update()

            assert.are.equal(1, #hidden)
            assert.are.equal(anchors.worldmap, shown[2].anchor)
        end)

        it("should show the next hint, whichever button the hint was on", function()
            Register("entry", Anchor(false), "minimap")
            Register("entry", Anchor(true), "worldmap")
            JourneyHints.Update()

            JourneyHints.Acknowledge("entry")

            assert.are.equal(anchors.zone, shown[2].anchor)
        end)

        it("should place the hint of the minimap button at its left", function()
            JourneyHints.Update()

            assert.are.equal(11, LastShown().targetPoint)
        end)

        it("should place the hint of the world map button below it, above the map", function()
            Register("entry", Anchor(false), "minimap")
            Register("entry", Anchor(true), "worldmap")

            JourneyHints.Update()

            assert.are.equal(5, LastShown().targetPoint)
            assert.is_true(LastShown().useParentStrata)
        end)
    end)

    it("should place the hints with an arrow and a Got it button", function()
        JourneyHints.Update()
        JourneyHints.Acknowledge("entry")

        local info = LastShown()
        assert.are.equal(4, info.buttonStyle)
        assert.are.equal(5, info.targetPoint)
        assert.is_true(info.autoEdgeFlipping)
    end)

    describe("the delay before the last hint", function()
        local function AcknowledgeUntilHistory()
            JourneyHints.Update()
            for _, key in ipairs({"entry", "zone", "plus", "search"}) do
                JourneyHints.Acknowledge(key)
            end
        end

        it("should wait 2 seconds before showing the last hint", function()
            AcknowledgeUntilHistory()

            assert.are.equal(4, #shown)
            assert.are.equal(1, #timers)
            assert.are.equal(2, timers[1].seconds)
        end)

        it("should show the last hint when the delay is over", function()
            AcknowledgeUntilHistory()

            timers[1].callback()

            assert.are.equal(anchors.history, shown[5].anchor)
        end)

        it("should not show the last hint before the delay is over, whatever triggers an update", function()
            AcknowledgeUntilHistory()

            JourneyHints.Update()

            assert.are.equal(4, #shown)
        end)

        it("should not delay the hints before it", function()
            JourneyHints.Update()
            JourneyHints.Acknowledge("entry")

            assert.are.equal(0, #timers)
            assert.are.equal(anchors.zone, shown[2].anchor)
        end)
    end)
end)
