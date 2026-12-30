---The quests of the Journey, in tabs like those of a browser. The first one is always the zone the player is in. The plus leads
---to all the other zones and factions, which get a tab of their own. The search is in the header, in front of the tabs.
---@type QuestieJourney
local QuestieJourney = QuestieLoader:CreateModule("QuestieJourney")
local _QuestieJourney = QuestieJourney.private
_QuestieJourney.quests = {}
-------------------------
--Import modules.
-------------------------
---@type JourneyOverviewPage
local JourneyOverviewPage = QuestieLoader:ImportModule("JourneyOverviewPage")
---@type JourneyPage
local JourneyPage = QuestieLoader:ImportModule("JourneyPage")
---@type JourneyPanes
local JourneyPanes = QuestieLoader:ImportModule("JourneyPanes")
---@type JourneyPlaces
local JourneyPlaces = QuestieLoader:ImportModule("JourneyPlaces")
---@type JourneyQuestsPage
local JourneyQuestsPage = QuestieLoader:ImportModule("JourneyQuestsPage")
---@type JourneyTabBar
local JourneyTabBar = QuestieLoader:ImportModule("JourneyTabBar")
---@type JourneyHints
local JourneyHints = QuestieLoader:ImportModule("JourneyHints")
---@type JourneyOverviewRows
local JourneyOverviewRows = QuestieLoader:ImportModule("JourneyOverviewRows")
---@type JourneyWindow
local JourneyWindow = QuestieLoader:ImportModule("JourneyWindow")
---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieOptionsWindow
local QuestieOptionsWindow = QuestieLoader:ImportModule("QuestieOptionsWindow")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local TOOLBAR_HEIGHT = 40
local BAR_HEIGHT = 18
local HISTORY_BUTTON_SIZE = 24
local TITLE_GAP, TAB_BAR_RIGHT_INSET = 18, 16
-- Short, so that it leaves room for the tabs
local SEARCH_BOX_WIDTH, SEARCH_BOX_HEIGHT = 120, 22
local SEARCH_PICTURE = "Interface\\Icons\\INV_Misc_Spyglass_03"
-- Where the title of the window would be, which the search box is instead of. From the left of the inset of the header, and above
-- the canvas.
local SEARCH_BOX_X, SEARCH_BOX_Y = 4, 19

-- A capital city has the icon of the spell that teleports there. The other zones have the picture of their continent. From SpellMisc of
-- Mists. Every client with the city has its icon, checked in the files of each build.
local CITY_PICTURES = {
    [1519] = 135763, -- Stormwind City, Spell_Arcane_TeleportStormWind
    [1537] = 135757, -- Ironforge
    [1657] = 135755, -- Darnassus
    [3557] = 135756, -- The Exodar
    [1637] = 135759, -- Orgrimmar
    [1497] = 135766, -- Undercity
    [1638] = 135765, -- Thunder Bluff
    [3487] = 135761, -- Silvermoon City
    [3703] = 135760, -- Shattrath City
    [4395] = 237509, -- Dalaran
}

local sorts = QuestieDB.sortKeys
-- The icons of the professions, from SkillLine of Forever and Wrath (Era's and TBC's has a placeholder instead of most). Every client
-- with the profession has its icon, checked in the files of each build.
local PROFESSION_PICTURES = {
    [sorts.ALCHEMY] = 136240,
    [sorts.BLACKSMITHING] = 136241,
    [sorts.COOKING] = 133971,
    [sorts.ENGINEERING] = 136243,
    [sorts.FIRST_AID] = 135966,
    [sorts.FISHING] = 136245,
    [sorts.HERBALISM] = 136246,
    [sorts.INSCRIPTION] = 237171,
    [sorts.JEWELCRAFTING] = 134071,
    [sorts.LEATHERWORKING] = 136247,
    [sorts.TAILORING] = 136249,
}

