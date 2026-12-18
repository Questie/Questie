local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@class ContentPhases
local ContentPhases = QuestieLoader:CreateModule("ContentPhases")

-- TODO: Use API function which hopefully will come in the future
-- Central place to define the active phases of the different game modes
ContentPhases.activePhases = {
    SoM = 5,
    SoD = 7,
    Anniversary = 6, -- Phase 6 is the final state of the game.
    MoP = 5,
    TBC = 4,
    Forever = 2,
}

-- Central place to activate the Scourge Invasion event per flavor. Flip a value here and nothing else.
-- Inactive means the quests in QuestieQuestBlacklist.InvasionQuests/WotlkInvasionQuests are blacklisted.
ContentPhases.IsInvasionActive = {
    Era = false, -- Includes Era Hardcore
    SoM = false,
    SoD = true, -- SoD still blacklists some of the quests via SeasonOfDiscovery.lua
    Anniversary = false, -- Includes Anniversary Hardcore
    Forever = false,
    TBC = false,
    Wotlk = false,
    TitanReforged = true,
    Cata = false,
    MoP = false,
}

---@return boolean
function ContentPhases.IsInvasionActiveForCurrentFlavor()
    local flavor
    if Questie.IsEra then
        flavor = "Era"
    elseif Questie.IsSoM then
        flavor = "SoM"
    elseif Questie.IsSoD then
        flavor = "SoD"
    elseif Questie.IsAnniversaryEra or Questie.IsAnniversaryHardcore then
        flavor = "Anniversary"
    elseif Questie.IsForever then
        flavor = "Forever"
    elseif Questie.IsTBC then
        flavor = "TBC"
    elseif Questie.IsWotlk and (not Questie.IsTitanReforged) then
        flavor = "Wotlk"
    elseif Questie.IsTitanReforged then
        flavor = "TitanReforged"
    elseif Questie.IsCata then
        flavor = "Cata"
    elseif Questie.IsMoP then
        flavor = "MoP"
    end

    return ContentPhases.IsInvasionActive[flavor] == true
end