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
end)
