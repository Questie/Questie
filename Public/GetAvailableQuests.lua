local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieTooltips
local QuestieTooltips = QuestieLoader:ImportModule("QuestieTooltips")

local function _IsEntityId(id)
    return not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 and id % 1 == 0
end

---The availability pass registers direct starters and quest-starting drops even when tooltip lines are hidden.
---@param key string
---@return QuestId[]
local function _GetAvailableQuests(key)
    local entries = QuestieTooltips.lookupByKey[key]
    if not entries then return {} end

    local ids, seen = {}, {}
    for _, entry in pairs(entries) do
        -- Finishers also have a starterId. Objectives have none.
        local questId = entry.questId
        if entry.starterId and entry.type ~= "Finisher" and not seen[questId] then
            seen[questId] = true
            ids[#ids + 1] = questId
        end
    end
    table.sort(ids)
    return ids
end

---Available quests started by this NPC or an item it drops.
---@param npcId NpcId
---@return QuestId[]? @Sorted, unique IDs, or nil before Questie is ready.
function Questie.API.GetAvailableQuestsForNpc(npcId)
    if not Questie.API.isReady then return nil end
    if not _IsEntityId(npcId) then
        error("Questie.API.GetAvailableQuestsForNpc: npcId must be a positive integer", 2)
    end
    return _GetAvailableQuests("m_" .. npcId)
end

---Available quests started by this world object or an item looted from it.
---@param objectId ObjectId
---@return QuestId[]? @Sorted, unique IDs, or nil before Questie is ready.
function Questie.API.GetAvailableQuestsForObject(objectId)
    if not Questie.API.isReady then return nil end
    if not _IsEntityId(objectId) then
        error("Questie.API.GetAvailableQuestsForObject: objectId must be a positive integer", 2)
    end
    return _GetAvailableQuests("o_" .. objectId)
end
