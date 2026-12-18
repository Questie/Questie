-- WoW shares one namespace between the addon's files, including <Script file> entries.
-- Test helpers and QuestieDB's own emulator still run without addon arguments.
local addon = {}
local addonDirectories = {Modules = true, Database = true, Localization = true, Public = true, Libs = true}

---@param path string
_G.dofile = function(path)
    local chunk = assert(loadfile(path))
    if path == "Modules/Libs/QuestieLoader.lua" then
        chunk("Questie", addon)
        -- Specs reload this file for a fresh registry. Give their mocks the same loader as the addon files.
        _G.QuestieLoader = addon.QuestieLoader
    elseif path == "Questie.lua" or addonDirectories[path:match("^([^/]+)/")] then
        return chunk("Questie", addon)
    else
        return chunk()
    end
end

dofile("Modules/Libs/QuestieLoader.lua")
_G.GetTime = function() return 0 end
dofile("Modules/TaintWatch/TaintWatch.lua")
_G.GetBuildInfo = function() return "5.5.3", "0", "", 50503 end
_G.WOW_PROJECT_CAMELOT = 18
dofile("Modules/QuestieCompat.lua")
dofile("Modules/Expansions.lua")

-- Entity schemas come from the QuestieDB seam in tests that need database metadata.

---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")

-- Only constants used by test cases and their loaded modules belong in this fixture.
-- Keep unknown names nil so missing setup cannot silently change a test's behavior.
---@type table<string, AreaId>
ZoneDB.zoneIDs = {
    -- ZoneDB and tracker tests.
    DUN_MOROGH = 1,
    DUROTAR = 14,
    BURNING_STEPPES = 46,
    SEARING_GORGE = 51,
    ZUL_DRAK = 66,
    FERALAS = 357,
    DIRE_MAUL = 2557,

    -- Retained Classic/TBC Darkmoon policy producers.
    ELWYNN_FOREST = 12,
    MULGORE = 215,
    TEROKKAR_FOREST = 3519,

    -- QuestieDB's file-scope transport routes, also loaded by QuestieLib and l10n tests.
    ICECROWN = 210,
    DEEPHOLM = 5042,
}

local EMTPY_FUNC = function() end

local bit = require("bit32")
_G.bit = bit
_G.table.getn = function(table)
    local count = 0
    for _ in pairs(table) do count = count + 1 end
    return count
end
_G.tContains = function(tab, val)
    for _, value in ipairs(tab) do
        if value == val then
            return true
        end
    end
    return false
end
_G.strsplit = function(delimiter, str)
    local results = {}
    for match in (str .. delimiter):gmatch("(.-)" .. delimiter) do
        table.insert(results, match)
    end
    return unpack(results)
end
_G.date = os.date
_G.string.trim = function(str)
    return str:gsub("^%s*(.-)%s*$", "%1")
end
_G.strlen = string.len
_G.strmatch = string.match
_G.hooksecurefunc = EMTPY_FUNC
_G.GetServerTime = function() return 0 end
_G.GetQuestResetTime = function() return 86400 end
_G.GetCurrentRegion = function() return 3 end
_G.wipe = function(t)
    for k in pairs(t) do
        t[k] = nil
    end
    return t
end
-- Like Blizzard's in SharedXMLBase/TableUtil.lua
_G.CopyTable = function(settings, shallow)
    local copy = {}
    for k, v in pairs(settings) do
        if type(v) == "table" and not shallow then
            copy[k] = _G.CopyTable(v)
        else
            copy[k] = v
        end
    end
    return copy
end

-- QuestieDB is installed per test file by test/QuestieDBMock.lua; never inherit another file's fake.
_G.LibQuestieDB = nil
_G.GetLibQuestieDB = nil

_G.Enum = {
    ItemQuality = {Poor = 0, Standard = 1},
    UIMapType = {Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6},
}

