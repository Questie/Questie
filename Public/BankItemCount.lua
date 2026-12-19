---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")

---Supply the current character's bank count only. Return nil for unknown items, or pass nil to restore native counts.
---@param provider (fun(itemId: ItemId): number?)?
function Questie.API.SetBankItemCountProvider(provider)
    if not Questie.API.isReady then
        return
    end
    if provider ~= nil and type(provider) ~= "function" then
        error("Questie.API.SetBankItemCountProvider: expected a function or nil", 2)
    end

    TrackerData.bankItemCountProvider = provider and function(itemId)
        local ok, count = xpcall(function() return provider(itemId) end, CallErrorHandler)
        if ok and type(count) == "number" and count >= 0 and count % 1 == 0 then
            return count
        end
    end
    if Questie.db.profile.trackerShowBankCounts then
        QuestieTracker.QueueUpdate()
    end
end
