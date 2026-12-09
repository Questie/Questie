---@class VersionCheckDB
local VersionCheckDB = QuestieLoader:CreateModule("VersionCheckDB")

-- QuestieDB's answer to Questie's contract, asked once while files load (bottom of this file), so the library
-- Check verifies is the one every file imports.
local required, requirementProblem
local requestedLibrary, requestProblem

---Reads the active flavor's TOC; an absent or malformed requirement must never default to a supported version.
---@return integer? required
---@return string? message
function VersionCheckDB.GetRequiredContract()
    local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local value = getMetadata and getMetadata("Questie", "X-QuestieDB-Contract")
    local contract = type(value) == "string" and value:match("^[1-9][0-9]*$") and tonumber(value)
    if not contract or contract == math.huge or contract % 1 ~= 0 then
        return nil, "Questie's TOC has a missing or invalid X-QuestieDB-Contract. Reinstall Questie."
    end
    return contract
end

---Asks QuestieDB for Questie's contract, by name, so QuestieDB can warn the player when that contract is
---going away and serve Questie a view that keeps working through the change (QuestieDB ADR 0017).
---@param contract integer
---@return LibQuestieDB? library Nil when QuestieDB refuses the contract or is too old to be asked.
---@return string? problem Why, when `library` is nil.
local function _RequestLibrary(contract)
    if type(GetLibQuestieDB) ~= "function" then
        return nil, "The installed QuestieDB is too old to provide GetLibQuestieDB. Update QuestieDB and reload."
    end
    return GetLibQuestieDB(contract, "Questie")
end

---Reports on the request made while files loaded, and verifies the race-mask capabilities of the library it returned.
---This does not stop TOC file loading; callers must stop their own initialization on failure.
---@return boolean supported
---@return string? message
function VersionCheckDB.Check()
    local qDBInstalled = C_AddOns and C_AddOns.IsAddOnLoaded("QuestieDB")
    if not required then
        return false, requirementProblem
    end

    local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local installedVersion = getMetadata and getMetadata("QuestieDB", "Version") or "unknown"

    -- If QuestieDB is not loaded, inform in a user-friendly way
    if not qDBInstalled then
        if installedVersion and (installedVersion ~= "unknown") then
            return false, "QuestieDB installed but not active. Please enable QuestieDB in your addon list!"
        else
            return false, "QuestieDB not installed. Please reinstall Questie in your addon manager (CurseForge/WowUp)."
        end
    end

    local context = ("Questie requires QuestieDB contract %d; installed QuestieDB version: %s. ")
        :format(required, installedVersion)
    if type(requestedLibrary) ~= "table" then
        return false, context .. (requestProblem or "The installed provider does not support this contract. Update Questie or QuestieDB.")
    end
    -- A supported contract must also expose the tables consumed during player and database initialization.
    if type(requestedLibrary.Enum) ~= "table" or type(requestedLibrary.Enum.raceMaskById) ~= "table" then
        return false, context .. "The provider race-ID mapping is unavailable. Update QuestieDB and reload."
    end
    local factionRaceMasks = requestedLibrary.Enum.factionRaceMasks
    if type(factionRaceMasks) ~= "table" or type(factionRaceMasks.Alliance) ~= "number"
        or type(factionRaceMasks.Horde) ~= "number" then
        return false, context .. "The provider faction race masks are unavailable. Update QuestieDB and reload."
    end
    -- Questie.lua and the map icons' draw order read the icon types while the TOC loads.
    if type(requestedLibrary.Enum.iconTypes) ~= "table" then
        return false, context .. "The provider icon types are unavailable. Update QuestieDB and reload."
    end
    return true
end

-- Last in this file, so Check exists to report even if QuestieDB raises while answering.
required, requirementProblem = VersionCheckDB.GetRequiredContract()
if required then
    requestedLibrary, requestProblem = _RequestLibrary(required)
end

-- Every file imports QuestieDB as the module "LibQuestieDB", so this file must load before all of them.
-- An outdated QuestieDB, or one refusing Questie's contract, still exposes the global. Providing that
-- lets every file finish loading, so Check can stop startup with its message. Without QuestieDB loaded
-- (it is an optional dependency) there is nothing to provide, and Check names that instead.
local providedLibrary = type(requestedLibrary) == "table" and requestedLibrary or LibQuestieDB
if type(providedLibrary) == "table" then
    QuestieLoader:ProvideModule("LibQuestieDB", providedLibrary)
end
