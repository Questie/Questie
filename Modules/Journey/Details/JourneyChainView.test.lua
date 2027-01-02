dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")

describe("JourneyChainView", function()
    ---@type JourneyChainView
    local JourneyChainView
    local statuses

    before_each(function()
        dofile("Modules/Libs/QuestieLoader.lua")
        statuses = {}
        local JourneyChainLine = QuestieLoader:ImportModule("JourneyChainLine")
        JourneyChainLine.GREEN, JourneyChainLine.GOLD, JourneyChainLine.GRAY = "green", "gold", "gray"
        QuestieLoader:ImportModule("JourneyChainStatus").Get = function(id) return statuses[id] or "locked" end

        dofile("Modules/Journey/Details/JourneyChainView.lua")
        JourneyChainView = QuestieLoader:ImportModule("JourneyChainView")
    end)

    describe("GetLabelText", function()
        it("should say how many quests are needed", function()
            assert.are.equal("Requires both", JourneyChainView.GetLabelText({isJoin = true, needed = 2, optional = 0}))
            assert.are.equal("Requires all 3", JourneyChainView.GetLabelText({isJoin = true, needed = 3, optional = 1}))
            assert.are.equal("Any", JourneyChainView.GetLabelText({isJoin = true, isChoice = true, needed = 1, optional = 0}))
        end)

        it("should say how many quests aren't needed if at most one is", function()
            assert.are.equal("2 optional", JourneyChainView.GetLabelText({isJoin = true, needed = 0, optional = 2}))
            assert.are.equal("1 optional", JourneyChainView.GetLabelText({isJoin = true, needed = 1, optional = 1}))
            assert.are.equal("Optional", JourneyChainView.GetLabelText({isOptional = true}))
        end)

        it("should say what has to be done with the quest above", function()
            assert.are.equal("While in quest log", JourneyChainView.GetLabelText({need = "active"}))
            assert.are.equal("Only one", JourneyChainView.GetLabelText({isSplit = true}))
            assert.are.equal("Only one, once accepted", JourneyChainView.GetLabelText({isSplit = true, need = "accepted"}))
        end)
    end)

    describe("GetProgressColor", function()
        it("should be green once all quests are done that are needed", function()
            local links = {{from = 1, to = 9}, {from = 2, to = 9}}
            statuses[1] = "completed"
            assert.are.equal("gray", JourneyChainView.GetProgressColor(links))

            statuses[2] = "completed"
            assert.are.equal("green", JourneyChainView.GetProgressColor(links))
        end)

        it("should need one quest of each choice", function()
            local links = {{from = 1, to = 9}, {from = 2, to = 9, choice = "2,3"}, {from = 3, to = 9, choice = "2,3"}, {from = 4, to = 9, choice = "4,5"}}
            statuses[1], statuses[3] = "completed", "completed"
            assert.are.equal("gray", JourneyChainView.GetProgressColor(links))

            statuses[4] = "completed"
            assert.are.equal("green", JourneyChainView.GetProgressColor(links))
        end)

        it("should be gold while a parent quest is in the quest log, but not for a quest that has to be finished", function()
            statuses[1] = "active"

            assert.are.equal("gold", JourneyChainView.GetProgressColor({{from = 1, to = 9, need = "active"}}))
            assert.are.equal("gray", JourneyChainView.GetProgressColor({{from = 1, to = 9}}))
        end)

        it("should not wait for quests that aren't needed", function()
            statuses[1] = "completed"
            local optional = {from = 2, to = 9, isOptional = true}

            assert.are.equal("green", JourneyChainView.GetProgressColor({{from = 1, to = 9}, optional}))
            assert.are.equal("gray", JourneyChainView.GetProgressColor({optional}))
            assert.are.equal("green", JourneyChainView.GetProgressColor({optional, {from = 1, to = 9, isOptional = true}}))
        end)
    end)

    -- With the real layout, lines, cards, camera and footer
    describe("the window", function()
        local ui, opened, hiddenJourney, shownOnMap, savedGlobals

        before_each(function()
            ui = FakeUI.Install()
            savedGlobals = {UnitFactionGroup = _G.UnitFactionGroup, IsShiftKeyDown = _G.IsShiftKeyDown}
            UIParent:SetSize(1600, 1000)
            dofile("Modules/Libs/QuestieLoader.lua")
            opened, hiddenJourney, shownOnMap = {}, {}, {}
            local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
            QuestieDB.QueryQuestSingle = function(id, field) return field == "name" and "Quest " .. id or nil end
            QuestieDB.IsDungeonQuest = function() return false end
            QuestieDB.IsRaidQuest = function() return false end
            QuestieLoader:ImportModule("LibQuestieDB").Enum = {raceMaskById = {}}
            QuestieLoader:ImportModule("QuestieEvent").IsEventQuest = function() return false end
            QuestieLoader:ImportModule("JourneyQuestCategories").GetStartIcon = function() return "start" end
            QuestieLoader:ImportModule("JourneyIcon").SetToggle = function() end
            QuestieLoader:ImportModule("JourneyIcon").SetPicture = function() end
            QuestieLoader:ImportModule("JourneyChainTooltip").Fill = function(id) GameTooltip:SetText("About " .. id) end
            QuestieLoader:ImportModule("JourneyChainPlaces").GetTarget = function(id)
                return {name = "Giver of " .. id, showOnMap = function() table.insert(shownOnMap, id) end}
            end
            local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
            JourneyChainStatus.Get = function(id) return statuses[id] or "locked" end
            JourneyChainStatus.CanDoNow = function(id) return statuses[id] == "available" end
            JourneyChainStatus.GetName = function(status) return status end
            JourneyChainStatus.GetRank = function() return 1 end
            JourneyChainStatus.Reset = spy.new(function() end)
            dofile("Localization/l10n.lua")
            dofile("Modules/Options/QuestieOptionsUtils.lua")
            dofile("Modules/Options/QuestieOptionsWindow.lua")
            for _, name in ipairs({"Line", "Layout", "Card", "Camera", "Footer", "View"}) do
                dofile("Modules/Journey/Details/JourneyChain" .. name .. ".lua")
            end
            JourneyChainView = QuestieLoader:ImportModule("JourneyChainView")
        end)

        after_each(function()
            for name, value in pairs(savedGlobals) do _G[name] = value end
            ui.Restore()
        end)

        ---@param links {[1]: QuestId, [2]: QuestId}[] The second quest needs the first one
        local function CreateGraph(links)
            local graph = {nodes = {}, edges = {}, byId = {}}
            local function GetNode(id)
                if not graph.byId[id] then
                    graph.byId[id] = {id = id, incoming = {}, outgoing = {}}
                    table.insert(graph.nodes, graph.byId[id])
                end
                return graph.byId[id]
            end
            for _, link in ipairs(links) do
                local edge = {from = GetNode(link[1]), to = GetNode(link[2]), kind = "required"}
                table.insert(edge.from.outgoing, edge)
                table.insert(edge.to.incoming, edge)
                table.insert(graph.edges, edge)
            end
            return graph
        end

        local function FindWindow()
            return ui.FindAll(UIParent, function(frame) return frame.name == "QuestieJourneyChainViewFrame" end)[1]
        end

        local function GetStep(id)
            return {
                text = "Quest " .. id,
                onClick = function() table.insert(opened, id) end,
                hideJourney = function() table.insert(hiddenJourney, id) end,
            }
        end

        ---@param height number? Of the part of the window that shows the chain
        local function Open(graph, questId, height)
            JourneyChainView.Show(graph, questId, GetStep)
            FindWindow().view:SetSize(1000, height or 600)
            JourneyChainView.Show(graph, questId, GetStep)
            return FindWindow()
        end

        ---Lets everything that moves or changes its brightness arrive.
        local function Wait()
            local canvas = FindWindow().canvas
            for _ = 1, 100 do
                local update = canvas:GetScript("OnUpdate")
                if not update then return end
                update(canvas, 0.1)
            end
            error("It never stopped moving")
        end

        ---@return table<string, table> cards By their title
        local function GetCards()
            local cards = {}
            for _, card in ipairs(ui.FindAll(FindWindow().canvas, function(frame) return frame.toggle and frame:IsShown() end)) do
                cards[card.title:GetText()] = card
            end
            return cards
        end

        local function GetTitles()
            local titles = {}
            for title in pairs(GetCards()) do table.insert(titles, title) end
            table.sort(titles)
            return titles
        end

        local CHAIN = {{1, 2}, {2, 3}, {2, 4}}

        it("should open in front of the Journey, and say which quest is selected", function()
            local journey = QuestieLoader:ImportModule("QuestieOptionsWindow").Create({
                name = "QuestieJourneyFrame", title = "Journey", strata = "FULLSCREEN_DIALOG", width = 1000, height = 665,
            })
            local window = Open(CreateGraph(CHAIN), 2)

            assert.is_true(window:IsShown())
            assert.are.equal(journey:GetFrameStrata(), window:GetFrameStrata())
            assert.is_true(window:GetFrameLevel() > journey.canvasContainer:GetFrameLevel())
            assert.are.equal("Chain  /  Quest 2", window.title)
            assert.are_same({"Quest 1", "Quest 2", "Quest 3", "Quest 4"}, GetTitles())
        end)

        it("should say so if a quest needs one that can't be shown", function()
            local graph = CreateGraph(CHAIN)
            graph.missingRequirements = true

            assert.are.equal("Incomplete chain  /  Quest 2", Open(graph, 2).title)
        end)

        it("should select a quest with a click, without moving anything or opening it in the Journey", function()
            -- Higher than the window, so there is somewhere to move to
            local window = Open(CreateGraph(CHAIN), 2, 150)
            local function GetPlaces()
                local _, chainX, chainY = window.canvas:GetPoint(1)
                local _, cardX, cardY = GetCards()["Quest 3"]:GetPoint(1)
                return {chainX, chainY, cardX, cardY}
            end
            local before = GetPlaces()

            GetCards()["Quest 3"]:Click()
            Wait()

            assert.are.equal("Chain  /  Quest 3", window.title)
            assert.are_same(before, GetPlaces())
            assert.is_true(window:IsShown())
            assert.are_same({}, opened)
        end)

        it("should open a quest in the Journey with a right-click, and not stay in front of it", function()
            local window = Open(CreateGraph(CHAIN), 2)

            GetCards()["Quest 4"]:Click("RightButton")

            assert.are_same({4}, opened)
            assert.is_false(window:IsShown())
        end)

        it("should show the giver on the map with Shift and a right-click, with nothing in front of the map", function()
            _G.IsShiftKeyDown = function() return true end
            local window = Open(CreateGraph(CHAIN), 2)

            GetCards()["Quest 4"]:Click("RightButton")

            assert.are_same({4}, shownOnMap)
            assert.are_same({4}, hiddenJourney)
            assert.are_same({}, opened)
            assert.is_false(window:IsShown())
        end)

        it("should move the chain with the mouse, also from a card, which isn't a click then", function()
            local window = Open(CreateGraph(CHAIN), 2)
            local card = GetCards()["Quest 3"]
            local before = select(2, window.canvas:GetPoint(1))
            _G.IsMouseButtonDown = function() return true end

            card:GetScript("OnMouseDown")(card, "LeftButton")
            ui.cursorX = 50
            window.view:GetScript("OnUpdate")(window.view)
            card:Click()

            assert.are.equal(before + 50, (select(2, window.canvas:GetPoint(1))))
            assert.are.equal("Chain  /  Quest 2", window.title)

            _G.IsMouseButtonDown = function() return false end
            window.view:GetScript("OnUpdate")(window.view)
            assert.is_nil(window.view:GetScript("OnUpdate"))
        end)

        it("should keep what is in the middle there when the window is resized, also after the player moved it", function()
            local window = Open(CreateGraph(CHAIN), 2)
            _G.IsMouseButtonDown = function() return true end
            window.view:GetScript("OnMouseDown")(window.view, "LeftButton")
            ui.cursorX = 60
            window.view:GetScript("OnUpdate")(window.view)
            local _, x, y = window.canvas:GetPoint(1)

            window.view:SetSize(1200, 500)

            local _, newX, newY = window.canvas:GetPoint(1)
            assert.are.equal(x + 100, newX)
            assert.are.equal(y + 50, newY)
        end)

        it("should collapse a branch into its first quest, and bring it back", function()
            Open(CreateGraph({{1, 2}, {1, 3}, {3, 4}, {4, 5}}), 2)

            GetCards()["Quest 3"].toggle:Click()
            Wait()
            assert.are_same({"Quest 1", "Quest 2", "Quest 3"}, GetTitles())
            assert.are.equal("0 of 3", GetCards()["Quest 3"].count:GetText())

            GetCards()["Quest 3"]:Click()
            Wait()
            assert.are_same({"Quest 1", "Quest 2", "Quest 3", "Quest 4", "Quest 5"}, GetTitles())
        end)

        it("should show what can be done now for a collapsed branch", function()
            statuses[3], statuses[5] = "completed", "available"
            Open(CreateGraph({{1, 2}, {1, 3}, {3, 4}, {3, 5}}), 2)

            GetCards()["Quest 3"].toggle:Click()
            Wait()

            assert.are_same({"Quest 1", "Quest 2", "Quest 5"}, GetTitles())
            assert.are.equal("1 of 3", GetCards()["Quest 5"].count:GetText())
        end)

        it("should open with the other branches collapsed only if the chain is too large for the window", function()
            local links = {{1, 2}, {1, 10}}
            for id = 11, 20 do table.insert(links, {id - 1, id}) end

            Open(CreateGraph(links), 2, 2000)
            assert.are.equal(13, #GetTitles())

            Open(CreateGraph(links), 2, 400)
            assert.are_same({"Quest 1", "Quest 10", "Quest 2"}, GetTitles())
        end)

        it("should draw again only once when several things change, and know which quest was turned in", function()
            Open(CreateGraph(CHAIN), 2)
            local Reset = QuestieLoader:ImportModule("JourneyChainStatus").Reset
            Reset:clear()

            statuses[1] = "completed"
            JourneyChainView.Refresh(1)
            JourneyChainView.Refresh()
            assert.are.equal("locked", GetCards()["Quest 1"].state:GetText())
            ui.RunFrame()

            assert.are.equal("completed", GetCards()["Quest 1"].state:GetText())
            assert.spy(Reset).was.called(1)
            assert.spy(Reset).was.called_with(1)
        end)

        it("should do nothing when something changes while it is closed, or closes before it is drawn again", function()
            JourneyChainView.Refresh(1)
            assert.is_nil(FindWindow())

            Open(CreateGraph(CHAIN), 2)
            local Reset = QuestieLoader:ImportModule("JourneyChainStatus").Reset
            Reset:clear()
            JourneyChainView.Refresh(1)
            JourneyChainView.Hide()
            ui.RunFrame()

            assert.spy(Reset).was.not_called()
        end)

        it("should show another chain without the quests of the one before", function()
            Open(CreateGraph(CHAIN), 2)

            JourneyChainView.Show(CreateGraph({{7, 8}}), 7, GetStep)

            assert.are_same({"Quest 7", "Quest 8"}, GetTitles())
        end)
    end)
end)
