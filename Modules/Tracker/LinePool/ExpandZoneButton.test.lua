dofile("setupTests.lua")
dofile("Modules/Tracker/TrackerCollapse.lua")
dofile("Modules/Tracker/Relevance/TrackerLazyMode.lua")

describe("ExpandZoneButton", function()
    ---@type ExpandZoneButton
    local ExpandZoneButton
    local QuestieTracker, QuestieCombatQueue, TrackerBaseFrame
    local originalChar, originalIsShiftKeyDown, originalCTimer, originalQueue, originalUpdate, originalCreateFrame
    local isShiftKeyDown, button

    local function _Click()
        button.scripts.OnMouseDown(button, "LeftButton")
        button.scripts.OnMouseUp(button, "LeftButton")
    end

    before_each(function()
        QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
        QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
        TrackerBaseFrame = QuestieLoader:ImportModule("TrackerBaseFrame")
        originalChar, originalIsShiftKeyDown, originalCTimer = Questie.db.char, _G.IsShiftKeyDown, _G.C_Timer
        originalQueue, originalUpdate = QuestieCombatQueue.Queue, QuestieTracker.Update

        Questie.db.char = {collapsedQuests = {}, collapsedZones = {}, minAllQuestsInZone = {}}
        isShiftKeyDown = false
        _G.IsShiftKeyDown = function() return isShiftKeyDown end
        _G.C_Timer = {After = function(_, callback) callback() end}
        QuestieCombatQueue.Queue = function(_, callback) callback() end
        QuestieTracker.Update = spy.new(function() end)
        TrackerBaseFrame.isMoving = false

        originalCreateFrame = _G.CreateFrame
        -- The frame mock lacks the drag registration of a button
        _G.CreateFrame = setmetatable({}, {
            __index = originalCreateFrame,
            __call = function(_, ...)
                local frame = originalCreateFrame(...)
                frame.RegisterForDrag = function() end
                return frame
            end,
        })

        dofile("Modules/Tracker/LinePool/ExpandZoneButton.lua")
        ExpandZoneButton = QuestieLoader:ImportModule("ExpandZoneButton")
        button = ExpandZoneButton.New(1, CreateFrame("Button"), function() end, function() end)
        button.zoneId = "Wetlands"
    end)

    after_each(function()
        Questie.db.char, _G.IsShiftKeyDown, _G.C_Timer = originalChar, originalIsShiftKeyDown, originalCTimer
        QuestieCombatQueue.Queue, QuestieTracker.Update = originalQueue, originalUpdate
        _G.CreateFrame = originalCreateFrame
    end)

    it("should collapse its group and redraw the tracker when clicked, and expand it on the next click", function()
        _Click()

        assert.is_true(Questie.db.char.collapsedZones["Wetlands"])
        assert.spy(QuestieTracker.Update).was.called(1)

        _Click()

        assert.is_nil(Questie.db.char.collapsedZones["Wetlands"])
        assert.spy(QuestieTracker.Update).was.called(2)
    end)

    it("should not toggle its group for the mouse release that ends a drag of the tracker", function()
        button.ignoreNextMouseUp = true

        button.scripts.OnMouseUp(button, "LeftButton")

        assert.is_nil(Questie.db.char.collapsedZones["Wetlands"])
    end)

    describe("with Shift held", function()
        before_each(function()
            isShiftKeyDown = true
        end)

        it("should collapse every quest the tracker lists under its group, then expand the same quests again", function()
            button.scripts.OnMouseDown(button, "LeftButton")
            -- The tracker update queued by the press adds the group's quests while the list is open.
            assert.is_true(Questie.db.char.minAllQuestsInZone["Wetlands"].isTrue)
            Questie.db.char.minAllQuestsInZone["Wetlands"][303] = true
            Questie.db.char.minAllQuestsInZone["Wetlands"][304] = true

            button.scripts.OnMouseUp(button, "LeftButton")

            assert.are.same({[303] = true, [304] = true}, Questie.db.char.collapsedQuests)
            assert.is_nil(Questie.db.char.collapsedZones["Wetlands"])

            _Click()

            assert.are.same({}, Questie.db.char.collapsedQuests)
            assert.is_nil(Questie.db.char.minAllQuestsInZone["Wetlands"])
        end)

        it("should leave the quests of a collapsed group alone", function()
            Questie.db.char.collapsedZones["Wetlands"] = true

            button.scripts.OnMouseDown(button, "LeftButton")
            button.scripts.OnMouseUp(button, "LeftButton")

            assert.is_nil(Questie.db.char.minAllQuestsInZone["Wetlands"])
            assert.is_true(Questie.db.char.collapsedZones["Wetlands"])
        end)
    end)
end)
