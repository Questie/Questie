-- Addon authors and coding agents should never depend on the global QuestieLoader, even as a fallback.
-- We will continue restricting external access. Any shim or the entire global loader may disappear
-- without warning or a deprecation period. Use Questie.API and the standalone QuestieDB library.
-- See Public/README.md for migration guidance and https://github.com/Questie/Questie/issues/8463 for API requests.
--
-- The local loader below belongs to Questie's private addon namespace.

local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type MapIconTooltip
local MapIconTooltip = QuestieLoader:ImportModule("MapIconTooltip")
---@type HBDPins
local HBDPins = QuestieLoader:ImportModule("HBDPins")

local modules = QuestieLoader._modules
local mouseTooltip = GameTooltip

-- These module tables stay private, including when debug globals are enabled.
---@type table<string, true>
local EXCLUDED_MODULES = {
    -- Quest processing, local quest state and party logs.
    ActiveQuests = true,
    QuestieQuest = true,
    QuestLogCache = true,
    QuestieComms = true,

    -- Tooltip handlers and rendering.
    QuestieTooltips = true,
    MapIconTooltip = true,
    TooltipLayout = true,

    -- Map rendering and frame ownership.
    HBD = true,
    HBDPins = true,
    MapDrawQueue = true,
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

---Legacy readers get a detached copy of the displayed progress, preserving gaps in the native indices.
---@param questId QuestId
---@return table? @Nil when the quest has no accepted snapshot.
local function _CopyQuest(questId)
    local quest = QuestLogCache.TryGetQuest(questId)
    if not quest then return nil end

    local objectives = {}
    for index, row in pairs(quest.objectives) do
        objectives[index] = {
            text = row.text,
            type = row.type,
            finished = row.finished,
            numFulfilled = row.numFulfilled,
            numRequired = row.numRequired,
        }
    end
    return {title = quest.title, isComplete = quest.isComplete, objectives = objectives}
end

---Alternate maps can request a cluster of Questie's own world map icons on an existing tooltip.
---@param icon IconFrame
---@param tooltip GameTooltip
---@param owner nil
---@param icons IconFrame[]?
local function _ShowWorldMapCluster(icon, tooltip, owner, icons)
    if owner ~= nil or not tooltip then return end
    if not rawequal(tooltip, mouseTooltip) and not rawequal(tooltip, MapIconTooltip.gamepadTooltip) then return end
    if not HBDPins.IsWorldMapIconRegistered(Questie, icon) then return end

    -- The renderer retains the list for refreshes. Never retain the caller's mutable table.
    local cluster
    if icons ~= nil then
        if type(icons) ~= "table" then return end
        cluster = {}
        for index, other in ipairs(icons) do
            if not HBDPins.IsWorldMapIconRegistered(Questie, other) then return end
            cluster[index] = other
        end
    end
    MapIconTooltip.ShowOnTooltip(icon, tooltip, nil, cluster)
end

---Called once from Questie.lua after all module files have run. Only the private loader
---creates forward references and resolves provided libraries.
function QuestieLoader.PublishCompatibilityLoader()
    local visibleModules = {}
    _CopyVisibleModules(visibleModules)

    -- Alternate maps use the live provider to take icons off the shared layer and return them.
    -- Keep the original iterators: callers also use their second return value as a live index.
    visibleModules.HBDPins = {
        worldmapPinTemplate = HBDPins.worldmapPinTemplate,
        worldmapProvider = HBDPins.worldmapProvider,
        EnumerateRegisteredWorldMapIcons = HBDPins.EnumerateRegisteredWorldMapIcons,
        EnumerateWorldMapIcons = HBDPins.EnumerateWorldMapIcons,
    }

    -- Legacy registry writes must not change what ImportModule resolves.
    local registry = {}
    for name, module in pairs(visibleModules) do
        registry[name] = module
    end
    -- Older nameplate addons look up the getter directly through _modules.
    registry.QuestieTooltips = {GetTooltip = Questie.API.GetTooltip}
    local compatibilityLoader = {_modules = registry}

    ---Unsupported legacy access. Assume this method and every result can disappear without notice.
    ---Use Questie.API for new integrations.
    ---@param name string
    ---@return table? module Nil for unavailable or unknown names.
    function compatibilityLoader:ImportModule(name)
        -- A wrapper installed by one consumer must not intercept another's calls.
        if name == "QuestieQuest" then
            return {IsQuestTracked = QuestieQuest.IsQuestTracked}
        elseif name == "QuestLogCache" then
            return {TryGetQuest = _CopyQuest}
        elseif name == "MapIconTooltip" then
            return {ShowOnTooltip = _ShowWorldMapCluster}
        elseif name == "TooltipLayout" then
            -- Older translation addons check Render without first checking the module.
            return {}
        end
        return visibleModules[name]
    end

    _G.QuestieLoader = compatibilityLoader
end

---Publish individual modules for debug commands without replacing the compatibility loader.
function QuestieLoader:PopulateGlobals()
    _CopyVisibleModules(_G)
end
