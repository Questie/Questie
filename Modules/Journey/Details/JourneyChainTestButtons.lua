---Buttons beside the chain window to switch between a few test chains. Only for the prototype, delete before merging.
---@class JourneyChainTestButtons
local JourneyChainTestButtons = QuestieLoader:CreateModule("JourneyChainTestButtons")

local CHAINS = {
    {questId = 193, text = "Jungle"},
    {questId = 1286, text = "Deserters (choices)"},
    {questId = 96101, text = "Camping 101"},
    {questId = 8960, text = "Bodley (long row)"},
    {questId = 1799, text = "Orb of Orahil (any + both)"},
    {questId = 97286, text = "Research (40 options)"},
    {questId = 1119, text = "Zanzil (only one)"},
    {questId = 253, text = "Bride (while in quest log)"},
    {questId = 1560, text = "Tooga (once accepted)"},
    {questId = 2760, text = "Mithril Order (centered)"},
    {questId = 1639, text = "Bartleby (line gaps)"},
    {questId = 98340, text = "Cat Spirit (race decides)"},
    {questId = 9233, text = "Omarion (not a rank)"},
    {questId = 712, text = "Elements (own line)"},
    {questId = 93759, text = "Bounty (own lines)"},
    {questId = 1649, text = "Valor (not needed)"},
    {questId = 3639, text = "Engineer (versions)"},
    {questId = 3791, text = "Morrowgrain (1 optional)"},
    {questId = 96608, text = "Outdoors (one zone done)"},
    {questId = 2997, text = "Divinity (one zone done)"},
    {questId = 205, text = "Witchery (map: NPC)"},
    {questId = 720, text = "Sign of Hope (map: object)"},
    {questId = 551, text = "Parchment (from an item)"},
}

local holder

---@param window Frame
---@param canShow fun(questId: QuestId): boolean Not every client has all of these quests
---@param openChain fun(questId: QuestId)
function JourneyChainTestButtons.Show(window, canShow, openChain)
    if holder then return end
    holder = CreateFrame("Frame", nil, window)
    holder:SetSize(1, 1)
    holder:SetPoint("TOPLEFT", window, "TOPRIGHT", 8, -30)
    local y = 0
    for _, chain in ipairs(CHAINS) do
        if canShow(chain.questId) then
            local button = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
            button:SetSize(176, 24)
            button:SetPoint("TOPLEFT", 0, y)
            button:SetText(chain.text)
            button:SetScript("OnClick", function() openChain(chain.questId) end)
            y = y - 28
        end
    end
end

return JourneyChainTestButtons
