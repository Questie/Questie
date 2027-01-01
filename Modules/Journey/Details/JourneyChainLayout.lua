---Decides where the quests of a chain go and how the lines between them run. It only calculates: JourneyChainView draws the result.
---Prototype, see docs/journey-chain-design.md.
---@class JourneyChainLayout
local JourneyChainLayout = QuestieLoader:CreateModule("JourneyChainLayout")

local tinsert = table.insert
local floor, ceil, max, min, abs, huge = math.floor, math.ceil, math.max, math.min, math.abs, math.huge

local CARD_WIDTH, GROUP_WIDTH = 216, 264
-- Between two cards, between a card and a line passing it, and between the cards of a stack
local CARD_GAP, LINE_GAP, STACK_GAP = 26, 18, 10
-- Lines to a stacked card meet the middle of its strip
local STACK_LINE_Y = 11
-- From the middle of a card to a line to a join that leaves it beside its other lines, clear of the plus or minus. And between those.
local EXIT_OFFSET, EXIT_LANE = 35, 12
-- Space for the line that runs along the left side of a stack
local STACK_INSET = 16
-- Below a card: where the first fork runs, and how far apart lines running side by side are
local FORK_OFFSET, FORK_LANE = 20, 12
local JOIN_OFFSET, JOIN_LANE = 30, 22
-- What the line below a fork or join needs, to fit the fade, the label and the arrow
local FORK_NECK, JOIN_NECK = 36, 46
local ROW_GAP = 38
-- With a label there is more space, so it keeps clear of the cards, their glow and the plus or minus. These are for a label beside a
-- line, on a fork, and between a card and its stack.
local LABELED_LINE = 62
local LABELED_FORK_OFFSET, LABELED_FORK_NECK = 38, 46
local STACK_OFFSET, LABELED_STACK_OFFSET = 14, 54
local SPLIT_LABEL_WIDTH = 90
-- From the middle of that label to the first card of the stack
local STACK_LABEL_DISTANCE = 23
-- On both sides of a line that crosses another one
local CROSSING_GAP = 5
local MAX_STACK_COLUMNS = 4
-- A shared join is a label with lines into and out of it, so it needs less space than a card
local JUNCTION_WIDTH, CHOICE_WIDTH = 100, 50
local JUNCTION_NECK, JUNCTION_FORK_OFFSET, LABELED_JUNCTION_FORK_OFFSET = 18, 6, 24
-- A plain row of this many quests before the selected one can collapse
local LONG_ROW = 5

---@alias JourneyChainLayout.Kind "required"|"choice"|"optional"

---What has to be done with a quest to unlock the next one, if it doesn't have to be finished. "active" is only while it is in the
---quest log (a parent quest), "accepted" also after that.
---@alias JourneyChainLayout.Need "active"|"accepted"

---@class JourneyChainLayout.Input
---@field unit JourneyChainLayout.Unit
---@field kind JourneyChainLayout.Kind
---@field need JourneyChainLayout.Need?
---@field split table? The same table for quests after one quest that exclude each other, so the player has to choose
---@field choice string? Identifies the choice, if it is one of several quests of which one is enough

---A quest, or all versions of one quest. The game has several of one quest for different races or classes, for example. They share
---a name and exclude each other, so the player only does one of them.
---@class JourneyChainLayout.Unit
---@field ids QuestId[] The one that says most to the player comes first
---@field lead QuestId The first of ids. Identifies the unit.
---@field inputs JourneyChainLayout.Input[]
---@field outputs JourneyChainLayout.Unit[]
---@field choices JourneyChainLayout.Unit[][] Each is a list of quests of which one is enough. A quest needs one of each list, and all of
---the inputs that are required.
---@field key QuestId The lowest of ids. Unlike the lead it never changes, so it identifies a branch and keeps quests in order.
---@field branch JourneyChainLayout.Unit[]? The branch that starts here
---@field folded JourneyChainLayout.Unit[]? The branch or row of quests that is shown as this one card
---@field width number
---@field height number
---@field x number Center of the card
---@field y number Top of the card, downwards

---What the layout needs to know about a quest.
---@class JourneyChainLayout.Quests
---@field GetName fun(questId: QuestId): string
---@field GetExclusives fun(questId: QuestId): QuestId[]
---@field GetRank fun(questId: QuestId): number Lower for quests that should come first
---@field CanOfferBoth fun(questId: QuestId, otherId: QuestId): boolean Whether there can be a character who is offered both

---@class JourneyChainLayout.Segment
---@field x1 number
---@field y1 number
---@field x2 number
---@field y2 number
---@field role "stem"|"branch"|"leg"|"neck" Shared line below a quest, line to one quest, line into a join, line out of a join
---@field kind JourneyChainLayout.Kind
---@field links JourneyChainLayout.Link[] The quests this line connects
---@field fade boolean? Leaves a stem
---@field arrow boolean?
---@field continuesStart boolean? Another segment goes on in the same direction, or it starts at a card
---@field continuesEnd boolean?

---A connection between two quests, by the leads of their units.
---@class JourneyChainLayout.Link
---@field from QuestId
---@field to QuestId
---@field need JourneyChainLayout.Need?
---@field choice string? The same for quests of which one is enough
---@field isOptional boolean?

---What a line needs to say, on it or beside it.
---@class JourneyChainLayout.Label
---@field id string
---@field units JourneyChainLayout.Unit[] The ones it is about: several if they share a join
---@field x number
---@field y number Its center
---@field isBeside boolean? Starts beside x, instead of having its center there
---@field isLeaving boolean? About the lines that leave the unit, instead of those that lead to it
---@field isJoin boolean? How many of the quests above are needed
---@field links JourneyChainLayout.Link[]? Of a join: what has to be done
---@field isChoice boolean? Of a join: one of the quests is enough
---@field needed number? Of a join: how many quests or choices are needed
---@field optional number? Of a join: how many of the quests aren't needed
---@field isOptional boolean?
---@field isSplit boolean? Only one of the quests below can be done
---@field need JourneyChainLayout.Need?


local function _Contains(list, value)
    for _, existing in ipairs(list) do
        if existing == value then return true end
    end
    return false
end

---@param unit JourneyChainLayout.Unit
---@return number
function JourneyChainLayout.GetWidth(unit)
    return #unit.ids > 1 and GROUP_WIDTH or CARD_WIDTH
end

--------------------------------------------------------------- Units ---------------------------------------------------------------

