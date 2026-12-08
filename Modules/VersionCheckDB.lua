---@class VersionCheckDB
local VersionCheckDB = QuestieLoader:CreateModule("VersionCheckDB")

---@type QuestieDBProvider
local QuestieDBProvider = QuestieLoader:ImportModule("QuestieDBProvider")

---Checks the required contract against the provider's supported range and verifies race-mask capabilities.
---This does not stop TOC file loading; callers must stop their own initialization on failure.
---@return boolean supported
---@return string? message
function VersionCheckDB.Check()
    local qDBInstalled = C_AddOns and C_AddOns.IsAddOnLoaded("QuestieDB")
    local required, message = QuestieDBProvider.GetRequiredContract()
    if not required then
        return false, message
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
    local LibQuestieDB, contractError = QuestieDBProvider.Request()
    if type(LibQuestieDB) ~= "table" then
        return false, context .. (contractError or "The installed provider does not support this contract. Update Questie or QuestieDB.")
    end
    -- A supported contract must also expose the tables consumed during player and database initialization.
    if type(LibQuestieDB.Enum) ~= "table" or type(LibQuestieDB.Enum.raceMaskById) ~= "table" then
        return false, context .. "The provider race-ID mapping is unavailable. Update QuestieDB and reload."
    end
    local factionRaceMasks = LibQuestieDB.Enum.factionRaceMasks
    if type(factionRaceMasks) ~= "table" or type(factionRaceMasks.Alliance) ~= "number"
        or type(factionRaceMasks.Horde) ~= "number" then
        return false, context .. "The provider faction race masks are unavailable. Update QuestieDB and reload."
    end
    return true
end
