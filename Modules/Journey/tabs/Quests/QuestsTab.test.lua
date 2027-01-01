dofile("setupTests.lua")

local FakeUI = dofile("cli/testData/options/FakeUI.lua")

-- The Quests tab, opened through the real window, with its real tabs, pages and lists. What is listed and the overview are
-- stubbed, as they have tests of their own.
describe("The Quests tab", function()
    ---@type JourneyWindow
    local JourneyWindow
    ---@type QuestieJourney
    local QuestieJourney
    local ui
    local originals
    local playerZone, barWidth, factions, loads, searchedNow
    local keys, places

    local ELWYNN, WESTFALL, STORMWIND_CITY, DEADMINES, WARSONG, MOLTEN_CORE = 12, 40, 1519, 1581, 3277, 2717
    local STORMWIND = 72
    local WOLVES, KOBOLDS, BOARS, DEFIAS, VANCLEEF = 7, 8, 9, 10, 11
    local NAMES = {[WOLVES] = "Wolves", [KOBOLDS] = "Kobolds", [BOARS] = "Boars", [DEFIAS] = "Defias", [VANCLEEF] = "VanCleef"}
    local GLOBALS = {
        "Questie", "GetUnitName",
        "HISTORY", "OVERVIEW", "ZONE", "FACTION", "LFG_TYPE_DUNGEON", "BATTLEGROUND", "HelpTip",
    }

    ---@param questIds table<QuestId, string> The category of each quest
    ---@return JourneyTreeNode[] nodes
    ---@return number completed
    ---@return number total
    local function Collect(questIds)
        local nodes, byKey = {}, {}
        for index, category in ipairs({{"log", "Quest Log"}, {"available", "Available Quests"}, {"completed", "Completed Quests"}}) do
            nodes[index] = {value = category[1], text = category[2], children = {}}
            byKey[category[1]] = nodes[index]
        end
        local ids = {}
        for id in pairs(questIds) do table.insert(ids, id) end
        table.sort(ids)
        for _, id in ipairs(ids) do
            table.insert(byKey[questIds[id]].children, {value = id, text = NAMES[id]})
        end
        local completed = #byKey.completed.children
        return nodes, completed, completed + #byKey.available.children + #byKey.log.children
    end

    ---What the overview shows of a category, in its details: two zones it leads to.
    ---@param page JourneyPage.Instance
    ---@param selection JourneyPage.Selection
    ---@return JourneyDetails.Row[]?
    local function GetOverviewRows(page, selection)
        if selection.kind ~= "category" then
            return nil
        elseif selection.id == "search" then
            return {}
        end
        return {
            {type = "text", text = "Category " .. selection.id},
            {type = "step", text = "Westfall", onClick = function() page.onOpenSource("zone:" .. WESTFALL) end},
            {type = "step", text = "The Deadmines", onClick = function() page.onOpenSource("zone:" .. DEADMINES) end},
        }
    end

    local function StubWhatIsListed()
        -- Every quest sort the tab asks for has an ID of its own, as in the database
        local sortIds = 1000
        QuestieLoader:ImportModule("QuestieDB").sortKeys = setmetatable({}, {__index = function(sortKeys, name)
            sortIds = sortIds + 1
            rawset(sortKeys, name, -sortIds)
            return -sortIds
        end})
        QuestieLoader:ImportModule("QuestieDB").GetQuest = function(id) return {Id = id} end
        QuestieLoader:ImportModule("JourneyChainDiagram").Hide = function() end
        QuestieLoader:ImportModule("JourneyChainDiagram").RefreshQuestState = function() end
        QuestieLoader:ImportModule("JourneyQuestDetails").GetRows = function(quest) return {{type = "text", text = "Quest " .. quest.Id}} end
        QuestieLoader:ImportModule("JourneyEntityDetails").GetRows = function(kind, id) return {{type = "text", text = kind .. " " .. id}} end
        QuestieLoader:ImportModule("JourneyLinks").TryInsertIntoChat = function() end
        QuestieLoader:ImportModule("JourneyQuestCategories").Collect = Collect
        local JourneyFactions = QuestieLoader:ImportModule("JourneyFactions")
        JourneyFactions.Arrange = function() return {} end
        JourneyFactions.GetRows = function(factionId) return {{type = "text", text = "Reputation with " .. factionId}} end

        local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
        QuestieCompat.ExpandFactionHeader = function() end
        QuestieCompat.GetNumFactions = function() return #factions end
        QuestieCompat.GetFactionInfo = function(index)
            local faction = factions[index]
            return faction.name, "", 4, 0, 3000, 0, false, false, faction.isHeader, false, false, faction.isWatched, false, faction.id
        end

        local JourneyPlaces = QuestieLoader:ImportModule("JourneyPlaces")
        JourneyPlaces.ALL = "all"
        JourneyPlaces.Split = function(source)
            local kind, id = source:match("^(%a+):(%-?%d+)$")
            return kind or source, tonumber(id)
        end
        JourneyPlaces.GetName = function(source) return places[source].name end
        JourneyPlaces.GetGroupOf = function(zoneId) return places["zone:" .. zoneId].group end
        JourneyPlaces.IsContinent = function(groupId) return groupId == keys.EASTERN_KINGDOMS end
        JourneyPlaces.GetGroupName = function(groupId) return ({[keys.CLASS] = "Class", [keys.PROFESSIONS] = "Professions"})[groupId] end
        JourneyPlaces.GetPlayerZone = function() return playerZone end
        JourneyPlaces.GetQuestIds = function(source)
            loads[source] = (loads[source] or 0) + 1
            return places[source].quests or {}
        end
    end

    local function StubTheOverview()
        local JourneyOverviewPage = QuestieLoader:ImportModule("JourneyOverviewPage")
        JourneyOverviewPage.SEARCH, JourneyOverviewPage.GOOD, JourneyOverviewPage.FACTIONS = "search", "good", "factions"
        JourneyOverviewPage.FACTIONS_PICTURE, JourneyOverviewPage.ALL_PICTURE = "reputation.png", 133741
        JourneyOverviewPage.GetClassPicture = function(classFile) return {atlas = "classicon-" .. classFile:lower()} end
        JourneyOverviewPage.GetGroupPicture = function(groupId) return "picture of group " .. groupId end
        JourneyOverviewPage.Load = function(page)
            page.selection = page.selection or {kind = "category", id = "good"}
        end
        JourneyOverviewPage.GetRows = GetOverviewRows
        JourneyOverviewPage.IsSearchShown = function(page)
            return page.selection ~= nil and (page.selection.kind ~= "category" or page.selection.id == "search")
        end
        JourneyOverviewPage.SetSearchBox = function() end
        JourneyOverviewPage.SearchNow = function() searchedNow = searchedNow + 1 end
        JourneyOverviewPage.StartCounting = spy.new(function() end)
    end

    before_each(function()
        ui = FakeUI.Install()
        originals = {}
        for _, name in ipairs(GLOBALS) do
            originals[name] = {value = _G[name]}
        end
        _G.HISTORY, _G.OVERVIEW, _G.ZONE, _G.FACTION = "History", "Overview", "Zone", "Faction"
        _G.LFG_TYPE_DUNGEON, _G.BATTLEGROUND = "Dungeon", "Battleground"
        _G.HelpTip = {ButtonStyle = {}, Point = {}, Show = function() end, Hide = function() end}
        _G.GetUnitName = function() return "Thrall" end
        _G.Questie = {
            started = true,
            IsForever = true,
            db = {char = {journeyWindow = {quests = {}, history = {}}}, profile = {}, global = {journeyHintsSeen = {}}},
            Error = function(prefix, message) error(tostring(prefix) .. " " .. tostring(message)) end,
            Colorize = function(_, text) return text end,
        }
        playerZone, barWidth, factions, loads, searchedNow = ELWYNN, 1500, {}, {}, 0

        dofile("Modules/Libs/QuestieLoader.lua")
        dofile("Localization/l10n.lua")
        StubWhatIsListed()
        StubTheOverview()
        QuestieLoader:ImportModule("QuestieOptionsEngine").ShowFrame = function() end
        local _QuestieJourney = QuestieLoader:ImportModule("QuestieJourney").private
        _QuestieJourney.myJourney = {Build = function() end, Refresh = function() end}
        -- What quests need is tested with JourneyNeededFor
        QuestieLoader:ImportModule("JourneyNeededFor").Start = function() end
        for _, path in ipairs({
            "Libs/ThreadLib", "Options/QuestieOptionsUtils", "Options/QuestieOptionsControls", "Options/QuestieOptionsWindow",
            "Journey/QuestieJourney", "Journey/Data/JourneyThread", "Journey/JourneyHints", "Journey/Window/JourneyWindow", "Journey/Window/JourneyPanes", "Journey/Window/JourneyScrollBox",
            "Journey/Window/JourneyIcon", "Journey/Window/JourneyList", "Journey/Window/JourneyTree", "Journey/Details/JourneyDetails", "Journey/tabs/Quests/JourneyPage",
            "Journey/tabs/Quests/JourneyQuestsPage", "Journey/tabs/Quests/JourneyOverviewRows", "Journey/tabs/Quests/JourneyTabBar", "Journey/tabs/Quests/QuestsTab",
        }) do
            dofile("Modules/" .. path .. ".lua")
        end
        JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
        QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
        keys = QuestieJourney.questCategoryKeys
        QuestieJourney.factionMap = {[STORMWIND] = {}}

        local sorts = QuestieLoader:ImportModule("QuestieDB").sortKeys
        places = {
            ["zone:" .. ELWYNN] = {name = "Elwynn Forest", group = keys.EASTERN_KINGDOMS,
                quests = {[WOLVES] = "available", [KOBOLDS] = "available", [BOARS] = "completed"}},
            ["zone:" .. WESTFALL] = {name = "Westfall", group = keys.EASTERN_KINGDOMS, quests = {[DEFIAS] = "available"}},
            ["zone:" .. STORMWIND_CITY] = {name = "Stormwind City", group = keys.EASTERN_KINGDOMS},
            ["zone:" .. DEADMINES] = {name = "The Deadmines", group = keys.DUNGEONS, quests = {[VANCLEEF] = "available"}},
            ["zone:" .. MOLTEN_CORE] = {name = "Molten Core", group = keys.RAIDS},
            ["zone:" .. WARSONG] = {name = "Warsong Gulch", group = keys.BATTLEGROUNDS},
            ["zone:" .. sorts.MAGE] = {name = "Mage", group = keys.CLASS},
            ["zone:" .. sorts.ALCHEMY] = {name = "Alchemy", group = keys.PROFESSIONS},
            ["faction:" .. STORMWIND] = {name = "Stormwind", quests = {[WOLVES] = "available"}},
            all = {name = "All Quests", quests = {[WOLVES] = "available", [DEFIAS] = "available"}},
        }
    end)

    after_each(function()
        for name, original in pairs(originals) do
            _G[name] = original.value
        end
        ui.Restore()
    end)

    ---@return table window
    local function Window()
        return ui.FindByTemplate(UIParent, "PortraitFrameTemplate")[1]
    end

    ---@return table bar
    local function Bar()
        return ui.FindAll(Window(), function(frame) return frame.findTab ~= nil end)[1]
    end

    ---Opens the window, like the key binding does.
    ---@param request string? What JourneyWindow.Show is asked for
    local function Open(request)
        JourneyWindow.Show(request)
        -- The bar is as wide as the space next to the title, once the tab was shown. The fake UI doesn't lay out frames.
        local bar = Bar()
        if bar then
            bar:SetWidth(barWidth)
        end
        ui.RunUntilIdle()
    end

    ---Like the button on the world map does.
    ---@param source string
    local function OpenSource(source)
        QuestieJourney.OpenSource(source)
        ui.RunUntilIdle()
    end

    ---@return table[] buttons Of the tabs, from left to right
    local function TabButtons()
        local buttons = {}
        for _, frame in ipairs(ui.FindAll(Bar(), function(frame) return frame.Label ~= nil end)) do
            if frame:IsShown() then table.insert(buttons, frame) end
        end
        return buttons
    end

    ---@return string[]
    local function TabNames()
        local names = {}
        for _, button in ipairs(TabButtons()) do table.insert(names, button.Text.text) end
        return names
    end

    ---@param name string
    ---@return table button
    local function TabButton(name)
        for _, button in ipairs(TabButtons()) do
            if button.Text.text == name then return button end
        end
        error("There is no tab " .. name)
    end

    ---@return string? name Of the tab that looks selected
    local function SelectedTab()
        for _, button in ipairs(TabButtons()) do
            if button.Left.atlas == "Options_Tab_Active_Left" then return button.Text.text end
        end
    end

    ---@return string? shown "overview" while the plus is lit up
    local function ShownFind()
        return Bar().findTab.Plus.Icon.alpha == 1 and "overview" or nil
    end

    ---@return table box The search box in the header
    local function SearchBox()
        return ui.FindByTemplate(Window(), "SearchBoxTemplate")[1]
    end

    ---Into the search box, which is clicked into for it.
    ---@param text string
    local function Type(text)
        SearchBox():SetFocus()
        SearchBox():SetText(text)
        ui.RunUntilIdle()
    end

    ---@param name string
    local function ClickTab(name)
        TabButton(name):Click()
        ui.RunUntilIdle()
    end

    ---@return table[] rows On screen, of the lists that are shown. Those of the details have their row as data.
    local function VisibleRows(isDetails)
        local rows = {}
        for _, list in ipairs(ui.FindByTemplate(Window(), "WowScrollBoxList")) do
            if list:IsVisible() then
                for _, row in ipairs(list.rowFrames) do
                    if (type(row.elementData) == "table") == isDetails then table.insert(rows, row) end
                end
            end
        end
        return rows
    end

    ---@return string[]
    local function ListTexts()
        local texts = {}
        for _, row in ipairs(VisibleRows(false)) do table.insert(texts, row.Label.text) end
        return texts
    end

    ---@return string[]
    local function SelectedTexts()
        local texts = {}
        for _, row in ipairs(VisibleRows(false)) do
            if row.Background:IsShown() and row.Background.atlas == "Options_List_Active" then table.insert(texts, row.Label.text) end
        end
        return texts
    end

    ---@param text string
    local function ClickRow(text)
        for _, row in ipairs(VisibleRows(false)) do
            if row.Label.text == text then
                row:Click()
                return ui.RunUntilIdle()
            end
        end
        error("There is no row " .. text)
    end

    ---@return string[]
    local function Details()
        local texts = {}
        for _, row in ipairs(VisibleRows(true)) do table.insert(texts, row.elementData.text) end
        return texts
    end

    ---@param text string
    local function ClickDetails(text)
        for _, row in ipairs(VisibleRows(true)) do
            if row.elementData.text == text then
                row.elementData.onClick()
                return ui.RunUntilIdle()
            end
        end
        error("There are no details " .. text)
    end

    ---@param direction string "PrevPage" or "NextPage", the arrows of the spellbook
    ---@return table button
    local function HistoryButton(direction)
        local path = "Interface\\Buttons\\UI-SpellbookIcon-" .. direction .. "-Up"
        return ui.FindAll(Window(), function(frame) return frame.normalTexture == path end)[1]
    end

    local function Back()
        HistoryButton("PrevPage"):Click()
        ui.RunUntilIdle()
    end

    local function Forward()
        HistoryButton("NextPage"):Click()
        ui.RunUntilIdle()
    end

    ---@return boolean canGoBack
    ---@return boolean canGoForward
    local function History()
        return HistoryButton("PrevPage"):IsEnabled(), HistoryButton("NextPage"):IsEnabled()
    end

    ---@return table bar Of the progress
    local function ProgressBar()
        return ui.FindAll(Window(), function(frame) return frame.frameType == "StatusBar" end)[1]
    end

    describe("opening", function()
        it("should show the zone the player is in, in a tab that can't be closed", function()
            Open()

            assert.are_same({"Elwynn Forest"}, TabNames())
            local here = TabButton("Elwynn Forest")
            assert.are_same({"Current Zone", true, false}, {here.Label.text, here.Here:IsShown(), here.Close:IsShown()})
            assert.are_same({"Available Quests", "Wolves", "Kobolds", "Completed Quests"}, ListTexts())
            assert.are_same({"Wolves"}, SelectedTexts())
            assert.are_same({"Quest 7"}, Details())
        end)

        -- Once what quests need is worked out. Loading the list again would count again what the tab shows.
        it("should show the details again without loading the list again", function()
            Open()
            local loadsBefore = loads["zone:" .. ELWYNN]
            QuestieLoader:ImportModule("JourneyQuestDetails").GetRows = function(quest) return {{type = "text", text = "Needed now: " .. quest.Id}} end

            QuestieLoader:ImportModule("QuestieJourney").private.quests.ShowDetailsAgain()
            ui.RunUntilIdle()

            assert.are_same({"Needed now: 7"}, Details())
            assert.are.equal(loadsBefore, loads["zone:" .. ELWYNN])
        end)

        -- So that the overview shows them right away when it is shown the first time
        it("should have the overview count its zones in the background", function()
            Open()

            assert.spy(QuestieLoader:ImportModule("JourneyOverviewPage").StartCounting).was.called()
        end)

        it("should show how many quests of the shown tab were completed", function()
            Open()
            local bar = ProgressBar()
            assert.are_same({"1 of 3 completed", 1 / 3, true}, {bar.Text.text, bar.value, bar.Background:IsShown()})

            OpenSource("zone:" .. WARSONG)

            assert.are_same({"", 0, false}, {bar.Text.text, bar.value, bar.Background:IsShown()})
        end)
    end)

    describe("a place that is opened", function()
        before_each(function()
            Open()
        end)

        it("should get a tab of its own behind the others, which is shown", function()
            OpenSource("zone:" .. WESTFALL)

            assert.are_same({"Elwynn Forest", "Westfall"}, TabNames())
            assert.are.equal("Westfall", SelectedTab())
            assert.is_true(TabButton("Westfall").Close:IsShown())
            assert.are_same({"Available Quests", "Defias"}, ListTexts())
        end)

        it("should be shown in the tab it has already", function()
            OpenSource("zone:" .. WESTFALL)
            OpenSource("zone:" .. DEADMINES)

            OpenSource("zone:" .. WESTFALL)

            assert.are_same({"Elwynn Forest", "Westfall", "The Deadmines"}, TabNames())
            assert.are.equal("Westfall", SelectedTab())
        end)

        it("should be shown in the last tab when there is no room for another, instead of what that showed", function()
            local JourneyTabBar = QuestieLoader:ImportModule("JourneyTabBar")
            local sorts = QuestieLoader:ImportModule("QuestieDB").sortKeys
            local sources = {}
            for _, zoneId in ipairs({WESTFALL, STORMWIND_CITY, WARSONG, sorts.MAGE, sorts.ALCHEMY}) do
                table.insert(sources, "zone:" .. zoneId)
            end
            Bar():SetWidth(600)
            local openedCount = 0
            while JourneyTabBar.HasRoom(Bar()) do
                openedCount = openedCount + 1
                OpenSource(sources[openedCount])
            end
            local names = TabNames()
            assert.is_true(#names > 2, "the last one isn't the only one that can be closed")

            OpenSource("zone:" .. DEADMINES)

            names[#names] = "The Deadmines"
            assert.are_same(names, TabNames())
            assert.are_same({"Available Quests", "VanCleef"}, ListTexts())
        end)

        for _, case in ipairs({
            {place = "a zone", source = "zone:" .. WESTFALL, label = "Zone", picture = "picture of group 1"},
            {place = "a capital city", source = "zone:" .. STORMWIND_CITY, label = "Zone", picture = 135763}, -- Its teleport
            {place = "a dungeon", source = "zone:" .. DEADMINES, label = "Dungeon", picture = "picture of group 9"},
            {place = "a raid", source = "zone:" .. MOLTEN_CORE, label = "Raid", picture = "picture of group 16"},
            {place = "a battleground", source = "zone:" .. WARSONG, label = "Battleground", picture = "picture of group 10"},
            {place = "a class", sort = "MAGE", label = "Class", picture = "classicon-mage"},
            {place = "a profession", sort = "ALCHEMY", label = "Professions", picture = 136240}, -- Trade_Alchemy
            {place = "a faction", source = "faction:" .. STORMWIND, label = "Faction", picture = "reputation.png"},
        }) do
            it("should show what kind of place it is, with a picture of it: " .. case.place, function()
                local source = case.source or "zone:" .. QuestieLoader:ImportModule("QuestieDB").sortKeys[case.sort]

                OpenSource(source)

                local button = TabButton(places[source].name)
                assert.are_same({case.label, case.picture}, {button.Label.text, button.Picture.atlas or button.Picture.texture})
                assert.is_false(button.Here:IsShown())
            end)
        end
    end)

    describe("closing a tab", function()
        before_each(function()
            Open()
            OpenSource("zone:" .. WESTFALL)
            OpenSource("zone:" .. DEADMINES)
            OpenSource("zone:" .. WARSONG)
        end)

        it("should show the tab behind it, or the one before it when it was the last one", function()
            ClickTab("Westfall")

            TabButton("Westfall").Close:Click()
            assert.are_same({"Elwynn Forest", "The Deadmines", "Warsong Gulch"}, TabNames())
            assert.are.equal("The Deadmines", SelectedTab())
            assert.are_same({"Available Quests", "VanCleef"}, ListTexts())

            ClickTab("Warsong Gulch")
            TabButton("Warsong Gulch").Close:Click()
            assert.are.equal("The Deadmines", SelectedTab())
        end)

        it("should leave the tab that is shown alone when another one is closed", function()
            TabButton("Westfall").Close:Click()

            assert.are_same({"Elwynn Forest", "The Deadmines", "Warsong Gulch"}, TabNames())
            assert.are.equal("Warsong Gulch", SelectedTab())
        end)

        it("should leave nothing of it to the next tab", function()
            ClickTab("Westfall")
            JourneyWindow.OpenLink("npc", 299)
            TabButton("Westfall").Close:Click()

            OpenSource("zone:" .. WESTFALL)

            assert.are_same({"Defias"}, SelectedTexts())
            assert.are_same({"Quest 10"}, Details())
            assert.are_same({false, false}, {History()})
        end)

        -- Some places have thousands of quests
        it("should stop what its list was being filled with", function()
            QuestieJourney.OpenSource("zone:" .. STORMWIND_CITY)

            TabButton("Stormwind City").Close:Click()
            ui.RunUntilIdle()

            assert.is_nil(loads["zone:" .. STORMWIND_CITY])
        end)

        it("should create nothing for the next tab", function()
            TabButton("Westfall").Close:Click()
            local frameCount = #ui.frames

            TabButton("The Deadmines").Close:Click()
            OpenSource("zone:" .. WESTFALL)
            OpenSource("zone:" .. DEADMINES)

            assert.are.equal(frameCount, #ui.frames)
        end)
    end)

    describe("the zone the player is in", function()
        it("should be the one the player went to when the window is opened again", function()
            Open()
            playerZone = WESTFALL
            JourneyWindow.Hide()

            Open()

            assert.are_same({"Westfall"}, TabNames())
            assert.are.equal("Current Zone", TabButton("Westfall").Label.text)
            assert.are_same({"Available Quests", "Defias"}, ListTexts())
        end)

        -- The window is refreshed whenever a quest changes, while the player is using the list
        it("should stay the same while the window is open", function()
            Open()
            playerZone = WESTFALL

            JourneyWindow.Refresh()
            ui.RunUntilIdle()

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are_same({"Available Quests", "Wolves", "Kobolds", "Completed Quests"}, ListTexts())
        end)

        -- Like in an instance Questie has no ID of
        it("should be the zone before when the client doesn't tell the zone", function()
            Open()
            playerZone = nil
            JourneyWindow.Hide()

            Open()

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are_same({"Available Quests", "Wolves", "Kobolds", "Completed Quests"}, ListTexts())
        end)

        it("should be all quests when the client doesn't tell the zone the first time the window is opened", function()
            playerZone = nil

            Open()

            assert.are_same({"All Quests"}, TabNames())
            assert.are.equal("Current Zone", TabButton("All Quests").Label.text)
            assert.are_same({"Available Quests", "Wolves", "Defias"}, ListTexts())
        end)

        it("should leave the zone to the tab it has of its own, which a link to it shows", function()
            Open()
            OpenSource("zone:" .. WESTFALL)
            playerZone = WESTFALL
            JourneyWindow.Hide()
            Open()
            TabButtons()[1]:Click()
            ui.RunUntilIdle()

            OpenSource("zone:" .. WESTFALL)

            local selected = {}
            for index, button in ipairs(TabButtons()) do
                if button.Left.atlas == "Options_Tab_Active_Left" then table.insert(selected, index) end
            end
            assert.are_same({"Westfall", "Westfall"}, TabNames())
            assert.are_same({2}, selected)
        end)

        it("should be shown when the zone is asked for", function()
            Open()
            OpenSource("zone:" .. WESTFALL)

            Open("zone")

            assert.are.equal("Elwynn Forest", SelectedTab())
            assert.are_same({"Available Quests", "Wolves", "Kobolds", "Completed Quests"}, ListTexts())
        end)
    end)

    describe("back and forward", function()
        it("should go through what was shown in the tab", function()
            Open()
            ClickRow("Kobolds")
            assert.are_same({true, false}, {History()})

            Back()
            assert.are_same({"Quest 7"}, Details())
            assert.are_same({"Wolves"}, SelectedTexts())
            assert.are_same({false, true}, {History()})

            Forward()
            assert.are_same({"Quest 8"}, Details())
        end)

        it("should be about the tab that is shown", function()
            Open()
            ClickRow("Kobolds")

            OpenSource("zone:" .. WESTFALL)

            assert.are_same({false, false}, {History()})
        end)

        it("should go back from a link, which is opened in the tab that is shown", function()
            Open()
            OpenSource("zone:" .. WESTFALL)

            JourneyWindow.OpenLink("npc", 299)
            assert.are.equal("Westfall", SelectedTab())
            assert.are_same({"npc 299"}, Details())
            assert.are_same({}, SelectedTexts())

            Back()
            assert.are_same({"Quest 10"}, Details())
        end)

        it("should show a link of the history in the quests", function()
            Open("journey")

            JourneyWindow.OpenLink("quest", KOBOLDS)
            ui.RunUntilIdle()

            assert.are_same({"Quest 8"}, Details())
            assert.are_same({"Kobolds"}, SelectedTexts())
        end)
    end)

    describe("a tab the overview opened", function()
        before_each(function()
            Open()
            Bar().findTab.Plus:Click()
            ui.RunUntilIdle()
        end)

        it("should lead back to the overview, and be closed then, like it was never opened", function()
            ClickDetails("Westfall")
            assert.are_same({"Elwynn Forest", "Westfall"}, TabNames())
            assert.are_same({true, false}, {History()})

            Back()

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are.equal("overview", ShownFind())
            assert.are_same({"Category good", "Westfall", "The Deadmines"}, Details())
        end)

        it("should go back through what it showed before it leads back to the overview", function()
            ClickDetails("Westfall")
            JourneyWindow.OpenLink("npc", 299)

            Back()
            assert.are_same({"Quest 10"}, Details())
            assert.are_same({"Elwynn Forest", "Westfall"}, TabNames())

            Back()
            assert.are_same({"Elwynn Forest"}, TabNames())
        end)

        it("should only be shown when it was open already, so it doesn't lead back to the overview", function()
            ClickDetails("Westfall")
            Back()
            OpenSource("zone:" .. WESTFALL)
            Bar().findTab.Plus:Click()
            ui.RunUntilIdle()

            ClickDetails("Westfall")

            assert.are.equal("Westfall", SelectedTab())
            assert.are_same({false, false}, {History()})
        end)
    end)

    it("should lead back to the part of the overview that opened the tab", function()
        Open("faction") -- No faction is watched
        assert.are_same({"Category factions", "Westfall", "The Deadmines"}, Details())
        ClickDetails("Westfall")

        Back()

        assert.are_same({"Category factions", "Westfall", "The Deadmines"}, Details())
    end)

    describe("the find tab", function()
        before_each(function()
            Open()
        end)

        it("should open the overview with its plus", function()
            Bar().findTab.Plus:Click()
            ui.RunUntilIdle()

            assert.are.equal("overview", ShownFind())
            assert.is_nil(SelectedTab())
            assert.are_same({"Category good", "Westfall", "The Deadmines"}, Details())
        end)

        it("should start the overview anew with its plus, like a new tab of a browser", function()
            Type("wolf")
            JourneyWindow.OpenLink("npc", 299)
            assert.are_same({"npc 299"}, Details())

            Bar().findTab.Plus:Click()
            ui.RunUntilIdle()

            assert.are_same({"Category good", "Westfall", "The Deadmines"}, Details())
            assert.are_same({false, false}, {History()})
        end)

        it("should leave the overview for a tab that is clicked", function()
            Bar().findTab.Plus:Click()
            ui.RunUntilIdle()

            ClickTab("Elwynn Forest")

            assert.is_nil(ShownFind())
            assert.are.equal("Elwynn Forest", SelectedTab())
            assert.are_same({"Quest 7"}, Details())
        end)
    end)

    describe("the search box", function()
        before_each(function()
            Open()
        end)

        it("should be where the title of the window is, which is hidden", function()
            local titles = ui.FindAll(Window(), function(frame) return frame.frameType == "FontString" and frame.text == "Quests" end)

            assert.is_true(SearchBox():IsVisible())
            assert.is_false(titles[1]:IsVisible())
        end)

        it("should be shorter than the room for a tab, in front of the tabs", function()
            local box, bar = SearchBox(), Bar()
            local function X(frame, name)
                for _, point in ipairs(frame.points) do
                    if point[1] == name then return point[4] end
                end
            end
            local boxX, barX = X(box, "LEFT"), X(bar, "BOTTOMLEFT")

            assert.is_true(box:GetWidth() <= 120)
            assert.is_true(barX >= boxX + box:GetWidth())
        end)

        it("should get the cursor when the search is asked for, and leave what is shown", function()
            Open("search")

            assert.are.equal(SearchBox(), ui.focus)
            assert.are.equal("Elwynn Forest", SelectedTab())
        end)

        it("should end the search when it is emptied and left, showing the overview instead of the results", function()
            Type("wolf")
            SearchBox():SetText("")

            SearchBox():ClearFocus()
            ui.RunUntilIdle()

            assert.are.equal("overview", ShownFind())
            assert.are_same({"Elwynn Forest"}, TabNames())
        end)

        it("should keep what is typed when it is left", function()
            Type("wolf")

            SearchBox():ClearFocus()

            assert.are.equal("wolf", SearchBox():GetText())
        end)

        it("should show the search in the overview once something is typed, with what was typed", function()
            Type("wolf")

            assert.are.equal("wolf", SelectedTab())
            assert.is_nil(ShownFind())
            assert.are.equal("wolf", SearchBox():GetText())
        end)

        it("should show the search again when Enter is pressed after another tab was shown", function()
            Type("wolf")
            ClickTab("Elwynn Forest")

            SearchBox():PressEnter()
            ui.RunUntilIdle()

            assert.are.equal("wolf", SelectedTab())
        end)

        it("should leave what is shown when Enter is pressed while it is empty", function()
            SearchBox():PressEnter()
            ui.RunUntilIdle()

            assert.are.equal("Elwynn Forest", SelectedTab())
        end)
    end)

    describe("the tab of the search", function()
        before_each(function()
            Open()
            Type("wolf")
        end)

        it("should be behind the other tabs, named after what is typed", function()
            assert.are_same({"Elwynn Forest", "wolf"}, TabNames())
            assert.are.equal("Search", TabButton("wolf").Label.text)
            assert.are.equal("Interface\\Icons\\INV_Misc_Spyglass_03", TabButton("wolf").Picture.texture)

            Type("wolves")

            assert.are_same({"Elwynn Forest", "wolves"}, TabNames())
        end)

        it("should show the results again when it is clicked", function()
            ClickTab("Elwynn Forest")
            assert.are.equal("Elwynn Forest", SelectedTab())

            ClickTab("wolf")

            assert.are.equal("wolf", SelectedTab())
        end)

        it("should end the search when it is closed, and show the overview instead of the results", function()
            TabButton("wolf").Close:Click()
            ui.RunUntilIdle()

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are.equal("", SearchBox():GetText())
            assert.are.equal("overview", ShownFind())
        end)

        it("should leave another tab that is shown when it is closed", function()
            ClickTab("Elwynn Forest")

            TabButton("wolf").Close:Click()
            ui.RunUntilIdle()

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are.equal("Elwynn Forest", SelectedTab())
        end)

        it("should be closed by the X of the search box", function()
            SearchBox().clearButton:Click()
            ui.RunUntilIdle()

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are.equal("overview", ShownFind())
        end)

        it("should be named like what is searched for, without brackets or spaces around it", function()
            Type(" [wolf] ")

            assert.are_same({"Elwynn Forest", "wolf"}, TabNames())
        end)

        describe("that is kept", function()
            local function Leave()
                SearchBox():ClearFocus()
                ui.RunUntilIdle()
            end

            ---Into the search box again, after it was left.
            ---@param text string
            local function TypeAgain(text)
                SearchBox():SetFocus()
                Type(text)
            end

            before_each(function()
                Leave()
            end)

            it("should stay when something else is searched for, which gets a tab of its own", function()
                TypeAgain("boar")

                assert.are_same({"Elwynn Forest", "wolf", "boar"}, TabNames())
                assert.are.equal("boar", SelectedTab())
            end)

            it("should only be kept once", function()
                TypeAgain("wolf")
                Leave()

                assert.are_same({"Elwynn Forest", "wolf"}, TabNames())
            end)

            it("should show its search again when it is clicked", function()
                TypeAgain("boar")
                Leave()
                ClickTab("Elwynn Forest")

                ClickTab("wolf")

                assert.are.equal("wolf", SelectedTab())
                assert.are.equal("wolf", SearchBox():GetText())
            end)

            it("should leave the search that is shown when another one is closed", function()
                TypeAgain("boar")

                TabButton("wolf").Close:Click()
                ui.RunUntilIdle()

                assert.are_same({"Elwynn Forest", "boar"}, TabNames())
                assert.are.equal("boar", SearchBox():GetText())
                assert.are.equal("boar", SelectedTab())
            end)

            it("should stay when the X of the search box ends the search", function()
                SearchBox().clearButton:Click()
                ui.RunUntilIdle()

                assert.are_same({"Elwynn Forest", "wolf"}, TabNames())
                assert.are.equal("", SearchBox():GetText())
                assert.are.equal("overview", ShownFind())
            end)

            it("should be shown when the tab in front of it is closed while that is shown", function()
                OpenSource("zone:" .. WESTFALL)
                ClickTab("Elwynn Forest")
                ClickTab("Westfall")
                -- Westfall is in front of the search, which is behind all the tabs that were there when it was kept
                assert.are_same({"Elwynn Forest", "wolf", "Westfall"}, TabNames())
                ClickTab("wolf")
                ClickTab("Westfall")

                TabButton("Westfall").Close:Click()
                ui.RunUntilIdle()

                assert.are.equal("wolf", SelectedTab())
                assert.are.equal("wolf", SearchBox():GetText())
            end)

            it("should count towards the tabs there is room for", function()
                local JourneyTabBar = QuestieLoader:ImportModule("JourneyTabBar")
                Bar():SetWidth(600)
                local count = 0
                -- Bounded, so that room that never ends fails instead of running forever
                while JourneyTabBar.HasRoom(Bar()) and count < 20 do
                    count = count + 1
                    TypeAgain("search " .. count)
                    Leave()
                end
                local names = TabNames()
                assert.is_true(#names > 2, "the last one isn't the only one that can be closed")

                OpenSource("zone:" .. WESTFALL)

                names[#names] = "Westfall"
                assert.are_same(names, TabNames())
                -- What is typed was of the tab that made room, and would get a tab again otherwise
                assert.are.equal("", SearchBox():GetText())
            end)

            it("should show again what was opened from its results", function()
                JourneyWindow.OpenLink("npc", 299)
                ui.RunUntilIdle()
                ClickTab("Elwynn Forest")

                ClickTab("wolf")

                assert.are.equal("wolf", SelectedTab())
                assert.are_same({"npc 299"}, Details())
            end)

            it("should only show what was opened from its own results", function()
                JourneyWindow.OpenLink("npc", 299)
                ui.RunUntilIdle()
                ClickTab("Elwynn Forest")
                TypeAgain("boar")
                Leave()
                ClickTab("wolf")

                ClickTab("boar")

                assert.are.equal("boar", SelectedTab())
                assert.are_same({}, Details())
            end)

            it("should remember what was opened from its results before it was kept", function()
                TypeAgain("boar")
                JourneyWindow.OpenLink("npc", 448)
                ui.RunUntilIdle()
                Leave()
                ClickTab("Elwynn Forest")

                ClickTab("boar")

                assert.are_same({"npc 448"}, Details())
            end)

            it("should clear what is typed when its tab is closed while another tab is shown, so it doesn't get a tab again", function()
                ClickTab("Elwynn Forest")

                TabButton("wolf").Close:Click()
                ui.RunUntilIdle()

                assert.are_same({"Elwynn Forest"}, TabNames())
                assert.are.equal("", SearchBox():GetText())
                assert.are.equal("Elwynn Forest", SelectedTab())
            end)

            it("should leave what is typed when the tab of another search is closed while another tab is shown", function()
                TypeAgain("boar")
                Leave()
                ClickTab("Elwynn Forest")

                TabButton("wolf").Close:Click()
                ui.RunUntilIdle()

                assert.are_same({"Elwynn Forest", "boar"}, TabNames())
                assert.are.equal("boar", SearchBox():GetText())
                assert.are.equal("Elwynn Forest", SelectedTab())
            end)

            -- Typing waits for more letters, which a query that was entered with Enter doesn't
            it("should search right away when it is shown again, also for a short query", function()
                TypeAgain("wo")
                Leave()
                ClickTab("Elwynn Forest")
                searchedNow = 0

                ClickTab("wo")

                assert.are.equal(1, searchedNow)
            end)

            it("should not search right away while the user types", function()
                TypeAgain("wo")

                assert.are.equal(0, searchedNow)
            end)

            it("should not show what was opened from the results of the search before when another one is typed", function()
                JourneyWindow.OpenLink("npc", 299)
                ui.RunUntilIdle()

                TypeAgain("boar")
                Leave()
                ClickTab("Elwynn Forest")
                ClickTab("boar")

                assert.are_same({}, Details())
                ClickTab("wolf")
                assert.are_same({"npc 299"}, Details())
            end)

            it("should keep what was opened from the results when the same search is typed again, with other spaces or brackets", function()
                JourneyWindow.OpenLink("npc", 299)
                ui.RunUntilIdle()

                SearchBox():SetText(" [wolf] ")
                ui.RunUntilIdle()

                assert.are_same({"npc 299"}, Details())
            end)

            it("should select the tab before the one that is closed for room, when that was shown", function()
                local JourneyTabBar = QuestieLoader:ImportModule("JourneyTabBar")
                local sorts = QuestieLoader:ImportModule("QuestieDB").sortKeys
                Bar():SetWidth(600)
                for _, zoneId in ipairs({WESTFALL, STORMWIND_CITY, WARSONG, sorts.MAGE, sorts.ALCHEMY}) do
                    if not JourneyTabBar.HasRoom(Bar()) then break end
                    OpenSource("zone:" .. zoneId)
                end
                local names = TabNames()
                TypeAgain("boar")
                ClickTab(names[#names]) -- It is the one that makes room, as it is the last before the tab of the search

                Leave()

                names[#names] = "boar"
                assert.are_same(names, TabNames())
                assert.are.equal(names[#names - 1], SelectedTab())
            end)

            it("should take the place of the tab before it when there was no room for it", function()
                local JourneyTabBar = QuestieLoader:ImportModule("JourneyTabBar")
                local sorts = QuestieLoader:ImportModule("QuestieDB").sortKeys
                Bar():SetWidth(600)
                for _, zoneId in ipairs({WESTFALL, STORMWIND_CITY, WARSONG, sorts.MAGE, sorts.ALCHEMY}) do
                    if not JourneyTabBar.HasRoom(Bar()) then break end
                    OpenSource("zone:" .. zoneId)
                end
                local names = TabNames()

                TypeAgain("boar")
                Leave()

                names[#names] = "boar"
                assert.are_same(names, TabNames())
            end)
        end)
    end)

    describe("the faction that is asked for", function()
        it("should be the one the player watches", function()
            factions = {
                {name = "Alliance", isHeader = true, id = 469},
                {name = "Stormwind", isWatched = true, id = STORMWIND},
            }

            Open("faction")

            assert.are_same({"Elwynn Forest", "Stormwind"}, TabNames())
            assert.are.equal("Stormwind", SelectedTab())
            assert.are_same({"Overview"}, SelectedTexts())
            assert.are_same({"Reputation with 72"}, Details())
        end)

        it("should be chosen in the overview when the watched one has no quests", function()
            factions = {{name = "Booty Bay", isWatched = true, id = 21}}

            Open("faction")

            assert.are_same({"Elwynn Forest"}, TabNames())
            assert.are.equal("overview", ShownFind())
            assert.are_same({"Category factions", "Westfall", "The Deadmines"}, Details())
        end)
    end)

    describe("the hints", function()
        local acknowledged

        before_each(function()
            acknowledged = {}
            local JourneyHints = QuestieLoader:ImportModule("JourneyHints")
            local acknowledge = JourneyHints.Acknowledge
            JourneyHints.Acknowledge = function(key)
                table.insert(acknowledged, key)
                acknowledge(key)
            end
            Open()
            acknowledged = {}
        end)

        it("should be done for the search when the search box is clicked into", function()
            SearchBox():SetFocus()

            assert.are_same({"search"}, acknowledged)
        end)

        it("should be done for the plus when it is clicked", function()
            Bar().findTab.Plus:Click()
            ui.RunUntilIdle()

            assert.are_same({"plus"}, acknowledged)
        end)

        it("should click the Dungeons tile when Got it is clicked for the categories", function()
            local clicked, info = 0, nil
            QuestieLoader:ImportModule("JourneyOverviewRows").GetHintTile = function()
                return {IsVisible = function() return true end, data = {onClick = function() clicked = clicked + 1 end}}
            end
            _G.HelpTip.Show = function(_, _, shownInfo) info = shownInfo end
            local JourneyHints = QuestieLoader:ImportModule("JourneyHints")
            JourneyHints.Acknowledge("entry")
            JourneyHints.Acknowledge("zone")
            JourneyHints.Acknowledge("search")
            JourneyHints.Acknowledge("plus")

            info.onAcknowledgeCallback()

            assert.are.equal(1, clicked)
        end)

        it("should be done for the current zone when its tab is clicked", function()
            ClickTab(TabNames()[1])

            assert.are_same({"zone"}, acknowledged)
        end)
    end)
end)
