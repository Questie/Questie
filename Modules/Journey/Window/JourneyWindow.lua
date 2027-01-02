---The window of the Journey: its side tabs, and which of them is shown.
---
---The window doesn't exist until it is first opened, and a tab's canvas until that tab is first shown. After that the
---canvas is kept, and brought up to date each time it is shown.
---@class JourneyWindow
local JourneyWindow = QuestieLoader:CreateModule("JourneyWindow")

---@type QuestieJourney
local QuestieJourney = QuestieLoader:ImportModule("QuestieJourney")
local _QuestieJourney = QuestieJourney.private
---@type QuestieOptionsEngine
local QuestieOptionsEngine = QuestieLoader:ImportModule("QuestieOptionsEngine")
---@type QuestieOptionsUtils
local QuestieOptionsUtils = QuestieLoader:ImportModule("QuestieOptionsUtils")
---@type QuestieOptionsWindow
local QuestieOptionsWindow = QuestieLoader:ImportModule("QuestieOptionsWindow")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")
---@type JourneyHints
local JourneyHints = QuestieLoader:ImportModule("JourneyHints")

local WINDOW_WIDTH, WINDOW_HEIGHT = 1000, 665
local ABOVE_CENTER = 15
local MIN_WINDOW_WIDTH, MIN_WINDOW_HEIGHT = 550, 400
-- Left free on both sides of the window, so its tabs are still on a narrow screen
local SIDE_TAB_SPACE = 60
local OPEN_SOUND = 882
-- Height of the header with the title of the tab
local CANVAS_TOP = 44

-- Every client has these icons under the same ID

-- The book of the quest log, Interface\QuestFrame\UI-QuestLog-BookIcon. It only fills part of its round picture.
JourneyWindow.ICON = 136797
JourneyWindow.ICON_CROP = 0.1875

local QUESTS_ICON = [[Interface\AddOns\Questie\Icons\available.blp]]
local SETTINGS_ICON = 134063 -- Interface\Icons\INV_Misc_Gear_01

---@class JourneyTab
---@field Build fun(canvas: Frame) Creates everything on the canvas, once
---@field Refresh fun() Brings the canvas up to date. Also happens while it is used, so it shows the same as before.
---@field OnSelected fun()? The user switched to the tab, or opened the window on it. It is refreshed next.
---@field ShowDetailsAgain fun()? Shows its details again, for what they leave out until it is there, like what quests need
---@field OpenQuest fun(questId: QuestId)? Shows a quest in the tab. Without it, links to quests lead to the search.

---@class JourneySearchTab: JourneyTab
---@field Open fun(kind: JourneyKind, id: number)
---@field ClearFocus fun()

---What the user resized, saved for the character
---@class JourneyWindow.Sizes
---@field width number? Nil until the window is resized
---@field height number?
---@field quests JourneyPanes.Sizes Each tab has its own divider
---@field history JourneyPanes.Sizes

---@class JourneyTabInfo
---@field key string
---@field module string Where its JourneyTab is in the private table of QuestieJourney
---@field title string
---@field titleIsTranslated boolean? When the title is Blizzard's text, which the client translated already
---@field icon number|string
---@field iconCrop number?
---@field iconSize number? In pixels, for icons that are smaller than the tab. Questie's are 32 pixels.
---@field iconOffsetX number? Pixels from the center of the tab on Forever, where the center of the icon art isn't the center of the tab


---In display order
---@type JourneyTabInfo[]
local TABS = {
    {key = "quests", module = "quests", title = "Quests", icon = QUESTS_ICON, iconSize = 32, iconOffsetX = -5},
    {key = "history", module = "myJourney", title = HISTORY, titleIsTranslated = true, icon = JourneyWindow.ICON, iconCrop = JourneyWindow.ICON_CROP},
}

-- What the menus and bindings ask for
local REQUESTS = {
    zone = {tab = "quests", show = function() _QuestieJourney.quests.ShowCurrentZone() end},
    faction = {tab = "quests", show = function() _QuestieJourney.quests.ShowWatchedFaction() end},
    search = {tab = "quests", show = function() _QuestieJourney.quests.ShowSearch() end},
    journey = {tab = "history"},
}

-- Set by Initialize
local onHidden, onRefreshed = function() end, function() end