---@param node JourneyChainDiagram.Node
---@param result JourneyChainDiagram.Node[]
local function _GetPreviousQuests(node, result)
    for _, edge in ipairs(node.incoming) do
        if edge.from.id then
            result[#result + 1] = edge.from
        else
            _GetPreviousQuests(edge.from, result)
        end
    end
    return result
end

local function _GetSortedNames(nodes, quests)
    local names = {}
    for _, node in ipairs(nodes) do
        local name = tostring(quests.GetName(node.id))
        if not _Contains(names, name) then names[#names + 1] = name end
    end
    table.sort(names)
    return table.concat(names, "|")
end

local function _LeadsTo(unit, target, seen)
    if unit == target then return true end
    if seen[unit] then return false end
    seen[unit] = true
    for _, output in ipairs(unit.outputs) do
        if _LeadsTo(output, target, seen) then return true end
    end
    return false
end

local NEED_BY_EDGE = {parent = "active", startsWith = "accepted"}

---What one version of a quest needs, as a list of conditions that all have to be met. Each is a list of units of which one is enough.
---@param node JourneyChainDiagram.Node
---@param unit JourneyChainLayout.Unit
---@param unitByNode table<JourneyChainDiagram.Node, JourneyChainLayout.Unit>
---@param optional JourneyChainLayout.Unit[] Gets the quests that lead here without being needed
---@return JourneyChainLayout.Unit[][] conditions
local function _GetConditions(node, unit, unitByNode, optional)
    local conditions = {}
    local function AddQuests(from, list)
        if from.id then
            local source = unitByNode[from]
            if source ~= unit and not _Contains(list, source) then list[#list + 1] = source end
        else
            for _, edge in ipairs(from.incoming) do AddQuests(edge.from, list) end
        end
        return list
    end
    local function AddCondition(from, need)
        if from.operator == "AND" then
            for _, edge in ipairs(from.incoming) do AddCondition(edge.from, need) end
            return
        end
        local condition = AddQuests(from, {})
        condition.need = need
        if #condition > 0 then conditions[#conditions + 1] = condition end
    end
    for _, edge in ipairs(node.incoming) do
        -- "next" is only known from the earlier quest (nextQuestInChain). QuestieDB.IsDoable treats it like a breadcrumb: the earlier quest
        -- is gone once the later one is accepted, but the later one doesn't need it.
        if edge.kind == "breadcrumb" or edge.kind == "next" then
            AddQuests(edge.from, optional)
        else
            AddCondition(edge.from, NEED_BY_EDGE[edge.kind])
        end
    end
    return conditions
end

---@param units JourneyChainLayout.Unit[]
---@param need JourneyChainLayout.Need?
---@return string key The same for the same quests in any order
local function _GetChoiceKey(units, need)
    local keys = {}
    for index, unit in ipairs(units) do keys[index] = unit.key end
    table.sort(keys)
    return table.concat(keys, ",") .. (need or "")
end

---A condition that is met whenever another one is says nothing new, like "1 or 2" beside "1".
local function _IsImplied(condition, conditions)
    for _, other in ipairs(conditions) do
        local isPart = other ~= condition and other.need == condition.need and #other < #condition
        for _, unit in ipairs(other) do isPart = isPart and _Contains(condition, unit) end
        if isPart then return true end
    end
    return false
end

---Versions of a quest can need different quests. What all of them need is needed. Of the rest one quest is enough, since the player only
---does one version.
---@param unit JourneyChainLayout.Unit
---@param unitByNode table<JourneyChainDiagram.Node, JourneyChainLayout.Unit>
---@return JourneyChainLayout.Unit[][] conditions
---@return JourneyChainLayout.Unit[] optional
local function _MergeVersions(unit, unitByNode)
    local keys, byKey, counts, optional, perVersion = {}, {}, {}, {}, {}
    for index, node in ipairs(unit.nodes) do
        perVersion[index] = {}
        for _, condition in ipairs(_GetConditions(node, unit, unitByNode, optional)) do
            local key = _GetChoiceKey(condition, condition.need)
            if not byKey[key] then
                byKey[key] = condition
                keys[#keys + 1] = key
            end
            if not perVersion[index][key] then counts[key] = (counts[key] or 0) + 1 end
            perVersion[index][key] = true
        end
    end

    local conditions, different = {}, {}
    for _, key in ipairs(keys) do
        local condition = byKey[key]
        if counts[key] == #unit.nodes then
            conditions[#conditions + 1] = condition
        else
            different.need = condition.need
            for _, source in ipairs(condition) do
                if not _Contains(different, source) then different[#different + 1] = source end
            end
        end
    end
    -- If a version needs nothing else, the player can do that one without them
    local isNeeded = #different > 0
    for index in ipairs(unit.nodes) do
        local hasOther = false
        for key in pairs(perVersion[index]) do hasOther = hasOther or counts[key] < #unit.nodes end
        isNeeded = isNeeded and hasOther
    end
    if isNeeded then
        conditions[#conditions + 1] = different
    else
        for _, source in ipairs(different) do optional[#optional + 1] = source end
    end
    return conditions, optional
end

---Connects a unit to what it needs.
---@param unit JourneyChainLayout.Unit
---@param unitByNode table<JourneyChainDiagram.Node, JourneyChainLayout.Unit>
local function _ConnectInputs(unit, unitByNode)
    local conditions, optional = _MergeVersions(unit, unitByNode)
    local inputs, sources = {}, {}
    local function Add(source, kind, need)
        if inputs[source] == nil then
            -- Chains can go in circles
            inputs[source] = not _LeadsTo(unit, source, {}) and {unit = source, kind = kind, need = need}
            if inputs[source] then sources[#sources + 1] = source end
        elseif inputs[source] and not need then
            inputs[source].need = nil -- It has to be finished as well
        end
        return inputs[source]
    end
    unit.choices = {}
    for _, condition in ipairs(conditions) do
        if #condition == 1 then Add(condition[1], "required", condition.need) end
    end
    for _, condition in ipairs(conditions) do
        if #condition > 1 and not _IsImplied(condition, conditions) then
            local choice = {}
            for _, source in ipairs(condition) do
                if Add(source, "choice", condition.need) then choice[#choice + 1] = source end
            end
            if #choice == 1 then
                inputs[choice[1]].kind = "required" -- A choice of which one quest is left isn't one
            elseif #choice > 1 then
                unit.choices[#unit.choices + 1] = choice
            end
        end
    end
    for _, source in ipairs(optional) do
        if inputs[source] == nil then Add(source, "optional") end
    end
    table.sort(sources, function(a, b) return a.index < b.index end)
    for index, source in ipairs(sources) do
        unit.inputs[index] = inputs[source]
        source.outputs[#source.outputs + 1] = unit
    end
end

---Marks quests after the same quest that exclude each other, so the player can only do one. Not if there is nothing to choose: versions
---of one quest share a unit, and for quests of different races or classes the character decides.
---@param graph JourneyChainDiagram.Graph
---@param unitByNode table<JourneyChainDiagram.Node, JourneyChainLayout.Unit>
---@param quests JourneyChainLayout.Quests
local function _MarkSplits(graph, unitByNode, quests)
    local function Mark(source, targets)
        local split = {}
        for _, target in ipairs(targets) do
            local unit, hasAlternative = unitByNode[target], false
            for _, other in ipairs(targets) do
                hasAlternative = hasAlternative or (unitByNode[other] ~= unit and quests.CanOfferBoth(target.id, other.id))
            end
            for _, input in ipairs(unit and hasAlternative and unit.inputs or {}) do
                if input.unit == source then input.split = split end
            end
        end
    end
    local seen = {}
    for _, edge in ipairs(graph.edges) do
        local group = edge.exclusiveFork
        if group and not seen[group] and edge.from.id then
            seen[group] = true
            Mark(unitByNode[edge.from], group.quests)
        end
    end
    for _, node in ipairs(graph.nodes) do
        if node.operator == "XOR" and #node.incoming == 1 and #node.outgoing > 1 and node.incoming[1].from.id then
            local targets = {}
            for index, edge in ipairs(node.outgoing) do targets[index] = edge.to end
            Mark(unitByNode[node.incoming[1].from], targets)
        end
    end
end

---@param graph JourneyChainDiagram.Graph
---@param quests JourneyChainLayout.Quests
---@return JourneyChainLayout.Unit[] units
---@return table<QuestId, JourneyChainLayout.Unit> unitByQuest
function JourneyChainLayout.GetUnits(graph, quests)
    local nodes, keys = {}, {}
    for _, node in ipairs(graph.nodes) do
        if node.id then nodes[#nodes + 1] = node end
    end
    table.sort(nodes, function(a, b) return a.id < b.id end)
    for _, node in ipairs(nodes) do
        keys[node] = tostring(quests.GetName(node.id)) .. "\n" .. _GetSortedNames(_GetPreviousQuests(node, {}), quests)
    end

    local function ComesFirst(a, b)
        local rankA, rankB = quests.GetRank(a), quests.GetRank(b)
        if rankA ~= rankB then return rankA < rankB end
        return a < b
    end
    local units, unitByNode, unitByQuest = {}, {}, {}
    for _, node in ipairs(nodes) do
        if not unitByNode[node] then
            local unit = {ids = {}, nodes = {}, inputs = {}, outputs = {}}
            local function Add(version)
                unitByNode[version], unitByQuest[version.id] = unit, unit
                tinsert(unit.nodes, version)
                tinsert(unit.ids, version.id)
            end
            Add(node)
            local exclusive = {}
            for _, id in ipairs(quests.GetExclusives(node.id)) do exclusive[id] = true end
            for _, other in ipairs(nodes) do
                if not unitByNode[other] and exclusive[other.id] and keys[other] == keys[node] then Add(other) end
            end
            table.sort(unit.ids, ComesFirst)
            unit.lead = unit.ids[1]
            unit.key = node.id
            units[#units + 1] = unit
            unit.index = #units
        end
    end
    for _, unit in ipairs(units) do _ConnectInputs(unit, unitByNode) end
    _MarkSplits(graph, unitByNode, quests)
    return units, unitByQuest
end

-------------------------------------------------------------- Branches --------------------------------------------------------------

---A quest where a branch starts, and everything that can only be reached through it. Branches are inside each other or apart, but
---never overlap otherwise.
---@param units JourneyChainLayout.Unit[]
---@return table<QuestId, JourneyChainLayout.Unit[]> branches By the key of their first unit, which is also the first of the list
function JourneyChainLayout.GetBranches(units)
    local branches = {}
    for _, first in ipairs(units) do
        -- In the middle of a row of quests, the branch already started above
        if #first.inputs ~= 1 or #first.inputs[1].unit.outputs > 1 then
            local members, inputCounts, index = {first}, {}, 1
            while members[index] do
                for _, output in ipairs(members[index].outputs) do
                    inputCounts[output] = (inputCounts[output] or 0) + 1
                    if inputCounts[output] == #output.inputs then members[#members + 1] = output end
                end
                index = index + 1
            end
            if #members > 1 and #members < #units then branches[first.key] = members end
        end
    end
    return branches
end

---@param units JourneyChainLayout.Unit[]
---@return QuestId[] keys
function JourneyChainLayout.GetKeys(units)
    local keys = {}
    for index, unit in ipairs(units) do keys[index] = unit.key end
    return keys
end

---Adds the long plain rows of quests that lead to a quest.
---@param selected JourneyChainLayout.Unit
---@param groups table<QuestId, QuestId[]>
local function _AddLongRows(selected, groups)
    local seen = {}
    local function Visit(unit)
        if seen[unit] then return end
        seen[unit] = true
        for _, input in ipairs(unit.inputs) do Visit(input.unit) end
        if unit == selected or (#unit.inputs == 1 and #unit.inputs[1].unit.outputs == 1) then return end
        local row, nextUnit = {unit}, unit
        while #nextUnit.outputs == 1 do
            nextUnit = nextUnit.outputs[1]
            if nextUnit == selected or #nextUnit.inputs > 1 then break end
            row[#row + 1] = nextUnit
        end
        if #row >= LONG_ROW then groups[unit.key] = JourneyChainLayout.GetKeys(row) end
    end
    Visit(selected)
end

---What can collapse to leave room for a quest: the branches that have nothing to do with it, and long rows of quests before it.
---@param units JourneyChainLayout.Unit[]
---@param branches table<QuestId, JourneyChainLayout.Unit[]>
---@param selected JourneyChainLayout.Unit
---@return table<QuestId, QuestId[]> groups The keys of their units, by the key of the first one
function JourneyChainLayout.GetOthers(units, branches, selected)
    local path, groups = {}, {}
    local function AddBefore(unit)
        path[unit] = true
        for _, input in ipairs(unit.inputs) do
            if not path[input.unit] then AddBefore(input.unit) end
        end
    end
    local after = {}
    local function AddAfter(unit)
        after[unit] = true
        for _, output in ipairs(unit.outputs) do
            if not after[output] then AddAfter(output) end
        end
    end
    AddBefore(selected)
    AddAfter(selected)
    -- Inside a collapsed branch everything stays open, so expanding it shows all of it
    local isInside = {}
    for _, unit in ipairs(units) do
        local members, isOther = branches[unit.key] or {}, true
        for _, member in ipairs(members) do isOther = isOther and not path[member] and not after[member] end
        if isOther and #members > 0 then
            groups[unit.key] = JourneyChainLayout.GetKeys(members)
            for index = 2, #members do isInside[members[index].key] = true end
        end
    end
    for key in pairs(isInside) do groups[key] = nil end
    _AddLongRows(selected, groups)
    return groups
end

---Turns each collapsed group of units into one card.
---@param units JourneyChainLayout.Unit[]
---@param branches table<QuestId, JourneyChainLayout.Unit[]>
---@param collapsed table<QuestId, QuestId[]> The keys of the units in each group, by the key of the first one
---@return JourneyChainLayout.Unit[] units Copies, so the original ones keep their connections
function JourneyChainLayout.Collapse(units, branches, collapsed)
    local unitByKey, outermost, branchOf = {}, {}, {}
    for _, unit in ipairs(units) do unitByKey[unit.key] = unit end
    for _, keys in pairs(collapsed) do
        local members = {}
        for index, key in ipairs(keys) do members[index] = unitByKey[key] end
        outermost[#outermost + 1] = members
    end
    table.sort(outermost, function(a, b) return #a > #b end)
    for _, members in ipairs(outermost) do
        if not branchOf[members[1]] then
            for _, member in ipairs(members) do branchOf[member] = members end
        end
    end

    local result, copies = {}, {}
    local function GetCopy(unit)
        local folded = branchOf[unit]
        local original = folded and folded[1] or unit
        if not copies[original] then
            copies[original] = {
                ids = original.ids, lead = original.lead, key = original.key, folded = folded,
                branch = branches[original.key], inputs = {}, outputs = {}, choices = {},
            }
        end
        return copies[original]
    end
    for _, unit in ipairs(units) do
        local copy = GetCopy(unit)
        if copy.key == unit.key then
            result[#result + 1] = copy
            for index, choice in ipairs(unit.choices) do
                copy.choices[index] = {}
                for _, source in ipairs(choice) do
                    if not _Contains(copy.choices[index], GetCopy(source)) then tinsert(copy.choices[index], GetCopy(source)) end
                end
            end
        end
        for _, input in ipairs(unit.inputs) do
            local source, existing = GetCopy(input.unit), nil
            for _, other in ipairs(copy.inputs) do
                if other.unit == source then existing = other end
            end
            if existing then
                if input.kind == "required" then existing.kind = "required" end
                if not input.need then existing.need = nil end
            elseif source ~= copy then
                copy.inputs[#copy.inputs + 1] = {unit = source, kind = input.kind, need = input.need, split = input.split}
                source.outputs[#source.outputs + 1] = copy
            end
        end
    end
    return result
end

---------------------------------------------------------------- Joins ---------------------------------------------------------------

---A join that stands by itself, instead of being part of the quest below it. There are two kinds:
--- - Where a quest needs one of several quests and also something else, the choice gets a join of its own. So each join only says one
---   thing, and all of them are true.
--- - Where several quests need exactly the same, the lines meet in one join and split again below it. With a join for each of them, their
---   lines would cross.
---@class JourneyChainLayout.Junction
---@field isJunction boolean
---@field isChoice boolean? For a choice
---@field choice string? Its key
---@field targets JourneyChainLayout.Unit[] The quests it leads to, also through another junction
---@field before JourneyChainLayout.Input[]
---@field after (JourneyChainLayout.Unit|JourneyChainLayout.Junction)[]
---@field name string

---@param node table
---@return string name Unlike the key of its quest, no other node has it
local function _GetName(node)
    return node.name or tostring(node.key)
end

---@param unit JourneyChainLayout.Unit
---@return number count How many quests and choices it needs
local function _CountNeeded(unit)
    local count = #unit.choices
    for _, input in ipairs(unit.inputs) do
        if input.kind == "required" then count = count + 1 end
    end
    return count
end

---@param unit JourneyChainLayout.Unit
---@param choice JourneyChainLayout.Unit[]
---@return JourneyChainLayout.Input[]
local function _GetChoiceInputs(unit, choice)
    local inputs = {}
    for _, input in ipairs(unit.inputs) do
        if _Contains(choice, input.unit) then
            inputs[#inputs + 1] = {unit = input.unit, kind = "choice", need = input.need, split = input.split}
        end
    end
    local key = _GetChoiceKey(choice, inputs[1].need)
    for _, input in ipairs(inputs) do input.choice = key end
    return inputs
end

---@param unit JourneyChainLayout.Unit
---@return string? requirements The same for units that need the same. Nil with less than two lines to it.
local function _GetRequirements(unit)
    if #unit.before < 2 then return end
    local parts = {}
    for index, input in ipairs(unit.before) do parts[index] = _GetName(input.unit) .. input.kind .. tostring(input.need) end
    table.sort(parts)
    return table.concat(parts, ";")
end

---@param targets JourneyChainLayout.Unit[]
---@param quests JourneyChainLayout.Quests
---@return table<JourneyChainLayout.Unit, table> splits For quests that exclude another one of them, so the player has to choose
local function _FindSplits(targets, quests)
    local function AreExclusive(unit, other)
        for _, id in ipairs(unit.ids) do
            for _, otherId in ipairs(other.ids) do
                if not _Contains(quests.GetExclusives(id), otherId) or not _Contains(quests.GetExclusives(otherId), id)
                    or not quests.CanOfferBoth(id, otherId) then
                    return false
                end
            end
        end
        return true
    end
    local splits = {}
    for index, unit in ipairs(targets) do
        for otherIndex = index + 1, #targets do
            local other = targets[otherIndex]
            if AreExclusive(unit, other) then
                local split = splits[unit] or splits[other] or {}
                splits[unit], splits[other] = split, split
            end
        end
    end
    return splits
end

---Sets what comes before and after each unit in the layout, which can be a junction instead of the quests themselves.
---@param units JourneyChainLayout.Unit[]
---@param quests JourneyChainLayout.Quests
---@return table[] nodes The units and the junctions
local function _AddJunctions(units, quests)
    local junctions, choiceJunctions, groups, byRequirements = {}, {}, {}, {}
    for _, unit in ipairs(units) do
        unit.before = unit.inputs
        if #unit.choices > 0 then
            unit.before = {}
            for _, input in ipairs(unit.inputs) do
                if input.kind ~= "choice" then tinsert(unit.before, input) end
            end
            local isOnlyCondition = _CountNeeded(unit) == 1
            for _, choice in ipairs(unit.choices) do
                local inputs = _GetChoiceInputs(unit, choice)
                if isOnlyCondition or #inputs == 1 then
                    for _, input in ipairs(inputs) do tinsert(unit.before, input) end
                else
                    local key = inputs[1].choice
                    local junction = choiceJunctions[key]
                    if not junction then
                        junction = {
                            isJunction = true, isChoice = true, choice = key, name = "any" .. key, key = inputs[1].unit.key, targets = {},
                            before = inputs, width = CHOICE_WIDTH, height = 0,
                        }
                        choiceJunctions[key], junctions[#junctions + 1] = junction, junction
                    end
                    tinsert(junction.targets, unit)
                    tinsert(unit.before, {unit = junction, kind = "required"})
                end
            end
        end
        local requirements = _GetRequirements(unit)
        if requirements then
            if not byRequirements[requirements] then
                byRequirements[requirements] = {}
                groups[#groups + 1] = byRequirements[requirements]
            end
            tinsert(byRequirements[requirements], unit)
        end
    end
    for _, targets in ipairs(groups) do
        if #targets > 1 then
            local first = targets[1]
            local junction = {
                isJunction = true, name = "shared" .. first.key, key = first.key, targets = targets, before = first.before,
                width = JUNCTION_WIDTH, height = 0,
            }
            junctions[#junctions + 1] = junction
            local splits = _FindSplits(targets, quests)
            for _, target in ipairs(targets) do target.before = {{unit = junction, kind = "required", split = splits[target]}} end
        end
    end

    local nodes = {}
    for index, unit in ipairs(units) do nodes[index] = unit end
    for _, junction in ipairs(junctions) do nodes[#nodes + 1] = junction end
    for _, node in ipairs(nodes) do node.after = {} end
    -- The lines to a junction come first, so they are together
    for index = #junctions, 1, -1 do
        for _, input in ipairs(junctions[index].before) do tinsert(input.unit.after, junctions[index]) end
    end
    for _, unit in ipairs(units) do
        for _, input in ipairs(unit.before) do tinsert(input.unit.after, unit) end
    end
    return nodes
end

---@param before JourneyChainLayout.Input[]
---@param result JourneyChainLayout.Input[]?
---@return JourneyChainLayout.Input[] inputs The quests behind them, without the junctions in between
local function _GetQuestInputs(before, result)
    result = result or {}
    for _, input in ipairs(before) do
        if input.unit.isJunction then _GetQuestInputs(input.unit.before, result) else result[#result + 1] = input end
    end
    return result
end

---@param node table
---@return JourneyChainLayout.Unit[] units The quests that lines into a node lead to
local function _GetTargets(node)
    return node.isJunction and node.targets or node.stack or {node}
end

---@param inputs JourneyChainLayout.Input[] Each with the quest that a line comes from
---@param targets JourneyChainLayout.Unit[]
---@return JourneyChainLayout.Link[]
local function _LinkAll(inputs, targets)
    local links = {}
    for _, input in ipairs(inputs) do
        for _, target in ipairs(targets) do
            links[#links + 1] = {
                from = input.unit.lead, to = target.lead, need = input.need or (target.inStack and target.before[1].need) or nil,
                choice = input.choice, isOptional = input.kind == "optional" or nil,
            }
        end
    end
    return links
end

---@param edge table
---@return JourneyChainLayout.Link[]
local function _LinkEdge(edge)
    local from = edge.from
    local inputs = from.isJunction and _GetQuestInputs(from.before) or from.above and _GetQuestInputs(from.owner.before)
        or {{unit = from, kind = edge.kind, need = edge.need, choice = edge.choice}}
    return _LinkAll(inputs, _GetTargets(edge.to))
end

--------------------------------------------------------------- Stacks --------------------------------------------------------------

---@return number columns As many as wanted, if there is room for them
local function _LimitColumns(members, wanted, maxWidth)
    local width = 0
    for _, member in ipairs(members) do width = max(width, member.width) end
    return max(1, min(wanted, MAX_STACK_COLUMNS, floor((maxWidth - STACK_INSET + CARD_GAP) / (width + CARD_GAP))))
end

---Puts cards below each other in columns.
---@return number width Of one column
---@return number height
local function _FillColumns(members, columns, inset)
    local perColumn, width, height = ceil(#members / columns), 0, 0
    for _, member in ipairs(members) do width = max(width, member.width) end
    for index, member in ipairs(members) do
        local column, y = floor((index - 1) / perColumn), 0
        if (index - 1) % perColumn > 0 then
            local above = members[index - 1]
            y = above.stackY + above.height + STACK_GAP
        end
        member.inStack, member.column = true, column
        member.stackX, member.stackY = inset + width / 2 + column * (width + CARD_GAP), y
        height = max(height, y + member.height)
    end
    return width, height
end

---@return any value Of the only input of each unit, if it is the same for all of them
local function _GetShared(units, field)
    local value = units[1].before[1][field]
    for _, unit in ipairs(units) do
        if unit.before[1][field] ~= value then return end
    end
    return value
end

---Three or more quests that lead nowhere stack below the quest they need, instead of all standing beside each other.
local function _StackEndings(unit, quests, maxWidth)
    local endings, splitSizes = {}, {}
    for _, output in ipairs(unit.after) do
        for _, input in ipairs(output.before) do
            if input.unit == unit and input.split then splitSizes[input.split] = (splitSizes[input.split] or 0) + 1 end
        end
    end
    for _, output in ipairs(unit.after) do
        local input = output.before[1]
        if #output.after == 0 and #output.before == 1 and input.kind ~= "optional" and not output.folded
            and not (input.split and splitSizes[input.split] <= 3) then -- A small choice is clearer side by side
            endings[#endings + 1] = output
        end
    end
    if #endings < 3 then return end
    table.sort(endings, function(a, b)
        local rankA, rankB = quests.GetRank(a.lead), quests.GetRank(b.lead)
        if rankA ~= rankB then return rankA < rankB end
        local nameA, nameB = tostring(quests.GetName(a.lead)), tostring(quests.GetName(b.lead))
        if nameA ~= nameB then return nameA < nameB end
        return a.lead < b.lead
    end)
    local total = 0
    for _, ending in ipairs(endings) do total = total + ending.height + STACK_GAP end
    local isWholeRow = #endings == #unit.after
    local columns = _LimitColumns(endings, floor(total / (isWholeRow and 420 or 640)) + 1, maxWidth)
    local width, height = _FillColumns(endings, columns, STACK_INSET)
    unit.stackBelow = {
        stack = endings, columns = columns, columnWidth = width + CARD_GAP, owner = unit, up = {}, down = {},
        width = columns * width + (columns - 1) * CARD_GAP + STACK_INSET, height = height,
        before = {{unit = unit, kind = "required"}},
        need = _GetShared(endings, "need"), split = _GetShared(endings, "split"),
    }
end

---Five or more quests that are only needed for one other quest stack above it.
local function _StackStarts(unit, maxWidth)
    if #unit.before < 5 then return end
    local starts = {}
    for _, input in ipairs(unit.before) do
        local source = input.unit
        if #source.before > 0 or #source.after > 1 or source.folded or source.inStack or input.kind ~= unit.before[1].kind then return end
        starts[#starts + 1] = source
    end
    table.sort(starts, function(a, b) return a.key < b.key end)
    local columns = _LimitColumns(starts, ceil(#starts / 5), maxWidth)
    local width, height = _FillColumns(starts, columns, 0)
    unit.stackAbove = {
        stack = starts, columns = columns, columnWidth = width + CARD_GAP, owner = unit, up = {}, down = {}, above = true,
        width = columns * width + (columns - 1) * CARD_GAP + STACK_INSET, height = height + 12,
        before = {}, kind = unit.before[1].kind,
    }
end

---------------------------------------------------------------- Rows ---------------------------------------------------------------

---Everything that takes up space in a row: units, stacks, and the points where a line passes a row.
---@return table[] nodes
---@return number rowCount
local function _AssignRows(units)
    local nodes, rowCount = {}, 0
    local function GetRow(unit)
        if unit.row then return unit.row end
        unit.row = 1
        local row = unit.stackAbove and 2 or 1
        for _, input in ipairs(unit.before) do
            if not input.unit.inStack then row = max(row, GetRow(input.unit) + 1) end
        end
        unit.row = row
        return row
    end
    local function Add(node, row)
        node.row = row
        rowCount = max(rowCount, row)
        nodes[#nodes + 1] = node
    end
    for _, unit in ipairs(units) do
        if not unit.inStack then Add(unit, GetRow(unit)) end
    end
    -- A quest that starts the chain goes right above the quest it leads to
    for _, unit in ipairs(units) do
        if not unit.inStack and #unit.before == 0 and not unit.stackBelow then
            local row = huge
            for _, output in ipairs(unit.after) do row = min(row, output.row) end
            if row ~= huge then unit.row = max(1, row - 1) end
        end
    end
    for _, unit in ipairs(units) do
        if unit.stackBelow then Add(unit.stackBelow, unit.row + 1) end
        if unit.stackAbove then Add(unit.stackAbove, unit.row - 1) end
    end
    return nodes, rowCount
end

---@return table[] edges Each passes one point per row between its two ends
local function _Connect(nodes, rowCount)
    local edges = {}
    local function Link(from, to)
        tinsert(from.down, to)
        tinsert(to.up, from)
    end
    local function AddPoint(from, row, width)
        local point = {isPoint = true, width = width, height = 0, row = row, up = {}, down = {}}
        nodes[#nodes + 1] = point
        Link(from, point)
        return point
    end
    local function AddEdge(from, to, input)
        local edge, previous = {from = from, to = to, kind = input.kind, need = input.need, split = input.split, choice = input.choice}, from
        edge.points = {}
        for row = from.row + 1, to.row - 1 do
            previous = AddPoint(previous, row, 4)
            tinsert(edge.points, previous)
        end
        Link(previous, to)
        edges[#edges + 1] = edge
    end
    for index = 1, #nodes do
        local node = nodes[index]
        for _, input in ipairs(node.before) do
            if not input.unit.inStack then AddEdge(input.unit, node, input) end
        end
        if node.stackAbove then AddEdge(node.stackAbove, node, {kind = node.stackAbove.kind}) end
    end
    -- A tall stack keeps its columns free in the rows beside it
    for index = 1, #nodes do
        local node = nodes[index]
        if node.stack and not node.above then
            local previous, left, row = node, node.height - 60, node.row + 1
            while left > 0 and row <= rowCount do
                previous = AddPoint(previous, row, node.width)
                previous.isReserved = true
                left, row = left - 94, row + 1
            end
        end
    end
    return edges
end

local function _SetIndexes(row)
    for index, node in ipairs(row) do node.index = index end
end

local function _CountCrossings(rows)
    local total = 0
    for rowIndex = 1, #rows - 1 do
        local row, passed = rows[rowIndex], {}
        for index = 1, #rows[rowIndex + 1] do passed[index] = 0 end
        for index = #row, 1, -1 do
            for _, below in ipairs(row[index].down) do
                for left = 1, below.index - 1 do total = total + passed[left] end
            end
            for _, below in ipairs(row[index].down) do passed[below.index] = passed[below.index] + 1 end
        end
    end
    return total
end

---Orders every row so that few lines cross. Each quest goes to the average place of the quests it is connected to, which is repeated
---up and down the chain. The best order seen is the one that is used.
---@return table[][] rows
local function _OrderRows(nodes, rowCount)
    local rows, placed, starts = {}, {}, {}
    for row = 1, rowCount do rows[row] = {} end
    local function Place(node)
        if placed[node] then return end
        placed[node] = true
        tinsert(rows[node.row], node)
        for _, below in ipairs(node.down) do Place(below) end
    end
    for _, node in ipairs(nodes) do
        if #node.up == 0 then starts[#starts + 1] = node end
    end
    table.sort(starts, function(a, b)
        if a.row ~= b.row then return a.row < b.row end
        return (a.key or a.owner.key) < (b.key or b.owner.key)
    end)
    for _, node in ipairs(starts) do Place(node) end
    for _, row in ipairs(rows) do _SetIndexes(row) end

    local function Copy()
        local copy = {}
        for index, row in ipairs(rows) do copy[index] = {unpack(row)} end
        return copy
    end
    local function SortBy(row, side)
        for _, node in ipairs(row) do
            local sum = 0
            for _, neighbor in ipairs(node[side]) do sum = sum + neighbor.index end
            node.wantedIndex = #node[side] > 0 and sum / #node[side] or node.index
        end
        table.sort(row, function(a, b)
            if a.wantedIndex ~= b.wantedIndex then return a.wantedIndex < b.wantedIndex end
            return a.index < b.index
        end)
        _SetIndexes(row)
    end
    local best, fewest = Copy(), _CountCrossings(rows)
    for _ = 1, #nodes > 600 and 4 or 10 do
        if fewest == 0 then break end
        for row = 2, rowCount do SortBy(rows[row], "up") end
        for row = rowCount - 1, 1, -1 do SortBy(rows[row], "down") end
        local crossings = _CountCrossings(rows)
        if crossings < fewest then best, fewest = Copy(), crossings end
    end
    for _, row in ipairs(best) do _SetIndexes(row) end
    return best
end

-------------------------------------------------------------- Columns --------------------------------------------------------------

---@return number distance Between the centers of two neighbors in a row
local function _GetDistance(left, right)
    return (left.width + right.width) / 2 + ((left.isPoint or right.isPoint) and LINE_GAP or CARD_GAP)
end

---A stretch of a line that passes several rows, or the space beside a tall stack
local function _IsLongLine(above, below)
    return below.isPoint and (above.isPoint or below.isReserved)
end

---Finds the lines that cross a long line. The long one stays straight, so the other one has to bend.
---@return table<table, table<table, boolean>> bent By the upper and then the lower end
local function _FindBentLines(rows)
    local bent = {}
    for rowIndex = 2, #rows do
        local row, from, nextIndex = rows[rowIndex], 0, 1
        for index, node in ipairs(row) do
            local above = node.up[1]
            local isLong = above and _IsLongLine(above, node)
            if isLong or index == #row then
                local to = isLong and above.index or #rows[rowIndex - 1] + 1
                for passed = nextIndex, index do
                    for _, other in ipairs(row[passed].up) do
                        if (other.index < from or other.index > to) and not _IsLongLine(other, row[passed]) then
                            bent[other] = bent[other] or {}
                            bent[other][row[passed]] = true
                        end
                    end
                end
                nextIndex, from = index + 1, to
            end
        end
    end
    return bent
end

---Puts every quest in line with the middle one of the quests it is connected to, and moves the lines of quests that come out of
---it as close together as they fit.
---@param rows table[][]
---@param bent table<table, table<table, boolean>>
---@param side "up"|"down" Which connected quests to look at
---@param isMirrored boolean Whether to work from right to left
---@return table<table, number> x By node
local function _AlignTowards(rows, bent, side, isMirrored)
    -- Nodes in line with each other are a column. Its first node stands for all of it.
    local columnOf, isAligned = {}, {}
    local function GetPosition(node) return isMirrored and -node.index or node.index end
    local first, last, step = 1, #rows, 1
    if side == "down" then first, last, step = #rows, 1, -1 end
    for rowIndex = first, last, step do
        local row, reached = rows[rowIndex], -huge
        for position = 1, #row do
            local node = row[isMirrored and #row + 1 - position or position]
            local neighbors = {unpack(node[side])}
            table.sort(neighbors, function(a, b) return GetPosition(a) < GetPosition(b) end)
            columnOf[node] = node
            for middle = floor((#neighbors + 1) / 2), ceil((#neighbors + 1) / 2) do
                local neighbor = neighbors[middle]
                local isBent = neighbor and (bent[neighbor] and bent[neighbor][node] or bent[node] and bent[node][neighbor])
                if neighbor and columnOf[node] == node and not isAligned[neighbor] and GetPosition(neighbor) > reached and not isBent then
                    columnOf[node], isAligned[neighbor] = columnOf[neighbor], true
                    reached = GetPosition(neighbor)
                end
            end
        end
    end

    local columns, before, after = {}, {}, {}
    for _, row in ipairs(rows) do
        for position = 1, #row do
            local node = row[isMirrored and #row + 1 - position or position]
            local column = columnOf[node]
            if not before[column] then
                before[column], after[column] = {}, {}
                columns[#columns + 1] = column
            end
            local previous = position > 1 and row[isMirrored and #row + 2 - position or position - 1]
            if previous then
                local distance = _GetDistance(previous, node)
                local other = columnOf[previous]
                before[column][other] = max(before[column][other] or 0, distance)
                after[other][column] = before[column][other]
            end
        end
    end
    -- As far to the left as possible first, and then back towards what is on the right
    local x, sorted = {}, {}
    local function PlaceLeft(column)
        if x[column] then return end
        x[column] = 0
        local left = 0
        for other, distance in pairs(before[column]) do
            PlaceLeft(other)
            left = max(left, x[other] + distance)
        end
        x[column] = left
        sorted[#sorted + 1] = column
    end
    for _, column in ipairs(columns) do PlaceLeft(column) end
    for index = #sorted, 1, -1 do
        local column, right = sorted[index], huge
        for other, distance in pairs(after[column]) do right = min(right, x[other] - distance) end
        if right ~= huge then x[column] = max(x[column], right) end
    end

    local result = {}
    for node, column in pairs(columnOf) do result[node] = isMirrored and -x[column] or x[column] end
    return result
end

---Gives every node its x, after "Fast and Simple Horizontal Coordinate Assignment" by Brandes and Koepf. It aligns all quests to
---the quests above and below them, from the left and from the right. The middle of these four is balanced, and keeps every
---distance, since all four do.
local function _AlignColumns(rows)
    local bent, alignments, narrowest = _FindBentLines(rows), {}, nil
    for _, side in ipairs({"up", "down"}) do
        for _, isMirrored in ipairs({false, true}) do
            local alignment = {x = _AlignTowards(rows, bent, side, isMirrored), isMirrored = isMirrored, left = huge, right = -huge}
            for node, x in pairs(alignment.x) do
                alignment.left, alignment.right = min(alignment.left, x - node.width / 2), max(alignment.right, x + node.width / 2)
            end
            alignments[#alignments + 1] = alignment
            if not narrowest or alignment.right - alignment.left < narrowest.right - narrowest.left then narrowest = alignment end
        end
    end
    for _, row in ipairs(rows) do
        for _, node in ipairs(row) do
            local xs = {}
            for index, alignment in ipairs(alignments) do
                local shift = alignment.isMirrored and narrowest.right - alignment.right or narrowest.left - alignment.left
                xs[index] = alignment.x[node] + shift
            end
            table.sort(xs)
            node.x = (xs[2] + xs[3]) / 2
        end
    end
end

---Puts the start of the chain in the middle above the quests it leads to, and the end in the middle below those it needs. Quests in a
---plain row move together, so they stay in line. Nothing moves if there is no room.
---@param rows table[][]
local function _CenterEnds(rows)
    local function GetMiddle(nodes)
        local xs = {}
        for index, node in ipairs(nodes) do xs[index] = node.x end
        table.sort(xs)
        -- The line to the middle one of an odd number is straight
        return #xs % 2 == 1 and xs[(#xs + 1) / 2] or (xs[1] + xs[#xs]) / 2
    end
    local function HasRoom(node, x)
        local left, right = rows[node.row][node.index - 1], rows[node.row][node.index + 1]
        return (not left or x - left.x >= _GetDistance(left, node)) and (not right or right.x - x >= _GetDistance(node, right))
    end
    ---@param side "up"|"down" Where the quests are that it is centered on
    ---@param otherSide "up"|"down"
    local function Center(node, side, otherSide)
        local members, last = {node}, node
        while #last[otherSide] == 1 and #last[otherSide][1][side] == 1 do
            last = last[otherSide][1]
            members[#members + 1] = last
        end
        if #last[otherSide] > 0 then return end
        local x = GetMiddle(node[side])
        for _, member in ipairs(members) do
            if not HasRoom(member, x) then return end
        end
        for _, member in ipairs(members) do member.x = x end
    end
    for index = #rows, 1, -1 do
        for _, node in ipairs(rows[index]) do
            if #node.up > 1 then Center(node, "up", "down") end
        end
    end
    for _, row in ipairs(rows) do
        for _, node in ipairs(row) do
            if #node.down > 1 then Center(node, "down", "up") end
        end
    end
end

--------------------------------------------------------------- Lines ---------------------------------------------------------------

---Where a line enters a node
local function _GetEntryX(node)
    return node.stack and not node.above and node.x - node.width / 2 + 3 or node.x
end

---Finds out what a fork has to say: that the player has to choose, or that the quest above doesn't have to be finished.
---@param list table[] The hops that leave the node
local function _FindForkLabels(node, list, bar)
    if node.isPoint or #list < 2 then return end
    local bySplit, splits = {}, {}
    local need = list[1].edge.need
    for _, hop in ipairs(list) do
        if hop.edge.need ~= need or hop.isJoined then need = nil end
        local split = hop.edge.split
        if split then
            if not bySplit[split] then
                bySplit[split] = {}
                splits[#splits + 1] = bySplit[split]
            end
            tinsert(bySplit[split], hop)
        end
    end
    bar.labels = {}
    for _, hops in ipairs(splits) do
        if #hops > 1 then
            for _, hop in ipairs(hops) do hop.isSplit = true end
            tinsert(bar.labels, {isSplit = true, hops = #hops < #list and hops or nil, need = #hops == #list and need or nil})
        end
    end
    if need and #bar.labels == 0 then tinsert(bar.labels, {need = need}) end
    for _, hop in ipairs(list) do hop.isNeedSaid = need ~= nil end
    bar.hasLabel = #bar.labels > 0
end

---@param node table
---@param hop table One of several that leave the node
---@param joining table[] All hops into the join it leads to
---@return boolean wouldCross Whether it would cross another line into the same join on its way from the fork of the node
local function _WouldCrossItsJoin(node, hop, joining)
    for _, other in ipairs(joining) do
        if other ~= hop and (other.from.x - node.x) * (other.from.x - hop.x) < 0 then return true end
    end
    return false
end

---Gives lines to joins their own way out of a card, on the side of their join.
---@param exits {node: table, direction: number, hops: table[]}[]
---@param node table
---@param hops table[]
local function _AddExits(exits, node, hops)
    for _, direction in ipairs({-1, 1}) do
        local exit = {node = node, direction = direction, hops = {}}
        for _, hop in ipairs(hops) do
            if (hop.to.x < node.x) == (direction < 0) then
                tinsert(exit.hops, hop)
                hop.x = node.x + direction * EXIT_OFFSET
            end
        end
        if #exit.hops > 0 then exits[#exits + 1] = exit end
    end
end

---Puts lines that leave a card side by side in an order in which they don't cross: the outermost one goes to the highest join.
local function _PlaceExits(exits)
    for _, exit in ipairs(exits) do
        table.sort(exit.hops, function(a, b) return a.join.y > b.join.y end)
        local lane = min(EXIT_LANE, (exit.node.width / 2 - EXIT_OFFSET) / #exit.hops)
        for index, hop in ipairs(exit.hops) do hop.x = exit.node.x + exit.direction * (EXIT_OFFSET + (index - 1) * lane) end
    end
end

---Splits the edges into hops of one row, and gives every fork and join a bar in the gap between the rows. Forks run in the upper part
---of a gap and joins in the lower part.
---@return table[] hops
---@return table[] gaps
---@return table[] arriving
---@return table[] leaving
---@return table[] exits
local function _RouteLines(edges, rowCount)
    local hops, leaving, arriving, gaps, exits = {}, {}, {}, {}, {}
    for row = 1, rowCount do gaps[row] = {forks = {}, joins = {}} end
    local function Append(lists, node, hop)
        if not lists[node] then
            lists[node] = {node = node}
            lists[#lists + 1] = lists[node]
        end
        tinsert(lists[node], hop)
    end
    for _, edge in ipairs(edges) do
        local previous = edge.from
        for index = 1, #edge.points + 1 do
            local node = edge.points[index] or edge.to
            local hop = {edge = edge, from = previous, to = node}
            hops[#hops + 1] = hop
            Append(leaving, previous, hop)
            Append(arriving, node, hop)
            previous = node
        end
    end
    local function AddBar(bars, node, list)
        local bar = {low = node.x, high = node.x, node = node}
        for _, hop in ipairs(list) do bar.low, bar.high = min(bar.low, hop.x), max(bar.high, hop.x) end
        bars[#bars + 1] = bar
        return bar
    end

    for _, list in ipairs(arriving) do
        table.sort(list, function(a, b) return a.from.x < b.from.x end)
        for index, hop in ipairs(list) do
            hop.isJoined = #list > 1
            hop.x = hop.isJoined and list.node.x + (index - (#list + 1) / 2) * 20 or _GetEntryX(list.node)
        end
    end
    for _, list in ipairs(leaving) do
        local node, only = list.node, #list == 1 and list[1]
        if only and node.stackBelow == only.to and not node.isJunction then
            only.isBracket = true -- The lines beside the stack start at the card itself
            if only.to.columns == 1 then
                only.to.x = max(only.to.x, node.x - node.width / 2 + 5 + only.to.width / 2 - 3) -- Below the card, not beside it
            end
        elseif only and (only.isJoined or floor(only.x + 0.5) == floor(node.x + 0.5)) then
            only.x = node.x
        else
            -- A line that would cross others into its join goes down below the card first, and leaves at the height of that join. So does
            -- one beside a line that goes straight down. Not if the player has to choose, since that is said on the fork.
            local direct, forked, straight = {}, {}, nil
            local hasSplit = false
            for _, hop in ipairs(list) do
                if not hop.isJoined and floor(hop.x + 0.5) == floor(node.x + 0.5) then straight = hop end
                hasSplit = hasSplit or hop.edge.split ~= nil
            end
            for _, hop in ipairs(list) do
                local isDirect = hop.isJoined and not hasSplit and (straight or _WouldCrossItsJoin(node, hop, arriving[hop.to]))
                tinsert(isDirect and direct or forked, hop)
            end
            local hasExits = #direct > 0 and (straight ~= nil or #direct > 1)
            if hasExits then
                -- They can't share a line: it would look as if the quest at its end needs everything of the joins on the way
                _AddExits(exits, node, direct)
                if straight then straight.passes = direct end
                if #forked > (straight and 1 or 0) then
                    for _, hop in ipairs(direct) do tinsert(forked, hop) end
                else
                    forked = {}
                end
            elseif direct[1] then
                direct[1].x, direct[1].leavesAtJoin = node.x, true
            end
            for _, hop in ipairs(list) do hop.isShared = not hasExits or #forked > 0 end
            if #forked > 0 then
                local bar = AddBar(gaps[node.row].forks, node, forked)
                for _, hop in ipairs(forked) do hop.fork = bar end
                _FindForkLabels(node, forked, bar)
            end
        end
    end
    for _, list in ipairs(arriving) do
        if #list > 1 then
            local bar = AddBar(gaps[list.node.row - 1].joins, list.node, list)
            for _, hop in ipairs(list) do hop.join = bar end
        end
    end
    for _, list in ipairs(arriving) do
        local node, hop = list.node, list[1]
        local isLabeled = #list == 1 and not node.isPoint and not node.stack and not hop.edge.from.above
            and (hop.edge.kind == "optional" or (hop.edge.need and not hop.isNeedSaid))
        if isLabeled then hop.isLabeled, gaps[node.row - 1].hasLabel = true, true end
    end
    return hops, gaps, arriving, leaving, exits
end

---Bars that would overlap go below each other.
---@return number laneCount
local function _AssignLanes(bars)
    table.sort(bars, function(a, b)
        if a.low ~= b.low then return a.low < b.low end
        return a.high < b.high
    end)
    local ends = {}
    for _, bar in ipairs(bars) do
        local lane = 1
        while ends[lane] and ends[lane] > bar.low - 12 do lane = lane + 1 end
        ends[lane], bar.lane = bar.high, lane
    end
    return #ends
end

---@return boolean isCrossed Whether a bar in the gap passes the columns of a stack
local function _IsCrossed(stack, gap)
    local left, right = stack.x - stack.width / 2 - 6, stack.x + stack.width / 2 + 6
    for _, bars in ipairs({gap.forks, gap.joins}) do
        for _, bar in ipairs(bars) do
            if bar.low < right and bar.high > left then return true end
        end
    end
    return false
end

local function _SetHeights(rows, gaps)
    local y, tallStacks = 0, {}
    for rowIndex, row in ipairs(rows) do
        for _, stack in ipairs(tallStacks) do
            for _, node in ipairs(row) do
                if not node.isReserved and abs(node.x - stack.x) < (node.width + stack.width) / 2 + 6 then
                    y = max(y, stack.y + stack.height + 24)
                end
            end
        end
        local height, hasCard = 0, false
        for _, node in ipairs(row) do
            hasCard = hasCard or not (node.isPoint or node.isJunction)
            local offset = (node.need or node.split) and LABELED_STACK_OFFSET or STACK_OFFSET
            node.y = node.isRaised and node.owner.y + node.owner.height + offset or y
            if node.stack and not node.above then
                tallStacks[#tallStacks + 1] = node
                if #row == 1 then height = max(height, 60) end
            else
                height = max(height, node.height)
            end
        end

        local gap = gaps[rowIndex]
        gap.y = y + height
        -- Bars that would run through a tall stack go below it
        for _, stack in ipairs(tallStacks) do
            if _IsCrossed(stack, gap) then gap.y = max(gap.y, stack.y + stack.height) end
        end
        local forkLanes, joinLanes = _AssignLanes(gap.forks), _AssignLanes(gap.joins)
        local forkOffset, lineLength, forkNeck = hasCard and FORK_OFFSET or JUNCTION_FORK_OFFSET, ROW_GAP, FORK_NECK
        for _, bar in ipairs(gap.forks) do
            if bar.hasLabel then
                forkOffset, forkNeck = hasCard and LABELED_FORK_OFFSET or LABELED_JUNCTION_FORK_OFFSET, LABELED_FORK_NECK
            end
        end
        local joinNeck = JUNCTION_NECK
        for _, bar in ipairs(gap.joins) do
            if not bar.node.isJunction then joinNeck = JOIN_NECK end
        end
        if gap.hasLabel then lineLength, forkNeck = LABELED_LINE, LABELED_LINE end
        local forkEnd = forkLanes > 0 and forkOffset + (forkLanes - 1) * FORK_LANE or 0
        local joinEnd = forkEnd + JOIN_OFFSET + (joinLanes - 1) * JOIN_LANE
        for _, bar in ipairs(gap.forks) do bar.y = gap.y + forkOffset + (bar.lane - 1) * FORK_LANE end
        for _, bar in ipairs(gap.joins) do bar.y = gap.y + forkEnd + JOIN_OFFSET + (bar.lane - 1) * JOIN_LANE end
        -- A stack below its own quest starts right there, unless a line passes in between
        for _, stack in ipairs(rows[rowIndex + 1] or {}) do
            stack.isRaised = stack.stack and not stack.above and stack.columns == 1 and not stack.owner.isJunction
                and not _IsCrossed(stack, gap)
        end
        y = gap.y + max(lineLength, forkLanes > 0 and forkEnd + forkNeck or 0, joinLanes > 0 and joinEnd + joinNeck or 0)
    end
end

---Lines that run on top of each other become pieces that are drawn once, and that know every quest they lead to.
local function _MergeShared(segments)
    local result, groups = {}, {}
    for _, segment in ipairs(segments) do
        if segment.shares then
            local isVertical = abs(segment.x1 - segment.x2) < 0.5
            local at = floor((isVertical and segment.x1 or segment.y1) * 2 + 0.5)
            local key = tostring(segment.shares) .. segment.role .. (isVertical and "v" or "h") .. at
            local group = groups[key]
            if not group then
                group = {isVertical = isVertical, first = segment}
                groups[key], groups[#groups + 1] = group, group
            end
            local from, to = isVertical and segment.y1 or segment.x1, isVertical and segment.y2 or segment.x2
            tinsert(group, {low = min(from, to), high = max(from, to), segment = segment})
        else
            result[#result + 1] = segment
        end
    end
    for _, group in ipairs(groups) do
        local stops = {}
        for _, part in ipairs(group) do
            tinsert(stops, part.low)
            tinsert(stops, part.high)
        end
        table.sort(stops)
        for index = 2, #stops do
            local low, high = stops[index - 1], stops[index]
            local links, kind = {}, nil
            if high - low >= 0.5 then
                for _, part in ipairs(group) do
                    if part.low < low + 0.25 and part.high > high - 0.25 then
                        for _, link in ipairs(part.segment.links) do links[#links + 1] = link end
                        kind = (not kind or kind == part.segment.kind) and part.segment.kind or "required"
                    end
                end
            end
            if #links > 0 then
                local first, previous = group.first, result[#result]
                local continues = previous and previous.group == group and previous.high == low
                if continues then previous.continuesEnd = true end
                result[#result + 1] = {
                    group = group, high = high, continuesStart = continues or (index == 2 and first.continuesStart),
                    x1 = group.isVertical and first.x1 or low, x2 = group.isVertical and first.x1 or high,
                    y1 = group.isVertical and low or first.y1, y2 = group.isVertical and high or first.y1,
                    role = first.role, kind = kind, links = links,
                }
            end
        end
    end
    return result
end

---Where two lines cross, the vertical one gets a small gap. Otherwise they look connected, which lines only are where one of them ends.
---@param segments JourneyChainLayout.Segment[]
---@return JourneyChainLayout.Segment[] segments
local function _CutCrossings(segments)
    local result, verticals, horizontals = {}, {}, {}
    for _, segment in ipairs(segments) do tinsert(abs(segment.x1 - segment.x2) < 0.5 and verticals or horizontals, segment) end
    table.sort(horizontals, function(a, b) return a.y1 < b.y1 end)
    for _, horizontal in ipairs(horizontals) do result[#result + 1] = horizontal end
    for _, vertical in ipairs(verticals) do
        local piece = vertical
        for _, horizontal in ipairs(horizontals) do
            local y = horizontal.y1
            if y + CROSSING_GAP >= piece.y2 then break end
            if y - CROSSING_GAP > piece.y1 and vertical.x1 > min(horizontal.x1, horizontal.x2) + 1
                and vertical.x1 < max(horizontal.x1, horizontal.x2) - 1 then
                local rest = {}
                for key, value in pairs(piece) do rest[key] = value end
                piece.y2, piece.arrow, piece.continuesEnd = y - CROSSING_GAP, nil, true
                rest.y1, rest.fade, rest.continuesStart = y + CROSSING_GAP, nil, true
                result[#result + 1] = piece
                piece = rest
            end
        end
        result[#result + 1] = piece
    end
    return result
end

---@param node table The quest or junction that the join leads to
---@param links JourneyChainLayout.Link[]
---@return JourneyChainLayout.Label
local function _GetJoinLabel(node, links, x, y)
    local unit, optional = _GetTargets(node)[1], 0
    for _, input in ipairs(node.before) do
        if input.kind == "optional" then optional = optional + 1 end
    end
    local needed = node.isChoice and 1 or _CountNeeded(unit)
    return {
        id = "join" .. _GetName(node), units = _GetTargets(node), links = links, x = x, y = y, isJoin = true,
        isChoice = node.isChoice or (needed == 1 and #unit.choices == 1), needed = needed, optional = optional,
    }
end

---@return JourneyChainLayout.Segment[] segments
---@return table[] labels
local function _GetSegments(nodes, hops, gaps, arriving, leaving)
    local segments, labels = {}, {}
    local function Add(x1, y1, x2, y2, role, kind, links, shares)
        if abs(x1 - x2) < 0.5 and abs(y1 - y2) < 0.5 then return {} end
        local segment = {x1 = x1, y1 = y1, x2 = x2, y2 = y2, role = role, kind = kind, links = links, shares = shares}
        segments[#segments + 1] = segment
        return segment
    end

    local previous, previousEdge
    for _, hop in ipairs(hops) do
        local edge, from, to = hop.edge, hop.from, hop.to
        if hop.leavesAtJoin then hop.fork = hop.join end
        if edge ~= previousEdge then previous, previousEdge = nil, edge end
        local kind, startY = edge.kind, from.y + from.height
        local links = _LinkEdge(edge)
        local isJoined, hasArrow = #arriving[edge.to] > 1, to == edge.to and not to.stack and not to.isJunction
        -- A stack has several quests, so the line to it says that its own quest is done, and not what the first of the stack is
        local role = isJoined and "leg" or (edge.to.stack or edge.to.isJunction) and "stem" or edge.from.above and "neck" or "branch"
        local shares = role == "leg" and edge.to or role == "stem" and edge.from or nil
        if edge.from.above then kind = "required" end
        local endY = hop.join and hop.join.y or to.y
        if not hop.isBracket then
            if hop.fork then
                local barRole, barShares = role, shares
                if hop.isShared then barRole, barShares = "stem", edge.from end
                local barKind = hop.isSplit and "choice" or kind
                Add(from.x, startY, from.x, hop.fork.y, barRole, hop.isSplit and "required" or kind, links, barShares)
                    .continuesStart = not from.isPoint
                Add(from.x, hop.fork.y, hop.x, hop.fork.y, barRole, barKind, links, barShares)
                startY = hop.fork.y
                if not isJoined then kind = barKind end
            end
            local down
            if previous and not hop.fork and abs(previous.x2 - hop.x) < 0.5 and abs(previous.y2 - startY) < 0.5 then
                -- Goes straight on through this row
                down = previous
                down.y2 = endY
            else
                down = Add(hop.x, startY, hop.x, endY, role, kind, links, role == "stem" and shares or nil)
                down.fade = hop.isShared and role ~= "stem"
                down.continuesStart = not hop.fork and not from.isPoint
            end
            down.arrow = hasArrow and not hop.join
            previous = down.x1 and not hop.join and down or nil
            if hop.join then Add(hop.x, endY, to.x, endY, role, kind, links, shares) end
        end
    end

    for _, list in ipairs(arriving) do
        local node, first = list.node, list[1]
        if #list > 1 then
            local links = _LinkAll(_GetQuestInputs(node.before), _GetTargets(node))
            if node.isJunction then
                -- Goes on into the lines to the quests that share this join
                Add(node.x, first.join.y, node.x, node.y, "stem", "required", links, node).continuesEnd = true
            else
                Add(node.x, first.join.y, node.x, node.y, "neck", "required", links).arrow = true
            end
            labels[#labels + 1] = _GetJoinLabel(node, links, node.x, first.join.y)
        elseif first.isLabeled then
            local top = first.fork and first.fork.y or gaps[node.row - 1].y
            for _, other in ipairs(first.passes or {}) do top = max(top, other.join.y) end
            labels[#labels + 1] = {
                id = "line" .. _GetName(node), units = {node}, x = node.x, y = (top + node.y) / 2 - 4, isBeside = true,
                isOptional = first.edge.kind == "optional", need = first.edge.need,
            }
        end
    end
    for _, list in ipairs(leaving) do
        local bar, previousX = list[1].fork, -huge
        for index, label in ipairs(bar and bar.labels or {}) do
            local x = list.node.x
            if label.hops then
                local low, high = huge, -huge
                for _, hop in ipairs(label.hops) do low, high = min(low, hop.x), max(high, hop.x) end
                x = max((low + high) / 2, previousX + SPLIT_LABEL_WIDTH)
            end
            previousX = x
            labels[#labels + 1] = {
                id = "fork" .. _GetName(list.node) .. "-" .. index, units = _GetTargets(list.node), x = x, y = bar.y,
                isLeaving = not list.node.isJunction,
                isSplit = label.isSplit, need = label.need,
            }
        end
    end

    for _, node in ipairs(nodes) do
        if node.stack and node.above then
            local barY, inputs = node.y + node.height, _GetQuestInputs(node.owner.before)
            for _, input in ipairs(inputs) do
                local member = input.unit
                local lineX = member.x + node.columnWidth - CARD_GAP - member.width / 2 + STACK_GAP
                local links, y = _LinkAll({input}, _GetTargets(node.owner)), member.y + STACK_LINE_Y
                Add(member.x + member.width / 2, y, lineX, y, "leg", node.kind, links)
                Add(lineX, y, lineX, barY, "leg", node.kind, links, node)
                Add(lineX, barY, node.x, barY, "leg", node.kind, links, node)
            end
            labels[#labels + 1] = _GetJoinLabel(node.owner, _LinkAll(inputs, _GetTargets(node.owner)), node.x, barY)
        elseif node.stack then
            local owner, startX, isBracket = node.owner, _GetEntryX(node), arriving[node][1].isBracket
            local topY, ownerY = node.y - 12, owner.y + owner.height
            if isBracket and node.columns == 1 then topY = ownerY end
            if node.need or node.split then
                local isBeside = node.columns == 1
                labels[#labels + 1] = {
                    id = "stack" .. _GetName(owner), units = _GetTargets(owner), need = node.need, isSplit = node.split ~= nil, isBeside = isBeside,
                    isLeaving = not owner.isJunction,
                    x = isBeside and startX or owner.x, y = isBeside and node.y - STACK_LABEL_DISTANCE or topY,
                }
            end
            local kind = node.split and "choice" or "required"
            for _, member in ipairs(node.stack) do
                local lineX, y = startX + member.column * node.columnWidth, member.y + STACK_LINE_Y
                local links = _LinkAll(owner.isJunction and _GetQuestInputs(owner.before) or {{unit = owner, kind = "required"}}, {member})
                if isBracket and node.columns > 1 then
                    Add(owner.x, ownerY, owner.x, topY, "stem", "required", links, node)
                    Add(owner.x, topY, lineX, topY, "stem", kind, links, node)
                else
                    Add(startX, topY, lineX, topY, "stem", kind, links, node)
                end
                Add(lineX, topY, lineX, y, "stem", kind, links, node)
                Add(lineX, y, member.x - member.width / 2, y, "branch", kind, links)
            end
        end
    end
    return _CutCrossings(_MergeShared(segments)), labels
end

---------------------------------------------------------------- All ----------------------------------------------------------------

---@param units JourneyChainLayout.Unit[] Their width and height have to be set. Sets their x and y.
---@param quests JourneyChainLayout.Quests
---@param maxWidth number Stacks don't get wider than this. The whole chain still can.
---@return {segments: JourneyChainLayout.Segment[], labels: JourneyChainLayout.Label[], width: number, height: number}
function JourneyChainLayout.Place(units, quests, maxWidth)
    local unstacked = _AddJunctions(units, quests)
    for _, node in ipairs(unstacked) do
        node.up, node.down, node.row, node.inStack, node.stackBelow, node.stackAbove = {}, {}, nil, nil, nil, nil
    end
    for _, node in ipairs(unstacked) do _StackEndings(node, quests, maxWidth) end
    for _, node in ipairs(unstacked) do _StackStarts(node, maxWidth) end

    local nodes, rowCount = _AssignRows(unstacked)
    local edges = _Connect(nodes, rowCount)
    local rows = _OrderRows(nodes, rowCount)
    _AlignColumns(rows)
    _CenterEnds(rows)
    local hops, gaps, arriving, leaving, exits = _RouteLines(edges, rowCount)
    _SetHeights(rows, gaps)
    _PlaceExits(exits)

    local left, right, bottom = huge, -huge, 0
    for _, node in ipairs(nodes) do
        left, right = min(left, node.x - node.width / 2), max(right, node.x + node.width / 2)
        if not node.isPoint then bottom = max(bottom, node.y + node.height) end
    end
    for _, node in ipairs(nodes) do node.x = node.x - left end
    for _, hop in ipairs(hops) do hop.x = hop.x - left end
    for _, node in ipairs(nodes) do
        for _, member in ipairs(node.stack or {}) do
            member.x, member.y = node.x - node.width / 2 + member.stackX, node.y + member.stackY
        end
    end
    local segments, labels = _GetSegments(nodes, hops, gaps, arriving, leaving)
    return {segments = segments, labels = labels, width = right - left, height = bottom}
end

return JourneyChainLayout
