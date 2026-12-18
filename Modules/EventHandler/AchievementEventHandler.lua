local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class AchievementEventHandler
local AchievementEventHandler = QuestieLoader:CreateModule("AchievementEventHandler")

---@type AchievementTracking
local AchievementTracking = QuestieLoader:ImportModule("AchievementTracking")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")

-- Earned Achievement update. The game removes an earned achievement from its tracked list itself
function AchievementEventHandler.AchievementEarned()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] ACHIEVEMENT_EARNED")
    QuestieTracker.QueueUpdate()
end

-- Track/Untrack Achievement updates
---@param achievementId number?
function AchievementEventHandler.TrackedAchievementListChanged(achievementId)
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] TRACKED_ACHIEVEMENT_LIST_CHANGED")

    if achievementId and achievementId ~= 0 and AchievementTracking.IsTracked(achievementId) then
        -- Forces a newly tracked achievement and the Achievements zone out of a minimized state
        Questie.db.char.collapsedQuests[achievementId] = nil
        Questie.db.char.collapsedZones["Achievements"] = nil
    end

    QuestieTracker.QueueUpdate()
end

-- Timed based Achievement updates
-- TODO: Fired when a timed event for an achievement begins or ends. The achievement does not have to be actively tracked for this to trigger.
function AchievementEventHandler.TrackedAchievementUpdate()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] TRACKED_ACHIEVEMENT_UPDATE")
    QuestieTracker.QueueUpdate()
end

function AchievementEventHandler.CriteriaUpdate()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] CRITERIA_UPDATE")

    if next(AchievementTracking.GetTrackedIds()) then
        QuestieTracker.QueueUpdate()
    end
end

-- Money based Achievement updates
function AchievementEventHandler.ChatMsgMoney()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] CHAT_MSG_MONEY")
    QuestieTracker.QueueUpdate()
end

-- Emote based Achievement updates
function AchievementEventHandler.ChatMsgTextEmote()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] CHAT_MSG_TEXT_EMOTE")
    QuestieTracker.QueueUpdate()
end

-- Player equipment changed based Achievement updates
function AchievementEventHandler.PlayerEquipmentChanged()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[EVENT] PLAYER_EQUIPMENT_CHANGED")
    QuestieTracker.QueueUpdate()
end