---Nil until the window is first opened.
---@type Frame?
local window

---@type FontString
local canvasTitle

---@type table<string, Frame> By tab key, of the tabs that were shown before
local canvases = {}

---@type table<string, Frame> By tab key
local sideTabs = {}

---The tab that is shown, or was shown last while the window is closed.
local selectedKey = TABS[1].key

---@return JourneyTab
local function _GetSelectedTab()
    for _, tabInfo in ipairs(TABS) do
        if tabInfo.key == selectedKey then
            return _QuestieJourney[tabInfo.module]
        end
    end
    error("Unknown tab: " .. tostring(selectedKey))
end

---@param tabInfo JourneyTabInfo
local function _CreateCanvas(tabInfo)
    local canvas = CreateFrame("Frame", nil, window.canvasContainer)
    canvas:SetPoint("TOPLEFT", window.canvasContainer, "TOPLEFT", 0, -CANVAS_TOP)
    canvas:SetPoint("BOTTOMRIGHT", window.canvasContainer, "BOTTOMRIGHT", 0, 0)
    canvases[tabInfo.key] = canvas
    _QuestieJourney[tabInfo.module].Build(canvas)
end

---@param tabKey string
local function _SelectTab(tabKey)
    selectedKey = tabKey

    for _, tabInfo in ipairs(TABS) do
        local isSelected = tabInfo.key == tabKey
        QuestieOptionsWindow.SetSideTabSelected(sideTabs[tabInfo.key], isSelected)
        if isSelected then
            canvasTitle:SetText(tabInfo.titleIsTranslated and tabInfo.title or l10n(tabInfo.title))
            canvasTitle:Show() -- The quests hide it
            if not canvases[tabInfo.key] then
                _CreateCanvas(tabInfo)
            end
        end
        if canvases[tabInfo.key] then
            canvases[tabInfo.key]:SetShown(isSelected)
        end
    end

    local tab = _GetSelectedTab()
    if tab.OnSelected then
        tab.OnSelected()
    end
    tab.Refresh()

    if tabKey == "history" then
        JourneyHints.Acknowledge("history")
    end
    JourneyHints.Update()
end

---Not for opening the window, which refreshes its tab even when it is the same one.
---@param tabKey string
local function _OnSideTabClicked(tabKey)
    if tabKey ~= selectedKey then
        _SelectTab(tabKey)
    end
end

---Typing stops when the window is clicked, like when the world is clicked.
local function _ClearFocusInWindow()
    local focus = GetCurrentKeyBoardFocus()
    local frame = focus
    while frame do
        if frame == window then
            focus:ClearFocus()
            return
        end
        frame = frame:GetParent()
    end
end

---Shrinks a size of the window to what fits on the screen. A saved size can be too big after the UI scale was changed.
---@param width number
---@param height number
---@return number width
---@return number height
local function _FitToScreen(width, height)
    return math.min(width, GetScreenWidth() - 2 * SIDE_TAB_SPACE), math.min(height, GetScreenHeight())
end

