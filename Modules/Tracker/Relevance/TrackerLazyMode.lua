-- The tracker's lazy mode: the zone the player is in comes first, then the groups with work nearby, and the groups
-- with nothing nearby last. Nothing is folded away and nothing is untracked: collapsing is left to the player's clicks,
-- saved as without the mode. One variant moves the quests far away behind a bar at the end of their group, which
-- counts them until it is opened, in groups that also have a quest above the bar.
--
-- The player's zone is taken over at zone borders, on landing and on resurrection, never while walking, so the
-- list stays still inside a zone. What the mode decides is recomputed with every tracker update and never saved.
-- Where the player has been is saved per character, so a reload or a relog does not forget the zones they came from.
-- A trip (a flight, or a loading screen that moves the player: hearthstone, teleport, portal, summon, boat, zeppelin)
-- forgets them.
-- Groups with nothing nearby are listed by how far their nearest target is from where the player entered their zone,
-- so they change places with the zone and with the quests, not while the player moves inside it
-- (LAZY_TRACKER.md, "Far groups: by name, borders or yards").
---@class TrackerLazyMode
local TrackerLazyMode = QuestieLoader:CreateModule("TrackerLazyMode")

---@type QuestRelevance
local QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
---@type ZoneAdjacency
local ZoneAdjacency = QuestieLoader:ImportModule("ZoneAdjacency")
---@type TrackerCollapse
local TrackerCollapse = QuestieLoader:ImportModule("TrackerCollapse")
---@type TrackerUtils
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
---@type TrackerQuestFrame
local TrackerQuestFrame = QuestieLoader:ImportModule("TrackerQuestFrame")
---@type QuestieTracker
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type QuestieCombatQueue
local QuestieCombatQueue = QuestieLoader:ImportModule("QuestieCombatQueue")
---@type HBD
local HBD = QuestieLoader:ImportModule("HBD")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")
---@type QuestSort
local QuestSort = QuestieLoader:ImportModule("QuestSort")

