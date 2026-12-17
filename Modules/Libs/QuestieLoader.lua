-- Blizzard_MoneyFrame passes MoneyTypeInfo between files this way on Era, TBC, Wrath, Cata, Mists and Forever.
-- Keep the namespace local. Storing { ... } on a module would give its consumers this loader too.
local _, addon = ...

---@class QuestieLoader
local QuestieLoader = {}
addon.QuestieLoader = QuestieLoader

---@class QuestieModule
---@field public private table -- TODO: We need to re-think the "private" module part

---@type table<string, QuestieModule>
local modules = {}

QuestieLoader._modules = modules -- store reference so modules can be iterated for profiling

-- Tables another addon owns, which ImportModule hands out by name (see ProvideModule). They stay out of
-- `modules`: PopulateGlobals and the profiler walk that and rewrite what they find, and these tables are
-- shared with every other addon using them.
---@type table<string, table>
local providedModules = {}

-------------------------
-- Load timing
-------------------------
-- Addon file load is a large part of startup that the profiler cannot otherwise see: wrapping measures calls,
-- and a file's cost is mostly table construction at file scope. Every Questie file opens with a Create/Import
-- call though, so the gap between two consecutive calls is the body of the file that made the earlier one.
-- That makes this the one place in the addon where per-file load cost is observable.
--
-- Off unless the profiler is enabled. A player who never profiles pays this false boolean plus the nil
-- observer test below on each Create/Import call; neither path allocates. QuestieProfilerEnabled is a plain
-- saved variable and every TOC sets LoadSavedVariablesFirst,
-- so it is already populated when this file runs - which it does first, ahead of every other Questie file.
--
-- Also off if the client has no GetTimePreciseSec, which is checked here rather than assumed. This file runs
-- before anything that could report an error - Questie:Error does not exist yet - so the only safe response is
-- to record nothing. Timing an addon that will not load is worthless anyway, and calling a missing global here
-- would abort the whole addon over an opt-in diagnostic. The profiler engine makes the same check later and
-- can say so out loud.
--
-- Read these numbers as intervals, not as pure parse cost. Anything the client does between two calls lands
-- on the file that opened the interval, garbage collection included, so a small file can report a large
-- figure because a collection happened to run while it loaded. Compare repeated startups before acting on a
-- single row. A file that makes no loader call at all is charged to its predecessor for the same reason.
local trackLoadTimings = QuestieProfilerEnabled == true and type(GetTimePreciseSec) == "function"

---@type table<string, number>? @Milliseconds spent loading each file, keyed by addon-relative path
local loadTimings
---@type table<string, number>? @Kilobytes allocated while loading each file, same keys
local loadMemory
local lastStampedAt
local lastMemoryKilobytes
local lastSource

if trackLoadTimings then
    loadTimings = {}
    loadMemory = {}
    QuestieLoader.loadTimings = loadTimings
    QuestieLoader.loadMemory = loadMemory
    lastStampedAt = GetTimePreciseSec()
    lastMemoryKilobytes = collectgarbage("count")
    -- The opening interval covers only the remainder of this file: embeds.xml is the next TOC entry and
    -- its boundary stamp closes the interval before the first library loads, the same way every other
    -- silent XML group announces itself.
    lastSource = "Modules/Libs/QuestieLoader.lua"
end

