---@class JourneyChainDiagram
local JourneyChainDiagram = QuestieLoader:CreateModule("JourneyChainDiagram")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieProfessions
local QuestieProfessions = QuestieLoader:ImportModule("QuestieProfessions")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")
---@type JourneyChainTestButtons
local JourneyChainTestButtons = QuestieLoader:ImportModule("JourneyChainTestButtons")
---@type JourneyChainView
local JourneyChainView = QuestieLoader:ImportModule("JourneyChainView")
---@type JourneyIcon
local JourneyIcon = QuestieLoader:ImportModule("JourneyIcon")
---@type JourneyPrerequisites
local JourneyPrerequisites = QuestieLoader:ImportModule("JourneyPrerequisites")
---@type JourneyQuestCategories
local JourneyQuestCategories = QuestieLoader:ImportModule("JourneyQuestCategories")
---@type JourneyNeededFor
local JourneyNeededFor = QuestieLoader:ImportModule("JourneyNeededFor")
---@type JourneyThread
local JourneyThread = QuestieLoader:ImportModule("JourneyThread")
---@type QuestieOptionsWindow
local QuestieOptionsWindow = QuestieLoader:ImportModule("QuestieOptionsWindow")
---@type QuestieOptionsUtils
local QuestieOptionsUtils = QuestieLoader:ImportModule("QuestieOptionsUtils")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@class JourneyChainDiagram.Edge
---@field from JourneyChainDiagram.Node
---@field to JourneyChainDiagram.Node
---@field kind "next"|"required"|"breadcrumb"|"parent"|"startsWith"

---@class JourneyChainDiagram.Node
---@field id QuestId? Only quest nodes have an ID
---@field operator ("AND"|"OR"|"XOR")? Only junctions have an operator
---@field firstTargetId QuestId? Lowest quest ID reached from a junction
---@field incoming JourneyChainDiagram.Edge[]
---@field outgoing JourneyChainDiagram.Edge[]
---@field row number
---@field breadcrumb boolean?
---@field requiredFaction string?
---@field faction string?
---@field nextId QuestId?

---@class JourneyChainDiagram.Graph
---@field nodes JourneyChainDiagram.Node[]
---@field edges JourneyChainDiagram.Edge[]
---@field rows JourneyChainDiagram.Node[][]
---@field byId table<QuestId, JourneyChainDiagram.Node>
---@field hiddenFactionClasses table<number, boolean> Class masks on opposite-faction quests filtered from the diagram
---@field limited boolean?
---@field missingRequirements boolean?
---@field cyclic boolean?

local MAX_QUESTS = 64
-- The new view shows whole chains, and only one faction in debug mode too. The longest chain, in MoP, has about a thousand quests.
local VIEW_OPTIONS = {maxQuests = 2000, isOneFaction = true}
local BOX_WIDTH, BOX_HEIGHT = 172, 54
local SELECTED_BOX_BORDER_WIDTH = 3
local EMBLEM_COLUMNS, MAX_EMBLEMS = 3, 9
local JUNCTION_WIDTH = 64
local COLUMN_GAP, WIRE_GAP, ROW_GAP, PADDING = 22, 12, 52, 20
local TURN_TOP_INSET, TURN_BOTTOM_INSET = 8, 10
local LANE_CLEARANCE = 4
local LINE_THICKNESS = 2
local WIRE_OVERSCAN = 96
local WIRE_OFFSET_X = -1 -- Center the two-unit stems on the ports at their logical x coordinates.
local MAX_SHORTCUT_TRIALS = 256
local ARROW_TEXTURE = "Interface\\AddOns\\Questie\\Icons\\Journey\\chain-arrow.png"
local ARROW_SIZE = 8
local FACTION_ICON_KEYS = {Alliance = "faction_alliance", Horde = "faction_horde"}
local GOLD = {0.91, 0.72, 0.35}
local GREEN = {0.35, 0.82, 0.38}
local RED = {0.87, 0.32, 0.31}
local BLUE = {0.50, 0.75, 0.93}
local PURPLE = {0.78, 0.57, 0.95}
local SLATE = {0.32, 0.41, 0.51}
local TEAL = {0.37, 0.85, 0.76}
local QUEST_FILL = {0.09, 0.13, 0.18}
local ACTIVE_QUEST_FILL = {0.26, 0.19, 0.08}
local COMPLETED_QUEST_FILL = {0.10, 0.24, 0.15}
local UNAVAILABLE_QUEST_FILL = {0.27, 0.10, 0.11}
local EDGE_COLORS = {next = SLATE, required = GOLD, breadcrumb = BLUE, parent = PURPLE, startsWith = TEAL}
local LINE_PATTERNS = {
    OR = {mark = 2, gap = 4},
    XOR = {mark = 7, gap = 5},
}
local window
-- The chain that was asked for last, until the Journey closes
local viewRequest

---Journey can open a quest by ID even when Questie's visibility rules hide it.
---@param id QuestId
---@return boolean
function JourneyChainDiagram.CanShow(id)
    return not not QuestieDB.QuestPointers[JourneyNeededFor.ResolveQuestId(id)]
end

local function _IsCompletedQuest(id)
    local completed = Questie.db and Questie.db.char and Questie.db.char.complete
    return completed and completed[id] == true
end

local function _GetSelectedClassMask(id)
    local classes = QuestieDB.QueryQuestSingle(id, "requiredClasses")
    -- When inspecting a quest for another class, follow that class's chain.
    if classes and classes ~= 0 and not QuestiePlayer.HasRequiredClass(classes) then
        return classes
    end
end

local function _GetRequiredClasses(id)
    local classes = QuestieDB.QueryQuestSingle(id, "requiredClasses")
    if classes and classes > 0 and classes ~= QuestieDB.classKeys.ALL_CLASSES then return classes end
    return 0
end

local function _MatchesClass(id, selectedClassMask)
    local classes = QuestieDB.QueryQuestSingle(id, "requiredClasses")
    if not classes or classes == 0 then return true end
    if selectedClassMask then return bit.band(classes, selectedClassMask) ~= 0 end
    return QuestiePlayer.HasRequiredClass(classes)
end

local function _IncludeHiddenQuests(selectedId)
    local hidden = QuestieCorrections.hiddenQuests[selectedId]
    -- When inspecting a hidden quest, its prerequisites and follow-ups may be hidden too.
    return hidden and hidden ~= QuestieQuestBlacklist.HIDE_ON_MAP and not QuestieCorrections.phaseHiddenQuests[selectedId]
end

local function _QuestFaction(id)
    return JourneyPrerequisites.GetOnlyFaction(QuestieDB.QueryQuestSingle(id, "requiredRaces"))
end

local function _GetViewedFaction(currentId, isOneFaction)
    if Questie.db.profile.debugEnabled and not isOneFaction then return nil end
    -- Opening an opposite-faction quest in Journey follows that quest's faction through shared steps.
    return _QuestFaction(currentId) or QuestiePlayer.faction
end

local function _MatchesViewedFaction(id, viewedFaction)
    if viewedFaction ~= "Alliance" and viewedFaction ~= "Horde" then return true end
    local faction = _QuestFaction(id)
    return not faction or faction == viewedFaction
end

local function _CanIncludeQuest(id, includeHidden, selectedClassMask, viewedFaction)
    return id and JourneyChainDiagram.CanShow(id)
        and _MatchesViewedFaction(id, viewedFaction)
        and (includeHidden or not QuestieCorrections.hiddenQuests[id] or QuestieCorrections.phaseHiddenQuests[id])
        and _MatchesClass(id, selectedClassMask)
end

local function _CanIncludeRequirement(id, includeHidden, viewedFaction)
    local hidden = QuestieCorrections.hiddenQuests[id]
    return JourneyChainDiagram.CanShow(id)
        and _MatchesViewedFaction(id, viewedFaction)
        and (includeHidden or not hidden or hidden == QuestieQuestBlacklist.HIDE_ON_MAP or QuestieCorrections.phaseHiddenQuests[id])
end

-- A quest can unlock an optional introduction to a separate quest category
-- while its own chain continues elsewhere. Positive zone IDs are locations,
-- so travelling between zones does not by itself start a new storyline.
local function _IsSeparateUnlock(sourceId, leadId)
    local category = QuestieDB.QueryQuestSingle(leadId, "zoneOrSort")
    if not category or category >= 0 or category == QuestieDB.QueryQuestSingle(sourceId, "zoneOrSort") then return false end
    local continuation = JourneyNeededFor.GetNextQuest(sourceId)
    if not continuation or continuation == leadId then return false end
    local destinations = JourneyNeededFor.GetBreadcrumbFollowUpIds(leadId)
    local destination = destinations[1]
    return #destinations == 1 and destination ~= continuation and destination ~= sourceId
        and QuestieDB.QuestPointers[destination] and QuestieDB.QueryQuestSingle(destination, "zoneOrSort") == category
end

local function _CanReach(from, to, visited)
    if from == to then return true end
    if visited[from] then return false end
    visited[from] = true
    for _, edge in ipairs(from.outgoing) do
        if _CanReach(edge.to, to, visited) then return true end
    end
    return false
end

