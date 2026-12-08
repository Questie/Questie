---The hints that lead to the rebuilt Journey. One is shown at a time, in the order of STEPS, and the next one follows when it is
---done. A hint is only shown while the frame it points at is visible, and comes back when that frame is shown again.
---@class JourneyHints
local JourneyHints = QuestieLoader:CreateModule("JourneyHints")

---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

---@class JourneyHints.Step
---@field key string
---@field text string
---@field point string Where the hint is placed at the frame it points at, a key of HelpTip.Point
---@field useParentStrata boolean? For the frames of the Journey, which are above the strata hints are shown in
---@field delay number? Seconds to wait after the step before it, before it is shown

---@type JourneyHints.Step[]
local STEPS = {
    -- At the left of the button, as the tracker can be below it
    {key = "minimap", text = "The Journey has been rebuilt! Click the Questie icon to take a look.", point = "LeftEdgeCenter"},
    {key = "zone", text = "Here you find the quests of your current zone.", point = "BottomEdgeCenter", useParentStrata = true},
    {key = "plus", text = "Click + to start a new tab and browse all quest categories.", point = "BottomEdgeCenter", useParentStrata = true},
    {key = "history", text = "Your History moved here.", point = "RightEdgeCenter", useParentStrata = true, delay = 2},
}

local currentIndex = 1
local isWaiting = false

---@type table<string, fun(): Frame?>
local anchorGetters = {}

---@type {anchor: Frame, text: string}?
local shown

local function _HideShown()
    if shown then
        HelpTip:Hide(shown.anchor, shown.text)
        shown = nil
    end
end

---@param key string
---@param getAnchor fun(): Frame? The frame the hint of the step points at. Nil or hidden while it can't be shown.
function JourneyHints.Register(key, getAnchor)
    anchorGetters[key] = getAnchor
end

---Shows the hint of the step that is up, if what it points at is visible.
function JourneyHints.Update()
    local step = STEPS[currentIndex]
    local getAnchor = step and anchorGetters[step.key]
    local anchor = getAnchor and getAnchor()
    if isWaiting or (not anchor) or (not anchor:IsVisible()) then
        return
    end
    if shown and shown.anchor ~= anchor then
        _HideShown()
    end

    local text = l10n(step.text)
    HelpTip:Show(anchor, {
        text = text,
        buttonStyle = HelpTip.ButtonStyle.GotIt,
        targetPoint = HelpTip.Point[step.point],
        autoEdgeFlipping = true,
        autoHorizontalSlide = true,
        useParentStrata = step.useParentStrata,
        onAcknowledgeCallback = function()
            JourneyHints.Acknowledge(step.key)
        end,
    })
    shown = {anchor = anchor, text = text}
end

---Ends a step, and shows the next one. Steps that aren't up are left alone, so what the player did before a hint was up doesn't
---skip it.
---@param key string
function JourneyHints.Acknowledge(key)
    local step = STEPS[currentIndex]
    if (not step) or step.key ~= key then
        return
    end
    _HideShown()
    currentIndex = currentIndex + 1

    local nextStep = STEPS[currentIndex]
    if nextStep and nextStep.delay then
        isWaiting = true
        C_Timer.After(nextStep.delay, function()
            isWaiting = false
            JourneyHints.Update()
        end)
        return
    end
    JourneyHints.Update()
end

return JourneyHints