_G.MAX_NUM_QUESTS = 25
QuestieLoader:ImportModule("QuestieCompat").MAX_NUM_QUESTS = 25
_G.QUEST_MONSTERS_KILLED = ""
_G.QUEST_ITEMS_NEEDED = ""
_G.QUEST_OBJECTS_FOUND = ""
_G.UIParent = {GetEffectiveScale = function() return 1 end}

_G.C_AddOns = {
    IsAddOnLoaded = function()
        return false, true
    end
}
_G.C_Map = {GetAreaInfo = function() return nil end}

_G.C_QuestLog = {IsQuestFlaggedCompleted = {}}
setmetatable(_G.C_QuestLog.IsQuestFlaggedCompleted, {
    mockedReturnValue = false,
    __call = function(_, ...) return _.mockedReturnValue end
}
)
_G.DurabilityFrame = {
    GetPoint = function() return nil end
}
_G.QuestLogListScrollFrame = {
    ScrollBar = {}
}
_G.C_Item = {
    GetItemCount = function() return 0 end,
    GetItemSpell = function() return nil end,
    IsItemDataCachedByID = function() return true end,
}
_G.ItemRefTooltip = {}
_G.GetNumQuestWatches = function() return 0 end
_G.GetQuestLogTitle = function() return "Test Quest" end
_G.GetQuestLogIndexByID = function() return 1 end
_G.ExpandFactionHeader = EMTPY_FUNC
_G.InCombatLockdown = function() return false end
_G.UnitAffectingCombat = function() return false end
_G.IsAltKeyDown = function() return false end
_G.IsControlKeyDown = function() return false end
_G.IsEquippableItem = function() return false end
_G.IsInGroup = function() return false end
_G.IsShiftKeyDown = function() return false end
_G.UnitClass = function() return "Druid", "DRUID", 11 end
_G.UnitClassBase = function() return "DRUID", 11 end
_G.UnitFactionGroup = function() return "Horde", "Horde" end
_G.UnitInParty = function() return false end
_G.UnitInRaid = function() return false end
_G.UnitFactionGroup = function() return "Horde" end
_G.UnitName = function() return "Testi" end
_G.UnitNameUnmodified = function() return "Testi" end
_G.GetRealmName = function() return "Ook Ook" end
_G.GetUnitName = function(unit, fullName)
    if unit == "player" and fullName then
        return "Testi Lastname"
    end
    return "Testi"
end
_G.QUEST_MONSTERS_KILLED = "%s slain: %d/%d"
_G.QUEST_ITEMS_NEEDED = "%s: %d/%d"
_G.QUEST_OBJECTS_FOUND = "%s: %d/%d"

_G.StaticPopupDialogs = {}
_G.SlashCmdList = {}