local function _Connect(graph, from, to, kind)
    for _, edge in ipairs(from.outgoing) do
        -- The explicit parent relationship can coexist with an existing prerequisite.
        if edge.to == to and ((kind ~= "parent" and kind ~= "startsWith") or edge.kind == kind) then return end
    end
    if _CanReach(to, from, {}) then
        graph.cyclic = true
        return
    end
    local edge = {from = from, to = to, kind = kind}
    from.outgoing[#from.outgoing + 1] = edge
    to.incoming[#to.incoming + 1] = edge
    graph.edges[#graph.edges + 1] = edge
    if kind == "breadcrumb" and from.id then from.breadcrumb = true end
end

local function _Contains(ids, wanted)
    for _, id in ipairs(ids) do
        if id == wanted then return true end
    end
    return false
end

local function _ForRelatedFaction(id, candidates)
    if #candidates == 0 then return candidates end
    local races = QuestieDB.QueryQuestSingle(id, "requiredRaces")
    -- A shared quest can connect to a separate branch for each faction.
    if not JourneyPrerequisites.GetOnlyFaction(races) then
        return candidates
    end
    return JourneyPrerequisites.GetForFaction(races, candidates)
end

local function _GroupMemberChoices(signedId)
    local id = JourneyNeededFor.ResolveQuestId(math.abs(signedId))
    local choices = {id}
    if signedId > 0 then
        for _, alternative in ipairs(QuestieDB.QueryQuestSingle(id, "exclusiveTo") or {}) do
            alternative = JourneyNeededFor.ResolveQuestId(alternative)
            if not _Contains(choices, alternative) then choices[#choices + 1] = alternative end
        end
    end
    return choices
end

local function _FollowsPrerequisite(dependent, prerequisite)
    if _IsSeparateUnlock(prerequisite, dependent) then return false end
    if _Contains(JourneyPrerequisites.GetOneOf(dependent, true, JourneyNeededFor.ResolveQuestId), prerequisite) then return true end
    for _, member in ipairs(QuestieDB.QueryQuestSingle(dependent, "preQuestGroup") or {}) do
        if _Contains(_GroupMemberChoices(member), prerequisite) then return true end
    end
    return false
end

local function _GetBreadcrumbInputs(id)
    return _ForRelatedFaction(id, JourneyNeededFor.GetBreadcrumbInputs(id))
end

---@param id QuestId
---@return boolean
function JourneyChainDiagram.HasRelatedQuest(id)
    id = JourneyNeededFor.ResolveQuestId(id)
    if not JourneyChainDiagram.CanShow(id) then return false end
    local selectedClassMask = _GetSelectedClassMask(id)
    local includeHidden = _IncludeHiddenQuests(id)
    local viewedFaction = _GetViewedFaction(id)
    local function CanShowRelated(related)
        return related ~= id and _CanIncludeQuest(related, includeHidden, selectedClassMask, viewedFaction)
    end

    local nextId = JourneyNeededFor.GetNextQuest(id)
    if CanShowRelated(nextId) then return true end
    local start = JourneyNeededFor.GetAvailableStartingWith(id)
    if start and start ~= id and _MatchesViewedFaction(start, viewedFaction) then return true end
    for _, followUp in ipairs(_ForRelatedFaction(id, JourneyNeededFor.GetAvailableStartingWithFollowUps(id))) do
        if CanShowRelated(followUp) then return true end
    end
    -- Keep the diagram available when its only relationship is a hidden requirement.
    for _, prerequisite in ipairs(QuestieDB.QueryQuestSingle(id, "preQuestSingle") or {}) do
        local resolved = JourneyNeededFor.ResolveQuestId(prerequisite)
        if resolved ~= id and _MatchesViewedFaction(resolved, viewedFaction) then return true end
    end
    for _, member in ipairs(QuestieDB.QueryQuestSingle(id, "preQuestGroup") or {}) do
        for _, candidate in ipairs(_GroupMemberChoices(member)) do
            if candidate ~= id and _MatchesViewedFaction(candidate, viewedFaction) then return true end
        end
    end
    for _, breadcrumb in ipairs(_GetBreadcrumbInputs(id)) do
        if CanShowRelated(breadcrumb) then return true end
    end
    for _, parent in ipairs(_ForRelatedFaction(id, JourneyNeededFor.GetQuestHierarchyIds(id, "parent"))) do
        if CanShowRelated(parent) then return true end
    end
    for _, child in ipairs(_ForRelatedFaction(id, JourneyNeededFor.GetQuestHierarchyIds(id, "child"))) do
        if CanShowRelated(child) then return true end
    end
    for _, predecessor in ipairs(JourneyNeededFor.GetChainPredecessorIds(id)) do
        if CanShowRelated(predecessor) then return true end
    end
    for _, followUp in ipairs(_ForRelatedFaction(id, JourneyNeededFor.GetBreadcrumbFollowUpIds(id))) do
        if CanShowRelated(followUp) and _Contains(_GetBreadcrumbInputs(followUp), id) then return true end
    end
    for _, dependent in ipairs(_ForRelatedFaction(id, JourneyNeededFor.GetDependentQuestIds(id))) do
        if CanShowRelated(dependent) and _FollowsPrerequisite(dependent, id) then return true end
    end
    return false
end

local function _AreOppositeFactions(first, second)
    return first and second and first ~= second
end

local function _AreMutuallyExclusive(ids, factions)
    if #ids < 2 then return false end
    for _, id in ipairs(ids) do
        local exclusiveTo = QuestieDB.QueryQuestSingle(id, "exclusiveTo") or {}
        for _, otherId in ipairs(ids) do
            if id ~= otherId and not (factions and _AreOppositeFactions(factions[id], factions[otherId]))
                and not _Contains(exclusiveTo, otherId) then
                return false
            end
        end
    end
    return true
end

local function _GetOperator(sources, defaultKind, considerFaction)
    if defaultKind == "AND" then return "AND" end
    local ids, factions = {}, {}
    for _, source in ipairs(sources) do
        ids[#ids + 1] = source.id
        if considerFaction then factions[source.id] = source.requiredFaction end
    end
    return _AreMutuallyExclusive(ids, factions) and "XOR" or defaultKind
end

local function _GetExclusiveGroups(quests, considerFaction)
    if #quests < 2 then return {} end
    local exclusions, groups, groupsByKey = {}, {}, {}
    for _, quest in ipairs(quests) do
        exclusions[quest.id] = QuestieDB.QueryQuestSingle(quest.id, "exclusiveTo") or {}
    end
    for _, quest in ipairs(quests) do
        local ids = {quest.id}
        for _, other in ipairs(quests) do
            if quest ~= other and ((considerFaction and _AreOppositeFactions(quest.requiredFaction, other.requiredFaction))
                or (_Contains(exclusions[quest.id], other.id) and _Contains(exclusions[other.id], quest.id))) then
                ids[#ids + 1] = other.id
            end
        end
        if #ids > 1 then
            table.sort(ids)
            local key = table.concat(ids, ",")
            local group = groupsByKey[key]
            if not group then
                group = {id = ids[1], size = #ids, quests = {}}
                groupsByKey[key] = group
                groups[#groups + 1] = group
            end
            group.quests[#group.quests + 1] = quest
        end
    end
    -- Identical sets form disjoint groups whose members all exclude one another.
    for index = #groups, 1, -1 do
        if #groups[index].quests ~= groups[index].size then table.remove(groups, index) end
    end
    return groups
end

local function _ConnectChildren(graph, parent, children)
    local destinationByChild = {}
    for _, group in ipairs(_GetExclusiveGroups(children)) do
        local junction = {operator = "XOR", firstTargetId = group.id, incoming = {}, outgoing = {}}
        graph.nodes[#graph.nodes + 1] = junction
        _Connect(graph, parent, junction, "parent")
        for _, child in ipairs(group.quests) do destinationByChild[child] = junction end
    end
    for _, child in ipairs(children) do
        _Connect(graph, destinationByChild[child] or parent, child, "parent")
    end
end

local function _MarkExclusiveFollowUps(quest)
    if #quest.outgoing < 2 then return end
    local targets, edgesByTarget = {}, {}
    for _, edge in ipairs(quest.outgoing) do
        if edge.kind == "required" and edge.to.id then
            targets[#targets + 1] = edge.to
            edgesByTarget[edge.to] = edge
        end
    end
    for _, group in ipairs(_GetExclusiveGroups(targets, true)) do
        local hasAlliance, hasHorde
        for _, target in ipairs(group.quests) do
            local edge = edgesByTarget[target]
            edge.exclusiveFork = group
            hasAlliance = hasAlliance or target.requiredFaction == "Alliance"
            hasHorde = hasHorde or target.requiredFaction == "Horde"
        end
        if hasAlliance and hasHorde then
            for _, target in ipairs(group.quests) do target.factionRoute = target.requiredFaction end
        end
    end
end

local function _GetRow(node)
    if node.row then return node.row end
    local row = 1
    for _, edge in ipairs(node.incoming) do
        row = math.max(row, _GetRow(edge.from) + 1)
    end
    node.row = row
    return row
end

local function _AlignTerminalFollowUps(node)
    local input = #node.incoming == 1 and node.incoming[1]
    if not node.id or #node.outgoing > 0 or not input or input.kind ~= "required" then return end

    -- Put terminal quests unlocked by the same step below a shared choice bar.
    -- A box at the height of the bar can force several other branches to detour around it.
    for _, edge in ipairs(input.from.outgoing) do
        local junction = edge.to
        if edge.kind == input.kind and junction.row == node.row and #junction.outgoing > 1
            and (junction.operator == "OR" or junction.operator == "XOR") then
            node.row = node.row + 1
            node.terminalSideQuest = true
            return
        end
    end
end

local function _KeepSelectedComponent(graph, quests, selected)
    local connected, pending = {[selected] = true}, {selected}
    for _, node in ipairs(pending) do
        for _, edge in ipairs(node.incoming) do
            if not connected[edge.from] then
                connected[edge.from] = true
                pending[#pending + 1] = edge.from
            end
        end
        for _, edge in ipairs(node.outgoing) do
            if not connected[edge.to] then
                connected[edge.to] = true
                pending[#pending + 1] = edge.to
            end
        end
    end
    if #pending == #graph.nodes then return quests end
    local keptQuests, keptNodes, keptEdges = {}, {}, {}
    for _, quest in ipairs(quests) do
        if connected[quest] then
            keptQuests[#keptQuests + 1] = quest
        else
            graph.byId[quest.id] = nil
        end
    end
    for _, node in ipairs(graph.nodes) do
        if connected[node] then keptNodes[#keptNodes + 1] = node end
    end
    for _, edge in ipairs(graph.edges) do
        if connected[edge.from] then keptEdges[#keptEdges + 1] = edge end
    end
    graph.nodes, graph.edges = keptNodes, keptEdges
    return keptQuests
end

---Show the selected quest's chain, including branches from its prerequisites.
---@param currentId QuestId
---@param previous QuestId[]
---@param following QuestId[]
---@param options {maxQuests: number, isOneFaction: boolean}?
---@return JourneyChainDiagram.Graph
function JourneyChainDiagram.Build(currentId, previous, following, options)
    local maxQuests = options and options.maxQuests or MAX_QUESTS
    local graph = {nodes = {}, edges = {}, byId = {}, hiddenFactionClasses = {}}
    local resolvedId = JourneyNeededFor.ResolveQuestId(currentId)
    if resolvedId ~= currentId then currentId, previous, following = resolvedId, {}, {} end
    if not JourneyChainDiagram.CanShow(currentId) then
        graph.rows = {}
        return graph
    end
    local quests, explicit, junctions = {}, {}, {}
    local selectedClassMask = _GetSelectedClassMask(currentId)
    local includeHidden = _IncludeHiddenQuests(currentId)
    local viewedFaction = _GetViewedFaction(currentId, options and options.isOneFaction)
    local unlockOnly = {}

    local function IncludeFaction(id)
        if _MatchesViewedFaction(id, viewedFaction) then return true end
        local classes = _GetRequiredClasses(id)
        if classes > 0 then graph.hiddenFactionClasses[classes] = true end
        return false
    end

    local function CanFollowUp(id)
        return _CanIncludeQuest(id, includeHidden, selectedClassMask) and IncludeFaction(id)
    end

    local function CanIncludeRequirement(id)
        return _CanIncludeRequirement(id, includeHidden) and IncludeFaction(id)
    end

    local function AddQuest(id, required)
        if graph.byId[id] then return graph.byId[id] end
        if id == currentId then
            if not JourneyChainDiagram.CanShow(id) then return end
        elseif required then
            if not CanIncludeRequirement(id) then return end
        elseif not CanFollowUp(id) then
            return
        end
        if #quests >= maxQuests then
            graph.limited = true
            return
        end
        local node = {id = id, incoming = {}, outgoing = {}, requiredFaction = _QuestFaction(id)}
        node.nextId = JourneyNeededFor.GetNextQuest(id)
        quests[#quests + 1] = node
        graph.nodes[#graph.nodes + 1] = node
        graph.byId[id] = node
        return node
    end

    local function GetSourceCandidates(ids, kind, allOf)
        local visible, matching = {}, {}
        for _, id in ipairs(ids) do
            if kind == "required" then
                if CanIncludeRequirement(id) then
                    visible[#visible + 1] = id
                    if not allOf and _MatchesClass(id, selectedClassMask) then matching[#matching + 1] = id end
                end
            elseif CanFollowUp(id) then
                visible[#visible + 1] = id
            end
        end
        return #matching > 0 and matching or visible
    end

    local function GetRequiredGroup(id)
        local ids, clauses, hasSubstitutes = {}, {}, false
        for _, member in ipairs(QuestieDB.QueryQuestSingle(id, "preQuestGroup") or {}) do
            local choices = _GroupMemberChoices(member)
            if not _Contains(ids, choices[1]) then ids[#ids + 1] = choices[1] end
            clauses[#clauses + 1] = choices
            hasSubstitutes = hasSubstitutes or #choices > 1
        end
        return ids, clauses, hasSubstitutes
    end

    local function GetClauseCandidates(id, choices)
        local candidates = _ForRelatedFaction(id, choices)
        return GetSourceCandidates(#candidates > 0 and candidates or choices, "required")
    end

    local function Fits(ids)
        local count, seen = #quests, {}
        for _, id in ipairs(ids) do
            if not graph.byId[id] and not seen[id] then
                seen[id] = true
                count = count + 1
                if count > maxQuests then
                    graph.limited = true
                    return false
                end
            end
        end
        return true
    end

    local function AddWithInputs(id)
        if graph.byId[id] then return graph.byId[id] end
        if not CanFollowUp(id) then return end
        if #quests == maxQuests then
            graph.limited = true
            return
        end

        -- Commit a target and the visible inputs of its relationships together.
        -- Otherwise siblings can fill the budget before the target has a way to
        -- connect to the quest that discovered it.
        local admission, required = {id}, {}
        local function Include(candidates, isRequired)
            for _, source in ipairs(candidates) do
                admission[#admission + 1] = source
                if isRequired then required[source] = true end
            end
        end
        local ids, clauses, nested = GetRequiredGroup(id)
        local groupMembers = {}
        if nested then
            for _, choices in ipairs(clauses) do
                Include(GetClauseCandidates(id, choices), true)
                for _, choice in ipairs(choices) do groupMembers[choice] = true end
            end
        else
            local candidates = GetSourceCandidates(ids, "required", true)
            Include(candidates, true)
            for _, member in ipairs(candidates) do groupMembers[member] = true end
        end
        local alternatives = JourneyPrerequisites.GetOneOf(id, true, JourneyNeededFor.ResolveQuestId)
        local covered = false
        for _, alternative in ipairs(alternatives) do covered = covered or groupMembers[alternative] end
        if not covered then Include(GetSourceCandidates(alternatives, "required"), true) end
        Include(GetSourceCandidates(_GetBreadcrumbInputs(id), "breadcrumb"))
        local start = JourneyNeededFor.GetAvailableStartingWith(id)
        if start and CanIncludeRequirement(start) then Include({start}, true) end
        if not Fits(admission) then return end
        for _, questId in ipairs(admission) do AddQuest(questId, required[questId]) end
        return graph.byId[id]
    end

    local function AddFollowUps(quest)
        if graph.limited and #quests == maxQuests then return end
        -- Keep the prerequisites of an independent introduction visible without
        -- expanding their other follow-ups into the selected storyline.
        if unlockOnly[quest.id] then return end
        if CanFollowUp(quest.nextId) then AddWithInputs(quest.nextId) end
        for _, followUp in ipairs(_ForRelatedFaction(quest.id, JourneyNeededFor.GetAvailableStartingWithFollowUps(quest.id))) do
            if CanFollowUp(followUp) then AddWithInputs(followUp) end
        end
        -- This pass only discovers quests. Each target adds its own incoming edges, even if several
        -- siblings lead to it, so there is no need to resolve its prerequisites again for each sibling.
        for _, dependent in ipairs(_ForRelatedFaction(quest.id, JourneyNeededFor.GetDependentQuestIds(quest.id))) do
            if not graph.byId[dependent] and CanFollowUp(dependent) and _FollowsPrerequisite(dependent, quest.id) then
                if not AddWithInputs(dependent) and #quests == maxQuests then return end
            end
        end
        for _, child in ipairs(_ForRelatedFaction(quest.id, JourneyNeededFor.GetQuestHierarchyIds(quest.id, "child"))) do
            if CanFollowUp(child) then AddWithInputs(child) end
        end
        for _, followUp in ipairs(_ForRelatedFaction(quest.id, JourneyNeededFor.GetBreadcrumbFollowUpIds(quest.id))) do
            if CanFollowUp(followUp) and _Contains(_GetBreadcrumbInputs(followUp), quest.id) then AddWithInputs(followUp) end
        end
    end

    local function CollectSources(candidates, target, seen, kind)
        if not Fits(candidates) then return nil end
        local sources = {}
        for _, id in ipairs(candidates) do
            if not seen[id] then
                local source = AddQuest(id, kind == "required")
                if source and source ~= target and not _CanReach(target, source, {}) then
                    if id ~= currentId and (unlockOnly[target.id] or (kind == "required" and _IsSeparateUnlock(id, target.id))) then
                        unlockOnly[id] = true
                    end
                    sources[#sources + 1] = source
                    seen[id] = true
                elseif source then
                    graph.cyclic = true
                end
            end
        end
        return sources, #sources == #candidates
    end

    local function GetJunction(sources, target, operator, kind, complete, nested, declaredClauses)
        local key
        if complete then
            local inputs = {}
            for _, source in ipairs(sources) do
                inputs[#inputs + 1] = source.junctionKey or tostring(source.id)
            end
            table.sort(inputs)
            -- Nested choices contribute their whole expression as a single AND
            -- input. Sorting makes data order irrelevant without flattening clauses.
            key = kind .. operator .. "(" .. table.concat(inputs, ",") .. ")"
            if declaredClauses then
                -- Filters can make different requirements look identical. Use
                -- the declared clauses as well when a valid substitute was
                -- hidden, so only equivalent requirements reuse the bar.
                local declared = {}
                for _, clause in ipairs(declaredClauses) do
                    local ids = {unpack(clause)}
                    table.sort(ids)
                    declared[#declared + 1] = table.concat(ids, ",")
                end
                table.sort(declared)
                key = key .. "[" .. table.concat(declared, ";") .. "]"
            end
            local shared = junctions[key]
            if shared then
                if not _CanReach(target, shared, {}) then
                    shared.firstTargetId = math.min(shared.firstTargetId, target.id)
                    return shared
                end
                -- Do not replace the reusable expression with a cycle-pruned copy.
                key = nil
            end
        end
        local node = {
            operator = operator, firstTargetId = target.id, incoming = {}, outgoing = {},
            junctionKey = key, nestedPrerequisites = nested,
        }
        graph.nodes[#graph.nodes + 1] = node
        if key then junctions[key] = node end
        for _, source in ipairs(sources) do _Connect(graph, source, node, kind) end
        return node
    end

    local function AddRequirements(ids, target, operator, seen, edgeKind)
        local kind = edgeKind or "required"
        local allOf = operator == "AND"
        local sources, complete = CollectSources(GetSourceCandidates(ids, kind, allOf), target, seen, kind)
        if not sources then
            -- A next-quest hint cannot stand in for a capped prerequisite group.
            for _, id in ipairs(ids) do seen[id] = true end
            return target
        end
        if allOf and #sources < #ids then
            graph.missingRequirements = true
            complete = false
        end
        if #sources > 1 then
            operator = _GetOperator(sources, operator, kind == "required" or kind == "breadcrumb")
            local destination = GetJunction(sources, target, operator, kind, complete and #sources == #ids)
            _Connect(graph, destination, target, kind)
            return destination, #sources
        end
        for _, source in ipairs(sources) do
            _Connect(graph, source, target, kind)
        end
        return target, #sources
    end

    local function AddRequiredGroup(target, seen)
        local ids, clauses, hasSubstitutes = GetRequiredGroup(target.id)
        if not hasSubstitutes then
            AddRequirements(ids, target, "AND", seen)
            return
        end

        local groupCandidates, candidatesByClause = {}, {}
        for index, choices in ipairs(clauses) do
            local candidates = GetClauseCandidates(target.id, choices)
            candidatesByClause[index] = candidates
            for _, id in ipairs(candidates) do groupCandidates[#groupCandidates + 1] = id end
            for _, id in ipairs(choices) do seen[id] = true end
        end
        if not Fits(groupCandidates) then return end

        local clausesWithSources, complete, filtered = {}, true, false
        for index, choices in ipairs(clauses) do
            -- A quest may fulfill several clauses. Deduplicate within each clause only.
            local sources, clauseComplete = CollectSources(candidatesByClause[index], target, {}, "required")
            clauseComplete = clauseComplete and #sources > 0
            complete = complete and clauseComplete
            local filteredChoices = #candidatesByClause[index] < #choices
            filtered = filtered or filteredChoices
            if #sources > 0 then
                clausesWithSources[#clausesWithSources + 1] = {
                    sources = sources, complete = clauseComplete, declared = filteredChoices and {choices} or nil,
                }
            else
                graph.missingRequirements = true
            end
        end
        local inputs, seenInputs = {}, {}
        for _, clause in ipairs(clausesWithSources) do
            local sources = clause.sources
            local input
            if #sources == 1 then
                input = sources[1]
            else
                input = GetJunction(sources, target, _GetOperator(sources, "OR", true), "required", clause.complete, nil, clause.declared)
                complete = complete and input.junctionKey ~= nil
            end
            if not seenInputs[input] then
                inputs[#inputs + 1] = input
                seenInputs[input] = true
            end
        end
        local input = inputs[1]
        if #inputs > 1 then input = GetJunction(inputs, target, "AND", "required", complete, true, filtered and clauses or nil) end
        if input then _Connect(graph, input, target, "required") end
    end

    local function AddIncoming(target)
        local id = target.id
        local seen = {}
        explicit[id] = seen
        AddRequiredGroup(target, seen)
        local alternatives, factions, hasRequirement = JourneyPrerequisites.GetOneOf(id, true, JourneyNeededFor.ResolveQuestId)
        local covered = false
        for _, alternative in ipairs(alternatives) do
            if seen[alternative] then covered = true end
        end
        if not covered then
            local destination, sourceCount = AddRequirements(alternatives, target, "OR", seen)
            -- A required choice needs one visible source. Optional breadcrumbs
            -- can disappear and a capped relationship already sets graph.limited.
            if hasRequirement and sourceCount == 0 then graph.missingRequirements = true end
            if destination.operator and factions then
                for _, edge in ipairs(destination.incoming) do
                    edge.from.faction = factions[edge.from.id]
                end
            end
        end
        AddRequirements(_GetBreadcrumbInputs(id), target, "OR", seen, "breadcrumb")
        local start = JourneyNeededFor.GetAvailableStartingWith(id)
        if start and start ~= id then
            local source = AddQuest(start, true)
            if source then
                _Connect(graph, source, target, "startsWith")
            else
                graph.missingRequirements = true
            end
            seen[start] = true
        end
        for _, parent in ipairs(_ForRelatedFaction(id, JourneyNeededFor.GetQuestHierarchyIds(id, "parent"))) do AddQuest(parent) end
        for _, predecessor in ipairs(JourneyNeededFor.GetChainPredecessorIds(id)) do
            AddQuest(predecessor)
        end
    end

    local selected = AddQuest(currentId)
    AddIncoming(selected)
    local previousId = currentId
    for _, id in ipairs(following) do
        id = JourneyNeededFor.ResolveQuestId(id)
        if not CanFollowUp(id) or _IsSeparateUnlock(previousId, id) or not AddWithInputs(id) then break end
        previousId = id
    end
    for index = #previous, 1, -1 do
        if not AddWithInputs(JourneyNeededFor.ResolveQuestId(previous[index])) then break end
    end

    -- Expand prerequisites before siblings, especially at the selected quest.
    for _, target in ipairs(quests) do
        if target ~= selected then AddIncoming(target) end
        AddFollowUps(target)
    end

    for _, from in ipairs(quests) do
        local children = {}
        for _, child in ipairs(JourneyNeededFor.GetQuestHierarchyIds(from.id, "child")) do
            local to = graph.byId[child]
            if to then
                if _CanReach(to, from, {}) then
                    graph.cyclic = true
                else
                    children[#children + 1] = to
                    explicit[child][from.id] = true
                end
            end
        end
        _ConnectChildren(graph, from, children)
    end

    local function ConnectForward(from, targetId, kind)
        local to = graph.byId[targetId]
        if to and not explicit[to.id][from.id] then
            _Connect(graph, from, to, kind)
        end
    end
    for _, from in ipairs(quests) do
        ConnectForward(from, from.nextId, "next")
    end
    -- A filtered seed or a suppressed cyclic/incomplete relationship can leave
    -- provisional nodes with no path to the selection. Never lay those out.
    quests = _KeepSelectedComponent(graph, quests, selected)
    for _, quest in ipairs(quests) do _MarkExclusiveFollowUps(quest) end

    local rows = {}
    for _, node in ipairs(graph.nodes) do _GetRow(node) end
    for _, node in ipairs(graph.nodes) do
        _AlignTerminalFollowUps(node)
        local row = node.row
        rows[row] = rows[row] or {}
        table.insert(rows[row], node)
    end
    graph.rows = rows

    -- Carry each crest to the end of its faction's route, stopping at a shared quest.
    for _, row in ipairs(rows) do
        for _, node in ipairs(row) do
            if node.factionRoute then
                node.faction = node.factionRoute
                for _, edge in ipairs(node.outgoing) do
                    if edge.to.requiredFaction == node.factionRoute and (edge.kind == "required" or edge.kind == "next") then
                        edge.to.factionRoute = node.factionRoute
                    end
                end
            end
        end
    end

    -- Keep the labels on the faction-specific routes that converge on a shared quest.
    for row = #rows, 2, -1 do
        for _, node in ipairs(rows[row]) do
            if node.faction then
                for _, edge in ipairs(node.incoming) do
                    local prerequisite = edge.from
                    if prerequisite.requiredFaction == node.faction and (edge.kind == "required" or edge.kind == "next") then
                        prerequisite.faction = node.faction
                    end
                end
            end
        end
    end

    -- At a fork, mark the first faction-specific quest rather than the rest of its branch.
    for _, node in ipairs(quests) do
        if node.requiredFaction and not node.faction then
            for _, edge in ipairs(node.incoming) do
                if edge.kind == "required" or edge.kind == "next" then
                    local source = edge.from
                    local sharedUnlock = source.id and not source.requiredFaction
                    if source.operator then
                        for _, input in ipairs(source.incoming) do
                            if input.from.id and not input.from.requiredFaction then
                                sharedUnlock = true
                                break
                            end
                        end
                    end
                    if sharedUnlock then
                        node.faction = node.requiredFaction
                        break
                    end
                end
            end
        end
    end

    -- A shared quest can have faction-specific breadcrumbs, directly or through a junction.
    for _, quest in ipairs(quests) do
        if not quest.requiredFaction then
            for _, edge in ipairs(quest.incoming) do
                if edge.kind == "breadcrumb" then
                    local source = edge.from
                    if source.id then
                        source.faction = source.requiredFaction
                    else
                        for _, input in ipairs(source.incoming) do
                            input.from.faction = input.from.requiredFaction
                        end
                    end
                end
            end
        end
    end

    return graph
end

local function _DrawTexture(parent, x, y, width, height, color, image)
    local texture
    if parent.textures then
        parent.used = parent.used + 1
        texture = parent.textures[parent.used]
        if not texture then
            texture = parent:CreateTexture(nil, "BACKGROUND")
            QuestieOptionsUtils.DisableSnapping(texture)
            parent.textures[parent.used] = texture
        end
        texture:Show()
    else
        texture = parent:CreateTexture(nil, "BACKGROUND")
        QuestieOptionsUtils.DisableSnapping(texture)
    end
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    texture:SetSize(width, height)
    if image then
        texture:SetTexture(image)
        texture:SetVertexColor(color[1], color[2], color[3], 1)
        texture.tinted = true
    else
        -- A pooled arrow can become a plain segment after panning.
        if texture.tinted then
            texture:SetVertexColor(1, 1, 1, 1)
            texture.tinted = nil
        end
        texture:SetColorTexture(color[1], color[2], color[3], 1)
    end
    return texture
end

local function _Segment(canvas, x1, y1, x2, y2, color, pattern, patternOrigin, joinEnd, thickness)
    thickness = thickness or LINE_THICKNESS
    local vertical = x1 == x2
    local first = vertical and math.min(y1, y2) or math.min(x1, x2)
    local last = vertical and math.max(y1, y2) or math.max(x1, x2)
    -- Stems extend to the right of x. Cover the full stem at a left turn,
    -- or the horizontal and incoming vertical segments only meet at a corner.
    if not vertical and joinEnd then last = last + thickness end
    local clipStart, clipEnd = first, last
    local bounds = canvas.bounds
    if bounds then
        local cross, low, high = x1, bounds.left, bounds.right
        if not vertical then cross, low, high = y1, bounds.top, bounds.bottom end
        if cross + thickness <= low or cross >= high then return end
        clipStart = math.max(first, vertical and bounds.top or bounds.left)
        clipEnd = math.min(last, vertical and bounds.bottom or bounds.right)
    end
    if clipStart >= clipEnd then return end
    local mark = pattern and pattern.mark or last - first
    local step = pattern and (pattern.mark + pattern.gap) or mark
    -- Anchor the pattern to the wire so that its dashes stay put while panning.
    local origin = patternOrigin or first
    local firstMark = origin + math.floor((clipStart - origin) / step) * step
    for position = firstMark, clipEnd, step do
        local start = math.max(position, clipStart)
        local length = math.min(position + mark, clipEnd) - start
        if length > 0 then
            if vertical then
                _DrawTexture(canvas, x1, start, thickness, length, color)
            else
                _DrawTexture(canvas, start, y1, length, thickness, color)
            end
        end
    end
    local phase = (last - origin) % step
    if pattern and joinEnd and (phase == 0 or phase > mark) then
        -- Keep the line visible up to a bend, bar, or arrow even if it ends in a dash gap.
        local start = math.max(last - thickness, clipStart)
        if start < clipEnd then
            if vertical then
                _DrawTexture(canvas, x1, start, thickness, clipEnd - start, color)
            else
                _DrawTexture(canvas, start, y1, clipEnd - start, thickness, color)
            end
        end
    end
end

local function _Arrow(canvas, x, y, color)
    -- Center one antialiased triangle on the two-unit stem at any UI scale.
    local left, top = x + 1 - ARROW_SIZE / 2, y - ARROW_SIZE
    local bounds = canvas.bounds
    if bounds and (left + ARROW_SIZE <= bounds.left or left >= bounds.right or y <= bounds.top or top >= bounds.bottom) then return end
    _DrawTexture(canvas, left, top, ARROW_SIZE, ARROW_SIZE, color, ARROW_TEXTURE)
end

local function _GetSegmentJunction(edge, index)
    local points = edge.points
    if points[index - 1].y ~= points[index].y then return end
    if index == 2 and edge.from.operator then return edge.from end
    if index == #points and edge.to.operator then return edge.to end
end

local function _DrawEdge(canvas, edge)
    local color = EDGE_COLORS[edge.kind]
    local pattern = LINE_PATTERNS[edge.from.operator or edge.to.operator or (edge.exclusiveFork and "XOR")]
    local points = edge.points
    for index = 2 + (edge.sharedSegments or 0), #points do
        local from, to = points[index - 1], points[index]
        -- The junction draws the full horizontal span with a single line pattern.
        if not _GetSegmentJunction(edge, index) then
            local hasArrow = index == #points and edge.to.id
            local endY = hasArrow and math.max(from.y, to.y - ARROW_SIZE) or to.y
            _Segment(canvas, from.x, from.y, to.x, endY, color, pattern, nil, true)
            if hasArrow then _Arrow(canvas, to.x, to.y, color) end
        end
    end
end

local function _GetJunctionBreaks(node)
    local breaks
    for _, edge in ipairs(node.incoming) do
        local approach, tip = edge.points[#edge.points - 1], edge.points[#edge.points]
        if edge.crossingEdges and approach.y == node.y then
            local left, right = math.min(approach.x, tip.x), math.max(approach.x, tip.x)
            for other in pairs(edge.crossingEdges) do
                for i = 2, #other.points do
                    local start, finish = other.points[i - 1], other.points[i]
                    if start.x == finish.x and start.x > left + 4 and start.x < right - 4
                        and start.y < node.y and finish.y > node.y then
                        breaks = breaks or {}
                        breaks[#breaks + 1] = start.x
                    end
                end
            end
        end
    end
    if breaks then table.sort(breaks) end
    return breaks
end

local function _DrawBarContacts(canvas, contacts, y, color, pattern, origin)
    if not pattern then return end
    for x in pairs(contacts) do
        local phase = (x - origin) % (pattern.mark + pattern.gap)
        if phase + 2 > pattern.mark then
            -- A branch must touch the bar even where the regular pattern has a gap.
            _Segment(canvas, x, y, x + 2, y, color)
        end
    end
end

local function _DrawJunction(canvas, node, graph)
    local left, right = math.huge, -math.huge
    local contacts = {}
    for _, edge in ipairs(node.outgoing) do
        local departure = edge.points[2]
        local outputX = departure.y == node.y and departure.x or edge.exitX
        contacts[outputX] = true
        left = math.min(left, edge.exitX, outputX)
        right = math.max(right, edge.exitX, outputX)
    end
    for _, edge in ipairs(node.incoming) do
        local tip, approach = edge.points[#edge.points], edge.points[#edge.points - 1]
        contacts[approach.y == node.y and approach.x or tip.x] = true
        left = math.min(left, tip.x, approach.y == node.y and approach.x or tip.x)
        right = math.max(right, tip.x, approach.y == node.y and approach.x or tip.x)
    end
    local color = EDGE_COLORS[node.outgoing[1].kind]
    local pattern = LINE_PATTERNS[node.operator]
    local patternOrigin = pattern and left
    local breaks = node.operator == "AND" and _GetJunctionBreaks(node)
    if node.alignedInputs or node.directBus then
        breaks = {}
        for _, edge in ipairs(graph.edges) do
            if edge.from ~= node and edge.to ~= node then
                for index = 2, #edge.points do
                    local start, finish = edge.points[index - 1], edge.points[index]
                    if start.x == finish.x and start.x > left + 4 and start.x < right - 4
                        and start.y < node.y and finish.y > node.y then
                        breaks[#breaks + 1] = start.x
                    end
                end
            end
        end
        table.sort(breaks)
    end
    if breaks then
        -- Leave a break at a through-wire so it cannot be mistaken for an input to this junction.
        for _, x in ipairs(breaks) do
            if x - 4 > left then _Segment(canvas, left, node.y, x - 4, node.y, color, pattern, patternOrigin) end
            left = math.max(left, x + 6)
        end
    end
    _Segment(canvas, left, node.y, right + 2, node.y, color, pattern, patternOrigin)
    _DrawBarContacts(canvas, contacts, node.y, color, pattern, patternOrigin)
end

local function _CreateBoxTextures(box)
    box.border = box:CreateTexture(nil, "BACKGROUND")
    box.border:SetAllPoints(box)
    box.fill = box:CreateTexture(nil, "BORDER")
    -- Independent rounding can put the fill and border on the same pixel as the canvas moves.
    QuestieOptionsUtils.DisableSnapping(box.border)
    QuestieOptionsUtils.DisableSnapping(box.fill)
end

local function _SetBoxColors(box, border, fill, width)
    -- Blizzard's PixelUtil accepts a minimum pixel count on every supported client.
    local inset = PixelUtil.GetNearestPixelSize(width, box:GetEffectiveScale(), width)
    box.border:SetColorTexture(border[1], border[2], border[3], 1)
    box.fill:SetColorTexture(fill[1], fill[2], fill[3], 1)
    box.fill:ClearAllPoints()
    box.fill:SetPoint("TOPLEFT", box, "TOPLEFT", inset, -inset)
    box.fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -inset, inset)
end

local function _UpdateBoxAppearance(box, turnedInQuestId)
    local completed = _IsCompletedQuest(box.questId)
    local inQuestLog = not completed and box.questId ~= turnedInQuestId and C_QuestLog.IsOnQuest(box.questId)
    local unavailable = not (completed or inQuestLog) and JourneyQuestCategories.IsUnavailable(box.questId)
    local color, fill = box.breadcrumb and BLUE or SLATE, QUEST_FILL
    if completed then
        color, fill = GREEN, COMPLETED_QUEST_FILL
    elseif inQuestLog then
        color, fill = GOLD, ACTIVE_QUEST_FILL
    elseif unavailable then
        color, fill = RED, UNAVAILABLE_QUEST_FILL
    end
    local width = box.isCurrent and SELECTED_BOX_BORDER_WIDTH or 1
    _SetBoxColors(box, color, fill, width)
end

---Recheck each visible quest since another quest's status can unlock or block it.
---@param turnedInQuestId QuestId? A turn-in can arrive before the game removes the quest from the log.
function JourneyChainDiagram.RefreshQuestState(turnedInQuestId)
    if JourneyChainView.Refresh then JourneyChainView.Refresh(turnedInQuestId) end
    if not window or not window:IsShown() then return end
    for _, box in ipairs(window.canvas.boxes) do
        if box:IsShown() then _UpdateBoxAppearance(box, turnedInQuestId) end
    end
end

local function _GetRankProfession(ranks)
    if not ranks or #ranks == 0 then return end
    local profession = ranks[1][1]
    for _, rank in ipairs(ranks) do
        -- A choice of professions or a forbidden rank does not require a specific profession.
        if rank[1] ~= profession or rank[2] <= 0 then return end
    end
    return profession
end

local function _SetProfessionPictures(graph)
    local quests, counts = {}, {}
    for _, node in ipairs(graph.nodes) do
        if node.id then
            local skill = QuestieDB.QueryQuestSingle(node.id, "requiredSkill")
            local ranks = QuestieDB.QueryQuestSingle(node.id, "requiredRanks")
            local specialization = QuestieDB.QueryQuestSingle(node.id, "requiredSpecialization")
            local professions = {}
            for _, id in pairs({skill and skill[1], _GetRankProfession(ranks), QuestieProfessions.GetSpecializationProfession(specialization)}) do
                if not _Contains(professions, id) then
                    professions[#professions + 1] = id
                    counts[id] = (counts[id] or 0) + 1
                end
            end
            table.sort(professions)
            quests[#quests + 1] = {node = node, professions = professions}
        end
    end
    for _, quest in ipairs(quests) do
        local pictures = {}
        for _, id in ipairs(quest.professions) do
            if counts[id] < #quests then pictures[#pictures + 1] = QuestieProfessions.GetProfessionIcon(id) end
        end
        quest.node.professionPictures = pictures
    end
end

local function _GetRequirementPictures(node, races, classes, showFactions)
    local pictures = {}
    local alliance, horde = QuestieDB.raceKeys.ALL_ALLIANCE, QuestieDB.raceKeys.ALL_HORDE
    local factionWide = races == alliance or races == horde
    local crest, routeCrest
    if showFactions and node.requiredFaction then
        crest = Questie.icons[FACTION_ICON_KEYS[node.requiredFaction]]
        if factionWide or node.faction then routeCrest = crest end
    end
    if not C_CreatureInfo then return node.professionPictures, routeCrest end
    if races > 0 and not factionWide then
        -- The DB's race mask includes high bits for Skyborne that the client's bit library would discard.
        local ids = {}
        local factionMask = node.requiredFaction == "Alliance" and alliance or horde
        local factionRaces = 0
        for raceId, mask in pairs(LibQuestieDB.Enum.raceMaskById) do
            if math.floor(races / mask) % 2 == 1 then
                ids[#ids + 1] = raceId
                if math.floor(factionMask / mask) % 2 == 1 then factionRaces = factionRaces + mask end
            end
        end
        if crest and #ids > 1 and factionRaces == races then
            pictures[#pictures + 1] = crest
            routeCrest = nil
        else
            table.sort(ids)
            for _, raceId in ipairs(ids) do
                local race = C_CreatureInfo.GetRaceInfo(raceId)
                if race then
                    pictures[#pictures + 1] = JourneyIcon.GetRacePicture(raceId, race.clientFileString)
                end
            end
        end
    end
    local classId = 1
    while classes > 0 do
        if classes % 2 == 1 then
            local class = C_CreatureInfo.GetClassInfo(classId)
            if class then pictures[#pictures + 1] = JourneyIcon.GetClassPicture(class.classFile) end
        end
        classId = classId + 1
        classes = math.floor(classes / 2)
    end
    for _, picture in ipairs(node.professionPictures) do pictures[#pictures + 1] = picture end
    return pictures, routeCrest
end

local function _SetRequirementPictures(graph)
    local allRaces = QuestieDB.raceKeys.ALL_ALLIANCE + QuestieDB.raceKeys.ALL_HORDE
    local debugEnabled = Questie.db.profile.debugEnabled
    local quests = {}
    local showFactions, showRaces, showClasses = false, false, false
    local classMask, multipleClassMasks
    for _, node in ipairs(graph.nodes) do
        if node.id then
            local races = QuestieDB.QueryQuestSingle(node.id, "requiredRaces") or 0
            if races < 0 or races == allRaces then races = 0 end
            local classes = _GetRequiredClasses(node.id)
            if classes > 0 then
                multipleClassMasks = multipleClassMasks or (classMask ~= nil and classes ~= classMask)
                classMask = classes
            end
            local first = quests[1]
            if first then
                -- Different race masks can still belong to the same faction. A shared quest has no requiredFaction.
                showFactions = showFactions or node.requiredFaction ~= first.node.requiredFaction
                showRaces = showRaces or races ~= first.races
                showClasses = showClasses or classes ~= first.classes
            end
            quests[#quests + 1] = {node = node, races = races, classes = classes}
        end
    end
    -- A class badge adds no distinction when its only other version was on the filtered faction route.
    if not debugEnabled and not multipleClassMasks and classMask and graph.hiddenFactionClasses[classMask] then
        showClasses = false
    end
    for _, quest in ipairs(quests) do
        local node = quest.node
        node.requirementPictures, node.factionIcon = _GetRequirementPictures(node,
            showRaces and quest.races or 0, showClasses and quest.classes or 0, debugEnabled and showFactions)
    end
end

local function _DrawEmblems(box, faction, pictures)
    local factionCount = faction and 1 or 0
    local total = factionCount + #pictures
    local displayed = math.min(total, MAX_EMBLEMS)
    local firstRowPictures = EMBLEM_COLUMNS - factionCount
    local size = total > EMBLEM_COLUMNS and 14 or 18
    local stride = size + 2
    local function Place(emblem, slot)
        local row = math.floor((slot - 1) / EMBLEM_COLUMNS)
        local rowSize = math.min(EMBLEM_COLUMNS, displayed - row * EMBLEM_COLUMNS)
        local column = rowSize - 1 - (slot - 1) % EMBLEM_COLUMNS
        emblem:ClearAllPoints()
        emblem:SetPoint("TOPRIGHT", -7 - column * stride, -6 - row * stride)
        emblem:SetSize(size, size)
    end

    box.factionIcon:SetShown(faction ~= nil)
    if faction then
        Place(box.factionIcon, math.min(total, EMBLEM_COLUMNS))
        box.factionIcon:SetTexture(faction)
    end
    local overflow = total > MAX_EMBLEMS and total - MAX_EMBLEMS + 1
    local shown = overflow and MAX_EMBLEMS - 1 - factionCount or #pictures
    for index = 1, shown do
        local icon = box.requirementIcons[index] or box:CreateTexture(nil, "ARTWORK")
        box.requirementIcons[index] = icon
        Place(icon, index <= firstRowPictures and index or index + factionCount)
        JourneyIcon.SetPicture(icon, pictures[index])
        icon:Show()
    end
    for index = shown + 1, #box.requirementIcons do box.requirementIcons[index]:Hide() end

    if overflow then
        box.requirementOverflow = box.requirementOverflow or box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        Place(box.requirementOverflow, MAX_EMBLEMS)
        box.requirementOverflow:SetWidth(22)
        box.requirementOverflow:SetJustifyH("RIGHT")
        box.requirementOverflow:SetText("+" .. overflow)
        box.requirementOverflow:Show()
    elseif box.requirementOverflow then
        box.requirementOverflow:Hide()
    end
    return math.min(total, EMBLEM_COLUMNS) * stride + (overflow and 8 or 0)
end

local function _DrawNode(canvas, index, node, currentId, onSelectQuest)
    local box = canvas.boxes[index]
    if not box then
        box = CreateFrame("Button", nil, canvas)
        box:EnableMouse(true)
        box:RegisterForClicks("LeftButtonUp")
        canvas.boxes[index] = box
        box:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        _CreateBoxTextures(box)
        box.factionIcon = box:CreateTexture(nil, "ARTWORK")
        box.requirementIcons = {}
        box.label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.label:SetWordWrap(true)
        box:SetScript("OnMouseUp", function(self, button)
            if button == "RightButton" and self:IsMouseOver() and self.step.onClick then
                GameTooltip:Hide()
                self.step.onClick()
            end
        end)
        box:SetScript("OnClick", function(self)
            GameTooltip:Hide()
            if self.selectQuest then
                -- Refocusing can change which prerequisites fit. Keep this box under the cursor.
                local _, _, _, x, y = self:GetPoint(1)
                local scroll = window.scroll
                self.selectQuest(self.questId, {x = x + canvas.offsetX - scroll:GetHorizontalScroll(), y = -y - scroll:GetVerticalScroll()})
            end
        end)
        box:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.step.showTooltip then self.step.showTooltip() else GameTooltip:SetText(self.step.text) end
            if self.breadcrumb then GameTooltip:AddLine(l10n("Breadcrumb Quests"), BLUE[1], BLUE[2], BLUE[3]) end
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        box:HookScript("OnHide", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end
    local isCurrent = node.id == currentId
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", canvas, "TOPLEFT", node.x, -node.y)
    box:SetSize(node.width, BOX_HEIGHT)
    box.step = node.step
    box.questId = node.id
    box.isCurrent = isCurrent
    box.selectQuest = not isCurrent and onSelectQuest or nil
    box.breadcrumb = node.breadcrumb
    local emblemWidth = _DrawEmblems(box, node.factionIcon, node.requirementPictures)
    _UpdateBoxAppearance(box)
    box.label:ClearAllPoints()
    box.label:SetPoint("TOPLEFT", 8, -5)
    box.label:SetPoint("BOTTOMRIGHT", -8 - emblemWidth, 5)
    box.label:SetJustifyH("LEFT")
    box.label:SetText(box.step.text)
    box:Show()
end

local function _Pan(scroll, x, y)
    x = math.min(scroll:GetHorizontalScrollRange(), math.max(0, x))
    y = math.min(scroll:GetVerticalScrollRange(), math.max(0, y))
    if scroll.drawWires then scroll.drawWires(x, y) end
    scroll:SetHorizontalScroll(x)
    scroll:SetVerticalScroll(y)
end

local function _CreateLegend(content)
    local legend = CreateFrame("Frame", nil, content)
    legend:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 6, 1)
    legend:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -6, 1)
    local divider = legend:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", legend, "TOPLEFT")
    divider:SetPoint("TOPRIGHT", legend, "TOPRIGHT")
    divider:SetHeight(1)
    divider:SetColorTexture(0.53, 0.43, 0.31, 0.45)

    local keys = {
        {label = l10n("Available"), color = SLATE, fill = QUEST_FILL},
        {label = l10n("Active"), color = GOLD, fill = ACTIVE_QUEST_FILL},
        {label = l10n("Completed"), color = GREEN, fill = COMPLETED_QUEST_FILL},
        {label = l10n("Unavailable"), color = RED, fill = UNAVAILABLE_QUEST_FILL},
        {label = l10n("Pre Quests"), color = GOLD, startsRow = true},
        {label = l10n("Breadcrumb Quests"), color = BLUE},
        {label = l10n("Parent to child quest"), color = PURPLE},
        {label = l10n("in your quest log or finished"), color = TEAL},
        {label = l10n("At least one"), color = {1, 1, 1}, pattern = LINE_PATTERNS.OR},
        {label = l10n("Exactly one"), color = {1, 1, 1}, pattern = LINE_PATTERNS.XOR},
    }
    local rowHeight = 18
    -- Use a whole number of screen pixels so fractional row positions cannot change the swatch thickness.
    local thickness = PixelUtil.GetNearestPixelSize(LINE_THICKNESS, legend:GetEffectiveScale(), 1)
    local sampleTop = (rowHeight - thickness) / 2
    legend.items = {}
    for _, key in ipairs(keys) do
        local sampleWidth = key.fill and 16 or 32
        local item = CreateFrame("Frame", nil, legend)
        item.startsRow = key.startsRow
        table.insert(legend.items, item)
        local label = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", item, "LEFT", sampleWidth + 7, 0)
        label:SetText(key.label)
        local width = sampleWidth + 7 + math.ceil(label:GetStringWidth())
        item:SetSize(width, rowHeight)
        if key.fill then
            local swatch = CreateFrame("Frame", nil, item)
            swatch:SetPoint("LEFT", item, "LEFT", 0, 0)
            swatch:SetSize(sampleWidth, 12)
            _CreateBoxTextures(swatch)
            _SetBoxColors(swatch, key.color, key.fill, 1)
        else
            _Segment(item, 0, sampleTop, sampleWidth, sampleTop, key.color, key.pattern, nil, nil, thickness)
        end
    end
    return legend
end

local function _LayoutLegend(legend, availableWidth)
    local itemGap, rowHeight = 22, legend.items[1]:GetHeight()
    local row = {width = 0}
    local rows = {row}
    for _, item in ipairs(legend.items) do
        local width = item:GetWidth()
        if #row > 0 and (item.startsRow or row.width + itemGap + width > availableWidth) then
            row = {width = 0}
            rows[#rows + 1] = row
        end
        row.width = row.width + width + (#row > 0 and itemGap or 0)
        row[#row + 1] = item
    end
    for index, items in ipairs(rows) do
        local x = -items.width / 2
        for _, item in ipairs(items) do
            item:SetPoint("TOPLEFT", legend, "TOP", x, -4 - (index - 1) * rowHeight)
            x = x + item:GetWidth() + itemGap
        end
    end
    legend:SetHeight(4 + #rows * rowHeight)
end

local function _GetDefaultSize()
    return math.min(760, UIParent:GetWidth() - 48), math.min(720, UIParent:GetHeight() - 48)
end

local function _CreateWindow()
    local frame
    local function Reflow(resetPan)
        local request = frame.chainRequest
        if request and request.position and frame:IsShown() then
            local y
            if not resetPan then
                y = frame.scroll:GetVerticalScroll()
                if math.abs(y - request.defaultY) < 1 then y = nil end
            end
            request.position(y)
        end
    end

    local width, height = _GetDefaultSize()
    frame = QuestieOptionsWindow.Create({
        name = "QuestieJourneyChainDiagramFrame",
        title = l10n("Chain"),
        strata = "FULLSCREEN_DIALOG", -- Match Journey, with the popup above its content.
        isPopup = true,
        width = width,
        height = height,
        minWidth = 550,
        minHeight = 400,
    })
    local content = frame.canvasContainer
    frame.legend = _CreateLegend(content)
    _LayoutLegend(frame.legend, width - 32)
    frame:HookScript("OnSizeChanged", function(_, newWidth)
        _LayoutLegend(frame.legend, newWidth - 32)
    end)
    frame.resizeGrip:SetScript("OnDoubleClick", function()
        local defaultWidth, defaultHeight = _GetDefaultSize()
        frame:SetSize(defaultWidth, defaultHeight)
        Reflow(true)
    end)

    local scroll = CreateFrame("ScrollFrame", nil, content)
    scroll:SetPoint("TOPLEFT", 2, -8)
    scroll:SetPoint("BOTTOMRIGHT", frame.legend, "TOPRIGHT", 4, 6)
    scroll:EnableMouse(true)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local x, y = self:GetHorizontalScroll(), self:GetVerticalScroll()
        if IsShiftKeyDown() or self:GetVerticalScrollRange() == 0 then
            x = x - delta * 66
        else
            y = y - delta * 66
        end
        _Pan(self, x, y)
    end)
    scroll:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local x, y = GetCursorPosition()
        local left, top = self:GetHorizontalScroll(), self:GetVerticalScroll()
        self:SetScript("OnUpdate", function(view)
            if not IsMouseButtonDown("LeftButton") then
                view:SetScript("OnUpdate", nil)
                return
            end
            local cursorX, cursorY = GetCursorPosition()
            local scale = view:GetEffectiveScale()
            _Pan(view, left + (x - cursorX) / scale, top + (cursorY - y) / scale)
        end)
    end)
    scroll:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        self.drawWires = nil
    end)
    -- The scroll child supplies the margins. Move the whole drawing inside it
    -- as the viewport changes, without laying out quests or routing wires again.
    local margins = CreateFrame("Frame", nil, scroll)
    margins:SetSize(1, 1)
    scroll:SetScrollChild(margins)
    local canvas = CreateFrame("Frame", nil, margins)
    canvas.boxes = {}
    frame.scroll, frame.canvas = scroll, canvas
    scroll:HookScript("OnSizeChanged", function() Reflow(false) end)
    frame:HookScript("OnHide", function() frame.chainRequest = nil end)
    return frame
end

local function _GetMainChainRows(graph)
    -- Follow explicit next steps at forks. Score mutually exclusive alternatives
    -- together so a next-quest hint can favor the fork without favoring one of its branches.
    local nextThroughJunction = {}
    for row = #graph.rows, 1, -1 do
        for _, node in ipairs(graph.rows[row]) do
            node.chainScore = 0
            local continuation, forkScores
            for _, edge in ipairs(node.outgoing) do
                -- An unbranched breadcrumb can continue the centerline without
                -- changing its optional relationship in the rendered diagram.
                local soleBreadcrumb = #node.outgoing == 1 and edge.kind == "breadcrumb" and edge.to.id
                if edge.kind == "required" or edge.kind == "next" or soleBreadcrumb then
                    edge.to.hasChainPredecessor = true
                    edge.chainScore = 1 + edge.to.chainScore
                    if node.nextId then
                        if edge.to.id == node.nextId then
                            continuation = edge
                        elseif edge.to.operator then
                            for _, output in ipairs(edge.to.outgoing) do
                                if output.to.id == node.nextId then
                                    nextThroughJunction[edge] = output
                                    edge.chainScore = 1 + output.chainScore
                                    continuation = edge
                                    break
                                end
                            end
                        end
                        if edge == continuation then edge.chainScore = edge.chainScore + #graph.nodes end
                    end
                    node.chainScore = math.max(node.chainScore, edge.chainScore)
                    if edge.exclusiveFork then
                        forkScores = forkScores or {}
                        local fork = edge.exclusiveFork
                        forkScores[fork] = math.max(forkScores[fork] or 0, edge.chainScore)
                    end
                end
            end
            if forkScores then
                for _, edge in ipairs(node.outgoing) do
                    if edge.exclusiveFork then edge.chainScore = forkScores[edge.exclusiveFork] end
                end
            end
            if continuation then
                node.chainScore = continuation.chainScore
                for _, edge in ipairs(node.outgoing) do
                    if edge ~= continuation and (not continuation.exclusiveFork or edge.exclusiveFork ~= continuation.exclusiveFork) then
                        edge.chainScore = nil
                    end
                end
            end
        end
    end

    local best = 0
    for _, node in ipairs(graph.nodes) do
        if not node.hasChainPredecessor then best = math.max(best, node.chainScore) end
    end
    if best == 0 then return {}, nextThroughJunction end

    -- When several equally strong paths diverge, only center rows where they agree.
    local centers, ambiguous = {}, {}
    local function Mark(row, point)
        if centers[row] and centers[row] ~= point then ambiguous[row] = true end
        centers[row] = point
    end
    local function Visit(node, preferred)
        Mark(node.row, node)
        for _, edge in ipairs(node.outgoing) do
            if not edge.onMainChain and (edge == preferred or (not preferred and edge.chainScore == node.chainScore)) then
                edge.onMainChain = true
                for index, point in ipairs(edge.waypoints) do Mark(node.row + index, point) end
                Visit(edge.to, nextThroughJunction[edge])
            end
        end
    end
    for _, node in ipairs(graph.nodes) do
        if not node.hasChainPredecessor and node.chainScore == best then Visit(node) end
    end
    for row in pairs(ambiguous) do centers[row] = nil end
    return centers, nextThroughJunction
end

local function _PlaceTrailingBranches(rows, lastCenter)
    -- A side branch can outlast the central path. Keep it on its side even
    -- when it is the only quest left in a row.
    for rowIndex = lastCenter + 1, #rows do
        local row, ranks = rows[rowIndex], {}
        for _, point in ipairs(rows[rowIndex - 1]) do
            for _, nextPoint in ipairs(point.layoutNext) do
                ranks[nextPoint] = (ranks[nextPoint] or 0) + point.layoutColumn
            end
        end
        local left, right = 0, 0
        for _, point in ipairs(row) do
            local rank = ranks[point] or 0
            if rank < 0 then left = left + 1 end
            if rank > 0 then right = right + 1 end
        end
        if left + right == #row then
            local nextRight = 1
            for _, point in ipairs(row) do
                if ranks[point] < 0 then
                    point.layoutColumn = -left
                    left = left - 1
                else
                    point.layoutColumn = nextRight
                    nextRight = nextRight + 1
                end
            end
        end
    end
end

local function _GetCenterSlot(row, column, preferredSlot)
    if column == preferredSlot then return column end

    -- Center the main path where doing so does not add crossings in the next row gap.
    -- Swapping neighbors adds a crossing for each pair of destinations already in order,
    -- and removes one for each pair in reverse order. Shared destinations have ordered ports.
    local bestSlot, bestCrossings, addedCrossings = column, 0, 0
    local direction = preferredSlot > column and 1 or -1
    for slot = column + direction, preferredSlot, direction do
        for _, target in ipairs(row[column].layoutNext) do
            for _, otherTarget in ipairs(row[slot].layoutNext) do
                local order = (otherTarget.layoutColumn - target.layoutColumn) * direction
                if order > 0 then
                    addedCrossings = addedCrossings + 1
                elseif order < 0 then
                    addedCrossings = addedCrossings - 1
                end
            end
        end
        if addedCrossings <= bestCrossings then
            bestSlot, bestCrossings = slot, addedCrossings
        end
    end
    return bestSlot
end

local function _KeepChildChoicesTogether(row, center, middle)
    if not center or not center.waypoint then return middle end
    local groups, byJunction = {}, {}
    local afterCenter = false
    for _, point in ipairs(row) do
        if point == center then afterCenter = true end
        for _, edge in ipairs(point.incoming or {}) do
            local junction = edge.from
            if edge.kind == "parent" and junction.operator == "XOR" and junction.row + 1 == point.row
                and junction.incoming[1].from == center.routeFrom then
                local group = byJunction[junction]
                if not group then
                    group = {points = {}, left = 0, right = 0}
                    byJunction[junction] = group
                    groups[#groups + 1] = group
                end
                group.points[#group.points + 1] = point
                if afterCenter then group.right = group.right + 1 else group.left = group.left + 1 end
            end
        end
    end
    for _, group in ipairs(groups) do
        if group.left > 0 and group.right > 0 then
            -- Keep the sibling boxes on one side of the parent's other connector.
            -- Move as few boxes as possible, using the right side on a tie.
            local moveRight = group.left <= group.right
            local anchor = group.points[moveRight and group.left + 1 or group.left]
            local moving = {}
            local first = moveRight and 1 or group.left + 1
            local last = moveRight and group.left or #group.points
            for index = first, last do
                moving[group.points[index]] = true
            end
            local slot
            for index = #row, 1, -1 do
                if moving[row[index]] then table.remove(row, index) end
            end
            for index, point in ipairs(row) do
                if point == anchor then slot = index + (moveRight and 0 or 1) end
            end
            for _, point in ipairs(group.points) do
                if moving[point] then
                    table.insert(row, slot, point)
                    slot = slot + 1
                end
            end
            middle = middle + (moveRight and -group.left or group.right)
        end
    end
    return middle
end

local function _GetNestedChoiceCenter(row, center)
    for _, input in ipairs(center.routeTo.incoming) do
        local choice = input.from
        if choice.operator then
            local first, last, outside
            for column, point in ipairs(row) do
                if point.id then
                    local feedsChoice
                    for _, edge in ipairs(point.outgoing) do
                        if edge.to == choice then feedsChoice = true end
                    end
                    if feedsChoice then
                        first, last = first or column, column
                    else
                        outside = true
                    end
                end
            end
            -- Balance a row occupied by alternatives around their own midpoint, excluding through-wires.
            if first and last > first and not outside then return (first + last) / 2 end
        end
    end
end

local function _CenterSharedChoiceTargets(row)
    local choice, largest, tied = nil, 1, false
    for _, node in ipairs(row) do
        local input = node.id and #node.incoming == 1 and node.incoming[1]
        if input and input.kind == "required" then
            local source = input.from
            if source.operator == "OR" or source.operator == "XOR" then
                if #source.outgoing > largest then
                    choice, largest, tied = source, #source.outgoing, false
                elseif #source.outgoing == largest and source ~= choice then
                    tied = true
                end
            end
        end
    end
    if not choice or tied or largest == #row then return end

    local first, last, targets = nil, nil, 0
    for column, node in ipairs(row) do
        local input = node.id and #node.incoming == 1 and node.incoming[1]
        if input and input.from == choice then
            first, last, targets = first or column, column, targets + 1
        elseif not node.terminalSideQuest and (not input or not input.from.operator or #node.outgoing > 0) then
            return
        end
    end
    if targets ~= largest or last - first + 1 ~= targets then return end

    -- Balance the boxes around the shared choices while keeping direct terminal branches close to their sources.
    for column = first - 1, 1, -1 do
        if first - 1 <= #row - last + 1 then break end
        if not row[column].terminalSideQuest then
            table.insert(row, table.remove(row, column))
            first, last = first - 1, last - 1
        end
    end
    for column = last + 1, #row do
        if #row - last <= first then break end
        if not row[column].terminalSideQuest then
            table.insert(row, 1, table.remove(row, column))
            first, last = first + 1, last + 1
        end
    end

    -- Put direct side quests outside the other choice junctions' targets.
    -- Wires to those quests can then pass around the junctions on their way down.
    local index = first - 1
    for column = index, 1, -1 do
        local node = row[column]
        if #node.incoming == 1 and node.incoming[1].from.operator then
            table.remove(row, column)
            table.insert(row, index, node)
            index = index - 1
        end
    end
    index = last + 1
    for column = index, #row do
        local node = row[column]
        if #node.incoming == 1 and node.incoming[1].from.operator then
            table.remove(row, column)
            table.insert(row, index, node)
            index = index + 1
        end
    end
    return (first + last) / 2
end

local function _GetParallelContinuations(row, nextThroughJunction)
    local choice, targets, continuations = nil, {}, {}
    for _, node in ipairs(row) do
        local continuation
        for _, input in ipairs(node.outgoing or {}) do
            local output = nextThroughJunction[input]
            if output and input.kind == "required" and (input.to.operator == "OR" or input.to.operator == "XOR") then
                continuation = output
                break
            end
        end
        if not continuation or (choice and continuation.from ~= choice) or targets[continuation.to]
            or not continuation.to.layoutColumn then return end
        choice = continuation.from
        continuations[node] = continuation.to
        targets[continuation.to] = true
    end
    if choice and #row == #choice.outgoing then return continuations end
end

local function _MoveTerminalQuests(rows, centers)
    for rowIndex = 2, #rows do
        local row = rows[rowIndex]
        local center = centers[rowIndex]
        local middle = 1 - row[1].layoutColumn
        local sources = {}
        for _, point in ipairs(rows[rowIndex - 1]) do
            for _, target in ipairs(point.layoutNext) do
                sources[target] = sources[target] or {}
                table.insert(sources[target], point.layoutColumn)
            end
        end

        local movedRight = {}
        local index = 1
        while index <= #row do
            local node = row[index]
            local input = node.id and #node.incoming == 1 and node.incoming[1]
            local bestSlot, bestDelta = index, 0
            if input and input.from.id and input.from.row == rowIndex - 1
                and #node.outgoing == 0 and node ~= center and not movedRight[node] then
                -- A leaf has no wires below this row. Move it across other targets only
                -- when the resulting port order removes crossings in the gap above it.
                local source = input.from.layoutColumn
                for _, direction in ipairs({-1, 1}) do
                    local delta = 0
                    for slot = index + direction, direction == -1 and 1 or #row, direction do
                        for _, other in ipairs(sources[row[slot]] or {}) do
                            local order = (other - source) * direction
                            if order > 0 then delta = delta + 1 end
                            if order < 0 then delta = delta - 1 end
                        end
                        if delta < bestDelta then bestSlot, bestDelta = slot, delta end
                    end
                end
            end
            if bestSlot ~= index then
                table.remove(row, index)
                table.insert(row, bestSlot, node)
            end
            if bestSlot > index then
                movedRight[node] = true
            else
                index = index + 1
            end
        end
        if center then
            for slot, point in ipairs(row) do
                if point == center then
                    middle = slot
                    break
                end
            end
        end
        for slot, point in ipairs(row) do point.layoutColumn = slot - middle end
    end
end

local function _OrderRows(graph)
    local rows = {}
    for rowIndex, row in ipairs(graph.rows) do
        rows[rowIndex] = {}
        for _, node in ipairs(row) do
            node.layoutNext = {}
            if node.operator then
                local source = node.incoming[1].from
                node.layoutKey = ("%010d:%s:%010d"):format(node.firstTargetId, node.operator, source.id or source.firstTargetId)
            else
                node.layoutKey = ("%010d"):format(node.id)
            end
            table.insert(rows[rowIndex], node)
        end
    end

    -- Reserve a slot in every row a long connector passes through. That slot takes part
    -- in the ordering just like a quest, keeping the connector alongside its branch.
    for _, edge in ipairs(graph.edges) do
        edge.chainScore, edge.onMainChain = nil, nil
        edge.waypoints = {}
        local previous = edge.from
        for rowIndex = edge.from.row + 1, edge.to.row - 1 do
            local point = {
                waypoint = true, row = rowIndex, layoutNext = {}, routeFrom = edge.from, routeTo = edge.to,
                layoutKey = edge.from.layoutKey .. ">" .. edge.to.layoutKey,
            }
            table.insert(rows[rowIndex], point)
            table.insert(edge.waypoints, point)
            table.insert(previous.layoutNext, point)
            previous = point
        end
        table.insert(previous.layoutNext, edge.to)
    end

    local centers, nextThroughJunction = _GetMainChainRows(graph)
    local lastCenter
    -- Work from the final row upward so each branch follows its destination's position.
    for rowIndex = #rows, 1, -1 do
        local row = rows[rowIndex]
        local continuations = _GetParallelContinuations(row, nextThroughJunction)
        for _, point in ipairs(row) do
            local sum = 0
            for _, successor in ipairs(point.layoutNext) do sum = sum + successor.layoutColumn end
            point.layoutRank = continuations and continuations[point].layoutColumn or sum / math.max(1, #point.layoutNext)
        end
        table.sort(row, function(a, b)
            if a.layoutRank ~= b.layoutRank then return a.layoutRank < b.layoutRank end
            if a.waypoint ~= b.waypoint then return a.waypoint == true end
            return a.layoutKey < b.layoutKey
        end)
        local middle = (#row + 1) / 2
        for column, point in ipairs(row) do
            if point == centers[rowIndex] then
                lastCenter = lastCenter or rowIndex
                local preferredSlot = math.max(math.floor(middle), math.min(column, math.ceil(middle)))
                local centralSlot = _GetCenterSlot(row, column, preferredSlot)
                table.remove(row, column)
                table.insert(row, centralSlot, point)
                middle = centralSlot
                break
            end
        end
        local nestedCenter
        if not centers[rowIndex] or centers[rowIndex].waypoint then
            for _, point in ipairs(row) do
                if point.waypoint and point.routeTo.nestedPrerequisites then
                    nestedCenter = _GetNestedChoiceCenter(row, point)
                    if nestedCenter then break end
                end
            end
        end
        if nestedCenter then
            middle = nestedCenter
            centers[rowIndex] = nil
        elseif not centers[rowIndex] then
            middle = _CenterSharedChoiceTargets(row) or middle
        else
            middle = _KeepChildChoicesTogether(row, centers[rowIndex], middle)
        end
        for column, point in ipairs(row) do point.layoutColumn = column - middle end
    end
    _MoveTerminalQuests(rows, centers)
    if lastCenter then _PlaceTrailingBranches(rows, lastCenter) end
    return rows, centers
end

local function _CenterX(point)
    return point.x + point.width / 2
end

local function _GetRowGaps(rows, graph)
    -- Each hop crosses one row gap. Count it once, even on long connections with many waypoints.
    local turns = {}
    local function CountTurn(row, startX, endX)
        if startX ~= endX then turns[row] = (turns[row] or 0) + 1 end
    end
    for _, edge in ipairs(graph.edges) do
        local row, x = edge.from.row, edge.exitX
        for _, point in ipairs(edge.waypoints) do
            local nextX = _CenterX(point)
            CountTurn(row, x, nextX)
            row, x = point.row, nextX
        end
        if not edge.from.directBus and not edge.to.directBus then CountTurn(row, x, edge.entryX) end
    end

    local gaps = {}
    for row = 1, #rows - 1 do
        gaps[row] = math.max(ROW_GAP, TURN_TOP_INSET + TURN_BOTTOM_INSET + ((turns[row] or 0) + 1) * 4)
    end
    return gaps
end

local function _AddPoint(points, x, y)
    local last, previous = points[#points], points[#points - 1]
    if last.x == x and last.y == y then return end
    if previous and ((previous.x == last.x and last.x == x) or (previous.y == last.y and last.y == y)) then
        last.x, last.y = x, y
    else
        points[#points + 1] = {x = x, y = y}
    end
end

local function _Crosses(a, b, c, d, inset)
    if a.x == b.x and c.y == d.y then
        return a.x > math.min(c.x, d.x) + inset and a.x < math.max(c.x, d.x) - inset
            and c.y > a.y + inset and c.y < b.y - inset
    elseif a.y == b.y and c.x == d.x then
        return _Crosses(c, d, a, b, inset)
    end
    return false
end

local function _GetCrossings(graph, edge, allowedJunctions)
    local crossings = {}
    for _, other in ipairs(graph.edges) do
        if other ~= edge and other.points[1].y < edge.points[#edge.points].y
            and edge.points[1].y < other.points[#other.points].y then
            for index = 2, #edge.points do
                for i = 2, #other.points do
                    if _Crosses(edge.points[index - 1], edge.points[index], other.points[i - 1], other.points[i], 0) then
                        if allowedJunctions and not allowedJunctions[_GetSegmentJunction(edge, index)]
                            and not allowedJunctions[_GetSegmentJunction(other, i)] then return end
                        crossings[other] = (crossings[other] or 0) + 1
                    end
                end
            end
        end
    end
    return crossings
end

local function _IsRouteClear(graph, edge, points, siblings, crossings)
    local clearance = 4 -- Leave room for the line and its arrowhead.
    local usedCrossings = crossings and {}
    for index = 2, #points do
        local from, to = points[index - 1], points[index]
        local left = math.min(from.x, to.x) - clearance
        local right = math.max(from.x, to.x) + clearance
        local top, bottom = from.y - clearance, to.y + clearance
        for _, node in ipairs(graph.nodes) do
            if node ~= edge.from and node ~= edge.to and node.x < right and node.x + node.width > left
                and node.y < bottom and node.y + (node.id and BOX_HEIGHT or 0) > top then
                return false
            end
        end
        for _, other in ipairs(graph.edges) do
            local sharesJunction = (edge.from.operator and (other.to == edge.from or other.from == edge.from))
                or (edge.to.operator and (other.to == edge.to or other.from == edge.to))
            local sharesFork = siblings and siblings[other]
            if other ~= edge and not sharesJunction and not sharesFork and other.from.y < bottom and other.points[#other.points].y > top then
                for i = 2, #other.points do
                    local a, b = other.points[i - 1], other.points[i]
                    if a.y > bottom then break end
                    if b.y >= top and math.min(a.x, b.x) <= right and math.max(a.x, b.x) >= left then
                        if not crossings or not _Crosses(from, to, a, b, clearance)
                            or (usedCrossings[other] or 0) >= (crossings[other] or 0) then
                            return false
                        end
                        usedCrossings[other] = (usedCrossings[other] or 0) + 1
                    end
                end
            end
        end
    end
    return true, usedCrossings
end

local function _ShortcutBetween(graph, edge, first, last, budget)
    local points = edge.points
    local from, to = points[first], points[last]
    -- Both ends are vertical segments. Try the existing turn heights from the
    -- bottom up, so the route can stay straight for as long as space permits.
    for index = last - 1, first + 1, -2 do
        if budget.remaining == 0 then return end
        budget.remaining = budget.remaining - 1
        local bend = points[index].y
        local shortcut = {{x = from.x, y = from.y}}
        _AddPoint(shortcut, from.x, bend)
        _AddPoint(shortcut, to.x, bend)
        _AddPoint(shortcut, to.x, to.y)
        if _IsRouteClear(graph, edge, shortcut) then return shortcut end
    end
end

local function _SimplifyRoute(graph, edge, budget)
    local points = edge.points
    if #points <= 2 then return end

    local start, finish = points[1], points[#points]
    local target = edge.to

    -- Only a junction can run horizontally from its origin. Quest boxes exit downward.
    if edge.from.operator and target.id and start.x ~= finish.x then
        local shortcut = {start, {x = finish.x, y = start.y}, finish}
        if _IsRouteClear(graph, edge, shortcut) then
            edge.points = shortcut
            return
        end
    end

    -- Row waypoints reserve space for a connector during layout. Once the
    -- positions are known, a connector can bypass waypoints along a clear lane.
    local first = 1
    while budget.remaining > 0 and first + 5 <= #points do
        local shortened = false
        if points[first].y < points[first + 1].y then
            for last = #points, first + 5, -1 do
                if budget.remaining == 0 then break end
                local shortcut = points[last - 1].y < points[last].y and _ShortcutBetween(graph, edge, first, last, budget)
                if shortcut then
                    for i = last - 1, first + 1, -1 do table.remove(points, i) end
                    for i = #shortcut - 1, 2, -1 do table.insert(points, first + 1, shortcut[i]) end
                    shortened = true
                    break
                end
            end
        end
        if not shortened then first = first + 1 end
    end
end

local function _StraightenJunctionInputs(graph, junction, budget)
    for _, edge in ipairs(junction.incoming) do
        local points = edge.points
        if #points > 5 and #edge.waypoints > 0 and budget.remaining > 0 then
            budget.remaining = budget.remaining - 1
            -- Shortcuts may retain crossings with the same wires, within their original count.
            local crossings = _GetCrossings(graph, edge)
            local start = points[1]
            local direct = {{x = start.x, y = start.y}}
            _AddPoint(direct, start.x, junction.y)
            _AddPoint(direct, edge.entryX, junction.y)
            local clear, retained = _IsRouteClear(graph, edge, direct, nil, crossings)
            if clear then
                edge.points = direct
                edge.crossingEdges = retained
            else
                -- Use one of the reserved lanes for the entire drop instead of changing lanes every row.
                local bendY = start.y + TURN_TOP_INSET
                for _, waypoint in ipairs(edge.waypoints) do
                    if budget.remaining == 0 then break end
                    budget.remaining = budget.remaining - 1
                    local lane = _CenterX(waypoint)
                    local route = {{x = start.x, y = start.y}}
                    _AddPoint(route, start.x, bendY)
                    _AddPoint(route, lane, bendY)
                    _AddPoint(route, lane, junction.y)
                    _AddPoint(route, edge.entryX, junction.y)
                    clear, retained = _IsRouteClear(graph, edge, route, nil, crossings)
                    if clear then
                        edge.points = route
                        edge.crossingEdges = retained
                        break
                    end
                end
            end
        end
    end
end

local function _JoinJunctionInputs(graph, junction)
    for _, edge in ipairs(junction.incoming) do
        local points = edge.points
        if #points > 2 then
            local start = points[1]
            local direct = {{x = start.x, y = start.y}}
            _AddPoint(direct, start.x, junction.y)
            _AddPoint(direct, edge.entryX, junction.y)
            if _IsRouteClear(graph, edge, direct) then
                edge.points = direct
                edge.crossingEdges = nil
            elseif #points > 3 then
                -- Keep earlier detours when the source cannot drop straight to the junction.
                local approach = {}
                for i = 1, #points - 3 do
                    approach[i] = {x = points[i].x, y = points[i].y}
                end
                _AddPoint(approach, approach[#approach].x, junction.y)
                _AddPoint(approach, edge.entryX, junction.y)
                if _IsRouteClear(graph, edge, approach) then
                    edge.points = approach
                    edge.crossingEdges = nil
                end
            end
        end
    end
end

local function _AlignChoiceInputs(graph, row, budget)
    local junctions, inputs, sources = {}, {}, {}
    local hasSharedSource = false
    for _, node in ipairs(row) do
        if node.operator == "OR" or node.operator == "XOR" then
            local adjacent = true
            for _, edge in ipairs(node.incoming) do
                if not edge.from.id or edge.from.row + 1 ~= node.row then adjacent = false end
            end
            if adjacent then
                junctions[node] = true
                for _, edge in ipairs(node.incoming) do
                    hasSharedSource = hasSharedSource or sources[edge.from] ~= nil
                    sources[edge.from] = true
                    inputs[#inputs + 1] = edge
                end
            end
        end
    end
    if not hasSharedSource or #inputs > budget.remaining then return end
    budget.remaining = budget.remaining - #inputs

    -- Try the routes as a group so the old detours do not block one another's direct approaches.
    local original, crossingCount, pointCount = {}, 0, 0
    for _, edge in ipairs(inputs) do
        original[edge] = edge.points
        pointCount = pointCount + #edge.points
        for _, count in pairs(_GetCrossings(graph, edge)) do crossingCount = crossingCount + count end
    end
    for _, edge in ipairs(inputs) do
        edge.points = {edge.points[1]}
        _AddPoint(edge.points, edge.exitX, edge.to.y)
        _AddPoint(edge.points, edge.entryX, edge.to.y)
        pointCount = pointCount - #edge.points
    end

    local aligned = pointCount > 0
    for _, edge in ipairs(inputs) do
        if not aligned then break end
        local crossings = _GetCrossings(graph, edge, junctions)
        if crossings then
            for _, count in pairs(crossings) do crossingCount = crossingCount - count end
        end
        aligned = crossings ~= nil and crossingCount >= 0 and _IsRouteClear(graph, edge, edge.points, nil, crossings)
    end
    if aligned then
        for junction in pairs(junctions) do junction.alignedInputs = true end
    else
        for _, edge in ipairs(inputs) do edge.points = original[edge] end
    end
end

local function _GetTerminalBend(graph, edge, turn)
    local start, finish = edge.points[1], edge.points[#edge.points]
    if turn <= start.y or turn >= finish.y then return end
    local route = {start}
    _AddPoint(route, start.x, turn)
    _AddPoint(route, finish.x, turn)
    _AddPoint(route, finish.x, finish.y)
    if _IsRouteClear(graph, edge, route) then return route end
end

local function _AlignTerminalBend(graph, edge)
    local bestTurn, bestRoute = math.huge, nil
    for _, sibling in ipairs(edge.from.outgoing) do
        local junction = sibling.to
        if sibling.kind == edge.kind and junction.row == edge.from.row + 1 and junction.y < bestTurn
            and (junction.operator == "OR" or junction.operator == "XOR") then
            local route = _GetTerminalBend(graph, edge, junction.y)
            if route then bestTurn, bestRoute = junction.y, route end
        end
    end
    if bestRoute then edge.points = bestRoute end
end

local function _JoinBoxOutputs(graph, node, edges)
    local bottom = node.y + BOX_HEIGHT
    local nextRowY = graph.rowY[node.row + 1]
    local forkY = (bottom + nextRowY) / 2
    local onlyExit = #edges == #node.outgoing
    local stemX = onlyExit and _CenterX(node) or (edges[1].exitX + edges[#edges].exitX) / 2
    local siblings, routes = {}, {}
    for _, edge in ipairs(edges) do
        siblings[edge] = true
        if not onlyExit and edge.onMainChain then stemX = edge.exitX end
    end

    local left, right = stemX, stemX
    local contacts = {[stemX] = true}
    for _, edge in ipairs(edges) do
        local points = edge.points
        local branchX, tail = edge.exitX, 2
        -- Move the first sideways turn onto the shared line and keep the rest of the route.
        if #points > 3 and points[2].y == points[3].y and points[2].y < nextRowY then
            branchX, tail = points[3].x, 4
        end
        local route = {{x = branchX, y = forkY}}
        for i = tail, #points do
            _AddPoint(route, points[i].x, points[i].y)
        end
        if branchX ~= stemX then table.insert(route, 1, {x = stemX, y = forkY}) end
        table.insert(route, 1, {x = stemX, y = bottom})
        if points[tail].y < forkY or not _IsRouteClear(graph, edge, route, siblings) then return end
        routes[edge] = route
        contacts[branchX] = true
        left, right = math.min(left, branchX), math.max(right, branchX)
    end

    for _, edge in ipairs(edges) do
        edge.points = routes[edge]
        edge.exitX = stemX
        edge.sharedSegments = edge.points[2].y == edge.points[3].y and 2 or 1
    end
    graph.forks[#graph.forks + 1] = {
        x = stemX, top = bottom, y = forkY, left = left, right = right,
        contacts = contacts, kind = edges[1].kind, exclusive = edges[1].exclusiveFork ~= nil,
    }
end

local function _OrderTurnLanes(ordered, columns)
    if #ordered < 2 then return ordered, 0 end
    local stemWidth = 2
    local departures = {}
    for index, hop in ipairs(ordered) do
        hop.order = index
        local bucket = math.floor(hop.x1 / stemWidth)
        departures[bucket] = departures[bucket] or {}
        table.insert(departures[bucket], hop)
    end

    local constraints, waiting, after, needsReorder = {}, {}, {}, false
    for _, arrival in ipairs(ordered) do
        local bucket = math.floor(arrival.x2 / stemWidth)
        for nearby = bucket - 1, bucket + 1 do
            for _, departure in ipairs(departures[nearby] or {}) do
                if departure ~= arrival and math.abs(departure.x1 - arrival.x2) < stemWidth then
                    -- A vertical stem must leave a column before a different
                    -- stem arrives, or the two solid wires look connected.
                    constraints[#constraints + 1] = {departure = departure, arrival = arrival}
                    waiting[arrival] = (waiting[arrival] or 0) + 1
                    after[departure] = after[departure] or {}
                    table.insert(after[departure], arrival)
                    needsReorder = needsReorder or departure.order > arrival.order
                end
            end
        end
    end
    if not needsReorder then return ordered, 0 end

    local result = {}
    while #ordered > 0 do
        local slot = 1
        for index, hop in ipairs(ordered) do
            if not waiting[hop] or waiting[hop] == 0 then
                slot = index
                break
            end
        end
        local hop = table.remove(ordered, slot)
        result[#result + 1] = hop
        hop.order = #result
        for _, arrival in ipairs(after[hop] or {}) do waiting[arrival] = waiting[arrival] - 1 end
    end

    local offsets = 0
    for _, pair in ipairs(constraints) do
        local hop = pair.departure
        if hop.order > pair.arrival.order and not hop.laneX then
            -- Swapping two occupied columns can make the ordering constraints
            -- cyclic. Move the delayed departure to a spare column just below
            -- its port, before any of the main bends in this gap.
            local direction = hop.x2 > hop.x1 and 1 or -1
            local distance = LANE_CLEARANCE
            while not hop.laneX do
                for side = 1, -1, -2 do
                    local candidate = hop.x1 + side * direction * distance
                    local free = true
                    for x in pairs(columns) do
                        if math.abs(candidate - x) < LANE_CLEARANCE then
                            free = false
                            break
                        end
                    end
                    if free then
                        columns[candidate] = true
                        hop.laneX = candidate
                        offsets = offsets + 1
                        hop.laneOrder = offsets
                        break
                    end
                end
                distance = distance + LANE_CLEARANCE
            end
        end
    end
    return result, offsets
end

-- Keep the departure order for overlapping turns. Disjoint spans can bend at
-- the same height without implying a connection or crossing another stem.
local function _PackTurnLanes(ordered)
    local count, left, right = 0, nil, nil
    for _, hop in ipairs(ordered) do
        local start = hop.laneX or hop.x1
        local low, high = math.min(start, hop.x2), math.max(start, hop.x2)
        if not left or (low < right + LANE_CLEARANCE and high > left - LANE_CLEARANCE) then
            count = count + 1
            left, right = low, high
        else
            left, right = math.min(left, low), math.max(right, high)
        end
        hop.lane = count
    end
    return count
end

local function _RouteHops(graph)
    local gaps = {}
    local routes = {}
    local function AddHop(hops, row, x1, x2, y2)
        local hop = {x1 = x1, x2 = x2, y2 = y2}
        table.insert(hops, hop)
        gaps[row] = gaps[row] or {left = {}, right = {}, columns = {}}
        local columns = gaps[row].columns
        columns[x1], columns[x2] = true, true
        if x1 == x2 then return end
        local direction = x1 < x2 and "right" or "left"
        table.insert(gaps[row][direction], hop)
    end

    for _, edge in ipairs(graph.edges) do
        local hops = {}
        routes[edge] = hops
        local row = edge.from.row
        local x = edge.exitX
        for _, point in ipairs(edge.waypoints) do
            local center = _CenterX(point)
            AddHop(hops, row, x, center, point.y)
            x, row = center, row + 1
        end
        if not edge.from.directBus and not edge.to.directBus then
            AddHop(hops, row, x, edge.entryX, edge.to.y)
        end
    end

    -- Stagger bends in the same direction from the outside in so parallel wires keep
    -- their order when they shift sideways in the same row gap.
    local function RankBends(hops, direction, ordered)
        table.sort(hops, function(a, b)
            if a.x1 ~= b.x1 then return direction * a.x1 < direction * b.x1 end
            return direction * a.x2 < direction * b.x2
        end)
        for index, hop in ipairs(hops) do
            hop.rank = index / (#hops + 1)
            ordered[#ordered + 1] = hop
        end
    end
    for row, gap in pairs(gaps) do
        local gapTop = graph.rowY[row] + graph.rowHeights[row]
        local ordered = {}
        RankBends(gap.left, 1, ordered)
        RankBends(gap.right, -1, ordered)
        table.sort(ordered, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.x1 < b.x1
        end)
        local offsets
        ordered, offsets = _OrderTurnLanes(ordered, gap.columns)
        local lanes = _PackTurnLanes(ordered)
        local turnSpace = graph.rowGaps[row] - TURN_TOP_INSET - TURN_BOTTOM_INSET
        local stride = turnSpace / (lanes + offsets + 1)
        for _, hop in ipairs(ordered) do
            hop.bend = gapTop + TURN_TOP_INSET + stride * (hop.lane + offsets)
            if hop.laneX then hop.laneY = gapTop + TURN_TOP_INSET + stride * hop.laneOrder end
        end
    end

    for _, edge in ipairs(graph.edges) do
        local startY = edge.from.y + (edge.from.id and BOX_HEIGHT or 0)
        edge.sharedSegments, edge.crossingEdges = nil, nil
        edge.points = {{x = edge.exitX, y = startY}}
        for _, hop in ipairs(routes[edge]) do
            if hop.bend then
                if hop.laneX then
                    _AddPoint(edge.points, hop.x1, hop.laneY)
                    _AddPoint(edge.points, hop.laneX, hop.laneY)
                end
                _AddPoint(edge.points, hop.laneX or hop.x1, hop.bend)
                _AddPoint(edge.points, hop.x2, hop.bend)
            end
            _AddPoint(edge.points, hop.x2, hop.y2)
        end
        if edge.from.directBus then _AddPoint(edge.points, edge.entryX, startY) end
        if edge.to.directBus then _AddPoint(edge.points, edge.exitX, edge.to.y) end
        if edge.from.directBus or edge.to.directBus then _AddPoint(edge.points, edge.entryX, edge.to.y) end
    end
    -- Waypoints already provide a route. Bound the optional search for shorter ones per layout.
    local shortcutBudget = {remaining = MAX_SHORTCUT_TRIALS}
    for _, edge in ipairs(graph.edges) do _SimplifyRoute(graph, edge, shortcutBudget) end
    for index = #graph.nodes, 1, -1 do
        local node = graph.nodes[index]
        if node.operator then _StraightenJunctionInputs(graph, node, shortcutBudget) end
    end
    for _, node in ipairs(graph.nodes) do
        node.alignedInputs = nil
        if node.operator then _JoinJunctionInputs(graph, node) end
    end

    for _, edge in ipairs(graph.edges) do
        if edge.to.terminalSideQuest and #edge.points > 2 then
            edge.points = _GetTerminalBend(graph, edge, edge.points[1].y + TURN_TOP_INSET) or edge.points
        end
    end
    -- Clear the smaller junction outputs before extending the shared bars below them.
    for _, edge in ipairs(graph.edges) do
        if edge.from.operator and #edge.from.outgoing == 1 and edge.to.id then
            _SimplifyRoute(graph, edge, shortcutBudget)
        end
    end
    for _, edge in ipairs(graph.edges) do
        if edge.from.operator and (edge.kind == "parent" or #edge.from.outgoing > 1) then
            -- Once the inputs have settled, more outputs can turn on the shared bar.
            _SimplifyRoute(graph, edge, shortcutBudget)
        end
    end
    for _, row in ipairs(graph.rows) do _AlignChoiceInputs(graph, row, shortcutBudget) end

    graph.forks = {}
    for _, node in ipairs(graph.nodes) do
        if node.id and #node.outgoing > 1 then
            local groups, byStyle = {}, {}
            for _, edge in ipairs(node.outgoing) do
                -- Each prerequisite junction represents a distinct dependency with its own exit.
                if edge.to.id then
                    local style = edge.exclusiveFork or edge.kind
                    if not byStyle[style] then
                        byStyle[style] = {}
                        table.insert(groups, byStyle[style])
                    end
                    table.insert(byStyle[style], edge)
                end
            end
            for _, edges in ipairs(groups) do
                if #edges > 1 then _JoinBoxOutputs(graph, node, edges) end
            end
        end
    end
    -- Match the nearest sibling junction after the other paths and shared forks settle.
    for _, edge in ipairs(graph.edges) do
        if edge.to.terminalSideQuest and #edge.points > 2 and not edge.sharedSegments then
            _AlignTerminalBend(graph, edge)
        end
    end
end

local function _PreviousPoint(edge)
    return edge.waypoints[#edge.waypoints] or edge.from
end

local function _NextPoint(edge)
    return edge.waypoints[1] or edge.to
end

local function _PlacePorts(node, edges, neighbor, isIncoming)
    table.sort(edges, function(a, b) return _CenterX(neighbor(a)) < _CenterX(neighbor(b)) end)
    local separateExits = not isIncoming and #edges == 2 and edges[1].kind ~= edges[2].kind
    local centerPort
    if node.layoutColumn == 0 then
        for index, edge in ipairs(edges) do
            if edge.onMainChain and neighbor(edge).layoutColumn == 0 then
                -- A branch bypass already turns sideways. Leave equal room for both exits.
                if not (separateExits and edge.to.nestedPrerequisites and #edge.waypoints > 0) then
                    centerPort = index
                end
                break
            end
        end
    end
    local span = node.width - 16
    for index, edge in ipairs(edges) do
        local port = 8 + span * index / (#edges + 1)
        if centerPort then
            if index <= centerPort then
                port = 8 + span / 2 * index / centerPort
            else
                port = node.width / 2 + span / 2 * (index - centerPort) / (#edges - centerPort + 1)
            end
        end
        if isIncoming then
            edge.entryX = node.x + port
        else
            edge.exitX = node.x + port
        end
    end
end

local function _AlignNestedJunctionPorts(node)
    if not node.nestedPrerequisites or #node.outgoing ~= 1 then return end
    local output = node.outgoing[1]
    local x = output.exitX
    if x ~= output.entryX or output.to.row ~= node.row + 1 then return end

    for index, edge in ipairs(node.incoming) do
        local choice = edge.from
        if choice.operator and #choice.outgoing == 1 and choice.row + 1 == node.row
            and x >= choice.x + 8 and x <= choice.x + choice.width - 8 then
            local previous, following = node.incoming[index - 1], node.incoming[index + 1]
            if (not previous or previous.entryX + 8 <= x) and (not following or x <= following.entryX - 8) then
                -- Join the dashed choice to the solid bar in line with the quest's arrow.
                edge.exitX, edge.entryX = x, x
            end
        end
    end
end

local function _HorizontalGap(left, right)
    return (left.waypoint or right.waypoint) and WIRE_GAP or COLUMN_GAP
end

local function _PackRow(row)
    -- Preserve the connector order, but leave only wire clearance beside a waypoint.
    local cursor, beforeAxis, afterAxis = 0
    for index, point in ipairs(row) do
        if index > 1 then
            cursor = cursor + _HorizontalGap(row[index - 1], point)
        end
        point.x = cursor
        cursor = cursor + point.width
        if point.layoutColumn <= 0 then beforeAxis = _CenterX(point) end
        if not afterAxis and point.layoutColumn >= 0 then afterAxis = _CenterX(point) end
    end
    local axis
    if not beforeAxis then
        axis = -COLUMN_GAP - BOX_WIDTH / 2 -- A trailing branch to the right.
    elseif not afterAxis then
        axis = cursor + COLUMN_GAP + BOX_WIDTH / 2
    else
        axis = (beforeAxis + afterAxis) / 2
    end
    for _, point in ipairs(row) do point.x = point.x - axis end
end

local function _AlignContinuations(rows, centers, leftBound, rightBound)
    local slots, runs = {}, {}
    for _, row in ipairs(rows) do
        for index, point in ipairs(row) do slots[point] = index end
    end

    local function AvailableCenters(node)
        local center = _CenterX(node)
        if centers[node.row] == node then return center, center end
        local row, index = rows[node.row], slots[node]
        local left, right = row[index - 1], row[index + 1]
        local minX = left and left.x + left.width + _HorizontalGap(left, node) or leftBound
        local maxX = right and right.x - _HorizontalGap(node, right) or rightBound
        return minX + node.width / 2, maxX - node.width / 2
    end

    -- Single ports can share a vertical line. Extend each aligned run only while
    -- preserving row order, waypoint clearance, and the existing diagram width.
    for _, row in ipairs(rows) do
        for _, from in ipairs(row) do
            local edge = from.id and #from.outgoing == 1 and from.outgoing[1]
            local to = edge and edge.to
            if to and to.id and to.row == from.row + 1 and #to.incoming == 1 then
                local run = runs[from] or {from}
                local minX, maxX = AvailableCenters(to)
                for _, node in ipairs(run) do
                    local low, high = AvailableCenters(node)
                    minX, maxX = math.max(minX, low), math.min(maxX, high)
                end
                if minX <= maxX then
                    local center = math.max(minX, math.min(_CenterX(from), maxX))
                    table.insert(run, to)
                    for _, node in ipairs(run) do node.x = center - node.width / 2 end
                    runs[to] = run
                end
            end
        end
    end
end

local function _SpaceQuestRow(row, fixed, axisPoint, radius)
    local boxes = {}
    for _, point in ipairs(row) do
        if point.id then boxes[#boxes + 1] = point end
    end
    if #boxes < 3 then return end

    local anchorIndex, anchorX, fixedStride
    for index, box in ipairs(boxes) do
        if fixed[box] or box == axisPoint then
            local x = _CenterX(box)
            if anchorIndex then
                local stride = (x - anchorX) / (index - anchorIndex)
                if fixedStride and fixedStride ~= stride then return end
                fixedStride = stride
            else
                anchorIndex, anchorX = index, x
            end
        end
    end
    local first, last = _CenterX(boxes[1]), _CenterX(boxes[#boxes])
    anchorIndex = anchorIndex or (#boxes + 1) / 2
    anchorX = anchorX or (first + last) / 2

    -- Each box center is anchorX + (index - anchorIndex) * stride. Limit the stride so boxes
    -- stay in order around junctions and wire lanes and within the diagram's existing radius.
    local halfWidth = BOX_WIDTH / 2
    local minStride = math.max(BOX_WIDTH + COLUMN_GAP, fixedStride or 0)
    local maxStride = fixedStride or math.huge
    local index = 0
    for slot, point in ipairs(row) do
        if point.id then
            index = index + 1
            local offset = index - anchorIndex
            local left, right = row[slot - 1], row[slot + 1]
            local minimum = left and not left.id and left.x + left.width + _HorizontalGap(left, point) + halfWidth
                or -radius + halfWidth
            local maximum = right and not right.id and right.x - _HorizontalGap(point, right) - halfWidth
                or radius - halfWidth
            if offset > 0 then
                minStride = math.max(minStride, (minimum - anchorX) / offset)
                maxStride = math.min(maxStride, (maximum - anchorX) / offset)
            elseif offset < 0 then
                minStride = math.max(minStride, (maximum - anchorX) / offset)
                maxStride = math.min(maxStride, (minimum - anchorX) / offset)
            elseif anchorX < minimum or anchorX > maximum then
                -- Changing the stride cannot move the middle box away from a reserved lane.
                return
            end
        end
    end

    if minStride > maxStride then return end
    local stride = math.max(minStride, math.min(maxStride, (last - first) / (#boxes - 1)))
    for boxIndex, box in ipairs(boxes) do
        if not fixed[box] and box ~= axisPoint then
            box.x = anchorX + (boxIndex - anchorIndex) * stride - halfWidth
        end
    end
end

local function _SpaceQuestRowsEvenly(rows, centers, graph, radius)
    local fixed = {}
    for _, edge in ipairs(graph.edges) do
        local from, to = edge.from, edge.to
        -- Keep the straight, single-port continuations established by the alignment pass.
        if from.id and to.id and to.row == from.row + 1 and #from.outgoing == 1 and #to.incoming == 1
            and _CenterX(from) == _CenterX(to) then
            fixed[from], fixed[to] = true, true
        end
    end

    for rowIndex, row in ipairs(rows) do _SpaceQuestRow(row, fixed, centers[rowIndex], radius) end
end

local function _FollowParallelBranch(edge)
    local points = {}
    while edge do
        for _, waypoint in ipairs(edge.waypoints) do points[#points + 1] = waypoint end
        local target = edge.to
        if #target.incoming > 1 then return points, target end
        if not target.id or #target.outgoing > 1 then return end
        points[#points + 1] = target
        edge = target.outgoing[1]
    end
    return points
end

local function _CenterBranchGroup(rows, source, group)
    local axis = _CenterX(source)
    if group.merge then axis = (axis + _CenterX(group.merge)) / 2 end

    local shifts = {}
    for index = 1, #group.branches[1] do
        local members = {}
        for _, branch in ipairs(group.branches) do members[branch[index]] = true end
        local row = rows[source.row + index]
        local first, last
        for column, point in ipairs(row) do
            if members[point] then first, last = first or column, column end
        end
        -- Preserve the existing order and keep any unrelated boxes or connector lanes clear.
        if last - first + 1 ~= #group.branches then return end
        local left, right = row[first], row[last]
        local shift = axis - (_CenterX(left) + _CenterX(right)) / 2
        local before, after = row[first - 1], row[last + 1]
        if before and left.x + shift < before.x + before.width + _HorizontalGap(before, left) then return end
        if after and right.x + right.width + shift + _HorizontalGap(right, after) > after.x then return end
        shifts[index] = shift
    end
    for index, shift in ipairs(shifts) do
        for _, branch in ipairs(group.branches) do
            branch[index].x = branch[index].x + shift
        end
    end
end

local function _CenterParallelBranches(rows)
    for _, row in ipairs(rows) do
        for _, source in ipairs(row) do
            if source.outgoing and #source.outgoing > 1 then
                local groups, byStyle = {}, {}
                for _, edge in ipairs(source.outgoing) do
                    if edge.to.id and #edge.to.incoming == 1 then
                        local branch, merge = _FollowParallelBranch(edge)
                        if branch then
                            local style = edge.exclusiveFork or edge.kind
                            byStyle[style] = byStyle[style] or {}
                            local endPoint = merge or #branch
                            local group = byStyle[style][endPoint]
                            if not group then
                                group = {branches = {}, merge = merge}
                                byStyle[style][endPoint] = group
                                groups[#groups + 1] = group
                            end
                            group.branches[#group.branches + 1] = branch
                        end
                    end
                end
                for _, group in ipairs(groups) do
                    local branches = group.branches
                    -- A shared destination balances a split even if nextQuestInChain favors one path.
                    -- Open branches balance only when the whole fork ends together.
                    if #branches > 1 and (group.merge or #branches == #source.outgoing) then
                        _CenterBranchGroup(rows, source, group)
                    end
                end
            end
        end
    end
end

local function _GetHorizontalBounds(rows)
    local left, right = math.huge, -math.huge
    for _, row in ipairs(rows) do
        for _, point in ipairs(row) do
            left = math.min(left, point.x)
            right = math.max(right, point.x + point.width)
        end
    end
    return left, right
end

local function _BusCrossings(upper, lower)
    local crossings = 0
    for _, x in ipairs(lower.inputs) do
        if x >= upper.left - 4 and x <= upper.right + 4 then crossings = crossings + 1 end
    end
    for _, x in ipairs(upper.outputs) do
        if x >= lower.left - 4 and x <= lower.right + 4 then crossings = crossings + 1 end
    end
    return crossings
end

local function _BusesShareStem(upper, lower)
    for _, output in ipairs(upper.outputs) do
        for _, input in ipairs(lower.inputs) do
            if math.abs(output - input) < 4 then return true end
        end
    end
    return false
end

local function _GetBusLanes(row)
    local buses = {}
    for _, node in ipairs(row) do
        -- Waypoints and boxes need the regular router. This tier is clear for full-width bars
        -- only when all of its wires join bars between consecutive quest tiers.
        if not node.operator then return end
        local bus = {node = node, left = math.huge, right = -math.huge, inputs = {}, outputs = {}}
        for _, edge in ipairs(node.incoming) do
            if not edge.from.id or edge.from.row ~= node.row - 1 then return end
            bus.inputs[#bus.inputs + 1] = edge.exitX
            bus.left, bus.right = math.min(bus.left, edge.exitX), math.max(bus.right, edge.exitX)
        end
        for _, edge in ipairs(node.outgoing) do
            if not edge.to.id or edge.to.row ~= node.row + 1 then return end
            bus.outputs[#bus.outputs + 1] = edge.entryX
            bus.left, bus.right = math.min(bus.left, edge.entryX), math.max(bus.right, edge.entryX)
        end
        buses[#buses + 1] = bus
    end
    if #buses < 2 then return end

    -- Shared stretches of vertical wire would imply a connection between unrelated bars.
    -- Rank any placement with one below all placements that only have perpendicular crossings.
    local stemPenalty = 1 + #buses * MAX_QUESTS * 2
    local lanes = {}
    for _, bus in ipairs(buses) do
        local cost, comparisons = 0, {}
        for index, lane in ipairs(lanes) do
            local above, below, overlaps = 0, 0, false
            for _, other in ipairs(lane) do
                above = above + _BusCrossings(bus, other)
                below = below + _BusCrossings(other, bus)
                if _BusesShareStem(bus, other) then above = above + stemPenalty end
                if _BusesShareStem(other, bus) then below = below + stemPenalty end
                overlaps = overlaps or (bus.left < other.right + WIRE_GAP and other.left < bus.right + WIRE_GAP)
            end
            comparisons[index] = {above = above, below = below, overlaps = overlaps}
            cost = cost + above
        end
        local bestCost, bestSlot, reuse = cost, 1, false
        for index, comparison in ipairs(comparisons) do
            local sharedCost = cost - comparison.above
            if not comparison.overlaps and (sharedCost < bestCost or (sharedCost == bestCost and not reuse)) then
                bestCost, bestSlot, reuse = sharedCost, index, true
            end
            cost = sharedCost + comparison.below
            if cost < bestCost then bestCost, bestSlot, reuse = cost, index + 1, false end
        end
        if bestCost >= stemPenalty then return end
        if not reuse then table.insert(lanes, bestSlot, {}) end
        table.insert(lanes[bestSlot], bus)
    end
    return lanes
end

local function _PlaceBuses(rows)
    local lanesByRow = {}
    for rowIndex, row in ipairs(rows) do
        local lanes = _GetBusLanes(row)
        if lanes then
            lanesByRow[rowIndex] = lanes
            for _, lane in ipairs(lanes) do
                for _, bus in ipairs(lane) do
                    local node = bus.node
                    node.directBus = true
                    -- A bar has a single span. Its stems keep the neighboring quest ports.
                    local anchor = bus.outputs[1]
                    for _, edge in ipairs(node.incoming) do edge.entryX = anchor end
                    for _, edge in ipairs(node.outgoing) do edge.exitX = anchor end
                end
            end
        end
    end
    return lanesByRow
end

local function _GetViewLeft(graph, current, width, height, top, leftBound, rightBound)
    local bottom = top + height
    local left, right = math.huge, -math.huge
    -- Center the quest boxes in this vertical section of the diagram. A branch
    -- farther down can make the full canvas wider than the part being read.
    for _, node in ipairs(graph.nodes) do
        if node.id and node.y < bottom and node.y + BOX_HEIGHT > top then
            left = math.min(left, node.x)
            right = math.max(right, node.x + BOX_WIDTH)
        end
    end
    if left == math.huge then left, right = leftBound, rightBound end
    local viewLeft = (left + right - width) / 2
    if current.y < bottom and current.y + BOX_HEIGHT > top then
        -- Keep an outer selected quest in view when this section is too wide.
        viewLeft = math.min(current.x - PADDING, math.max(viewLeft, current.x + BOX_WIDTH + PADDING - width))
    end
    return viewLeft
end

local function _Layout(canvas, graph, makeStep)
    local rows, centers = _OrderRows(graph)
    for _, row in ipairs(rows) do
        for _, node in ipairs(row) do
            if node.id then
                node.step = node.step or makeStep(node.id)
                node.width = BOX_WIDTH
            else
                node.width = node.waypoint and 0 or JUNCTION_WIDTH
            end
        end
        _PackRow(row)
    end
    local leftBound, rightBound = _GetHorizontalBounds(rows)
    _AlignContinuations(rows, centers, leftBound, rightBound)
    _SpaceQuestRowsEvenly(rows, centers, graph, math.max(-leftBound, rightBound))
    _CenterParallelBranches(rows)

    leftBound, rightBound = _GetHorizontalBounds(rows)
    for _, node in ipairs(graph.nodes) do
        node.directBus = nil
        _PlacePorts(node, node.incoming, _PreviousPoint, true)
        _PlacePorts(node, node.outgoing, _NextPoint, false)
    end
    for _, node in ipairs(graph.nodes) do _AlignNestedJunctionPorts(node) end
    local lanesByRow = _PlaceBuses(rows)
    graph.rowGaps = _GetRowGaps(rows, graph)
    graph.rowY = {}
    graph.rowHeights = {}
    local y = PADDING
    for rowIndex, row in ipairs(rows) do
        graph.rowY[rowIndex] = y
        local rowHeight = 0
        local junctions, hasSharedJunction = {}, false
        for _, node in ipairs(row) do
            node.y = y
            if node.id then rowHeight = BOX_HEIGHT end
            if node.operator then
                junctions[#junctions + 1] = node
                hasSharedJunction = hasSharedJunction or #node.outgoing > 1
            end
        end
        local busLanes = lanesByRow[rowIndex]
        if busLanes then
            for index, lane in ipairs(busLanes) do
                for _, bus in ipairs(lane) do
                    bus.node.y = y + (index - 1) * WIRE_GAP
                end
            end
            rowHeight = (#busLanes - 1) * WIRE_GAP
        elseif hasSharedJunction and #junctions > 1 then
            -- Wide junctions at the same rank can span the same columns. Give each its own horizontal line.
            -- Place single-output junctions above shared ones, leaving clear drops to the main alternatives.
            local lane = 0
            for _, junction in ipairs(junctions) do
                if #junction.outgoing == 1 then
                    junction.y = y + lane * WIRE_GAP
                    lane = lane + 1
                end
            end
            for _, junction in ipairs(junctions) do
                if #junction.outgoing > 1 then
                    junction.y = y + lane * WIRE_GAP
                    lane = lane + 1
                end
            end
            local laneHeight = (#junctions - 1) * WIRE_GAP
            if rowHeight > 0 then
                laneHeight = laneHeight + WIRE_GAP
                for _, node in ipairs(row) do
                    if not node.operator then node.y = y + laneHeight end
                end
            end
            rowHeight = rowHeight + laneHeight
        elseif rowHeight > 0 then
            -- Leave the shared line above nearby boxes so branches can reach it from either side.
            for _, junction in ipairs(junctions) do junction.y = y - TURN_BOTTOM_INSET end
        end
        graph.rowHeights[rowIndex] = rowHeight
        y = y + rowHeight + (graph.rowGaps[rowIndex] or 0)
    end
    local canvasLeft = leftBound - PADDING
    for _, row in ipairs(rows) do
        for _, node in ipairs(row) do node.x = node.x - canvasLeft end
    end
    canvas:SetSize(rightBound + PADDING - canvasLeft, y + PADDING)
    for _, edge in ipairs(graph.edges) do
        edge.entryX, edge.exitX = edge.entryX - canvasLeft, edge.exitX - canvasLeft
    end
    _RouteHops(graph)
end

local function _PositionView(graph, current, panY, anchor)
    local canvas, scroll = window.canvas, window.scroll
    local width, height = scroll:GetSize()
    local canvasWidth, canvasHeight = canvas:GetSize()
    local defaultY = math.max(0, current.y + BOX_HEIGHT + PADDING - height)
    if anchor then panY = current.y - anchor.y end
    local top = math.max(0, math.min(panY or defaultY, canvasHeight - height))
    local left = anchor and current.x - anchor.x or _GetViewLeft(graph, current, width, height, top, PADDING, canvasWidth - PADDING)
    canvas.offsetX = math.max(0, -left)
    canvas:GetParent():SetSize(math.max(left + width, canvasWidth) + canvas.offsetX, math.max(height, canvasHeight))
    canvas:SetPoint("TOPLEFT", canvas:GetParent(), "TOPLEFT", canvas.offsetX, 0)
    scroll:UpdateScrollChildRect()
    _Pan(scroll, left + canvas.offsetX, top)
    return defaultY
end

local function _DrawVisibleWires(wires, graph, scroll, x, y)
    local right, bottom = x + scroll:GetWidth(), y + scroll:GetHeight()
    local bounds = wires.bounds
    if bounds and x >= bounds.left and y >= bounds.top and right <= bounds.right and bottom <= bounds.bottom then return end
    wires.bounds = {
        left = x - WIRE_OVERSCAN, top = y - WIRE_OVERSCAN,
        right = right + WIRE_OVERSCAN, bottom = bottom + WIRE_OVERSCAN,
    }
    local previouslyUsed = wires.used
    wires.used = 0
    for _, fork in ipairs(graph.forks) do
        local color = EDGE_COLORS[fork.kind]
        local pattern = fork.exclusive and LINE_PATTERNS.XOR
        _Segment(wires, fork.x, fork.top, fork.x, fork.y, color, pattern, nil, true)
        _Segment(wires, fork.left, fork.y, fork.right + 2, fork.y, color, pattern)
        _DrawBarContacts(wires, fork.contacts, fork.y, color, pattern, fork.left)
    end
    for _, edge in ipairs(graph.edges) do _DrawEdge(wires, edge) end
    for _, node in ipairs(graph.nodes) do
        if node.operator then _DrawJunction(wires, node, graph) end
    end
    for index = wires.used + 1, previouslyUsed do wires.textures[index]:Hide() end
end

local function _DrawGraph(graph, currentId, makeStep, onSelectQuest)
    window.legend:Show()

    local canvas = window.canvas
    for _, box in ipairs(canvas.boxes) do box:Hide() end
    -- Keep the texture pool attached to a single drawing layer for repeated opens.
    if not canvas.wires then
        canvas.wires = CreateFrame("Frame", nil, canvas)
        canvas.wires:SetPoint("TOPLEFT", canvas, "TOPLEFT", WIRE_OFFSET_X, 0)
        canvas.wires:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", WIRE_OFFSET_X, 0)
        canvas.wires:SetFrameLevel(canvas:GetFrameLevel())
        canvas.wires.textures = {}
        canvas.wires.used = 0
    end
    local wires = canvas.wires
    wires.bounds = nil

    local scroll = window.scroll
    _Layout(canvas, graph, makeStep)
    local boxIndex = 0
    for _, node in ipairs(graph.nodes) do
        if node.id then
            boxIndex = boxIndex + 1
            _DrawNode(canvas, boxIndex, node, currentId, onSelectQuest)
        end
    end
    scroll.drawWires = function(x, y) _DrawVisibleWires(wires, graph, scroll, x - canvas.offsetX - WIRE_OFFSET_X, y) end
end

function JourneyChainDiagram.Hide()
    viewRequest = nil
    if JourneyChainView.Hide then JourneyChainView.Hide() end
    if window then window:Hide() end
end

---@param currentId QuestId
---@param previous QuestId[]
---@param following QuestId[]
---@param makeStep fun(questId: QuestId): JourneyDetails.Row
---@param onSelectQuest (fun(questId: QuestId, anchor: {x: number, y: number}))?
---@param anchor {x: number, y: number}? Position of the selected box in the viewport before refocusing
function JourneyChainDiagram.Show(currentId, previous, following, makeStep, onSelectQuest, anchor)
    if not JourneyChainDiagram.CanShow(currentId) then return end
    if JourneyThread.IsInCombat() then
        Questie:Print(l10n("Can't open the quest chain diagram while in combat."))
        return
    end
    -- Prototype: the new view replaces the drawing below, which the tests still use
    if JourneyChainView.Show then
        local request = {}
        viewRequest = request
        JourneyNeededFor.WhenChainsBuilt(function()
            -- That can take a few seconds. The player can have closed everything, or opened another chain.
            if viewRequest ~= request or JourneyThread.IsInCombat() then return end
            local questId = JourneyNeededFor.ResolveQuestId(currentId)
            if questId ~= currentId then previous, following = {}, {} end
            local graph = JourneyChainDiagram.Build(questId, previous, following, VIEW_OPTIONS)
            if not graph.byId[questId] then return end
            JourneyChainView.Show(graph, questId, makeStep)
            JourneyChainTestButtons.Show(_G.QuestieJourneyChainViewFrame, JourneyChainDiagram.CanShow, function(testId)
                JourneyChainDiagram.Show(testId, {}, {}, makeStep)
            end)
        end)
        return
    end
    window = window or _CreateWindow()
    window:SetTitle(l10n("Chain"))
    window.scroll:Hide()
    window.legend:Hide()
    window:Show()

    local request = {}
    window.chainRequest = request
    JourneyNeededFor.WhenChainsBuilt(function()
        if window.chainRequest ~= request or not window:IsShown() then return end
        if JourneyThread.IsInCombat() then
            window:Hide()
            return
        end
        -- The first request can arrive while the chain index is still resolving legacy IDs.
        local resolvedId = JourneyNeededFor.ResolveQuestId(currentId)
        if resolvedId ~= currentId then currentId, previous, following = resolvedId, {}, {} end
        local currentStep = makeStep(currentId)
        local title = "  /  " .. currentStep.text
        window:SetTitle(l10n("Chain") .. title)
        local graph = JourneyChainDiagram.Build(currentId, previous, following)
        if not graph.byId[currentId] then
            window:Hide()
            return
        end
        graph.byId[currentId].step = currentStep
        _SetProfessionPictures(graph)
        _SetRequirementPictures(graph)
        if graph.limited or graph.missingRequirements then window:SetTitle(l10n("Incomplete chain") .. title) end
        window.scroll:Show()
        _DrawGraph(graph, currentId, makeStep, onSelectQuest)
        local function Position(y, position)
            -- Measuring the viewport can fire OnSizeChanged synchronously. Enable reflow once positioning finishes.
            request.position = nil
            request.defaultY = _PositionView(graph, graph.byId[currentId], y, position)
            request.position = Position
        end
        Position(nil, anchor)
    end)
end

return JourneyChainDiagram
