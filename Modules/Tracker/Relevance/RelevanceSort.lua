-- By Relevance orders the shown groups and optionally separates their distant quests.
-- ZoneHistory owns the route. Quest observations persist between layouts, group ranks do not.
---@class RelevanceSort
local RelevanceSort = QuestieLoader:CreateModule("RelevanceSort")

---@type ZoneHistory
local ZoneHistory = QuestieLoader:ImportModule("ZoneHistory")
---@type QuestRelevance
local QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
---@type ZoneAdjacency
local ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
---@type TrackerCollapse
local TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
---@type DistantQuestSummary
local DistantQuestSummary = QuestieLoader:ImportModule("DistantQuestSummary")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
---@type QuestSort
local QuestSort = QuestieLoader:ImportModule("QuestSort")

---Kept between relevance sorts, including while a quest is untracked. Leaving the log ends the observation.
---@class RelevanceQuestState
---@field tier QuestTier
---@field progress number Total collected plus one per completed objective, including objectives without a counter.
---@field hasProgressed boolean? Unexpected progress on a distant quest. Cleared when its tier changes.
---@field isKeptInView boolean A distant quest that stays in front of the bar and raises its group's priority.
---@field isCollapsed boolean How the title will be drawn, used only for ordering quests within a group.

-- Quest observations can span several visits. Acceptances only count until the next zone change.
---@type table<QuestId, true>
local acceptedHere = {}
local hasSortedInZone = false
---@type table<QuestId, RelevanceQuestState>
local questStates = {}
---@type AreaId?
local bordersRequestedForZoneId
---@type fun()
local onBordersReady

---Whether the active zone sort uses the player's route.
---@return boolean
function RelevanceSort.IsActive()
    return Questie.db.profile.trackerZoneSort == "relevance"
end

---Whether distant quests can be summarized under the active profile.
---@return boolean
function RelevanceSort.SummarizesDistantQuests()
    return RelevanceSort.IsActive() and Questie.db.profile.trackerSummarizeDistantQuests
end

---Keep the tracker's callbacks for the session, even if another sort is selected at login.
---@param queueUpdate fun() Request a layout after travel or when the continent's borders finish loading.
---@param scrollToTop fun() Reset scrolling before a travel event requests a new relevance sort.
function RelevanceSort.Initialize(queueUpdate, scrollToTop)
    -- The player can switch sorts while the continent builds over several frames.
    onBordersReady = function()
        if RelevanceSort.IsActive() then queueUpdate() end
    end

    local function _EnterZone()
        acceptedHere = {}
        hasSortedInZone = false
        DistantQuestSummary.CloseAll()
    end

    local function _OnHistoryChanged()
        if RelevanceSort.IsActive() then
            scrollToTop()
            queueUpdate()
        end
    end

    ZoneHistory.Initialize(_EnterZone, _OnHistoryChanged)
end

---Record the acceptance even while another sort is selected. Journey can receive it later, once objectives load.
---@param questId QuestId
function RelevanceSort.OnQuestAccepted(questId)
    acceptedHere[questId] = true
end

---@param quest TrackerQuest
---@return number progress
local function _GetProgress(quest)
    local progress = 0
    for _, objective in ipairs(quest.Objectives) do
        progress = progress + (objective.Collected or 0) + (objective.Completed and 1 or 0)
    end
    return progress
end

---Keep newly accepted, focused and timed quests visible, and remember unexpected progress until the tier changes.
---@param quest TrackerQuest
---@param tier QuestTier
---@return RelevanceQuestState
local function _ObserveQuest(quest, tier)
    local questId = quest.Id
    local progress = _GetProgress(quest)
    local state = questStates[questId]
    if not state then
        -- Some quests join the log without QUEST_ACCEPTED. Only infer an acceptance if we saw the log in this zone.
        if hasSortedInZone then acceptedHere[questId] = true end
        state = {}
        questStates[questId] = state
    elseif state.tier ~= tier then
        state.hasProgressed = nil
    elseif progress > state.progress and tier == "far" and not state.isKeptInView then
        -- Progress here suggests the location data missed a target. Trust the player's progress until the tier changes.
        state.hasProgressed = true
    end
    state.tier = tier
    state.progress = progress
    state.isCollapsed = TrackerCollapse.IsQuestCollapsed(questId) or TrackerCollapse.ShouldAutoCollapse(quest)
    state.isKeptInView = tier == "far" and (quest.trackTimedQuest or Questie.db.char.TrackerFocus == questId
        or acceptedHere[questId] or state.hasProgressed) == true
    return state
end

