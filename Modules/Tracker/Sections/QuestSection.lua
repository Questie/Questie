---@class QuestSection
local QuestSection = QuestieLoader:CreateModule("QuestSection")

---@type TrackerLayout
local TrackerLayout = QuestieLoader:ImportModule("TrackerLayout")
---@type LineBuilder
local LineBuilder = QuestieLoader:ImportModule("LineBuilder")
---@type TrackerData
local TrackerData = QuestieLoader:ImportModule("TrackerData")
---@type TrackerCollapse
local TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type TrackerQuestTimers
local TrackerQuestTimers = QuestieLoader:ImportModule("TrackerQuestTimers")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")

---The zone "Only Show Quests In Current Zone" limits the tracker to.
---@return AreaId? @nil when the setting is off or the current zone is unknown, then every zone is shown
function QuestSection.GetShownZoneId()
    if not Questie.db.profile.trackerShowOnlyCurrentZoneQuests then
        return nil
    end
    local zoneId = QuestiePlayer:GetCurrentZoneId()
    if (not zoneId) or zoneId == 0 then
        return nil
    end
    return zoneId
end

---An entry without any spawn area (NPC without spawn data, blacklisted NPC) is no known location.
---@param original table? Original Questie objective (its spawnList: id -> {Spawns = {[AreaId] = coords}})
---@param zoneId AreaId
---@return boolean hasLocations, boolean inZone
local function _ObjectiveLocations(original, zoneId)
    if not (original and original.spawnList) then
        return false, false
    end
    local hasLocations = false
    for _, spawn in pairs(original.spawnList) do
        if spawn.Spawns and next(spawn.Spawns) then
            hasLocations = true
            if spawn.Spawns[zoneId] then
                return true, true
            end
        end
    end
    return hasLocations, false
end

---@param ids number[]?
---@param getter fun(self: QuestieDB, id: number): table?
---@param zoneId AreaId
---@return boolean hasLocations, boolean inZone
local function _FinisherLocations(ids, getter, zoneId)
    local hasLocations = false
    for _, id in ipairs(ids or {}) do
        local finisher = getter(QuestieDB, id)
        if finisher and finisher.spawns and next(finisher.spawns) then
            hasLocations = true
            if finisher.spawns[zoneId] then
                return true, true
            end
        end
    end
    return hasLocations, false
end

---A quest belongs to the current zone when the quest log files it there, when one of its open objectives
---is there, or, once it's complete, when its finisher is. A quest the log files under another zone or a
---category (class, profession) can still be done here: "Deliver to Westfall" picked up in Stormwind, a
---class quest's mobs. One without any zone or known location goes by its quest log header when that names a
---zone, and is shown otherwise, as nothing tells where it is.
---@param quest TrackerQuest
---@param complete number
---@param zoneId AreaId
---@return boolean
local function _IsQuestInZone(quest, complete, zoneId)
    if quest.zoneOrSort == zoneId then
        return true
    end
    local original = quest.enrichment
    local hasLocations = false
    if original then
        local isComplete = complete == 1 or (complete ~= -1 and quest.isComplete == true)
        if isComplete then
            local finisher = original.Finisher or {}
            local has, inZone = _FinisherLocations(finisher.NPC, QuestieDB.GetNPC, zoneId)
            if inZone then return true end
            hasLocations = has
            has, inZone = _FinisherLocations(finisher.GameObject, QuestieDB.GetObject, zoneId)
            if inZone then return true end
            hasLocations = hasLocations or has
        else
            -- Finished objectives keep their spawnList, but nothing is left to do there.
            for _, objective in pairs(quest.Objectives or {}) do
                if not objective.Completed then
                    local has, inZone = _ObjectiveLocations(objective.enrichment, zoneId)
                    if inZone then return true end
                    hasLocations = hasLocations or has
                end
            end
            for _, special in pairs(original.SpecialObjectives or {}) do
                if not special.Completed then
                    local has, inZone = _ObjectiveLocations(special, zoneId)
                    if inZone then return true end
                    hasLocations = hasLocations or has
                end
            end
        end
    end
    if hasLocations or (quest.zoneOrSort and quest.zoneOrSort > 0) then
        return false
    end
    -- A quest the database doesn't know (new WoW Forever content, e.g. Mount Hyjal) has no zone and no locations,
    -- but the quest log header still names its zone. A header that is no zone (a class or profession) tells nothing.
    local headerZoneId = quest.zoneName and ZoneDB:GetAreaIdByName(quest.zoneName)
    return (not headerZoneId) or headerZoneId == zoneId
