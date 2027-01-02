dofile("setupTests.lua")

describe("JourneyChainLayout", function()
    ---@type JourneyChainLayout
    local JourneyChainLayout
    local names, exclusives, races, quests

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Modules/Journey/Details/JourneyChainLayout.lua")
        JourneyChainLayout = QuestieLoader:ImportModule("JourneyChainLayout")
        names, exclusives, races = {}, {}, {}
        quests = {
            GetName = function(id) return names[id] or "Quest " .. id end,
            GetExclusives = function(id) return exclusives[id] or {} end,
            GetRank = function() return 1 end,
            CanOfferBoth = function(id, otherId) return not races[id] or not races[otherId] or races[id] == races[otherId] end,
        }
    end)

    ---@param edges {[1]: number|number[], [2]: number, [3]: string?}[] From, to and kind, which is "required" by default. With several quests
    ---to come from, one of them is enough.
    ---@param choices QuestId[][]? Follow-ups of one quest that exclude each other
    local function CreateGraph(edges, choices)
        local graph, byId = {nodes = {}, edges = {}}, {}
        local function GetNode(id)
            if not byId[id] then
                byId[id] = {id = id, incoming = {}, outgoing = {}}
                table.insert(graph.nodes, byId[id])
            end
            return byId[id]
        end
        local function Connect(from, to, kind)
            local edge = {from = from, to = to, kind = kind or "required"}
            table.insert(from.outgoing, edge)
            table.insert(to.incoming, edge)
            table.insert(graph.edges, edge)
        end
        for _, entry in ipairs(edges) do
            local from = entry[1]
            if type(from) == "table" then
                from = {operator = "OR", incoming = {}, outgoing = {}}
                table.insert(graph.nodes, from)
                for _, id in ipairs(entry[1]) do Connect(GetNode(id), from, entry[3]) end
            else
                from = GetNode(from)
            end
            Connect(from, GetNode(entry[2]), entry[3])
        end
        for _, ids in ipairs(choices or {}) do
            local group = {quests = {}}
            for index, id in ipairs(ids) do
                group.quests[index] = GetNode(id)
                GetNode(id).incoming[1].exclusiveFork = group
            end
        end
        return graph
    end

    local function Place(units)
        for _, unit in ipairs(units) do unit.width, unit.height = JourneyChainLayout.GetWidth(unit), 60 end
        return JourneyChainLayout.Place(units, quests, 970)
    end

    local function GetLabels(edges, choices)
        local labels = {}
        for _, label in ipairs(Place((JourneyChainLayout.GetUnits(CreateGraph(edges, choices), quests))).labels) do
            table.insert(labels, {
                about = label.units[1].lead, need = label.need, isSplit = label.isSplit or nil, isJoin = label.isJoin, isOptional = label.isOptional or nil,
            })
        end
        return labels
    end

    describe("labels", function()
        it("should not say anything about quests that just follow each other", function()
            assert.are_same({}, GetLabels({{1, 2}, {2, 3}, {2, 4}}))
        end)

        it("should say that a parent quest has to be in the quest log", function()
            assert.are_same({{about = 2, need = "active"}}, GetLabels({{1, 2, "parent"}}))
        end)

        it("should say it once for all children, beside each other and in a stack", function()
            assert.are_same({{about = 1, need = "active"}}, GetLabels({{1, 2, "parent"}, {1, 3, "parent"}}))
            assert.are_same({{about = 1, need = "active"}}, GetLabels({{1, 2, "parent"}, {1, 3, "parent"}, {1, 4, "parent"}}))
        end)

        it("should say it only for the child when other quests need the parent to be finished", function()
            assert.are_same({{about = 2, need = "active"}}, GetLabels({{1, 2, "parent"}, {1, 3}}))
        end)

        it("should say that a quest only has to be accepted", function()
            assert.are_same({{about = 2, need = "accepted"}}, GetLabels({{1, 2, "startsWith"}}))
        end)

        it("should not say that the quest log is enough for a parent that has to be finished too", function()
            assert.are_same({}, GetLabels({{1, 2, "parent"}, {1, 2}}))
            assert.are_same({}, GetLabels({{1, 2}, {1, 2, "parent"}}))
        end)

        it("should say that the player can only do one of the quests that exclude each other", function()
            assert.are_same({{about = 1, isSplit = true}}, GetLabels({{1, 2}, {1, 3}}, {{2, 3}}))
        end)

        it("should not say it for quests of different races, where the character decides", function()
            races[2], races[3] = "Tauren", "NightElf"

            assert.are_same({}, GetLabels({{1, 2}, {1, 3}}, {{2, 3}}))
        end)

        it("should still say it for the quests of one race that exclude each other beside one of another race", function()
            races[2], races[3], races[4] = "Tauren", "Tauren", "NightElf"
            local units = JourneyChainLayout.GetUnits(CreateGraph({{1, 2}, {1, 3}, {1, 4}}, {{2, 3, 4}}), quests)

            local isSplit = {}
            for _, unit in ipairs(units) do isSplit[unit.key] = unit.inputs[1] and unit.inputs[1].split ~= nil or false end
            assert.are_same({false, true, true, false}, isSplit)
        end)

        it("should not offer a choice between versions of one quest", function()
            names[2], names[3], exclusives[2], exclusives[3] = "Same", "Same", {3}, {2}

            assert.are_same({}, GetLabels({{1, 2}, {1, 3}}, {{2, 3}}))
        end)
    end)

    describe("joins", function()
        ---@return string[] texts What each join says, like "any for 4" or "2 needed for 4"
        local function GetJoins(edges)
            local texts = {}
            for _, label in ipairs(Place((JourneyChainLayout.GetUnits(CreateGraph(edges), quests))).labels) do
                if label.isJoin then
                    local text = label.isChoice and "any" or label.needed .. " needed"
                    if label.optional > 0 then text = text .. ", " .. label.optional .. " optional" end
                    table.insert(texts, text .. " for " .. table.concat(JourneyChainLayout.GetKeys(label.units), " and "))
                end
            end
            table.sort(texts)
            return texts
        end

        it("should say that all quests are needed, or any of them", function()
            assert.are_same({"2 needed for 3"}, GetJoins({{1, 3}, {2, 3}}))
            assert.are_same({"any for 3"}, GetJoins({{{1, 2}, 3}}))
        end)

        it("should keep a choice apart from what is needed besides it", function()
            -- Cleansing of the Orb of Orahil needs the Fragments, and one of the two Shards
            assert.are_same({"2 needed for 4", "any for 4"}, GetJoins({{1, 4}, {{2, 3}, 4}}))
        end)

        it("should keep two choices apart", function()
            assert.are_same({"2 needed for 5", "any for 5", "any for 5"}, GetJoins({{{1, 2}, 5}, {{3, 4}, 5}}))
        end)

        it("should have one join for a choice that several quests share, even if they need different quests besides it", function()
            assert.are_same({"2 needed for 5", "2 needed for 6", "any for 5 and 6"}, GetJoins({{{1, 2}, 5}, {3, 5}, {{1, 2}, 6}, {4, 6}}))
        end)

        it("should not offer a choice that is always met", function()
            assert.are_same({}, GetJoins({{1, 3}, {{1, 2}, 3}}))
        end)

        it("should not count quests that only lead to another one", function()
            assert.are_same({"0 needed, 2 optional for 3"}, GetJoins({{{1, 2}, 3, "breadcrumb"}}))
            assert.are_same({"0 needed, 2 optional for 3"}, GetJoins({{1, 3, "next"}, {2, 3, "next"}}))
            assert.are_same({"1 needed, 1 optional for 3"}, GetJoins({{1, 3}, {2, 3, "next"}}))
        end)

        it("should need one of the quests before the versions of a quest, and what all versions need", function()
            for id = 4, 5 do names[id] = "Show Your Work" end
            names[1], names[2], exclusives[4], exclusives[5] = "The Pledge of Secrecy", "The Pledge of Secrecy", {5}, {4}

            assert.are_same({"any for 4"}, GetJoins({{1, 4}, {2, 5}}))
            assert.are_same({"2 needed for 4", "any for 4"}, GetJoins({{1, 4}, {2, 5}, {3, 4}, {3, 5}}))
        end)

        it("should tell for each line which choice it belongs to, whether it is needed, and what has to be done", function()
            local result = Place((JourneyChainLayout.GetUnits(CreateGraph({{1, 5, "parent"}, {{2, 3}, 5}, {4, 5, "next"}}), quests)))

            local links = {}
            for _, label in ipairs(result.labels) do
                for _, link in ipairs(label.needed == 2 and label.links or {}) do links[link.from] = link end
            end
            assert.are.equal("active", links[1].need)
            assert.is_nil(links[1].choice)
            assert.is_not_nil(links[2].choice)
            assert.are.equal(links[2].choice, links[3].choice)
            assert.is_true(links[4].isOptional)
        end)
    end)

    it("should dash the lines to quests that exclude each other, but not to one beside them", function()
        local units = JourneyChainLayout.GetUnits(CreateGraph({{1, 2}, {1, 3}, {1, 4}, {4, 5}}, {{2, 3}}), quests)
        local kinds = {}
        for _, segment in ipairs(Place(units).segments) do
            if segment.role == "branch" then kinds[segment.links[1].to] = segment.kind end
        end

        assert.are_same({[2] = "choice", [3] = "choice", [4] = "required", [5] = "required"}, kinds)
    end)

    describe("lines", function()
        ---@return number count Of the places where a line runs across another one without a gap
        local function CountCrossings(segments)
            local count = 0
            for _, flat in ipairs(segments) do
                for _, steep in ipairs(segments) do
                    local isAcross = flat.y1 == flat.y2 and steep.x1 == steep.x2
                        and steep.x1 > math.min(flat.x1, flat.x2) and steep.x1 < math.max(flat.x1, flat.x2)
                        and flat.y1 > steep.y1 and flat.y1 < steep.y2
                    if isAcross then count = count + 1 end
                end
            end
            return count
        end

        ---Where a line touches one into a join that it doesn't lead to, it looks as if its quest needs everything of that join.
        ---@return string[] touches Like "1>2 at join for 3"
        local function GetTouches(segments)
            local touches = {}
            for _, flat in ipairs(segments) do
                for _, steep in ipairs(segments) do
                    local isTouching = flat.role == "leg" and flat.y1 == flat.y2 and steep.x1 == steep.x2
                        and steep.x1 >= math.min(flat.x1, flat.x2) and steep.x1 <= math.max(flat.x1, flat.x2)
                        and flat.y1 >= steep.y1 and flat.y1 <= steep.y2
                    local target = flat.links[1].to
                    for _, link in ipairs(steep.links) do isTouching = isTouching and link.to ~= target end
                    if isTouching then
                        table.insert(touches, steep.links[1].from .. ">" .. steep.links[1].to .. " at join for " .. target)
                    end
                end
            end
            return touches
        end

        ---@return string[] overlaps Lines that run down on top of each other although they have no quest in common
        local function GetOverlaps(segments)
            local overlaps = {}
            for index, segment in ipairs(segments) do
                for otherIndex = index + 1, #segments do
                    local other = segments[otherIndex]
                    local isOverlapping = segment.x1 == segment.x2 and other.x1 == other.x2 and math.abs(segment.x1 - other.x1) < 8
                        and math.min(segment.y2, other.y2) > math.max(segment.y1, other.y1)
                    for _, link in ipairs(segment.links) do
                        for _, otherLink in ipairs(other.links) do
                            isOverlapping = isOverlapping and link.from ~= otherLink.from and link.to ~= otherLink.to
                        end
                    end
                    if isOverlapping then
                        local link, otherLink = segment.links[1], other.links[1]
                        table.insert(overlaps, link.from .. ">" .. link.to .. " on " .. otherLink.from .. ">" .. otherLink.to)
                    end
                end
            end
            return overlaps
        end

        ---@return string[] connections Every pair of quests that is connected by lines, like "1>2"
        local function GetConnections(segments)
            local connections, seen = {}, {}
            for _, segment in ipairs(segments) do
                for _, link in ipairs(segment.links) do
                    local name = link.from .. ">" .. link.to
                    if not seen[name] then table.insert(connections, name) end
                    seen[name] = true
                end
            end
            table.sort(connections)
            return connections
        end

        -- The Mithril Order: 1 leads to 2, 3 and 4, which are all needed for 5. Only 2 also leads to 6, and on to three more quests
        -- that are needed for the last one.
        local MITHRIL_ORDER = {
            {1, 2}, {1, 3}, {1, 4}, {2, 5}, {3, 5}, {4, 5}, {2, 6}, {6, 7}, {6, 8}, {6, 9}, {7, 10}, {8, 10}, {9, 10},
        }

        it("should not cross when a quest needed by another one also leads somewhere else", function()
            local result = Place((JourneyChainLayout.GetUnits(CreateGraph(MITHRIL_ORDER), quests)))

            assert.are.equal(0, CountCrossings(result.segments))
            assert.are_same(
                {"1>2", "1>3", "1>4", "2>5", "2>6", "3>5", "4>5", "6>7", "6>8", "6>9", "7>10", "8>10", "9>10"},
                GetConnections(result.segments)
            )
        end)

        it("should be straight from the start of the chain to the middle quest, and on to the one that needs all", function()
            local units, unitByQuest = JourneyChainLayout.GetUnits(CreateGraph(MITHRIL_ORDER), quests)
            Place(units)

            assert.are.equal(unitByQuest[3].x, unitByQuest[1].x)
            assert.are.equal(unitByQuest[3].x, unitByQuest[5].x)
        end)

        it("should keep a line to a join apart from one that goes straight on to a quest that doesn't need the join", function()
            local chains = {
                -- Study of the Elements: 1 leads to 3 by itself, and to 4 together with 2
                {{1, 3}, {1, 4}, {2, 4}},
                -- The Bounty of Nature: 5 needs 1, 2 and 3, and both 1 and 3 also lead to a quest by themselves
                {{1, 4}, {1, 5}, {2, 5}, {3, 5}, {3, 6}},
                -- With a third quest that the line has to fork for anyway
                {{1, 3}, {1, 4}, {2, 4}, {1, 5}},
                -- 2 is needed for two joins, on both sides or on the same one
                {{1, 4}, {2, 4}, {2, 5}, {2, 6}, {3, 6}},
                {{1, 4}, {1, 5}, {2, 5}, {1, 6}, {3, 6}},
                MITHRIL_ORDER,
            }
            for _, chain in ipairs(chains) do
                local result = Place((JourneyChainLayout.GetUnits(CreateGraph(chain), quests)))

                assert.are_same({}, GetTouches(result.segments))
                assert.are.equal(0, CountCrossings(result.segments))
                assert.are.equal(#chain, #GetConnections(result.segments))
            end
        end)

        it("should keep two long lines apart that pass the same quests", function()
            -- Valgarde in Northrend: 11244 leads to 11475 past ten other quests, and 11278 leaves that row for three quests of its own
            local edges = {{11474, 11475, "next"}, {11244, 11475}, {11228, 11251}, {11251, 11252}}
            for _, row in ipairs({
                {11228, 11243, 11244, 11255},
                {11244, 11273, 11274, 11276, 11277, 11299, 11300, 11278, 11448, 11474},
                {11278, 11460, 11465, 11468},
            }) do
                for index = 2, #row do table.insert(edges, {row[index - 1], row[index]}) end
            end

            local result = Place((JourneyChainLayout.GetUnits(CreateGraph(edges), quests)))

            assert.are_same({}, GetOverlaps(result.segments))
            assert.are.equal(0, CountCrossings(result.segments))
            assert.are.equal(#edges, #GetConnections(result.segments))
        end)

        it("should start below the card that they leave, clear of its plus or minus", function()
            local units, unitByQuest = JourneyChainLayout.GetUnits(CreateGraph({{1, 3}, {1, 4}, {2, 4}}), quests)
            local first, starts = unitByQuest[1], {}
            for _, segment in ipairs(Place(units).segments) do
                if segment.links[1].from == 1 and segment.y1 == first.y + first.height then
                    starts[segment.links[1].to] = math.abs(segment.x1 - first.x)
                end
            end

            assert.are.equal(0, starts[3])
            assert.is_true(starts[4] > 10 and starts[4] < first.width / 2)
        end)

        it("should meet in one join for quests that need the same, and lead from each to each", function()
            local result = Place((JourneyChainLayout.GetUnits(CreateGraph({{1, 3}, {2, 3}, {1, 4}, {2, 4}}), quests)))

            local joined = {}
            for _, label in ipairs(result.labels) do joined[#joined + 1] = JourneyChainLayout.GetKeys(label.units) end
            assert.are_same({{3, 4}}, joined)
            assert.are.equal(0, CountCrossings(result.segments))
            assert.are_same({"1>3", "1>4", "2>3", "2>4"}, GetConnections(result.segments))
        end)

        it("should say below a shared join that only one of the quests can be done", function()
            exclusives[3], exclusives[4] = {4}, {3}

            local labels = GetLabels({{1, 3}, {2, 3}, {1, 4}, {2, 4}})

            assert.are.equal(2, #labels)
            assert.is_true(labels[2].isSplit)
        end)

        it("should leave a gap where a line has to run across another one", function()
            -- Bartleby the Drunk: 1, 2 and 3 share a join for 4, 5 and 6. They are also needed for 7, which is further down, since 5
            -- leads to it. So their lines run across the one that leaves the join for 4 and 6.
            local edges = {{5, 7, "breadcrumb"}, {7, 8}, {4, 9}, {9, 10}, {10, 11}, {6, 12}, {12, 13}}
            for source = 1, 3 do
                for _, target in ipairs({4, 5, 6, 7}) do table.insert(edges, {source, target}) end
            end
            local result = Place((JourneyChainLayout.GetUnits(CreateGraph(edges), quests)))

            local gapCount = 0
            for _, segment in ipairs(result.segments) do
                for _, other in ipairs(result.segments) do
                    local isInLine = segment.x1 == segment.x2 and other.x1 == other.x2 and segment.x1 == other.x1
                    if isInLine and other.y1 - segment.y2 == 10 then gapCount = gapCount + 1 end
                end
            end
            assert.is_true(gapCount > 0)
            assert.are.equal(0, CountCrossings(result.segments))
        end)

        it("should leave a gap where two lines of the same quest run across each other", function()
            local edges = {{1, 2}, {3, 4, "parent"}, {2, 4}, {1, 4}, {2, 5}, {3, 5}}
            local result = Place((JourneyChainLayout.GetUnits(CreateGraph(edges), quests)))

            assert.are.equal(0, CountCrossings(result.segments))
        end)

        it("should keep a join for each quest if one of them only needs to be accepted", function()
            local result = Place((JourneyChainLayout.GetUnits(CreateGraph({{1, 3}, {2, 3}, {1, 4}, {2, 4, "startsWith"}}), quests)))

            assert.are.equal(2, #result.labels)
        end)

        it("should still say that only one quest can be done if a line also leads to a join", function()
            -- 1 leads to either 3 or 4, and is needed for 5 together with 2
            local graph = CreateGraph({{1, 3}, {1, 4}, {1, 5}, {2, 5}}, {{3, 4}})
            local isSaid = false
            for _, label in ipairs(Place((JourneyChainLayout.GetUnits(graph, quests))).labels) do isSaid = isSaid or label.isSplit end

            assert.is_true(isSaid)
        end)
    end)

    describe("Collapse", function()
        it("should still be needed if one quest of the branch is, and keep choices", function()
            -- 1 leads to 2 and 3, which both lead to 6. Only 3 is needed for it, and one of 4 and 5.
            local units, unitByQuest = JourneyChainLayout.GetUnits(CreateGraph({{1, 2}, {1, 3}, {2, 6, "next"}, {3, 6}, {{4, 5}, 6}}), quests)
            local shown = JourneyChainLayout.Collapse(units, JourneyChainLayout.GetBranches(units), {[1] = {1, 2, 3}})

            local kinds, last = {}, shown[#shown]
            for _, input in ipairs(last.inputs) do kinds[input.unit.key] = input.kind end
            assert.are.equal(unitByQuest[6].key, last.key)
            assert.are_same({[1] = "required", [4] = "choice", [5] = "choice"}, kinds)
            assert.are_same({{4, 5}}, {JourneyChainLayout.GetKeys(last.choices[1])})
        end)

        it("should show a branch as one card that keeps its place in the chain", function()
            local units = JourneyChainLayout.GetUnits(CreateGraph({{1, 2, "parent"}, {2, 3}, {3, 6}, {1, 4}, {4, 5}, {5, 6}}), quests)
            local branches = JourneyChainLayout.GetBranches(units)

            local shown = JourneyChainLayout.Collapse(units, branches, {[2] = JourneyChainLayout.GetKeys(branches[2])})

            local keys, byKey = JourneyChainLayout.GetKeys(shown), {}
            for _, unit in ipairs(shown) do byKey[unit.key] = unit end
            assert.are_same({1, 2, 4, 5, 6}, keys)
            assert.are_same({2, 3}, JourneyChainLayout.GetKeys(byKey[2].folded))
            assert.are.equal("active", byKey[2].inputs[1].need)
            assert.are_same({2, 5}, {byKey[6].inputs[1].unit.key, byKey[6].inputs[2].unit.key})
        end)
    end)

    describe("GetOthers", function()
        local function GetOthers(edges, selectedId)
            local units, unitByQuest = JourneyChainLayout.GetUnits(CreateGraph(edges), quests)
            return JourneyChainLayout.GetOthers(units, JourneyChainLayout.GetBranches(units), unitByQuest[selectedId])
        end

        it("should be the branches that neither lead to the quest nor follow it", function()
            assert.are_same({[4] = {4, 5}}, GetOthers({{1, 2}, {2, 3}, {1, 4}, {4, 5}}, 2))
        end)

        it("should include a row of five quests before the quest, but not a shorter one", function()
            assert.are_same({[1] = {1, 2, 3, 4, 5}}, GetOthers({{1, 2}, {2, 3}, {3, 4}, {4, 5}, {5, 6}, {6, 7}}, 6))
            assert.are_same({}, GetOthers({{1, 2}, {2, 3}, {3, 4}, {4, 5}, {5, 6}}, 5))
        end)
    end)
end)
