dofile("setupTests.lua")
dofile("Public/Legacy.lua")
-- Questie.lua publishes the compatibility loader. Keep the harness's private loader for module mocks.
local QuestieLoader = _G.QuestieLoader
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

describe("Questie", function()
    local startupCalls
    local Profiler
    local QuestieValidateGameCache
    local originalProfilerStartStartup
    local originalProfilerImportLoadTimings
    local originalLoaderFinishLoadTimings
    local originalStartCheck
    local originalQuestiePrint
    local originalProfilerEnabled

    before_each(function()
        startupCalls = {}
        _G.QuestieLoader = nil
        originalProfilerEnabled = _G.QuestieProfilerEnabled
        -- Profiling is opt-in, so the tests below that expect it to arm must opt in.
        _G.QuestieProfilerEnabled = true
        Profiler = QuestieLoader:ImportModule("Profiler")
        QuestieValidateGameCache = QuestieLoader:ImportModule("QuestieValidateGameCache")
        originalProfilerStartStartup = Profiler.StartStartup
        originalProfilerImportLoadTimings = Profiler.ImportLoadTimings
        originalLoaderFinishLoadTimings = QuestieLoader.FinishLoadTimings
        originalStartCheck = QuestieValidateGameCache.StartCheck
        originalQuestiePrint = Questie.Print

        Profiler.StartStartup = function(_, showUI)
            table.insert(startupCalls, {name = "profiler", showUI = showUI})
            return true
        end
        QuestieLoader.FinishLoadTimings = function()
            table.insert(startupCalls, {name = "loadClose"})
        end
        Profiler.ImportLoadTimings = function()
            table.insert(startupCalls, {name = "loadImport"})
        end
        QuestieValidateGameCache.StartCheck = function()
            table.insert(startupCalls, {name = "cache"})
        end
    end)

    after_each(function()
        _G.QuestieLoader = QuestieLoader
        _G.QuestieProfilerEnabled = originalProfilerEnabled
        Profiler.StartStartup = originalProfilerStartStartup
        Profiler.ImportLoadTimings = originalProfilerImportLoadTimings
        QuestieLoader.FinishLoadTimings = originalLoaderFinishLoadTimings
        QuestieValidateGameCache.StartCheck = originalStartCheck
        Questie.Print = originalQuestiePrint
    end)

    it("publishes filtered legacy lookups and the tooltip getter before API readiness", function()
        _G.QuestieProfilerEnabled = nil
        local pins = QuestieLoader:CreateModule("HBDPins")
        QuestieLoader:CreateModule("QuestieMap")
        local tooltips = QuestieLoader:CreateModule("QuestieTooltips")
        tooltips.GetTooltip = function(key)
            if key == "m_123" then return {"Wolves", "   3/8 Wolves slain"} end
        end
        dofile("Public/GetTooltip.lua")
        dofile("Questie.lua")

        local public = _G.QuestieLoader
        assert.is_false(Questie.API.isReady)
        assert.are_equal(public._modules.HBDPins, public:ImportModule("HBDPins"))
        assert.are_not_equal(pins, public._modules.HBDPins)
        assert.are_equal(QuestieCompat, public._modules.QuestieCompat)
        assert.is_nil(public._modules.QuestieMap)
        assert.is_nil(public._modules.Profiler)
        assert.is_nil(public:ImportModule("QuestieLoader"))
        assert.is_nil(public:ImportModule("_modules"))
        assert.is_nil(public:ImportModule("QuestieMap"))
        -- Even with startup profiling disabled, the engine can start a session without opening the window.
        assert.is_nil(public:ImportModule("Profiler"))
        assert.are_equal(QuestieCompat, public:ImportModule("QuestieCompat"))
        assert.are_equal(pins, QuestieLoader:ImportModule("HBDPins"))
        assert.is_nil(getmetatable(public))
        assert.are_same({ImportModule = public.ImportModule, _modules = public._modules}, public)

        local plater = public._modules["QuestieTooltips"]
        assert.are_same({GetTooltip = Questie.API.GetTooltip}, plater)
        assert.is_nil(plater.GetTooltip("m_123"))
        Questie.API.isReady = true
        assert.are_same({"Wolves", "   3/8 Wolves slain"}, plater.GetTooltip("m_123"))
        Questie.API.isReady = false
    end)

    it("keeps the map API connected to both private modules when another addon replaces the loader", function()
        ---@type HBDPins
        local pins = QuestieLoader:ImportModule("HBDPins")
        pins.SetWorldMapViewport = spy.new(function() return true end)
        ---@type QuestieMap
        local map = QuestieLoader:ImportModule("QuestieMap")
        map.utils = {MAX_ICON_BASE_FRAME_LEVEL = 8992}
        map.SetWorldMapIconBaseFrameLevel = spy.new(function() return true end)
        dofile("Public/WorldMapIcons.lua")
        dofile("Questie.lua")
        _G.QuestieLoader = {}
        Questie.API.isReady = true

        assert.is_true(Questie.API.SetWorldMapViewport(37, 0, 0, 1, 1))
        assert.spy(pins.SetWorldMapViewport).was.called_with(37, 0, 0, 1, 1)
        assert.is_true(Questie.API.SetWorldMapIconBaseFrameLevel(2100, 2050))
        assert.spy(map.SetWorldMapIconBaseFrameLevel).was.called_with(2100, 2050)
        Questie.API.isReady = false
    end)

    it("dispatches both Bindings.xml actions without a global loader", function()
        local journey = QuestieLoader:ImportModule("QuestieJourney")
        local tracker = QuestieLoader:ImportModule("QuestieTracker")
        journey.ToggleJourneyWindow = spy.new(function() end)
        tracker.ToggleTracker = spy.new(function() end)
        dofile("Questie.lua")

        local file = assert(io.open("Bindings.xml"))
        local xml = file:read("*a")
        file:close()
        ---@type table<string, function>
        local bindings = {}
        for name, body in xml:gmatch('<Binding name="([%w_]+)"[^>]*>(.-)</Binding>') do
            bindings[name] = setfenv(assert(loadstring(body)), {Questie = Questie})
        end

        bindings.QUESTIE_TOGGLE_JOURNEY()
        assert.spy(journey.ToggleJourneyWindow).was.called_with(journey)
        bindings.QUESTIE_TOGGLE_TRACKER()
        assert.spy(tracker.ToggleTracker).was.called_with()
    end)

    it("shows profiling immediately before Game Cache Validation", function()
        dofile("Questie.lua")

        assert.are_same("profiler", startupCalls[1].name)
        assert.is_true(startupCalls[1].showUI)
        assert.are_same("cache", startupCalls[2].name)
        -- The final file interval closes before its rows are published, after every other startup call.
        assert.are_same("loadClose", startupCalls[3].name)
        assert.are_same("loadImport", startupCalls[4].name)
        assert.are_same(4, #startupCalls)
    end)

    it("does not arm profiling when it has not been enabled", function()
        _G.QuestieProfilerEnabled = nil

        dofile("Questie.lua")

        assert.are_same(1, #startupCalls)
        assert.are_same("cache", startupCalls[1].name)
    end)

    it("starts Game Cache Validation and closes load timing when profiler startup throws", function()
        local reportedErrors = {}
        Profiler.StartStartup = function()
            error("expected profiler startup failure")
        end
        Questie.Print = function(_, errorPrefix, message, profilerError)
            table.insert(reportedErrors, {errorPrefix, message, profilerError})
        end

        dofile("Questie.lua")

        assert.are_same({"cache", "loadClose", "loadImport"}, {
            startupCalls[1].name,
            startupCalls[2].name,
            startupCalls[3].name,
        })
        assert.are_same(1, #reportedErrors)
        assert.are_same("|cffff0000[ERROR]|r", reportedErrors[1][1])
        assert.are_same("QuestieProfiler failed during Addon Load", reportedErrors[1][2])
        assert.is_truthy(string.find(reportedErrors[1][3], "expected profiler startup failure", 1, true))
    end)

    it("reports a profiler startup that quietly declines to arm", function()
        local reportedErrors = {}
        Profiler.StartStartup = function()
            return false
        end
        Questie.Print = function(_, errorPrefix, message)
            table.insert(reportedErrors, {errorPrefix, message})
        end

        dofile("Questie.lua")

        assert.are_same(1, #reportedErrors)
        assert.are_same("QuestieProfiler did not arm during Addon Load", reportedErrors[1][2])
        assert.are_same({"cache", "loadClose", "loadImport"}, {
            startupCalls[1].name,
            startupCalls[2].name,
            startupCalls[3].name,
        })
    end)

    it("does not repeat a profiler startup rejection already reported by the engine", function()
        local reportedErrors = {}
        Profiler.StartStartup = function()
            return false, true
        end
        Questie.Print = function(_, errorPrefix, message)
            table.insert(reportedErrors, {errorPrefix, message})
        end

        dofile("Questie.lua")

        assert.are_same(0, #reportedErrors)
        assert.are_same({"cache", "loadClose", "loadImport"}, {
            startupCalls[1].name,
            startupCalls[2].name,
            startupCalls[3].name,
        })
    end)

    it("reports an import failure after closing the load-timing window", function()
        local reportedErrors = {}
        Profiler.ImportLoadTimings = function()
            table.insert(startupCalls, {name = "loadImport"})
            error("expected load import failure")
        end
        Questie.Print = function(_, errorPrefix, message, profilerError)
            table.insert(reportedErrors, {errorPrefix, message, profilerError})
        end

        dofile("Questie.lua")

        assert.are_same({"profiler", "cache", "loadClose", "loadImport"}, {
            startupCalls[1].name,
            startupCalls[2].name,
            startupCalls[3].name,
            startupCalls[4].name,
        })
        assert.are_same(1, #reportedErrors)
        assert.are_same("QuestieProfiler failed to import load timings", reportedErrors[1][2])
        assert.is_truthy(string.find(reportedErrors[1][3], "expected load import failure", 1, true))
    end)

    it("still closes load timing when the profiler import method is missing", function()
        local reportedErrors = {}
        Profiler.ImportLoadTimings = nil
        Questie.Print = function(_, errorPrefix, message, profilerError)
            table.insert(reportedErrors, {errorPrefix, message, profilerError})
        end

        dofile("Questie.lua")

        assert.are_same({"profiler", "cache", "loadClose"}, {
            startupCalls[1].name,
            startupCalls[2].name,
            startupCalls[3].name,
        })
        assert.are_same(1, #reportedErrors)
        assert.are_same("QuestieProfiler failed to import load timings", reportedErrors[1][2])
        assert.is_truthy(reportedErrors[1][3])
    end)

    it("does not import load timings when closing the final interval fails", function()
        local reportedErrors = {}
        QuestieLoader.FinishLoadTimings = function()
            table.insert(startupCalls, {name = "loadClose"})
            error("expected load close failure")
        end
        Questie.Print = function(_, errorPrefix, message, profilerError)
            table.insert(reportedErrors, {errorPrefix, message, profilerError})
        end

        dofile("Questie.lua")

        assert.are_same({"profiler", "cache", "loadClose"}, {
            startupCalls[1].name,
            startupCalls[2].name,
            startupCalls[3].name,
        })
        assert.are_same(1, #reportedErrors)
        assert.are_same("QuestieProfiler failed to close the load-timing capture", reportedErrors[1][2])
        assert.is_truthy(string.find(reportedErrors[1][3], "expected load close failure", 1, true))
    end)

    describe("Warning", function()
        local originalProfile

        before_each(function()
            dofile("Questie.lua")
            originalProfile = Questie.db.profile
            Questie.db.profile = {debugEnabled = false, debugLevel = Questie.DEBUG_CRITICAL}
            Questie.Print = spy.new(function() end)
        end)

        after_each(function()
            Questie.db.profile = originalProfile
        end)

        it("does not print warnings when debug mode is disabled", function()
            Questie.Warning("Missing objective data for quest ", 42, " ", "Wolf")

            assert.spy(Questie.Print).was.not_called()
        end)

        it("prints important warnings in debug mode even with verbose debug output disabled", function()
            Questie.db.profile.debugEnabled = true
            Questie.db.profile.debugLevel = 0

            Questie.Warning("Missing objective data for quest ", 42, " ", "Wolf")

            assert.spy(Questie.Print).was.called_with(Questie, "|cffffff00[WARNING]|r",
                "Missing objective data for quest ", 42, " ", "Wolf")
        end)
    end)

    describe("Forever tracker lifecycle", function()
        local originalForever
        local originalShowWatchFrame
        local originalHideWatchFrame
        local originalExpansion
        local originalProfile
        local expansions

        before_each(function()
            originalForever = Questie.IsForever
            originalShowWatchFrame = QuestieCompat.ShowWatchFrame
            originalHideWatchFrame = QuestieCompat.HideWatchFrame
            originalProfile = Questie.db.profile
            expansions = QuestieLoader:ImportModule("Expansions")
            originalExpansion = expansions.Current
            Questie.IsForever = true
            expansions.Current = expansions.Era
            Questie.db.profile = {trackerEnabled = true}
            QuestieCompat.HideWatchFrame = spy.new(function() end)
            QuestieCompat.ShowWatchFrame = spy.new(function() end)
            dofile("Questie.lua")
        end)

        after_each(function()
            Questie.IsForever = originalForever
            QuestieCompat.ShowWatchFrame = originalShowWatchFrame
            QuestieCompat.HideWatchFrame = originalHideWatchFrame
            Questie.db.profile = originalProfile
            expansions.Current = originalExpansion
        end)

        it("releases and reacquires the modern tracker despite using Era content", function()
            Questie:OnDisable()
            assert.spy(QuestieCompat.ShowWatchFrame).was.called(1)

            Questie:OnEnable()
            assert.spy(QuestieCompat.HideWatchFrame).was.called(1)
        end)

        it("should hide the watch frame when the legacy Blizzard timer setting is true", function()
            Questie.db.profile.showBlizzardQuestTimer = true

            Questie:OnEnable()

            assert.spy(QuestieCompat.HideWatchFrame).was.called(1)
        end)
    end)

    describe("RefreshConfig", function()
        it("redraws waypoint lines with the new profile's settings", function()
            local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
            local TrackerBaseFrame = QuestieLoader:ImportModule("TrackerBaseFrame")
            local CommsVisibility = QuestieLoader:ImportModule("CommsVisibility")
            local WaypointRenderer = QuestieLoader:ImportModule("WaypointRenderer")
            local QuestieWaypoints = QuestieLoader:ImportModule("QuestieWaypoints")
            local originals = {QuestieQuest.SmoothReset, TrackerBaseFrame.OnProfileChange, CommsVisibility.ScheduleSnapshot,
                WaypointRenderer.RedrawAll, QuestieWaypoints.Refresh}
            finally(function()
                QuestieQuest.SmoothReset, TrackerBaseFrame.OnProfileChange = originals[1], originals[2]
                CommsVisibility.ScheduleSnapshot, WaypointRenderer.RedrawAll = originals[3], originals[4]
                QuestieWaypoints.Refresh = originals[5]
            end)
            QuestieQuest.SmoothReset = function() end
            TrackerBaseFrame.OnProfileChange = function() end
            CommsVisibility.ScheduleSnapshot = function() end
            WaypointRenderer.RedrawAll = spy.new(function() end)
            QuestieWaypoints.Refresh = spy.new(function() end)
            dofile("Questie.lua")
            Questie.SetIcons = function() end

            Questie:RefreshConfig("OnProfileChanged")

            assert.spy(WaypointRenderer.RedrawAll).was.called(1)
            assert.spy(QuestieWaypoints.Refresh).was.called(1)
        end)
    end)

    describe("Colorize", function()
        before_each(function()
            dofile("Questie.lua")
        end)
        it("should preserve named color output", function()
            local expectedColors = {
                red = "|cFFff0000Text|r",
                gray = "|cFFa6a6a6Text|r",
                purple = "|cFFB900FFText|r",
                blue = "|cFF0000FFText|r",
                lightBlue = "|cFF00BBFFText|r",
                reputationBlue = "|cFF8080ffText|r",
                repeatableBlue = "|cFF21CCE7Text|r",
                yellow = "|cFFffff00Text|r",
                orange = "|cFFFF6F22Text|r",
                green = "|cFF00ff00Text|r",
                white = "|cFFffffffText|r",
                gold = "|cFFffd100Text|r",
                lime = "|cFF6ce314Text|r",
                pvpRed = "|cFFE35639Text|r",
            }

            for color, expected in pairs(expectedColors) do
                assert.are_same(expected, Questie:Colorize("Text", color))
            end
        end)

        it("should default to yellow", function()
            assert.are_same("|cFFffff00Text|r", Questie:Colorize("Text"))
        end)

        it("should preserve raw RGB hex color output", function()
            assert.are_same("|cFFD9D9D9Text|r", Questie:Colorize("Text", "D9D9D9"))
        end)

        it("should preserve raw color text without normalizing ARGB input", function()
            assert.are_same("|cFFFF7F00FEText|r", Questie:Colorize("Text", "FF7F00FE"))
        end)

        it("should ignore extra arguments", function()
            assert.are_same("|cFFff0000Text|r", Questie:Colorize("Text", "red", true))
        end)
    end)

    describe("ColorizeRGB", function()
        local expectedNamedColors = {
            red = {1, 0, 0},
            gray = {166 / 255, 166 / 255, 166 / 255},
            purple = {185 / 255, 0, 1},
            blue = {0, 0, 1},
            lightBlue = {0, 187 / 255, 1},
            reputationBlue = {128 / 255, 128 / 255, 1},
            repeatableBlue = {33 / 255, 204 / 255, 231 / 255},
            yellow = {1, 1, 0},
            orange = {1, 111 / 255, 34 / 255},
            green = {0, 1, 0},
            white = {1, 1, 1},
            gold = {1, 209 / 255, 0},
            lime = {108 / 255, 227 / 255, 20 / 255},
            pvpRed = {227 / 255, 86 / 255, 57 / 255},
        }

        before_each(function()
            dofile("Questie.lua")
        end)

        local function _AssertRGB(expected, r, g, b)
            assert.are_same(expected[1], r)
            assert.are_same(expected[2], g)
            assert.are_same(expected[3], b)
        end

        it("should return normalized RGB values for all named colors", function()
            for color, expected in pairs(expectedNamedColors) do
                _AssertRGB(expected, Questie:ColorizeRGB(color))
            end
        end)

        it("should default to yellow", function()
            _AssertRGB({1, 1, 0}, Questie:ColorizeRGB())
        end)

        it("should return three values for valid colors", function()
            local count = select("#", Questie:ColorizeRGB("red"))

            assert.are_same(3, count)
        end)

        it("should return normalized RGB values for raw RGB hex colors", function()
            _AssertRGB({127 / 255, 0, 254 / 255}, Questie:ColorizeRGB("7F00FE"))
        end)

        it("should return normalized RGB values for raw ARGB hex colors", function()
            _AssertRGB({127 / 255, 0, 254 / 255}, Questie:ColorizeRGB("FF7F00FE"))
        end)

        it("should ignore alpha in raw ARGB hex colors", function()
            _AssertRGB({127 / 255, 0, 254 / 255}, Questie:ColorizeRGB("007F00FE"))
        end)

        it("should return normalized RGB values for WoW color strings", function()
            _AssertRGB({127 / 255, 0, 254 / 255}, Questie:ColorizeRGB("|cFF7F00FEText|r"))
        end)

        it("should return normalized RGB values for uppercase WoW color strings", function()
            _AssertRGB({127 / 255, 0, 254 / 255}, Questie:ColorizeRGB("|CFF7F00FEText|r"))
        end)

        it("should ignore alpha in WoW color strings", function()
            _AssertRGB({127 / 255, 0, 254 / 255}, Questie:ColorizeRGB("|c007F00FEText|r"))
        end)

        it("should return nil RGB output for malformed string colors", function()
            assert.is_nil(Questie:ColorizeRGB("XYZXYZ"))
            assert.is_nil(Questie:ColorizeRGB("12345"))
            assert.is_nil(Questie:ColorizeRGB("#7F00FE"))
            assert.is_nil(Questie:ColorizeRGB("|cFF7F00"))
        end)

        it("should return nil RGB output for non-string invalid colors", function()
            assert.is_nil(Questie:ColorizeRGB({}))
            assert.is_nil(Questie:ColorizeRGB(123456))
            assert.is_nil(Questie:ColorizeRGB(false))
        end)

        it("should return three nil values for malformed string colors", function()
            local count = select("#", Questie:ColorizeRGB("XYZXYZ"))
            local r, g, b = Questie:ColorizeRGB("XYZXYZ")

            assert.are_same(3, count)
            assert.is_nil(r)
            assert.is_nil(g)
            assert.is_nil(b)
        end)

        it("should return three nil values for non-string invalid colors", function()
            local count = select("#", Questie:ColorizeRGB({}))
            local r, g, b = Questie:ColorizeRGB({})

            assert.are_same(3, count)
            assert.is_nil(r)
            assert.is_nil(g)
            assert.is_nil(b)
        end)

        it("should expand RGB values when used as final function arguments", function()
            local captured = {}
            local function _Capture(prefix, ...)
                captured.prefix = prefix
                captured.count = select("#", ...)
                captured.r, captured.g, captured.b = ...
            end

            _Capture("  ", Questie:ColorizeRGB("reputationBlue"))

            assert.are_same("  ", captured.prefix)
            assert.are_same(3, captured.count)
            assert.are_same(128 / 255, captured.r)
            assert.are_same(128 / 255, captured.g)
            assert.are_same(1, captured.b)
        end)

        it("should preserve RGB values through TooltipLayout description rows", function()
            dofile("Modules/Tooltips/TooltipLayout.lua")
            local TooltipLayout = QuestieLoader:ImportModule("TooltipLayout")
            local rows = TooltipLayout:CreateRows()

            rows:AddDescription("rep", "  ", Questie:ColorizeRGB("reputationBlue"))

            assert.are_same("description", rows[1].kind)
            assert.are_same("rep", rows[1].text)
            assert.are_same("  ", rows[1].prefix)
            assert.are_same(3, rows[1].args.n)
            assert.are_same(128 / 255, rows[1].args[1])
            assert.are_same(128 / 255, rows[1].args[2])
            assert.are_same(1, rows[1].args[3])
        end)

        it("should not expand all RGB values from a non-final argument position", function()
            local count = select("#", Questie:ColorizeRGB("reputationBlue"), "tail")

            assert.are_same(2, count)
        end)
    end)
end)
