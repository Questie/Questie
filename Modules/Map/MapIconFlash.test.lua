dofile("setupTests.lua")

describe("MapIconFlash", function()
    ---@type MapIconFlash
    local MapIconFlash
    local QuestieMap, QuestieWaypoints
    local originalCTimer, originalQuestIdFrames, originalManualFrames, originalSetSolo
    local tickers, icon

    before_each(function()
        originalCTimer = _G.C_Timer
        QuestieMap = QuestieLoader:ImportModule("QuestieMap")
        originalQuestIdFrames = QuestieMap.questIdFrames
        originalManualFrames = QuestieMap.manualFrames
        QuestieMap.manualFrames = {}
        QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")
        originalSetSolo = QuestieWaypoints.SetSolo
        QuestieWaypoints.SetSolo = spy.new(function() end)
        tickers = {}
        _G.C_Timer = {
            NewTicker = function(interval, callback)
                local ticker = {Cancel = spy.new(function() end), callback = callback, interval = interval}
                table.insert(tickers, ticker)
                return ticker
            end,
            After = function() end,
        }
        CreateFrame.resetMockedFrames()
        icon = CreateFrame("Button")
        icon:SetWidth(16)
        icon:SetHeight(16)
        icon.IsShown = function(self) return self:IsVisible() end
        icon:Show()
        _G.QuestieFlashTestIcon = icon
        QuestieMap.questIdFrames = {[54] = {"QuestieFlashTestIcon"}}

        dofile("Modules/Map/MapIconFlash.lua")
        MapIconFlash = QuestieLoader:ImportModule("MapIconFlash")
    end)

    after_each(function()
        _G.C_Timer = originalCTimer
        _G.QuestieFlashTestIcon = nil
        _G.QuestieFlashTestOther = nil
        _G.QuestieFlashTestTownsfolk = nil
        QuestieMap.questIdFrames = originalQuestIdFrames
        QuestieMap.manualFrames = originalManualFrames
        QuestieWaypoints.SetSolo = originalSetSolo
    end)

    ---Runs the flash until its timers want to end it
    local function _RunToEnd()
        local afters = {}
        _G.C_Timer.After = function(_, callback) table.insert(afters, callback) end
        for _ = 1, 50 do
            if #afters > 0 then
                break
            end
            tickers[1].callback()
        end
        for _, callback in ipairs(afters) do
            callback()
        end
    end

    local function _AddOtherIcon()
        local other = CreateFrame("Button")
        other:Show()
        other.IsShown = function(self) return self:IsVisible() end
        _G.QuestieFlashTestOther = other
        QuestieMap.questIdFrames[55] = {"QuestieFlashTestOther"}
        return other
    end

    it("should not flash, nor hide the other icons, when every frame is hidden", function()
        local other = _AddOtherIcon()
        icon.hidden = true

        MapIconFlash.Flash({icon})

        assert.is_nil(tickers[1])
        assert.is_true(other:IsVisible())
    end)

    it("should flash only the frames that aren't hidden", function()
        local other = _AddOtherIcon()
        other.hidden = true
        other:SetWidth(16)

        MapIconFlash.Flash({icon, other})
        tickers[1].callback()

        assert.are_same(17, icon:GetWidth())
        assert.are_same(16, other:GetWidth())
    end)

    it("should animate the flash in steps of 0.065 seconds", function()
        MapIconFlash.Flash({icon})

        assert.are_same(0.065, tickers[1].interval)
    end)

    it("should pulse the given frames", function()
        MapIconFlash.Flash({icon})
        tickers[1].callback()

        assert.are_same(17, icon:GetWidth())
    end)

    it("should restore the size of the frames when the flash is over", function()
        MapIconFlash.Flash({icon})

        _RunToEnd()

        assert.are_same(16, icon:GetWidth())
        assert.is_nil(icon._size)
    end)

    it("should hide other icons only while the flash runs", function()
        local other = _AddOtherIcon()

        MapIconFlash.Flash({icon})
        local hiddenDuringFlash = (not other:IsVisible())
        local flashedStaysVisible = icon:IsVisible()
        _RunToEnd()

        assert.is_true(hiddenDuringFlash)
        assert.is_true(flashedStaysVisible)
        assert.is_true(other:IsVisible())
        assert.spy(QuestieWaypoints.SetSolo).was.called_with(nil)
    end)

    it("should hide townsfolk icons only while the flash runs", function()
        local townsfolkIcon = CreateFrame("Button")
        townsfolkIcon:Show()
        townsfolkIcon.IsShown = function(self) return self:IsVisible() end
        _G.QuestieFlashTestTownsfolk = townsfolkIcon
        QuestieMap.manualFrames = {Vendor = {[1] = {"QuestieFlashTestTownsfolk"}}}

        MapIconFlash.Flash({icon})
        local hiddenDuringFlash = (not townsfolkIcon:IsVisible())
        _RunToEnd()

        assert.is_true(hiddenDuringFlash)
        assert.is_true(townsfolkIcon:IsVisible())
    end)

    it("should show only the paths of the flashed frames", function()
        icon.data = {}

        MapIconFlash.Flash({icon})

        assert.spy(QuestieWaypoints.SetSolo).was.called_with({[icon.data] = true})
    end)

    it("should stop a running flash and restore icon sizes before flashing again", function()
        MapIconFlash.Flash({icon})
        tickers[1].callback()

        MapIconFlash.Flash({icon})

        assert.spy(tickers[1].Cancel).was.called()
        assert.are_same(16, icon._size)
    end)

    describe("FlashQuest", function()
        local originalGetFrames

        before_each(function()
            originalGetFrames = QuestieMap.GetFramesForQuest
            QuestieMap.GetFramesForQuest = function(_, questId)
                if questId == 54 then
                    return {QuestieFlashTestIcon = icon, QuestieFlashTestMini = {miniMapIcon = true}}
                end
                return {}
            end
        end)

        after_each(function()
            QuestieMap.GetFramesForQuest = originalGetFrames
        end)

        it("should flash the world map icons of the quest", function()
            MapIconFlash.FlashQuest(54)
            tickers[1].callback()

            assert.are_same(17, icon:GetWidth())
            assert.spy(QuestieWaypoints.SetSolo).was.called_with({})
        end)

        it("should not flash minimap icons", function()
            local mini = {miniMapIcon = true, GetWidth = function() return 10 end}
            QuestieMap.GetFramesForQuest = function() return {mini = mini} end

            MapIconFlash.FlashQuest(54)

            assert.is_nil(tickers[1])
        end)

        it("should do nothing without icons", function()
            local other = _AddOtherIcon()

            MapIconFlash.FlashQuest(99)

            assert.is_nil(tickers[1])
            assert.is_true(other:IsVisible())
        end)
    end)

    describe("FlashVisibleQuest", function()
        local layer, placed
        local pins, originalEnumerate, originalGetFrames

        before_each(function()
            layer = CreateFrame("Frame")
            layer:Show()
            placed = {[icon] = layer}
            pins = QuestieLoader:ImportModule("HBDPins")
            originalEnumerate = pins.EnumerateWorldMapIcons
            pins.EnumerateWorldMapIcons = function() return pairs(placed) end
            originalGetFrames = QuestieMap.GetFramesForQuest
            QuestieMap.GetFramesForQuest = function(_, questId)
                if questId == 54 then return {icon} end
                if questId == 55 then return {_G.QuestieFlashTestOther} end
                return {}
            end
        end)

        after_each(function()
            pins.EnumerateWorldMapIcons = originalEnumerate
            QuestieMap.GetFramesForQuest = originalGetFrames
        end)

        it("leaves other icons alone when the map is closed, the quest is hidden or the pin is off-map", function()
            local other = _AddOtherIcon()
            layer:Hide()
            assert.is_false(MapIconFlash.FlashVisibleQuest(54))
            layer:Show()
            icon.hidden = true
            assert.is_false(MapIconFlash.FlashVisibleQuest(54))
            icon.hidden = false
            placed[icon] = nil
            assert.is_false(MapIconFlash.FlashVisibleQuest(54))
            assert.is_nil(tickers[1])
            assert.is_true(other:IsVisible())
        end)

        it("can switch directly to a quest temporarily hidden by the running flash", function()
            local other = _AddOtherIcon()
            other:SetWidth(16)
            placed[other] = layer
            assert.is_true(MapIconFlash.FlashVisibleQuest(54))
            tickers[1].callback()
            assert.are_equal(17, icon:GetWidth())
            assert.is_false(other:IsVisible())
            assert.is_true(MapIconFlash.FlashVisibleQuest(55))
            assert.is_true(other:IsVisible())
            assert.are_equal(16, icon:GetWidth())
            tickers[2].callback()
            assert.are_equal(17, other:GetWidth())
        end)
    end)

    describe("FlashManual", function()
        local note, objectNote

        before_each(function()
            note = CreateFrame("Button")
            note:SetWidth(12)
            objectNote = CreateFrame("Button")
            objectNote:SetWidth(14)
            for _, frame in pairs({note, objectNote}) do
                frame._loaded = true
                frame:Show()
                frame.IsShown = function(self) return self:IsVisible() end
            end
            _G.QuestieFlashTestNote, _G.QuestieFlashTestObjectNote = note, objectNote
            QuestieMap.manualFrames = {any = {[197] = {"QuestieFlashTestNote"}, [-55] = {"QuestieFlashTestObjectNote"}}}
        end)

        after_each(function()
            _G.QuestieFlashTestNote, _G.QuestieFlashTestObjectNote = nil, nil
        end)

        it("should flash the note of an NPC", function()
            MapIconFlash.FlashManual("npc", 197)
            tickers[1].callback()

            assert.are_same(13, note:GetWidth())
            assert.are_same(14, objectNote:GetWidth())
        end)

        it("should flash the note of an object", function()
            MapIconFlash.FlashManual("object", 55)
            tickers[1].callback()

            assert.are_same(15, objectNote:GetWidth())
            assert.are_same(12, note:GetWidth())
        end)

        it("should hide the other notes while it flashes", function()
            MapIconFlash.FlashManual("npc", 197)

            assert.is_true(note:IsVisible())
            assert.is_false(objectNote:IsVisible())
        end)

        it("should wait for a note to be drawn before it flashes it", function()
            note._loaded = false

            MapIconFlash.FlashManual("npc", 197)

            assert.is_true(note:IsVisible())
            assert.are_same(1, #tickers)
            assert.is_true(objectNote:IsVisible())

            tickers[1].callback()
            assert.are_same(1, #tickers)

            note._loaded = true
            tickers[1].callback()

            assert.are_same(2, #tickers)
            assert.is_false(objectNote:IsVisible())
            tickers[2].callback()
            assert.are_same(13, note:GetWidth())
        end)

        it("should not flash a note that was waited for when another flash started meanwhile", function()
            note._loaded = false
            MapIconFlash.FlashManual("npc", 197)
            local waiting = tickers[1]

            MapIconFlash.FlashManual("object", 55)
            note._loaded = true
            waiting.callback()

            assert.spy(waiting.Cancel).was.called()
            assert.are_same(2, #tickers)
            tickers[2].callback()
            assert.are_same(12, note:GetWidth())
            assert.are_same(15, objectNote:GetWidth())
        end)

        it("should stop waiting when a flash without anything to flash replaces the request", function()
            note._loaded = false
            MapIconFlash.FlashManual("npc", 197)
            local waiting = tickers[1]
            icon.hidden = true

            MapIconFlash.Flash({icon})

            assert.spy(waiting.Cancel).was.called()
            assert.is_nil(tickers[2])
        end)

        it("should stop waiting when a request for a note without frames replaces it", function()
            note._loaded = false
            MapIconFlash.FlashManual("npc", 197)
            local waiting = tickers[1]

            MapIconFlash.FlashManual("npc", 1)

            assert.spy(waiting.Cancel).was.called()
        end)

        it("should stop waiting when the note was removed meanwhile", function()
            note._loaded = false
            MapIconFlash.FlashManual("npc", 197)
            local waiting = tickers[1]

            QuestieMap.manualFrames.any[197] = nil
            note._loaded = true
            waiting.callback()

            assert.spy(waiting.Cancel).was.called()
            assert.is_nil(tickers[2])
            assert.is_true(objectNote:IsVisible())
        end)

        it("should keep waiting while the note is registered but not drawn", function()
            note._loaded = false
            MapIconFlash.FlashManual("npc", 197)

            tickers[1].callback()

            assert.spy(tickers[1].Cancel).was_not.called()
        end)

        it("should not flash a note that is hidden", function()
            note.hidden = true

            MapIconFlash.FlashManual("npc", 197)

            assert.is_nil(tickers[1])
            assert.is_true(objectNote:IsVisible())
        end)

        it("should do nothing without a note", function()
            MapIconFlash.FlashManual("npc", 1)
            MapIconFlash.FlashManual("object", 197)

            assert.is_nil(tickers[1])
        end)
    end)
end)