-- The class of each sort of class quests. Its key in the sorts is its name in UnitClassBase.
local CLASS_OF_SORT = {}
for _, classFile in ipairs({"WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID"}) do
    CLASS_OF_SORT[sorts[classFile]] = classFile
end

---@class JourneyQuestsTab
---@field source string? What is listed. Nil for the overview and a search.
---@field query string? What a tab of a search searches for. Its results are shown in the overview, which holds the search.
---@field selection JourneyPage.Selection? What the overview showed for the tab of a search, like something that was found
---@field content JourneyPage.Content
---@field page JourneyPage.Instance? Nil until the tab is shown
---@field openedFrom JourneyPage.Selection? When the overview created the tab: what the overview showed. After the tab's own
---history, back leads there and closes the tab, like it was never opened.

---Where the player is. It only changes when the window is opened, so the list doesn't change while the player is using it.
---@type JourneyQuestsTab
local hereTab = {content = JourneyQuestsPage}
---In the order they are shown in. The overview isn't in it, nor the search that is typed until it is kept.
---@type JourneyQuestsTab[]
local tabs = {hereTab}
---@type JourneyQuestsTab
local overviewTab = {content = JourneyOverviewPage}
local selectedTab = hereTab

---Of closed tabs, for the next ones.
---@type JourneyPage.Instance[]
local freePages = {}

---@type JourneyPanes.Instance
local panes
---@type Frame
local tabBar
---@type Frame
local progressBar
---@type Button
local backButton
---@type Button
local forwardButton
---@type FontString
local title
---@type EditBox
local searchBox
---@type string The query the overview shows the results of, which owns what was opened from them
local shownQuery = ""

-------------------------
-- Tabs
-------------------------

local _Select, _Close

local function _ShowToolbar()
    local page = selectedTab.page
    local text, share = page and page.progressText or "", page and page.progressShare
    progressBar.Text:SetText(text)
    progressBar:SetValue(share or 0)
    progressBar.Background:SetShown(share ~= nil)
    for _, edge in ipairs(progressBar.Edges) do edge:SetShown(share ~= nil) end

    backButton:SetEnabled(page ~= nil and (JourneyPage.CanGoBack(page) or selectedTab.openedFrom ~= nil))
    forwardButton:SetEnabled(page ~= nil and JourneyPage.CanGoForward(page))
end

---@param source string
---@return JourneyOverviewRows.Picture
local function _GetPicture(source)
    local kind, id = JourneyPlaces.Split(source)
    if kind == "zone" then
        if CLASS_OF_SORT[id] then
            return JourneyOverviewPage.GetClassPicture(CLASS_OF_SORT[id])
        end
        return CITY_PICTURES[id] or PROFESSION_PICTURES[id] or JourneyOverviewPage.GetGroupPicture(JourneyPlaces.GetGroupOf(id))
    elseif kind == "faction" then
        return JourneyOverviewPage.FACTIONS_PICTURE
    end
    return JourneyOverviewPage.ALL_PICTURE
end

---What kind of place it is, for below its name. Blizzard's texts, which every supported client has (checked in GlobalStrings), but
---Blizzard has none for the current zone.
---@param tab JourneyQuestsTab
---@return string
local function _GetLabel(tab)
    if tab == hereTab then
        return l10n("Current Zone")
    end
    local kind, id = JourneyPlaces.Split(tab.source)
    if kind == "faction" then
        return FACTION
    elseif kind ~= "zone" then
        return ""
    end
    local groupId = JourneyPlaces.GetGroupOf(id)
    local keys = QuestieJourney.questCategoryKeys
    if groupId == keys.DUNGEONS then
        return LFG_TYPE_DUNGEON
    elseif groupId == keys.RAIDS then
        return l10n("Raid")
    elseif groupId == keys.BATTLEGROUNDS then
        return BATTLEGROUND
    elseif groupId and not JourneyPlaces.IsContinent(groupId) then
        return JourneyPlaces.GetGroupName(groupId) -- Like the class, professions and events
    end
    return ZONE
