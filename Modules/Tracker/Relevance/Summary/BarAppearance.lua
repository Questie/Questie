---@class BarAppearance
local BarAppearance = QuestieLoader:CreateModule("BarAppearance")

-- AceDB and the playtest reset button use the same defaults as the renderer.
-- Distances are in UI units. The renderer snaps them to screen pixels at the line's effective scale.
---@class TrackerBarAppearance
BarAppearance.DEFAULTS = {
    dividerPosition = "above",
    expandedDividerPosition = "above",
    barOffset = -27, -- moves the horizontal dots and their divider together
    dotSpacing = 3,
    maxDots = 5,
    dotRowGap = 0, -- extra space above the dots and their count
    maxRows = 10,
    firstRowGap = 7.5, -- from the divider to the first visible stroke
    gap = 3,
    offset = 18,
    headerOffset = -7,
    thickness = 2,
    dividerLength = 0.7, -- fraction of the available title width in the compact rows style
    length = 1, -- fraction of each word's measured width
    headerAlpha = 0.8,
    alpha = 0.75,
}

---Shared by all distant quest groups. Read the current profile on each layout so a profile swap takes effect immediately.
---@return TrackerBarAppearance
function BarAppearance.Get()
    local appearance = Questie.db.profile.trackerRowsProto
    if not appearance then return BarAppearance.DEFAULTS end
    -- Older prototypes could hide the collapse button. Keep other overrides and leave the saved profile untouched.
    if appearance.expandedDividerPosition == "none" then
        return setmetatable({expandedDividerPosition = BarAppearance.DEFAULTS.expandedDividerPosition}, {__index = appearance})
    end
    return appearance
end
