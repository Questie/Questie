---@class DistantQuestTooltip
local DistantQuestTooltip = QuestieLoader:CreateModule("DistantQuestTooltip")

---@type QuestRelevance
local QuestRelevance = QuestieLoader:ImportModule("QuestRelevance")
---@type ZoneDB
local ZoneDB = QuestieLoader:ImportModule("ZoneDB")
---@type l10n
local l10n = QuestieLoader:ImportModule("l10n")

local MAX_PREVIEW_QUESTS = 8

-- A quest can have several objectives in one zone, or one objective with many possible zones.
---@param quest TrackerQuest
---@return string
local function _Destinations(quest)
    local places, source = QuestRelevance.GetPlaces(quest)
    ---@type table<string, boolean>
    local seen = {}
    ---@type string[]
    local names = {}
    for i, place in ipairs(places) do
        -- A quest log header helps sort the group but doesn't tell the player where to go.
        if source == "fallback" and i == #places then break end
        for _, zoneId in ipairs(place) do
            local name = ZoneDB.GetZoneName(zoneId)
            if not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
    end
    if #names == 0 then return l10n("Unknown Zone") end
    local text = table.concat(names, ", ", 1, math.min(2, #names))
    if #names > 2 then text = text .. " +" .. (#names - 2) end
    if source == "turnIn" then text = "|T" .. Questie.icons.complete .. ":0|t " .. text end
    return text
end

---Show the quests in the currently drawn summary. A redraw refreshes the hover, so this needs no ticker.
---@param line TrackerLineFrame
---@param acquireTooltip fun(line: TrackerLineFrame): GameTooltip Claim the shared hover only when there is content.
---@param data TrackerData The tracker owns the current quest records and title formatting.
function DistantQuestTooltip.Show(line, acquireTooltip, data)
    local profile = Questie.db.profile
    if not profile.enableTooltips or not profile.trackerEnabled or not line:IsVisible() or not line:IsMouseOver() then
        return
    end

    -- Read the displayed order, including overflow. A combat-delayed redraw can leave a removed ID on the line.
    ---@type TrackerQuest[]
    local quests = {}
    for _, id in ipairs(line.bar.questIds) do
        local quest = data.GetQuest(id)
        if quest then quests[#quests + 1] = quest end
    end
    local count = #quests
    if count == 0 then return end

    local tooltip = acquireTooltip(line)
    local onLeft = line:GetCenter() < GetScreenWidth() / 2
    tooltip:SetOwner(line, onLeft and "ANCHOR_RIGHT" or "ANCHOR_LEFT", onLeft and 8 or -8, 0)
    if line.bar.kind == "expanded" then
        tooltip:SetText(l10n("Click to collapse distant quests"))
    else
        tooltip:ClearLines()
        tooltip:AddDoubleLine(l10n("Distant quests"), line.barGroupName, 1, 0.82, 0, 0.65, 0.65, 0.65)
        for i = 1, math.min(count, MAX_PREVIEW_QUESTS) do
            local quest = quests[i]
            local title = data.GetColoredQuestName(quest, profile.enableTooltipsQuestLevel, false, profile.showQuestIDs.tooltip)
            tooltip:AddDoubleLine(title, _Destinations(quest), 1, 1, 1, 0.95, 0.95, 0.95)
        end
        if count > MAX_PREVIEW_QUESTS then
            tooltip:AddLine(l10n("+%s more", count - MAX_PREVIEW_QUESTS), 0.7, 0.7, 0.7)
        end
        tooltip:AddLine(" ")
        tooltip:AddLine(l10n("Click to show these quests"), 0.25, 1, 0.25)
    end
    tooltip:Show()
end
