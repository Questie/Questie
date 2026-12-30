---What the Journey shows about a quest.
---@class JourneyQuestDetails
local JourneyQuestDetails = QuestieLoader:CreateModule("JourneyQuestDetails")

-------------------------
--Import modules.
-------------------------
---@type QuestieJourneyUtils
local QuestieJourneyUtils = QuestieLoader:ImportModule("QuestieJourneyUtils")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieReputation
local QuestieReputation = QuestieLoader:ImportModule("QuestieReputation")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type QuestieQuest
local QuestieQuest = QuestieLoader:ImportModule("QuestieQuest")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type ActiveQuests
local ActiveQuests = QuestieLoader:ImportModule("ActiveQuests")
---@type QuestXP
local QuestXP = QuestieLoader:ImportModule("QuestXP")
---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type JourneyDetails
local JourneyDetails = QuestieLoader:ImportModule("JourneyDetails")
---@type JourneyChainDiagram
local JourneyChainDiagram = QuestieLoader:ImportModule("JourneyChainDiagram")
---@type JourneyEntityDetails
local JourneyEntityDetails = QuestieLoader:ImportModule("JourneyEntityDetails")
---@type JourneyNameColors
local JourneyNameColors = QuestieLoader:ImportModule("JourneyNameColors")
---@type JourneyIcon
local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
---@type JourneyLinks
local JourneyLinks = QuestieLoader:ImportModule("JourneyLinks")
---@type JourneyPrerequisites
local JourneyPrerequisites = QuestieLoader:ImportModule("JourneyPrerequisites")
---@type JourneyRawData
local JourneyRawData = QuestieLoader:ImportModule("JourneyRawData")
---@type JourneyWindow
local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
---@type QuestieJourney
local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
---@type JourneyFactions
local JourneyFactions = QuestieLoader:ImportModule("JourneyFactions")
---@type ManualNotes
local ManualNotes = QuestieLoader:ImportModule("ManualNotes")
---@type MapIconFlash
local MapIconFlash = QuestieLoader:ImportModule("MapIconFlash")
---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type DistanceUtils
local DistanceUtils = QuestieLoader:ImportModule("DistanceUtils")

---@param questId QuestId
---@return string|nil
local function GetReputationRewardString(questId)
    if not questId then
        return nil
    end

    local reputationRewards = QuestieReputation.GetReputationReward(questId)
    if not reputationRewards or not next(reputationRewards) then
        return nil
    end

    return QuestieReputation.GetReputationRewardString(reputationRewards)
end

---@param questLevel number
---@param questMinLevel number
---@return number|nil red
---@return number|nil orange
---@return number|string|nil yellow A range like "1-5" for a quest that scales with the player
---@return number|nil green
---@return number|nil gray
local function GetLevelDifficultyRanges(questLevel, questMinLevel)
    local charLevel = UnitLevel("player")
    local red, orange, yellow, green, gray

    -- Gray Level based on level range.
    if (questLevel ~= -1) then
        if Expansions.Current == Expansions.Era then
            -- values observed on wowhead
            if (questLevel <= 4) then
                gray = questLevel + 5
            elseif (questLevel <= 13) then
                gray = questLevel + 6
            elseif (questLevel <= 22) then
                gray = questLevel + 7
            elseif (questLevel <= 31) then
                gray = questLevel + 8
            elseif (questLevel <= 40) then
                gray = questLevel + 9
            elseif (questLevel <= 49) then
                gray = questLevel + 10
            elseif (questLevel <= 58) then
                gray = questLevel + 11
            else
                gray = questLevel + 12
            end
        else
            -- values observed on TBC and MoP. Assuming Wotlk follows same values.
            -- GetQuestGreenRange() returns 8 from 40-90
            if (questLevel <= 4) then
                gray = questLevel + 5
            elseif (questLevel <= 13) then
                gray = questLevel + 6
            elseif (questLevel <= 22) then
                gray = questLevel + 7
            elseif (questLevel <= 31) then
                gray = questLevel + 8
            else
                gray = questLevel + 9
            end
        end
    end

    -- Calculate Base Values
    if questLevel == -1 then
        questLevel = (questMinLevel <= charLevel and charLevel) or (questMinLevel > charLevel and questMinLevel)
        if questMinLevel == questLevel then
            yellow = questLevel
        elseif questMinLevel ~= questLevel then
            yellow = questMinLevel .. "-" .. questLevel
        end
    else
        red = questMinLevel
        orange = questLevel - 4
        yellow = questLevel - 2
        green = questLevel + 3

        -- Double check for negative values
        if yellow <= 0 or yellow < questMinLevel then
            yellow = questMinLevel
        end

        if orange and orange < questMinLevel then
            orange = questMinLevel
        end

        if orange == yellow then
            orange = nil
        end

        if red and (red == orange or not orange) then
            red = nil
        end

        if green and green < questMinLevel then
            green = questMinLevel
        end

        if gray and gray < questMinLevel then
            gray = questMinLevel
        end

    end

    return red, orange, yellow, green, gray