end

local _ShowSearchResults, _EndSearch, _SelectSearch, _CloseSearchTab

---@return string query What is typed into the search box, like the overview searches for it
local function _GetQuery()
    return searchBox and strtrim(searchBox:GetText(), " \n\r\t[]") or ""
end

---@param query string
---@return JourneyQuestsTab?
local function _FindSearchTab(query)
    for _, tab in ipairs(tabs) do
        if tab.query == query then
            return tab
        end
    end
end

---@param query string
---@param isSelected boolean
---@param onSelect fun()
---@param onClose fun()
---@return JourneyTabBar.Tab
local function _GetSearchEntry(query, isSelected, onSelect, onClose)
    return {
        name = query,
        picture = SEARCH_PICTURE,
        isHere = false,
        label = l10n("Search"),
        isSelected = isSelected,
        onSelect = onSelect,
        onClose = onClose,
    }
end

---@param tab JourneyQuestsTab Not of a search
---@return JourneyTabBar.Tab
local function _GetEntry(tab)
    return {
        name = JourneyPlaces.GetName(tab.source),
        picture = _GetPicture(tab.source),
        isHere = tab == hereTab,
        label = _GetLabel(tab),
        isSelected = tab == selectedTab,
        onSelect = function()
            if tab == hereTab then
                JourneyHints.Acknowledge("zone")
            end
            _Select(tab)
        end,
        onClose = tab ~= hereTab and function() _Close(tab) end or nil,
    }
end

local function _ShowTabs()
    local isSearchShown = selectedTab == overviewTab and JourneyOverviewPage.IsSearchShown(overviewTab.page)
    -- A tab of a search is selected while its results are shown, which are of what is typed
    local query = _GetQuery()
    local shownTabs = {}
    for index, tab in ipairs(tabs) do
        if tab.query then
            shownTabs[index] = _GetSearchEntry(tab.query, isSearchShown and tab.query == query,
                function() _SelectSearch(tab.query) end, function() _CloseSearchTab(tab) end)
        else
            shownTabs[index] = _GetEntry(tab)
        end
    end
    -- What is being typed has a tab behind the others, until it is kept
    if query ~= "" and (not _FindSearchTab(query)) then
        table.insert(shownTabs, _GetSearchEntry(query, isSearchShown, _ShowSearchResults, _EndSearch))
    end
    JourneyTabBar.SetTabs(tabBar, shownTabs, selectedTab == overviewTab and not isSearchShown)
end

-- The overview can switch between its search and its categories
local function _OnPageChanged()
    -- The tab of the search that is shown remembers what was opened from its results
    local page = overviewTab.page
    if selectedTab == overviewTab and page and JourneyOverviewPage.IsSearchShown(page) then
        local tab = _FindSearchTab(_GetQuery())
        if tab then
            tab.selection = page.selection
        end
    end
    _ShowTabs()
    _ShowToolbar()
    JourneyHints.Update()
end

local _OpenSource, _OpenFromOverview

---@param tab JourneyQuestsTab
local function _EnsurePage(tab)
    if not tab.page then
        if tab == overviewTab then
            -- The overview has its own list, so its page is never for anything else
            tab.page = JourneyPage.Create(panes, _OpenFromOverview, _OnPageChanged)
        else
            tab.page = table.remove(freePages) or JourneyPage.Create(panes, function(source) _OpenSource(source) end, _OnPageChanged)
        end
        JourneyPage.SetContent(tab.page, tab.content, tab.source)
    end
end

---@param tab JourneyQuestsTab
local function _ReleasePage(tab)
    if tab.page then
        JourneyPage.SetShown(tab.page, false)
        JourneyPage.Clear(tab.page)
        table.insert(freePages, tab.page)
        tab.page = nil
    end
end