local mockedFrames = {}
_G.CreateFrame = {
    mockedFrames = mockedFrames,
    resetMockedFrames = function()
        for k in pairs(mockedFrames) do
            mockedFrames[k] = nil
        end
    end
}
setmetatable(_G.CreateFrame, {
    __call = function(_, frameType, frameName)
        local alpha = 1
        local width, height
        local point
        local normalTexture
        local pushedTexture
        local highlightTexture
        local scripts = {}
        local attributes = {}
        local isShown = true

        local mockFrame = {
            ClearAllPoints = EMTPY_FUNC,
            SetScript = function(_, name, callback)
                scripts[name] = callback
            end,
            SetHeight = function(_, value)
                height = value
            end,
            GetHeight = function()
                return height
            end,
            SetWidth = function(_, value)
                width = value
            end,
            GetWidth = function()
                return width
            end,
            SetSize = function(_, w, h)
                width = w
                height = h
            end,
            GetSize = function()
                return width, height
            end,
            SetAlpha = function(_, value)
                alpha = value
            end,
            GetAlpha = function()
                return alpha
            end,
            SetBackdrop = EMTPY_FUNC,
            SetBackdropColor = EMTPY_FUNC,
            SetBackdropBorderColor = EMTPY_FUNC,
            SetPoint = function(_, l, x, y)
                point = {l, nil, nil, x, y}
            end,
            GetPoint = function()
                return unpack(point)
            end,
            SetParent = EMTPY_FUNC,
            CreateFontString = function()
                return {
                    SetText = EMTPY_FUNC,
                    SetPoint = EMTPY_FUNC,
                    SetFont = EMTPY_FUNC,
                    Hide = EMTPY_FUNC,
                    Show = EMTPY_FUNC,
                }
            end,
            CreateTexture = function()
                return {
                    SetTexture = EMTPY_FUNC,
                    SetSize = EMTPY_FUNC,
                    SetPoint = EMTPY_FUNC
                }
            end,
            SetNormalTexture = function(_, texture)
                normalTexture = {
                    GetTexture = function()
                        return texture
                    end
                }
            end,
            GetNormalTexture = function()
                return normalTexture
            end,
            SetPushedTexture = function(_, texture)
                pushedTexture = {
                    GetTexture = function()
                        return texture
                    end
                }
            end,
            GetPushedTexture = function()
                return pushedTexture
            end,
            SetHighlightTexture = function(_, texture)
                highlightTexture = {
                    GetTexture = function()
                        return texture
                    end
                }
            end,
            GetHighlightTexture = function()
                return highlightTexture
            end,
            GetName = function()
                return frameName
            end,
            GetObjectType = function()
                return frameType
            end,
            RegisterForClicks = EMTPY_FUNC,
            EnableMouse = EMTPY_FUNC,
            SetFrameLevel = EMTPY_FUNC,
            SetAttribute = function(_, key, value)
                attributes[key] = value
            end,
            Show = function()
                isShown = true
            end,
            Hide = function()
                isShown = false
            end,
            IsVisible = function()
                return isShown
            end,
            RegisterEvent = EMTPY_FUNC,
            HookScript = EMTPY_FUNC,
            scripts = scripts,
            attributes = attributes,
        }
        table.insert(mockedFrames, mockFrame)
        return mockFrame
    end
})

_G.LibStub = {
    GetLibrary = function() return {} end
}

setmetatable(_G.LibStub, {
    __call = function()
        return {
            Fetch = function() return "Font" end
        }
    end
})

---Adds the settings of where to show IDs, which are tables in the real profile, all off
---@param profile table
---@return table profile
function _G.WithIdSettings(profile)
    for _, key in ipairs({"showItemIDs", "showNPCIDs", "showObjectIDs", "showSpellIDs", "showQuestIDs"}) do
        profile[key] = profile[key] or {}
    end
    return profile
end

local registeredEvents = {}
_G["Questie"] = {
    API = {
        isReady = false,
    },
    db = {
        char = {},
        profile = WithIdSettings({}),
        global = {},
    },
    Print = EMTPY_FUNC,
    Debug = EMTPY_FUNC,
    Warning = function(_, text)
        print("|cffffff00[WARNING]|r", text)
    end,
    icons = {},
    RegisterEvent = function(_, eventName, callback)
        registeredEvents[eventName] = callback
    end,
    UnregisterEvent = function(_, eventName)
        registeredEvents[eventName] = nil
    end,
    SendMessage = EMTPY_FUNC,
    IsMoP = true,
}

---@class TestUtils
local TestUtils = {
    resetEvents = function()
        registeredEvents = {}
    end,
    ---@param eventName string
    triggerMockEvent = function(eventName, ...)
        if registeredEvents[eventName] then
            registeredEvents[eventName](eventName, ...)
        end
    end,
    ---@param eventName string
    ---@return boolean
    isEventRegistered = function(eventName)
        return registeredEvents[eventName] ~= nil
    end,
    clearTable = function(t)
        for k in pairs(t or {}) do
            t[k] = nil
        end
    end
}

return TestUtils