end

---@param questLevel number
---@param questMinLevel number
---@return string
local function GetDifficultyString(questLevel, questMinLevel)
    local red, orange, yellow, green, gray = GetLevelDifficultyRanges(questLevel, questMinLevel)
    local diffStr = ''

    if red then
        diffStr = diffStr .. "|cFFFF1A1A[".. red .."]|r "
    end

    if orange then
        diffStr = diffStr .. "|cFFFF8040[".. orange .."]|r "
    end

    diffStr = diffStr .. "|cFFFFFF00[".. yellow .."]|r "

    if green then
        diffStr = diffStr .. "|cFF40C040[".. green .."]|r "
    end

    if gray then
        diffStr = diffStr .. "|cFFC0C0C0[".. gray .."]|r "
    end

    return Questie:Colorize(l10n('Difficulty Range: %s', diffStr), JourneyDetails.LABEL_COLOR)
end

---@param quest Quest
---@return string[] professions
local function _GetRequiredProfessions(quest)
    local requiredSkill = QuestieDB.QueryQuestSingle(quest.Id, "requiredSkill")
    local requiredSpecialization = QuestieDB.QueryQuestSingle(quest.Id, "requiredSpecialization")
    local requiredRanks = QuestieDB.QueryQuestSingle(quest.Id, "requiredRanks")
    local professions = {}

    if requiredSkill and requiredSkill[1] and QuestieProfessions:GetProfessionName(requiredSkill[1]) then
        local specializationName = requiredSpecialization and QuestieProfessions:GetSpecializationName(requiredSpecialization)
        local entry = l10n(specializationName or QuestieProfessions:GetProfessionName(requiredSkill[1]))
        if requiredSkill[2] and requiredSkill[2] >= 1 then
            entry = entry .. " " .. l10n("(") .. requiredSkill[2] .. l10n(")")
        end
        table.insert(professions, entry)
    end

    for _, requiredRank in ipairs(requiredRanks or {}) do
        local professionName = QuestieProfessions:GetProfessionName(requiredRank[1])
        if professionName then
            local rankName = QuestieProfessions:GetRankName(math.abs(requiredRank[2]))
            local entry = l10n(professionName)
            if rankName then
                entry = entry .. " " .. l10n("(") .. l10n(rankName) .. l10n(")")
            end
            if requiredRank[2] < 0 then
                entry = l10n("Not") .. " " .. entry
            end
            table.insert(professions, entry)
        end
    end

    return professions
end

---@param questId QuestId
---@return QuestId[]
local function _GetNextInChain(questId)
    local questIds, visited = {}, {}

    local function GetNext(questId)
        local nextId = QuestieDB.GetNextQuestInChain(questId)
        if not nextId or nextId == 0 then
            nextId = QuestieDB.QueryQuestSingle(questId, "breadcrumbForQuestId")
        end
        return nextId
    end

    local nextId = GetNext(questId)
    -- Ends before a quest that isn't in the database, which couldn't be shown or opened
    while nextId and nextId > 0 and not visited[nextId] and not QuestieCorrections.hiddenQuests[nextId]
        and QuestieDB.QuestPointers[nextId] do
        visited[nextId] = true
        table.insert(questIds, nextId)
        nextId = GetNext(nextId)
    end
    return questIds
end

---@param questId QuestId
---@return QuestId[] questIds Those before the quest that lead to it, first one first
local function _GetPreviousInChain(questId)
    local questIds, visited = {}, {[questId] = true}
    while #questIds < 30 do
        local previousId = JourneyQuestCategories.ChoosePrerequisite(JourneyPrerequisites.GetOneOf(questId))
        if not previousId or visited[previousId] then
            break
        end
        visited[previousId] = true
        table.insert(questIds, 1, previousId)
        questId = previousId
    end
    return questIds
end

