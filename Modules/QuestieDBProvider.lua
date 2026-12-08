---@class QuestieDBProvider
local QuestieDBProvider = QuestieLoader:CreateModule("QuestieDBProvider")

-- QuestieDB as Questie gets it. Questie asks GetLibQuestieDB for the contract in its TOC
-- (X-QuestieDB-Contract), by name, so QuestieDB can warn the player when that contract is going
-- away and serve Questie a view that keeps working through the change (QuestieDB ADR 0017).
--
-- Every file reads QuestieDB through `QuestieDBProvider.library`, imported as `LibQuestieDB`.
-- It forwards each lookup to the library QuestieDB handed out, which keeps the global's lookup
-- semantics: a test that installs another QuestieDB, or a reload, is seen on the next lookup.

---Reads the active flavor's TOC; an absent or malformed requirement must never default to a supported version.
---@return integer? required
---@return string? message
function QuestieDBProvider.GetRequiredContract()
    local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local value = getMetadata and getMetadata("Questie", "X-QuestieDB-Contract")
    local required = type(value) == "string" and value:match("^[1-9][0-9]*$") and tonumber(value)
    if not required or required == math.huge or required % 1 ~= 0 then
        return nil, "Questie's TOC has a missing or invalid X-QuestieDB-Contract. Reinstall Questie."
    end
    return required
end

---Asks QuestieDB for Questie's contract.
---@return LibQuestieDB? library Nil when QuestieDB refuses the contract or is too old to be asked.
---@return string? problem Why, when `library` is nil.
function QuestieDBProvider.Request()
    local required, message = QuestieDBProvider.GetRequiredContract()
    if not required then
        return nil, message
    end
    if type(_G.GetLibQuestieDB) ~= "function" then
        return nil, "The installed QuestieDB is too old to provide GetLibQuestieDB. Update QuestieDB and reload."
    end
    return _G.GetLibQuestieDB(required, "Questie")
end

-- The library from the last request, and the GetLibQuestieDB that answered it. A different
-- GetLibQuestieDB, as a test installs, is asked again.
local answeredBy, requestedLibrary

---@return LibQuestieDB? library
local function _CurrentLibrary()
    local getLibQuestieDB = _G.GetLibQuestieDB
    if getLibQuestieDB ~= answeredBy then
        answeredBy = getLibQuestieDB
        requestedLibrary = QuestieDBProvider.Request()
    end
    -- An outdated QuestieDB, or one refusing Questie's contract, still exposes the global. Reading
    -- it lets every file finish loading, so VersionCheckDB can stop startup with its message.
    return requestedLibrary or _G.LibQuestieDB
end

---QuestieDB for every Questie file, imported as `LibQuestieDB`.
---@type LibQuestieDB
QuestieDBProvider.library = setmetatable({}, {
    __index = function(_, key)
        local library = _CurrentLibrary()
        return library and library[key]
    end,
    __newindex = function(_, key, value)
        _CurrentLibrary()[key] = value
    end,
})

return QuestieDBProvider
