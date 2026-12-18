local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieComms
local QuestieComms = QuestieLoader:ImportModule("QuestieComms")

---@class QuestiePartyObjectiveProgress
---@field fulfilled number?
---@field required number?
---@field finished boolean?

-- Peer messages can contain nested values. Only copy the scalar progress fields we support.
---@param objectives table
---@return table<number, QuestiePartyObjectiveProgress>
local function _CopyObjectives(objectives)
    local snapshot = {}
    for index, objective in pairs(objectives) do
        if type(index) == "number" then
            local row = {}
            if type(objective.fulfilled) == "number" then row.fulfilled = objective.fulfilled end
            if type(objective.required) == "number" then row.required = objective.required end
            if type(objective.finished) == "boolean" then row.finished = objective.finished end
            snapshot[index] = row
        end
    end
    return snapshot
end

---@alias QuestiePartyProgress table<string, table<number, QuestiePartyObjectiveProgress>>

local function _IsQuestId(id)
    return not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 and id % 1 == 0
end

---@param players table
---@param membership table<string, boolean>? @Shared only within one bulk query.
---@return QuestiePartyProgress
local function _CopyProgress(players, membership)
    local progress = {}
    for name, objectives in pairs(players) do
        -- Roster cleanup is batched, so a player may have left since their last report.
        local inGroup = membership and membership[name]
        if inGroup == nil then
            inGroup = not not QuestieComms:CheckInGroup(name)
            if membership then membership[name] = inGroup end
        end
        if inGroup then
            progress[name] = _CopyObjectives(objectives)
        end
    end
    return progress
end

---Last reported progress from current group members, keyed by player name and objective index.
---@param questId QuestId
---@return QuestiePartyProgress? @A fresh snapshot, or nil before Questie is ready.
function Questie.API.GetPartyQuestProgress(questId)
    if not Questie.API.isReady then return nil end
    if not _IsQuestId(questId) then
        error("Questie.API.GetPartyQuestProgress: questId must be a positive integer", 2)
    end

    local players = QuestieComms.remoteQuestLogs[questId]
    if not players then return {} end
    return _CopyProgress(players)
end

---Includes quests reported by other group members even when absent from the player's own log.
---@return table<QuestId, QuestiePartyProgress>? @A fresh snapshot keyed by quest ID, or nil before Questie is ready.
function Questie.API.GetPartyQuestLog()
    if not Questie.API.isReady then return nil end

    local log, membership = {}, {}
    for questId, players in pairs(QuestieComms.remoteQuestLogs) do
        if _IsQuestId(questId) then
            local progress = _CopyProgress(players, membership)
            if next(progress) then
                log[questId] = progress
            end
        end
    end
    return log
end
