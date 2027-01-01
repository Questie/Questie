---Tracks attempts to obtain quest items from creatures on WoW Forever.
---@class DropAttempts
local DropAttempts = QuestieLoader:CreateModule("DropAttempts")

---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestLogCache
local QuestLogCache = QuestieLoader:ImportModule("QuestLogCache")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

local CORPSE_LIFETIME = 30 * 60
local nextPrune = 0

local function _Storage()
    local character = Questie.db.char
    local storage = character.dropAttempts
    if not storage or not storage.streaks then
        -- Earlier cumulative counts cannot recover the current streak.
        storage = {streaks = {}, corpses = storage and storage.corpses or {}}
        character.dropAttempts = storage
    end
    return storage
end

local function _Observe(streak, item)
    local quantity = QuestieCompat.GetItemCount(item)
    if (issecretvalue and issecretvalue(quantity)) or type(quantity) ~= "number" then return false end
    local received = streak.quantity ~= nil and quantity > streak.quantity
    streak.quantity = quantity
    if received then streak.sources = {} end
    return received
end

local function _Bags()
    local changed = false
    for _, items in pairs(_Storage().streaks) do
        for item, streak in pairs(items) do
            changed = _Observe(streak, item) or changed
        end
    end
    return changed
end

local function _Finished(quest, objective)
    if not objective.IsSourceItem and not objective.IsRequiredSourceItem then
        local cached = QuestLogCache.TryGetQuest(quest)
        local native = cached and cached.objectives[objective.Index]
        if native then return native.finished end
    end
    return objective.Completed
end

local function _Record(guid, lookup)
    if (issecretvalue and issecretvalue(guid)) or type(guid) ~= "string" then return false end
    local kind, _, _, _, _, npc = strsplit("-", guid)
    if (kind ~= "Creature" and kind ~= "Vehicle") or not npc then return false end
    local key = "m_" .. npc
    local entries = lookup(key)
    if not entries then return false end

    local storage = _Storage()
    local now = GetServerTime()
    if now >= nextPrune then
        for corpse, expires in pairs(storage.corpses) do
            if expires <= now then storage.corpses[corpse] = nil end
        end
        nextPrune = now + 60
    end
    if (storage.corpses[guid] or 0) > now then return false end

    local credited = {}
    for _, entry in pairs(entries) do
        local quest, objective = entry.questId, entry.objective
        if objective and objective.Type == "item" and objective.Id and ActiveQuests.Get(quest) and not _Finished(quest, objective) then
            local item = objective.Id
            local unique = quest .. ":" .. item
            if not credited[unique] then
                credited[unique] = true
                local items = storage.streaks[quest] or {}
                local streak = items[item] or {sources = {}}
                -- A new attempt can arrive before BAG_UPDATE_DELAYED reports the last item's receipt.
                _Observe(streak, item)
                streak.sources[key] = (streak.sources[key] or 0) + 1
                items[item] = streak
                storage.streaks[quest] = items
            end
        end
    end
    if not next(credited) then return false end
    -- Retain recent GUIDs across reloads so reopening a corpse does not count it twice.
    storage.corpses[guid] = now + CORPSE_LIFETIME
    return true
end

local function _LootSources(lookup, ok, ...)
    if not ok then return false end
    local changed = false
    for index = 1, select("#", ...), 2 do
        changed = _Record((select(index, ...)), lookup) or changed
    end
    return changed
end

local function _Loot(lookup)
    local ok, slots = pcall(GetNumLootItems)
    if not ok or (issecretvalue and issecretvalue(slots)) or type(slots) ~= "number" then return false end
    local changed = false
    for slot = 1, slots do
        changed = _LootSources(lookup, pcall(GetLootSourceInfo, slot)) or changed
    end
    return changed
end

---Registers Forever events after Questie's saved character data is ready.
---@param lookup function
---@param invalidate function
function DropAttempts.Initialize(lookup, invalidate)
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PARTY_KILL")
    frame:RegisterEvent("LOOT_READY")
    frame:RegisterEvent("LOOT_OPENED")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("QUEST_ACCEPTED")
    frame:RegisterEvent("QUEST_REMOVED")
    frame:SetScript("OnEvent", function(_, event, first, second)
        local changed
        -- Forever's generated API docs list PARTY_KILL as (attackerGUID, targetGUID); either GUID may be secret.
        if event == "PARTY_KILL" then
            changed = _Record(second, lookup)
        elseif event == "BAG_UPDATE_DELAYED" then
            changed = _Bags()
        elseif event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
            -- On Forever the quest ID is the first argument of both events.
            local streaks = _Storage().streaks
            changed = streaks[first] ~= nil
            streaks[first] = nil
        else
            changed = _Loot(lookup)
        end
        if changed then invalidate() end
    end)
end

---Returns the suffix for a creature's item drop rate.
---@param key string
---@param quest QuestId
---@param item ItemId
---@param rate number
---@return string
function DropAttempts.Format(key, quest, item, rate)
    if key:sub(1, 2) ~= "m_" or not (rate > 0 and rate <= 100) then return "" end
    local threshold = 1
    if rate < 95 then
        -- For a constant drop chance p, (1 - p)^n is the chance of zero drops in n attempts.
        local logFailure = math.log(1 - rate / 100)
        if logFailure == 0 then return "" end
        threshold = math.ceil(math.log(0.05) / logFailure)
    end
    local items = _Storage().streaks[quest]
    local streak = items and items[item]
    return string.format(" %d/%.0f", streak and streak.sources[key] or 0, threshold)
end