---@param tab JourneyQuestsTab
_Select = function(tab)
    if selectedTab ~= tab and selectedTab.page then
        JourneyPage.SetShown(selectedTab.page, false)
    end
    selectedTab = tab
    _EnsurePage(tab)
    JourneyPage.SetShown(tab.page, true)
    _ShowTabs()
    _ShowToolbar()
    JourneyPage.Refresh(tab.page)
    JourneyHints.Update()
end

---@param tab JourneyQuestsTab
---@return number?
local function _GetIndex(tab)
    for index, otherTab in ipairs(tabs) do
        if otherTab == tab then
            return index
        end
    end
end

---@param tab JourneyQuestsTab A tab of a zone, a faction and so on, or of a search
local function _SelectAny(tab)
    if tab.query then
        _SelectSearch(tab.query)
    else
        _Select(tab)
    end
end

---@param tab JourneyQuestsTab Not the first one
_Close = function(tab)
    local index = _GetIndex(tab)
    table.remove(tabs, index)
    _ReleasePage(tab)
    if selectedTab == tab then
        _SelectAny(tabs[index] or tabs[index - 1])
    else
        _ShowTabs()
    end
end

---@param source string
---@return JourneyQuestsTab? tab A tab of its own comes before the tab of the zone the player is in, which can show the same zone
local function _FindTab(source)
    for _, tab in ipairs(tabs) do
        if tab ~= hereTab and tab.source == source then
            return tab
        end
    end
    return hereTab.source == source and hereTab or nil
end

---@param selection JourneyPage.Selection
local function _ShowOverview(selection)
    _EnsurePage(overviewTab)
    _Select(overviewTab)
    JourneyPage.Select(overviewTab.page, selection)
end

---The plus always starts at the overview, like a new tab of a browser.
local function _ResetOverview()
    _EnsurePage(overviewTab)
    JourneyPage.ForgetHistory(overviewTab.page)
    _ShowOverview({kind = "category", id = JourneyOverviewPage.GOOD})
end

---Closes a tab to make room for another. When it is of the search that is typed, the search box is emptied, so that it
---doesn't get a tab again.
---@param index number
local function _Evict(index)
    local tab = table.remove(tabs, index)
    _ReleasePage(tab)
    if tab.query and tab.query == _GetQuery() then
        searchBox:SetText("")
    end
end

