dofile("setupTests.lua")

describe("QuestieLoader", function()
    local originalProfilerEnabled
    local originalGetTimePreciseSec
    local originalDebugStack
    local originalCollectGarbage
    local clockSeconds
    local currentSourceFile

    ---Loads QuestieLoader with the current mocks in place. It reads QuestieProfilerEnabled at load time,
    ---so the flag has to be set before this runs.
    local function LoadQuestieLoader()
        dofile("Modules/Libs/QuestieLoader.lua")
    end

    ---@param milliseconds number
    local function AdvanceClock(milliseconds)
        clockSeconds = clockSeconds + (milliseconds / 1000)
    end

    before_each(function()
        originalProfilerEnabled = _G.QuestieProfilerEnabled
        originalGetTimePreciseSec = _G.GetTimePreciseSec
        originalDebugStack = _G.debugstack
        originalCollectGarbage = _G.collectgarbage

        clockSeconds = 0
        currentSourceFile = "Modules/Unknown.lua"
        _G.GetTimePreciseSec = function()
            return clockSeconds
        end
        -- WoW renders the path bracketed, which is what the loader parses.
        _G.debugstack = function()
            return "[Interface/AddOns/Questie/" .. currentSourceFile .. "]:3: in main chunk\n"
        end
    end)

    after_each(function()
        _G.QuestieProfilerEnabled = originalProfilerEnabled
        _G.GetTimePreciseSec = originalGetTimePreciseSec
        _G.debugstack = originalDebugStack
        _G.collectgarbage = originalCollectGarbage
        -- Leave a clean, uninstrumented loader behind for any test file that runs after this one.
        LoadQuestieLoader()
    end)

    describe("module registration", function()
        before_each(function()
            _G.QuestieProfilerEnabled = nil
            LoadQuestieLoader()
        end)

        it("returns the same table for repeated CreateModule calls", function()
            assert.are_equal(QuestieLoader:CreateModule("Repeated"), QuestieLoader:CreateModule("Repeated"))
        end)

        it("returns the same table from ImportModule as from CreateModule", function()
            assert.are_equal(QuestieLoader:CreateModule("Shared"), QuestieLoader:ImportModule("Shared"))
        end)

        it("gives every module a private table", function()
            assert.are_same("table", type(QuestieLoader:CreateModule("WithPrivate").private))
        end)
    end)

    describe("compatibility loader", function()
        local loader

        before_each(function()
            -- Bypass setupTests' alias to observe the globals another addon actually sees.
            _G.QuestieLoader = nil
            _G.QuestieProfilerEnabled = true
            local addon = {}
            assert(loadfile("Modules/Libs/QuestieLoader.lua"))("Questie", addon)
            assert(loadfile("Public/Legacy.lua"))("Questie", addon)
            loader = addon.QuestieLoader
        end)

        it("keeps the loader private throughout module registration, including when profiling", function()
            local forward = loader:ImportModule("HBDPins")
            assert.are_equal(forward, loader:CreateModule("HBDPins"))
            assert.is_nil(_G.QuestieLoader)
        end)

        it("keeps the tooltip registry and handlers private behind the legacy getter", function()
            local tooltips = loader:CreateModule("QuestieTooltips")
            local render = function() return {"Wolves"} end
            tooltips.GetTooltip = render
            tooltips.lookupByKey = {}
            local api = Questie.API
            local original = api.GetTooltip
            local getter = function() return render() end
            api.GetTooltip = getter
            loader.PublishCompatibilityLoader()

            local legacy = _G.QuestieLoader._modules.QuestieTooltips
            assert.are_same({GetTooltip = getter}, legacy)
            assert.is_nil(_G.QuestieLoader:ImportModule("QuestieTooltips"))
            legacy.GetTooltip = function() end
            assert.are_equal(render, tooltips.GetTooltip)
            assert.are_equal(getter, api.GetTooltip)
            api.GetTooltip = original
        end)

        it("shares the original modules but never consults the registry or observer after publication", function()
            local module = loader:CreateModule("Available")
            loader:ProvideModule("LibQuestieDB", {})
            loader.PublishCompatibilityLoader()
            loader:CreateModule("Late")
            local observer = spy.new(function() end)
            loader:SetModuleCallObserver(observer)

            local public = _G.QuestieLoader
            assert.are_equal(module, public:ImportModule("Available"))
            assert.are_equal(module, public._modules.Available)
            assert.is_nil(public._modules.Late)
            assert.is_nil(public._modules.LibQuestieDB)
            public._modules.Available = {}
            assert.are_equal(module, public:ImportModule("Available"))
            assert.are_equal(module, loader._modules.Available)
            assert.is_nil(public:ImportModule("Late"))
            assert.is_nil(public:ImportModule("LibQuestieDB"))
            assert.is_nil(public:ImportModule("Unknown"))
            assert.is_nil(loader._modules.Unknown)
            assert.spy(observer).was.not_called()
        end)

        for _, name in ipairs({
            "HBD", "MapDrawQueue", "QuestieFrame", "QuestieFramePool", "QuestieMap",
            "ActiveQuests", "QuestieComms",
            "Profiler", "ProfilerPreHook", "ProfilerReport", "ProfilerUI",
        }) do
            it("keeps " .. name .. " private through compatibility imports and debug globals", function()
                local module = loader:CreateModule(name)
                loader.PublishCompatibilityLoader()
                local public = _G.QuestieLoader
                assert.is_nil(public:ImportModule(name))
                assert.is_nil(public._modules[name])

                local original = _G[name]
                loader:PopulateGlobals()
                local published = _G[name]
                _G[name] = original

                assert.are_equal(original, published)
                assert.is_nil(public:ImportModule(name))
                assert.is_nil(public.ImportModule({_modules = {[name] = module}}, name))
                assert.are_equal(module, loader:ImportModule(name))
            end)
        end

        it("keeps modules with legacy views out of debug globals", function()
            local names = {"QuestieTooltips", "HBDPins", "QuestieQuest", "QuestLogCache", "MapIconTooltip", "TooltipLayout"}
            local original, published = {}, {}
            for _, name in ipairs(names) do
                loader:CreateModule(name)
                original[name] = _G[name]
            end
            loader.PublishCompatibilityLoader()
            loader:PopulateGlobals()
            for _, name in ipairs(names) do
                published[name] = _G[name]
                _G[name] = original[name]
            end
            assert.are_same(original, published)
        end)

        it("publishes unrestricted debug globals without replacing the compatibility loader", function()
            local visible = loader:CreateModule("DebugGlobalsProbe")
            loader.PublishCompatibilityLoader()
            local public = _G.QuestieLoader
            local originalProbe = _G.DebugGlobalsProbe

            loader:PopulateGlobals()
            local publishedProbe = _G.DebugGlobalsProbe
            _G.DebugGlobalsProbe = originalProbe

            assert.are_equal(visible, publishedProbe)
            assert.are_equal(public, _G.QuestieLoader)
            assert.are_equal(visible, public:ImportModule("DebugGlobalsProbe"))
        end)
    end)

    describe("provided modules", function()
        before_each(function()
            _G.QuestieProfilerEnabled = nil
            LoadQuestieLoader()
        end)

        after_each(function()
            _G.ProvidedLibrary = nil
        end)

        it("hands out the provided table itself from ImportModule", function()
            local library = {Quest = {}}

            QuestieLoader:ProvideModule("ProvidedLibrary", library)

            assert.are_equal(library, QuestieLoader:ImportModule("ProvidedLibrary"))
            assert.is_nil(library.private)
        end)

        it("never publishes a provided table as a global, which the other addon may own", function()
            local othersGlobal = {}
            _G.ProvidedLibrary = othersGlobal
            QuestieLoader:ProvideModule("ProvidedLibrary", {})

            dofile("Public/Legacy.lua")
            QuestieLoader:PopulateGlobals()

            assert.are_equal(othersGlobal, _G.ProvidedLibrary)
        end)

        it("refuses a name a file already imported, which holds an empty module instead", function()
            QuestieLoader:ImportModule("ImportedEarly")

            assert.has_error(function() QuestieLoader:ProvideModule("ImportedEarly", {}) end,
                "QuestieLoader: ImportedEarly was imported before it was provided")
        end)

        it("refuses anything but a table", function()
            assert.has_error(function() QuestieLoader:ProvideModule("Missing", nil) end,
                "QuestieLoader: Missing must be provided as a table, got nil")
        end)

        it("hands out a replacement to later imports", function()
            local first, second = {}, {}
            QuestieLoader:ProvideModule("Replaced", first)
            QuestieLoader:ImportModule("Replaced")

            QuestieLoader:ProvideModule("Replaced", second)

            assert.are_equal(second, QuestieLoader:ImportModule("Replaced"))
        end)
    end)

    describe("module call observer", function()
        before_each(function()
            _G.QuestieProfilerEnabled = nil
            LoadQuestieLoader()
        end)

        after_each(function()
            QuestieLoader:SetModuleCallObserver(nil)
        end)

        it("is not called until something registers one", function()
            -- The default path must cost one comparison and nothing else.
            local calls = 0
            QuestieLoader:CreateModule("ObserverUnset")

            QuestieLoader:SetModuleCallObserver(function() calls = calls + 1 end)
            QuestieLoader:CreateModule("ObserverSet")

            assert.are_same(1, calls)
        end)

        it("tells the observer which module was named", function()
            -- This is what lets an observer look at one module instead of re-reading all of them.
            local seen = {}
            QuestieLoader:SetModuleCallObserver(function(moduleName)
                seen[#seen + 1] = moduleName
            end)

            QuestieLoader:CreateModule("ObserverNamedCreate")
            QuestieLoader:ImportModule("ObserverNamedImport")

            assert.are_same({"ObserverNamedCreate", "ObserverNamedImport"}, seen)
        end)

        it("fires on both CreateModule and ImportModule", function()
            local calls = 0
            QuestieLoader:SetModuleCallObserver(function() calls = calls + 1 end)

            QuestieLoader:CreateModule("ObserverCreate")
            QuestieLoader:ImportModule("ObserverImport")

            assert.are_same(2, calls)
        end)

        it("fires before the caller can reach the module it is registering", function()
            -- This ordering is the whole point: an observer installs into a module that is already loaded,
            -- and the file making this call has not yet run the line that would capture one of its functions.
            local seen
            QuestieLoader:SetModuleCallObserver(function()
                seen = QuestieLoader._modules.ObserverEarlier ~= nil
            end)
            QuestieLoader:CreateModule("ObserverEarlier")

            assert.is_false(seen)
        end)

        it("stops calling once the observer clears itself", function()
            local calls = 0
            local function observer()
                calls = calls + 1
                QuestieLoader:SetModuleCallObserver(nil)
            end
            QuestieLoader:SetModuleCallObserver(observer)

            QuestieLoader:CreateModule("ObserverOnce")
            QuestieLoader:CreateModule("ObserverAgain")
            QuestieLoader:ImportModule("ObserverThird")

            assert.are_same(1, calls)
        end)

        it("still registers modules normally while an observer is attached", function()
            QuestieLoader:SetModuleCallObserver(function() end)

            local module = QuestieLoader:CreateModule("ObserverRegistered")

            assert.are_equal(module, QuestieLoader:ImportModule("ObserverRegistered"))
            assert.are_same("table", type(module.private))
        end)
    end)

    describe("load timing when the profiler is disabled", function()
        before_each(function()
            _G.QuestieProfilerEnabled = nil
            LoadQuestieLoader()
        end)

        it("records nothing", function()
            QuestieLoader:CreateModule("First")
            AdvanceClock(50)
            QuestieLoader:CreateModule("Second")

            assert.is_nil(QuestieLoader.loadTimings)
        end)

        it("does not read the clock", function()
            local clockReads = 0
            _G.GetTimePreciseSec = function()
                clockReads = clockReads + 1
                return clockSeconds
            end

            QuestieLoader:CreateModule("First")
            QuestieLoader:ImportModule("Second")
            QuestieLoader:StampLoadBoundary()

            assert.are_same(0, clockReads)
        end)
    end)

    describe("load timing on a client with no usable clock", function()
        before_each(function()
            -- Profiling asked for, but GetTimePreciseSec absent. This file runs before anything that could
            -- report an error, so the only safe response is to record nothing rather than abort the addon.
            _G.QuestieProfilerEnabled = true
            _G.GetTimePreciseSec = nil
        end)

        it("loads without aborting", function()
            assert.has_no.errors(LoadQuestieLoader)
        end)

        it("records no timings rather than half of them", function()
            LoadQuestieLoader()

            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:CreateModule("Beta")

            assert.is_nil(QuestieLoader.loadTimings)
            assert.is_nil(QuestieLoader.loadMemory)
        end)

        it("still registers modules normally", function()
            LoadQuestieLoader()

            local module = QuestieLoader:CreateModule("StillWorks")
            assert.are_equal(module, QuestieLoader:ImportModule("StillWorks"))
            assert.are_same("table", type(module.private))
        end)

        it("does not fall back to debugprofilestop", function()
            local fallbackReads = 0
            _G.debugprofilestop = function()
                fallbackReads = fallbackReads + 1
                return 0
            end
            LoadQuestieLoader()

            QuestieLoader:CreateModule("Alpha")
            QuestieLoader:FinishLoadTimings()

            -- A resettable clock can run backwards, which would publish a negative interval.
            assert.are_same(0, fallbackReads)
        end)
    end)

    describe("load timing when the profiler is enabled", function()
        before_each(function()
            _G.QuestieProfilerEnabled = true
            LoadQuestieLoader()
        end)

        it("charges elapsed time to the file that opened the interval", function()
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            AdvanceClock(50)

            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:CreateModule("Beta")

            assert.are_same(50, QuestieLoader.loadTimings["Modules/Alpha.lua"])
        end)

        it("attributes time before the first stamp to the loader file that started timing", function()
            AdvanceClock(12)
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")

            assert.are_same(12, QuestieLoader.loadTimings["Modules/Libs/QuestieLoader.lua"])
        end)

        it("names the embedded-library interval from the boundary stamp in embeds.xml", function()
            -- The real startup sequence: the loader's own remainder, then the embeds boundary, then the
            -- libraries, closed by the first Lua file's module call.
            AdvanceClock(2)
            currentSourceFile = "Modules/Libs/EmbedsLoadBoundary.lua"
            dofile(currentSourceFile)
            AdvanceClock(400)

            currentSourceFile = "Questie.lua"
            QuestieLoader:CreateModule("Questie")

            assert.are_same(2, QuestieLoader.loadTimings["Modules/Libs/QuestieLoader.lua"])
            assert.are_same(400, QuestieLoader.loadTimings["embeds.xml"])
            assert.is_nil(QuestieLoader.loadTimings["Modules/Libs/EmbedsLoadBoundary.lua"])
        end)

        it("opens an interval named after an XML group at a boundary stamp", function()
            currentSourceFile = "Localization/lookups/lookupZones.lua"
            QuestieLoader:ImportModule("l10n")
            AdvanceClock(3)

            currentSourceFile = "Localization/Translations/TranslationsLoadBoundary.lua"
            dofile(currentSourceFile)
            AdvanceClock(200)

            currentSourceFile = "Modules/Libs/DistanceUtils.lua"
            QuestieLoader:CreateModule("DistanceUtils")

            -- Without the boundary, the group's whole parse cost lands on lookupZones.lua.
            assert.are_same(3, QuestieLoader.loadTimings["Localization/lookups/lookupZones.lua"])
            assert.are_same(200, QuestieLoader.loadTimings["Localization/Translations/Translations.xml"])
        end)

        it("charges the button template to its XML path instead of the boundary file", function()
            currentSourceFile = "Modules/WorldMapButton/QuestieWorldMapButtonTemplateLoadBoundary.lua"
            dofile(currentSourceFile)
            AdvanceClock(30)

            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:CreateModule("Beta")

            assert.are_same(30, QuestieLoader.loadTimings["Modules/WorldMapButton/QuestieWorldMapButtonTemplate.xml"])
            assert.is_nil(QuestieLoader.loadTimings["Modules/WorldMapButton/QuestieWorldMapButtonTemplateLoadBoundary.lua"])
        end)

        it("ignores a boundary stamp that does not come from a main chunk", function()
            currentSourceFile = "Localization/lookups/lookupZones.lua"
            QuestieLoader:ImportModule("l10n")
            AdvanceClock(3)

            _G.debugstack = function()
                return "[Interface/AddOns/Questie/Modules/Foo.lua]:10: in function DoWork\n"
            end
            QuestieLoader:StampLoadBoundary()
            AdvanceClock(4)

            _G.debugstack = function()
                return "[Interface/AddOns/Questie/Modules/Beta.lua]:3: in main chunk\n"
            end
            QuestieLoader:CreateModule("Beta")

            -- The runtime stamp neither closed the interval nor opened one of its own.
            assert.are_same(7, QuestieLoader.loadTimings["Localization/lookups/lookupZones.lua"])
        end)

        it("accumulates repeated intervals for the same file", function()
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            AdvanceClock(10)
            QuestieLoader:ImportModule("Something")
            AdvanceClock(5)
            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:CreateModule("Beta")

            assert.are_same(15, QuestieLoader.loadTimings["Modules/Alpha.lua"])
        end)

        it("times ImportModule as well as CreateModule", function()
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:ImportModule("Alpha")
            AdvanceClock(7)
            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:ImportModule("Beta")

            assert.are_same(7, QuestieLoader.loadTimings["Modules/Alpha.lua"])
        end)

        it("falls back to a named bucket when a main chunk yields no usable path", function()
            _G.debugstack = function()
                return "[string \"a loaded chunk\"]:1: in main chunk\n"
            end
            QuestieLoader:CreateModule("Alpha")
            AdvanceClock(3)
            QuestieLoader:CreateModule("Beta")

            assert.are_same(3, QuestieLoader.loadTimings["(unknown source)"])
        end)

        it("closes the final file's interval on FinishLoadTimings", function()
            currentSourceFile = "Questie.lua"
            QuestieLoader:CreateModule("Last")
            AdvanceClock(25)

            QuestieLoader:FinishLoadTimings()

            assert.are_same(25, QuestieLoader.loadTimings["Questie.lua"])
        end)

        it("stops timing after FinishLoadTimings", function()
            currentSourceFile = "Questie.lua"
            QuestieLoader:CreateModule("Last")
            QuestieLoader:FinishLoadTimings()
            local closedTotal = QuestieLoader.loadTimings["Questie.lua"]

            AdvanceClock(100)
            QuestieLoader:ImportModule("AfterLoad")

            assert.are_same(closedTotal, QuestieLoader.loadTimings["Questie.lua"])
        end)

        it("records allocation alongside elapsed time", function()
            local allocatedKilobytes = 0
            _G.collectgarbage = function(option)
                if option == "count" then return allocatedKilobytes end
                return 0
            end
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            allocatedKilobytes = 2048

            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:CreateModule("Beta")

            assert.are_same(2048, QuestieLoader.loadMemory["Modules/Alpha.lua"])
        end)

        it("reports a negative allocation when the collector freed memory", function()
            local allocatedKilobytes = 5000
            _G.collectgarbage = function(option)
                if option == "count" then return allocatedKilobytes end
                return 0
            end
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            allocatedKilobytes = 1000

            currentSourceFile = "Modules/Beta.lua"
            QuestieLoader:CreateModule("Beta")

            assert.are_same(-4000, QuestieLoader.loadMemory["Modules/Alpha.lua"])
        end)

        it("ignores a call made from inside a function", function()
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            AdvanceClock(40)

            -- An init routine or lazy import resolving a module at runtime, rather than a file registering
            -- itself. Stamping here would close Alpha's interval and charge what follows to the caller.
            _G.debugstack = function()
                return "[Interface/AddOns/Questie/Modules/Beta.lua]:120: in function 'Initialize'\n"
            end
            QuestieLoader:ImportModule("Beta")

            assert.is_nil(QuestieLoader.loadTimings["Modules/Beta.lua"])
        end)

        it("leaves the loading file's interval open across a runtime import", function()
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            AdvanceClock(40)
            _G.debugstack = function()
                return "[Interface/AddOns/Questie/Modules/Beta.lua]:120: in function 'Initialize'\n"
            end
            QuestieLoader:ImportModule("Beta")
            AdvanceClock(10)

            QuestieLoader:FinishLoadTimings()

            -- All 50ms belongs to the file that was loading, not split with the runtime caller.
            assert.are_same(50, QuestieLoader.loadTimings["Modules/Alpha.lua"])
        end)

        it("ignores a tail call, whose frame the interpreter has already discarded", function()
            currentSourceFile = "Modules/Alpha.lua"
            QuestieLoader:CreateModule("Alpha")
            AdvanceClock(30)
            _G.debugstack = function()
                return "[tail call]: ?\n"
            end
            QuestieLoader:ImportModule("Beta")
            QuestieLoader:FinishLoadTimings()

            assert.are_same(30, QuestieLoader.loadTimings["Modules/Alpha.lua"])
        end)

        it("still registers modules normally while timing", function()
            local module = QuestieLoader:CreateModule("Timed")

            assert.are_equal(module, QuestieLoader:ImportModule("Timed"))
            assert.are_same("table", type(module.private))
        end)
    end)
end)