---Boxes use their own borders and icons. Only look up quest status when the player hovers a box.
---@param questId QuestId
---@return JourneyDetails.Row
local function _GetDiagramStep(questId)
    return {
        type = "step",
        text = QuestieLib:GetColoredQuestName(questId, true, false, Questie.db.profile.showQuestIDs.journey),
        onClick = function()
            if JourneyWindow.IsShown() or QuestieJourney.OpenTab("quests") then
                JourneyChainDiagram.Hide()
                JourneyWindow.OpenLink("quest", questId)
            end
        end,
        showTooltip = function() JourneyLinks.FillTooltip("quest", questId, nil, false) end,
    }
end

---@param questId QuestId
---@param isCurrent boolean?
---@return JourneyDetails.Row
local function _GetStep(questId, isCurrent)
    local category = JourneyQuestCategories.Get(questId)
    local row = {
        type = "step",
        text = QuestieLib:GetColoredQuestName(questId, true, false, Questie.db.profile.showQuestIDs.journey),
        trailingIcon = JourneyQuestCategories.GetIcon(questId, category),
        isCurrent = isCurrent,
    }
    if isCurrent then
        row.tag = l10n("this quest")
        return row
    end
    return JourneyLinks.Link(row, "quest", questId)
end

local function _OpenChainDiagram(questId, anchor, previous, following)
    if JourneyChainDiagram.CanShow(questId) then
        JourneyChainDiagram.Show(
            questId, previous or _GetPreviousInChain(questId), following or _GetNextInChain(questId),
            _GetDiagramStep, _OpenChainDiagram, anchor
        )
    end
end

---@param questId QuestId
---@param previous QuestId[]?
---@param following QuestId[]?
function JourneyQuestDetails.OpenChainDiagram(questId, previous, following)
    _OpenChainDiagram(questId, nil, previous, following)
end

---@class JourneyPerson
---@field kind ManualNoteKind
---@field entity NPC|Object
---@field starts boolean?
---@field ends boolean?

---@param quest Quest
---@return JourneyPerson[]
local function _GetPeople(quest)
    local people, peopleByKey = {}, {}
    local function Add(kind, ids, role)
        for _, id in ipairs(ids or {}) do
            local entity
            if kind == "npc" then entity = QuestieDB:GetNPC(id) else entity = QuestieDB:GetObject(id) end
            local key = kind .. id
            if entity and not peopleByKey[key] then
                peopleByKey[key] = {kind = kind, entity = entity}
                table.insert(people, peopleByKey[key])
            end
            if entity then peopleByKey[key][role] = true end
        end
    end
    local starts, finisher = quest.Starts or {}, quest.Finisher or {}
    Add("npc", starts.NPC, "starts")
    Add("object", starts.GameObject, "starts")
    Add("npc", finisher.NPC, "ends")
    Add("object", finisher.GameObject, "ends")
    return people
end

---What an NPC has above the head when the quest starts or ends there.
---@param quest Quest
---@param starts boolean?
---@param ends boolean?
---@return JourneyIcon.Icon[] badges
---@return string state Differs when the badges do
local function _GetBadges(quest, starts, ends)
    local badges = {}
    local startIcon, endIcon = JourneyQuestCategories.GetStartIcon(quest.Id), JourneyQuestCategories.GetCompleteIcon(quest.Id)
    if starts then
        table.insert(badges, startIcon)
    end
    if ends and not (starts and startIcon == endIcon) then -- The same for a quest that is only handed in
        table.insert(badges, endIcon)
    end
    return badges, table.concat({tostring(starts), tostring(ends), startIcon, endIcon}, " ")
end

---@param person JourneyPerson
---@return string
local function _GetRole(person)
    if person.starts and person.ends then
        return l10n("Starts and ends this quest")
    end
    return person.starts and l10n("Starts this quest") or l10n("Ends this quest")
end

---@param rows JourneyDetails.Row[]
---@param caption string Is translated here
---@param questIds QuestId[]
local function _AddOthers(rows, caption, questIds)
    if #questIds == 0 then
        return
    end
    table.insert(rows, {type = "text", text = Questie:Colorize(l10n(caption), "gray"), font = "GameFontHighlightSmall"})
    for _, questId in ipairs(questIds) do
        table.insert(rows, _GetStep(questId))
    end
end