---@class RelevanceRank
---@field isOwn boolean The group of the player's zone.
---@field isCategory boolean No shown quest has a zone header.
---@field score number Sum of the shown quests' scores.
---@field hereScore number Specific work in the player's zone.
---@field justLeftScore number Specific work in the zone the player stayed in last.
---@field hasQuestNotFar boolean At least one quest is nearby or unplaced. Used to decide whether to split the group.
---@field hasQuestInView boolean Also counts distant quests kept visible. Used to rank groups independently of clicks.
---@field yards number? Distance from zone entry to the nearest work on this continent, only for distant groups.

---Only shown quests contribute to a group's score. Observe hidden quests as well so that tracking
---one again does not count as a new acceptance.
---@param groups QuestGroup[]
---@param questDetails table<QuestId, QuestSortDetails>
---@param zoneId AreaId?
---@param recentZoneIds AreaId[]
---@return table<string, RelevanceRank> ranks By group name, valid for this layout only.
local function _RateGroups(groups, questDetails, zoneId, recentZoneIds)
    local ownName = zoneId and ZoneDB.GetZoneName(zoneId)
    ---@type table<string, RelevanceRank>
    local ranks = {}
    for _, group in ipairs(groups) do
        ranks[group.name] = {
            isOwn = group.name == ownName, isCategory = true, score = 0, hereScore = 0, justLeftScore = 0,
            hasQuestNotFar = false, hasQuestInView = false,
        }
    end

    -- Keep observing progress with summaries off so switching them back on preserves the same exceptions.
    for _, details in pairs(questDetails) do
        local quest = details.quest
        local tier, score, hereScore, justLeftScore = QuestRelevance.Rate(quest, zoneId, recentZoneIds)
        local state = _ObserveQuest(quest, tier)
        if details.isShown then
            local rank = ranks[details.zoneName]
            rank.score = rank.score + score
            rank.hereScore = rank.hereScore + hereScore
            rank.justLeftScore = rank.justLeftScore + justLeftScore
            if (quest.zoneOrSort or 0) > 0 then
                rank.isCategory = false
            end
            if tier ~= "far" then
                rank.hasQuestNotFar = true
            end
            if tier ~= "far" or state.isKeptInView then
                rank.hasQuestInView = true
            end
        end
    end

    -- A quest can be accepted again after it leaves the log.
    for questId in pairs(questStates) do
        if not questDetails[questId] then
            questStates[questId] = nil
        end
    end
    hasSortedInZone = true
    return ranks
end

-- Group priority, in display order.
local OWN_ZONE, NEARBY, CATEGORY, DISTANT = 1, 2, 3, 4

---Categories with nearby work compete with zones. The remaining categories come before distant zones and dungeons.
---@param groupState RelevanceRank
---@return number section
local function _GetSection(groupState)
    if groupState.isOwn then
        return OWN_ZONE
    elseif groupState.score > 0 then
        return NEARBY
    end
    return groupState.isCategory and CATEGORY or DISTANT
end

---Measure from zone entry so walking around the zone cannot reorder distant groups.
---@param group QuestGroup
---@param questDetails table<QuestId, QuestSortDetails>
---@param enteredAt WorldPosition
---@return number? yards Nil without a target on the player's continent.
local function _GetYardsFromEntry(group, questDetails, enteredAt)
    local nearest
    for _, questId in ipairs(group.questIds) do
        local quest = questDetails[questId].quest
        local spawn, zoneId, _, yards = DistanceUtils.GetNearestSpawnForQuest(quest, enteredAt)
        -- DistanceUtils puts a target on another continent behind all others with a made-up distance.
        local onContinent = spawn and select(3, HBD:GetWorldCoordinatesFromZone(spawn[1] / 100, spawn[2] / 100,
            ZoneDB:GetUiMapIdByAreaId(zoneId))) == enteredAt.instance
        if onContinent and ((not nearest) or yards < nearest) then
            nearest = yards
        end
    end
    return nearest
end

