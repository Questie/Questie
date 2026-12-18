local _, addon = ...
---@type QuestieLoader
local QuestieLoader = addon.QuestieLoader

---@type QuestieCompat
local QuestieCompat = QuestieLoader:ImportModule("QuestieCompat")

--Contains functions to fetch the Quest Experiance for quests.
---@class QuestXP
local QuestXP = QuestieLoader:CreateModule("QuestXP")

---@type SupportValidation
local SupportValidation = QuestieLoader:ImportModule("SupportValidation")

---@type Expansions
local Expansions = QuestieLoader:ImportModule("Expansions")
---@type LibQuestieDB
local LibQuestieDB = QuestieLoader:ImportModule("LibQuestieDB")

local support = LibQuestieDB.Support.Get("QuestXP")
-- Shared, read-only base XP; invalid support stays nil for Init's validation report.
---@type table<QuestId,table<Level,XP>>? -- { questId={level, xp}, ..... }
QuestXP.db = type(support) == "table" and support.db or nil

local floor = floor
local UnitLevel = UnitLevel

local globalXPMultiplier = 1

local _GetBuffMultiplier

---@return false|nil valid @Nil on success; false stops initialization.
---@return string? report
function QuestXP.Init()
    local valid, report = SupportValidation.ValidateQuestXP(QuestXP.db, Expansions.Current)
    if not valid then return false, report end

    if Expansions.Current >= Expansions.Wotlk then
        -- Handle Fast Track "Guild Perk"
        -- We don't check for Rank 1, because Blizzard made Rank 2 active for all characters
        local isFastTrackActive = IsSpellKnown(78632) -- Fast Track (Rank 2)
        if isFastTrackActive then
            globalXPMultiplier = globalXPMultiplier + 0.1 -- 10% bonus XP
        end
    end
end

---Skips aura reads during Forever combat; other clients retain their normal money-bonus check.
---@return boolean
local function HasDiscoverersDelight()
    if Questie.IsForever and (InCombatLockdown() or IsInInstance()) then return false end

    for i = 1, 40 do
        local _, _, _, _, _, _, _, _, _, spellId = QuestieCompat.UnitAura("player", i, "HELPFUL")
        if spellId == nil then break end
        if spellId == 436412 then return true end
    end
    return false
end

---@param xp XP
---@param qLevel Level
---@param ignorePlayerLevel boolean
---@return XP experience
local function getAdjustedXP(xp, qLevel, ignorePlayerLevel)
    local charLevel = UnitLevel("player")
    local xpMultiplier
    if charLevel == GetMaxPlayerLevel() and (not ignorePlayerLevel) then
        return 0
    end

    if Questie.IsForever then
        -- On Forever the fractions are 100% 80% 60% 50%
        xpMultiplier = 2 * (qLevel - charLevel) + 20
        if (xpMultiplier < 5) then
            xpMultiplier = 5
        elseif (xpMultiplier > 10) then
            xpMultiplier = 10
        end
     else
        --? These calculations are fetched from cmangos
        xpMultiplier = 2 * (qLevel - charLevel) + 20
        if (xpMultiplier < 1) then
            xpMultiplier = 1
        elseif (xpMultiplier > 10) then
            xpMultiplier = 10
        end
    end

    xp = xp * xpMultiplier / 10
    --? I am unsure if the first xp <= 100 is actually correct... because some 85 xp quests should actually give 90
    if (xp <= 100) then
        xp = 5 * floor((xp + 2) / 5)
    elseif (xp <= 500) then
        xp = 10 * floor((xp + 5) / 10)
    elseif (xp <= 1000) then
        xp = 25 * floor((xp + 12) / 25)
    else
        xp = 50 * floor((xp + 25) / 50)
    end

    return floor(xp * (globalXPMultiplier + _GetBuffMultiplier()))
end


---Get the adjusted XP for a quest.
---@param questId QuestId
---@param ignorePlayerLevel boolean
---@return XP experience
function QuestXP:GetQuestLogRewardXP(questId, ignorePlayerLevel)
    if QuestXP.db[questId] then
        local level = QuestXP.db[questId][1]
        local xp = QuestXP.db[questId][2]

        --? We have -1 as a level for quests that are event quests and so on for TBC and WOTLK.
        if level > 0 and xp > 0 then
            return getAdjustedXP(xp, level, ignorePlayerLevel)
        end
    end

    -- Return 0 if questId or xp data is not found for some reason
    return 0
end

local exclusions = {
    [78612] = true,
    [78872] = true,
    [79101] = true,
    [79102] = true,
    [79103] = true,
    [80307] = true,
    [80308] = true,
    [80309] = true,
}

---Estimates money rewards; temporary aura bonuses are omitted during Forever combat.
---@param questId QuestId
---@return number money Copper.
function QuestXP.GetQuestRewardMoney(questId)
    local modifier = 1
    if Questie.IsSoD and HasDiscoverersDelight() and (not exclusions[questId]) then
        modifier = 3
    end
    return floor(GetQuestLogRewardMoney(questId) * modifier)
end

---Returns the temporary XP bonus, omitting aura bonuses during Forever combat.
---This changes only the displayed estimate; normal level scaling and guild perks still apply.
---@return number
_GetBuffMultiplier = function()
    if Questie.IsForever and (InCombatLockdown() or IsInInstance()) then return 0 end

    local buffMultiplier = 0
    for i = 1, 40 do
        local _, _, stacks, _, _, _, _, _, _, spellId, _ = QuestieCompat.UnitAura("player", i, "HELPFUL")
        if spellId == nil then
            break
        end

        if spellId == 377749 then
            buffMultiplier = buffMultiplier + (Questie.IsTitanReforged and 1 or 0.5) -- Joyous Journeys
        elseif Questie.IsSoD and spellId == 436412 then
            buffMultiplier = buffMultiplier + (UnitLevel("player") < 50 and 1.5 or 0.5) -- Discoverer's Delight - 150% bonus XP till level 50 and 50% after
        elseif spellId == 46668 then
            buffMultiplier = buffMultiplier + 0.1 -- Darkmoon Faire
        elseif spellId == 95987 then
            buffMultiplier = buffMultiplier + 0.1 -- Unburdened (Hallow's End Alliance)
        elseif spellId == 24705 then
            buffMultiplier = buffMultiplier + 0.1 -- Grim Visage (Hallow's End Horde)
        elseif spellId == 429959 then
            buffMultiplier = buffMultiplier + 0.01 * stacks -- Well-Rested (Sleeping Bag in Forever)
        end
    end

    return buffMultiplier
end