---Closes the interval opened by the previous call and opens a new one for the current caller.
---Level 3 is StampLoad -> Create/ImportModule -> the calling file. If that chain ever gains a frame the
---level is wrong, but the result is loud rather than subtly skewed: the main-chunk test starts rejecting
---almost everything and every file collapses into one bucket named after this file. Measured, not assumed.
---@param stackLevel integer @Frames to skip to reach the file that called into QuestieLoader
---@param sourceOverride string? @Addon-relative identity for the interval opened by this stamp
local function StampLoad(stackLevel, sourceOverride)
    local stack = debugstack(stackLevel, 1, 0)

    -- Only a file's own main chunk may open or close an interval. A call made from inside a function is
    -- runtime work - an init routine, a lazy import - and stamping there would close the loading file's
    -- interval and charge everything that ran next to the caller instead. That is not hypothetical: it is how
    -- installing the profiler's hooks came to be reported as QuestieProfiler.lua's load cost. Skipping leaves
    -- the interval open on the file that is actually loading, so runtime imports cannot distort the result.
    if not stack or not string.find(stack, "in main chunk", 1, true) then
        return
    end

    local now = GetTimePreciseSec()
    local nowKilobytes = collectgarbage("count")

    -- Charge the elapsed time to whoever opened the interval, not to the caller closing it.
    local elapsedMilliseconds = (now - lastStampedAt) * 1000
    loadTimings[lastSource] = (loadTimings[lastSource] or 0) + elapsedMilliseconds
    -- Allocation separates real work from a collection pause: a file that costs time without allocating was
    -- not building anything, and a negative figure means the collector ran and freed memory during it.
    loadMemory[lastSource] = (loadMemory[lastSource] or 0) + (nowKilobytes - lastMemoryKilobytes)

    -- WoW renders the path bracketed: "[Interface/AddOns/Questie/Modules/Foo.lua]:3: in main chunk".
    local source = sourceOverride
    if not source then
        source = string.match(stack, "%[([^%]]+%.lua)%]:%d+")
        if source then
            source = string.gsub(source, "^.*[Qq]uestie/", "")
        end
    end

    lastStampedAt = now
    lastMemoryKilobytes = nowKilobytes
    lastSource = source or "(unknown source)"
end

---Attributes everything loaded since the last module call, then stops timing.
---Called once by the profiler from the final line of Questie.lua - the last entry in the TOC - because that
---line runs before any ADDON_LOADED handler and is therefore the earliest point that can close out the last
---file without absorbing handler work that is not file loading.
function QuestieLoader:FinishLoadTimings()
    if not trackLoadTimings then
        return
    end

    trackLoadTimings = false
    local elapsedMilliseconds = (GetTimePreciseSec() - lastStampedAt) * 1000
    loadTimings[lastSource] = (loadTimings[lastSource] or 0) + elapsedMilliseconds
    loadMemory[lastSource] = (loadMemory[lastSource] or 0) + (collectgarbage("count") - lastMemoryKilobytes)
end

------------------------------
--- Module creation and import
------------------------------

-- Called at the top of every file that registers or imports a module, which is the only moment between two
-- files that any Questie code runs. QuestieProfilerPreHook uses it to install its indirections as soon as the
-- module defining them exists, rather than depending on where it sits in the TOC - a dependency that is
-- silent when it is wrong.
--
-- The module name is passed on, because an observer that has to re-examine every module on every call does
-- roughly a thousand times more work than the one it is looking for: measured over a Classic load, 986 calls
-- inspecting 571,720 slots to install 626 wrappers. Knowing which module was named lets it look at that one.
--
-- Nil unless something registers, so an ordinary load pays one comparison per loader call. The observer is
-- expected to clear itself once it has nothing left to do.
---@type fun(moduleName: string)?
local moduleCallObserver

---Registers a function to run at each module registration or import. Intended for profiling installation that
---must happen before a later file captures a function into a file-scope local; nothing else should use it.
---@param observer fun(moduleName: string)? @Receives the name being registered or imported; nil to detach
function QuestieLoader:SetModuleCallObserver(observer)
    moduleCallObserver = observer
end

---@generic T : QuestieModule
---@param name `T` @Module name
---@return T @Module reference
function QuestieLoader:CreateModule(name)
    if trackLoadTimings then
        StampLoad(3)
    end
    if moduleCallObserver then
        moduleCallObserver(name)
    end
    if (not modules[name]) then
        modules[name] = { private = {} }
        return modules[name]
    else
        return modules[name]
    end
end

---@generic T : QuestieModule
---@param name `T` @Module name
---@return T @Module reference
function QuestieLoader:ImportModule(name)
    if trackLoadTimings then
        StampLoad(3)
    end
    if moduleCallObserver then
        moduleCallObserver(name)
    end
    local provided = providedModules[name]
    if provided then
        return provided
    end
    if (not modules[name]) then
        modules[name] = { private = {} }
        return modules[name]
    else
        return modules[name]
    end
