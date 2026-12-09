---@class MapPreview
local MapPreview = QuestieLoader:CreateModule("MapPreview")

---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type QuestieFrame
local QuestieFrame = QuestieLoader:ImportModule("QuestieFrame")
---@type IconHighlight
local IconHighlight = QuestieLoader:ImportModule("IconHighlight")

-- Previews a quest, or one of its objectives, on the maps from outside them, such as from the tracker
-- or a quest log: as if each of its world map icons were hovered. So in every icon style its icons
-- grow on both maps, its quest goes in the spotlight and its NPCs' patrol paths highlight, and features
-- show more of their own through Subscribe, such as Questie blobs' areas. A whole quest's preview grows
-- its turn-in icon too. Whoever starts a preview ends it, as the cursor ends a hover.

---@alias MapPreviewListener fun(questId: QuestId, objectiveIndex: ObjectiveIndex?, previewing: boolean)

---@type MapPreviewListener[]
local listeners = {}
---@type table<function, true>
local reported = {}

---@class MapPreviewHandle
---@field questId QuestId
---@field objectiveIndex ObjectiveIndex?
---@field hovers {icon: IconFrame, data: IconData}[] Each icon it hovers, with the data its hover started with: the pool may hand an icon out again before the preview ends.
---@field marks IconFrame[] Each minimap icon it grows. It holds their marks itself.
---@field ended boolean?

---Tells each listener, in a pcall: a failing one is reported once and stops neither the others nor
---the preview.
---@param questId QuestId
---@param objectiveIndex ObjectiveIndex?
---@param previewing boolean
local function _Notify(questId, objectiveIndex, previewing)
    for i = 1, #listeners do
        local listener = listeners[i]
        local ok, err = pcall(listener, questId, objectiveIndex, previewing)
        if not ok and not reported[listener] then
            reported[listener] = true
            Questie.Error("Map preview listener failed:", err)
        end
    end
end

---Calls listener as each preview starts and ends.
---@param listener MapPreviewListener
function MapPreview.Subscribe(listener)
    listeners[#listeners + 1] = listener
end

---Whether a preview takes an icon of its quest: an objective's preview its objective's icons, a quest's
---preview every icon of the quest but its quest givers. That is its turn-in icon once it is complete,
---which a hover grows without the spotlight, as hovering it does.
---@param data IconData
---@param objectiveIndex ObjectiveIndex?
---@return boolean
local function _Previews(data, objectiveIndex)
    if objectiveIndex then
        return data.ObjectiveIndex == objectiveIndex and data.Type ~= "complete"
    end
    return data.Type ~= "available"
end

---Previews a quest, or one of its objectives, until End with what it returns. Its world map icons are
---hovered. Its minimap icons only grow: a hover there would show the features' previews a second time.
---Icons Questie hides are left out.
---@param questId QuestId
---@param objectiveIndex ObjectiveIndex? The objective; nil previews the whole quest.
---@return MapPreviewHandle
function MapPreview.Start(questId, objectiveIndex)
    local preview = {questId = questId, objectiveIndex = objectiveIndex, hovers = {}, marks = {}}
    for _, icon in pairs(QuestieMap:GetFramesForQuest(questId)) do
        local data = icon.data
        if data and data.Id == questId and not icon.hidden and _Previews(data, objectiveIndex) then
            if icon.miniMapIcon then
                preview.marks[#preview.marks + 1] = icon
                IconHighlight.Mark(icon, preview)
            else
                preview.hovers[#preview.hovers + 1] = {icon = icon, data = data}
                QuestieFrame.ApplyHoverHighlights(icon)
            end
        end
    end
    _Notify(questId, objectiveIndex, true)
    return preview
end

---Ends a preview; ending it again does nothing.
---@param preview MapPreviewHandle
function MapPreview.End(preview)
    if preview.ended then return end
    preview.ended = true
    local hovers = preview.hovers
    for i = #hovers, 1, -1 do QuestieFrame.ResetHoverHighlights(hovers[i].icon, hovers[i].data) end
    -- A mark of an icon the pool handed out since ended as it unloaded; unmarking it again does nothing.
    for _, icon in ipairs(preview.marks) do IconHighlight.Unmark(icon, preview) end
    _Notify(preview.questId, preview.objectiveIndex, false)
end
