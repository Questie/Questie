---Counts what there is to do for the quests of a zone, a faction, and so on.
---
---Counting goes through all the quests, so the last count is kept, also for the next session of the character, and is shown
---while a new one is made.
---@class JourneySummary
local JourneySummary = QuestieLoader:CreateModule("JourneySummary")

---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")

-- Quests that are more levels above the player than this are too hard
local MAX_LEVELS_ABOVE = 3

---@class JourneySummary.Summary
---@field log number
---@field complete number Of those in the log
---@field available number
---@field later number
---@field completed number Like the list of completed quests, also repeatable ones until they can be done again
---@field total number Of those that can be done once, see JourneyQuestCategories.IsCounted
---@field completedOfTotal number Of those in the total, so never more than it: what the bars show
---@field suited number In the log or available, and right for the player's level

---What can be shown until something is counted.
---@type JourneySummary.Summary
JourneySummary.EMPTY = {log = 0, complete = 0, available = 0, later = 0, completed = 0, total = 0, completedOfTotal = 0, suited = 0}

---What was counted, kept by the character. Forgotten when Questie is updated, as its quests can be others then.
---@class JourneySummary.Saved
---@field version string Of Questie
---@field summaries table<string, JourneySummary.Summary> By source
---@field areZonesCounted boolean? See SetZonesCounted

---@type JourneySummary.Saved?
local saved

---@return JourneySummary.Saved
local function _GetSaved()
    if not saved then
        local version = QuestieLib:GetAddonVersionString()
        saved = Questie.db.char.journeySummaries
        if not saved or saved.version ~= version then
            saved = {version = version, summaries = {}}
            Questie.db.char.journeySummaries = saved
        end
    end
    return saved
end

---@param questLevel number
---@return boolean
local function _IsSuited(questLevel)
    return questLevel <= UnitLevel("player") + MAX_LEVELS_ABOVE and not QuestieDB.IsTrivial(questLevel)
end

---@param source string
---@return JourneySummary.Summary? summary Nil when it wasn't counted yet
function JourneySummary.Get(source)
    return _GetSaved().summaries[source]
end

---Whether all zones were counted, in this session or before, so that the overview can show them
---@return boolean
function JourneySummary.AreZonesCounted()
    return _GetSaved().areZonesCounted == true
end

---Once the overview counted all zones
function JourneySummary.SetZonesCounted()
    _GetSaved().areZonesCounted = true
end

---Yields, so it runs in a thread.
---@async
---@param source string
---@param questIds table<QuestId, any>
---@param yieldIfNeeded async fun() Of the budget it runs in, see JourneyThread
---@return JourneySummary.Summary
function JourneySummary.Count(source, questIds, yieldIfNeeded)
    local summary = {
        log = 0, complete = 0, available = 0, repeatable = 0, later = 0, completed = 0, unobtainable = 0, suited = 0, total = 0, completedOfTotal = 0,
    }
    for questId in pairs(questIds) do
        yieldIfNeeded()
        local category = JourneyQuestCategories.IsListed(questId) and JourneyQuestCategories.Get(questId)
        if category then
            summary[category] = summary[category] + 1
        end
        if category and JourneyQuestCategories.IsCounted(questId, category) then
            summary.total = summary.total + 1
            summary.completedOfTotal = summary.completedOfTotal + (category == "completed" and 1 or 0)
        end
        if category == "log" and QuestieDB.IsComplete(questId) == 1 then
            summary.complete = summary.complete + 1
        end
        if category == "log" or category == "available" then
            local level = QuestieLib.GetEffectiveQuestLevel(questId)
            if _IsSuited(level) then
                summary.suited = summary.suited + 1
            end
        end
    end
    _GetSaved().summaries[source] = summary
    return summary
end

---@param summary JourneySummary.Summary
---@return boolean
function JourneySummary.IsFinished(summary)
    return summary.total > 0 and summary.completedOfTotal == summary.total
end

return JourneySummary
