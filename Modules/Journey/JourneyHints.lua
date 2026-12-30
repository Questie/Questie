---The hints that lead to the rebuilt Journey. One is shown at a time, in the order of STEPS, and the next one follows when it is
---done. A hint is only shown while the frame it points at is visible, and comes back when that frame is shown again.
---@class JourneyHints
local JourneyHints = QuestieLoader:CreateModule("JourneyHints")

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@class JourneyHints.Look
---@field text string
---@field point string Where the hint is placed at the frame it points at, a key of HelpTip.Point
---@field useParentStrata boolean? For the frames of the Journey, which are above the strata hints are shown in

---@class JourneyHints.Step : JourneyHints.Look
---@field key string
---@field order string[]? The variants of a step that can point at different frames, the first one that is visible wins
---@field variants table<string, JourneyHints.Look>? What a variant looks like, instead of the step

---@type JourneyHints.Step[]
local STEPS = {
    {
        key = "entry",
        order = {"minimap", "worldmap"},
        variants = {
            -- At the left of the button, as the tracker can be below it
            minimap = {text = "The Journey has been rebuilt! Click the Questie icon to take a look.", point = "LeftEdgeCenter"},
            worldmap = {text = "The Journey has been rebuilt! Click this button to take a look.", point = "BottomEdgeCenter", useParentStrata = true},
        },
    },
    {key = "zone", text = "Here you find the quests of your current zone.", point = "BottomEdgeCenter", useParentStrata = true},
    {key = "search", text = "Search quests, NPCs, objects and items by name or ID.", point = "BottomEdgeCenter", useParentStrata = true},
    {key = "plus", text = "Click + to start a new tab and browse all quest categories.", point = "BottomEdgeCenter", useParentStrata = true},
    {key = "categories", text = "Pick a category, like Dungeons, to list the places in it.", point = "RightEdgeCenter", useParentStrata = true},
    {key = "dungeon", text = "Choose a dungeon to see its quests. The numbers show quests that suit your level and those in your log.", point = "BottomEdgeCenter", useParentStrata = true},
    {key = "history", text = "Your History moved here.", point = "RightEdgeCenter", useParentStrata = true},
    -- The tab is at the left of the window, so the hint opens into it
    {key = "settings", text = "Open Questie's options from here.", point = "RightEdgeCenter", useParentStrata = true},
}

local currentIndex = 1

---The hints that were seen before are never shown again, whatever the player did then.
local function _SkipSeen()
    local seen = Questie.db.global.journeyHintsSeen
    while STEPS[currentIndex] and seen[STEPS[currentIndex].key] do
        currentIndex = currentIndex + 1
    end
end

local DEFAULT_ORDER = {"default"}

---@type table<string, table<string, fun(): Frame?>> By key of the step, then by variant
local anchorGetters = {}

---@type table<string, fun()> What "Got it" does besides ending the step, by key of the step
local gotItActions = {}

---@type {anchor: Frame, parent: Frame, text: string}?
local shown

local function _HideShown()
    if shown then
        HelpTip:Hide(shown.parent, shown.text)
        shown = nil
    end
end

---@param key string
---@param getAnchor fun(): Frame?, Frame? The frame the hint of the step points at, nil or hidden while it can't be shown. And the
--- frame the hint is a child of, which is the anchor without one. It must not be clipped, like what is in a scroll box is.
---@param variant string? Of a step that can point at different frames
function JourneyHints.Register(key, getAnchor, variant)
    anchorGetters[key] = anchorGetters[key] or {}
    anchorGetters[key][variant or "default"] = getAnchor
end

---For a step whose next one can only be shown after something is opened, which isn't when "Got it" is clicked instead.
---@param key string
---@param action fun()
function JourneyHints.SetGotItAction(key, action)
    gotItActions[key] = action
end

---@param step JourneyHints.Step
---@return Frame? anchor
---@return JourneyHints.Look? look
---@return Frame? parent
local function _FindAnchor(step)
    for _, variant in ipairs(step.order or DEFAULT_ORDER) do
        local getAnchor = anchorGetters[step.key] and anchorGetters[step.key][variant]
        local anchor, parent = nil, nil
        if getAnchor then
            anchor, parent = getAnchor()
        end
        if anchor and anchor:IsVisible() then
            return anchor, step.variants and step.variants[variant] or step, parent or anchor
        end
    end
end

---Shows the hint of the step that is up, if what it points at is visible.
function JourneyHints.Update()
    _SkipSeen()
    local step = STEPS[currentIndex]
    if (not step) then
        return
    end
    local anchor, look, parent = _FindAnchor(step)
    if (not anchor) then
        return
    end
    if shown and shown.anchor ~= anchor then
        _HideShown()
    end

    local text = l10n(look.text)
    HelpTip:Show(parent, {
        text = text,
        buttonStyle = HelpTip.ButtonStyle.GotIt,
        targetPoint = HelpTip.Point[look.point],
        autoEdgeFlipping = true,
        autoHorizontalSlide = true,
        useParentStrata = look.useParentStrata,
        -- It isn't a child of what it points at, so it doesn't hide with it
        autoHideWhenTargetHides = parent ~= anchor,
        onAcknowledgeCallback = function()
            JourneyHints.Acknowledge(step.key)
            if gotItActions[step.key] then
                gotItActions[step.key]()
            end
        end,
    }, anchor)
    shown = {anchor = anchor, parent = parent, text = text}
end

---Ends a step, and shows the next one. Steps that aren't up are left alone, so what the player did before a hint was up doesn't
---skip it.
---@param key string
function JourneyHints.Acknowledge(key)
    _SkipSeen()
    local step = STEPS[currentIndex]
    if (not step) or step.key ~= key then
        return
    end
    Questie.db.global.journeyHintsSeen[key] = true
    _HideShown()
    currentIndex = currentIndex + 1
    JourneyHints.Update()
end

return JourneyHints