---@param rows JourneyDetails.Row[]
---@param person JourneyPerson
---@param quest Quest
local function _AddPerson(rows, person, quest)
    local place, showOnMap = JourneyEntityDetails.GetPlace(person.kind, person.entity)
    local row = {
        type = "entity",
        npcId = person.kind == "npc" and person.entity.id or nil,
        title = person.kind == "npc" and JourneyNameColors.Npc(person.entity.id, person.entity.name) or JourneyNameColors.Object(person.entity.name),
        text = Questie:Colorize(_GetRole(person), "gray") .. (place and "\n" .. place or ""),
    }
    row.badges, row.state = _GetBadges(quest, person.starts, person.ends)
    if showOnMap then
        row.action = {tooltip = l10n("Show on Map"), isOn = true, onClick = showOnMap}
    end
    table.insert(rows, JourneyLinks.Link(row, person.kind, person.entity.id))

    -- Others worth a visit at the same place: those to take where this quest is taken, and to turn in where it is turned in
    local available, inLog = {}, {}
    for _, questId in pairs(person.starts and person.entity.questStarts or {}) do
        local category = questId ~= quest.Id and QuestieDB.QuestPointers[questId] and JourneyQuestCategories.Get(questId)
        if category == "available" or category == "repeatable" then
            table.insert(available, questId)
        end
    end
    for _, questId in pairs(person.ends and person.entity.questEnds or {}) do
        if questId ~= quest.Id and QuestieDB.QuestPointers[questId] and JourneyQuestCategories.Get(questId) == "log" then
            table.insert(inLog, questId)
        end
    end
    _AddOthers(rows, "Also available there", available)
    -- Without progress: whether a quest is done can't always be told from its objectives
    _AddOthers(rows, "Also turned in there", inLog)
end