local function _CreateWindow()
    ---@type JourneyWindow.Sizes
    local sizes = Questie.db.char.journeyWindow
    local width, height = _FitToScreen(sizes.width or WINDOW_WIDTH, sizes.height or WINDOW_HEIGHT)
    window = QuestieOptionsWindow.Create({
        name = "QuestieJourneyFrame",
        title = l10n("%s's Journey", GetUnitName("player", true)),
        strata = "FULLSCREEN_DIALOG", -- Above the maximized world map
        width = width,
        height = height,
        minWidth = MIN_WINDOW_WIDTH,
        minHeight = MIN_WINDOW_HEIGHT,
        onResized = function(resizedWidth, resizedHeight)
            sizes.width, sizes.height = resizedWidth, resizedHeight
        end,
    })
    window:SetPoint("CENTER", 0, ABOVE_CENTER)
    window:HookScript("OnHide", onHidden)
    -- Double-clicking the grip resets the window to its default size, and forgets the saved one. The grip's mouse-up
    -- comes before the click, so it has already let go of the window and saved the size it was dragged to.
    window.resizeGrip:SetScript("OnDoubleClick", function()
        sizes.width, sizes.height = nil, nil
        window:SetSize(_FitToScreen(WINDOW_WIDTH, WINDOW_HEIGHT))
    end)
    canvasTitle = QuestieOptionsWindow.CreatePageTitle(window.canvasContainer, window.canvasContainer, QuestieOptionsWindow.HEADER_INSET)
    -- In the middle of the header, like the tabs of the quests next to it
    canvasTitle:ClearAllPoints()
    canvasTitle:SetPoint("LEFT", window.canvasContainer, "TOPLEFT", QuestieOptionsWindow.HEADER_INSET, -CANVAS_TOP / 2 - 3)

    local headerLine = window.canvasContainer:CreateTexture(nil, "BORDER")
    headerLine:SetPoint("TOPLEFT", window.canvasContainer, "TOPLEFT", 0, -CANVAS_TOP + 2)
    headerLine:SetPoint("BOTTOMRIGHT", window.canvasContainer, "TOPRIGHT", 0, -CANVAS_TOP + 0.5)
    headerLine:SetAtlas("Options_HorizontalDivider", true)
    QuestieOptionsUtils.DisableSnapping(headerLine)

    for _, frame in ipairs({window, window.dragBar, window.resizeGrip}) do
        frame:HookScript("OnMouseDown", _ClearFocusInWindow)
    end
    _QuestieJourney.quests.UseHeader(canvasTitle)

    local previousSideTab
    for _, tab in ipairs(TABS) do
        sideTabs[tab.key] = QuestieOptionsWindow.CreateSideTab(window, tab.key, tab, previousSideTab, _OnSideTabClicked)
        previousSideTab = sideTabs[tab.key]
    end
    JourneyHints.Register("history", function() return sideTabs.history end)

    local settingsTab = QuestieOptionsWindow.CreateLinkTab(window, "settings", {title = "Questie Options", icon = SETTINGS_ICON}, function()
        JourneyHints.Acknowledge("settings")
        JourneyWindow.Hide()
        QuestieOptionsEngine:ShowFrame()
    end)
    JourneyHints.Register("settings", function() return settingsTab end)
end

---@param onHiddenCallback fun()
---@param onRefreshedCallback fun() Something changed that the window shows. Also called while it is closed.
function JourneyWindow.Initialize(onHiddenCallback, onRefreshedCallback)
    onHidden, onRefreshed = onHiddenCallback, onRefreshedCallback
end

---Opens the window if it isn't open yet, and shows a tab.
---@param tabKey string? The tab that was shown last when nil
function JourneyWindow.Show(tabKey)
    -- However it was opened, the player found the Journey
    JourneyHints.Acknowledge("entry")
    if not window then
        _CreateWindow()
    end
    if not window:IsShown() then
        PlaySound(OPEN_SOUND)
        window:Show()
    end
    local request = REQUESTS[tabKey]
    _SelectTab(request and request.tab or tabKey or selectedKey)
    if request and request.show then
        request.show()
    end
end

---Shows the list of quests, in which search results are shown as well.
function JourneyWindow.ShowQuests()
    if selectedKey ~= "quests" then
        _SelectTab("quests")
    end
end

---Opens the window again as it was hidden.
function JourneyWindow.ShowAgain()
    if window and not window:IsShown() then
        window:Show()
        JourneyWindow.Refresh()
        JourneyHints.Update()
    end
end

function JourneyWindow.Hide()
    if window then
        window:Hide()
    end
end

---Brings the tab that is shown up to date, if one is.
function JourneyWindow.Refresh()
    onRefreshed()
    if JourneyWindow.IsShown() then
        _GetSelectedTab().Refresh()
    end
end

---Shows the details of the tab that is shown again, if it has any. Another tab shows them as they are when it is selected.
function JourneyWindow.ShowDetailsAgain()
    local tab = JourneyWindow.IsShown() and _GetSelectedTab()
    if tab and tab.ShowDetailsAgain then
        tab.ShowDetailsAgain()
    end
end

---Shows what a link in the details leads to. Quests stay in the tab the link is in, so its list isn't lost.
---@param kind JourneyKind
---@param id number
function JourneyWindow.OpenLink(kind, id)
    JourneyWindow.ShowQuests()
    _QuestieJourney.quests.Open(kind, id)
end

---@return boolean
function JourneyWindow.IsShown()
    return window ~= nil and window:IsShown()
end

return JourneyWindow