end

---Whether the tracker shows the quest: it is tracked, it is not a complete quest the options hide, and it belongs to
---the current zone when "Only Show Quests In Current Zone" is on. TrackerUtils sorts only these quests.
---A running timer keeps a complete quest shown, so `quest.trackTimedQuest` has to be current for a complete quest.
---@param questId QuestId
---@param quest TrackerQuest
---@param complete number
---@param shownZoneId AreaId? @From GetShownZoneId. When set, only quests of this zone are shown
---@return boolean
function QuestSection.IsQuestShown(questId, quest, complete, shownZoneId)
    local timedQuest = quest.trackTimedQuest
    return ((complete ~= 1 and (not quest.isComplete)) or Questie.db.profile.trackerShowCompleteQuests or timedQuest)
        and ((Questie.db.profile.autoTrackQuests and (not Questie.db.char.AutoUntrackedQuests[questId]))
        or (not Questie.db.profile.autoTrackQuests and Questie.db.char.TrackedQuests[questId]))
        and ((not shownZoneId) or _IsQuestInZone(quest, complete, shownZoneId)) and true or false
end

---@param questId QuestId
---@param questDetails table<QuestId, QuestSortDetails>
---@param shownZoneId AreaId? From GetShownZoneId.
---@return boolean
local function _ShowsQuestItems(questId, questDetails, shownZoneId)
    if TrackerCollapse.IsQuestCollapsed(questId) then
        return false
    end

    local quest = questDetails[questId].quest
    local complete = quest:IsComplete()
    if not QuestSection.IsQuestShown(questId, quest, complete, shownZoneId) then
        return false
    end
    local isMinimizable = (complete == 1 or complete == -1) or (#quest.Objectives == 0 and quest.isComplete == true)
    local autoCollapsed = Questie.db.profile.collapseCompletedQuests and isMinimizable and (not quest.trackTimedQuest)
    return (not autoCollapsed) and #TrackerUtils.GetQuestItemIds(quest, complete) > 0
end

---Collapsed quests, quests in collapsed groups and quests behind a closed bar hide their quest item buttons.
---@param groups QuestGroup[]
---@param questDetails table<QuestId, QuestSortDetails>
---@return boolean
function QuestSection.HasVisibleQuestItems(groups, questDetails)
    local shownZoneId = QuestSection.GetShownZoneId()
    for _, group in ipairs(groups) do
        if not TrackerCollapse.IsGroupCollapsed(group.name) then
            for _, questId in ipairs(group.questIds) do
                if _ShowsQuestItems(questId, questDetails, shownZoneId) then
                    return true
                end
            end
            if TrackerCollapse.IsBarOpen(group.name) then
                for _, questId in ipairs(group.questIdsBehindBar) do
                    if _ShowsQuestItems(questId, questDetails, shownZoneId) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

---Draws the title of a quest and, unless it is collapsed, its timer and objectives.
---@param quest TrackerQuest
---@param zoneName string The group the quest is listed under.
---@return boolean drawn False when the line or item button pool ran out, so nothing more fits.
local function _DrawQuest(quest, zoneName)
    local margins = TrackerLayout.GetMargins()
    local objectiveColor = Questie.db.profile.trackerColorObjectives
    local trackerBaseFrame = TrackerLayout.GetBaseFrame()
    local line
    local secondaryButton = false

    -- quest items can increase it
    local objectiveMarginLeft = margins.objective

    local questId = quest.Id
    local complete = quest:IsComplete()

    -- _GetShownQuestIds has updated the timer
    local timedQuest = quest.trackTimedQuest

    -- Set Completion Text
    local completionText = TrackerUtils:GetCompletionText(quest)

    -- Clear Blizzard Completion Text
    if (Questie.db.profile.hideBlizzardCompletionText or objectiveColor == "minimal") and (not timedQuest or complete ~= 0) or complete == -1 then
        completionText = nil
    end

    -- This removes any blank lines from Completion Text
    if completionText ~= nil then
        if strfind(completionText, "\r\n") then
            completionText = completionText:gsub("\r\n", "")
        else
            completionText = completionText:gsub("(.\r?\n?)\r?\n?", "%1")
        end

        -- Completion Text should always be green
        completionText = "|cFF28FF28" .. completionText
    end

    -- Set minimizable quest flag
    local isMinimizable = (complete == 1 or complete == -1) or (#quest.Objectives == 0 and quest.isComplete == true)

    -- Handles the collapseCompletedQuests option from the Questie Config --> Tracker options.
    if Questie.db.profile.collapseCompletedQuests and isMinimizable and (not timedQuest) then
        TrackerCollapse.CollapseQuest(quest.Id)
    end

    -- Set Quest Title - This handles the "Auto Minimize Completed Quests" option but we don't auto-minimize timed quests.
    local coloredQuestName

    if timedQuest then
        local showTimedState = isMinimizable and (Questie.db.profile.collapseCompletedQuests or TrackerCollapse.IsQuestCollapsed(quest.Id))
        coloredQuestName = TrackerData.GetColoredQuestName(quest, Questie.db.profile.trackerShowQuestLevel, showTimedState, Questie.db.profile.showQuestIDs.tracker)
    else
        coloredQuestName = TrackerData.GetColoredQuestName(quest, Questie.db.profile.trackerShowQuestLevel,
            ((isMinimizable and Questie.db.profile.collapseCompletedQuests) or TrackerCollapse.IsQuestCollapsed(quest.Id)), Questie.db.profile.showQuestIDs.tracker)
    end

    line = LineBuilder.AddTitle({
        text = coloredQuestName,
        colored = true,
        clickMode = "quest",
        target = quest,
        collapseId = quest.Id,
        zoneKey = zoneName,
    })
    if (not line) then
        return false
    end

    line.questFocus:SetQuest(quest, complete == 1 or (complete ~= -1 and quest.isComplete == true))

    -- Adds the AI_VoiceOver Play Buttons
    line.playButton:SetPlayButton(questId)

    local shouldContinue = TrackerUtils.AddQuestItemButtons(quest, complete, line, margins.itemButtonSize, trackerBaseFrame, isMinimizable,
        function()
            if (not TrackerCollapse.IsQuestCollapsed(quest.Id)) then
                LineBuilder.IndentTitle(line, margins.itemButtonSize)
            end

            secondaryButton = true
        end)

    if (not shouldContinue) then
        -- We exceeded the button pool
        return false
    end

    -- Indent the objectives behind a secondary quest item button
    if secondaryButton then
        objectiveMarginLeft = objectiveMarginLeft + margins.itemButtonSize
    end

    -- Add Quest Timers (if applicable) - always shown for timed quests, even when collapsed
    if timedQuest then
        local timerText = nil
        local activeTimer = false

        local timeRemainingString, timeRemaining = TrackerQuestTimers:GetRemainingTimeByQuestId(quest.Id)
        if timeRemaining then
            if timeRemaining <= 0 then
                timerText = Questie:Colorize(l10n("Time's up!"), "lightBlue")
            else
                timerText = Questie:Colorize(timeRemainingString, "lightBlue")
                activeTimer = true
            end
        end

        if timerText then
            line = LineBuilder.AddTimer({
                text = timerText,
                target = quest,
                activeTimer = activeTimer,
                marginLeft = objectiveMarginLeft,
            })
            if (not line) then
                return false
            end

            if activeTimer then
                TrackerQuestTimers:UpdateAndGetRemainingTime(quest, line, false)
            end
        end
    end

    -- Add quest Objectives (if applicable)
    if (not TrackerCollapse.IsQuestCollapsed(quest.Id)) then
        -- Add incomplete Quest Objectives
        if complete == 0 and quest.isComplete ~= true then
            for _, objective in ipairs(quest.Objectives) do
                if (not Questie.db.profile.hideCompletedQuestObjectives) or (not objective.Completed) then
                    line = LineBuilder.AddObjective({
                        text = TrackerData.GetObjectiveText(objective),
                        clickMode = "quest",
                        target = quest,
                        objective = objective,
                        marginLeft = objectiveMarginLeft,
                    })
                    if (not line) then
                        break
                    end

                    line.questHasSecondaryQIB = secondaryButton
                end
            end

            -- Add complete/failed Quest Objectives and tag them as either complete or failed so as to always have at least one objective.
            -- Some quests have "Blizzard Completion Text" that is displayed to show where to go next or where to turn in the quest.
        elseif (complete == 1 or complete == -1 or quest.isComplete == true) and (not (timedQuest and isMinimizable and Questie.db.profile.collapseCompletedQuests)) then
            local objectiveText
            local isCompletionText = ((complete == 1 and completionText ~= nil and #quest.Objectives == 0) or (quest.isComplete == true and completionText ~= nil)) and objectiveColor ~= "minimal"
            if isCompletionText then
                -- Blizzard Completion text for single objectives
                objectiveText = completionText
            elseif complete == 1 or (#quest.Objectives == 0 and quest.isComplete == true and completionText == nil and complete ~= -1) then
                objectiveText = Questie:Colorize(l10n("Quest Complete!"), "28FF28")
            elseif complete == -1 then
                objectiveText = Questie:Colorize(l10n("Quest Failed!"), "red")
            end

            line = LineBuilder.AddObjective({
                text = objectiveText or "",
                clickMode = "quest",
                target = quest,
                marginLeft = objectiveMarginLeft,
            })
            if (not line) then
                return false
            end

            -- Hide the Secondary Quest Item Button. There are some quests with usable items after a quest is completed I
            -- have yet to encounter a completed quest where both a Primary and Secondary "usable" Quest Item was needed.
            if isCompletionText and secondaryButton then
                line.altButton:SetParent(UIParent)
                line.altButton:Hide()
            end
        end
    end

    LineBuilder.FinishEntry(line)
    return true
end

---TrackerUtils only groups the quests it found shown. Drawing checks again, after updating the timers, and leaves out
---a quest the check now hides.
---@param questIds QuestId[]
---@param questDetails table<QuestId, QuestSortDetails>
---@param shownZoneId AreaId? From GetShownZoneId.
---@return QuestId[] shownQuestIds
local function _GetShownQuestIds(questIds, questDetails, shownZoneId)
    local shownQuestIds = {}
    for _, questId in ipairs(questIds) do
        local quest = questDetails[questId].quest
        TrackerQuestTimers:UpdateAndGetRemainingTime(quest, nil, true)
        if QuestSection.IsQuestShown(questId, quest, quest:IsComplete(), shownZoneId) then
            shownQuestIds[#shownQuestIds + 1] = questId
        end
    end
    return shownQuestIds
end

---Draws the header of a group and, unless it is collapsed, its quests. A group with quests behind its bar ends with the
---bar, a line with a dot for each of them; they are drawn above it while the player has the bar open. A group without a
---shown quest draws nothing.
---@param group QuestGroup
---@param questDetails table<QuestId, QuestSortDetails>
---@param shownZoneId AreaId? From GetShownZoneId.
---@return boolean drawn False when the line or item button pool ran out, so nothing more fits.
local function _DrawGroup(group, questDetails, shownZoneId)
    local questIds = _GetShownQuestIds(group.questIds, questDetails, shownZoneId)
    local questIdsBehindBar = _GetShownQuestIds(group.questIdsBehindBar, questDetails, shownZoneId)
    if #questIds == 0 and #questIdsBehindBar == 0 then
        return true
    end

    if not LineBuilder.AddHeader({key = group.name, text = group.name}) then
        return false
    end
    if TrackerCollapse.IsGroupCollapsed(group.name) then
        return true
    end

    for _, questId in ipairs(questIds) do
        if not _DrawQuest(questDetails[questId].quest, group.name) then
            return false
        end
    end

    if #questIdsBehindBar == 0 then
        return true
    end
    -- The bar stays the group's last line, so an open group reads as one list and the bar is where it was closed
    local isBarOpen = TrackerCollapse.IsBarOpen(group.name)
    if isBarOpen then
        for _, questId in ipairs(questIdsBehindBar) do
            if not _DrawQuest(questDetails[questId].quest, group.name) then
                return false
            end
        end
    end
    local questColors = {}
    for i, questId in ipairs(questIdsBehindBar) do
        questColors[i] = TrackerData.GetQuestColor(questDetails[questId].quest)
    end
    return LineBuilder.AddBar({key = group.name, questColors = questColors, isOpen = isBarOpen}) ~= nil
end

---@param groups QuestGroup[] The quests the tracker shows, in tracker order.
---@param questDetails table<QuestId, QuestSortDetails>
function QuestSection.Draw(groups, questDetails)
    local shownZoneId = QuestSection.GetShownZoneId()
    for _, group in ipairs(groups) do
        if not _DrawGroup(group, questDetails, shownZoneId) then
            return
        end
    end
end
