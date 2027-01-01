---The tooltip of a quest in a chain: what it is about, where to go for it, and which quests are still missing.
---Prototype, see docs/journey-chain-design.md. Its new texts aren't translated yet.
---@class JourneyChainTooltip
local JourneyChainTooltip = QuestieLoader:CreateModule("JourneyChainTooltip")

---@type JourneyChainPlaces
local JourneyChainPlaces = QuestieLoader:ImportModule("JourneyChainPlaces")
---@type JourneyChainStatus
local JourneyChainStatus = QuestieLoader:ImportModule("JourneyChainStatus")
---@type QuestieDB
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
---@type QuestieLib
local QuestieLib = QuestieLoader:ImportModule("QuestieLib")
---@type WrappedText
local WrappedText = QuestieLoader:ImportModule("WrappedText")

local WRAP_WIDTH = 360
-- Of the quests of which one is enough. There can be dozens of them.
local MAX_CHOICES = 6
---@type table<JourneyChainStatus.Name, string>
local STATUS_COLORS = {
    completed = "green", active = "gold", ready = "gold", available = "gold", missing = "white", locked = "gray", unobtainable = "gray",
}

local function _GetName(questId)
    return QuestieLib:GetColoredQuestName(questId, true, false, Questie.db.profile.showQuestIDs.tooltip)
end

---@param unit JourneyChainLayout.Unit
---@param need JourneyChainLayout.Need?
---@return QuestId questId The version of the quest that did it, or else the first one
---@return boolean isDone
local function _GetVersion(unit, need)
    for _, questId in ipairs(unit.ids) do
        local status = JourneyChainStatus.Get(questId)
        if status == "completed" and need ~= "active" or need and (status == "active" or status == "ready") then return questId, true end
    end
    return unit.lead, false
end

---The quest the player can do now to get closer to one that is still locked.
---@param unit JourneyChainLayout.Unit
---@param seen table<JourneyChainLayout.Unit, boolean>
---@return QuestId?
local function _FindNext(unit, seen)
    if seen[unit] then return end
    seen[unit] = true
    for _, questId in ipairs(unit.ids) do
        if JourneyChainStatus.CanDoNow(questId) then return questId end
    end
    for _, input in ipairs(unit.inputs) do
        local _, isDone = _GetVersion(input.unit, input.need)
        local questId = not isDone and input.kind ~= "optional" and _FindNext(input.unit, seen)
        if questId then return questId end
    end
end

---@param input JourneyChainLayout.Input
---@return string text
local function _GetQuestLine(input)
    local questId, isDone = _GetVersion(input.unit, input.need)
    local text = "|T" .. Questie.icons[isDone and "checkmark" or "cross"] .. ":12|t " .. _GetName(questId)
    if input.need then text = text .. Questie:Colorize(input.need == "active" and ", while in quest log" or ", once accepted", "gray") end
    if isDone then return text end
    local status = JourneyChainStatus.Get(questId)
    if JourneyChainStatus.CanDoNow(questId) or status == "unobtainable" then
        return text .. Questie:Colorize("  " .. JourneyChainStatus.GetName(status), STATUS_COLORS[status])
    end
    local nextId = _FindNext(input.unit, {})
    return nextId and text .. Questie:Colorize("  after ", "gray") .. _GetName(nextId) or text
end

---@param unit JourneyChainLayout.Unit
---@return {title: string, inputs: JourneyChainLayout.Input[], more: number}[] groups The quests it needs, and for each choice those of which one is enough
local function _GetGroups(unit)
    local required, groups = {}, {}
    for _, input in ipairs(unit.inputs) do
        if input.kind == "required" then required[#required + 1] = input end
    end
    if #required > 0 then
        groups[1] = {title = #required == 1 and "Requires" or #required == 2 and "Requires both" or "Requires all " .. #required, inputs = required, more = 0}
    end
    for _, choice in ipairs(unit.choices) do
        local isInChoice, inputs = {}, {}
        for _, source in ipairs(choice) do isInChoice[source] = true end
        for _, input in ipairs(unit.inputs) do
            if isInChoice[input.unit] then inputs[#inputs + 1] = input end
        end
        -- The ones that are done or can be done are the ones that help
        table.sort(inputs, function(a, b)
            local rankA = JourneyChainStatus.GetRank((JourneyChainStatus.Get((_GetVersion(a.unit, a.need)))))
            local rankB = JourneyChainStatus.GetRank((JourneyChainStatus.Get((_GetVersion(b.unit, b.need)))))
            if rankA ~= rankB then return rankA < rankB end
            return a.unit.key < b.unit.key
        end)
        local _, isMet = _GetVersion(inputs[1].unit, inputs[1].need)
        local more = isMet and 0 or math.max(0, #inputs - MAX_CHOICES)
        for _ = 1, isMet and #inputs - 1 or more do table.remove(inputs) end
        groups[#groups + 1] = {title = #groups > 0 and "And any of" or "Requires any of", inputs = inputs, more = more}
    end
    return groups
end

---Adds who starts the quest, or who it is handed in to, and where.
---@param status JourneyChainStatus.Name
local function _AddPlace(questId, status)
    local isInLog = status == "active" or status == "ready"
    local name, place
    if isInLog then name, place = JourneyChainPlaces.GetEnd(questId) else name, place = JourneyChainPlaces.GetStart(questId) end
    if not name then return end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Questie:Colorize(isInLog and "Turn in to " or "Starts at ", "gold") .. name, 1, 1, 1)
    if place then GameTooltip:AddLine(place, 0.7, 0.7, 0.7) end
end

---Fills the tooltip, which has to be open already.
---@param questId QuestId
---@param unit JourneyChainLayout.Unit The one of the quest in the whole chain, not that of a collapsed branch
function JourneyChainTooltip.Fill(questId, unit)
    local status, reason = JourneyChainStatus.Get(questId)
    GameTooltip:AddLine(_GetName(questId))
    GameTooltip:AddLine(Questie:Colorize(JourneyChainStatus.GetName(status), STATUS_COLORS[status]))
    if status == "completed" then return end

    for _, text in ipairs(JourneyChainStatus.GetMissing(questId)) do
        GameTooltip:AddLine("|T" .. Questie.icons["cross"] .. ":12|t " .. text, 1, 1, 1)
        if text == reason then reason = nil end
    end
    reason = reason or status == "unobtainable" and JourneyChainStatus.GetUnobtainableReason(questId)
    if reason then GameTooltip:AddLine(reason, 0.7, 0.7, 0.7, true) end

    local quest = QuestieDB.GetQuest(questId)
    for _, line in ipairs(quest and quest.Description or {}) do
        for _, text in ipairs(WrappedText:TextWrap(line, "", false, WRAP_WIDTH)) do GameTooltip:AddLine(text, 1, 1, 1) end
    end

    if status == "locked" or status == "unobtainable" then
        for _, group in ipairs(_GetGroups(unit)) do
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(Questie:Colorize(group.title, "gold"))
            for _, input in ipairs(group.inputs) do GameTooltip:AddLine(_GetQuestLine(input), 1, 1, 1) end
            if group.more > 0 then GameTooltip:AddLine("and " .. group.more .. " more", 0.7, 0.7, 0.7) end
        end
    end
    _AddPlace(questId, status)
end

return JourneyChainTooltip