---For another tab: when there is no more room, the last one is closed.
local function _MakeRoom()
    if not JourneyTabBar.HasRoom(tabBar) and #tabs > 1 then
        _Evict(#tabs)
    end
end

---Shows a zone, a faction and so on, in the tab it already has or in a new one.
---@param source string Of quests, or a category of the overview, like "overview:1"
_OpenSource = function(source)
    local kind, category = source:match("^(overview):(.+)$")
    if kind then
        _ShowOverview({kind = "category", id = tonumber(category) or category})
        return
    end

    local tab = _FindTab(source)
    if not tab then
        _MakeRoom()
        tab = {source = source, content = JourneyQuestsPage}
        table.insert(tabs, tab)
    end
    _Select(tab)
end

---A tab that is already open is only shown, so it doesn't lead back to the overview.
---@param source string
_OpenFromOverview = function(source)
    local shown = overviewTab.page.selection
    local isNew = _FindTab(source) == nil
    _OpenSource(source)
    if isNew then
        selectedTab.openedFrom = shown
        _ShowToolbar()
    end
end

---The player can have gone somewhere else since the window was open. A tab the zone already had stays, for when the player leaves it.
local function _MoveHere()
    local zoneId = JourneyPlaces.GetPlayerZone()
    -- The client doesn't tell the zone everywhere, like in an instance Questie has no ID of. The zone before stays then, or
    -- all quests are shown the first time.
    local source = zoneId and "zone:" .. zoneId or hereTab.source or JourneyPlaces.ALL
    if hereTab.source == source then
        return
    end
    hereTab.source = source
    if hereTab.page then
        JourneyPage.SetContent(hereTab.page, hereTab.content, source)
    end
end

-------------------------
-- Search
-------------------------

---Shows the results of what is typed, in the overview, which holds the search. The overview has no page until it is shown.
---Opening it makes one, which then searches for what was typed.
_ShowSearchResults = function()
    local page = overviewTab.page
    if selectedTab == overviewTab and page and JourneyOverviewPage.IsSearchShown(page) then
        return
    end
    local text = searchBox:GetText()
    _OpenSource("overview:" .. JourneyOverviewPage.SEARCH)
    searchBox:SetText(text)
end

---Empties the search box. The overview shows its categories again instead of the results. The tabs of searches stay.
_EndSearch = function()
    searchBox:SetText("")
    searchBox:ClearFocus()
    if selectedTab == overviewTab and JourneyOverviewPage.IsSearchShown(overviewTab.page) then
        _ResetOverview()
    else
        _ShowTabs()
    end
end

---@param tab JourneyQuestsTab Of a search
_CloseSearchTab = function(tab)
    local isTyped = tab.query == _GetQuery()
    table.remove(tabs, _GetIndex(tab))
    if isTyped and selectedTab == overviewTab and JourneyOverviewPage.IsSearchShown(overviewTab.page) then
        _EndSearch()
    elseif isTyped then
        -- Another tab stays shown, but what is typed would get the tab again
        searchBox:SetText("")
        searchBox:ClearFocus()
    else
        _ShowTabs()
    end
end

---Shows the results of a tab of a search again, with what was opened from them.
---@param query string
_SelectSearch = function(query)
    local tab = _FindSearchTab(query)
    local selection = tab and tab.selection or {kind = "category", id = JourneyOverviewPage.SEARCH}
    -- The text first, so that what the overview shows is remembered for this tab, and not for the one before
    searchBox:SetText(query)
    _ShowOverview(selection)
    -- The query was entered, so it is searched for right away, like for Enter. Typing waits for more letters.
    JourneyOverviewPage.SearchNow(overviewTab.page)
end

---What was typed gets a tab of its own once the search box is left, which counts like the others.
local function _KeepSearch()
    local query = _GetQuery()
    if query == "" or _FindSearchTab(query) then
        return
    end
    local page = overviewTab.page
    local isShown = selectedTab == overviewTab and page and JourneyOverviewPage.IsSearchShown(page)
    table.insert(tabs, {query = query, selection = isShown and page.selection or nil})
    _ShowTabs()
    -- Its tab was there already while it was typed, also when there was no room for it. Then the one before it makes room.
    if JourneyTabBar.IsOverfull(tabBar) and #tabs > 2 then
        local evicted = tabs[#tabs - 1]
        _Evict(#tabs - 1)
        if evicted == selectedTab then
            _SelectAny(tabs[#tabs - 1]) -- The one before the tab of the search, like when a tab is closed
        else
            _ShowTabs()
        end
    end
end

---Puts the cursor into the search box. What is below it only changes once something is typed.
---@param text string? Searched for instead of what was typed
function _QuestieJourney.quests.ShowSearch(text)
    if text then
        searchBox:SetText(text)
    end
    searchBox:SetFocus()
end

---@param canvas Frame
local function _CreateSearchBox(canvas)
    searchBox = CreateFrame("EditBox", nil, canvas, "SearchBoxTemplate")
    searchBox:SetSize(SEARCH_BOX_WIDTH, SEARCH_BOX_HEIGHT)
    searchBox:SetPoint("LEFT", canvas, "TOPLEFT", QuestieOptionsWindow.HEADER_INSET + SEARCH_BOX_X, SEARCH_BOX_Y)
    searchBox:SetAutoFocus(false)
    searchBox.Instructions:SetText(l10n("Search"))
    -- Otherwise the keys would still type into it, while the window or the quests aren't shown
    searchBox:HookScript("OnHide", function() searchBox:ClearFocus() end)
    searchBox:HookScript("OnEditFocusGained", function() JourneyHints.Acknowledge("search") end)
    searchBox:HookScript("OnTextChanged", function()
        local query = _GetQuery()
        if query ~= "" then
            -- What was opened from the results of another search isn't of this one. Spaces and brackets don't make another.
            if query ~= shownQuery then
                shownQuery = query
                local page = overviewTab.page
                if selectedTab == overviewTab and page and JourneyOverviewPage.IsSearchShown(page) then
                    local tab = _FindSearchTab(query)
                    JourneyPage.Select(page, tab and tab.selection or {kind = "category", id = JourneyOverviewPage.SEARCH})
                end
            end
            _ShowSearchResults()
        end
        _ShowTabs()
    end)
    -- Also after something else was shown since
    searchBox:HookScript("OnEnterPressed", function()
        if _GetQuery() ~= "" then
            _ShowSearchResults()
        end
    end)
    -- Left empty, the search ends. Otherwise what was typed is kept in a tab.
    searchBox:HookScript("OnEditFocusLost", function()
        if _GetQuery() == "" then
            _EndSearch()
        else
            _KeepSearch()
        end
    end)
    -- The X ends the search, but leaves its tab. Also while the cursor isn't in the box, when emptying it doesn't leave it.
    searchBox.clearButton:HookScript("OnClick", _EndSearch)
    JourneyOverviewPage.SetSearchBox(searchBox)
end

---The title belongs to the window, because it is there whichever of its tabs is shown.
---@param newTitle FontString
function _QuestieJourney.quests.UseHeader(newTitle)
    title = newTitle
end

-------------------------
-- Canvas
-------------------------

local function _GoBack()
    local tab = selectedTab
    if JourneyPage.CanGoBack(tab.page) then
        JourneyPage.GoBack(tab.page)
    else
        _ShowOverview(tab.openedFrom)
        _Close(tab)
    end
end

---Back and forward through what the shown tab showed, like in a browser
---@param canvas Frame
local function _CreateHistoryButtons(canvas)
    ---@param textureName string Of the arrows of the spellbook
    ---@param onClick fun()
    ---@return Button
    local function Create(textureName, onClick)
        local button = CreateFrame("Button", nil, canvas)
        button:SetSize(HISTORY_BUTTON_SIZE, HISTORY_BUTTON_SIZE)
        local path = "Interface\\Buttons\\UI-SpellbookIcon-" .. textureName
        button:SetNormalTexture(path .. "-Up")
        button:SetPushedTexture(path .. "-Down")
        button:SetDisabledTexture(path .. "-Disabled")
        button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        button:SetScript("OnClick", onClick)
        return button
    end

    backButton = Create("PrevPage", _GoBack)
    backButton:SetPoint("LEFT", canvas, "TOPLEFT", -2, -TOOLBAR_HEIGHT / 2)
    forwardButton = Create("NextPage", function() JourneyPage.GoForward(selectedTab.page) end)
    forwardButton:SetPoint("LEFT", backButton, "RIGHT", -2, 0)
end

---@param canvas Frame
local function _CreateProgressBar(canvas)
    progressBar = CreateFrame("StatusBar", nil, canvas)
    -- It ends a bit before the border of the box below
    progressBar:SetPoint("LEFT", forwardButton, "RIGHT", 4, 0)
    progressBar:SetPoint("RIGHT", canvas, "TOPRIGHT", -10, -TOOLBAR_HEIGHT / 2)
    progressBar:SetHeight(BAR_HEIGHT)
    progressBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    progressBar:SetStatusBarColor(0.20, 0.45, 0.13)
    progressBar:SetMinMaxValues(0, 1)

    progressBar.Background = progressBar:CreateTexture(nil, "BACKGROUND")
    progressBar.Background:SetAllPoints(progressBar)
    progressBar.Background:SetColorTexture(0, 0, 0, 0.45)

    progressBar.Edges = {}
    for _, edge in ipairs({{"TOPLEFT", "TOPRIGHT"}, {"BOTTOMLEFT", "BOTTOMRIGHT"}, {"TOPLEFT", "BOTTOMLEFT"}, {"TOPRIGHT", "BOTTOMRIGHT"}}) do
        local texture = progressBar:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(0.45, 0.36, 0.22, 0.9)
        texture:SetPoint(edge[1], progressBar, edge[1])
        texture:SetPoint(edge[2], progressBar, edge[2])
        texture:SetSize(1, 1)
        table.insert(progressBar.Edges, texture)
    end

    progressBar.Text = progressBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    progressBar.Text:SetPoint("CENTER")
end

---@param canvas Frame
function _QuestieJourney.quests.Build(canvas)
    tabBar = JourneyTabBar.Create(canvas, function()
        JourneyHints.Acknowledge("plus")
        _ResetOverview()
    end)
    JourneyHints.Register("plus", function() return tabBar.findTab.Plus end)
    JourneyHints.Register("zone", function() return tabBar.buttons[1] end)
    -- A hint in the tile would be clipped by the list the tile is in, so the canvas has it
    JourneyHints.Register("categories", function() return JourneyOverviewRows.GetHintTile("dungeons"), canvas end)
    JourneyHints.Register("dungeon", function() return JourneyOverviewRows.GetHintTile("dungeon"), canvas end)
    -- The categories are in the overview, which is opened by the plus as well
    JourneyHints.SetGotItAction("plus", _ResetOverview)
    -- So the dungeons the hint talks about are shown
    JourneyHints.SetGotItAction("categories", function()
        local tile = JourneyOverviewRows.GetHintTile("dungeons")
        if tile then
            tile.data.onClick()
        end
    end)
    JourneyHints.Register("search", function() return searchBox end)
    _CreateSearchBox(canvas)
    tabBar:SetPoint("BOTTOMLEFT", canvas, "TOPLEFT", QuestieOptionsWindow.HEADER_INSET + SEARCH_BOX_X + SEARCH_BOX_WIDTH + TITLE_GAP, 1)
    tabBar:SetPoint("BOTTOMRIGHT", canvas, "TOPRIGHT", -TAB_BAR_RIGHT_INSET, 1)
    _CreateHistoryButtons(canvas)
    _CreateProgressBar(canvas)
    panes = JourneyPanes.Create(canvas, "", TOOLBAR_HEIGHT, Questie.db.char.journeyWindow.quests)
end

function _QuestieJourney.quests.OnSelected()
    title:Hide() -- The search is where it is
    -- In the background, so that the overview shows them right away when it is shown the first time
    JourneyOverviewPage.StartCounting()
    _MoveHere()
end

function _QuestieJourney.quests.Refresh()
    _Select(selectedTab)
end

function _QuestieJourney.quests.ShowDetailsAgain()
    JourneyPage.ShowDetails(selectedTab.page, true)
end

-------------------------
-- Interface
-------------------------

---Shows something in the tab that is shown. What was there before can be gone back to.
---@param kind JourneyKind
---@param id number
function _QuestieJourney.quests.Open(kind, id)
    JourneyPage.Open(selectedTab.page, kind, id)
end

---@param source string
function _QuestieJourney.quests.OpenSource(source)
    _OpenSource(source)
end

function _QuestieJourney.quests.ShowWatchedFaction()
    QuestieCompat.ExpandFactionHeader(0)
    for i = 1, QuestieCompat.GetNumFactions() do
        local _, _, _, _, _, _, _, _, isHeader, _, _, isWatched, _, id = QuestieCompat.GetFactionInfo(i)
        if isWatched and not isHeader and QuestieJourney.factionMap[id] then
            _OpenSource("faction:" .. id)
            return
        end
    end
    _OpenSource("overview:" .. JourneyOverviewPage.FACTIONS)
end

function _QuestieJourney.quests.ShowCurrentZone()
    _Select(hereTab)
end
