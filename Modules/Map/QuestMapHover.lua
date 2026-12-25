---Grows the map and minimap icons of the quest hovered in the map's quest log, as hovering one of them does,
---but without the spotlight an icon's own hover adds. IconHighlight grows them. In blob mode the quest's area
---markers are among them. A quest hovered in Questie's tracker previews through MapPreview instead.
---
---Blizzard's map quest log reports the hovered quest through EventRegistry: its highlight manager
---(QuestPOIHighlightManager on Wrath, Cata and Mists, POIButtonHighlightManager on Forever) fires
---SetHighlightedQuestPOI and ClearHighlightedQuestPOI with the quest ID. Those are the same events the
---client uses to highlight its own pins, so Questie can follow them without replacing or scraping a
---frame. Questie only changes its own icon frames, plus an OnHide on the quest log panel that drops the
---highlight when the panel closes under the mouse.
---
---@class QuestMapHover
local QuestMapHover = QuestieLoader:CreateModule("QuestMapHover")

---@type QuestieMap
local QuestieMap = QuestieLoader:ImportModule("QuestieMap")
---@type IconHighlight
local IconHighlight = QuestieLoader:ImportModule("IconHighlight")

---Icons of the quest currently highlighted, so exactly those shrink back.
---@type IconFrame[]
local highlightedIcons = {}

---Whether QuestMapFrame's OnHide is already hooked.
local questMapFrameHooked

local function _ClearHighlight()
    for i = #highlightedIcons, 1, -1 do
        IconHighlight.Unmark(highlightedIcons[i], QuestMapHover)
    end
    highlightedIcons = {}
end

---@param questId QuestId
local function _HighlightQuest(questId)
    _ClearHighlight()
    for _, icon in pairs(QuestieMap:GetFramesForQuest(questId)) do
        IconHighlight.Mark(icon, QuestMapHover)
        highlightedIcons[#highlightedIcons + 1] = icon
    end
end

---The quest log can close under the mouse without its entries sending OnLeave, which would leave the
---highlight behind until the mouse moves. Clear it when the panel it belongs to hides.
local function _HookQuestMapFrameOnHide()
    if questMapFrameHooked or not QuestMapFrame then
        return
    end
    questMapFrameHooked = true
    QuestMapFrame:HookScript("OnHide", _ClearHighlight)
end

---@param _ QuestMapHover
---@param questId QuestId
local function _OnSetHighlightedQuestPOI(_, questId)
    _HookQuestMapFrameOnHide()
    _HighlightQuest(questId)
end

EventRegistry:RegisterCallback("SetHighlightedQuestPOI", _OnSetHighlightedQuestPOI, QuestMapHover)
EventRegistry:RegisterCallback("ClearHighlightedQuestPOI", _ClearHighlight, QuestMapHover)
