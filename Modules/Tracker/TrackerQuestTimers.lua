---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

---@class TrackerQuestTimers
local TrackerQuestTimers = QuestieLoader:CreateModule("TrackerQuestTimers")

---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")

local LSM30 = LibStub("LibSharedMedia-3.0")

-- Originally there was no timer frame. WatchFrame was introduced in WotLK and got replaced with QuestTimerFrame in Cataclysm.
-- Today all client version seem to use QuestTimerFrame.
local QuestTimerFrame = QuestTimerFrame or WatchFrame
local timer

function TrackerQuestTimers:Initialize()
    Questie.Debug(Questie.DEBUG_DEVELOP, "[TrackerQuestTimers:Initialize]")

    if QuestieTracker.started or (not Questie.db.profile.trackerEnabled) then
        return
    end

    if QuestTimerFrame then
        QuestTimerFrame:HookScript("OnShow", function()
            if Questie.db.profile.trackerEnabled and (not QuestieTracker.disableHooks) then
                TrackerQuestTimers:HideBlizzardTimer()
            end
        end)
    end

    -- Pre-Classic WotLK
    if Expansions.Current <= Expansions.Tbc then
        C_Timer.NewTicker(1, function()
            TrackerQuestTimers:UpdateTimerFrame()
        end)
    end
end

function TrackerQuestTimers:HideBlizzardTimer()
    if QuestTimerFrame then
        QuestTimerFrame:Hide()
    end
end

function TrackerQuestTimers:ShowBlizzardTimer()
    if QuestTimerFrame and timer then
        QuestTimerFrame:Show()
    end
end

---Refresh the current log before visibility and sorting, including quests that have no line yet.
---Drawing a timed quest will attach its new line. Until then the previous line can belong to another quest.
---@param quests table<QuestId, TrackerQuest>
function TrackerQuestTimers.RefreshForLayout(quests)
    if not next(quests) then return end
    if not C_QuestLog.GetQuestTimers then
        -- Legacy timers lack IDs. The individual lookup restores the quest-log selection.
        for _, quest in pairs(quests) do
            TrackerQuestTimers:UpdateAndGetRemainingTime(quest, nil, true)
        end
        return
    end

    for _, quest in pairs(quests) do
        quest.trackTimedQuest = false
    end
    for _, active in ipairs(C_QuestLog.GetQuestTimers()) do
        local quest = quests[active.questID]
        if quest then
            quest.trackTimedQuest = true
            timer = nil
            TrackerQuestTimers:HideBlizzardTimer()
        end
    end
end

---@param quest table
---@param frame TrackerLineFrame|nil
---@param clear boolean
---@return string|nil timeRemainingString, number|nil timeRemaining
function TrackerQuestTimers:UpdateAndGetRemainingTime(quest, frame, clear)
    local timeRemainingString, timeRemaining = TrackerQuestTimers:GetRemainingTimeByQuestId(quest.Id)

    if (timeRemainingString == nil) then
        quest.trackTimedQuest = false
        return nil
    end

    if clear then
        timer = nil
    elseif frame then
        timer = {
            frame = frame,
            questId = quest.Id
        }
    end

    if timeRemaining then
        TrackerQuestTimers:HideBlizzardTimer()
        quest.trackTimedQuest = true
    end

    return timeRemainingString, timeRemaining
end

---@param questId number
---@return string? timeRemainingString @Format is "4 Mins 45 Secs"
---@return number? timeRemaining
function TrackerQuestTimers:GetRemainingTimeByQuestId(questId)
    if C_QuestLog.GetQuestTimers then
        -- Modern timers carry their quest ID, so there is no need to change quest-log selection.
        for _, questTimer in ipairs(C_QuestLog.GetQuestTimers()) do
            if questTimer.questID == questId then
                return SecondsToTime(questTimer.questTimer, false, false), questTimer.questTimer
            end
        end
        return nil
    end

    local questLogIndex = QuestieCompat.GetQuestLogIndexByID(questId)
    if (not questLogIndex) then
        return nil
    end

    local questTimers = QuestieCompat.GetQuestTimers(questId)
    if (not questTimers) then
        return nil
    end

    local currentQuestLogSelection = QuestieCompat.GetQuestLogSelection()
    QuestieCompat.SelectQuestLogEntry(questLogIndex)
    -- We can't use GetQuestTimers because we don't know for which quest the timer is.
    -- GetQuestLogTimeLeft returns the correct value though.
    local timeRemaining = GetQuestLogTimeLeft(questLogIndex)
    QuestieCompat.SelectQuestLogEntry(currentQuestLogSelection)

    if timeRemaining ~= nil then
        local timeRemainingString = SecondsToTime(timeRemaining, false, false)

        return timeRemainingString, timeRemaining
    else
        return nil, nil
    end
end

function TrackerQuestTimers:UpdateTimerFrame()
    if timer and (not timer.frame.label.activeTimer) then
        -- The line was reset or reused for something else
        timer = nil
    end

    if timer and (Questie.db.profile.trackerEnabled and Questie.db.char.isTrackerExpanded and (QuestieTracker.disableHooks ~= true)) then
        local timeRemainingString = TrackerQuestTimers:GetRemainingTimeByQuestId(timer.questId)
        if timeRemainingString ~= nil then
            Questie.Debug(Questie.DEBUG_SPAM, "[TrackerQuestTimers:UpdateTimerFrame] - ", timeRemainingString)

            timer.frame.label:SetFont(LSM30:Fetch("font", Questie.db.profile.trackerFontObjective), Questie.db.profile.trackerFontSizeObjective, Questie.db.profile.trackerFontOutline)
            timer.frame.label:SetText(Questie:Colorize(timeRemainingString, "lightBlue"))
        else
            Questie.Debug(Questie.DEBUG_SPAM, "[TrackerQuestTimers] Quest Timer Expired!")
            timer.frame.label:SetText("")
            timer = nil
            return
        end
    end
end