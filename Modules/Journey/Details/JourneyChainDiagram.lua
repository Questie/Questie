---@class JourneyChainDiagram
local JourneyChainDiagram = QuestieLoader:CreateModule("JourneyChainDiagram")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestiePlayer
local QuestiePlayer = QuestieLoader:ImportModule("QuestiePlayer")
---@type QuestieCorrections
local QuestieCorrections = QuestieLoader:ImportModule("QuestieCorrections")
---@type QuestieQuestBlacklist
local QuestieQuestBlacklist = QuestieLoader:ImportModule("QuestieQuestBlacklist")
---@type JourneyChainTestButtons
local JourneyChainTestButtons = QuestieLoader:ImportModule("JourneyChainTestButtons")
---@type JourneyChainView
local JourneyChainView = QuestieLoader:ImportModule("JourneyChainView")
---@type JourneyPrerequisites
local JourneyPrerequisites = QuestieLoader:ImportModule("JourneyPrerequisites")
---@type JourneyNeededFor
local JourneyNeededFor = QuestieLoader:ImportModule("JourneyNeededFor")
---@type JourneyThread
local JourneyThread = QuestieLoader:ImportModule("JourneyThread")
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
-- The chain that was asked for last, until the Journey closes
local viewRequest

---Journey can open a quest by ID even when Questie's visibility rules hide it.
---@param id QuestId
---@return boolean
function JourneyChainDiagram.CanShow(id)
    return not not QuestieDB.QuestPointers[JourneyNeededFor.ResolveQuestId(id)]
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

---A changed quest can unlock or block others.
---@param turnedInQuestId QuestId? A turn-in can arrive before the game removes the quest from the log.
function JourneyChainDiagram.RefreshQuestState(turnedInQuestId)
    JourneyChainView.Refresh(turnedInQuestId)
end

function JourneyChainDiagram.Hide()
    viewRequest = nil
    JourneyChainView.Hide()
end

---@param currentId QuestId
---@param previous QuestId[]
---@param following QuestId[]
---@param makeStep fun(questId: QuestId): JourneyChainView.Step
function JourneyChainDiagram.Show(currentId, previous, following, makeStep)
    if not JourneyChainDiagram.CanShow(currentId) then return end
    if JourneyThread.IsInCombat() then
        Questie:Print(l10n("Can't open the quest chain diagram while in combat."))
        return
    end
    local request = {}
    viewRequest = request
    JourneyNeededFor.WhenChainsBuilt(function()
        -- That can take a few seconds. The player can have closed everything, or opened another chain.
        if viewRequest ~= request or JourneyThread.IsInCombat() then return end
        -- The index also knows which quests replaced others
        local questId = JourneyNeededFor.ResolveQuestId(currentId)
        if questId ~= currentId then previous, following = {}, {} end
        local graph = JourneyChainDiagram.Build(questId, previous, following, VIEW_OPTIONS)
        if not graph.byId[questId] then return end
        JourneyChainView.Show(graph, questId, makeStep)
        JourneyChainTestButtons.Show(_G.QuestieJourneyChainViewFrame, JourneyChainDiagram.CanShow, function(testId)
            JourneyChainDiagram.Show(testId, {}, {}, makeStep)
        end)
    end)
end

return JourneyChainDiagram