-- The lazy zone sorts, offered side by side while we test them. Both list groups with specific work in the player's
-- zone first, by that work, then groups with specific work in the zone the player just left, and the others by one
-- score, with the zones the player was in before counting as nearby. An item from many zones places its quest in all
-- of them, weighed down by their number, instead of leaving it without a location (LAZY_TRACKER.md, "Work here first,
-- and no 'anywhere' cutoff"). Neither folds anything away: with a good order the quests of the player's zone and the
-- next groups fit on screen, and folding left the tracker half empty in a zone with little to do (LAZY_TRACKER.md,
-- "Do we need collapsing with good sorting?").
-- "lazyScoreOpen" shows every quest; "lazyScoreBar" puts the quests far away behind a bar, so one quest next door can
-- lift its group without the rest of the group coming along (LAZY_TRACKER.md, "Quests behind a bar"). A group with
-- only far quests sits low and pushes nothing down, so it shows them all.
-- The variants removed on 2026-12-03 ("lazy", "lazyNearOnly", "lazyScore", which folded quests away) live on in the
-- tracker lab, to compare against.
---@class LazyVariant
---@field hidesFarBehindBar boolean? Quests far away are listed behind a bar that counts them, in groups that also
---have a quest above the bar.

---@type table<string, LazyVariant>
local VARIANTS = {
    lazyScoreOpen = {},
    lazyScoreBar = {hidesFarBehindBar = true},
}

-- A stay shorter than this does not make a zone one the player was in: walking through, or a loading screen.
local MIN_STAY_SECONDS = 90
-- After a longer break the zones of the time before are no help: the player has lost that thread as well.
local FORGET_ZONES_AFTER_SECONDS = 30 * 60
-- A loading screen that moves the player less than this leaves them where they were: no trip. A hearthstone close
-- to its inn shows no loading screen at all, and is no trip either.
local MIN_TRIP_YARDS = 300
-- How many earlier zones are remembered.
local MAX_RECENT_ZONES = 4

---@class LazyQuestState
---@field tier QuestTier
---@field progress number Sum of what the objectives have collected, to notice progress between two updates.
---@field isAcceptedInZone boolean? Accepted since the player entered the zone; kept in view until they leave it.
---@field hasProgressed boolean? Progressed while far and out of view, so its location data is wrong or incomplete;
---kept in view until its tier changes.
---@field isKeptInView boolean Far, yet kept in view: timed, focused, accepted in this zone or progressed. Such a
---quest stays in front of the bar, and lifts its group among the groups with nothing nearby.

---@class LazyGroupState
---@field isOwn boolean The group of the player's zone.
---@field isCategory boolean No quest of the group is listed under a zone, as for a class or a profession.
---@field score number Sum of the shown quests' scores (QuestRelevance.Rate).
---@field hereScore number Sum of the shown quests' specific work in the player's zone (QuestRelevance.Rate).
---@field justLeftScore number The same for the zone the player stayed in last.
---@field hasQuestNotFar boolean A shown quest has work that is not far, so a bar can separate the far ones from it.
---@field hasQuestInView boolean A shown quest is not far, or is kept in view.
---@field quests TrackerQuest[] The shown quests, to measure how far the group is.

-- Where the player has been, as saved for the character in Questie.db.char.trackerLazyZones.
---@class LazyZoneMemory
---@field zoneId AreaId? The zone the mode took over last.
---@field takenAt number? When the player entered that zone, in GetServerTime() seconds.
---@field recentZoneIds AreaId[]? The zones the player stayed in before it, most recent first.
---@field enteredAt WorldPosition? Where the player entered that zone.
---@field seenAt number? When the mode last ran, in GetServerTime() seconds, to forget it all after a longer break.

---@type AreaId?
local playerZoneId
-- The zones the player stayed in before the current one, most recent first.
---@type AreaId[]
local recentZoneIds = {}
-- When the current zone was taken over, in GetServerTime() seconds, which go on over a reload and a relog.
local zoneTakenAt = 0
-- Where the player entered the current zone: at its border, where a flight landed or a trip arrived. In a dungeon,
-- where they left the world map for it. Nil while no position could be read; then the first one that can be read
-- stands in for it (Evaluate).
---@type WorldPosition?
local enteredAt
-- Where the player stood on the world map when the last loading screen started, as at the door of a dungeon.
---@type WorldPosition?
local lastWorldPosition
-- The saved zones are read once, at the first look at the player's zone after loading.
local hasRestoredZones = false
-- A flight is under way, or a loading screen moved the player: the next zone taken over is where they arrive.
local isOnTrip = false
-- Where the player stood when a loading screen started, to tell a trip from a loading screen that moves no one.
---@type {x: number?, y: number?, instance: number?, isInInstance: boolean}?
local loadingScreenStart
-- A zone change was held back by a flight or by death, or the zone could not be read. The next evaluation tries
-- again, in case the event that should follow does not come or comes too early.
local isZoneCheckPending = false
-- The zone for which the borders of the continent were last requested.
---@type AreaId?
local bordersRequestedForZoneId
-- A quest that appears after the first evaluation was just accepted. Before it, every quest would look new.
local hasEvaluated = false
---@type table<QuestId, LazyQuestState>
local questStates = {}
---@type table<string, LazyGroupState>
local groupStates = {}
-- The groups whose bar the player opened in this zone.
---@type table<string, true>
local openBarGroupNames = {}

local function _RequestTrackerUpdate()
    QuestieCombatQueue:Queue(function()
        QuestieTracker:Update()
    end)
end

---@param zoneId AreaId?
---@return string? groupName The header under which the tracker lists the quests of that zone.
local function _GetGroupName(zoneId)
    return zoneId and TrackerUtils:GetZoneNameByID(zoneId)
end

---@return WorldPosition? position Nil where it cannot be read, as in a dungeon.
local function _GetPlayerPosition()
    local x, y, instance = HBD:GetPlayerWorldPosition()
    return x and {x = x, y = y, instance = instance} or nil
end

---Whether the zone lies on the world map, where the places of quests are. A dungeon is a map of its own, and so is
---the Deeprun Tram, which ZoneDB lists among the dungeons: a position there cannot be compared with those places.
---@param zoneId AreaId?
---@return boolean
local function _IsOnWorldMap(zoneId)
    return zoneId ~= nil and (not ZoneDB.IsDungeonZone(zoneId))
end

---Continues where the player was before the UI was loaded, unless that was a longer break ago.
local function _RestoreZones()
    hasRestoredZones = true
    ---@type LazyZoneMemory
    local memory = Questie.db.char.trackerLazyZones
    if (not memory.zoneId) or GetServerTime() - (memory.seenAt or 0) > FORGET_ZONES_AFTER_SECONDS then
        return
    end

    playerZoneId, zoneTakenAt = memory.zoneId, memory.takenAt
    recentZoneIds = {unpack(memory.recentZoneIds)}
    enteredAt = memory.enteredAt
end

local function _SaveZones()
    ---@type LazyZoneMemory
    local memory = Questie.db.char.trackerLazyZones
    memory.zoneId, memory.takenAt = playerZoneId, zoneTakenAt
    memory.recentZoneIds = {unpack(recentZoneIds)}
    memory.enteredAt = enteredAt
    memory.seenAt = GetServerTime()
end

---Takes over the zone the player is in.
---A flight crosses zones the player has no business in, and a corpse run should keep the quests of the place of
---death open, so neither changes the zone. After a reload during a flight, the zone is the one saved before it.
---Arriving from a trip forgets the zones the player was in before, also when they arrive in the same zone.
---@return boolean changed The zone, or after a trip the zones the player was in before.
local function _TakePlayerZone()
    if not hasRestoredZones then
        _RestoreZones()
    end

    if UnitOnTaxi("player") then
        isOnTrip = true
        isZoneCheckPending = true
        return false
    elseif UnitIsDeadOrGhost("player") then
        isZoneCheckPending = true
        return false
    end

    -- ZoneDB raises an error for a map it does not know. That must not stop the tracker from drawing.
    local found, zoneId = pcall(QuestiePlayer.GetCurrentZoneId, QuestiePlayer)
    if (not found) or (not zoneId) then
        Questie.Debug(Questie.DEBUG_CRITICAL, "[TrackerLazyMode] The player's zone is unknown", zoneId)
        isZoneCheckPending = true
        return false
    end
    isZoneCheckPending = false

    -- A sub-area with a name of its own, like Blackrock Mountain, belongs to its zone.
    zoneId = ZoneDB:GetParentZoneId(zoneId) or zoneId
    local arrivesFromTrip = isOnTrip
    isOnTrip = false
    if zoneId == playerZoneId and (not arrivesFromTrip) then
        return false
    end

    if arrivesFromTrip then
        -- A trip is a change of place: the zones before it are no help where the player arrives
        -- (LAZY_TRACKER.md, "Should a flight cut the zones you came from?").
        recentZoneIds = {}
    elseif playerZoneId and GetServerTime() - zoneTakenAt >= MIN_STAY_SECONDS then
        -- The zone left becomes a recent one, unless the player only passed through.
        for index = #recentZoneIds, 1, -1 do
            if recentZoneIds[index] == playerZoneId or recentZoneIds[index] == zoneId then
                table.remove(recentZoneIds, index)
            end
        end
        table.insert(recentZoneIds, 1, playerZoneId)
        recentZoneIds[MAX_RECENT_ZONES + 1] = nil
    end
    -- Also after a trip into the same zone, so that a zone change the client reports a moment after the arrival does
    -- not make the zone before the trip a recent one: that stay is too short.
    zoneTakenAt = GetServerTime()
    if _IsOnWorldMap(zoneId) then
        enteredAt = _GetPlayerPosition()
    else
        enteredAt = lastWorldPosition
    end

    if zoneId == playerZoneId then
        _SaveZones()
        return true
    end
    playerZoneId = zoneId
    _SaveZones()
    for _, questState in pairs(questStates) do
        questState.isAcceptedInZone = nil
    end
    openBarGroupNames = {}
    return true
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

---@return boolean
function TrackerLazyMode.IsActive()
    return VARIANTS[Questie.db.profile.trackerZoneSort] ~= nil
end

---Whether lazy mode lists the far quests of a group behind a bar.
---@return boolean
function TrackerLazyMode.HidesFarBehindBar()
    local variant = VARIANTS[Questie.db.profile.trackerZoneSort]
    return variant ~= nil and variant.hidesFarBehindBar == true
end

---@return LazyVariant
local function _Variant()
    return VARIANTS[Questie.db.profile.trackerZoneSort] or VARIANTS.lazyScoreOpen
end

---Call when the player may have entered another zone: at a zone border, after a flight and on resurrection.
---The zone is followed while the mode is not chosen as well, so it is right the moment the mode is switched on.
function TrackerLazyMode.UpdatePlayerZone()
    if (not _TakePlayerZone()) or (not TrackerLazyMode.IsActive()) then
        return
    end

    -- The groups change places, so what the player had scrolled to is somewhere else now.
    local questFrame = TrackerQuestFrame.questFrame
    if questFrame then
        questFrame.ScrollFrame:SetVerticalScroll(0)
    end
    _RequestTrackerUpdate()
end

---Call when a loading screen starts. Remembers where the player stood, unless they are dead or a ghost: releasing
---the spirit to a graveyard shows a loading screen too, and is no trip. On the world map, that is also where the
---distances are measured from in a dungeon the loading screen leads into.
function TrackerLazyMode.OnLoadingScreenStarted()
    if UnitIsDeadOrGhost("player") then
        loadingScreenStart = nil
        return
    end
    local x, y, instance = HBD:GetPlayerWorldPosition()
    loadingScreenStart = {x = x, y = y, instance = instance, isInInstance = (IsInInstance())}
    if x and _IsOnWorldMap(playerZoneId) then
        lastWorldPosition = {x = x, y = y, instance = instance}
    end
end

---Call when a loading screen ends. When it moved the player, by a hearthstone, teleport, portal, summon, boat or
---zeppelin, the zones the player was in before are forgotten. Not when it led into or out of a dungeon, or left the
---player where they stood. Logging in and reloading start no trip: the UI that would see the start is not running.
function TrackerLazyMode.OnLoadingScreenEnded()
    local start = loadingScreenStart
    loadingScreenStart = nil
    if (not start) or start.isInInstance or IsInInstance() then
        return
    end

    local x, y, instance = HBD:GetPlayerWorldPosition()
    if not (start.x and x) then
        return
    end
    if instance == start.instance and (x - start.x) ^ 2 + (y - start.y) ^ 2 < MIN_TRIP_YARDS ^ 2 then
        return
    end
    isOnTrip = true
    TrackerLazyMode.UpdatePlayerZone()
end

---Works out what the mode shows for every quest and group. Runs with every tracker update, before sorting and drawing.
---Sets `tier`, `isCollapsed` and `isBehindBar` on the details.
---@param questDetails table<QuestId, QuestSortDetails> With `isShown` set.
function TrackerLazyMode.Evaluate(questDetails)
    if (not playerZoneId) or isZoneCheckPending then
        _TakePlayerZone()
    end
    Questie.db.char.trackerLazyZones.seenAt = GetServerTime()
    -- Without a noted entry point, as in zones saved by an older version or entered where the position could not be
    -- read, where the player stands now stands in for it until the next zone.
    if playerZoneId and (not enteredAt) then
        enteredAt = _GetPlayerPosition()
        if enteredAt then
            _SaveZones()
        end
    end
    -- Until the borders are built no quest is called far; the update afterwards puts them behind the bars.
    if playerZoneId ~= bordersRequestedForZoneId then
        bordersRequestedForZoneId = playerZoneId
        ZoneAdjacency.BuildPlayerContinent(_RequestTrackerUpdate)
    end

    local variant = _Variant()

    -- Quests: tier, and the reasons to keep a far quest in view regardless of it
    for questId, details in pairs(questDetails) do
        local quest = details.quest
        local tier, score, hereScore, justLeftScore = QuestRelevance.Rate(quest, playerZoneId, recentZoneIds, true)
        local progress = _GetProgress(quest)

        local questState = questStates[questId]
        if not questState then
            questState = {isAcceptedInZone = hasEvaluated or nil}
            questStates[questId] = questState
        elseif questState.tier ~= tier then
            questState.hasProgressed = nil
        elseif progress > questState.progress and tier == "far" and (not questState.isKeptInView) then
            questState.hasProgressed = true
        end
        questState.tier = tier
        questState.progress = progress
        questState.isKeptInView = tier == "far" and (quest.trackTimedQuest or Questie.db.char.TrackerFocus == questId
            or questState.isAcceptedInZone or questState.hasProgressed) == true

        details.tier = tier
        details.score = score
        details.hereScore = hereScore
        details.justLeftScore = justLeftScore
        details.isCollapsed = TrackerCollapse.IsQuestCollapsed(questId)
        details.isBehindBar = variant.hidesFarBehindBar == true and tier == "far" and (not questState.isKeptInView)
    end
    for questId in pairs(questStates) do
        if not questDetails[questId] then
            questStates[questId] = nil
        end
    end
    hasEvaluated = true

    -- Groups: counted from the quests the tracker draws
    ---@type table<string, LazyGroupState>
    local newGroupStates = {}
    for questId, details in pairs(questDetails) do
        if details.isShown then
            local groupState = newGroupStates[details.zoneName]
            if not groupState then
                groupState = {
                    isOwn = false, isCategory = true, score = 0, hereScore = 0, justLeftScore = 0,
                    hasQuestNotFar = false, hasQuestInView = false, quests = {},
                }
                newGroupStates[details.zoneName] = groupState
            end
            groupState.quests[#groupState.quests + 1] = details.quest

            groupState.score = groupState.score + details.score
            groupState.hereScore = groupState.hereScore + details.hereScore
            groupState.justLeftScore = groupState.justLeftScore + details.justLeftScore
            if details.tier ~= "far" then
                groupState.hasQuestNotFar = true
            end
            -- What the player clicked does not count, so a click on a quest cannot move its group.
            if details.tier ~= "far" or questStates[questId].isKeptInView then
                groupState.hasQuestInView = true
            end
            if (details.quest.zoneOrSort or 0) > 0 then
                groupState.isCategory = false
            end
        end
    end

    -- A bar separates what matters here from the rest of its group. A group with only far quests has nothing to
    -- separate, is listed low and pushes nothing down, so it shows them all. A far quest kept in view does not count:
    -- progress on one must not hide the others. The group of the player's zone keeps its bar, as it is listed first.
    local ownGroupName = _GetGroupName(playerZoneId)
    for _, details in pairs(questDetails) do
        if details.isBehindBar and details.isShown and details.zoneName ~= ownGroupName
            and (not newGroupStates[details.zoneName].hasQuestNotFar) then
            details.isBehindBar = false
        end
    end

    if ownGroupName and newGroupStates[ownGroupName] then
        newGroupStates[ownGroupName].isOwn = true
    end
    groupStates = newGroupStates
end

---@param groupName string
---@return boolean open The player opened the bar of the group since entering the zone.
function TrackerLazyMode.IsBarOpen(groupName)
    return openBarGroupNames[groupName] == true
end

---@param groupName string
---@param open boolean
function TrackerLazyMode.SetBarOpen(groupName, open)
    openBarGroupNames[groupName] = open or nil
end

---Where a group is listed:
---1. the group of the player's zone,
---2. groups with work nearby: the most specific work in the player's zone first, then in the zone just left, then
---   the highest score,
---3. categories without work nearby, which are never treated as far,
---4. zones and dungeons without work nearby, by how far their nearest target is from where the player entered their
---   zone.
---In parts 3 and 4, groups with a quest in view come before the others.
---@param groupState LazyGroupState? Nil for a group without a shown quest, which is not drawn.
---@return number section
local function _GetSection(groupState)
    if not groupState then
        return 5
    elseif groupState.isOwn then
        return 1
    elseif groupState.score > 0 then
        return 2
    end
    return groupState.isCategory and 3 or 4
end

---Yards from where the player entered their zone to the nearest target of the group's quests: what they still need,
---or whoever they are turned in to.
---@param groupState LazyGroupState
---@return number? yards Nil without a target on the player's continent.
local function _GetYardsFromEntry(groupState)
    local nearest
    for _, quest in ipairs(groupState.quests) do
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

---Orders the groups for the lazy zone sorts. Clicks of the player do not move a group.
---@param groups QuestGroup[]
function TrackerLazyMode.OrderGroups(groups)
    -- Measured for the groups without work nearby only: the others are ordered by their work.
    ---@type table<string, number>
    local yardsByGroupName = {}
    if enteredAt then
        for _, group in ipairs(groups) do
            local groupState = groupStates[group.name]
            if _GetSection(groupState) == 4 then
                yardsByGroupName[group.name] = _GetYardsFromEntry(groupState)
            end
        end
    end

    table.sort(groups, function(a, b)
        local stateA, stateB = groupStates[a.name], groupStates[b.name]
        local sectionA, sectionB = _GetSection(stateA), _GetSection(stateB)
        if sectionA ~= sectionB then
            return sectionA < sectionB
        end

        if sectionA == 2 then
            -- Work the player can do where they stand beats any amount next door or in the zones they came from, and
            -- work in the zone they just left beats the rest: that group stays near the top after a zone change.
            if stateA.hereScore ~= stateB.hereScore then
                return stateA.hereScore > stateB.hereScore
            end
            if stateA.justLeftScore ~= stateB.justLeftScore then
                return stateA.justLeftScore > stateB.justLeftScore
            end
            if stateA.score ~= stateB.score then
                return stateA.score > stateB.score
            end
        elseif (sectionA == 3 or sectionA == 4) and stateA.hasQuestInView ~= stateB.hasQuestInView then
            return stateA.hasQuestInView
        end
        local yardsA, yardsB = yardsByGroupName[a.name], yardsByGroupName[b.name]
        if yardsA ~= yardsB then
            -- Groups without a target on the player's continent last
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

---Arranges the quests inside each group for the lazy zone sorts, once the groups are ordered.
---@param groups QuestGroup[] With every quest still in `questIds`.
---@param questDetails table<QuestId, QuestSortDetails> After Evaluate, and after the quest sort prepared them.
---@param questSort QuestSortDefinition? Nil leaves the quests in front of the bar in no particular order.
function TrackerLazyMode.ArrangeQuests(groups, questDetails, questSort)
    -- Behind the bar the quests have nothing left to do near the player, so their order matters less than keeping the
    -- bar's dots in blocks of one color: by level, unless the player chose the quest sort there too. The level sort
    -- prepares nothing, and the quest sort is already prepared.
    local behindBarSort = questSort
    if Questie.db.profile.trackerLazyBehindBarOrder ~= "questSort" then
        behindBarSort = QuestSort.Get("level", false)
    end

    -- On both sides, quests that show their objectives come first, so the open quests read as one list above the
    -- collapsed ones
    ---@param sort QuestSortDefinition?
    ---@return (fun(questIdA: QuestId, questIdB: QuestId): boolean)? compareQuestIds Nil without a sort
    local function _GetQuestIdComparison(sort)
        if not sort then
            return nil
        end
        return function(questIdA, questIdB)
            local detailsA, detailsB = questDetails[questIdA], questDetails[questIdB]
            if detailsA.isCollapsed ~= detailsB.isCollapsed then
                return detailsB.isCollapsed
            end
            return sort.compare(detailsA, detailsB)
        end
    end
    local compareInFront, compareBehindBar = _GetQuestIdComparison(questSort), _GetQuestIdComparison(behindBarSort)

    for _, group in ipairs(groups) do
        -- Split at the bar, which Evaluate decided, so no order can move a quest across it
        local questIds, questIdsBehindBar = {}, {}
        for _, questId in ipairs(group.questIds) do
            local side = questDetails[questId].isBehindBar and questIdsBehindBar or questIds
            side[#side + 1] = questId
        end
        group.questIds, group.questIdsBehindBar = questIds, questIdsBehindBar

        if compareInFront then
            table.sort(group.questIds, compareInFront)
        end
        if compareBehindBar then
            table.sort(group.questIdsBehindBar, compareBehindBar)
        end
    end
end
