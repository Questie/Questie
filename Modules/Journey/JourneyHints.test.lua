dofile("setupTests.lua")

describe("JourneyHints", function()
    ---@type JourneyHints
    local JourneyHints
    local shown, hidden, originalGlobal
    local anchors

    local STEP_KEYS = {"entry", "zone", "search", "plus", "categories", "dungeon", "history", "settings"}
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

    ---@param keys string[]
    local function Acknowledge(keys)
        for _, key in ipairs(keys) do
            JourneyHints.Acknowledge(key)
        end
    end

    before_each(function()
        shown, hidden, anchors = {}, {}, {}
        _G.HelpTip = {
            ButtonStyle = {GotIt = 4},
            Point = {BottomEdgeCenter = 5, LeftEdgeCenter = 11, RightEdgeCenter = 8},
            Show = function(_, parent, info, anchor) table.insert(shown, {parent = parent, anchor = anchor or parent, info = info}) end,
            Hide = function(_, anchor, text) table.insert(hidden, {anchor = anchor, parent = anchor, text = text}) end,
        }

        originalGlobal = Questie.db.global
        Questie.db.global = {journeyHintsSeen = {}}

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        dofile("Modules/Journey/JourneyHints.lua")
        JourneyHints = QuestieLoader:ImportModule("JourneyHints")

        Register("entry", Anchor(true), "minimap")
        Register("entry", Anchor(false), "worldmap")
        for _, key in ipairs({"zone", "search", "plus", "categories", "dungeon", "history", "settings"}) do
            Register(key, Anchor(true))
        end
    end)

    after_each(function()
        _G.HelpTip = nil
        Questie.db.global = originalGlobal
    end)

    describe("the order", function()
        it("should show the hint of the first step first", function()
            JourneyHints.Update()

            assert.are.equal(1, #shown)
            assert.are.equal(anchors.minimap, shown[1].anchor)
            assert.are.equal(MINIMAP_TEXT, shown[1].info.text)
        end)

        it("should show the hints in the order entry, zone, search, plus, categories, dungeon, history, settings", function()
            local texts = {}
            for _, key in ipairs(STEP_KEYS) do
                JourneyHints.Update()
                table.insert(texts, LastShown().text)
                Acknowledge({key})
            end

            assert.are_same({
                MINIMAP_TEXT,
                "Here you find the quests of your current zone.",
                "Search quests, NPCs, objects and items by name or ID.",
                "Click + to start a new tab and browse all quest categories.",
                "Pick a category, like Dungeons, to list the places in it.",
                "Choose a dungeon to see its quests. The numbers show quests that suit your level and those in your log.",
                "Your History moved here.",
                "Open Questie's options from here.",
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
            Acknowledge({"entry", "zone", "search", "plus", "categories", "dungeon"})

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

    describe("the categories", function()
        it("should point at the category from its right, above the window", function()
            Acknowledge({"entry", "zone", "search", "plus"})

            assert.are.equal(anchors.categories, shown[#shown].anchor)
            assert.are.equal(8, LastShown().targetPoint)
            assert.is_true(LastShown().useParentStrata)
        end)

        it("should be followed by the hint of the dungeon list", function()
            Acknowledge({"entry", "zone", "search", "plus", "categories"})

            assert.are.equal(anchors.dungeon, shown[#shown].anchor)
        end)

        it("should hold back the hint of the dungeon list until the dungeons are shown", function()
            Register("dungeon", Anchor(false))
            Acknowledge({"entry", "zone", "search", "plus", "categories"})
            local count = #shown

            JourneyHints.Update()
            assert.are.equal(count, #shown)

            Register("dungeon", Anchor(true))
            JourneyHints.Update()
            assert.are.equal(anchors.dungeon, shown[#shown].anchor)
        end)

        it("should place the hint of the dungeon list below the row, above the window", function()
            Acknowledge({"entry", "zone", "search", "plus", "categories"})

            assert.are.equal(5, LastShown().targetPoint)
            assert.is_true(LastShown().useParentStrata)
        end)
    end)

    describe("a hint that is a child of another frame than the one it points at", function()
        local parent

        before_each(function()
            parent = Anchor(true)
            JourneyHints.Register("categories", function() return anchors.categories, parent end)
            Acknowledge({"entry", "zone", "search", "plus"})
        end)

        it("should be a child of the parent and point at the anchor", function()
            assert.are.equal(parent, shown[#shown].parent)
            assert.are.equal(anchors.categories, shown[#shown].anchor)
        end)

        it("should hide with its anchor", function()
            assert.is_true(LastShown().autoHideWhenTargetHides)
        end)

        it("should be hidden through its parent when its step ends", function()
            JourneyHints.Acknowledge("categories")

            assert.are.equal(parent, hidden[#hidden].parent)
        end)

        it("should wait while the anchor isn't visible, although the parent is", function()
            local count = #shown
            Register("categories", Anchor(false))
            JourneyHints.Register("categories", function() return anchors.categories, parent end)

            JourneyHints.Update()

            assert.are.equal(count, #shown)
        end)
    end)

    describe("the hints that were seen", function()
        it("should be remembered when a step ends", function()
            JourneyHints.Update()
            JourneyHints.Acknowledge("entry")

            assert.is_true(Questie.db.global.journeyHintsSeen.entry)
            assert.is_nil(Questie.db.global.journeyHintsSeen.zone)
        end)

        it("should not be shown again after a reload", function()
            JourneyHints.Update()
            Acknowledge({"entry", "zone"})
            local count = #shown

            dofile("Modules/Journey/JourneyHints.lua")
            JourneyHints = QuestieLoader:ImportModule("JourneyHints")
            Register("entry", Anchor(true), "minimap")
            Register("zone", Anchor(true))
            Register("search", Anchor(true))
            JourneyHints.Update()

            assert.are.equal(count + 1, #shown)
            assert.are.equal(anchors.search, shown[#shown].anchor)
        end)

        it("should show nothing when all of them were seen", function()
            for _, key in ipairs(STEP_KEYS) do
                Questie.db.global.journeyHintsSeen[key] = true
            end

            JourneyHints.Update()

            assert.are.equal(0, #shown)
        end)

        it("should not remember a step that was not up", function()
            JourneyHints.Acknowledge("history")

            assert.is_nil(Questie.db.global.journeyHintsSeen.history)
        end)
    end)

    describe("the Got it action", function()
        it("should run after the step ended, so the step isn't shown again by what it does", function()
            local shownWhenRun
            JourneyHints.SetGotItAction("entry", function() shownWhenRun = #shown end)
            JourneyHints.Update()

            shown[1].info.onAcknowledgeCallback()

            assert.are.equal(2, shownWhenRun)
        end)

        it("should not run when the player did what the hint says", function()
            local ran = false
            JourneyHints.SetGotItAction("entry", function() ran = true end)
            JourneyHints.Update()

            JourneyHints.Acknowledge("entry")

            assert.is_false(ran)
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
end)