end

---Makes ImportModule hand out `library`, a table another addon owns, as the module `name`.
---
---A module imported early is an empty table its own file fills in later. A provided table can't be filled in
---that way, so it must be provided before any file imports it. Providing it again replaces it for later
---imports; files that imported it already keep the table they got.
---@param name string @Module name
---@param library table @The other addon's table, handed out as it is
function QuestieLoader:ProvideModule(name, library)
    if type(library) ~= "table" then
        error(("QuestieLoader: %s must be provided as a table, got %s"):format(name, type(library)), 2)
    end
    if modules[name] then
        error(("QuestieLoader: %s was imported before it was provided"):format(name), 2)
    end
    providedModules[name] = library
end

---Closes the preceding load interval and opens one for a file or XML group that has no module call.
---
---Call without an argument to name the interval after the calling Lua file:
---  QuestieLoader:StampLoadBoundary()
---
---An XML group loads a small Lua file first so the stamp has the addon namespace. Use the XML path
---instead of the wrapper's `debugstack` source to keep the group's name in the report:
---  QuestieLoader:StampLoadBoundary("embeds.xml")
---
---Only main-chunk calls take effect.
---@param sourceOverride string? @Identity for the interval opened after this boundary; inferred when omitted
---@return nil
function QuestieLoader:StampLoadBoundary(sourceOverride)
    if trackLoadTimings then
        StampLoad(3, sourceOverride)
    end
end

------------------------------
-- Access outside the addon
------------------------------

-- These module tables stay private, including when debug globals are enabled.
---@type table<string, true>
local EXCLUDED_MODULES = {
    -- Live acceptances, tooltip handlers and party logs.
    ActiveQuests = true,
    QuestieTooltips = true,
    QuestieComms = true,

    -- Map rendering and frame ownership.
    HBD = true,
    HBDPins = true,
    QuestieFrame = true,
    QuestieFramePool = true,
    QuestieMap = true,

    -- Hooks retain live modules and function slots. The UI passes the engine to the report builders.
    Profiler = true,
    ProfilerPreHook = true,
    ProfilerReport = true,
    ProfilerUI = true,
}

---@param destination table<string, QuestieModule>
local function _CopyVisibleModules(destination)
    for name, module in pairs(modules) do
        if not EXCLUDED_MODULES[name] then
            destination[name] = module
        end
    end
end

---Called once from Questie.lua after all module files have run. Only the private loader
---creates forward references and resolves provided libraries.
function QuestieLoader.PublishCompatibilityLoader()
    local visibleModules = {}
    _CopyVisibleModules(visibleModules)

    -- Alternate maps use the live provider to take icons off the shared layer and return them.
    -- Keep the original iterators: callers also use their second return value as a live index.
    local pins = modules.HBDPins
    if pins then
        visibleModules.HBDPins = {
            worldmapPinTemplate = pins.worldmapPinTemplate,
            worldmapProvider = pins.worldmapProvider,
            EnumerateRegisteredWorldMapIcons = pins.EnumerateRegisteredWorldMapIcons,
            EnumerateWorldMapIcons = pins.EnumerateWorldMapIcons,
        }
    end

    -- Legacy registry writes must not change what ImportModule resolves.
    local registry = {}
    for name, module in pairs(visibleModules) do
        registry[name] = module
    end
    -- Older nameplate addons look up the getter directly through _modules.
    registry.QuestieTooltips = {GetTooltip = Questie.API.GetTooltip}
    local compatibilityLoader = {_modules = registry}

    ---Unsupported compatibility for existing addons. New integrations should use Questie.API.
    ---@param name string
    ---@return table? module Nil for unavailable or unknown names.
    function compatibilityLoader:ImportModule(name)
        return visibleModules[name]
    end

    _G.QuestieLoader = compatibilityLoader
end

---Publish individual modules for debug commands without replacing the compatibility loader.
function QuestieLoader:PopulateGlobals()
    _CopyVisibleModules(_G)
end