---@param groups QuestGroup[]
---@param ranks table<string, RelevanceRank>
local function _OrderGroups(groups, ranks)
    ---@param a QuestGroup
    ---@param b QuestGroup
    table.sort(groups, function(a, b)
        local stateA, stateB = ranks[a.name], ranks[b.name]
        local sectionA, sectionB = _GetSection(stateA), _GetSection(stateB)
        if sectionA ~= sectionB then
            return sectionA < sectionB
        end

        if sectionA == NEARBY then
            -- Prefer specific work here, then in the zone just left, before comparing the total scores.
            if stateA.hereScore ~= stateB.hereScore then
                return stateA.hereScore > stateB.hereScore
            end
            -- When both groups offer the same work here, putting the smaller one first helps both fit on screen.
            if stateA.hereScore > 0 and #a.questIds ~= #b.questIds then
                return #a.questIds < #b.questIds
            end
            if stateA.justLeftScore ~= stateB.justLeftScore then
                return stateA.justLeftScore > stateB.justLeftScore
            end
            if stateA.score ~= stateB.score then
                return stateA.score > stateB.score
            end
        elseif (sectionA == CATEGORY or sectionA == DISTANT) and stateA.hasQuestInView ~= stateB.hasQuestInView then
            return stateA.hasQuestInView
        end
        local yardsA, yardsB = stateA.yards, stateB.yards
        if yardsA ~= yardsB then
            -- Only distant groups have distances. Targets on the player's continent come first.
            if not yardsA then
                return false
            elseif not yardsB then
                return true
            end
            return yardsA < yardsB
        end
        return a.name < b.name
    end)
end

---Put collapsed quests last on each side of the bar, keeping the chosen sort within each set.
---@param sort QuestSortDefinition?
---@param questDetails table<QuestId, QuestSortDetails>
---@return (fun(questIdA: QuestId, questIdB: QuestId): boolean)? compare Nil when the saved sort is unknown.
local function _GetQuestIdComparison(sort, questDetails)
    if not sort then return nil end
    ---@param questIdA QuestId
    ---@param questIdB QuestId
    return function(questIdA, questIdB)
        local a, b = questStates[questIdA], questStates[questIdB]
        if a.isCollapsed ~= b.isCollapsed then
            return b.isCollapsed
        end
        return sort.compare(questDetails[questIdA], questDetails[questIdB])
    end
end

---Move distant quests to the end of their group. Compact the front list in place, keeping the original order.
---@param group QuestGroup
local function _SeparateDistantQuests(group)
    local front = group.questIds
    local count = 0
    for _, questId in ipairs(front) do
        local state = questStates[questId]
        if state.tier == "far" and not state.isKeptInView then
            if not group.summary then
                group.summary = DistantQuestSummary.Create(group.name)
            end
            local distant = group.summary.questIds
            distant[#distant + 1] = questId
        else
            count = count + 1
            front[count] = questId
        end
    end
    for i = count + 1, #front do
        front[i] = nil
    end
end

---Observe the quest log and order the groups and their quests in place. Rank whole groups before splitting them
---so toggling summaries or opening a bar cannot move a header.
---@param groups QuestGroup[] Each group starts with all shown quests in questIds.
---@param questDetails table<QuestId, QuestSortDetails> Includes hidden quests for acceptance and progress tracking.
---@param questSort QuestSortDefinition? Already prepared for the shown quests.
function RelevanceSort.Arrange(groups, questDetails, questSort)
    local zoneId, recentZoneIds, enteredAt = ZoneHistory.GetForSort()
    -- Until the borders are known no outdoor quest is called far. Redraw once the continent is ready.
    if zoneId ~= bordersRequestedForZoneId then
        bordersRequestedForZoneId = zoneId
        ZoneAdjacency.BuildPlayerContinent(onBordersReady)
    end

    -- Rank the intact groups. Only distant groups need a distance from the entry point.
    local ranks = _RateGroups(groups, questDetails, zoneId, recentZoneIds)
    if enteredAt then
        for _, group in ipairs(groups) do
            local rank = ranks[group.name]
            if _GetSection(rank) == DISTANT then
                rank.yards = _GetYardsFromEntry(group, questDetails, enteredAt)
            end
        end
    end
    _OrderGroups(groups, ranks)

    -- Without summaries, the selected quest order applies to the whole group.
    local summarize = RelevanceSort.SummarizesDistantQuests()
    local compare = _GetQuestIdComparison(questSort, questDetails)
    local compareDistant = compare
    if summarize and Questie.db.profile.trackerDistantQuestOrder ~= "questSort" then
        compareDistant = _GetQuestIdComparison(QuestSort.Get("level", false), questDetails)
    end

    for _, group in ipairs(groups) do
        local rank = ranks[group.name]
        -- A group with only distant quests can stay open below nearby work without pushing it off screen.
        -- The player's own zone is pinned first, so it gets a bar even when all its quests lead elsewhere.
        if summarize and (rank.isOwn or rank.hasQuestNotFar) then
            _SeparateDistantQuests(group)
        end
        if compare then
            table.sort(group.questIds, compare)
        end
        if group.summary and compareDistant and #group.summary.questIds > 1 then
            table.sort(group.summary.questIds, compareDistant)
        end
    end
end