---The way to who to go to next: one who ends a quest in the log, else one who starts it, and of those the first that can be
---found. Anyone, when nobody has that role.
---@param people JourneyPerson[]
---@param category JourneyQuestCategory?
---@return fun()? showOnMap
---@return fun()? setTomTomTarget
local function _GetWayToTarget(people, category)
    local role = category == "log" and "ends" or "starts"
    local candidates = {}
    for _, person in ipairs(people) do
        if person[role] then table.insert(candidates, person) end
    end
    for _, person in ipairs(#candidates > 0 and candidates or people) do
        local _, showOnMap, setTomTomTarget = JourneyEntityDetails.GetPlace(person.kind, person.entity)
        if showOnMap or setTomTomTarget then
            return showOnMap, setTomTomTarget
        end
    end
    return nil, nil
end

---@param quest Quest
---@param category JourneyQuestCategory?
---@return UiMapId?
local function _GetQuestMap(quest, category)
    local _, zoneId
    if category == "log" then
        _, zoneId = DistanceUtils.GetNearestSpawnForQuest(quest)
    else
        _, zoneId = DistanceUtils.GetNearestFinisherOrStarter(quest.Starts or {})
    end
    return zoneId and ManualNotes.GetMap(zoneId)
end

---Opens the map at the quest's own icons and flashes them, which a note for who starts or ends it would only repeat.
---The quest is at who starts it until it is in the log, then at the nearest objective or who ends it. That is looked up
---when it is clicked, as the player moves and the quest changes while the page is shown.
---@param quest Quest
---@param category JourneyQuestCategory?
---@return fun()? showOnMap Nil when the quest has no icons that can be seen on the world map, or there is no map to open
local function _GetShowQuestOnMap(quest, category)
    local hasIcons = false
    for _, frame in pairs(QuestieMap:GetFramesForQuest(quest.Id)) do
        if MapIconFlash.IsFlashable(frame) then
            hasIcons = true
            break
        end
    end
    if (not hasIcons) or (not _GetQuestMap(quest, category)) then
        return nil
    end

    return function()
        local uiMapId = _GetQuestMap(quest, category)
        if uiMapId and QuestieCompat.OpenWorldMap(uiMapId) then
            MapIconFlash.FlashQuest(quest.Id)
        else
            Questie:Print(l10n("Can't open the map while in combat. Open it manually."))
        end
    end
end

---@param quest Quest
---@param setTomTomTarget fun()?
---@return JourneyDetails.Row
local function _GetFooter(quest, setTomTomTarget)
    local isHidden = Questie.db.char.hidden[quest.Id]
    local buttons = {{
        text = isHidden and l10n("Show on map again") or l10n("Hide from map"),
        icon = JourneyIcon.HIDDEN,
        onClick = function()
            if Questie.db.char.hidden[quest.Id] then
                QuestieQuest:UnhideQuest(quest.Id)
            else
                QuestieQuest:HideQuest(quest.Id)
            end
        end,
    }}
    if setTomTomTarget then
        table.insert(buttons, {text = "TomTom", icon = JourneyIcon.ARROW, onClick = setTomTomTarget})
    end
    return {type = "footer", buttons = buttons, state = tostring(isHidden) .. tostring(setTomTomTarget ~= nil)}
end

---Turned off: the rows show some objectives wrong and leave others out, see what is missing below.
---The quest's objective text above them still says what the quest wants.
---
---To be done before turning them on again, the map is how they should look:
--- - Use the objective's own `Icon`, like talk or interact. Every NPC gets the slay icon now.
--- - Show every NPC of a killcredit objective, from its `IdList`. Only the `RootId` is shown now.
--- - Show the objectives that have no row: reputation, spell, and Questie's own `SpecialObjectives`.
local SHOWS_OBJECTIVES = false

---@param rows JourneyDetails.Row[]
---@param quest Quest
---@param category JourneyQuestCategory?
---@param onChanged fun()
local function _AddObjectives(rows, quest, category, onChanged)
    local added = {}
    for index, objective in ipairs(quest.ObjectiveData or {}) do
        local kind, id
        if objective.Type == "monster" then
            kind, id = "npc", objective.Id
        elseif objective.Type == "killcredit" then
            kind, id = "npc", objective.RootId
        elseif objective.Type == "object" or objective.Type == "item" then
            kind, id = objective.Type, objective.Id
        end
        local name, spawns
        if kind == "npc" then
            name = QuestieDB.QueryNPCSingle(id, "name")
            name = name and JourneyNameColors.Npc(id, name)
            spawns = QuestieDB.QueryNPCSingle(id, "spawns")
        elseif kind == "object" then
            name = QuestieDB.QueryObjectSingle(id, "name")
            name = name and JourneyNameColors.Object(name)
            spawns = QuestieDB.QueryObjectSingle(id, "spawns")
        elseif kind == "item" then
            name = QuestieDB.QueryItemSingle(id, "name")
            name = name and JourneyNameColors.Item(id, name, onChanged)
        end
        if name then
            local row = {
                type = "step",
                text = name,
                trailingIcon = Questie.icons[kind == "npc" and "slay" or kind == "object" and "object" or "loot"],
            }
            local live = category == "log" and (quest.Objectives or {})[index]
            if live and (live.Needed or 0) > 0 then
                row.tag = live.Collected .. "/" .. live.Needed
            elseif spawns and next(spawns) and category ~= "log" then
                -- Many are summoned, or stand in for one, and are nowhere on the map
                row.action, row.state = JourneyEntityDetails.GetMapAction(kind, id, onChanged)
            end
            table.insert(added, JourneyLinks.Link(row, kind, id))
        end
    end
    for _, row in ipairs(added) do table.insert(rows, row) end
end

---@param rows JourneyDetails.Row[]
---@param label string Translated already, so it can be Blizzard's text
---@param value string|number?
local function _AddFact(rows, label, value)
    if value and value ~= "" then
        table.insert(rows, {type = "text", text = JourneyDetails.GetFactText(label, value)})
    end
end

---@param quest Quest
---@return JourneyDetails.Row[]
local function _GetRewards(quest)
    local rows = {}
    local xp = QuestXP:GetQuestLogRewardXP(quest.Id, Questie.db.profile.showQuestXpAtMaxLevel)
    if xp and xp > 0 then
        _AddFact(rows, COMBAT_XP_GAIN, BreakUpLargeNumbers(xp))
    end
    local reputationReward = GetReputationRewardString(quest.Id)
    if reputationReward then
        _AddFact(rows, l10n("Reputation Reward"), Questie:Colorize(reputationReward, "reputationBlue"))
    end
    return rows
end

local HISTORY_TEXTS = {Accept = "Accepted", Complete = "Completed", Abandon = "Abandoned"}
local HISTORY_ICONS = {Accept = "available", Complete = "checkmark", Abandon = "cross"}

---What the journey knows about the quest.
---@param quest Quest
---@return JourneyDetails.Row[]
local function _GetHistory(quest)
    local rows = {}
    for _, entry in ipairs(Questie.db.char.journey) do
        if entry.Event == "Quest" and entry.Quest == quest.Id then
            table.insert(rows, {
                type = "step",
                text = l10n(HISTORY_TEXTS[entry.SubType]) .. (entry.Level and Questie:Colorize("   " .. l10n("Level %s", entry.Level), "gray") or ""),
                tag = JourneyQuestCategories.GetShortDate(entry.Timestamp) .. ", " .. date("%H:%M", entry.Timestamp),
                trailingIcon = Questie.icons[HISTORY_ICONS[entry.SubType]],
            })
        end
    end
    return rows
end

---@param quest Quest
---@return string? frequency How often a repeatable quest can be done, when it is said
local function _GetFrequency(quest)
    if QuestieDB.IsDailyQuest(quest.Id) then
        return l10n("Daily")
    elseif QuestieDB.IsWeeklyQuest(quest.Id) then
        return l10n("Weekly")
    elseif QuestieDB.IsMonthlyQuest(quest.Id) then
        return l10n("Monthly")
    end
end

---@param quest Quest
---@return string[] tags
local function _GetTags(quest)
    local tags = {}
    local frequency = _GetFrequency(quest)
    if frequency then table.insert(tags, frequency)
    elseif QuestieDB.IsRepeatable(quest.Id) then table.insert(tags, l10n("Repeatable")) end
    if QuestieDB.IsDungeonQuest(quest.Id) then table.insert(tags, l10n("Dungeon")) end
    if QuestieDB.IsRaidQuest(quest.Id) then table.insert(tags, l10n("Raid")) end
    if QuestieDB.IsPvPQuest(quest.Id) then table.insert(tags, l10n("PvP")) end
    return tags
end

---@param quest Quest
---@return JourneyDetails.Row[]
local function _GetFacts(quest)
    local rows = {}
    -- Queried, so it isn't wrong for quests of level -1
    local requiredLevel = QuestieDB.QueryQuestSingle(quest.Id, "requiredLevel")
    local questLevel = QuestieDB.QueryQuestSingle(quest.Id, "questLevel")
    _AddFact(rows, l10n("Level"), QuestieLib.GetEffectiveQuestLevel(quest.Id))
    table.insert(rows, {type = "text", text = GetDifficultyString(questLevel, requiredLevel)})
    if QuestieDB.IsRepeatable(quest.Id) then
        local frequency = _GetFrequency(quest)
        if frequency then
            _AddFact(rows, l10n("Repeatable"), frequency)
        else
            table.insert(rows, {type = "text", text = Questie:Colorize(l10n("Repeatable"), JourneyDetails.LABEL_COLOR)})
        end
    end
    _AddFact(rows, l10n("Quest ID"), quest.Id)
    return rows
end

---@param rows JourneyDetails.Row[]
---@param label string Translated already
---@param value string|number
---@param isMet boolean Whether the player has it
local function _AddRequirement(rows, label, value, isMet)
    if value ~= "" then
        -- Text wraps, which a step doesn't: it is one line high
        table.insert(rows, {type = "text", text = JourneyDetails.GetFactText(label, value), leadingIcon = Questie.icons[isMet and "checkmark" or "cross"]})
    end
end

---Like the reputation bar shows it: the standing, and how far into it. A friendship has ranks of its own, which aren't supported
---yet, so it is the reputation as it is.
---@param factionId FactionId
---@param reputation number
---@return string
local function _GetReputationText(factionId, reputation)
    if JourneyFactions.IsFriendship(factionId) then
        return BreakUpLargeNumbers(reputation)
    end
    local standing = JourneyFactions.GetStandingAt(reputation)
    return standing.value > 0 and standing.name .. " + " .. BreakUpLargeNumbers(standing.value) or standing.name
end

---@param questId QuestId
---@return JourneyDetails.Row
local function _GetRequiredQuestStep(questId)
    local step = _GetStep(questId)
    step.trailingIcon = Questie.icons[Questie.db.char.complete[questId] and "checkmark" or "cross"]
    return step
end

---What the player needs for the quest, as QuestieDB.IsDoableVerbose checks it. The quests first, as they are needed most often.
---@param quest Quest
---@return JourneyDetails.Row[]
---@return boolean hasQuestPrerequisites
local function _GetRequirements(quest)
    local _, _, _, requirements = QuestieDB.IsDoableVerbose(quest.Id, false, false, true)
    ---@type table<string, QuestieDB.Requirement>
    local required = {}
    for _, requirement in ipairs(requirements) do required[requirement.field] = requirement end

    -- The quests show whether the player finished them. Each of them, without those the player can't do (JourneyPrerequisites).
    local rows = {}
    local allOf = JourneyPrerequisites.GetAllOf(quest.Id)
    for _, id in ipairs(allOf) do table.insert(rows, _GetRequiredQuestStep(id)) end
    local oneOf = JourneyPrerequisites.GetOneOf(quest.Id)
    if #oneOf > 1 then
        table.insert(rows, {type = "text", text = Questie:Colorize(l10n("One of these quests"), JourneyDetails.LABEL_COLOR)})
    end
    for _, id in ipairs(oneOf) do table.insert(rows, _GetRequiredQuestStep(id)) end
    for _, other in ipairs({
        {required = required.parentQuest, tag = l10n("in your quest log")},
        {required = required.availableStartingWith, tag = l10n("in your quest log or finished")},
    }) do
        if other.required then
            local step = _GetStep(other.required.value)
            step.tag = other.tag
            -- Whether the player has it, not what they did with the quest: a parent that is completed isn't in the quest log
            step.trailingIcon = Questie.icons[other.required.isMet and "checkmark" or "cross"]
            table.insert(rows, step)
        end
    end

    local level, maxLevel = required.requiredLevel, required.requiredMaxLevel
    if level and level.value > 1 then -- Every player has level 1
        _AddRequirement(rows, l10n("Level"), level.value, level.isMet)
    end
    if maxLevel then
        _AddRequirement(rows, l10n("Maximum Level"), maxLevel.value, maxLevel.isMet)
    end

    local professions = {required.requiredSkill, required.requiredRanks, required.requiredSpecialization}
    local hasProfessions = true
    for _, requirement in pairs(professions) do hasProfessions = hasProfessions and requirement.isMet end
    _AddRequirement(rows, l10n("Profession"), table.concat(_GetRequiredProfessions(quest), ", "), hasProfessions)

    local minRep, maxRep = required.requiredMinRep, required.requiredMaxRep
    if minRep then
        _AddRequirement(rows, QuestieReputation.GetFactionName(minRep.value[1]) or tostring(minRep.value[1]),
            _GetReputationText(minRep.value[1], minRep.value[2]), minRep.isMet)
    end
    if maxRep then
        _AddRequirement(rows, QuestieReputation.GetFactionName(maxRep.value[1]) or tostring(maxRep.value[1]),
            l10n("below %s", _GetReputationText(maxRep.value[1], maxRep.value[2])), maxRep.isMet)
    end

    local spell = required.requiredSpell
    if spell then
        local name = C_Spell.GetSpellName(math.abs(spell.value)) or tostring(math.abs(spell.value))
        _AddRequirement(rows, l10n("Spell"), spell.value > 0 and name or l10n("Not") .. " " .. name, spell.isMet)
    end

    local races, classes = required.requiredRaces, required.requiredClasses
    local isFaction = races and (races.value == QuestieDB.raceKeys.ALL_ALLIANCE or races.value == QuestieDB.raceKeys.ALL_HORDE)
    -- Being of the faction is nothing special, being of the right race is
    if races and not (races.isMet and isFaction) then
        _AddRequirement(rows, isFaction and l10n("Faction") or l10n("Race"), QuestieLib:GetRaceString(races.value), races.isMet)
    end
    if classes then
        _AddRequirement(rows, l10n("Class"), QuestieLib:GetClassString(classes.value), classes.isMet)
    end
    return rows, #allOf + #oneOf > 0
end

---Why a quest is unavailable is said by its requirements
---@param questId QuestId
---@param category JourneyQuestCategory?
---@return string
local function _GetStatusText(questId, category)
    if category == "log" or category == "available" or category == "repeatable" or category == "completed" then
        return JourneyQuestCategories.GetStatus(questId)
    end
    return ""
end

---@param quest Quest
---@param onChanged fun()? Called after the user changed something the rows show
---@return JourneyDetails.Row[]
function JourneyQuestDetails.GetRows(quest, onChanged)
    local category, reason, stateName = JourneyQuestCategories.Get(quest.Id)
    local people = _GetPeople(quest)

    ---@type JourneyDetails.Row[]
    local rows = {
        {type = "page", text = QuestieLib:GetColoredQuestName(quest.Id, true, false, Questie.db.profile.showQuestIDs.journey), tag = table.concat(_GetTags(quest), ", ")},
        {type = "gap", height = 6},
        {type = "status", text = _GetStatusText(quest.Id, category)},
    }
    local showOnMap, setTomTomTarget = _GetWayToTarget(people, category)
    rows[#rows].onShowMap = _GetShowQuestOnMap(quest, category) or showOnMap
    if Questie.db.char.hidden[quest.Id] then
        table.insert(rows, {type = "text", text = Questie:Colorize(l10n("You hid it from the map"), "gray") .. " ", trailingIcon = JourneyIcon.HIDDEN})
    elseif QuestieCorrections.hiddenQuests[quest.Id] then
        table.insert(rows, {type = "text", text = Questie:Colorize(l10n("Hidden by Questie"), "gray") .. " ", trailingIcon = JourneyIcon.HIDDEN})
    end
    table.insert(rows, {type = "gap", height = 4})

    table.insert(rows, {type = "text", text = strtrim(QuestieJourneyUtils.CreateObjectiveText(quest.Description))})
    if SHOWS_OBJECTIVES then
        local objectives = {}
        _AddObjectives(objectives, quest, category, onChanged or JourneyWindow.Refresh)
        if #objectives > 0 then
            table.insert(rows, {type = "gap", height = 4})
            for _, row in ipairs(objectives) do table.insert(rows, row) end
        end
    end

    local who = {}
    for _, person in ipairs(people) do _AddPerson(who, person, quest) end
    local startItem = quest.Starts and quest.Starts.Item and QuestieDB:GetItem(quest.Starts.Item[1])
    if startItem then
        local badges, state = _GetBadges(quest, true, false)
        table.insert(who, 1, {
            type = "entity",
            icon = QuestieCompat.GetItemIcon(startItem.Id),
            badges = badges,
            state = state,
            title = JourneyNameColors.Item(startItem.Id, startItem.name, onChanged),
            text = Questie:Colorize(l10n("Starts this quest"), "gray"),
            onClick = function() JourneyWindow.OpenLink("item", startItem.Id) end,
            showTooltip = function() GameTooltip:SetItemByID(startItem.Id) end,
        })
    end
    JourneyDetails.AddSection(rows, l10n("Where"), who)

    -- The quests are also in the chain, but there it isn't said that the quest needs them
    local requirements, hasQuestPrerequisites = _GetRequirements(quest)
    JourneyDetails.AddSection(rows, l10n("Requirements"), requirements)

    -- Optional quests that lead here. Each faction often has its own. Unlike prerequisites, none of them may fit.
    local breadcrumbIds = {}
    for _, id in ipairs(QuestieDB.QueryQuestSingle(quest.Id, "breadcrumbs") or {}) do
        if QuestieDB.QuestPointers[id] and not QuestieCorrections.hiddenQuests[id] then table.insert(breadcrumbIds, id) end
    end
    local breadcrumbs = {}
    for _, id in ipairs(JourneyPrerequisites.GetForFaction(QuestieDB.QueryQuestSingle(quest.Id, "requiredRaces"), breadcrumbIds)) do
        table.insert(breadcrumbs, _GetStep(id))
    end
    JourneyDetails.AddSection(rows, l10n("Breadcrumb Quests"), breadcrumbs)

    local previous, following = _GetPreviousInChain(quest.Id), _GetNextInChain(quest.Id)
    if #previous + #following + #breadcrumbs > 0 or hasQuestPrerequisites or JourneyChainDiagram.HasRelatedQuest(quest.Id) then
        local chain = {}
        for _, id in ipairs(previous) do table.insert(chain, _GetStep(id)) end
        table.insert(chain, _GetStep(quest.Id, true))
        for _, id in ipairs(following) do table.insert(chain, _GetStep(id)) end
        local onShowChain
        if JourneyChainDiagram.CanShow(quest.Id) then
            onShowChain = function() JourneyQuestDetails.OpenChainDiagram(quest.Id, previous, following) end
        end
        table.insert(rows, {
            type = "caption",
            text = l10n("Chain") .. Questie:Colorize("   " .. (#previous + 1) .. " / " .. #chain, "gray"),
            onShowChain = onShowChain,
        })
        for _, row in ipairs(chain) do table.insert(rows, row) end
    end

    JourneyDetails.AddSection(rows, REWARDS, _GetRewards(quest))
    JourneyDetails.AddSection(rows, l10n("Quest Information"), _GetFacts(quest))
    JourneyDetails.AddSection(rows, l10n("Your history"), _GetHistory(quest)) -- Last, because it grows

    JourneyRawData.AddRows(rows, quest, QuestieDB.questKeys)
    table.insert(rows, _GetFooter(quest, setTomTomTarget))
    return rows
end

return JourneyQuestDetails
